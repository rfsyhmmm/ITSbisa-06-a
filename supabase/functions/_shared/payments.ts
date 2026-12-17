import { createClient } from "npm:@supabase/supabase-js@2";
import { coreApiBaseUrl, midtransServerKey, publishableKey, secretKey, supabaseUrl } from "./env.ts";

export const adminClient = () => createClient(supabaseUrl(), secretKey(), {
  auth: { persistSession: false, autoRefreshToken: false },
});

export async function authenticate(req: Request) {
  const authorization = req.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) throw new Error("Silakan masuk terlebih dahulu");
  const client = createClient(supabaseUrl(), publishableKey(), {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data, error } = await client.auth.getUser(authorization.slice(7));
  if (error || !data.user) throw new Error("Sesi tidak valid");
  return { client, user: data.user };
}

export async function getPaymentStatus(orderId: string) {
  const response = await fetch(`${coreApiBaseUrl()}/v2/${encodeURIComponent(orderId)}/status`, {
    headers: { Accept: "application/json", Authorization: `Basic ${btoa(`${midtransServerKey()}:`)}` },
    signal: AbortSignal.timeout(15000),
  });
  const status = await response.json();
  if (response.status === 404 || String(status.status_code) === "404") return null;
  if (!response.ok || !status.transaction_status) throw new Error("Status Midtrans belum dapat diperiksa");
  return status;
}

export async function reconcile(orderId: string) {
  const status = await getPaymentStatus(orderId);
  if (!status) return "pending";
  const { data, error } = await adminClient().rpc("apply_payment_notification", {
    p_payload: { ...status, order_id: orderId, received_at: new Date().toISOString() },
  });
  if (error) throw error;
  return data;
}

export async function cancelPayment(orderId: string, reason?: string): Promise<string> {
  const status = await getPaymentStatus(orderId);
  if (!status) {
    const { data, error } = await adminClient().rpc("cancel_pending_donation_local", {
      p_order_id: orderId,
      p_reason: reason ?? null,
    });
    if (error) throw error;
    return String(data);
  }
  if (status.transaction_status !== "pending") {
    const { data, error } = await adminClient().rpc("apply_payment_notification", {
      p_payload: { ...status, order_id: orderId, received_at: new Date().toISOString() },
    });
    if (error) throw error;
    return String(data);
  }
  const response = await fetch(`${coreApiBaseUrl()}/v2/${encodeURIComponent(orderId)}/cancel`, {
    method: "POST",
    headers: {
      Accept: "application/json",
      Authorization: `Basic ${btoa(`${midtransServerKey()}:`)}`,
    },
    signal: AbortSignal.timeout(15000),
  });
  let body: Record<string, unknown> | null = null;
  try {
    body = await response.json();
  } catch {
    body = null;
  }
  const statusCode = body?.status_code != null ? String(body.status_code) : null;
  const isIgnorable = response.status === 412 || response.status === 404 || statusCode === "412" || statusCode === "404";
  if (!isIgnorable && (!response.ok || (statusCode != null && !statusCode.startsWith("2")))) {
    throw new Error("Pembayaran belum dapat dibatalkan di Midtrans");
  }
  const reconciled = await reconcile(orderId);
  return String(reconciled);
}

export const isUuid = (value: unknown): value is string =>
  typeof value === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value);
