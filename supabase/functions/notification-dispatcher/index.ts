import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import { SignJWT, importPKCS8 } from "https://esm.sh/jose@5.9.6";

type ServiceAccount = { client_email: string; private_key: string; project_id: string };
const supabase = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

async function accessToken(account: ServiceAccount): Promise<string> {
  const key = await importPKCS8(account.private_key, "RS256");
  const assertion = await new SignJWT({ scope: "https://www.googleapis.com/auth/firebase.messaging" })
    .setProtectedHeader({ alg: "RS256", typ: "JWT" }).setIssuer(account.client_email)
    .setSubject(account.client_email).setAudience("https://oauth2.googleapis.com/token")
    .setIssuedAt().setExpirationTime("1h").sign(key);
  const response = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST", headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion }),
  });
  if (!response.ok) throw new Error(`Google OAuth failed: ${response.status}`);
  return (await response.json()).access_token;
}

Deno.serve(async (request) => {
  if (request.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const account = JSON.parse(Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON") ?? "null") as ServiceAccount | null;
  if (!account) return Response.json({ error: "FIREBASE_SERVICE_ACCOUNT_JSON is not configured" }, { status: 503 });
  const worker = crypto.randomUUID();
  const { data: jobs, error } = await supabase.rpc("claim_notification_jobs", { p_worker: worker, p_limit: 50 });
  if (error) return Response.json({ error: error.message }, { status: 500 });
  if (!jobs?.length) return Response.json({ claimed: 0, sent: 0 });
  const token = await accessToken(account);
  let sent = 0;
  for (const job of jobs) {
    const { data: devices } = await supabase.from("user_fcm_tokens").select("id,fcm_token").eq("user_id", job.user_id);
    let failed = false;
    for (const device of devices ?? []) {
      const response = await fetch(`https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`, {
        method: "POST", headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
        body: JSON.stringify({ message: { token: device.fcm_token, notification: { title: job.payload.title, body: job.payload.body }, data: job.payload.payload ?? {}, android: { notification: { channel_id: "high_importance_channel" } } } }),
      });
      const body = await response.json().catch(() => ({}));
      await supabase.from("notification_delivery_attempts").insert({ job_id: job.id, device_token_id: device.id, outcome: response.ok ? "sent" : "failed", provider_message_id: body?.name ?? null, error_code: response.ok ? null : String(body?.error?.status ?? response.status), error_message: response.ok ? null : JSON.stringify(body).slice(0, 1000) });
      if (!response.ok) failed = true;
    }
    await supabase.rpc("finish_notification_job", { p_job_id: job.id, p_worker: worker, p_failed: failed });
    if (!failed) sent++;
  }
  return Response.json({ claimed: jobs.length, sent });
});
