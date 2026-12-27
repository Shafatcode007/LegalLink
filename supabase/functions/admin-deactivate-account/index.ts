import { createClient } from "npm:@supabase/supabase-js@2.121.0";

const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, apikey, x-client-info, content-type, x-region",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (status: number, body: object) =>
  Response.json(body, { status, headers });

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") return new Response(null, { headers });
  if (request.method !== "POST") {
    return reply(405, { error: "method_not_allowed" });
  }

  const token = request.headers.get("Authorization")?.match(/^Bearer (\S+)$/i)
    ?.[1];
  if (!token) return reply(401, { error: "authentication_required" });

  let profileId: unknown;
  try {
    profileId = (await request.json()).profileId;
  } catch {
    return reply(400, { error: "invalid_request" });
  }
  if (
    typeof profileId !== "string" ||
    !/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(profileId)
  ) {
    return reply(400, { error: "invalid_profile" });
  }

  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false, autoRefreshToken: false } },
  );
  const { data: { user }, error: authError } = await supabase.auth.getUser(
    token,
  );
  if (authError || !user) {
    return reply(401, { error: "authentication_required" });
  }

  const operation = (complete: boolean) =>
    supabase.rpc("admin_deactivate_account_step", {
      p_actor_id: user.id,
      p_profile_id: profileId,
      p_complete: complete,
    });
  const { data: alreadyComplete, error: reservationError } = await operation(
    false,
  );
  if (reservationError) {
    const status = reservationError.code === "42501"
      ? 403
      : reservationError.code === "P0002"
      ? 404
      : 503;
    return reply(status, { error: "deactivation_unavailable" });
  }
  if (alreadyComplete) return reply(200, { deactivated: true });

  const { error: banError } = await supabase.auth.admin.updateUserById(
    profileId,
    {
      ban_duration: "876000h",
    },
  );
  if (banError) return reply(503, { error: "deactivation_retry" });

  const { data: completed, error: completionError } = await operation(true);
  if (completionError || !completed) {
    return reply(503, { error: "deactivation_retry" });
  }
  return reply(200, { deactivated: true });
});
