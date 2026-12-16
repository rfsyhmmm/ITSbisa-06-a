import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/widgets/campaign_card.dart';

/// Menentukan rute tujuan saat kartu atau tombol aksi kampanye diketuk.
String resolveCampaignCardRoute(Campaign c, {bool donate = false}) {
  if (!c.isMoney) {
    return donate && c.status == CampaignStatus.reported
        ? AppRoutes.goodsReport
        : AppRoutes.campaignDetail;
  }
  return donate ? AppRoutes.donationForm : AppRoutes.campaignDetail;
}

/// Judul sub-bagian untuk daftar Bantuan Dana / Bantuan Barang.
class CampaignListSubheader extends StatelessWidget {
  const CampaignListSubheader(
    this.text, {
    super.key,
    this.padding = EdgeInsets.zero,
  });

  final String text;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }
}

/// Daftar kampanye dana menyamping (horizontal), dipakai bersama oleh Home & Donasi.
class HorizontalMoneyCampaignList extends StatelessWidget {
  const HorizontalMoneyCampaignList({
    super.key,
    required this.campaigns,
    required this.onOpen,
    this.padding = EdgeInsets.zero,
  });

  final List<Campaign> campaigns;
  final void Function(Campaign c, {bool donate}) onOpen;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      clipBehavior: Clip.none,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < campaigns.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              CampaignCard(
                campaign: campaigns[i],
                width: 204,
                fillHeight: true,
                onTap: () => onOpen(campaigns[i]),
                onDonate: campaigns[i].acceptsDonation
                    ? () => onOpen(campaigns[i], donate: true)
                    : null,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Daftar kampanye barang menurun (vertikal), dipakai bersama oleh Home & Donasi.
class VerticalGoodsCampaignList extends StatelessWidget {
  const VerticalGoodsCampaignList({
    super.key,
    required this.campaigns,
    required this.goodsNeeds,
    required this.onOpen,
    this.padding = EdgeInsets.zero,
  });

  final List<Campaign> campaigns;
  final Map<String, GoodsNeed> goodsNeeds;
  final void Function(Campaign c, {bool donate}) onOpen;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Column(
        children: [
          for (var i = 0; i < campaigns.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            CampaignCard(
              campaign: campaigns[i],
              goodsSummary: goodsNeeds[campaigns[i].id],
              onTap: () => onOpen(campaigns[i]),
              onDonate:
                  (campaigns[i].isActive ||
                      campaigns[i].status == CampaignStatus.reported)
                  ? () => onOpen(campaigns[i], donate: true)
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}
