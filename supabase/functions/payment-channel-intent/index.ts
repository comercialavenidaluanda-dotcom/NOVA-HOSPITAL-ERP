import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const reply = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply(405, { error: "METHOD_NOT_ALLOWED" });

  const authHeader = req.headers.get("Authorization");
  if (!authHeader?.startsWith("Bearer ")) return reply(401, { error: "AUTH_REQUIRED" });

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const publishable = Deno.env.get("SUPABASE_ANON_KEY");
  const secret = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !publishable || !secret) {
    return reply(503, { error: "PAYMENT_SERVICE_NOT_CONFIGURED" });
  }

  const token = authHeader.slice("Bearer ".length);
  const userClient = createClient(supabaseUrl, publishable, {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const adminClient = createClient(supabaseUrl, secret, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: authData, error: authError } = await userClient.auth.getUser(token);
  if (authError || !authData.user) return reply(401, { error: "INVALID_SESSION" });

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return reply(400, { error: "INVALID_JSON" });
  }

  const organizationId = typeof body.organization_id === "string" ? body.organization_id : "";
  const invoiceId = typeof body.invoice_id === "string" ? body.invoice_id : "";
  const channel = body.channel;
  const amount = Number(body.amount);

  if (!organizationId || !invoiceId || !["multicaixa_express", "bank_transfer"].includes(String(channel))) {
    return reply(400, { error: "INVALID_PAYMENT_REQUEST" });
  }
  if (!Number.isFinite(amount) || amount <= 0 || Math.round(amount * 100) !== amount * 100) {
    return reply(400, { error: "INVALID_AMOUNT" });
  }

  const { data: invoice, error: invoiceError } = await userClient
    .schema("finance")
    .from("invoices")
    .select("id,organization_id,balance_due,status,currency_code")
    .eq("id", invoiceId)
    .eq("organization_id", organizationId)
    .maybeSingle();

  if (invoiceError || !invoice) return reply(404, { error: "INVOICE_NOT_FOUND_OR_NOT_ACCESSIBLE" });
  if (!["issued", "partially_paid"].includes(invoice.status) || Number(invoice.balance_due) < amount) {
    return reply(409, { error: "INVOICE_BALANCE_UNAVAILABLE" });
  }

  const merchantReference = "NOVA-" + crypto.randomUUID().replaceAll("-", "").slice(0, 20).toUpperCase();
  const isExpress = channel === "multicaixa_express";
  const providerCode = isExpress ? "multicaixa_adapter" : "bank_transfer_manual";
  const adapterUrl = Deno.env.get("MULTICAIXA_ADAPTER_URL");
  const adapterSecret = Deno.env.get("MULTICAIXA_ADAPTER_SECRET");
  const bankName = Deno.env.get("BANK_TRANSFER_BANK_NAME");
  const beneficiary = Deno.env.get("BANK_TRANSFER_BENEFICIARY");
  const iban = Deno.env.get("BANK_TRANSFER_IBAN");

  if (isExpress && (!adapterUrl || !adapterSecret)) {
    return reply(503, { error: "MULTICAIXA_PROVIDER_NOT_CONFIGURED", message: "A integração real requer endpoint e credenciais oficiais do prestador." });
  }
  if (!isExpress && (!bankName || !beneficiary || !iban)) {
    return reply(503, { error: "BANK_BENEFICIARY_NOT_CONFIGURED", message: "Configure os dados bancários oficiais da instituição antes de disponibilizar transferências." });
  }

  const initialStatus = isExpress ? "initiated" : "pending";
  const { data: transaction, error: insertError } = await userClient
    .schema("finance")
    .from("payment_channel_transactions")
    .insert({
      organization_id: organizationId,
      invoice_id: invoiceId,
      channel,
      provider_code: providerCode,
      amount,
      currency_code: invoice.currency_code || "AOA",
      merchant_reference: merchantReference,
      status: initialStatus,
      initiated_by: authData.user.id,
      metadata: { source: "nova_hospital_erp", integration_mode: isExpress ? "provider_adapter" : "manual_reconciliation" },
    })
    .select("id,merchant_reference,channel,amount,currency_code,status,created_at")
    .single();

  if (insertError || !transaction) return reply(403, { error: "PAYMENT_INTENT_NOT_CREATED", detail: insertError?.message });

  if (!isExpress) {
    return reply(201, {
      transaction,
      instructions: {
        bank_name: bankName,
        beneficiary,
        iban,
        transfer_reference: merchantReference,
        note: "A transferência permanece pendente até reconciliação bancária. O comprovativo, por si só, não confirma o pagamento.",
      },
    });
  }

  try {
    const providerResponse = await fetch(adapterUrl!, {
      method: "POST",
      headers: { "Content-Type": "application/json", "Authorization": "Bearer " + adapterSecret },
      body: JSON.stringify({
        merchant_reference: merchantReference,
        invoice_id: invoiceId,
        amount,
        currency: invoice.currency_code || "AOA",
        organization_id: organizationId,
      }),
      signal: AbortSignal.timeout(12000),
    });
    const providerData = await providerResponse.json().catch(() => ({}));
    if (!providerResponse.ok || typeof providerData.external_reference !== "string") {
      await adminClient.schema("finance").from("payment_channel_transactions")
        .update({ status: "failed", failure_code: "PROVIDER_INITIATION_FAILED", updated_at: new Date().toISOString() })
        .eq("id", transaction.id).eq("organization_id", organizationId);
      return reply(502, { error: "PROVIDER_INITIATION_FAILED", transaction_id: transaction.id });
    }

    await adminClient.schema("finance").from("payment_channel_transactions")
      .update({
        status: "pending",
        external_reference: providerData.external_reference,
        provider_status: typeof providerData.status === "string" ? providerData.status : "pending",
        expires_at: typeof providerData.expires_at === "string" ? providerData.expires_at : null,
        metadata: { source: "nova_hospital_erp", integration_mode: "provider_adapter" },
        updated_at: new Date().toISOString(),
      })
      .eq("id", transaction.id).eq("organization_id", organizationId);

    return reply(201, {
      transaction: { ...transaction, status: "pending", external_reference: providerData.external_reference },
      payment_url: typeof providerData.payment_url === "string" ? providerData.payment_url : null,
      message: "Pedido enviado ao adaptador configurado. A factura só será liquidada após callback autenticado e reconciliação.",
    });
  } catch {
    await adminClient.schema("finance").from("payment_channel_transactions")
      .update({ status: "failed", failure_code: "PROVIDER_UNAVAILABLE", updated_at: new Date().toISOString() })
      .eq("id", transaction.id).eq("organization_id", organizationId);
    return reply(502, { error: "PROVIDER_UNAVAILABLE", transaction_id: transaction.id });
  }
});