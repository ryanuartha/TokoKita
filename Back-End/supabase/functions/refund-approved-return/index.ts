import {
  adminClient,
  corsHeaders,
  jsonResponse,
  midtransFetch,
  requireUser,
  userClientForRequest,
} from "../_shared/midtrans.ts";

const refundablePaymentTypes = new Set([
  "credit_card",
  "gopay",
  "qris",
  "shopeepay",
  "dana",
  "ovo",
  "kredivo",
  "akulaku",
]);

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
    const returnRequestId =
      typeof body.return_request_id === "string"
        ? body.return_request_id.trim()
        : "";
    if (!returnRequestId) {
      return jsonResponse({ error: "Return request ID is required" }, 400);
    }

    const serviceClient = adminClient();
    const { data: returnRequest, error: returnError } = await serviceClient
      .from("return_requests")
      .select("id, order_id, reason, status")
      .eq("id", returnRequestId)
      .maybeSingle();
    if (returnError) throw returnError;
    if (!returnRequest) {
      return jsonResponse({ error: "Return request not found" }, 404);
    }
    if (returnRequest.status === "Refund Selesai") {
      return jsonResponse({ status: returnRequest.status });
    }
    if (returnRequest.status !== "Disetujui (Menunggu Refund)") {
      return jsonResponse({ error: "Return request is not approved" }, 409);
    }

    const { data: order, error: orderError } = await serviceClient
      .from("orders")
      .select("id, order_code, total")
      .eq("id", returnRequest.order_id)
      .maybeSingle();
    if (orderError) throw orderError;
    if (!order) return jsonResponse({ error: "Order not found" }, 404);

    const transaction = await midtransFetch(
      `/v2/${encodeURIComponent(order.order_code)}/status`,
      { method: "GET" },
    );
    const paymentType = String(transaction.payment_type ?? "");
    const transactionStatus = String(transaction.transaction_status ?? "");
    const grossAmount = Math.round(Number(transaction.gross_amount));
    if (!refundablePaymentTypes.has(paymentType)) {
      return jsonResponse(
        { error: "This payment method does not support automated refunds" },
        409,
      );
    }
    if (!Number.isSafeInteger(grossAmount) || grossAmount !== order.total) {
      return jsonResponse(
        { error: "Midtrans transaction is not eligible for refund" },
        409,
      );
    }

    let refund: Record<string, unknown>;
    if (
      transactionStatus === "refund" &&
      Math.round(Number(transaction.refund_amount ?? 0)) === order.total
    ) {
      refund = {
        status_code: "200",
        transaction_status: "refund",
        refund_amount: order.total,
      };
    } else {
      if (
        !["settlement", "capture"].includes(transactionStatus) ||
        transactionStatus === "capture" &&
          transaction.fraud_status !== "accept"
      ) {
        return jsonResponse(
          { error: "Midtrans transaction is not eligible for refund" },
          409,
        );
      }
      refund = await midtransFetch(
        `/v2/${encodeURIComponent(order.order_code)}/refund`,
        {
          method: "POST",
          body: JSON.stringify({
            refund_key: `TokoKita-${returnRequest.id}`,
            amount: order.total,
            reason: String(returnRequest.reason).slice(0, 255),
          }),
        },
      );
    }
    if (
      String(refund.status_code ?? "") !== "200" ||
      !["refund", "partial_refund"].includes(
        String(refund.transaction_status ?? ""),
      ) ||
      Math.round(Number(refund.refund_amount ?? order.total)) !== order.total
    ) {
      return jsonResponse({ error: "Midtrans did not confirm the full refund" }, 409);
    }

    const { error: paymentUpdateError } = await serviceClient.rpc(
      "process_midtrans_notification",
      {
        p_order_code: order.order_code,
        p_transaction_status: "refund",
        p_payment_type: paymentType,
        p_transaction_id: String(transaction.transaction_id ?? ""),
        p_gross_amount: grossAmount,
        p_fraud_status: typeof transaction.fraud_status === "string"
          ? transaction.fraud_status
          : null,
      },
    );
    if (paymentUpdateError) throw paymentUpdateError;

    const { data: markedReturn, error: markError } = await serviceClient
      .from("return_requests")
      .update({ status: "Refund Selesai" })
      .eq("id", returnRequest.id)
      .eq("status", "Disetujui (Menunggu Refund)")
      .select("id")
      .maybeSingle();
    if (markError) throw markError;
    if (markedReturn == null) {
      throw new Error("Refund was accepted but return status was not updated");
    }
    return jsonResponse({ status: "Refund Selesai" });
  } catch (error) {
    console.error("Unable to refund approved return", error);
    return jsonResponse({ error: "Unable to process approved refund" }, 500);
  }
});
