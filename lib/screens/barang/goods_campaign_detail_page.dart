import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/services/campaign_service.dart';
import 'package:itsbisa/services/goods_donor_service.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/campaign_cover.dart';
import 'package:itsbisa/widgets/goods_distribution_report_section.dart';
import 'package:itsbisa/widgets/image_preview_dialog.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/primary_button.dart';
import 'package:itsbisa/widgets/refresh_visible_page.dart';
import 'package:itsbisa/widgets/share_campaign_sheet.dart';

/// Detail kampanye barang (Figma S02.05 "Campaign Detail Goods", F15/F04):
/// ringkasan kampanye + gambar sampul, tentang kampanye, kebutuhan barang & progresnya,
/// cara membantu, tombol "Tawarkan Barang" untuk donatur, dan laporan penyaluran (F16).
class GoodsCampaignDetailPage extends StatefulWidget {
  const GoodsCampaignDetailPage({super.key, required this.campaign});

  final Campaign campaign;

  @override
  State<GoodsCampaignDetailPage> createState() =>
      _GoodsCampaignDetailPageState();
}

class _GoodsDetailData {
  const _GoodsDetailData(this.campaign, this.needs);

  final Campaign campaign;
  final List<GoodsNeed> needs;
}

class _GoodsCampaignDetailPageState extends State<GoodsCampaignDetailPage>
    with RefreshVisiblePage<GoodsCampaignDetailPage> {
  @override
  List<String> get refreshTables => const [
    'campaigns',
    'campaign_goods_needs',
    'goods_donations',
    'goods_delivery_reports',
  ];

  @override
  Future<void> refreshVisibleData() => _refresh();

  Campaign? _lastCampaign;
  late Future<_GoodsDetailData> _future = _load();

  String? get _uid => Supabase.instance.client.auth.currentUser?.id;

  Future<Campaign> _fetchCampaignOrFallback(String id) async {
    try {
      final latest = await CampaignService.fetchCampaign(id);
      if (latest != null) {
        _lastCampaign = latest;
        return latest;
      }
    } catch (_) {}
    return _lastCampaign ?? widget.campaign;
  }

  Future<_GoodsDetailData> _load() async {
    final id = widget.campaign.id;
    final (campaign, needs) = await (
      _fetchCampaignOrFallback(id),
      GoodsDonorService.fetchNeeds(id),
    ).wait;
    return _GoodsDetailData(campaign, needs);
  }

  Future<void> _refresh() async {
    setState(() {
      _future = _load();
    });
    try {
      await _future;
    } catch (_) {
      // Kesalahan ditampilkan oleh FutureBuilder.
    }
  }

  Future<void> _go(String route, Campaign campaign) async {
    await Navigator.pushNamed(context, route, arguments: campaign);
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;

    return FutureBuilder<_GoodsDetailData>(
      future: _future,
      builder: (context, snap) {
        final c = snap.data?.campaign ?? _lastCampaign ?? widget.campaign;
        final needs = snap.data?.needs;
        final isOwner = uid != null && c.ownerId == uid;
        final isDeadlineOpen =
            c.deadline == null || c.deadline!.isAfter(DateTime.now());
        final hasOpenQuota =
            needs != null && needs.any((n) => n.remainingForApproval > 0);
        final canOffer =
            !isOwner && c.isActive && isDeadlineOpen && hasOpenQuota;

        return ItsPage(
          title: 'Detail Kampanye',
          onRefresh: _refresh,
          actions: [
            IconButton(
              icon: const Icon(Icons.share_outlined),
              tooltip: 'Bagikan kampanye',
              onPressed: () => ShareCampaignSheet.show(context, c),
            ),
          ],
          bottom: canOffer
              ? PrimaryButton(
                  label: 'Tawarkan Barang',
                  onPressed: () => _go(AppRoutes.goodsOffer, c),
                )
              : null,
          children: [
            _SummaryCard(campaign: c),
            if (isOwner)
              InfoCard(
                overline: joinLabel(['Kampanye Anda', c.statusLabel]),
                title: 'Kelola kampanye barang',
                titleSize: 16,
                children: [
                  const CardText(
                    'Pantau tawaran masuk dan catat penyaluran barang.',
                  ),
                  CardButton(
                    label: 'Kelola Tawaran Barang',
                    onPressed: () => _go(AppRoutes.goodsManage, c),
                  ),
                  CardButton(
                    label: 'Catat Penyaluran',
                    onPressed: () => _go(AppRoutes.goodsDistribution, c),
                  ),
                ],
              ),
            InfoCard(
              title: 'Tentang kampanye',
              children: [
                CardText(
                  c.story.trim().isEmpty
                      ? 'Belum ada deskripsi kampanye.'
                      : c.story.trim(),
                ),
              ],
            ),
            InfoCard(
              title: 'Kebutuhan barang',
              children: [
                if (snap.hasError)
                  ErrorRetry(error: snap.error!, onRetry: _refresh)
                else if (needs == null)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (needs.isEmpty)
                  const CardText(
                    'Pemilik belum menambahkan daftar kebutuhan.',
                    muted: true,
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final n in needs) _NeedTile(need: n),
                      const CardText(
                        'Perolehan bertambah setelah barang dikonfirmasi '
                        'diterima oleh penggalang.',
                        muted: true,
                      ),
                    ],
                  ),
              ],
            ),
            const InfoCard(
              title: 'Cara membantu',
              children: [
                CardText(
                  'Pilih kebutuhan → Tawarkan barang → Tinjauan penggalang → Serah terima.',
                  muted: true,
                ),
              ],
            ),
            GoodsDistributionReportSection(
              campaign: c,
              padding: EdgeInsets.zero,
              onOpenFullReport: () => _go(AppRoutes.goodsReport, c),
            ),
          ],
        );
      },
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.campaign});

  final Campaign campaign;

  @override
  Widget build(BuildContext context) {
    final c = campaign;
    final categoryLabel = c.category.isEmpty ? 'Bantuan' : c.category;
    return InfoCard(
      children: [
        if ((c.coverImageUrl ?? '').trim().isNotEmpty)
          TappableImagePreview(
            onTap: () => ImagePreviewDialog.showNetwork(
              context,
              c.coverImageUrl!,
              title: c.title,
            ),
            child: CampaignCover(url: c.coverImageUrl, height: 170, radius: 12),
          )
        else
          CampaignCover(url: c.coverImageUrl, height: 170, radius: 12),
        const SizedBox(height: 12),
        Text(
          'BARANG · $categoryLabel',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppColors.primaryDark,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          c.title,
          style: const TextStyle(
            fontSize: 22,
            height: 1.25,
            fontWeight: FontWeight.w700,
            color: AppColors.navy,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          c.isActive
              ? 'Kampanye aktif · Sisa ${c.daysLeft} hari'
              : '${c.statusLabel} · Berakhir ${formatDate(c.deadline)}',
          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Flexible(
              child: Text(
                'Penggalang · ${c.organizer}',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            if (c.isVerified) ...[
              const SizedBox(width: 4),
              const Icon(Icons.verified, size: 16, color: AppColors.verified),
            ],
          ],
        ),
      ],
    );
  }
}

class _NeedTile extends StatelessWidget {
  const _NeedTile({required this.need});

  final GoodsNeed need;

  @override
  Widget build(BuildContext context) {
    final n = need;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${n.itemName} · ${n.quantityReceived} diterima dari target ${n.quantityNeeded} ${n.unit.toLowerCase()}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: n.progress,
              minHeight: 5,
              backgroundColor: AppColors.primaryLight,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            n.remaining == 0
                ? 'Kebutuhan terpenuhi'
                : 'Masih dibutuhkan ${n.remaining} ${n.unit.toLowerCase()}',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.primaryDark,
            ),
          ),
          if (n.acceptedQuantity > 0) ...[
            const SizedBox(height: 2),
            Text(
              '${n.acceptedQuantity} ${n.unit} sedang diproses · sisa kuota ${n.remainingForApproval} ${n.unit}',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
