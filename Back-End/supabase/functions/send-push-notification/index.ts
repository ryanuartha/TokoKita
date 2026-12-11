import {
  adminClient,
  corsHeaders,
  jsonResponse,
  requireUser,
  userClientForRequest,
} from "../_shared/midtrans.ts";

type ServiceAccount = {
  client_email: string;
  private_key: string;
  project_id: string;
};

function base64Url(value: Uint8Array | string): string {
  const bytes = typeof value === "string"
    ? new TextEncoder().encode(value)
    : value;
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary)
    .replaceAll("+", "-")
    .replaceAll("/", "_")
    .replace(/=+$/u, "");
}

function pemToBytes(pem: string): Uint8Array {
  const normalized = pem
    .replace("-----BEGIN PRIVATE KEY-----", "")
    .replace("-----END PRIVATE KEY-----", "")
    .replace(/\s+/gu, "");
  const binary = atob(normalized);
  return Uint8Array.from(binary, (character) => character.charCodeAt(0));
}

async function firebaseAccessToken(account: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = base64Url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const payload = base64Url(JSON.stringify({
    iss: account.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const signingInput = `${header}.${payload}`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToBytes(account.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(signingInput),
  );
  const assertion = `${signingInput}.${base64Url(new Uint8Array(signature))}`;
  const response = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok || typeof body.access_token !== "string") {
    throw new Error("Firebase access token could not be created");
  }
  return body.access_token;
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders() });
  }
  if (request.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  try {
    const userClient = userClientForRequest(request);
    await requireUser(userClient, request);
    const { data: isAdmin, error: adminError } = await userClient.rpc(
      "is_app_admin",
    );
    if (adminError) throw adminError;
    if (isAdmin !== true) {
      return jsonResponse({ error: "Administrator access required" }, 403);
    }

    const body = await request.json();
    const userId =
      typeof body.user_id === "string" ? body.user_id.trim() : "";
    const title = typeof body.title === "string" ? body.title.trim() : "";
    const notificationBody =
      typeof body.body === "string" ? body.body.trim() : "";
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(userId) ||
      title.length < 2 ||
      notificationBody.length < 2) {
      return jsonResponse({ error: "Invalid push notification payload" }, 400);
    }

    const rawAccount = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON");
    if (!rawAccount) throw new Error("Firebase service account is not configured");
    const account = JSON.parse(rawAccount) as ServiceAccount;
    if (!account.client_email || !account.private_key || !account.project_id) {
      throw new Error("Firebase service account is invalid");
    }

    const { data: tokens, error: tokenError } = await adminClient()
      .from("push_tokens")
      .select("token")
      .eq("user_id", userId)
      .eq("enabled", true);
    if (tokenError) throw tokenError;
    if (!tokens || tokens.length === 0) {
      return jsonResponse({ sent: 0 });
    }

    const accessToken = await firebaseAccessToken(account);
    let sent = 0;
    for (const item of tokens) {
      const response = await fetch(
        `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(account.project_id)}/messages:send`,
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${accessToken}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            message: {
              token: item.token,
              notification: { title, body: notificationBody },
              data: body.data && typeof body.data === "object"
                ? Object.fromEntries(
                  Object.entries(body.data).map(([key, value]) => [
                    key,
                    String(value),
                  ]),
                )
                : {},
              android: { priority: "high" },
            },
          }),
        },
      );
      if (response.ok) {
        sent++;
      } else {
        const responseBody = await response.json().catch(() => ({}));
        console.error("FCM delivery failed", response.status, responseBody);
      }
    }
    return jsonResponse({ sent });
  } catch (error) {
    console.error("Unable to send push notification", error);
    return jsonResponse({ error: "Unable to send push notification" }, 500);
  }
});
