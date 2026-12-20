// supabase/functions/send-otp/index.ts
// Option 3: Custom phone OTP via TextBee (bypasses Supabase SMS).
// Generates a 6-digit OTP, stores its SHA-256 hash, sends via TextBee.
// Public endpoint (no JWT required) — security comes from OTP possession.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const TEXTBEED_URL = "https://api.textbee.dev/api/v1/gateway/send-sms";

function jsonError(status: number, message: string): Response {
  return new Response(JSON.stringify({ error: message }), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

function generateOtp(): string {
  return Math.floor(100000 + Math.random() * 900000).toString();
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
  let body: { phone?: string };
  try {
    body = (await req.json()) as { phone?: string };
  } catch {
    return jsonError(400, "invalid json");
  }

  const rawPhone = body.phone ?? "";
  if (!rawPhone) {
    return jsonError(400, "missing phone");
  }

  // Normalize to E.164.
  const recipient = rawPhone.startsWith("+") ? rawPhone : `+${rawPhone}`;

  // --- Generate + store OTP ---
  const otp = generateOtp();
  const otpHash = await hashOtp(otp, recipient);
  const expiresAt = new Date(Date.now() + 10 * 60 * 1000).toISOString(); // 10 min

  const { error: upsertError } = await supabase
    .from("phone_verifications")
    .upsert(
      {
        phone: recipient,
        otp_hash: otpHash,
        expires_at: expiresAt,
        verified: false,
        attempts: 0,
      },
      { onConflict: "phone" }
    );
  if (upsertError) {
    console.error("store_otp_error", upsertError.message);
    return jsonError(500, "could not store otp");
  }

  // --- Send via TextBee ---
  const deviceId = Deno.env.get("TEXTBEE_DEVICE_ID");
  const bodyPayload: Record<string, unknown> = {
    recipients: [recipient],
    message: `Your LegalLink verification code is: ${otp}`,
  };
  if (deviceId) {
    bodyPayload.deviceId = deviceId;
  }

  const idempotencyKey = crypto.randomUUID();

  try {
    const resp = await fetch(TEXTBEED_URL, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-api-key": Deno.env.get("TEXTBEE_API_KEY") ?? "",
        "Idempotency-Key": idempotencyKey,
      },
      body: JSON.stringify(bodyPayload),
      signal: AbortSignal.timeout(4000),
    });

    if (!resp.ok) {
      console.error(
        `textbee_error status=${resp.status} sanitized=${String(resp.status).slice(0, 3)}`
      );
      return jsonError(502, "sms_provider_error");
    }

    return new Response("{}", {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  } catch (err) {
    console.error(
      `textbee_error ${err instanceof Error ? err.message : String(err)}`
    );
    return jsonError(502, "sms_provider_error");
  }
}
