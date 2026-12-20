// supabase/functions/verify-otp/index.ts
// Option 3: Verify phone OTP via TextBee flow.
// Validates SHA-256 hashed OTP, marks phone as verified.
// Public endpoint (no JWT required) — security comes from OTP possession.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

function jsonError(status: number, message: string): Response {
  return new Response(JSON.stringify({ error: message }), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

async function hashOtp(otp: string, phone: string): Promise<string> {
  const encoder = new TextEncoder();
  const data = encoder.encode(`${otp}:${phone}`);
  const hash = await crypto.subtle.digest("SHA-256", data);
  return Array.from(new Uint8Array(hash))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

export default async function handler(req: Request): Promise<Response> {
  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!supabaseUrl || !serviceRoleKey) {
    return jsonError(500, "misconfigured");
  }

  const supabase = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false },
  });

  // --- Parse body ---
  let body: { phone?: string; otp?: string };
  try {
    body = (await req.json()) as { phone?: string; otp?: string };
  } catch {
    return jsonError(400, "invalid json");
  }

  const rawPhone = body.phone ?? "";
  const otp = body.otp ?? "";
  if (!rawPhone || !otp) {
    return jsonError(400, "missing phone or otp");
  }

  const recipient = rawPhone.startsWith("+") ? rawPhone : `+${rawPhone}`;

  // --- Look up stored OTP ---
  const { data: record, error: recordError } = await supabase
    .from("phone_verifications")
    .select("otp_hash, expires_at, verified, attempts")
    .eq("phone", recipient)
    .maybeSingle();
  if (recordError || !record) {
    return jsonError(404, "no otp found for this phone");
  }

  if (record.verified) {
    return new Response(JSON.stringify({ verified: true }), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  }

  if (new Date(record.expires_at) < new Date()) {
    return jsonError(410, "otp expired");
  }

  if (record.attempts >= 5) {
    return jsonError(429, "too many attempts");
  }

  // --- Verify OTP ---
  const otpHash = await hashOtp(otp, recipient);
  if (otpHash !== record.otp_hash) {
    await supabase
      .from("phone_verifications")
      .update({ attempts: record.attempts + 1 })
      .eq("phone", recipient);
    return jsonError(401, "invalid otp");
  }

  // --- Mark verified ---
  await supabase
    .from("phone_verifications")
    .update({ verified: true })
    .eq("phone", recipient);

  return new Response(JSON.stringify({ verified: true }), {
    status: 200,
    headers: { "Content-Type": "application/json" },
  });
}
