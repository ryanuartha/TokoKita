import {
  adminClient,
  corsHeaders,
  jsonResponse,
  midtransFetch,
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
      .select("id, order_code, user_id, payment_method, total, status, shipping_address")
      .eq("order_code", orderCode)
      .eq("user_id", user.id)
      .maybeSingle();
    if (orderError) throw orderError;
    if (!order || order.status !== "Belum Bayar") {
      return jsonResponse({ error: "Order is not payable" }, 409);
    }

    const paymentMethods: Record<string, string[]> = {
      "GoPay / QRIS": ["gopay", "qris"],
      "Transfer Bank BCA": ["bca_va"],
      "Kartu Kredit / Debit": ["credit_card"],
    };
    const enabledPayments = paymentMethods[order.payment_method];
    if (!enabledPayments) {
      return jsonResponse({ error: "Unsupported online payment method" }, 400);
    }

    const serviceClient = adminClient();
    const { data: existingPayment, error: paymentError } = await serviceClient
      .from("midtrans_payments")
      .select("status, snap_token, redirect_url, gross_amount")
      .eq("order_id", order.id)
      .maybeSingle();
    if (paymentError) throw paymentError;
    if (existingPayment?.status && existingPayment.status !== "pending") {
      return jsonResponse({ error: "This payment session is no longer active" }, 409);
    }
    if (existingPayment?.redirect_url && existingPayment.snap_token) {
      return jsonResponse({
        snap_token: existingPayment.snap_token,
        redirect_url: existingPayment.redirect_url,
      });
    }

    const address =
      order.shipping_address && typeof order.shipping_address === "object"
        ? order.shipping_address as Record<string, unknown>
        : {};
    const customerDetails: Record<string, unknown> = {
      first_name: String(address.name ?? ""),
      email: user.email ?? "",
    };
    if (address.phone) customerDetails.phone = String(address.phone);

    const transaction = await midtransFetch("/snap/v1/transactions", {
      method: "POST",
      body: JSON.stringify({
        transaction_details: {
          order_id: order.order_code,
          gross_amount: order.total,
        },
        customer_details: customerDetails,
        enabled_payments: enabledPayments,
      }),
    });
    const snapToken =
      typeof transaction.token === "string" ? transaction.token : "";
    const redirectUrl =
      typeof transaction.redirect_url === "string" ? transaction.redirect_url : "";
    if (!snapToken || !redirectUrl) {
      throw new Error("Midtrans returned an incomplete Snap session");
    }

    const { error: saveError } = await serviceClient
      .from("midtrans_payments")
      .upsert(
        {
          order_id: order.id,
          order_code: order.order_code,
          snap_token: snapToken,
          redirect_url: redirectUrl,
          status: "pending",
          gross_amount: order.total,
        },
        { onConflict: "order_id", ignoreDuplicates: true },
      );
    if (saveError) throw saveError;
    const { error: updateError } = await serviceClient
      .from("midtrans_payments")
      .update({ snap_token: snapToken, redirect_url: redirectUrl })
      .eq("order_id", order.id);
    if (updateError) throw updateError;

    return jsonResponse({ snap_token: snapToken, redirect_url: redirectUrl });
  } catch (error) {
    console.error("Unable to create Snap transaction", error);
    return jsonResponse({ error: "Unable to prepare Midtrans payment" }, 500);
  }
});
