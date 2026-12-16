import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/campaign_cover.dart';
import 'package:itsbisa/widgets/primary_button.dart';

/// Kartu kampanye (dipakai di Home dan halaman Donasi).
/// width: isi angka untuk daftar menyamping, kosongkan untuk lebar penuh.
/// fillHeight: set true di dalam carousel horizontal (`IntrinsicHeight` + `Row`)
/// agar semua kartu memiliki tinggi seragam dan tombol CTA rata bawah.
class CampaignCard extends StatelessWidget {
  const CampaignCard({
    super.key,
    required this.campaign,
    this.onTap,
    this.onDonate,
    this.width,
    this.goodsSummary,
    this.fillHeight = false,
  });

  final Campaign campaign;
  final VoidCallback? onTap;
  final VoidCallback? onDonate;
  final double? width;
  final GoodsNeed? goodsSummary;
  final bool fillHeight;

  @override
  Widget build(BuildContext context) {
    final isCompact = width != null;
    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        color: AppColors.surface,
        elevation: 1,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: InkWell(
          onTap: onTap,
          child: campaign.isMoney
              ? _MoneyCardBody(
                  campaign: campaign,
                  onDonate: onDonate,
                  isCompact: isCompact,
                  fillHeight: fillHeight,
                )
              : _GoodsCardBody(
                  campaign: campaign,
                  goodsSummary: goodsSummary,
                  onAction: onDonate,
                  isCompact: isCompact,
                  fillHeight: fillHeight,
                ),
        ),
      ),
    );
  }
}

class _MoneyCardBody extends StatelessWidget {
  const _MoneyCardBody({
    required this.campaign,
    required this.onDonate,
    required this.isCompact,
    required this.fillHeight,
  });

  final Campaign campaign;
  final VoidCallback? onDonate;
  final bool isCompact;
  final bool fillHeight;

  @override
  Widget build(BuildContext context) {
    final categoryLabel = campaign.category.trim().isEmpty
        ? 'Bantuan'
        : campaign.category.trim();
    final coverHeight = isCompact ? 112.0 : 128.0;

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: fillHeight ? MainAxisSize.max : MainAxisSize.min,
        children: [
          CampaignCover(
            url: campaign.coverImageUrl,
            height: coverHeight,
            radius: 10,
          ),
          const SizedBox(height: 8),
          Text(
            'DANA · $categoryLabel',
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
            style: TextStyle(
              fontSize: isCompact ? 14 : 15,
              height: 1.25,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          _OrganizerRow(campaign: campaign),
          const SizedBox(height: 10),
          if (fillHeight) const Spacer(),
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
              runSpacing: 2,
              children: [
                const Text(
                  'Terkumpul',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                Text(
                  'Sisa ${campaign.daysLeft} hari',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            formatRupiah(campaign.collectedAmount),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          if (onDonate != null) ...[
            const SizedBox(height: 10),
            PrimaryButton(label: 'Donasi', height: 38, onPressed: onDonate),
          ],
        ],
      ),
    );
  }
}

/// Tata letak kartu barang mengikuti Figma S02.02 "Campaign / Goods".
class _GoodsCardBody extends StatelessWidget {
  const _GoodsCardBody({
    required this.campaign,
    required this.goodsSummary,
    required this.onAction,
    required this.isCompact,
    required this.fillHeight,
  });

  final Campaign campaign;
  final GoodsNeed? goodsSummary;
  final VoidCallback? onAction;
  final bool isCompact;
  final bool fillHeight;

  @override
  Widget build(BuildContext context) {
    final categoryLabel = campaign.category.trim().isEmpty
        ? 'Bantuan'
        : campaign.category.trim();
    final coverHeight = isCompact ? 112.0 : 128.0;
    final hasCover = (campaign.coverImageUrl ?? '').trim().isNotEmpty;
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
        mainAxisSize: fillHeight ? MainAxisSize.max : MainAxisSize.min,
        children: [
          if (hasCover)
            CampaignCover(
              url: campaign.coverImageUrl,
              height: coverHeight,
              radius: 10,
            )
          else
            Container(
              height: isCompact ? coverHeight : 64,
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: isCompact ? Alignment.center : Alignment.centerLeft,
              child: Icon(
                Icons.inventory_2_outlined,
                size: isCompact ? 36 : 30,
                color: isCompact ? AppColors.primary : AppColors.textSecondary,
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
            style: TextStyle(
              fontSize: isCompact ? 14 : 15,
              height: 1.25,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          _OrganizerRow(campaign: campaign),
          const SizedBox(height: 10),
          if (fillHeight) const Spacer(),
          Text(
            needText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progressValue,
              minHeight: 5,
              backgroundColor: AppColors.border,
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
              height: 38,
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
