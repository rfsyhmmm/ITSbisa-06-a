import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/campaign_extras.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/screens/campaign/fund_report_preview_page.dart';
import 'package:itsbisa/services/file_pick_service.dart';
import 'package:itsbisa/services/campaign_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/primary_button.dart';

/// Figma S08.06 "Laporan Penggunaan Dana" (F12): isi pertanggungjawaban + bukti.
/// "Tinjau Laporan" membuka S08.07 untuk dipublikasikan.
class FundReportPage extends StatefulWidget {
  const FundReportPage({super.key, required this.campaign});

  final Campaign campaign;

  @override
  State<FundReportPage> createState() => _FundReportPageState();
}

class _FundReportPageState extends State<FundReportPage> {
  static const _maxEvidence = 6;

  final _formKey = GlobalKey<FormState>();
  final _description = TextEditingController();
  late final _total = TextEditingController(
    text: formatThousands(widget.campaign.collectedAmount),
  );
  final List<PickedFile> _evidence = [];
  int? _disbursedAmount;
  int _alreadyReported = 0;
  int _remainingAmount = 0;
  Object? _loadError;
  @override
  void initState() {
    super.initState();
    _loadAmount();
  }

  Future<void> _loadAmount() async {
    try {
      final results = await Future.wait<Object?>([
        CampaignService.fetchDisbursement(widget.campaign.id),
        CampaignService.fetchReports(widget.campaign.id),
      ]);
      final d = results[0] as Disbursement?;
      final reports = results[1] as List<FundReport>;
      if (d == null || d.status != 'paid') {
        throw const ItsbisaException('Dana belum dicairkan');
      }
      final alreadyReported = reports.fold<int>(
        0,
        (sum, r) => sum + r.totalUsed,
      );
      final remaining = calculateRemainingReportable(
        disbursedAmount: d.amount,
        reports: reports,
      );
      if (mounted) {
        setState(() {
          _disbursedAmount = d.amount;
          _alreadyReported = alreadyReported;
          _remainingAmount = remaining;
          _loadError = null;
          _total.text = formatThousands(remaining);
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  @override
  void dispose() {
    _description.dispose();
    _total.dispose();
    super.dispose();
  }

  Future<void> _addEvidence() async {
    if (_disbursedAmount != null && _remainingAmount <= 0) return;
    if (_evidence.length >= _maxEvidence) {
      showSnack(context, 'Maksimal $_maxEvidence bukti');
      return;
    }
    try {
      final file = await FilePickService.pickImage();
      if (file != null && mounted) setState(() => _evidence.add(file));
    } catch (e) {
      if (mounted) {
        showSnack(context, e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _review() async {
    if (_disbursedAmount == null || _remainingAmount <= 0) return;
    if (!_formKey.currentState!.validate()) return;
    if (_evidence.isEmpty) {
      showSnack(context, 'Lampirkan minimal satu bukti penggunaan');
      return;
    }
    final published = await Navigator.pushNamed(
      context,
      AppRoutes.fundReportPreview,
      arguments: ReportDraft(
        campaign: widget.campaign,
        disbursedAmount: _disbursedAmount!,
        alreadyReported: _alreadyReported,
        description: _description.text.trim(),
        totalUsed: parseRupiah(_total.text),
        evidence: List.of(_evidence),
      ),
    );
    if (published == true && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.campaign;
    final fullyReported = _disbursedAmount != null && _remainingAmount <= 0;
    return Form(
      key: _formKey,
      child: ItsPage(
        title: 'Laporan Penggunaan Dana',
        bottom: PrimaryButton(
          label: 'Tinjau Laporan',
          onPressed: (_disbursedAmount == null || fullyReported)
              ? null
              : _review,
        ),
        children: [
          if (_loadError != null)
            ErrorRetry(error: _loadError!, onRetry: _loadAmount),
          InfoCard(
            overline: 'Dana dicairkan',
            title: c.title,
            children: [
              CardText(
                'Dana dicairkan: ${formatRupiah(_disbursedAmount ?? 0)}',
              ),
              CardText('Sudah dilaporkan: ${formatRupiah(_alreadyReported)}'),
              CardText(
                'Sisa belum dilaporkan: ${formatRupiah(_remainingAmount)}',
                bold: true,
                color: fullyReported ? AppColors.success : AppColors.primary,
              ),
              if (fullyReported)
                const CardText(
                  'Seluruh dana pencairan sudah dilaporkan.',
                  color: AppColors.success,
                  bold: true,
                ),
            ],
          ),
          InfoCard(
            title: 'Pertanggungjawaban',
            children: [
              const FieldLabel('Penggunaan dana'),
              TextFormField(
                controller: _description,
                enabled: !fullyReported,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: 'Jelaskan penggunaan bantuan dan manfaatnya bagi penerima.',
                ),
                validator: (v) => (v == null || v.trim().length < 20)
                    ? 'Minimal 20 karakter'
                    : null,
              ),
              const FieldLabel('Total dana yang digunakan'),
              TextFormField(
                controller: _total,
                enabled: !fullyReported,
                keyboardType: TextInputType.number,
                inputFormatters: [ThousandsInputFormatter()],
                decoration: const InputDecoration(prefixText: 'Rp '),
                validator: (v) {
                  final amount = parseRupiah(v ?? '');
                  if (amount <= 0) return 'Wajib diisi';
                  if (_disbursedAmount != null && amount > _remainingAmount) {
                    return 'Melebihi sisa dana yang belum dilaporkan (${formatRupiah(_remainingAmount)})';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              UploadTile(
                title: 'Bukti penggunaan',
                caption:
                    'Lampirkan foto nota atau bukti penggunaan bantuan (maks. $_maxEvidence).',
                onTap: _addEvidence,
                files: [
                  for (var i = 0; i < _evidence.length; i++)
                    (
                      name: _evidence[i].name,
                      onRemove: () => setState(() => _evidence.removeAt(i)),
                    ),
                ],
              ),
            ],
          ),
          const InfoCard(
            title: 'Sebelum publikasi',
            children: [
              CardText(
                'Pastikan bukti tidak membuka informasi rekening atau data pribadi yang tidak diperlukan.',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
