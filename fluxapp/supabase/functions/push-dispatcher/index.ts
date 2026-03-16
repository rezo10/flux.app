// supabase/functions/push-dispatcher/index.ts
import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

// ——— Supabase ayarların ———
const SUPABASE_URL = "https://ybzgbirvpaeagktcxica.supabase.co";
const SERVICE_ROLE_KEY =
  "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InliemdiaXJ2cGFlYWdrdGN4aWNhIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc2OTU1MDQzOCwiZXhwIjoyMDg1MTI2NDM4fQ.5rloFL7QN0g3k0jl-4Ixy5Bn0tzu59gdUppJden5sRA";

const supabase = createClient(SUPABASE_URL, SERVICE_ROLE_KEY);

// ——— BURAYI JSON DOSYANDAN DOLDURMAN GEREKİYOR ———
// C:\Users\user\Desktop\FLUX HAKKINDA\flux-app-melih-firebase-adminsdk-....json
// içinden şu üç alanı al:
//  "project_id", "client_email", "private_key"
const serviceAccount = {
  project_id: "flux-app-776e4",
  client_email: "firebase-adminsdk-fbsvc@flux-app-776e4.iam.gserviceaccount.com",
  private_key: `-----BEGIN PRIVATE KEY-----\nMIIEvwIBADANBgkqhkiG9w0BAQEFAASCBKkwggSlAgEAAoIBAQC94bxNmtuDzDyd\ntGGnKYnGp3K7I4KnyM/3lqe+oBkxV3dyJnPCLmduYkSBZCp86W5ZirHYBB3JQk1q\n+hje1HOaBzDU2oftRcb3LqzDX5JlK5GSR8HFr2QgkgfH/cBCzKNHSHY/8uHdoHEp\nj++s0OGjhILMjrOEJ9Md4AmpYhgFMKtFFw/4o66lRbmRqU8B026Yl9Oj5HaNmNsM\ngEyz/K/S9mQxwcROPv2Xuo41WomanTJCLQhEcVbWZwykG9kxhp+G1ktvrDDCHWty\nzIfWNYkmtt5pWPAkwxnOspIzJN1TnNLfoUe20temU/sqEco2Nq4J48PxsGB6KZWH\netQPRh1lAgMBAAECggEABXx/fJg1cKrcHda6U0JkaEs/yc/bmj33i6jnIAn6WF41\nhbnoh9Xf6AT/rjkRmjTYxaO315eSMGsRl2jyWC6Nct1I0v7U2W1LSP/oqXzPhcv7\nDjMzvS1qvZ8tNDaCfDDnTx9f8qE8V0iSuczzyPZAbWv/fH9rXpg+UG4VUWHTyFiO\nyWenBXcZymBHKq84mxpvL5ZtguqqKFW4Z9+5VKiZpHfmZzY+c4Tnh8H821ZjckkY\nVep5VCpwdfoPpuxQSXH7rq8e4214ij5Qd/T2BLdQyCxBPuBTBUMP8SkIIPLIOG9k\nvRf3M1+4LSSrWiOwhNlKmxolM5LlyLtxLrPfoGF+gQKBgQDuWZgtjbwNZ1xxA95q\n4U42pB1V/RZE61LXBET6Mpt/WuBd6zg3CV1YWVl3gs28qFY4wGQT65YtVncbw9sG\nBQ63RiuvtSuNvc/71EsQOtqesd81umjy/FiqTQXwxN+Hvf7qqnnamv7DVwqwH4Vz\nnBu70WicYwZxVVZUfXSb6jPQ5QKBgQDL8VQVSm48lQugxczhOLnQldyMizxpWy2j\nG7dBduCxPilDCoZ86K0vCkhD4xADMRdtL5z2BKOxcrU3PCq3BLrmnnMfyI8hH5BL\nVuKhKolA78u9NwuVEd9RBi2/DVOhd1czL3WkEGGwCYwf1sZWXxiwFJNnOe3gdTNu\n5S0we7bSgQKBgQDX/Y7e8QrR5rGppITgvA2BjJUdAD029T1bpf3P8R5ieXrLAUYu\n8aiKUGW33GwOI0oHIalPN/UeXrWPDpwjR1//i3I5RucSCkk4fzgKnBrTJoMMkEFc\nuHqs0SGp/u5Fd1JTW2sTQ9PMNstzsQzhKD0lpW20EjSbbWbPJ+UNCV4tVQKBgQCg\n2xCx1koKeJh6T2kgfyh4L6uMIsocYzEkxFiPRt9EjT3oReX7oV3vi1GiUfawPck3\ncmV/2frunAX4sfkS76Um/vTYrczOmGGsOrR339/wGvL8o+z7v+P+uTvdw/ohkcpy\ncc19APq76VvfRPyc5VbIkwIMWjGYZ3iQ0CwLYJi7gQKBgQCcKFKkxB124b5erWeH\n6gn3WSISxOKJI/+aq1vzoCaruAV2PSOmQ4nY1O/Rg0SUwXfXbmQ9ByE6+/14+93S\nHvSriPZBkozPcdXjATt0Ow+A+rORWDZjq+wSFtiqHTE39Xgty1utjWoCI1Rdhnrf\nqvIqkq7DjFMWwNOFJNP7fn7kDA==\n-----END PRIVATE KEY-----\n`,
} as const;

