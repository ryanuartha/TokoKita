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
    if (!order || order.status !== "Belum Bayar") {
      return jsonResponse({ error: "Order is not cancellable" }, 409);
    }

    const { data: payment, error: paymentError } = await adminClient()
      .from("midtrans_payments")
      .select("transaction_id")
      .eq("order_id", order.id)
      .maybeSingle();
    if (paymentError) throw paymentError;

    const result = await midtransFetch(
      `/v2/${encodeURIComponent(order.order_code)}/cancel`,
      { method: "POST", body: JSON.stringify({}) },
    );
    const statusValue = String(result.transaction_status ?? "");
    if (!["cancel", "cancelled", "expire"].includes(statusValue)) {
      return jsonResponse({ error: "Midtrans has not cancelled this payment" }, 409);
    }

    const status = await processNotification(adminClient(), {
      order_id: order.order_code,
      transaction_status: statusValue === "cancelled" ? "cancel" : statusValue,
      transaction_id:
        typeof result.transaction_id === "string"
          ? result.transaction_id
          : typeof payment?.transaction_id === "string"
          ? payment.transaction_id
          : undefined,
      payment_type: typeof result.payment_type === "string"
        ? result.payment_type
        : undefined,
      gross_amount: Math.round(Number(result.gross_amount ?? order.total)),
    });
    return jsonResponse({ status });
  } catch (error) {
    console.error("Unable to cancel Midtrans transaction", error);
    return jsonResponse({ error: "Unable to cancel payment" }, 500);
  }
});
