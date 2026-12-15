import 'package:itsbisa/widgets/refresh_visible_page.dart';
import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/campaign_extras.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/services/campaign_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/primary_button.dart';

/// Figma S03.08 "Kampanye Saya" (F08): semua kampanye yang diajukan pengguna.
class MyCampaignsPage extends StatefulWidget {
  const MyCampaignsPage({super.key});

  @override
  State<MyCampaignsPage> createState() => _MyCampaignsPageState();
}

class _MyCampaignsPageState extends State<MyCampaignsPage>
    with RefreshVisiblePage<MyCampaignsPage> {
  @override
  Future<void> refreshVisibleData() => _refresh();

  late Future<List<Campaign>> _future = CampaignService.fetchMyCampaigns();
  late Future<List<CampaignFormDraft>> _drafts = _loadDrafts();

  /// Draf isian form; jika tabelnya belum ada, daftar draf cukup kosong.
  Future<List<CampaignFormDraft>> _loadDrafts() async {
    try {
      return await CampaignService.fetchFormDrafts();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _future = CampaignService.fetchMyCampaigns();
      _drafts = _loadDrafts();
    });
    await _future;
  }

  Future<void> _deleteFormDraft(CampaignFormDraft d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus draf pengajuan?'),
        content: Text(
          'Draf "${d.title}" akan dihapus dan isiannya tidak dapat dipulihkan.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus Draf'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await CampaignService.deleteFormDraft(d.type);
      if (!mounted) return;
      showSnack(context, 'Draf pengajuan dihapus');
      _refresh();
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    }
  }

  Future<void> _push(String route, [Object? args]) async {
    await Navigator.pushNamed(context, route, arguments: args);
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return ItsPage(
      title: 'Kampanye Saya',
      onRefresh: _refresh,
      top: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: PrimaryButton(
          label: 'Ajukan Kampanye Baru',
          onPressed: () => _push(AppRoutes.createCampaign),
        ),
      ),
      children: [
        const ItsHeadline(
          'Pantau bantuan yang Anda galang',
          subtitle: 'Pengajuan dan perkembangan kampanye dalam satu tempat.',
        ),
        FutureBuilder<List<CampaignFormDraft>>(
          future: _drafts,
          builder: (context, snap) => Column(
            children: [
              for (final d in snap.data ?? const <CampaignFormDraft>[]) ...[
                InfoCard(
                  overline: 'Draf pengajuan',
                  title: d.title,
                  children: [
                    CardText(
                      joinLabel([
                        d.isGoods ? 'Bantuan Barang' : 'Bantuan Dana',
                        if (d.updatedAt != null)
                          'Disimpan ${formatDate(d.updatedAt)}',
                      ]),
                      muted: true,
                    ),
                    CardButton(
                      label: 'Lanjutkan Pengajuan',
                      onPressed: () => _push(
                        AppRoutes.submitCampaign,
                        d.isGoods ? 'goods' : null,
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.danger,
                      ),
                      onPressed: () => _deleteFormDraft(d),
                      child: const Text('Hapus Draf'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ],
          ),
        ),
        FutureBuilder<List<Campaign>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done && !snap.hasData) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snap.hasError) {
              return ErrorRetry(error: snap.error!, onRetry: _refresh);
            }
            final items = snap.data!;
            if (items.isEmpty) {
              return const InfoCard(
                title: 'Belum ada kampanye',
                titleSize: 16,
                children: [
                  CardText(
                    'Kampanye yang Anda ajukan akan tampil di sini.',
                    muted: true,
                  ),
                ],
              );
            }
            return Column(
              children: [
                for (final c in items) ...[
                  InfoCard(
                    overline: c.statusLabel,
                    overlineColor: c.status == CampaignStatus.rejected
                        ? AppColors.danger
                        : AppColors.primary,
                    title: c.title,
                    children: [
                      CardText(
                        joinLabel([
                          c.isMoney ? 'Bantuan Dana' : 'Bantuan Barang',
                          c.category,
                        ]),
                      ),
                      ..._summary(c),
                      CardButton(
                        label: c.status == CampaignStatus.pendingReview
                            ? 'Lihat Pengajuan'
                            : 'Kelola Kampanye',
                        onPressed: () => _push(
                          c.isMoney
                              ? AppRoutes.manageCampaign
                              : AppRoutes.goodsManage,
                          c,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  List<Widget> _summary(Campaign c) => switch (c.status) {
    CampaignStatus.pendingReview => const [
      CardText('Pengajuan Anda sedang diperiksa admin.', muted: true),
    ],
    CampaignStatus.rejected => const [
      CardText(
        'Pengajuan ditolak. Lihat alasan di halaman kelola.',
        muted: true,
      ),
    ],
    _ when !c.isMoney => [
      const CardText('Kelola tawaran barang dan konfirmasi penerimaan.'),
      if (c.isActive) CardText('Sisa ${c.daysLeft} hari'),
    ],
    _ => [
      CardText(
        '${formatRupiah(c.collectedAmount)} dari target ${formatRupiah(c.targetAmount)}',
      ),
      if (c.isActive) CardText('Sisa ${c.daysLeft} hari'),
    ],
  };
}
