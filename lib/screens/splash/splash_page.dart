import 'dart:async';

import 'package:flutter/material.dart';

import 'package:itsbisa/models/donation.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/screens/campaign/payment_status_page.dart';
import 'package:itsbisa/services/donation_service.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/widgets/primary_button.dart';
import 'package:itsbisa/widgets/wave_background.dart';

/// Halaman pembuka sesuai Figma: logo, tombol "Mulai donasi", gelombang bawah.
/// Jika dibuka kembali dari redirect pembayaran Midtrans (`?order_id=...`),
/// halaman ini otomatis menyinkronkan status dan mengarahkan langsung ke
/// halaman sukses / status / detail donasi dengan Beranda sebagai dasar stack.
class SplashPage extends StatefulWidget {
  const SplashPage({super.key, this.initialUri, this.resolveOrder});

  /// Override URI untuk pengujian; default memakai [Uri.base].
  final Uri? initialUri;

  /// Override lookup donasi untuk pengujian; default memakai [DonationService.fetchDonationByOrderId].
  final Future<Donation?> Function(String orderId)? resolveOrder;

  static String? _handledOrderId;

  @visibleForTesting
  static void resetHandledOrderId() => _handledOrderId = null;

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  bool _handlingPaymentReturn = false;

  @override
  void initState() {
    super.initState();
    final orderId = DonationService.extractPaymentReturnOrderId(
      widget.initialUri ?? Uri.base,
    );
    if (orderId != null && orderId != SplashPage._handledOrderId) {
      _handlingPaymentReturn = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_handlePaymentReturn(orderId));
      });
    }
  }

  Future<void> _handlePaymentReturn(String orderId) async {
    SplashPage._handledOrderId = orderId;
    Donation? donation;
    try {
      final resolver =
          widget.resolveOrder ?? DonationService.fetchDonationByOrderId;
      donation = await resolver(orderId);
    } catch (_) {
      donation = null;
    }
    if (!mounted) return;
    final nav = Navigator.of(context);
    nav.pushNamedAndRemoveUntil(AppRoutes.authGate, (_) => false);
    if (donation == null) return;
    final args = PaymentArgs(
      donationId: donation.id,
      redirectUrl: donation.redirectUrl ?? '',
      amount: donation.amount,
      campaignTitle: donation.campaignTitle,
      openImmediately: false,
    );
    if (donation.isPaid) {
      nav.pushNamed(AppRoutes.donationSuccess, arguments: args);
    } else if (donation.isPending && (donation.redirectUrl ?? '').isNotEmpty) {
      nav.pushNamed(AppRoutes.paymentStatus, arguments: args);
    } else {
      nav.pushNamed(
        AppRoutes.donationDetail,
        arguments: DonationRef(donation.id),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryLight,
      body: Stack(
        children: [
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: WaveBackground(atBottom: true),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                children: [
                  const Spacer(flex: 5),
                  Image.asset('assets/images/logo_itsbisa.png', width: 260),
                  const Spacer(flex: 4),
                  if (_handlingPaymentReturn)
                    const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: AppColors.primary),
                        SizedBox(height: 14),
                        Text(
                          'Memeriksa status pembayaran…',
                          style: TextStyle(
                            color: AppColors.navy,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    )
                  else
                    PrimaryButton(
                      label: 'Mulai donasi',
                      onPressed: () => Navigator.pushReplacementNamed(
                        context,
                        AppRoutes.authGate,
                      ),
                    ),
                  const Spacer(flex: 5),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
