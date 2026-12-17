import 'package:itsbisa/widgets/refresh_visible_page.dart';
import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/donation.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/screens/campaign/payment_status_page.dart';
import 'package:itsbisa/screens/riwayat/riwayat_page.dart';
import 'package:itsbisa/services/campaign_service.dart';
import 'package:itsbisa/services/donation_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/primary_button.dart';

/// Figma S05.07 "Detail Donasi Dana" (F08 + UC Melanjutkan Pembayaran Tertunda).
class DonationDetailPage extends StatefulWidget {
  const DonationDetailPage({super.key, required this.donationId});

  final String donationId;

  @override
  State<DonationDetailPage> createState() => _DonationDetailPageState();
}

class _DonationDetailPageState extends State<DonationDetailPage>
    with RefreshVisiblePage<DonationDetailPage> {
  @override
  List<String> get refreshTables => const ['donations'];
  @override
  Map<String, String> get refreshRowFilters => {'donations': widget.donationId};

  @override
  Future<void> refreshVisibleData() => _readDonation();

  bool _recovering = false;
  bool _cancelling = false;
  late String _displayName = DonationService.currentUserDisplayNameSync();

  @override
  void initState() {
    super.initState();
    _loadDisplayName();
  }

  Future<void> _loadDisplayName() async {
    final name = await DonationService.fetchMyDisplayName();
    if (!mounted) return;
    if (name != _displayName) {
      setState(() => _displayName = name);
    }
  }

  Future<void> _recoverCheckout(Donation d) async {
    if (_recovering || _cancelling) return;
    setState(() => _recovering = true);
    try {
      await DonationService.createDonation(
        campaignId: d.campaignId,
        requestId: d.requestId!,
        amount: d.amount,
        isAnonymous: d.isAnonymous,
        message: d.message,
      );
      if (mounted) await _refresh();
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _recovering = false);
    }
  }

  Future<void> _cancelPayment(Donation d) async {
    if (_cancelling || _recovering || !d.isPending) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan pembayaran?'),
        content: const Text(
          'Transaksi yang dibatalkan tidak dapat dilanjutkan lagi. '
          'Jika Anda sudah terlanjur membayar di Midtrans, sistem akan memeriksa status terbaru terlebih dahulu.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Kembali'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Batalkan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (_cancelling || _recovering) return;

    setState(() => _cancelling = true);
    try {
      final res = await DonationService.cancelDonation(
        donationId: d.id,
        reason: 'donor_cancelled',
      );
      if (!mounted) return;
      final message = switch (res.result) {
        'settlement' => 'Pembayaran ternyata sudah berhasil dikonfirmasi.',
        'manual_review' =>
          'Pembayaran sedang ditinjau sistem. Periksa kembali statusnya nanti.',
        _ => 'Pembayaran dibatalkan.',
      };
      showSnack(context, message);
      await _readDonation();
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  late Future<Donation> _future = DonationService.fetchDonation(
    widget.donationId,
  );

  Future<void> _refresh() async {
    try {
      await DonationService.syncStatus(donationId: widget.donationId);
    } catch (e) {
      if (mounted) {
        showSnack(context, 'Status pembayaran belum dapat diperiksa.');
      }
    }
    await _readDonation();
  }

  Future<void> _readDonation() async {
    if (!mounted) return;
    final future = DonationService.fetchDonation(widget.donationId);
    setState(() => _future = future);
    final nameFuture = _loadDisplayName();
    await future;
    await nameFuture;
  }

  Future<void> _resume(Donation d) async {
    await Navigator.pushNamed(
      context,
      AppRoutes.paymentStatus,
      arguments: PaymentArgs(
        donationId: d.id,
        redirectUrl: d.redirectUrl!,
        amount: d.amount,
        campaignTitle: d.campaignTitle,
      ),
    );
    if (mounted) _refresh();
  }

  Future<void> _openCampaign(Donation d) async {
    final Campaign? c = await CampaignService.fetchCampaign(d.campaignId);
    if (!mounted) return;
    if (c == null) {
      showSnack(context, 'Kampanye tidak dapat dibuka.');
      return;
    }
    Navigator.pushNamed(context, AppRoutes.campaignDetail, arguments: c);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Donation>(
      future: _future,
      builder: (context, snap) {
        final d = snap.data;
        if (d == null) {
          return ItsPage(
            title: 'Detail Donasi Dana',
            children: [
              if (snap.hasError)
                ErrorRetry(error: snap.error!, onRetry: _refresh)
              else
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          );
        }
        final name = d.isAnonymous ? 'Anonim' : _displayName;
        return ItsPage(
          title: 'Detail Donasi Dana',
          onRefresh: _refresh,
          bottom: d.canResumePayment
              ? PrimaryButton(
                  label: 'Lanjutkan Bayar',
                  onPressed: _cancelling ? null : () => _resume(d),
                )
              : null,
          children: [
            if (d.isPending)
              InfoCard(
                title: 'Periksa transaksi',
                children: [
                  if (d.campaignClosed)
                    const CardText(
                      'Kampanye ini sudah selesai, jadi pembayaran tidak dapat '
                      'dilanjutkan. Silakan batalkan transaksi ini.',
                      muted: true,
                    ),
                  CardButton(
                    label: 'Cek Status Pembayaran',
                    onPressed: _cancelling ? null : _refresh,
                  ),
                  if ((d.redirectUrl ?? '').isEmpty && d.requestId != null)
                    CardButton(
                      label: _recovering
                          ? 'Memeriksa checkout…'
                          : 'Pulihkan Checkout',
                      onPressed: (_recovering || _cancelling)
                          ? null
                          : () => _recoverCheckout(d),
                    ),
                  CardButton(
                    label: _cancelling
                        ? 'Membatalkan…'
                        : 'Batalkan Pembayaran',
                    color: AppColors.danger,
                    onPressed: (_cancelling || _recovering)
                        ? null
                        : () => _cancelPayment(d),
                  ),
                ],
              ),
            InfoCard(
              overline: d.statusLabel,
              overlineColor: d.isPaid
                  ? AppColors.success
                  : (d.isPending ? AppColors.primary : AppColors.danger),
              children: [
                AmountText(formatRupiah(d.amount)),
                CardText(d.campaignTitle),
                CardText('Ref ${shortRef(d.orderId ?? d.id)}'),
                CardText(formatDate(d.paidAt ?? d.createdAt)),
              ],
            ),
            InfoCard(
              title: 'Rincian',
              children: [
                CardText('Donatur: $name'),
                CardText(
                  'Pesan: ${(d.message ?? '').isEmpty ? '-' : d.message}',
                ),
                if (d.paymentType != null)
                  CardText('Metode: ${d.paymentType!.replaceAll('_', ' ')}'),
              ],
            ),
            if (d.canResumePayment)
              InfoCard(
                title: 'Lanjutkan pembayaran',
                children: [
                  CardText(
                    'Pembayaran dapat dilanjutkan selama transaksi masih berlaku '
                    '(sampai ${formatDateTime(d.expiryTime)}).',
                  ),
                  const CardText(
                    'Nominal belum dihitung sebagai perolehan kampanye sebelum pembayaran berhasil dikonfirmasi.',
                    muted: true,
                  ),
                ],
              ),
            InfoCard(
              title: 'Kampanye terkait',
              children: [
                const CardText(
                  'Pantau perkembangan kampanye dan laporan alokasi dana di halaman kampanye.',
                  muted: true,
                ),
                CardButton(
                  label: 'Lihat Kampanye',
                  onPressed: () => _openCampaign(d),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