// -------------------------------------------------
// Aşağıdaki kodu değiştirmene gerek yok
// -------------------------------------------------

function base64UrlEncode(input: Uint8Array | string): string {
  let str =
    typeof input === "string"
      ? btoa(input)
      : btoa(String.fromCharCode(...input));
  return str.replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const b64 = pem
    .replace(/-----BEGIN PRIVATE KEY-----/g, "")
    .replace(/-----END PRIVATE KEY-----/g, "")
    .replace(/\s+/g, "");
  const binary = atob(b64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes.buffer;
}

async function getAccessToken(): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = {
    alg: "RS256",
    typ: "JWT",
  };
  const payload = {
    iss: serviceAccount.client_email,
    sub: serviceAccount.client_email,
    aud: "https://oauth2.googleapis.com/token",
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    iat: now,
    exp: now + 3600,
  };

  const enc = new TextEncoder();
  const headerB64 = base64UrlEncode(enc.encode(JSON.stringify(header)));
  const payloadB64 = base64UrlEncode(enc.encode(JSON.stringify(payload)));
  const unsigned = `${headerB64}.${payloadB64}`;

  const keyData = pemToArrayBuffer(serviceAccount.private_key);
  const key = await crypto.subtle.importKey(
    "pkcs8",
    keyData,
    {
      name: "RSASSA-PKCS1-v1_5",
      hash: "SHA-256",
    },
    false,
    ["sign"],
  );

  const signature = new Uint8Array(
    await crypto.subtle.sign(
      "RSASSA-PKCS1-v1_5",
      key,
      enc.encode(unsigned),
    ),
  );
  const sigB64 = base64UrlEncode(signature);
  const jwt = `${unsigned}.${sigB64}`;

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });

  if (!res.ok) {
    const text = await res.text();
    throw new Error(`Token error: ${res.status} ${text}`);
  }

  const json = await res.json();
  if (!json.access_token) {
    throw new Error("No access_token in response");
  }
  return json.access_token as string;
}

async function sendFcmToTokens(
  tokens: string[],
  title: string,
  body: string,
  data: Record<string, string>,
) {
  if (!tokens.length) return;
  const accessToken = await getAccessToken();

  for (const token of tokens) {
    const message = {
      message: {
        token,
        notification: { title, body },
        data,
        android: {
          priority: "high",
          notification: {
            channelId: "flux_channel",
            sound: "default",
          },
        },
        apns: {
          payload: {
            aps: {
              alert: { title, body },
              sound: "default",
              badge: 1,
              "content-available": 1,
            },
          },
        },
      },
    };

    const res = await fetch(
      `https://fcm.googleapis.com/v1/projects/${serviceAccount.project_id}/messages:send`,
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${accessToken}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify(message),
      },
    );

    if (!res.ok) {
      const text = await res.text();
      console.error("FCM error", res.status, text);
    }
  }
}

