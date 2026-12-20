import { Webhook } from "https://esm.sh/standardwebhooks@1.0.0";

const TEXTBEED_URL = "https://api.textbee.dev/api/v1/gateway/send-sms";

function parseHookSecrets(raw: string | undefined): string[] {
  if (!raw) return [];
  return raw
    .split("|")
    .map((s) => s.trim())
    .filter(Boolean)
    .map((s) => (s.startsWith("v1,whsec_") ? s.slice("v1,".length) : s));
}

function jsonError(status: number, message: string): Response {
  return new Response(JSON.stringify({ error: message }), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

export default async function handler(req: Request): Promise<Response> {
  const secrets = parseHookSecrets(Deno.env.get("SEND_SMS_HOOK_SECRET"));
  if (secrets.length === 0) {
    return jsonError(401, "misconfigured");
  }

  const rawBody = await req.text();

  const signature = req.headers.get("webhook-signature") ?? "";
  const id = req.headers.get("webhook-id") ?? "";
  const timestamp = req.headers.get("webhook-timestamp") ?? "";

  try {
    await new Webhook(secrets).verify(rawBody, {
      "webhook-signature": signature,
      "webhook-id": id,
      "webhook-timestamp": timestamp,
    });
  } catch {
    return jsonError(401, "invalid signature");
  }

  let payload: unknown;
  try {
    payload = JSON.parse(rawBody);
  } catch {
    return jsonError(401, "invalid payload");
  }

  const obj = payload as Record<string, unknown>;
  const user = obj.user as Record<string, unknown> | undefined;
  const sms = obj.sms as Record<string, unknown> | undefined;
  const rawPhone = (user?.phone as string) ?? "";
  const otp = (sms?.otp as string) ?? "";

  if (!rawPhone || !otp) {
    return jsonError(400, "missing phone or otp");
  }

  const recipient = rawPhone.startsWith("+") ? rawPhone : `+${rawPhone}`;
  const message = `Your LegalLink verification code is: ${otp}`;

  const body: Record<string, unknown> = {
    recipients: [recipient],
    message,
  };

  const deviceId = Deno.env.get("TEXTBEE_DEVICE_ID");
  if (deviceId) {
    body.deviceId = deviceId;
  }

  const idempotencyKey = req.headers.get("webhook-id") ?? crypto.randomUUID();

  try {
    const resp = await fetch(TEXTBEED_URL, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-api-key": Deno.env.get("TEXTBEE_API_KEY") ?? "",
        "Idempotency-Key": idempotencyKey,
      },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(4000),
    });

    if (resp.ok) {
      return new Response("{}", {
        status: 200,
        headers: { "Content-Type": "application/json" },
      });
    }

    console.error(
      `textbee_error status=${resp.status} sanitized=${String(resp.status).slice(0, 3)}`,
    );
    return jsonError(502, "sms_provider_error");
  } catch (err) {
    console.error(
      `textbee_error ${err instanceof Error ? err.message : String(err)}`,
    );
    return jsonError(502, "sms_provider_error");
  }
}
