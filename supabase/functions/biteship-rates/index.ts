import {
  adminClient,
  corsHeaders,
  jsonResponse,
  requireUser,
  userClientForRequest,
} from "../_shared/midtrans.ts";

type CheckoutItem = {
  product_id: string;
  quantity: number;
  selected_size: string;
  selected_color: string;
};

function normalizedItems(value: unknown): CheckoutItem[] {
  if (!Array.isArray(value) || value.length < 1 || value.length > 50) {
    throw new Error("Checkout items are invalid");
  }
  const items = value.map((item) => {
    if (!item || typeof item !== "object") {
      throw new Error("Checkout item is invalid");
    }
    const row = item as Record<string, unknown>;
    const productId = typeof row.product_id === "string"
      ? row.product_id.trim()
      : "";
    const quantity = Number(row.quantity);
    if (!productId || !Number.isInteger(quantity) || quantity < 1 || quantity > 99) {
      throw new Error("Checkout item is invalid");
    }
    return {
      product_id: productId,
      quantity,
      selected_size: typeof row.selected_size === "string"
        ? row.selected_size
        : "",
      selected_color: typeof row.selected_color === "string"
        ? row.selected_color
        : "",
    };
  });
  const keys = new Set<string>();
  for (const item of items) {
    const key = `${item.product_id}\u0000${item.selected_size}\u0000${item.selected_color}`;
    if (keys.has(key)) throw new Error("Duplicate checkout item variant");
    keys.add(key);
  }
  return items.sort((left, right) =>
    left.product_id.localeCompare(right.product_id) ||
    left.selected_size.localeCompare(right.selected_size) ||
    left.selected_color.localeCompare(right.selected_color)
  );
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
    const user = await requireUser(userClient, request);
    const body = await request.json();
    const destinationPostalCode =
      typeof body.destination_postal_code === "string"
        ? body.destination_postal_code.trim()
        : "";
    if (!/^\d{5}$/.test(destinationPostalCode)) {
      return jsonResponse({ error: "A 5-digit destination postal code is required" }, 400);
    }
    const items = normalizedItems(body.items);
    const serviceClient = adminClient();
    const productIds = [...new Set(items.map((item) => item.product_id))];
    const { data: products, error: productError } = await serviceClient
      .from("products")
      .select("id, name, description, price, weight_grams, stock, is_active, available_sizes, available_colors")
      .in("id", productIds);
    if (productError) throw productError;
    const { data: variants, error: variantError } = await serviceClient
      .from("product_variants")
      .select("id, product_id, sku, selected_size, selected_color, stock, is_active")
      .in("product_id", productIds)
      .eq("is_active", true);
    if (variantError) throw variantError;

    const productById = new Map(
      (products ?? []).map((product) => [String(product.id), product]),
    );
    const variantByKey = new Map(
      (variants ?? []).map((variant) => [
        `${variant.product_id}\u0000${variant.selected_size}\u0000${variant.selected_color}`,
        variant,
      ]),
    );
    const requestItems = items.map((item) => {
      const product = productById.get(item.product_id);
      if (!product?.is_active) throw new Error("A product is unavailable");
      if (item.quantity > Number(product.stock)) {
        throw new Error(`Insufficient stock for ${product.name}`);
      }
      const sizes = Array.isArray(product.available_sizes)
        ? product.available_sizes as string[]
        : [];
      const colors = Array.isArray(product.available_colors)
        ? product.available_colors as string[]
        : [];
      if (
        (sizes.length > 0 && !sizes.includes(item.selected_size)) ||
        (colors.length > 0 && !colors.includes(item.selected_color))
      ) {
        throw new Error(`A selected variant is unavailable for ${product.name}`);
      }
      const variant = variantByKey.get(
        `${item.product_id}\u0000${item.selected_size}\u0000${item.selected_color}`,
      );
      if (!variant) {
        throw new Error(`A selected variant is unavailable for ${product.name}`);
      }
      if (item.quantity > Number(variant.stock)) {
        throw new Error(`Insufficient stock for SKU ${variant.sku}`);
      }
      return {
        name: String(product.name),
        description: String(product.description ?? "").slice(0, 200),
        sku: String(variant.sku),
        value: Number(product.price),
        weight: Number(product.weight_grams),
        quantity: item.quantity,
      };
    });

    const apiKey = Deno.env.get("BITESHIP_API_KEY")?.trim();
    const originPostalCode = Deno.env.get("BITESHIP_ORIGIN_POSTAL_CODE");
    if (!apiKey || !originPostalCode || !/^\d{5}$/.test(originPostalCode)) {
      throw new Error("Biteship secrets are not configured");
    }
    if (!apiKey.startsWith("biteship_test.")) {
      return jsonResponse({
        error: "Biteship rates require a Testing Mode API key",
      }, 412);
    }
    const couriers = Deno.env.get("BITESHIP_COURIERS") ??
      "jne,jnt,sicepat,anteraja,pos,tiki";
    const response = await fetch("https://api.biteship.com/v1/rates/couriers", {
      method: "POST",
      headers: {
        Authorization: apiKey,
        Accept: "application/json",
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        origin_postal_code: originPostalCode,
        destination_postal_code: destinationPostalCode,
        couriers,
        items: requestItems,
      }),
      signal: AbortSignal.timeout(15000),
    });
    const responseBody = await response.json().catch(() => null);
    if (!response.ok) {
      console.error("Biteship rate request failed", response.status);
      return jsonResponse({ error: "Shipping rates are temporarily unavailable" }, 502);
    }
    if (!responseBody || typeof responseBody !== "object") {
      throw new Error("Biteship returned an invalid response");
    }
    const pricing = (responseBody as Record<string, unknown>).pricing;
    if (!Array.isArray(pricing)) {
      throw new Error("Biteship rate response is missing pricing options");
    }

    const expiresAt = new Date(Date.now() + 10 * 60 * 1000).toISOString();
    const rows = pricing.flatMap((entry) => {
      if (!entry || typeof entry !== "object") return [];
      const rate = entry as Record<string, unknown>;
      const fee = Number(rate.price);
      const courierCode = String(rate.courier_code ?? "");
      const courierName = String(rate.courier_name ?? "");
      const serviceCode = String(rate.courier_service_code ?? "");
      const serviceName = String(rate.courier_service_name ?? "");
      const availableMethods =
        rate.available_collection_method ??
        rate.available_collection_methods;
      const preferredMethod = rate.collection_method;
      const collectionMethod = typeof preferredMethod === "string"
        ? preferredMethod
        : Array.isArray(availableMethods)
        ? availableMethods.includes("pickup")
          ? "pickup"
          : availableMethods.includes("drop_off")
          ? "drop_off"
          : "pickup"
        : typeof availableMethods === "string"
        ? availableMethods
        : "pickup";
      if (
        !Number.isSafeInteger(fee) || fee < 0 ||
        !courierCode || !courierName || !serviceCode || !serviceName ||
        !["pickup", "drop_off"].includes(collectionMethod)
      ) {
        return [];
      }
      return [{
        user_id: user.id,
        provider: "biteship",
        provider_quote_id: String(rate.id ?? crypto.randomUUID()),
        courier_code: courierCode,
        courier_name: courierName,
        service_code: serviceCode,
        service_name: serviceName,
        collection_method: collectionMethod,
        shipping_fee: fee,
        destination_postal_code: destinationPostalCode,
        items,
        provider_payload: {
          duration: rate.duration ?? null,
          type: rate.type ?? null,
        },
        expires_at: expiresAt,
      }];
    });
    if (rows.length === 0) {
      return jsonResponse({ error: "No shipping services are available for this address" }, 422);
    }

    const { data: savedQuotes, error: quoteError } = await serviceClient
      .from("shipping_quotes")
      .insert(rows)
      .select("id, courier_code, courier_name, service_code, service_name, shipping_fee, provider_payload, expires_at");
    if (quoteError) throw quoteError;
    return jsonResponse({ quotes: savedQuotes ?? [] });
  } catch (error) {
    console.error("Unable to calculate Biteship rates", error);
    const message = error instanceof Error ? error.message : "";
    const clientError = [
      "Checkout items are invalid",
      "Checkout item is invalid",
      "Duplicate checkout item variant",
      "A product is unavailable",
    ].includes(message) || message.startsWith("Insufficient stock") ||
      message.startsWith("A selected variant");
    return jsonResponse(
      { error: clientError ? message : "Unable to calculate shipping rates" },
      clientError ? 400 : 500,
    );
  }
});
