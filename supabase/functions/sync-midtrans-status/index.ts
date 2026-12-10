import {
  adminClient,
  corsHeaders,
  jsonResponse,
  midtransFetch,
  processNotification,
  requireUser,
  userClientForRequest,
} from "../_shared/midtrans.ts";

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders() });
  }
  if (request.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  try {
    const userClient = userClientForRequest(request);
    const user = await requireUser(userClient, request);
    const body = await request.json();
    const orderCode =
      typeof body.order_code === "string" ? body.order_code.trim() : "";
    if (!orderCode) return jsonResponse({ error: "Order code is required" }, 400);

    const { data: order, error: orderError } = await userClient
      .from("orders")
      .select("id, order_code, total, status, payment_method")
      .eq("order_code", orderCode)
      .eq("user_id", user.id)
      .maybeSingle();
    if (orderError) throw orderError;
    if (!order || order.payment_method === "COD (Bayar di Tempat)") {
      return jsonResponse({ error: "Online payment order not found" }, 404);
    }
    if (order.status !== "Belum Bayar") {
      return jsonResponse({ status: order.status });
    }

    const result = await midtransFetch(
      `/v2/${encodeURIComponent(order.order_code)}/status`,
      { method: "GET" },
    );
    const grossAmount = Math.round(Number(result.gross_amount));
    if (!Number.isSafeInteger(grossAmount)) {
      throw new Error("Midtrans returned an invalid payment amount");
    }
    const status = await processNotification(adminClient(), {
      order_id: order.order_code,
      transaction_status: String(result.transaction_status ?? ""),
      payment_type: typeof result.payment_type === "string"
        ? result.payment_type
        : undefined,
      transaction_id: typeof result.transaction_id === "string"
        ? result.transaction_id
        : undefined,
      gross_amount: grossAmount,
      fraud_status: typeof result.fraud_status === "string"
        ? result.fraud_status
        : undefined,
    });
    return jsonResponse({ status });
  } catch (error) {
    console.error("Unable to synchronize Midtrans status", error);
    return jsonResponse({ error: "Unable to verify payment status" }, 500);
  }
});
