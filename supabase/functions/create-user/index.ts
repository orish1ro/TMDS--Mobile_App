/**
 * TMDS Edge Function: create-user
 * ============================================================================
 * MANUAL DEPLOYMENT STEPS:
 * 1. Back up your database and run `supabase_permissions.sql` FIRST (with your
 *    real admin email replacing 'REPLACE_WITH_ADMIN_EMAIL').
 * 2. Confirm your admin row exists in `public.profiles` (role='admin', active=true).
 * 3. Install/open Supabase CLI and run from the project root:
 *      supabase login
 *      supabase link --project-ref noqwotpvucakvksjlrpv
 *      supabase functions deploy create-user
 *    (Supabase automatically provides SUPABASE_URL, SUPABASE_ANON_KEY, and
 *    SUPABASE_SERVICE_ROLE_KEY in the Edge Function runtime environment.
 *    Never put any service role key in the Flutter app or git repo.)
 *
 * OPTION A FALLBACK (if you create a user in Supabase Dashboard instead):
 * Users created in Authentication -> Users have no `profiles` row yet and
 * cannot access the app until an admin inserts one:
 *   INSERT INTO public.profiles (id, email, display_name, role, active)
 *   SELECT id, email, 'Staff Name', 'staff', true
 *   FROM auth.users WHERE lower(email) = lower('staff@example.com')
 *   ON CONFLICT (id) DO UPDATE
 *     SET display_name = EXCLUDED.display_name,
 *         role = EXCLUDED.role,
 *         active = EXCLUDED.active;
 * ============================================================================
 */

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const ALLOWED_MODULES = [
  "dashboard",
  "bookings",
  "payments",
  "archives",
  "employees",
  "materials",
  "reports",
  "services",
] as const;

const ALLOWED_LEVELS = new Set(["none", "view", "edit"]);
const ALLOWED_ROLES = new Set(["admin", "staff"]);
const EMAIL_REGEX = /^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$/;

