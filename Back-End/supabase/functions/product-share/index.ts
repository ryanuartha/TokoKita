import { adminClient, corsHeaders } from "../_shared/midtrans.ts";

function escapeHtml(value: string): string {
  return value
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#039;");
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders() });
  }
  if (request.method !== "GET") {
    return new Response("Method not allowed", { status: 405 });
  }

  const url = new URL(request.url);
  const productId = url.searchParams.get("id")?.trim() ?? "";
  if (!/^[A-Za-z0-9_-]{1,80}$/.test(productId)) {
    return new Response("Produk tidak ditemukan", { status: 404 });
  }

  try {
    const { data: product, error } = await adminClient()
      .from("products")
      .select("id, name, description, image_path, price")
      .eq("id", productId)
      .eq("is_active", true)
      .maybeSingle();
    if (error) throw error;
    if (!product) {
      return new Response("Produk tidak ditemukan", { status: 404 });
    }

    const title = escapeHtml(product.name);
    const description = escapeHtml(product.description || "");
    const image = escapeHtml(product.image_path || "");
    const appLink = `id.tokokita.app://product/${encodeURIComponent(product.id)}`;
    const html = `<!doctype html>
<html lang="id">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${title} • TokoKita</title>
  <meta name="description" content="${description}">
  <meta property="og:title" content="${title}">
  <meta property="og:description" content="${description}">
  ${image ? `<meta property="og:image" content="${image}">` : ""}
  <meta property="og:type" content="product">
  <meta http-equiv="refresh" content="0;url=${escapeHtml(appLink)}">
</head>
<body>
  <p>Membuka ${title} di TokoKita...</p>
  <p><a href="${escapeHtml(appLink)}">Buka produk di aplikasi</a></p>
</body>
</html>`;
    return new Response(html, {
      status: 200,
      headers: {
        ...corsHeaders(),
        "Content-Type": "text/html; charset=utf-8",
        "Cache-Control": "public, max-age=300",
      },
    });
  } catch (error) {
    console.error("Unable to render shared product", error);
    return new Response("Produk tidak dapat dibuka", { status: 500 });
  }
});
