import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/campaign_cover.dart';
import 'package:itsbisa/widgets/primary_button.dart';

/// Kartu kampanye (dipakai di Home dan halaman Donasi).
/// width: isi angka untuk daftar menyamping, kosongkan untuk lebar penuh.
class CampaignCard extends StatelessWidget {
  const CampaignCard({
    super.key,
    required this.campaign,
    this.onTap,
    this.onDonate,
    this.width,
    this.goodsSummary,
  });

  final Campaign campaign;
  final VoidCallback? onTap;
  final VoidCallback? onDonate;
  final double? width;
  final GoodsNeed? goodsSummary;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Card(
        color: AppColors.surface,
        elevation: 1,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: InkWell(
          onTap: onTap,
          child: campaign.isMoney
              ? _MoneyCardBody(campaign: campaign, onDonate: onDonate)
              : _GoodsCardBody(
                  campaign: campaign,
                  goodsSummary: goodsSummary,
                  onAction: onDonate,
                ),
        ),
      ),
    );
  }
}

class _MoneyCardBody extends StatelessWidget {
  const _MoneyCardBody({required this.campaign, required this.onDonate});

  final Campaign campaign;
  final VoidCallback? onDonate;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        CampaignCover(url: campaign.coverImageUrl),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _OrganizerRow(campaign: campaign),
              const SizedBox(height: 4),
              Text(
                campaign.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: campaign.progress,
                  minHeight: 5,
                  backgroundColor: AppColors.border,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  children: [
                    const Text('Terkumpul', style: TextStyle(fontSize: 12)),
                    Text(
                      'Sisa ${campaign.daysLeft} hari',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
              Text(
                formatRupiah(campaign.collectedAmount),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if (onDonate != null) ...[
                const SizedBox(height: 10),
                PrimaryButton(label: 'Donasi', height: 38, onPressed: onDonate),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Tata letak kartu barang mengikuti Figma S02.02 "Campaign / Goods".
class _GoodsCardBody extends StatelessWidget {
  const _GoodsCardBody({
    required this.campaign,
    required this.goodsSummary,
    required this.onAction,
  });

  final Campaign campaign;
  final GoodsNeed? goodsSummary;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final categoryLabel = campaign.category.isEmpty
        ? 'Bantuan'
        : campaign.category;
    final isReported = campaign.status == CampaignStatus.reported;
    final needText = goodsSummary != null
        ? '${goodsSummary!.itemName}: ${goodsSummary!.receivedQuantity} dari '
              '${goodsSummary!.targetQuantity} ${goodsSummary!.unit.toLowerCase()} diterima'
        : isReported
        ? 'Penyaluran bantuan selesai'
        : 'Kebutuhan bantuan barang';
    final progressValue = isReported ? 1.0 : (goodsSummary?.progress ?? 0.0);
    final statusText = isReported
        ? 'Penyaluran dilaporkan'
        : campaign.isActive
        ? 'Sisa ${campaign.daysLeft} hari · Kampanye aktif'
        : campaign.statusLabel;

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if ((campaign.coverImageUrl ?? '').isNotEmpty)
            CampaignCover(url: campaign.coverImageUrl, height: 128, radius: 10)
          else
            Container(
              height: 64,
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.centerLeft,
              child: const Icon(
                Icons.inventory_2_outlined,
                size: 30,
                color: AppColors.textSecondary,
              ),
            ),
          const SizedBox(height: 8),
          Text(
            'BARANG · $categoryLabel',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryDark,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            campaign.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15.5,
              height: 1.25,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 4),
          _OrganizerRow(campaign: campaign),
          const SizedBox(height: 8),
          Text(
            needText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: progressValue,
              minHeight: 4,
              backgroundColor: AppColors.primaryLight,
              color: isReported ? AppColors.success : AppColors.primary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            statusText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isReported ? FontWeight.w600 : FontWeight.w400,
              color: isReported ? AppColors.success : AppColors.textSecondary,
            ),
          ),
          if (onAction != null) ...[
            const SizedBox(height: 10),
            PrimaryButton(
              label: isReported ? 'Lihat Laporan' : 'Lihat Kebutuhan',
              height: 40,
              onPressed: onAction,
            ),
          ],
        ],
      ),
    );
  }
}

class _OrganizerRow extends StatelessWidget {
  const _OrganizerRow({required this.campaign});

  final Campaign campaign;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Flexible(
          child: Text(
            campaign.organizer,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        if (campaign.isVerified) ...[
          const SizedBox(width: 4),
          const Icon(Icons.verified, size: 14, color: AppColors.verified),
        ],
      ],
    );
  }
}
