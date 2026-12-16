import { corsHeaders, json } from "../_shared/env.ts";
import { adminClient, authenticate, cancelPayment, isUuid } from "../_shared/payments.ts";

type CampaignWindow = {
  owner_id?: string;
  status?: string;
  deadline?: string;
};

type PaymentRow = {
  order_id?: string | null;
};

function isCampaignClosedOrDue(campaign: CampaignWindow | null | undefined): boolean {
  if (!campaign) return false;
  if (campaign.status === "completed") return true;
  if (campaign.status === "active" && campaign.deadline) {
    const deadlineMs = Date.parse(campaign.deadline);
    return !Number.isNaN(deadlineMs) && deadlineMs <= Date.now();
  }
  return false;
}

function asPaymentList(payments: unknown): PaymentRow[] {
  if (!payments) return [];
  return Array.isArray(payments) ? (payments as PaymentRow[]) : [payments as PaymentRow];
}

function asSingleCampaign(campaigns: unknown): CampaignWindow | null {
  if (!campaigns) return null;
  return (Array.isArray(campaigns) ? campaigns[0] : campaigns) as CampaignWindow | null;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Metode tidak didukung" }, 405);

  let auth;
  try {
    auth = await authenticate(req);
  } catch {
    return json({ error: "Silakan masuk kembali" }, 401);
  }

  let body: Record<string, unknown>;
  try {
    const parsed = await req.json();
    if (!parsed || typeof parsed !== "object") {
      return json({ error: "Payload tidak valid" }, 400);
    }
    body = parsed as Record<string, unknown>;
  } catch {
    return json({ error: "Payload tidak valid" }, 400);
  }

  const reason = typeof body.reason === "string" && body.reason.trim().length > 0
    ? body.reason.trim()
    : undefined;

  try {
    if (isUuid(body.donation_id)) {
      const { data: ownDonation, error: ownError } = await auth.client
        .from("donations")
        .select("id,donor_id,status,campaign_id,payment_transactions(order_id)")
        .eq("id", body.donation_id)
        .maybeSingle();
      if (ownError) throw ownError;

      let donation: {
        id: string;
        donor_id?: string;
        status: string;
        campaign_id: string;
        payment_transactions: unknown;
      } | null = ownDonation;

      if (donation) {
        if (donation.donor_id !== auth.user.id) {
          const { data: profile } = await auth.client
            .from("profiles")
            .select("role")
            .eq("id", auth.user.id)
            .maybeSingle();
          if (profile?.role !== "admin") {
            const { data: camp } = await adminClient()
              .from("campaigns")
              .select("owner_id,status,deadline")
              .eq("id", donation.campaign_id)
              .maybeSingle();
            if (!camp || camp.owner_id !== auth.user.id || !isCampaignClosedOrDue(camp)) {
              return json({ error: "Akses ditolak" }, 403);
            }
          }
        }
      } else {
        const { data: adminDonation, error: adminError } = await adminClient()
          .from("donations")
          .select("id,donor_id,status,campaign_id,payment_transactions(order_id),campaigns(owner_id,status,deadline)")
          .eq("id", body.donation_id)
          .maybeSingle();
        if (adminError) throw adminError;
        if (!adminDonation) return json({ error: "Donasi tidak ditemukan" }, 404);

        const camp = asSingleCampaign(adminDonation.campaigns);
        if (!camp || camp.owner_id !== auth.user.id || !isCampaignClosedOrDue(camp)) {
          return json({ error: "Akses ditolak" }, 403);
        }
        donation = adminDonation;
      }
      if (!donation) return json({ error: "Donasi tidak ditemukan" }, 404);

      if (donation.status !== "pending") {
        return json({ error: "Hanya pembayaran tertunda yang dapat dibatalkan" }, 409);
      }

      const orderId = asPaymentList(donation.payment_transactions).find((p) => Boolean(p?.order_id))?.order_id;
      if (!orderId) {
        return json({ error: "Transaksi pembayaran tidak ditemukan" }, 404);
      }

      const status = await cancelPayment(orderId, reason);
      return json({ result: status, donation_id: body.donation_id }, 200);
    }

    if (isUuid(body.campaign_id)) {
      const { data: campaign, error: campError } = await auth.client
        .from("campaigns")
        .select("id,owner_id,status,deadline")
        .eq("id", body.campaign_id)
        .maybeSingle();
      if (campError) throw campError;
      if (!campaign) return json({ error: "Kampanye tidak ditemukan" }, 404);

      const { data: profile } = await auth.client
        .from("profiles")
        .select("role")
        .eq("id", auth.user.id)
        .maybeSingle();
      if (campaign.owner_id !== auth.user.id && profile?.role !== "admin") {
        return json({ error: "Akses ditolak" }, 403);
      }

      if (!isCampaignClosedOrDue(campaign)) {
        return json({ error: "Pembatalan massal hanya untuk kampanye yang sudah selesai" }, 400);
      }

      const { data: donations, error: donError } = await adminClient()
        .from("donations")
        .select("id,payment_transactions(order_id)")
        .eq("campaign_id", body.campaign_id)
        .eq("status", "pending");
      if (donError) throw donError;

      let processed = 0;
      let cancelled = 0;
      let settled = 0;
      let manual_review = 0;

      for (const donation of donations ?? []) {
        for (const payment of asPaymentList(donation.payment_transactions)) {
          if (!payment?.order_id) continue;
          processed++;
          const result = await cancelPayment(payment.order_id, reason ?? "campaign_closed");
          if (result === "cancel" || result === "expire" || result === "deny" || result === "failure") {
            cancelled++;
          } else if (result === "settlement") {
            settled++;
          } else if (result === "manual_review") {
            manual_review++;
          }
        }
      }

      return json({ result: "completed", processed, cancelled, settled, manual_review }, 200);
    }

    return json({ error: "ID tidak valid" }, 400);
  } catch (error) {
    console.error("cancel-donation", error instanceof Error ? error.message : "Unexpected error");
    return json({ error: "Pembayaran belum dapat dibatalkan. Coba lagi." }, 502);
  }
});
