import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply({ error: "METHOD_NOT_ALLOWED" }, 405);
  const auth = req.headers.get("Authorization");
  if (!auth?.startsWith("Bearer ")) return reply({ error: "AUTHORIZATION_REQUIRED" }, 401);

  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) return reply({ error: "SERVER_CONFIGURATION_ERROR" }, 500);
  const admin = createClient(url, key, { auth: { autoRefreshToken: false, persistSession: false } });
  const { data: who, error: whoError } = await admin.auth.getUser(auth.slice(7));
  if (whoError || !who.user) return reply({ error: "INVALID_SESSION" }, 401);

  let b: Record<string, unknown>;
  try { b = await req.json(); } catch { return reply({ error: "INVALID_JSON" }, 400); }
  const required = ["organization_id","facility_id","department_id","email","professional_code","full_name","professional_type","role_key"];
  for (const field of required) if (typeof b[field] !== "string" || !(b[field] as string).trim()) return reply({ error: "FIELD_REQUIRED", field }, 400);
  const email = (b.email as string).trim().toLowerCase();
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return reply({ error: "INVALID_EMAIL" }, 400);
  const types = ["physician","nurse","laboratory_technician","imaging_technician","pharmacist","midwife","psychologist","therapist","administrator","other"];
  if (!types.includes(b.professional_type as string)) return reply({ error: "INVALID_PROFESSIONAL_TYPE" }, 400);

  // Server-side category/profile compatibility. Never trust the browser's role selector.
  const allowedRolesByType: Record<string, string[]> = {
    physician: ["physician", "pediatrician", "neonatologist", "emergency_clinician"],
    nurse: ["nurse"],
    laboratory_technician: ["laboratory_technician", "diagnostic_technician"],
    imaging_technician: ["diagnostic_technician"],
    pharmacist: ["pharmacist"],
    midwife: ["midwife"],
    psychologist: ["psychologist"],
    therapist: ["occupational_therapist", "speech_therapist", "behavioral_therapist", "early_interventionist"],
    administrator: ["institution_admin", "hospital_admin"],
    other: ["department_manager"],
  };
  const professionalType = b.professional_type as string;
  const roleKey = b.role_key as string;
  if (!allowedRolesByType[professionalType]?.includes(roleKey)) {
    return reply({ error: "ROLE_CATEGORY_MISMATCH" }, 422);
  }

  // Elevated administrative profiles may only be assigned by the group owner.
  if (professionalType === "administrator") {
    const { data: memberships, error: membershipError } = await admin
      .schema("core")
      .from("organization_memberships")
      .select("role_id")
      .eq("organization_id", b.organization_id)
      .eq("user_id", who.user.id)
      .eq("membership_status", "active");
    if (membershipError) return reply({ error: "ACTOR_AUTHORIZATION_CHECK_FAILED" }, 500);
    const roleIds = (memberships ?? []).map((m: { role_id: string }) => m.role_id);
    if (!roleIds.length) return reply({ error: "ADMIN_PROFILE_REQUIRES_GROUP_OWNER" }, 403);
    const { data: actorRoles, error: rolesError } = await admin
      .schema("core")
      .from("roles")
      .select("role_key")
      .in("id", roleIds)
      .eq("organization_id", b.organization_id)
      .eq("status", "active");
    if (rolesError) return reply({ error: "ACTOR_AUTHORIZATION_CHECK_FAILED" }, 500);
    if (!(actorRoles ?? []).some((r: { role_key: string }) => r.role_key === "group_owner")) {
      return reply({ error: "ADMIN_PROFILE_REQUIRES_GROUP_OWNER" }, 403);
    }
  }

  const { data: allowed, error: preflightError } = await admin.rpc("hospital_can_invite_professional", {
    p_organization_id: b.organization_id,
    p_facility_id: b.facility_id,
    p_department_id: b.department_id,
    p_actor_user_id: who.user.id,
    p_professional_code: b.professional_code,
    p_role_key: b.role_key,
  });
  if (preflightError || allowed !== true) return reply({ error: "INVITATION_NOT_AUTHORIZED_OR_INVALID_SCOPE" }, 403);

  // Reuse an existing, email-matched Auth account; only invite when no account exists.
  let existingUser: any = null;
  for (let page = 1; page <= 20; page++) {
    const { data, error } = await admin.auth.admin.listUsers({ page, perPage: 1000 });
    if (error) return reply({ error: "ACCOUNT_LOOKUP_FAILED" }, 500);
    existingUser = data.users.find((u) => (u.email ?? "").toLowerCase() === email) ?? null;
    if (existingUser || data.users.length < 1000) break;
  }

  let targetUser = existingUser;
  let invitationSent = false;
  if (!targetUser) {
    const { data: invited, error: inviteError } = await admin.auth.admin.inviteUserByEmail(email, {
      data: { full_name: b.full_name, organization_id: b.organization_id, professional_code: b.professional_code },
    });
    if (inviteError || !invited.user) return reply({ error: "INVITATION_FAILED", detail: inviteError?.message ?? "No user returned" }, 400);
    targetUser = invited.user;
    invitationSent = true;
  }

  const { data: professionalId, error: provisionError } = await admin.rpc("hospital_provision_professional", {
    p_organization_id: b.organization_id,
    p_facility_id: b.facility_id,
    p_department_id: b.department_id,
    p_user_id: targetUser.id,
    p_actor_user_id: who.user.id,
    p_professional_code: b.professional_code,
    p_full_name: b.full_name,
    p_professional_type: b.professional_type,
    p_role_key: b.role_key,
    p_specialty: typeof b.specialty === "string" ? b.specialty : null,
    p_license_number: typeof b.license_number === "string" ? b.license_number : null,
    p_license_issuer: typeof b.license_issuer === "string" ? b.license_issuer : null,
    p_license_expires_on: typeof b.license_expires_on === "string" ? b.license_expires_on : null,
    p_employment_type: typeof b.employment_type === "string" ? b.employment_type : "employee",
  });
  if (provisionError || !professionalId) {
    return reply({ error: "PROFESSIONAL_PROVISIONING_FAILED", detail: provisionError?.message ?? "No record returned", user_id: targetUser.id, manual_reconciliation_required: true }, 409);
  }
  return reply({ success: true, professional_id: professionalId, user_id: targetUser.id, email, account_reused: !invitationSent, invitation_sent: invitationSent, professional_status: "pending" }, 201);
});