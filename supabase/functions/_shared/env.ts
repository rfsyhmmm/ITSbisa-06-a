// Membaca kunci Supabase dari environment Edge Function.
// Mendukung kunci baru (SUPABASE_PUBLISHABLE_KEYS / SUPABASE_SECRET_KEYS)
// dan kunci lama (SUPABASE_ANON_KEY / SUPABASE_SERVICE_ROLE_KEY).

function readKey(jsonName: string, legacyName: string): string {
  const explicit = Deno.env.get(jsonName === "SUPABASE_SECRET_KEYS" ? "ITSBISA_SECRET_KEY" : "ITSBISA_PUBLISHABLE_KEY");
  if (explicit) return explicit;
  const raw = Deno.env.get(jsonName);
  if (raw) {
    try {
      const keys = JSON.parse(raw) as Record<string, string>;
      if (keys["default"]) return keys["default"];
    } catch (_) {
      // Lanjut ke kunci lama.
    }
  }
  const legacy = Deno.env.get(legacyName);
  if (!legacy) throw new Error(`Kunci ${jsonName} / ${legacyName} tidak ditemukan`);
  return legacy;
}

export const supabaseUrl = () => Deno.env.get("SUPABASE_URL")!;
export const publishableKey = () => readKey("SUPABASE_PUBLISHABLE_KEYS", "SUPABASE_ANON_KEY");
export const secretKey = () => readKey("SUPABASE_SECRET_KEYS", "SUPABASE_SERVICE_ROLE_KEY");

export function midtransServerKey(): string {
  const key = Deno.env.get("MIDTRANS_SERVER_KEY");
  if (!key) throw new Error("Secret MIDTRANS_SERVER_KEY belum diisi");
  return key;
}

const isProduction = () => Deno.env.get("MIDTRANS_IS_PRODUCTION") === "true";
export const snapBaseUrl = () =>
  isProduction() ? "https://app.midtrans.com" : "https://app.sandbox.midtrans.com";
export const coreApiBaseUrl = () =>
  isProduction() ? "https://api.midtrans.com" : "https://api.sandbox.midtrans.com";

export const DEFAULT_MIDTRANS_FINISH_URL = "itsbisa://payment-finish";

export function isAllowedFinishUrl(raw: unknown): raw is string {
  if (typeof raw !== "string") return false;
  const trimmed = raw.trim();
  if (trimmed.length === 0 || trimmed.length > 500) return false;
  let url: URL;
  try {
    url = new URL(trimmed);
  } catch {
    return false;
  }
  if (url.protocol === "itsbisa:" || url.protocol === "https:") return true;
  if (
    url.protocol === "http:" &&
    (url.hostname === "localhost" || url.hostname === "127.0.0.1")
  ) {
    return true;
  }
  return false;
}

export function midtransFinishUrl(requested?: unknown): string {
  if (isAllowedFinishUrl(requested)) return requested.trim();
  const envVal = Deno.env.get("MIDTRANS_FINISH_URL");
  if (isAllowedFinishUrl(envVal)) return envVal.trim();
  return DEFAULT_MIDTRANS_FINISH_URL;
}

export const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

export function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
