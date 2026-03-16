import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const SUPABASE_URL = "https://ybzgbirvpaeagktcxica.supabase.co";
const SERVICE_ROLE_KEY = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InliemdiaXJ2cGFlYWdrdGN4aWNhIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc2OTU1MDQzOCwiZXhwIjoyMDg1MTI2NDM4fQ.5rloFL7QN0g3k0jl-4Ixy5Bn0tzu59gdUppJden5sRA";
const supabase = createClient(SUPABASE_URL, SERVICE_ROLE_KEY);

const serviceAccount = {
  project_id: "flux-app-prod",
  client_email: "firebase-adminsdk-fbsvc@flux-app-prod.iam.gserviceaccount.com",
  private_key: "-----BEGIN PRIVATE KEY-----\nMIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQDLkRk6qx6FTfjm\nfSUZalR44MAlARnIPe7izZytW5Tb2k6z8gkX3bRDELSLEvGaUB3dMymMLVyuGcMU\n1Zoehbb+1wo6Xpbi03uFT1Ae2vZDrw8J8LTAkfyOJtd0nzMyQUrrMM6ogPdd5UUz\nILnDvixsmLloq0Hqxe8MMJmfsVxehGY4gRz6OHrjNNNj5Dbof0n03pGev34UW8hk\nwDg7KjL9DsWXVGTBHZHVhaBT2rzvj8VyEEnAULm5Itp581AskKcYeJO2a1UM4KsH\nerpTumX/KUIrElhLl6e3eWvA7DbiygYp4J6n0KSAdSsBcplMg9J8pC4S79JmyC1N\nE9Hpc7zXAgMBAAECggEACa5qFEEMz7XbHLRz82b8AyRb5Fv5NW2YnbRopf1Wht7g\nN6z5o2cZtRzSG/vNKL50WnpImLrpjvrOV9XRdsUmOa18IOAxwzI1TCxETmCx2Js2\nlw2Zvb9+UuZkVc63zm/jgmxM+nTpDs/3arc8483OFWYYCfMnIeVto9dF3x3oxjKR\nEIqPHxUB0cvwTrTQZz+WFWLIxKy/F01/gYD0s7hCt5K455DTiip5dgxJPyyYZ9mv\n7YdR+na+lqv+KvgA+iTQUzuQfCkAazuEYAnkwBYNho13ao7cHX/kr0i4sWl8mUQS\ndjTTKPQhNLayTyjQTfFSM9IuIkF4smNhwz6dO8xndQKBgQDn6wzNvlAUOe/x9XPQ\nLGpYDTa8YU8XCk2wbt5EmqsYSnxqDTQLrYppRsvtc+p1bbf7oIUYuYPTyur8MhX4\nGiaqosZs5+9B8Q0vgu7HmfEh7Fb7rfm3CpNGWtxoXJ1UadbXPT14P1SX/clJD0xk\narOBH26R8CjuOPXpPVO0AQRl7QKBgQDgtGZjVOvDT7+by/P8Vntr9ZMYUeqxXfnE\nbezw2OmR1XTfgZtA+HggLY2xAKskjLfXrnquj0o0NjPbWrpRa6ukRUzgGPtc+DZZ\nnnOnU+oRzGe/0C4biWCFL27shSIwV71kzyehaMaPLBGFuHQIOImhCWaQ3H0HXxv/\nJ2NR9gtVUwKBgFCMeLP0x4de4BGfeIvzATR30mz3Nyr/byA6QYR+W7JiHHgRAeSU\nb6BE8IsWWXZTlzUT+WYu+LRUo+zX0H2NR6S4SEaG/7hdaoD37srwkql/lm5vbG3A\nhIpJAIhWsmYhJHc5U+IxzMXFZWW0pImz7YiJTDPvv6eNrQtHO40nVUm5AoGBAIDF\nQSvJfbaW3BJ3ZeIE2YP73okAYMO2PC1iZXd8hxXIwspXJtarzYN7N4jo/ira7XwP\nhETG3tpe+YbKTp3cWyevgyeliV8060iecl7AyxHaFtaogdPL/WE11pZ6kSYtEd9U\ni7yHI8rmkUAVfYE8jTqY/YskoA36ZjvpoZRVsRb7AoGARpC4bPsnytgt67nkb3VI\naM2Xq1RTMjOaCsKpRmYw4OkvYpp6JGGbxzdOp9x/Az9hIucZ3c8Cy4sjaat38MJs\n439GTAdtKStGZ1eEmEP6KVStCf0Q2SUpi8f9C3bg53FPW2uKSLZeCyGD0JjCCCHg\n7jgxk4mURn/ET/IAdWbH9O0=\n-----END PRIVATE KEY-----\n"
};

