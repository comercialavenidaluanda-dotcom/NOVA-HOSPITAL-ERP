import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply({ error: "METHOD_NOT_ALLOWED" }, 405);

  const authorization = req.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) return reply({ error: "AUTHORIZATION_REQUIRED" }, 401);

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !serviceKey) return reply({ error: "SERVER_CONFIGURATION_ERROR" }, 500);

  const admin = createClient(url, serviceKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  const { data: actor, error: actorError } = await admin.auth.getUser(authorization.slice(7));
  if (actorError || !actor.user) return reply({ error: "INVALID_SESSION" }, 401);

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return reply({ error: "INVALID_JSON" }, 400);
  }

  const required = ["organization_id", "facility_id", "department_id", "email", "full_name", "staff_type"];
  for (const field of required) {
    if (typeof body[field] !== "string" || !(body[field] as string).trim()) {
      return reply({ error: "FIELD_REQUIRED", field }, 400);
    }
  }

  const staffType = body.staff_type as string;
  if (!["maintenance_technician", "it_support_agent"].includes(staffType)) {
    return reply({ error: "INVALID_OPERATIONS_STAFF_TYPE" }, 422);
  }

  const email = (body.email as string).trim().toLowerCase();
  const fullName = (body.full_name as string).trim();
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return reply({ error: "INVALID_EMAIL" }, 400);
  if (fullName.length < 2 || fullName.length > 160) return reply({ error: "INVALID_FULL_NAME" }, 400);

  const scope = {
    p_organization_id: body.organization_id,
    p_facility_id: body.facility_id,
    p_department_id: body.department_id,
    p_actor_user_id: actor.user.id,
    p_staff_type: staffType,
  };
  const { data: allowed, error: scopeError } = await admin.rpc("hospital_can_invite_operations_staff", scope);
  if (scopeError || allowed !== true) return reply({ error: "INVITATION_NOT_AUTHORIZED_OR_INVALID_SCOPE" }, 403);

  let existingUser: any = null;
  for (let page = 1; page <= 20; page++) {
    const { data, error } = await admin.auth.admin.listUsers({ page, perPage: 1000 });
    if (error) return reply({ error: "ACCOUNT_LOOKUP_FAILED" }, 500);
    existingUser = data.users.find((user) => (user.email ?? "").toLowerCase() === email) ?? null;
    if (existingUser || data.users.length < 1000) break;
  }

  let targetUser = existingUser;
  let invitationSent = false;
  if (!targetUser) {
    const { data, error } = await admin.auth.admin.inviteUserByEmail(email, {
      data: { full_name: fullName, organization_id: body.organization_id, staff_type: staffType },
    });
    if (error || !data.user) {
      return reply({ error: "INVITATION_FAILED", detail: error?.message ?? "No user returned" }, 400);
    }
    targetUser = data.user;
    invitationSent = true;
  }

  const { data: membershipId, error: provisionError } = await admin.rpc(
    "hospital_provision_operations_staff",
    {
      p_organization_id: body.organization_id,
      p_facility_id: body.facility_id,
      p_department_id: body.department_id,
      p_user_id: targetUser.id,
      p_actor_user_id: actor.user.id,
      p_full_name: fullName,
      p_staff_type: staffType,
    },
  );

  if (provisionError || !membershipId) {
    return reply({
      error: "OPERATIONS_STAFF_PROVISIONING_FAILED",
      detail: provisionError?.message ?? "No membership returned",
      user_id: targetUser.id,
      manual_reconciliation_required: true,
    }, 409);
  }

  return reply({
    success: true,
    membership_id: membershipId,
    user_id: targetUser.id,
    email,
    staff_type: staffType,
    account_reused: !invitationSent,
    invitation_sent: invitationSent,
    membership_status: "active",
  }, 201);
});
