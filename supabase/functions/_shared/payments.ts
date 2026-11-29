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

export const isUuid = (value: unknown): value is string =>
  typeof value === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value);