async function buildNotificationMessage(n: any) {
  const eventType = n.event_type as string;
  const payload = n.payload as any;

  let title = "Bildirim";
  let body = "Flux'ta yeni bir hareket var.";
  const data: Record<string, string> = {
    event_type: eventType,
    notification_id: n.id,
  };

  if (eventType === "dm_message") {
    const { data: profile } = await supabase
      .from("profiles")
      .select("nickname")
      .eq("id", payload.sender_id)
      .maybeSingle();

    const senderName =
      (profile?.nickname as string | null) ?? "Bir kullanıcı";
    title = "Yeni direkt mesaj";
    body = `${senderName}: ${payload.content_preview ?? ""}`.slice(0, 120);
    data.room_id = payload.room_id ?? "";
    data.sender_id = payload.sender_id ?? "";
  } else if (eventType === "community_reply") {
    const { data: comm } = await supabase
      .from("communities")
      .select("name, model, brand")
      .eq("id", payload.community_id)
      .maybeSingle();

    const name = (comm?.model as string | null)
      ?? (comm?.name as string | null)
      ?? "Topluluk";

    const { data: replier } = await supabase
      .from("profiles")
      .select("nickname")
      .eq("id", payload.replier_id)
      .maybeSingle();

    const replierName =
      (replier?.nickname as string | null) ?? "Bir kullanıcı";

    title = "Toplulukta mesajına yanıt var";
    body = `${replierName}, ${name} içinde mesajına yanıt verdi.`;

    data.community_id = payload.community_id ?? "";
    data.message_id = payload.message_id ?? "";
    data.reply_to_message_id = payload.reply_to_message_id ?? "";
  } else if (eventType === "post_comment_batch") {
    const { data: post } = await supabase
      .from("posts")
      .select("title, content")
      .eq("id", payload.post_id)
      .maybeSingle();

    const rawTitle =
      (post?.title as string | null)
      ?? (post?.content as string | null)
      ?? "Tartışman";

    const snippet =
      rawTitle.length > 40 ? rawTitle.slice(0, 37) + "..." : rawTitle;

    const commentCount = payload.comment_count ?? 0;

    title = "Tartışmana yeni yorumlar var";
    body = `“${snippet}” için toplam ${commentCount} yorum oldu.`;

    data.post_id = payload.post_id ?? "";
  } else if (eventType === "news_published") {
    const newsTitle = (payload.title as string | null) ?? "Yeni haber";
    const snippet = newsTitle.length > 50 ? newsTitle.slice(0, 47) + "..." : newsTitle;
    title = "📰 Yeni Haber";
    body = snippet;
    data.news_id = payload.news_id ?? "";

  } else if (eventType === "popular_discussion_changed") {
    title = "🔥 Gündem değişti, hemen göz at!";
    body = typeof payload.topic === "string" && payload.topic.trim().length > 0
      ? payload.topic
      : "Popüler tartışmada yeni bir konu konuşuluyor, sohbete dahil ol!";
    data.community_id = payload.community_id ?? "";

  } else if (eventType === "support_new_ticket") {
    const { data: comm } = await supabase
      .from("communities")
      .select("name, model, brand")
      .eq("id", payload.community_id)
      .maybeSingle();

    const name = (comm?.model as string | null)
      ?? (comm?.name as string | null)
      ?? "Topluluk";

    title = "Yeni destek talebi";
    body = `${name} destek kanalında yeni bir talep açıldı.`;

    data.community_id = payload.community_id ?? "";
    data.support_post_id = payload.support_post_id ?? "";
  } else if (eventType === "support_new_comment") {
    const { data: ticket } = await supabase
      .from("support_posts")
      .select("title")
      .eq("id", payload.support_post_id)
      .maybeSingle();

    const ticketTitle = (ticket?.title as string | null) ?? "Destek talebin";
    const snippet = ticketTitle.length > 40 ? ticketTitle.slice(0, 37) + "..." : ticketTitle;

    title = "Destek talebine yeni yorum var";
    body = `“${snippet}” başlıkı destek talebine bir yanıt verildi.`;

    data.community_id = payload.community_id ?? "";
    data.support_post_id = payload.support_post_id ?? "";
  }

  return { title, body, data };
}

serve(async () => {
  try {
    const { data: notifications, error } = await supabase
      .from("notifications")
      .select("*")
      .is("sent_at", null)
      .order("created_at", { ascending: true })
      .limit(20);

    if (error) {
      console.error("Fetch notifications error:", error);
      return new Response("DB error", { status: 500 });
    }

    if (!notifications || notifications.length === 0) {
      return new Response("No pending notifications", { status: 200 });
    }

    for (const n of notifications) {
      try {
        const { title, body, data } = await buildNotificationMessage(n);

        const { data: tokensData, error: tokensError } = await supabase
          .from("user_fcm_tokens")
          .select("fcm_token")
          .eq("user_id", n.user_id);

        if (tokensError) throw tokensError;

        const tokens = (tokensData ?? [])
          .map((row: any) => row.fcm_token as string)
          .filter((t: string) => t && t.length > 0);

        if (!tokens.length) {
          await supabase
            .from("notifications")
            .update({
              sent_at: new Date().toISOString(),
              error: "No FCM tokens for user",
            })
            .eq("id", n.id);
          continue;
        }

        await sendFcmToTokens(tokens, title, body, data);

        await supabase
          .from("notifications")
          .update({
            sent_at: new Date().toISOString(),
            error: null,
          })
          .eq("id", n.id);
      } catch (e) {
        console.error("Error processing notification", n.id, e);
        await supabase
          .from("notifications")
          .update({
            error: String(e),
          })
          .eq("id", n.id);
      }
    }

    return new Response("Processed notifications", { status: 200 });
  } catch (e) {
    console.error("Unhandled error:", e);
    return new Response("Server error", { status: 500 });
  }
});