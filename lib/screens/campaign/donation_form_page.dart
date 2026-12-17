import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/screens/campaign/payment_status_page.dart';
import 'package:itsbisa/services/donation_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/amount_sheet.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/primary_button.dart';

/// Figma S05.01 "Donasi Dana" (F07): nominal, tampilan nama, pesan, ringkasan.
/// "Lanjutkan Pembayaran" membuat transaksi lalu pindah ke S05.04 Pembayaran Donasi.
class DonationFormPage extends StatefulWidget {
  const DonationFormPage({super.key, required this.campaign});

  final Campaign campaign;

  @override
  State<DonationFormPage> createState() => _DonationFormPageState();
}

class _DonationFormPageState extends State<DonationFormPage> {
  final _message = TextEditingController();
  int? _amount;
  String? _amountError;
  bool _anonymous = false;
  bool _loading = false;
  bool _pickingAmount = false;
  String? _requestId;
  String? _submittedPayload;
  late String _displayName = DonationService.currentUserDisplayNameSync(
    fallback: 'Nama akun saya',
  );

  @override
  void initState() {
    super.initState();
    _loadDisplayName();
  }

  Future<void> _loadDisplayName() async {
    final name = await DonationService.fetchMyDisplayName(
      fallback: 'Nama akun saya',
    );
    if (!mounted) return;
    if (name != _displayName) {
      setState(() => _displayName = name);
    }
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  String? _validateAmount(int? amount) {
    if (amount == null) return 'Nominal donasi wajib dipilih';
    if (amount <= 0) return 'Nominal donasi harus lebih dari Rp0';
    if (amount < DonationService.minAmount) {
      return 'Nominal donasi minimal ${formatRupiah(DonationService.minAmount)}';
    }
    if (amount > DonationService.maxAmount) {
      return 'Nominal donasi maksimal ${formatRupiah(DonationService.maxAmount)}';
    }
    return null;
  }

  Future<void> _pickAmount() async {
    if (_loading || _pickingAmount || _requestId != null) return;
    _pickingAmount = true;
    try {
      final value = await AmountSheet.show(context, initial: _amount);
      if (value != null && mounted && !_loading) {
        setState(() {
          _amount = value;
          _amountError = _validateAmount(value);
        });
      }
    } finally {
      _pickingAmount = false;
    }
  }

  Future<void> _submit() async {
    if (_loading) return;
    if (!widget.campaign.acceptsDonation) {
      showSnack(context, 'Kampanye tidak menerima donasi dana.');
      return;
    }
    final amountError = _validateAmount(_amount);
    if (amountError != null) {
      setState(() => _amountError = amountError);
      showSnack(context, amountError);
      return;
    }
    final amount = _amount!;
    final payload = '$amount|$_anonymous|${_message.text.trim()}';
    if (_requestId != null && payload != _submittedPayload) {
      showSnack(
        context,
        'Periksa transaksi sebelumnya di Riwayat sebelum mengubah donasi.',
      );
      return;
    }
    _requestId ??= const Uuid().v4();
    _submittedPayload = payload;
    setState(() => _loading = true);
    try {
      final checkout = await DonationService.createDonation(
        campaignId: widget.campaign.id,
        requestId: _requestId!,
        amount: amount,
        isAnonymous: _anonymous,
        message: _message.text,
      );
      if (!mounted) return;
      Navigator.pushReplacementNamed(
        context,
        AppRoutes.paymentStatus,
        arguments: PaymentArgs(
          donationId: checkout.donationId,
          redirectUrl: checkout.redirectUrl,
          amount: amount,
          campaignTitle: widget.campaign.title,
          openImmediately: false,
        ),
      );
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.campaign;
    return ItsPage(
      title: 'Donasi Dana',
      bottom: PrimaryButton(
        label: 'Lanjutkan Pembayaran',
        isLoading: _loading,
        onPressed: c.acceptsDonation ? _submit : null,
      ),
      children: [
        InfoCard(
          overline: joinLabel(['Dana', c.statusLabel]),
          title: c.title,
          children: [
            Text(c.story, maxLines: 2, overflow: TextOverflow.ellipsis),
          ],
        ),
        InfoCard(
          title: 'Nominal donasi',
          children: [
            const FieldLabel('Nominal'),
            InkWell(
              onTap: _loading || _requestId != null ? null : _pickAmount,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: InputDecoration(
                  suffixIcon: const Icon(Icons.expand_more),
                  errorText: _amountError,
                ),
                child: Text(
                  _amount == null ? 'Pilih nominal' : formatRupiah(_amount!),
                  style: TextStyle(
                    fontSize: 16,
                    color: _amount == null
                        ? AppColors.textSecondary
                        : AppColors.textPrimary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const CardText('Minimum donasi Rp5.000.', muted: true),
          ],
        ),
        InfoCard(
          title: 'Identitas & dukungan',
          children: [
            const FieldLabel('Tampilkan nama'),
            DropdownButtonFormField<bool>(
              initialValue: _anonymous,
              isExpanded: true,
              items: [
                DropdownMenuItem(
                  value: false,
                  child: Text(_displayName, overflow: TextOverflow.ellipsis),
                ),
                const DropdownMenuItem(value: true, child: Text('Anonim')),
              ],
              onChanged: _loading || _requestId != null
                  ? null
                  : (v) => setState(() => _anonymous = v ?? false),
            ),
            const FieldLabel('Pesan dukungan (opsional)'),
            TextField(
              controller: _message,
              enabled: !_loading && _requestId == null,
              maxLines: 3,
              maxLength: 255,
              decoration: const InputDecoration(
                hintText: 'Tulis pesan untuk penerima bantuan.',
              ),
            ),
          ],
        ),
        InfoCard(
          title: 'Ringkasan',
          children: [
            CardText(
              'Total donasi: ${_amount == null ? '-' : formatRupiah(_amount!)}',
            ),
            const CardText(
              'Metode pembayaran dipilih melalui halaman Midtrans.',
              muted: true,
            ),
          ],
        ),
      ],
    );
  }
}
