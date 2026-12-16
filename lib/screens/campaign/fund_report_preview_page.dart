import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/services/campaign_service.dart';
import 'package:itsbisa/services/file_pick_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/image_preview_dialog.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/primary_button.dart';

/// Isi laporan yang belum dipublikasikan.
class ReportDraft {
  const ReportDraft({
    required this.campaign,
    required this.disbursedAmount,
    required this.description,
    required this.totalUsed,
    required this.evidence,
    this.alreadyReported = 0,
  });

  final Campaign campaign;
  final int disbursedAmount;
  final String description;
  final int totalUsed;
  final List<PickedFile> evidence;
  final int alreadyReported;
}

/// Figma S08.07 "Laporan Bantuan Dana": pratinjau milik penggalang + tombol Publikasikan.
/// Setelah dipublikasikan, konten yang sama tampil di detail kampanye untuk publik.
class FundReportPreviewPage extends StatefulWidget {
  const FundReportPreviewPage({super.key, required this.draft});

  final ReportDraft draft;

  @override
  State<FundReportPreviewPage> createState() => _FundReportPreviewPageState();
}

class _FundReportPreviewPageState extends State<FundReportPreviewPage> {
  bool _publishing = false;

  Future<void> _publish() async {
    if (_publishing) return;
    final d = widget.draft;
    setState(() => _publishing = true);
    try {
      await CampaignService.submitReport(
        campaignId: d.campaign.id,
        description: d.description,
        totalUsed: d.totalUsed,
        evidence: d.evidence,
      );
      if (!mounted) return;
      showSnack(context, 'Laporan dipublikasikan. Terima kasih!');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.draft;
    final remainingAfter = d.disbursedAmount <= 0
        ? 0
        : (d.disbursedAmount - d.alreadyReported - d.totalUsed).clamp(
            0,
            d.disbursedAmount,
          );
    return ItsPage(
      title: 'Laporan Bantuan Dana',
      bottom: PrimaryButton(
        label: 'Publikasikan Laporan',
        isLoading: _publishing,
        onPressed: _publish,
      ),
      children: [
        InfoCard(
          overline: 'Laporan penggunaan dana',
          title: d.campaign.title,
          children: [
            CardText('Total bantuan: ${formatRupiah(d.disbursedAmount)}'),
            if (d.alreadyReported > 0)
              CardText('Sudah dilaporkan: ${formatRupiah(d.alreadyReported)}'),
            CardText('Laporan ini: ${formatRupiah(d.totalUsed)}', bold: true),
            CardText(
              'Sisa setelah laporan ini: ${formatRupiah(remainingAfter)}',
              color: remainingAfter > 0 ? AppColors.primary : AppColors.success,
              bold: remainingAfter == 0,
            ),
          ],
        ),
        InfoCard(
          title: 'Ringkasan penggunaan',
          children: [CardText(d.description)],
        ),
        InfoCard(
          title: 'Bukti penggunaan',
          children: [
            SizedBox(
              height: 88,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: d.evidence.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) => TappableImagePreview(
                  onTap: () => ImagePreviewDialog.showMemory(
                    context,
                    d.evidence[i].bytes,
                    title: 'Bukti penggunaan dana ${i + 1}',
                  ),
                  child: Image.memory(
                    d.evidence[i].bytes,
                    width: 88,
                    height: 88,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const CardText(
              'Dokumentasi penggunaan ditampilkan pada laporan yang dipublikasikan.',
              muted: true,
            ),
          ],
        ),
        const InfoCard(
          title: 'Transparansi bantuan',
          children: [
            CardText(
              'Setelah dipublikasikan, laporan dapat dibaca melalui halaman kampanye.',
            ),
          ],
        ),
      ],
    );
  }
}
