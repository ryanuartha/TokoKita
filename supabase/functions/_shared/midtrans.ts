import { createClient, type SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2";

const midtransApi = "https://api.sandbox.midtrans.com";

export function corsHeaders(): Record<string, string> {
  return {
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Headers": "authorization, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
  };
}

export function jsonResponse(
  body: Record<string, unknown>,
  status = 200,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders(), "Content-Type": "application/json" },
  });
}

function configuredKey(name: string): string | null {
  const raw = Deno.env.get(name);
  if (!raw) return null;
  try {
    const keys = JSON.parse(raw) as Record<string, string>;
    return keys.default ?? Object.values(keys)[0] ?? null;
  } catch {
    return raw;
  }
}

export function userClientForRequest(request: Request): SupabaseClient {
  const authorization = request.headers.get("Authorization");
  if (!authorization) throw new Error("Authorization header is required");
  const url = Deno.env.get("SUPABASE_URL");
  const key =
    configuredKey("SUPABASE_PUBLISHABLE_KEYS") ??
    Deno.env.get("SUPABASE_ANON_KEY");
  if (!url || !key) throw new Error("Supabase user client is not configured");
  return createClient(url, key, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
}

export function adminClient(): SupabaseClient {
  const url = Deno.env.get("SUPABASE_URL");
  const key =
    configuredKey("SUPABASE_SECRET_KEYS") ??
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) throw new Error("Supabase function secret key is missing");
  return createClient(url, key, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
}

export async function requireUser(
  client: SupabaseClient,
  request: Request,
): Promise<{ id: string; email?: string }> {
  const authorization = request.headers.get("Authorization");
  const token = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) throw new Error("A valid user session is required");
  const { data, error } = await client.auth.getUser(token);
  if (error || !data.user) throw new Error("A valid user session is required");
  return { id: data.user.id, email: data.user.email };
}

export function midtransServerKey(): string {
  const value = Deno.env.get("MIDTRANS_SERVER_KEY")?.trim();
  if (!value) throw new Error("MIDTRANS_SERVER_KEY is not configured");
  if (!value.startsWith("SB-Mid-server-")) {
    throw new Error("A Midtrans Sandbox Server Key is required");
  }
  return value;
}

export async function midtransFetch(
  path: string,
  init: RequestInit,
): Promise<Record<string, unknown>> {
  const authorization = `Basic ${btoa(`${midtransServerKey()}:`)}`;
  const response = await fetch(`${midtransApi}${path}`, {
    ...init,
    headers: {
      Authorization: authorization,
      Accept: "application/json",
      "Content-Type": "application/json",
    },
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) {
    console.error("Midtrans API request failed", response.status);
    throw new Error("Midtrans did not accept the request");
  }
  if (!body || typeof body !== "object") {
    throw new Error("Midtrans returned an invalid response");
  }
  return body as Record<string, unknown>;
}

export async function processNotification(
  client: SupabaseClient,
  notification: {
    order_id: string;
    transaction_status: string;
    payment_type?: string;
    transaction_id?: string;
    gross_amount: number;
    fraud_status?: string;
  },
): Promise<string> {
  const { data, error } = await client.rpc("process_midtrans_notification", {
    p_order_code: notification.order_id,
    p_transaction_status: notification.transaction_status,
    p_payment_type: notification.payment_type ?? null,
    p_transaction_id: notification.transaction_id ?? null,
    p_gross_amount: notification.gross_amount,
    p_fraud_status: notification.fraud_status ?? null,
  });
  if (error) {
    console.error("Unable to apply Midtrans status", error);
    throw new Error("Payment status could not be applied");
  }
  return String(data);
}
