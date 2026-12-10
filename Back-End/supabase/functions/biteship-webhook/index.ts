import { adminClient, corsHeaders, jsonResponse } from "../_shared/midtrans.ts";

const signatureHeader = "x-tokokita-biteship-secret";

function equalSecret(actual: string, expected: string): boolean {
  let difference = actual.length ^ expected.length;
  const length = Math.max(actual.length, expected.length);
  for (let index = 0; index < length; index++) {
    difference |= (actual.charCodeAt(index) || 0) ^
      (expected.charCodeAt(index) || 0);
  }
  return difference === 0;
}

async function digest(value: string): Promise<string> {
  const bytes = new TextEncoder().encode(value);
  const hash = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(hash), (byte) =>
    byte.toString(16).padStart(2, "0")
  ).join("");
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders() });
  }
  if (request.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  const expectedSecret = Deno.env.get("BITESHIP_WEBHOOK_SECRET");
  const providedSecret = request.headers.get(signatureHeader);
  if (
    !expectedSecret ||
    !providedSecret ||
    !equalSecret(providedSecret, expectedSecret)
  ) {
    return jsonResponse({ error: "Webhook authentication failed" }, 401);
  }

  const rawBody = await request.text();
  if (!rawBody.trim()) {
    return jsonResponse({ received: true });
  }
  if (rawBody.length > 65536) {
    return jsonResponse({ error: "Webhook payload is too large" }, 413);
  }

  let payload: Record<string, unknown>;
  try {
    const parsed: unknown = JSON.parse(rawBody);
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      return jsonResponse({ error: "Webhook payload must be an object" }, 400);
    }
    payload = parsed as Record<string, unknown>;
  } catch {
    return jsonResponse({ error: "Webhook payload is invalid JSON" }, 400);
  }

  const deliveryId = request.headers.get("x-biteship-delivery-id") ??
    await digest(rawBody);
  try {
    const { data, error } = await adminClient().rpc(
      "apply_biteship_webhook_event",
      {
        p_delivery_id: deliveryId,
        p_payload: payload,
      },
    );
    if (error) {
      console.error("Unable to apply Biteship webhook", error.message);
      return jsonResponse({ error: "Webhook could not be applied" }, 500);
    }
    return jsonResponse({ received: true, duplicate: data === false });
  } catch (error) {
    console.error("Unable to process Biteship webhook", error);
    return jsonResponse({ error: "Webhook could not be applied" }, 500);
  }
});
