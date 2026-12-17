import 'package:itsbisa/widgets/refresh_visible_page.dart';
import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/campaign_extras.dart';
import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/services/admin_service.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/its_ui.dart';

/// Figma S04.01 "Admin Dashboard" (bagian alur kampanye): pintu ke verifikasi dan pencairan.
/// Hanya tampil di Profil jika profiles.role = 'admin'.
class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage>
    with RefreshVisiblePage<AdminPage> {
  @override
  List<String> get refreshTables => const [
    'campaigns',
    'disbursements',
    'campaign_reviews',
  ];
  @override
  Duration? get fallbackPollInterval => const Duration(seconds: 15);
  @override
  Future<void> refreshVisibleData() => _refresh();

  late Future<(int, int)> _future = AdminService.fetchCounts();

  Future<void> _refresh() async {
    setState(() {
      _future = AdminService.fetchCounts();
    });
    await _future;
  }

  Future<void> _open(String route) async {
    await Navigator.pushNamed(context, route);
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(int, int)>(
      future: _future,
      builder: (context, snap) {
        final counts = snap.data;
        return ItsPage(
          title: 'Dashboard Admin',
          onRefresh: _refresh,
          children: [
            const ItsHeadline(
              'Panel admin ITSbisa',
              subtitle: 'Verifikasi kampanye dan proses pencairan dana.',
            ),
            if (snap.hasError)
              ErrorRetry(error: snap.error!, onRetry: _refresh),
            InfoCard(
              overline: snap.hasError
                  ? 'Ringkasan belum tersedia'
                  : counts == null
                  ? 'Memuat…'
                  : '${counts.$1} menunggu verifikasi',
              title: 'Verifikasi Kampanye',
              children: [
                const CardText(
                  'Periksa data dan dokumen privat sebelum kampanye aktif.',
                ),
                CardButton(
                  label: 'Lihat Pengajuan',
                  onPressed: () => _open(AppRoutes.adminCampaignQueue),
                ),
              ],
            ),
            InfoCard(
              overline: snap.hasError
                  ? 'Ringkasan belum tersedia'
                  : counts == null
                  ? 'Memuat…'
                  : '${counts.$2} pengajuan pencairan',
              title: 'Pencairan Dana',
              children: [
                const CardText(
                  'Periksa rekening lalu catat transfer simulasi.',
                ),
                CardButton(
                  label: 'Lihat Pencairan',
                  onPressed: () => _open(AppRoutes.adminDisbursementQueue),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Figma S04.02 "Verifikasi Kampanye": daftar pengajuan masuk.
class AdminCampaignQueuePage extends StatefulWidget {
  const AdminCampaignQueuePage({super.key});

  @override
  State<AdminCampaignQueuePage> createState() => _AdminCampaignQueuePageState();
}

class _AdminCampaignQueuePageState extends State<AdminCampaignQueuePage>
    with RefreshVisiblePage<AdminCampaignQueuePage> {
  @override
  List<String> get refreshTables => const [
    'campaigns',
    'campaign_goods_needs',
    'campaign_reviews',
  ];
  @override
  Duration? get fallbackPollInterval => const Duration(seconds: 15);
  @override
  Future<void> refreshVisibleData() => _refresh();

  late Future<(List<Campaign>, Map<String, List<GoodsNeed>>)> _future = _load();

  Future<(List<Campaign>, Map<String, List<GoodsNeed>>)> _load() async {
    final campaigns = await AdminService.fetchPendingCampaigns();
    final needs = await AdminService.fetchCampaignGoodsNeeds([
      for (final campaign in campaigns)
        if (!campaign.isMoney) campaign.id,
    ]);
    return (campaigns, needs);
  }

  Future<void> _refresh() async {
    setState(() {
      _future = _load();
    });
    await _future;
  }

  String _goodsSummary(List<GoodsNeed> needs) => switch (needs) {
    [] => 'Belum ada kebutuhan barang.',
    [final need] =>
      '${need.itemName} · ${formatThousands(need.targetQuantity)} ${need.unit}',
    _ => '${needs.length} jenis kebutuhan',
  };

  @override
  Widget build(BuildContext context) {
    return ItsPage(
      title: 'Verifikasi Kampanye',
      onRefresh: _refresh,
      children: [
        const ItsHeadline('Pengajuan masuk'),
        FutureBuilder<(List<Campaign>, Map<String, List<GoodsNeed>>)>(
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
            final (items, goodsNeeds) = snap.data!;
            if (items.isEmpty) {
              return const InfoCard(
                title: 'Tidak ada pengajuan',
                titleSize: 16,
                children: [
                  CardText('Semua kampanye sudah diperiksa.', muted: true),
                ],
              );
            }
            return Column(
              children: [
                for (final c in items) ...[
                  InfoCard(
                    overline: 'Menunggu verifikasi',
                    title: c.title,
                    children: [
                      CardText(
                        joinLabel([
                          c.isMoney ? 'Bantuan Dana' : 'Bantuan Barang',
                          c.category,
                          c.organizer,
                        ]),
                      ),
                      CardText(
                        c.isMoney
                            ? 'Target ${formatRupiah(c.targetAmount)}'
                            : _goodsSummary(goodsNeeds[c.id] ?? const []),
                      ),
                      CardButton(
                        label: 'Tinjau Pengajuan',
                        onPressed: () async {
                          await Navigator.pushNamed(
                            context,
                            AppRoutes.adminReview,
                            arguments: c,
                          );
                          if (mounted) _refresh();
                        },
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
}

/// Figma S08.03 "Admin Disbursement Queue": pengajuan pencairan yang menunggu.
class AdminDisbursementQueuePage extends StatefulWidget {
  const AdminDisbursementQueuePage({super.key});

  @override
  State<AdminDisbursementQueuePage> createState() =>
      _AdminDisbursementQueuePageState();
}

class _AdminDisbursementQueuePageState extends State<AdminDisbursementQueuePage>
    with RefreshVisiblePage<AdminDisbursementQueuePage> {
  @override
  List<String> get refreshTables => const ['disbursements', 'campaigns'];
  @override
  Duration? get fallbackPollInterval => const Duration(seconds: 15);
  @override
  Future<void> refreshVisibleData() => _refresh();

  late Future<List<Disbursement>> _future =
      AdminService.fetchRequestedDisbursements();

  Future<void> _refresh() async {
    setState(() => _future = AdminService.fetchRequestedDisbursements());
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return ItsPage(
      title: 'Pencairan Dana',
      onRefresh: _refresh,
      children: [
        const ItsHeadline('Pengajuan pencairan'),
        FutureBuilder<List<Disbursement>>(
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
                title: 'Tidak ada pengajuan',
                titleSize: 16,
                children: [
                  CardText(
                    'Belum ada pencairan yang perlu diproses.',
                    muted: true,
                  ),
                ],
              );
            }
            return Column(
              children: [
                for (final d in items) ...[
                  InfoCard(
                    overline: 'Menunggu pemeriksaan',
                    title: d.campaignTitle ?? 'Kampanye',
                    children: [
                      CardText('Diminta ${formatRupiah(d.amount)}'),
                      CardText(
                        'Diajukan ${formatDateTime(d.requestedAt)}',
                        muted: true,
                      ),
                      CardButton(
                        label: 'Periksa Pencairan',
                        onPressed: () async {
                          await Navigator.pushNamed(
                            context,
                            AppRoutes.adminDisbursementReview,
                            arguments: d,
                          );
                          if (mounted) _refresh();
                        },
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
}
