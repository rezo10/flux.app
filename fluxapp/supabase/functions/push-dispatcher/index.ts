import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const SUPABASE_URL = "https://ybzgbirvpaeagktcxica.supabase.co";
const SERVICE_ROLE_KEY = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InliemdiaXJ2cGFlYWdrdGN4aWNhIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc2OTU1MDQzOCwiZXhwIjoyMDg1MTI2NDM4fQ.5rloFL7QN0g3k0jl-4Ixy5Bn0tzu59gdUppJden5sRA";
const supabase = createClient(SUPABASE_URL, SERVICE_ROLE_KEY);

const serviceAccount = {
  project_id: "flux-app-776e4",
  client_email: "firebase-adminsdk-fbsvc@flux-app-776e4.iam.gserviceaccount.com",
  private_key: "-----BEGIN PRIVATE KEY-----\nMIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQDLOlggetcCkGIQ\n14gYhtu1OiHtOSoUsgO+oeu9HAmvgCWHuwcRnUDRyUil6rFiq+dJKOzVANgKb8JC\nnHLimCt5et3tzFDY3SYM15j8OQYkGDLW17/+KWaH+iSQvD0ByFyAAlF0SclDtkvD\nKwrRh1MH4nx4HKeNhHTwpqOKsSC1/g4e4kHNfE+TzrDwlKEuZXHRFUsEe0OdQCQ1\ni5144FMXmsa7pCmWgQaPcrTRZEZgYkP8uI9yqcF2asQAYqqyLzvzv7p8S+ejTjDB\nKmzIf6Eps1ixSnTpjRtwGMHl2jc0gnez9c9K/mzbnqs1RvjnTsCZ9SURIy2Xl9EI\nEyeQoB3rAgMBAAECggEADLuq7Ny1dFLWihvu9NZyP/Bp/W0ro/X5V8GDvdVat//C\nmjak0pI0jvsFDbw0LAH9m5mwU7IvVwwPMvw5aIAZ7Te+XZlZEWqzE8foV8PnjMMQ\nCwz5LwlUrr1Z+tAzJFWePLj9yy2aVMnrBPSWmMUuoHECKnEP1cU69x8Bt9KxltAS\naAMH17hvUBp1KI5P27j9yIhgqNreR74FSYFddVadQ2UmHdMoESIqQgtWoqn92QaJ\nYYTjQMs7RqFglztX3ZB/znIAMLPGt6sfqKM2OtEFvuuThp2cE+64hqekVeS1GlCK\neYUTmDfFNfZ2vpFr3zx6AZHhOF5VhBRPGGvf51XhdQKBgQDn3mbqbCCqMFrsX9Vh\nTDKLA8j6dq9gP2cnt9gCQYGaW6p3Q0maCK4/OizdzxF5wbw3Wj4o9ZEUXHSSE7Tl\nbASLkRhwxeKXIVYCWrEC6IFNxmoa+unW/NA3xFsxIaMlAJxURybXhBSFlsSIOsla\n1gmIYu6mTZmb1AjsoPWq6ol5HwKBgQDgYN/Ej/bs2sOgTOgp7O582D10QLm/ZZnp\nbrqvTLADdE86+Hd0QobpRwVacW9/h1wH1KOP+n6TPJsQSvg/D5eH9TqR9UHq03bw\nnuJOridLBtl9lWNpDaiGm4fYY3kwQHPcvhUsAQR6MRk6Pd18xpHGW/YvJ3vcUuac\niRhgB5QltQKBgQCuNdNtXkBMnngyEO7pY6618+oVBQdPcVO369FIIJ+Xsjep08yB\nBvSkXLlJDkM7D+yySgNaEucmPTD4cAYCOd5QXnvWf1d35XwR2MIWRUqhfOpLyynW\ndaybudQqXfON4Z+TUsJEOuCQXm7bTA/tR9NxvaNBIBzBj9YEtArgl8ciUQKBgG1Z\naNQ/oQQvXTVLJb4A9P0s2U5FmQCZAFhOGXcDNaiJT2+a1YR4Q41+ijJYpBEPo59B\nVvD9ECCrYZqgHrmE3MFqlr+5OgW6RvXfSMU1hHrA/M+CNW9mM6JeO+cOG2qTjqOe\nk2zdlhQCx5uluMJtd2+nM6QpZuiqEi9pdNKf/ugdAoGAP3lfo4mpZhw8P6vHAo4z\nwmzr/ONL/TAqk8RkR5W6FLmXBcZwPT85ETA0rk5b0MsQ3ocf31ZncJYpkDY/k78E\nr6tsvmSfi4esmLAXsVXE94N8iJndP+R7A7py9x6PWY8Iz+YG9MPyjVxDGItmC/EF\nLVPq6+7273TWQi7X7+X5gA0=\n-----END PRIVATE KEY-----\n"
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
        for (const t of tokens as string[]) {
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