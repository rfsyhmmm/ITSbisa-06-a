import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/campaign_extras.dart';
import 'package:itsbisa/services/campaign_service.dart';
import 'package:itsbisa/services/donation_service.dart';
import 'package:itsbisa/services/storage_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/payout_sheet.dart';
import 'package:itsbisa/widgets/primary_button.dart';
import 'package:itsbisa/widgets/private_file_viewer.dart';
import 'package:itsbisa/widgets/refresh_visible_page.dart';

/// Figma S08.01 "Ajukan Pencairan" dan S08.02 "Status Pencairan" (F11).
/// Satu halaman: tampilan berubah sesuai ada/tidaknya pengajuan dan statusnya.
class DisbursementPage extends StatefulWidget {
  const DisbursementPage({super.key, required this.campaign});

  final Campaign campaign;

  @override
  State<DisbursementPage> createState() => _DisbursementPageState();
}

class _DisbursementPageState extends State<DisbursementPage>
    with RefreshVisiblePage<DisbursementPage> {
  @override
  List<String> get refreshTables => const [
    'campaigns',
    'profiles',
    'disbursements',
  ];

  @override
  Future<void> refreshVisibleData() => _reload();

  late Future<(Campaign, PayoutInfo, Disbursement?)> _future = _load();
  bool _submitting = false;
  bool _cancellingPending = false;
  bool _hasPendingBlocker = false;
  bool _openingProof = false;

  Future<(Campaign, PayoutInfo, Disbursement?)> _load() async {
    final id = widget.campaign.id;
    final campaign = await CampaignService.fetchCampaign(id) ?? widget.campaign;
    final payout = await CampaignService.fetchMyProfile();
    final disbursement = await CampaignService.fetchDisbursement(id);
    // Kampanye selesai: batalkan otomatis pembayaran tertunda sebelum
    // pengajuan pencairan, tanpa perlu menekan tombol manual.
    if (campaign.status == CampaignStatus.completed && disbursement == null) {
      final res = await DonationService.autoCancelPendingForClosedCampaign(id);
      if (res != null && res.settled > 0) {
        // Ada pembayaran yang ternyata berhasil: muat ulang perolehan dana.
        return (
          await CampaignService.fetchCampaign(id) ?? campaign,
          payout,
          disbursement,
        );
      }
    }
    return (campaign, payout, disbursement);
  }

  Future<void> _reload() async {
    setState(() => _future = _load());
    await _future;
  }

  Future<void> _editPayout(PayoutInfo info) async {
    if (await PayoutSheet.show(context, info)) _reload();
  }

  Future<void> _request() async {
    setState(() => _submitting = true);
    try {
      await CampaignService.requestDisbursement(widget.campaign.id);
      if (!mounted) return;
      setState(() => _hasPendingBlocker = false);
      showSnack(
        context,
        'Pengajuan pencairan terkirim. Admin akan memeriksanya.',
      );
      await _reload();
    } catch (e) {
      if (mounted) {
        final message = friendlyError(e);
        final lower = '${message.toLowerCase()} ${e.toString().toLowerCase()}';
        if (lower.contains('tertunda') || lower.contains('pending')) {
          setState(() => _hasPendingBlocker = true);
        }
        showSnack(context, message);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _cancelPendingPayments(Campaign c) async {
    if (_cancellingPending) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Periksa & batalkan pembayaran tertunda?'),
        content: const Text(
          'Transaksi donasi yang belum dibayar pada kampanye yang sudah selesai ini '
          'akan diperiksa dan dibatalkan agar pengajuan pencairan dapat dilanjutkan. '
          'Transaksi yang ternyata sudah berhasil akan tetap dicatat.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Kembali'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Lanjutkan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _cancellingPending = true);
    try {
      final res = await DonationService.cancelDonation(
        campaignId: c.id,
        reason: 'campaign_closed',
      );
      if (!mounted) return;
      final parts = <String>[
        if (res.cancelled > 0) '${res.cancelled} dibatalkan',
        if (res.settled > 0) '${res.settled} ternyata berhasil',
        if (res.manualReview > 0)
          '${res.manualReview} perlu pemeriksaan admin',
      ];
      final summary = res.processed == 0
          ? 'Tidak ada pembayaran tertunda pada kampanye ini.'
          : parts.isEmpty
          ? '${res.processed} transaksi tertunda diperiksa.'
          : 'Pemeriksaan selesai: ${parts.join(', ')}.';
      setState(() => _hasPendingBlocker = res.manualReview > 0);
      showSnack(context, summary);
      await _reload();
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _cancellingPending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(Campaign, PayoutInfo, Disbursement?)>(
      future: _future,
      builder: (context, snap) {
        if (snap.data == null) {
          return ItsPage(
            title: 'Ajukan Pencairan',
            children: [
              if (snap.hasError)
                ErrorRetry(error: snap.error!, onRetry: _reload)
              else
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          );
        }
        final (c, payout, d) = snap.data!;
        return d == null ? _requestView(c, payout) : _statusView(c, payout, d);
      },
    );
  }

  /// S08.01: belum ada pengajuan.
  Widget _requestView(Campaign c, PayoutInfo payout) {
    final canRequest = c.status == CampaignStatus.completed;
    return ItsPage(
      title: 'Ajukan Pencairan',
      onRefresh: _reload,
      bottom: canRequest
          ? PrimaryButton(
              label: 'Kirim Pengajuan Pencairan',
              isLoading: _submitting,
              onPressed: payout.isComplete ? _request : null,
            )
          : null,
      children: [
        InfoCard(
          overline: joinLabel(['Dana', c.statusLabel]),
          title: c.title,
          children: [
            CardText('Dana berhasil: ${formatRupiah(c.collectedAmount)}'),
          ],
        ),
        _payoutCard('Rekening tujuan', payout, editable: true),
        InfoCard(
          title: 'Ringkasan pengajuan',
          children: [
            CardText('Nominal pencairan: ${formatRupiah(c.collectedAmount)}'),
            const CardText(
              'Hanya pembayaran berhasil yang telah dikonfirmasi sistem diperhitungkan.',
              muted: true,
            ),
            if (!canRequest)
              const CardText(
                'Pencairan dapat diajukan setelah kampanye selesai.',
                muted: true,
              ),
            if (canRequest && !_hasPendingBlocker)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.only(top: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: AppColors.textSecondary,
                  ),
                  onPressed: (_cancellingPending || _submitting)
                      ? null
                      : () => _cancelPendingPayments(c),
                  child: Text(
                    _cancellingPending
                        ? 'Memeriksa pembayaran tertunda...'
                        : 'Periksa / Batalkan Pembayaran Tertunda',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ),
          ],
        ),
        if (canRequest && _hasPendingBlocker) _pendingBlockerCard(c),
      ],
    );
  }

  Future<void> _viewTransferProof(String path) async {
    if (_openingProof) return;
    setState(() => _openingProof = true);
    try {
      await PrivateFileViewer.show(
        context,
        bucket: Buckets.transferProofs,
        filePath: path,
        fileName: path.split('/').last,
        title: 'Bukti pencairan',
      );
    } finally {
      if (mounted) setState(() => _openingProof = false);
    }
  }

  /// S08.02: sudah ada pengajuan (menunggu, perlu perbaikan, atau dibayar).
  Widget _statusView(Campaign c, PayoutInfo payout, Disbursement d) {
    final revision = d.status == 'needs_revision';
    final paid = d.status == 'paid';
    return ItsPage(
      title: 'Status Pencairan',
      onRefresh: _reload,
      bottom: revision
          ? PrimaryButton(
              label: 'Kirim Ulang Pengajuan',
              isLoading: _submitting,
              onPressed: payout.isComplete ? _request : null,
            )
          : null,
      children: [
        InfoCard(
          overline: d.statusLabel,
          overlineColor: revision
              ? AppColors.danger
              : (paid ? AppColors.success : AppColors.primary),
          children: [
            AmountText(formatRupiah(d.amount)),
            CardText(c.title),
            CardText('Diajukan ${formatDateTime(d.requestedAt)}'),
            if (paid) CardText('Ditransfer ${formatDateTime(d.processedAt)}'),
          ],
        ),
        if (paid && (d.transferProofPath ?? '').isNotEmpty)
          InfoCard(
            title: 'Bukti pencairan',
            children: [
              const CardText(
                'Bukti transfer dari admin tersedia untuk diperiksa.',
                muted: true,
              ),
              CardButton(
                label: _openingProof
                    ? 'Membuka bukti…'
                    : 'Lihat Bukti Pencairan',
                onPressed: _openingProof
                    ? null
                    : () => _viewTransferProof(d.transferProofPath!),
              ),
            ],
          ),
        if (revision && _hasPendingBlocker) _pendingBlockerCard(c),
        if (revision)
          InfoCard(
            title: 'Catatan admin',
            children: [
              CardText(d.adminNote ?? '-'),
              CardButton(
                label: 'Perbaiki Rekening',
                onPressed: () => _editPayout(payout),
              ),
            ],
          ),
        _payoutCard('Rekening penggalang', payout, editable: false),
        const InfoCard(
          title: 'Proses pencairan',
          children: [
            CardText('Pengajuan → Pemeriksaan → Transfer simulasi'),
            CardText('Laporan penggunaan dibuat setelah dana dicairkan.'),
          ],
        ),
      ],
    );
  }

  Widget _pendingBlockerCard(Campaign c) {
    return InfoCard(
      overline: 'Pembayaran tertunda',
      overlineColor: AppColors.warning,
      title: 'Ada pembayaran yang belum selesai',
      children: [
        const CardText(
          'Pencairan belum dapat diajukan selama masih ada transaksi donasi tertunda. '
          'Periksa dan batalkan transaksi yang belum dibayar agar pencairan dapat diproses.',
        ),
        CardButton(
          label: 'Periksa / Batalkan Pembayaran Tertunda',
          color: AppColors.warning,
          isLoading: _cancellingPending,
          onPressed: _submitting ? null : () => _cancelPendingPayments(c),
        ),
      ],
    );
  }

  Widget _payoutCard(String title, PayoutInfo p, {required bool editable}) {
    final number = p.accountNumber ?? '';
    final masked = number.length > 4
        ? '•••• ${number.substring(number.length - 4)}'
        : number;
    return InfoCard(
      title: title,
      children: [
        if (p.isComplete) ...[
          CardText('${p.bankName} · $masked'),
          CardText(p.accountHolder ?? ''),
        ] else
          const CardText(
            'Rekening atau e-wallet belum diisi.',
            color: AppColors.danger,
          ),
        if (editable)
          CardButton(
            label: p.isComplete ? 'Periksa Rekening' : 'Isi Rekening',
            onPressed: () => _editPayout(p),
          ),
      ],
    );
  }
}
