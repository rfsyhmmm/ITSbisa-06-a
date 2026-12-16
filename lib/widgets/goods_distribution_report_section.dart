import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/goods_distribution.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/services/goods_distribution_service.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/image_preview_dialog.dart';
import 'package:itsbisa/widgets/its_ui.dart';

/// Bagian "Laporan Penyaluran" publik untuk halaman Detail Kampanye Barang (F16).
/// Menampilkan state loading, empty, error (+ coba lagi), serta laporan publik.
class GoodsDistributionReportSection extends StatefulWidget {
  const GoodsDistributionReportSection({
    super.key,
    required this.campaign,
    this.onOpenFullReport,
    this.padding = const EdgeInsets.fromLTRB(16, 20, 16, 0),
  });

  final Campaign campaign;
  final VoidCallback? onOpenFullReport;
  final EdgeInsetsGeometry padding;

  @override
  State<GoodsDistributionReportSection> createState() =>
      _GoodsDistributionReportSectionState();
}

class _GoodsDistributionReportSectionState
    extends State<GoodsDistributionReportSection> {
  late Future<GoodsPublicReportData> _future =
      GoodsDistributionService.fetchPublicReport(widget.campaign);

  @override
  void didUpdateWidget(covariant GoodsDistributionReportSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.campaign.id != widget.campaign.id ||
        oldWidget.campaign.status != widget.campaign.status) {
      _reload();
    }
  }

  void _reload() {
    setState(() {
      _future = GoodsDistributionService.fetchPublicReport(widget.campaign);
    });
  }

  void _openReportPage() {
    if (widget.onOpenFullReport != null) {
      widget.onOpenFullReport!();
    } else {
      Navigator.pushNamed(
        context,
        AppRoutes.goodsReport,
        arguments: widget.campaign,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: widget.padding,
      child: FutureBuilder<GoodsPublicReportData>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done && !snap.hasData) {
            return const InfoCard(
              title: 'Laporan Penyaluran',
              titleSize: 16,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ],
            );
          }

          if (snap.hasError) {
            return InfoCard(
              title: 'Laporan Penyaluran',
              titleSize: 16,
              children: [ErrorRetry(error: snap.error!, onRetry: _reload)],
            );
          }

          final data = snap.data!;
          final report = data.report;
          if (!data.isPublished || report == null) {
            return const InfoCard(
              title: 'Laporan Penyaluran',
              titleSize: 16,
              children: [
                CardText(
                  'Belum ada laporan penyaluran barang.',
                  muted: true,
                ),
              ],
            );
          }

          final itemTotals = data.itemTotals;
          return InfoCard(
            overline: report.publishedAt != null
                ? 'Dipublikasikan ${formatDate(report.publishedAt)}'
                : 'Laporan penyaluran',
            overlineColor: AppColors.success,
            title: 'Laporan Penyaluran',
            titleSize: 16,
            children: [
              if (itemTotals.isNotEmpty) ...[
                const CardText('Barang tersalurkan:', bold: true),
                for (final item in itemTotals)
                  CardText('• ${item.itemName}: ${item.quantity} ${item.unit}'),
                const SizedBox(height: 4),
              ],
              CardText(report.description),
              if (data.photoUrls.isNotEmpty) ...[
                const SizedBox(height: 8),
                SizedBox(
                  height: 84,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: data.photoUrls.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, i) => TappableImagePreview(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => ImagePreviewDialog.showNetwork(
                        context,
                        data.photoUrls[i],
                        title: 'Dokumentasi penyaluran',
                      ),
                      child: Image.network(
                        data.photoUrls[i],
                        width: 84,
                        height: 84,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          width: 84,
                          height: 84,
                          color: AppColors.primaryLight,
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.broken_image_outlined,
                            size: 20,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              CardButton(
                label: 'Lihat Laporan Penyaluran',
                onPressed: _openReportPage,
              ),
            ],
          );
        },
      ),
    );
  }
}
