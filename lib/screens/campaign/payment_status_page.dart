import 'package:itsbisa/widgets/refresh_visible_page.dart';

import 'package:flutter/material.dart';

import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/services/donation_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/primary_button.dart';

/// Data yang dibawa ke halaman Pembayaran Donasi dan halaman sukses.
class PaymentArgs {
  const PaymentArgs({
    required this.donationId,
    required this.redirectUrl,
    required this.amount,
    required this.campaignTitle,
    this.openImmediately = true,
  });

  final String donationId;
  final String redirectUrl;
  final int amount;
  final String campaignTitle;

  /// true: langsung buka Midtrans (dari Riwayat "Lanjutkan Bayar").
  final bool openImmediately;
}

/// Figma S05.04 "Pembayaran Donasi" (Payment External Handoff).
/// Status donasi diubah oleh Edge Function midtrans-notification; halaman ini
/// membaca ulang status saat aplikasi kembali dibuka dan setiap 5 detik.
class PaymentStatusPage extends StatefulWidget {
  const PaymentStatusPage({super.key, required this.args});

  final PaymentArgs args;

  @override
  State<PaymentStatusPage> createState() => _PaymentStatusPageState();
}

class _PaymentStatusPageState extends State<PaymentStatusPage>
    with RefreshVisiblePage<PaymentStatusPage> {
  @override
  List<String> get refreshTables => const ['donations'];
  @override
  Map<String, String> get refreshRowFilters => {
    'donations': widget.args.donationId,
  };
  @override
  Duration? get fallbackPollInterval => const Duration(seconds: 5);

  @override
  Future<void> refreshVisibleData() => _check();
  String _status = 'pending';
  bool _checking = false;
  bool _cancelling = false;
  bool _manualCheckQueued = false;
  bool _opened = false;

  @override
  void initState() {
    super.initState();
    _check();
    if (widget.args.openImmediately) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _open());
    }
  }

  Future<void> _open() async {
    if (_cancelling) return;
    try {
      await DonationService.openPayment(widget.args.redirectUrl);
      if (mounted) setState(() => _opened = true);
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    }
  }

  Future<void> _check({bool manual = false}) async {
    if (!mounted || _status != 'pending' || _cancelling) return;
    if (_checking) {
      if (manual) _manualCheckQueued = true;
      return;
    }
    if (manual) {
      setState(() => _checking = true);
    } else {
      _checking = true;
    }
    try {
      final id = widget.args.donationId;
      var status = await DonationService.fetchStatus(id);
      Object? syncError;
      if (status == 'pending' && (manual || _opened)) {
        try {
          await DonationService.syncStatus(donationId: id);
        } catch (e) {
          syncError = e;
        }
        status = await DonationService.fetchStatus(id);
      }
      if (!mounted) return;
      if (status != _status) {
        setState(() => _status = status);
      }
      if (status == 'paid') {
        Navigator.pushReplacementNamed(
          context,
          AppRoutes.donationSuccess,
          arguments: widget.args,
        );
      } else if (status == 'pending' && manual) {
        if (syncError != null) throw syncError;
        showSnack(
          context,
          'Pembayaran belum terkonfirmasi. Selesaikan pembayaran di halaman Midtrans.',
        );
      }
    } catch (e) {
      if (manual && mounted) showSnack(context, friendlyError(e));
    } finally {
      if (manual && mounted) {
        setState(() => _checking = false);
      } else {
        _checking = false;
      }
      if (_manualCheckQueued && mounted && !_cancelling) {
        _manualCheckQueued = false;
        await _check(manual: true);
      }
    }
  }

  Future<void> _cancelPayment() async {
    if (_cancelling || _checking || _status != 'pending') return;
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
    if (_cancelling || _checking || _status != 'pending') return;

    setState(() => _cancelling = true);
    try {
      final res = await DonationService.cancelDonation(
        donationId: widget.args.donationId,
        reason: 'donor_cancelled',
      );
      final status = await DonationService.fetchStatus(widget.args.donationId);
      if (!mounted) return;
      setState(() => _status = status);
      if (status == 'paid') {
        Navigator.pushReplacementNamed(
          context,
          AppRoutes.donationSuccess,
          arguments: widget.args,
        );
      } else {
        final message = switch (res.result) {
          'settlement' => 'Pembayaran ternyata sudah berhasil dikonfirmasi.',
          'manual_review' =>
            'Pembayaran sedang ditinjau sistem. Periksa kembali statusnya di Riwayat.',
          _ =>
            status != 'pending'
                ? 'Pembayaran dibatalkan.'
                : 'Status pembayaran sedang diperbarui. Periksa kembali di Riwayat.',
        };
        showSnack(context, message);
      }
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.args;
    final failed = _status != 'pending' && _status != 'paid';

    if (failed) {
      return ItsPage(
        title: 'Pembayaran Donasi',
        bottom: PrimaryButton(
          label: 'Kembali',
          onPressed: () => Navigator.pop(context),
        ),
        children: [
          InfoCard(
            overline: 'Pembayaran tidak berhasil',
            overlineColor: AppColors.danger,
            title: a.campaignTitle,
            children: [
              CardText('Donasi ${formatRupiah(a.amount)}'),
              const CardText(
                'Transaksi dibatalkan atau kedaluwarsa. Silakan buat donasi baru.',
                muted: true,
              ),
            ],
          ),
        ],
      );
    }

    return ItsPage(
      title: 'Pembayaran Donasi',
      bottom: PrimaryButton(
        label: _opened ? 'Buka Lagi Pembayaran' : 'Buka Pembayaran',
        onPressed: _cancelling ? null : _open,
      ),
      children: [
        InfoCard(
          title: 'Lanjutkan di Midtrans',
          titleColor: AppColors.navy,
          children: [
            CardText(a.campaignTitle),
            CardText('Donasi ${formatRupiah(a.amount)}'),
          ],
        ),
        const InfoCard(
          title: 'Pembayaran aman',
          children: [
            CardText(
              'Anda akan diarahkan ke halaman Midtrans Sandbox untuk memilih metode dan '
              'menyelesaikan pembayaran.',
            ),
            CardText(
              'Seluruh pembayaran pada proyek ini bersifat simulasi.',
              muted: true,
            ),
          ],
        ),
        InfoCard(
          title: 'Setelah membayar',
          children: [
            const CardText(
              'Setelah menyelesaikan pembayaran di Midtrans, kembali ke halaman ini. '
              'Status diperiksa otomatis setiap beberapa detik atau tekan tombol di bawah.',
            ),
            if (_opened)
              CardButton(
                label: 'Cek Status Pembayaran',
                onPressed: (_cancelling || _checking)
                    ? null
                    : () => _check(manual: true),
              ),
            if (_status == 'pending')
              CardButton(
                label: _cancelling ? 'Membatalkan…' : 'Batalkan Pembayaran',
                color: AppColors.danger,
                onPressed: (_cancelling || _checking) ? null : _cancelPayment,
              ),
          ],
        ),
      ],
    );
  }
}
