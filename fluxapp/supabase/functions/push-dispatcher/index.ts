// supabase/functions/push-dispatcher/index.ts
import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const SUPABASE_URL = "https://ybzgbirvpaeagktcxica.supabase.co";
const SERVICE_ROLE_KEY = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InliemdiaXJ2cGFlYWdrdGN4aWNhIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc2OTU1MDQzOCwiZXhwIjoyMDg1MTI2NDM4fQ.5rloFL7QN0g3k0jl-4Ixy5Bn0tzu59gdUppJden5sRA";
const supabase = createClient(SUPABASE_URL, SERVICE_ROLE_KEY);

const serviceAccount = {
  project_id: "flux-app-776e4",
  client_email: "firebase-adminsdk-fbsvc@flux-app-776e4.iam.gserviceaccount.com",
  private_key: "-----BEGIN PRIVATE KEY-----\nMIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQCwoFSUhdGGWYYp\nfoQx0l1BFCJFELu010mSDbG5doGVJvLNL/CEF13OlhZAGW3vXOa3cct2Oyko5JXt\nBOShoVarCm75NIa9xGmpa89L445C09PMRSaXluwfgTpf36Gw01bEivFdV2phtxEo\nPINR5U3Z2WC/crMErCiGsFws3xMYGi0SvSTUfYW7rUnesliiLME8FtgbWIOCmfJU\nTZ66Y6yGpgYOg2uGjX4ZgDnXKVC1zAtQ4ftuqatwjqXjhcdMjGJy8f4h8xbksHGs\nfRjUbG8yD38Ajm+1Cmd3Lv3Cg4tQXQOnlNHJrrJNLoDKdBkx/Re0P0mWVT/JaOll\njesOwlQjAgMBAAECgf9OK/0Up7jGf2R8ut8M/1t87j3AghvH5kqCryBO7XHB/jzs\nRdcOUbXGTHh1Swn/1wbhAybyaw4hzRkpG2YkvjPjYIR3Sx1uwL13bQGvZjXluvI4\ntENBUGudpQDjbeBn/Z148s9kaTTDb4CsVfzvvjfGDGfFayUlf6e15W+BdFDYUYTu\n7zYjFWzgs/t2BW9Xm3XQtBsns4YS+S0TNMlllIdLbeXmjI5wQh6rMRhRflHk6Tcl\n0v7OTvKK/Dt4boFTrcZgpTeFCVr1zGAdvc0AtRd+5SEQraVe6+YGyOvhLbw3/f1F\nqRI5QYJp5BgVv17p8YGLc3BlNh94JGZrCVHKocECgYEA32P4dcftpJmWEllOIgdt\nvLdEkPyMTM7GdmwahBoC6oMTFGvAhQjTbzIy9qsWiWjmzxiGT1NSSKWMdFTxNgyC\nNTdd0GW/ZRsA37ddO+GcHo0wZl0Vj7qTLWU/BIkdjixLca+ox54GJLGGDFQ5gdr0\nIYbXGJVKfWjDv1IMo5XnGkMCgYEAymjL41Vt4aGPoArlKtQYVbmmkWJ31ZNGxAft\nKzPZf3j0R7UPGWP9rNFN7uZpy+bnqGcrN2JFqZUAt0V2kLNEAdWAsRf99MGrmAny\nyy1eg4ksAuMr0SWed2XFtbhii663ELiPLN8gOKIl1fIIm3XAduOPL6PB5xzhKcTO\n5eJE8KECgYEApZOz1Zkay6YLVg5bm11mOTqd19lZJJUfBSebf87H2orM2ZYEXJbu\nIL1UiQDG85KNgXLsGl/n3XDXamKLZ0RePpOLNaw08PvS6f8/W+MdlIeSGE1mbeIc\ntMkWrIX1Iiwyv1E0CMFYTFpIwVqsRVPFIBSR2ebOD6ZXcLegJqA1a4ECgYEAtilM\nXWMUCf0hylIj3sCUygnT24H4ATGTfXb4vmnic3OCvUo4tYwk0DRqY/ff/Q7pK8j1\nvtllgnJD+6y7QQzkxpXERR0ng/AMoz9I0AwbxFteTZbvZ0Ho9OGV5q5zmex6esTu\nrd59HBrp3Dr//hEiTp0Lzz8ckgeOqM2juoZBryECgYEAjhJlJLFc8ccIUhy5+rEi\nFuCSvOz3iBA8Z9pHhT3z8w2E1QdS3iSa8kiuqh4GffiAvdNIpUVg0FlXfH8J/2A5\nBI+AXbtWTvvcmLT36z61mnxYWGXvO60dlESOtdtqkNLOniNj5ueirZMRZrnWjLXX\nMEV5K3gLcwTDe0FWMiNiOXU=\n-----END PRIVATE KEY-----\n"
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

  console.log("Sending request to Google OAuth...");
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: jwt }),
  });

  const json = await res.json();
  console.log("Google OAuth response:", JSON.stringify(json));
  if (json.error) throw new Error(`Google Error: ${json.error_description || json.error}`);
  return json.access_token;
}

serve(async () => {
  console.log("Checking notifications...");
  try {
    const { data: list, error } = await supabase.from("notifications")
      .select("*")
      .is("sent_at", null)
      .is("error", null)
      .order("created_at")
      .limit(10);

    if (error) throw error;
    if (!list || list.length === 0) return new Response("Ok");

    console.log(`Found ${list.length} notifications`);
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