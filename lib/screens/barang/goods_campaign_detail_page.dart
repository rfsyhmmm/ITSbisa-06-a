import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/services/goods_donor_service.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/campaign_cover.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/primary_button.dart';
import 'package:itsbisa/widgets/status_chip.dart';

/// Detail kampanye barang (F15): kebutuhan barang dan progresnya, tombol
/// "Tawarkan Barang" untuk donatur, dan pintu ke laporan penyaluran.
class GoodsCampaignDetailPage extends StatefulWidget {
  const GoodsCampaignDetailPage({super.key, required this.campaign});

  final Campaign campaign;

  @override
  State<GoodsCampaignDetailPage> createState() =>
      _GoodsCampaignDetailPageState();
}

class _GoodsCampaignDetailPageState extends State<GoodsCampaignDetailPage> {
  late Future<List<GoodsNeed>> _future = GoodsDonorService.fetchNeeds(
    widget.campaign.id,
  );

  String? get _uid => Supabase.instance.client.auth.currentUser?.id;

  Future<void> _refresh() async {
    setState(() {
      _future = GoodsDonorService.fetchNeeds(widget.campaign.id);
    });
    try {
      await _future;
    } catch (_) {
      // Kesalahan ditampilkan oleh FutureBuilder.
    }
  }

  Future<void> _go(String route) async {
    await Navigator.pushNamed(context, route, arguments: widget.campaign);
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.campaign;
    final uid = _uid;
    final isOwner = uid != null && c.ownerId == uid;
    return Scaffold(
      appBar: AppBar(title: const Text('Detail Kampanye')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            CampaignCover(url: c.coverImageUrl, height: 200),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: _Header(campaign: c),
            ),
            if (isOwner)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: InfoCard(
                  overline: joinLabel(['Kampanye Anda', c.statusLabel]),
                  title: 'Kelola kampanye barang',
                  titleSize: 16,
                  children: [
                    const CardText(
                      'Pantau tawaran masuk dan catat penyaluran barang.',
                    ),
                    CardButton(
                      label: 'Kelola Tawaran Barang',
                      onPressed: () => _go(AppRoutes.goodsManage),
                    ),
                    CardButton(
                      label: 'Catat Penyaluran',
                      onPressed: () => _go(AppRoutes.goodsDistribution),
                    ),
                  ],
                ),
              ),
            _Section(
              title: 'Cerita',
              child: Text(c.story, style: const TextStyle(height: 1.5)),
            ),
            _Section(
              title: 'Kebutuhan Barang',
              child: FutureBuilder<List<GoodsNeed>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.hasError) {
                    return ErrorRetry(error: snap.error!, onRetry: _refresh);
                  }
                  final needs = snap.data;
                  if (needs == null) {
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (needs.isEmpty) {
                    return const Text(
                      'Pemilik belum menambahkan daftar kebutuhan.',
                      style: TextStyle(color: AppColors.textSecondary),
                    );
                  }
                  return Column(
                    children: [for (final n in needs) _NeedTile(need: n)],
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
              child: InfoCard(
                title: 'Laporan penyaluran',
                titleSize: 16,
                children: [
                  const CardText(
                    'Lihat barang apa saja yang sudah disalurkan.',
                    muted: true,
                  ),
                  CardButton(
                    label: 'Lihat Laporan Penyaluran',
                    onPressed: () => _go(AppRoutes.goodsReport),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: !isOwner && c.isActive
          ? SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: PrimaryButton(
            label: 'Tawarkan Barang',
            color: AppColors.navy,
            onPressed: () => _go(AppRoutes.goodsOffer),
          ),
        ),
      )
          : null,
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.campaign});

  final Campaign campaign;

  @override
  Widget build(BuildContext context) {
    final c = campaign;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const StatusChip(label: 'Bantuan Barang'),
            if (c.category.isNotEmpty) ...[
              const SizedBox(width: 8),
              StatusChip(label: c.category, tone: StatusTone.neutral),
            ],
            if (!c.isActive) ...[
              const SizedBox(width: 8),
              StatusChip(label: c.statusLabel, tone: campaignTone(c.status)),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Text(
          c.title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const CircleAvatar(
              radius: 12,
              backgroundColor: AppColors.primaryLight,
              child: Icon(Icons.person, size: 14, color: AppColors.primary),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                c.organizer,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ),
            if (c.isVerified) ...[
              const SizedBox(width: 4),
              const Icon(Icons.verified, size: 16, color: AppColors.verified),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Text(
          c.isActive
              ? 'Sisa ${c.daysLeft} hari'
              : 'Berakhir ${formatDate(c.deadline)}',
          style: const TextStyle(color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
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
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  n.itemName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text('${n.quantityReceived} / ${n.quantityNeeded} ${n.unit}'),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: n.progress,
              minHeight: 6,
              backgroundColor: AppColors.border,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            n.remaining == 0
                ? 'Kebutuhan terpenuhi'
                : 'Sisa ${n.remaining} ${n.unit}',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}