function jsonResponse(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function randomIndex(max: number): number {
  const buf = new Uint32Array(1);
  const limit = Math.floor(0x100000000 / max) * max;
  let val = 0;
  do {
    crypto.getRandomValues(buf);
    val = buf[0];
  } while (val >= limit);
  return val % max;
}

function generateTemporaryPassword(email: string, length = 14): string {
  const upper = "ABCDEFGHJKLMNPQRSTUVWXYZ";
  const lower = "abcdefghijkmnopqrstuvwxyz";
  const digits = "23456789";
  const symbols = "!@#$%^&*-_+?";
  const all = upper + lower + digits + symbols;
  const localPart = email.split("@")[0]?.toLowerCase() ?? "";

  for (let attempt = 0; attempt < 20; attempt++) {
    const chars: string[] = [
      upper[randomIndex(upper.length)],
      lower[randomIndex(lower.length)],
      digits[randomIndex(digits.length)],
      symbols[randomIndex(symbols.length)],
    ];
    while (chars.length < Math.max(length, 12)) {
      chars.push(all[randomIndex(all.length)]);
    }
    // Fisher-Yates shuffle
    for (let i = chars.length - 1; i > 0; i--) {
      const j = randomIndex(i + 1);
      const tmp = chars[i];
      chars[i] = chars[j];
      chars[j] = tmp;
    }
    const candidate = chars.join("");
    if (
      localPart.length < 3 ||
      !candidate.toLowerCase().includes(localPart)
    ) {
      return candidate;
    }
  }
  return "TmDs#94Kp!72Qx";
}

function isDuplicateEmailError(message?: string | null, code?: string | null): boolean {
  if (code === "23505") return true;
  const msg = (message ?? "").toLowerCase();
  return (
    msg.includes("already been registered") ||
    msg.includes("already registered") ||
    msg.includes("already exists") ||
    msg.includes("duplicate key") ||
    msg.includes("unique constraint")
  );
}

function deriveTemporaryDisplayName(email: string): string {
  const prefix = (email.split("@")[0] ?? "").trim();
  const cleaned = prefix.replace(/\s+/g, " ").slice(0, 60).trim();
  return cleaned.length > 0 ? cleaned : "User";
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed." }, 405);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

  if (!supabaseUrl || !supabaseAnonKey || !serviceRoleKey) {
    return jsonResponse(
      { error: "Server configuration error: missing Supabase environment keys." },
      500,
    );
  }

  // 1. Verify caller JWT
  const authHeader = req.headers.get("Authorization");
  if (!authHeader || !authHeader.startsWith("Bearer ")) {
    return jsonResponse({ error: "Missing or invalid authorization token." }, 401);
  }

  const callerClient = createClient(supabaseUrl, supabaseAnonKey, {
    global: { headers: { Authorization: authHeader } },
  });
  const { data: userData, error: userErr } = await callerClient.auth.getUser();
  if (userErr || !userData?.user) {
    return jsonResponse({ error: "Unauthorized: invalid session." }, 401);
  }

  const adminClient = createClient(supabaseUrl, serviceRoleKey);

  // 2. Verify caller is an active admin
  const { data: callerProfile, error: profErr } = await adminClient
    .from("profiles")
    .select("role, active")
    .eq("id", userData.user.id)
    .maybeSingle();

  if (
    profErr ||
    !callerProfile ||
    callerProfile.role !== "admin" ||
    callerProfile.active !== true
  ) {
    return jsonResponse(
      { error: "Forbidden: only active admins can create users." },
      403,
    );
  }

  // 3. Parse and validate input (never log password)
  let payload: Record<string, unknown>;
  try {
    payload = await req.json();
  } catch {
    return jsonResponse({ error: "Invalid JSON request body." }, 400);
  }

  const rawEmail = typeof payload.email === "string" ? payload.email.trim().toLowerCase() : "";
  const role = typeof payload.role === "string" ? payload.role.trim().toLowerCase() : "staff";
  const rawPerms = (payload.permissions && typeof payload.permissions === "object")
    ? (payload.permissions as Record<string, unknown>)
    : {};

  if (!rawEmail || rawEmail.length > 254 || /\s/.test(rawEmail) || !EMAIL_REGEX.test(rawEmail)) {
    return jsonResponse({ error: "Enter a valid email" }, 400);
  }
  if (!ALLOWED_ROLES.has(role)) {
    return jsonResponse({ error: "Role must be 'admin' or 'staff'." }, 400);
  }

  // Block duplicate emails (case-insensitive, trimmed) before creating Auth user
  const { data: existingProfile, error: existingErr } = await adminClient
    .from("profiles")
    .select("id")
    .ilike("email", rawEmail)
    .limit(1)
    .maybeSingle();

  if (existingErr) {
    return jsonResponse(
      { error: `Failed to check existing email: ${existingErr.message}` },
      500,
    );
  }
  if (existingProfile) {
    return jsonResponse({ error: "This email is already registered." }, 409);
  }

  const tempDisplayName = deriveTemporaryDisplayName(rawEmail);
  const tempPassword = generateTemporaryPassword(rawEmail, 14);

  const normalizedPerms: Array<{ module: string; level: string }> = [];
  for (const mod of ALLOWED_MODULES) {
    const rawLevel = rawPerms[mod];
    const level = role === "admin"
      ? "edit"
      : (typeof rawLevel === "string" ? rawLevel.trim().toLowerCase() : "none");
    if (!ALLOWED_LEVELS.has(level)) {
      return jsonResponse(
        { error: `Invalid access level for module '${mod}'.` },
        400,
      );
    }
    normalizedPerms.push({ module: mod, level });
  }

  // 4. Create Auth user with server-generated temporary password & forced reset flag
  const { data: created, error: createErr } = await adminClient.auth.admin.createUser({
    email: rawEmail,
    password: tempPassword,
    email_confirm: true,
    user_metadata: {
      full_name: tempDisplayName,
      must_change_password: true,
    },
  });

  if (createErr || !created?.user) {
    if (isDuplicateEmailError(createErr?.message, createErr?.code)) {
      return jsonResponse({ error: "This email is already registered." }, 409);
    }
    return jsonResponse(
      { error: createErr?.message ?? "Failed to create auth user." },
      400,
    );
  }

  const newUserId = created.user.id;

  // 5. Insert profile and module_permissions via audited RPC so audit_logs
  //    attributes the change to the calling admin; rollback Auth user on failure
  const { error: insertProfileErr } = await adminClient.rpc(
    "admin_insert_profile_audited",
    {
      p_actor_id: userData.user.id,
      p_id: newUserId,
      p_email: rawEmail,
      p_display_name: tempDisplayName,
      p_role: role,
      p_active: true,
      p_permissions: normalizedPerms,
    },
  );

  if (insertProfileErr) {
    await adminClient.auth.admin.deleteUser(newUserId);
    if (isDuplicateEmailError(insertProfileErr.message, insertProfileErr.code)) {
      return jsonResponse({ error: "This email is already registered." }, 409);
    }
    return jsonResponse(
      { error: `Failed to create user profile: ${insertProfileErr.message}` },
      500,
    );
  }

  return jsonResponse({
    user: {
      id: newUserId,
      email: rawEmail,
      displayName: tempDisplayName,
      role,
      active: true,
    },
    temporaryPassword: tempPassword,
  }, 201);
});
