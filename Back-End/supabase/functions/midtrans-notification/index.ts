import {
  adminClient,
  corsHeaders,
  jsonResponse,
  midtransServerKey,
  processNotification,
} from "../_shared/midtrans.ts";

async function sha512(value: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    "SHA-512",
    new TextEncoder().encode(value),
  );
  return Array.from(new Uint8Array(digest))
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
}

function constantTimeEqual(left: string, right: string): boolean {
  if (left.length !== right.length) return false;
  let difference = 0;
  for (let index = 0; index < left.length; index++) {
    difference |= left.charCodeAt(index) ^ right.charCodeAt(index);
  }
  return difference === 0;
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders() });
  }
  if (request.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  try {
    const notification = await request.json();
    const orderCode =
      typeof notification.order_id === "string" ? notification.order_id : "";
    const statusCode =
      typeof notification.status_code === "string"
        ? notification.status_code
        : String(notification.status_code ?? "");
    const grossAmount =
      typeof notification.gross_amount === "string"
        ? notification.gross_amount
        : String(notification.gross_amount ?? "");
    const signature =
      typeof notification.signature_key === "string"
        ? notification.signature_key.toLowerCase()
        : "";
    const expected = await sha512(
      `${orderCode}${statusCode}${grossAmount}${midtransServerKey()}`,
    );
    if (!signature || !constantTimeEqual(signature, expected)) {
      return jsonResponse({ error: "Invalid Midtrans signature" }, 401);
    }

    const amount = Math.round(Number(grossAmount));
    if (!orderCode || !Number.isSafeInteger(amount)) {
      return jsonResponse({ error: "Invalid payment notification" }, 400);
    }
    const status = String(notification.transaction_status ?? "");
    if (
      !["settlement", "capture", "pending", "expire", "cancel", "deny", "failure", "refund"]
        .includes(status)
    ) {
      return jsonResponse({ error: "Unsupported payment status" }, 400);
    }
    const fraudStatus =
      typeof notification.fraud_status === "string"
        ? notification.fraud_status
        : undefined;
    const appliedStatus = await processNotification(adminClient(), {
      order_id: orderCode,
      transaction_status: status,
      payment_type: typeof notification.payment_type === "string"
        ? notification.payment_type
        : undefined,
      transaction_id: typeof notification.transaction_id === "string"
        ? notification.transaction_id
        : undefined,
      gross_amount: amount,
      fraud_status: fraudStatus,
    });
    return jsonResponse({ received: true, status: appliedStatus });
  } catch (error) {
    console.error("Unable to handle Midtrans notification", error);
    return jsonResponse({ error: "Unable to handle payment notification" }, 500);
  }
});