function b64u(u: Uint8Array): string {
  return btoa(String.fromCharCode(...u)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

async function getAccessToken(): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = { alg: "RS256", typ: "JWT" };
  const payload = {
    iss: serviceAccount.client_email,
    sub: serviceAccount.client_email,
    aud: "https://oauth2.googleapis.com/token",
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    iat: now,
    exp: now + 3600,
  };

  const enc = new TextEncoder();
  const unsigned = b64u(enc.encode(JSON.stringify(header))) + "." + b64u(enc.encode(JSON.stringify(payload)));

  const b64 = serviceAccount.private_key
    .replace(/-----BEGIN PRIVATE KEY-----/g, "")
    .replace(/-----END PRIVATE KEY-----/g, "")
    .replace(/\n/g, "")
    .replace(/\\n/g, "")
    .trim();

  const binary = atob(b64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);

  const key = await crypto.subtle.importKey("pkcs8", bytes.buffer, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const signature = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, enc.encode(unsigned)));
  const jwt = unsigned + "." + b64u(signature);

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: jwt }),
  });

  const json = await res.json();
  console.log("Google OAuth response:", JSON.stringify(json));
  if (json.error) throw new Error(json.error_description || json.error);
  return json.access_token;
}

serve(async () => {
  try {
    console.log("Fetching pending notifications...");
    const { data: list, error } = await supabase.from("notifications")
      .select("*")
      .is("sent_at", null)
      .is("error", null)
      .order("created_at")
      .limit(10);

    if (error) throw error;
    console.log(`Found ${list?.length ?? 0} notifications`);
    if (!list || list.length === 0) return new Response("Ok");

    const token = await getAccessToken();
    console.log("Got FCM token ✓");

    for (const n of list) {
      const { data: tData } = await supabase.from("user_fcm_tokens").select("fcm_token").eq("user_id", n.user_id);
      const tokens = (tData ?? []).map(t => t.fcm_token).filter(Boolean);
      console.log(`User ${n.user_id} has ${tokens.length} FCM tokens`);

      if (tokens.length > 0) {
        for (const t of tokens) {
          const fcmRes = await fetch(`https://fcm.googleapis.com/v1/projects/${serviceAccount.project_id}/messages:send`, {
            method: "POST",
            headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
            body: JSON.stringify({
              message: {
                token: t,
                notification: { title: "Flux", body: n.payload?.content_preview || "Yeni bir bildirim" },
                android: { priority: "high" },
                apns: { payload: { aps: { alert: { title: "Flux", body: n.payload?.content_preview || "Yeni bir bildirim" }, sound: "default", badge: 1 } } }
              }
            })
          });
          const fcmJson = await fcmRes.json();
          console.log(`FCM response:`, JSON.stringify(fcmJson));
        }
      }

      await supabase.from("notifications").update({ sent_at: new Date().toISOString(), error: null }).eq("id", n.id);
      console.log(`Marked ${n.id} as sent`);
    }
    return new Response("Success");
  } catch (e) {
    console.log("HATA:", String(e));
    await supabase.from("notifications").update({ error: String(e) }).is("sent_at", null);
    return new Response(String(e), { status: 500 });
  }
});