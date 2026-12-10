import {
  adminClient,
  corsHeaders,
  jsonResponse,
  requireUser,
  userClientForRequest,
} from "../_shared/midtrans.ts";

type JsonRecord = Record<string, unknown>;

function asRecord(value: unknown): JsonRecord | null {
  return value !== null && typeof value === "object"
    ? value as JsonRecord
    : null;
}

function requiredSecret(name: string): string {
  const value = Deno.env.get(name)?.trim();
  if (!value) throw new Error(`Missing Biteship configuration: ${name}`);
  return value;
}

function courierCategory(category: unknown): string {
  switch (String(category ?? "").toLowerCase()) {
    case "pakaian":
      return "fashion";
    case "elektronik":
      return "electronic";
    case "aksesori":
      return "collection";
    default:
      return "others";
  }
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders() });
  }
  if (request.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  let orderId = "";
  let shipmentClaimed = false;
  const serviceClient = adminClient();
  try {
    const userClient = userClientForRequest(request);
    const user = await requireUser(userClient, request);
    const isAdmin = await userClient.rpc("is_app_admin");
    if (isAdmin.error || isAdmin.data !== true) {
      return jsonResponse({ error: "Administrator access required" }, 403);
    }

    const body = asRecord(await request.json());
    orderId = typeof body?.order_id === "string" ? body.order_id.trim() : "";
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(orderId)) {
      return jsonResponse({ error: "A valid order ID is required" }, 400);
    }

    const apiKey = requiredSecret("BITESHIP_API_KEY");
    if (!apiKey.startsWith("biteship_test.")) {
      return jsonResponse({
        error: "Shipment booking is disabled: a Biteship Testing Mode API key is required",
      }, 412);
    }
    const originPostalCode = requiredSecret("BITESHIP_ORIGIN_POSTAL_CODE");
    const originName = requiredSecret("BITESHIP_ORIGIN_CONTACT_NAME");
    const originPhone = requiredSecret("BITESHIP_ORIGIN_PHONE");
    const originAddress = requiredSecret("BITESHIP_ORIGIN_ADDRESS");
    if (!/^[0-9]{5}$/.test(originPostalCode)) {
      throw new Error("Biteship origin postal code must contain five digits");
    }

    const { data: claim, error: claimError } = await userClient.rpc(
      "admin_claim_biteship_shipment",
      { p_order_id: orderId },
    );
    if (claimError) throw claimError;
    if (!claim || typeof claim !== "object") {
      throw new Error("Shipment claim returned an invalid response");
    }
    const claimData = claim as JsonRecord;
    if (claimData.claimed !== true) {
      return jsonResponse({
        state: claimData.state ?? "unknown",
        waybill_id: claimData.waybill_id ?? null,
        message: "Shipment has already been created or is waiting for its waybill",
      });
    }
    shipmentClaimed = true;

    const { data: order, error: orderError } = await serviceClient
      .from("orders")
      .select("id, user_id, order_code, status, payment_method, total, shipping_address, shipping_quote_id")
      .eq("id", orderId)
      .maybeSingle();
    if (orderError) throw orderError;
    if (!order) throw new Error("Order was not found");

    const { data: quote, error: quoteError } = await serviceClient
      .from("shipping_quotes")
      .select("courier_code, courier_name, service_code, service_name, collection_method")
      .eq("id", order.shipping_quote_id)
      .maybeSingle();
    if (quoteError) throw quoteError;
    if (!quote) throw new Error("Shipping quote was not found");

    const { data: items, error: itemsError } = await serviceClient
      .from("order_items")
      .select("product_name, unit_price, quantity, selected_size, selected_color, variant_sku, products!inner(category, weight_grams)")
      .eq("order_id", orderId);
    if (itemsError) throw itemsError;
    if (!items?.length) throw new Error("Order contains no items");

    const address = asRecord(order.shipping_address);
    const destinationName = String(
      address?.name ?? address?.recipient_name ?? "",
    ).trim();
    const destinationPhone = String(address?.phone ?? "").trim();
    const destinationAddress = String(address?.address ?? "").trim();
    const destinationPostalCode = String(address?.postal_code ?? "").trim();
    if (
      !destinationName || !destinationPhone || !destinationAddress ||
      !/^[0-9]{5}$/.test(destinationPostalCode)
    ) {
      throw new Error("Order recipient details are incomplete");
    }

    const profiles = await serviceClient
      .from("profiles")
      .select("email")
      .eq("id", order.user_id)
      .maybeSingle();
    const shipperEmail = profiles.data?.email;
    const biteshipPayload = {
      shipper_contact_name: originName,
      shipper_contact_phone: originPhone,
      ...(shipperEmail ? { shipper_contact_email: shipperEmail } : {}),
      origin_contact_name: originName,
      origin_contact_phone: originPhone,
      origin_address: originAddress,
      origin_postal_code: Number(originPostalCode),
      origin_collection_method: quote.collection_method ?? "pickup",
      destination_contact_name: destinationName,
      destination_contact_phone: destinationPhone,
      destination_address: destinationAddress,
      destination_postal_code: Number(destinationPostalCode),
      courier_company: quote.courier_code,
      courier_type: quote.service_code,
      delivery_type: "now",
      reference_id: claimData.reference_id,
      order_note: `TokoKita ${order.order_code}`,
      metadata: {
        tokokita_order_id: orderId,
        tokokita_order_code: order.order_code,
      },
      items: items.map((item) => {
        const product = asRecord(item.products);
        const variant = [
          item.selected_size ? `Ukuran ${item.selected_size}` : "",
          item.selected_color ? `Warna ${item.selected_color}` : "",
        ].filter(Boolean).join(", ");
        return {
          name: item.product_name,
          description: variant || item.variant_sku || item.product_name,
          sku: item.variant_sku,
          category: courierCategory(product?.category),
          value: Number(item.unit_price),
          quantity: Number(item.quantity),
          weight: Number(product?.weight_grams),
        };
      }),
    };

    const providerResponse = await fetch("https://api.biteship.com/v1/orders", {
      method: "POST",
      headers: {
        Authorization: apiKey,
        Accept: "application/json",
        "Content-Type": "application/json",
      },
      body: JSON.stringify(biteshipPayload),
      signal: AbortSignal.timeout(20000),
    });
    const providerBody = asRecord(
      await providerResponse.json().catch(() => null),
    );
    if (!providerResponse.ok || providerBody?.success === false) {
      const state = providerResponse.status >= 500 ? "manual_review" : "failed";
      await serviceClient
        .from("shipping_shipments")
        .update({
          state,
          error_message: `Biteship rejected shipment request (${providerResponse.status})`,
          last_event: providerBody ?? {},
        })
        .eq("order_id", orderId);
      return jsonResponse({
        error: state === "manual_review"
          ? "Biteship response is uncertain; check the provider dashboard before retrying"
          : "Biteship could not create the shipment",
      }, 502);
    }

    const courier = asRecord(providerBody?.courier);
    const waybillId = typeof courier?.waybill_id === "string"
      ? courier.waybill_id
      : null;
    const trackingId = typeof courier?.tracking_id === "string"
      ? courier.tracking_id
      : null;
    const biteshipOrderId = typeof providerBody?.id === "string"
      ? providerBody.id
      : null;
    if (!biteshipOrderId || !trackingId) {
      await serviceClient
        .from("shipping_shipments")
        .update({
          state: "manual_review",
          error_message: "Biteship created an order without required tracking identifiers",
          last_event: providerBody,
        })
        .eq("order_id", orderId);
      return jsonResponse({
        error: "Biteship response needs manual review before retrying",
      }, 502);
    }

    const courierCompany = String(courier?.company ?? quote.courier_name);
    const trackingUrl = typeof courier?.link === "string" &&
        courier.link.startsWith("https://")
      ? courier.link
      : null;
    const state = waybillId ? "booked" : "awaiting_waybill";
    const providerStatus = typeof providerBody?.status === "string"
      ? providerBody.status
      : "confirmed";
    const { error: saveShipmentError } = await serviceClient
      .from("shipping_shipments")
      .update({
        biteship_order_id: biteshipOrderId,
        tracking_id: trackingId,
        waybill_id: waybillId,
        courier_company: courierCompany,
        courier_type: String(courier?.type ?? quote.service_code),
        tracking_url: trackingUrl,
        provider_status: providerStatus,
        state,
        error_message: null,
        last_event: providerBody,
      })
      .eq("order_id", orderId);
    if (saveShipmentError) throw saveShipmentError;

    if (waybillId) {
      const { error: saveOrderError } = await serviceClient
        .from("orders")
        .update({
          status: "Dikirim",
          shipping_status: providerStatus,
          carrier: courierCompany,
          tracking_number: waybillId,
          tracking_url: trackingUrl,
          updated_at: new Date().toISOString(),
        })
        .eq("id", orderId)
        .eq("status", "Dikemas");
      if (saveOrderError) throw saveOrderError;
    }

    return jsonResponse({
      state,
      order_code: order.order_code,
      waybill_id: waybillId,
      message: waybillId
        ? "Testing shipment created; no courier pickup will occur"
        : "Testing shipment created; waiting for the courier waybill webhook",
    });
  } catch (error) {
    console.error("Unable to create Biteship shipment", error);
    if (shipmentClaimed && orderId) {
      await serviceClient
        .from("shipping_shipments")
        .update({
          state: "manual_review",
          error_message: "Shipment outcome is uncertain; verify before retrying",
        })
        .eq("order_id", orderId)
        .eq("state", "booking");
    }
    return jsonResponse({
      error: error instanceof Error
        ? error.message
        : "Unable to create Biteship shipment",
    }, 500);
  }
});
