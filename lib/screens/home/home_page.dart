import 'package:itsbisa/widgets/refresh_visible_page.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/services/campaign_service.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/campaign_card.dart';
import 'package:itsbisa/widgets/campaign_explore_lists.dart';
import 'package:itsbisa/widgets/campaign_shortcut_fab.dart';
import 'package:itsbisa/widgets/section_header.dart';

/// Menentukan nama sapaan pengguna di halaman Home.
/// Urutan prioritas: `profiles.full_name` -> `userMetadata['full_name']` ->
/// bagian sebelum `@` dari email -> `fallback`.
String resolveGreetingName({
  String? profileFullName,
  String? metadataFullName,
  String? email,
  String fallback = 'Pengguna ITS',
}) {
  final fromProfile = profileFullName?.trim() ?? '';
  if (fromProfile.isNotEmpty) return fromProfile;

  final fromMetadata = metadataFullName?.trim() ?? '';
  if (fromMetadata.isNotEmpty) return fromMetadata;

  final trimmedEmail = email?.trim() ?? '';
  if (trimmedEmail.isNotEmpty) {
    final localPart = trimmedEmail.split('@').first.trim();
    if (localPart.isNotEmpty) return localPart;
  }

  return fallback;
}

/// Home sesuai Figma. Data kampanye dari Supabase (RPC get_campaigns).
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.onOpenDonasiTab,
    this.onSearch,
    this.active = true,
  });

  /// Dipanggil untuk pindah ke tab Donasi (dari "Lihat semua").
  final VoidCallback onOpenDonasiTab;

  /// Dipanggil saat pengguna mencari dari kolom pencarian Home.
  final void Function(String query)? onSearch;

  final bool active;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with RefreshVisiblePage<HomePage> {
  @override
  bool get activeForRefresh => widget.active;

  @override
  List<String> get refreshTables => const [
    'campaigns',
    'campaign_goods_needs',
    'profiles',
  ];

  @override
  Future<void> refreshVisibleData() => _refresh();

  String? _cachedDisplayName;
  late Future<_HomeData> _future = _load();

  Future<String?> _fetchProfileName() async {
    try {
      final profile = await CampaignService.fetchMyProfile();
      final trimmed = profile.fullName?.trim() ?? '';
      return trimmed.isEmpty ? null : trimmed;
    } catch (_) {
      return _cachedDisplayName;
    }
  }

  Future<_HomeData> _load() async {
    final (urgent, activeMoney, activeGoods, displayName) = await (
      CampaignService.fetchExploreCampaigns(urgentOnly: true, limit: 10),
      CampaignService.fetchCampaigns(limit: 3),
      CampaignService.fetchGoodsCampaigns(
        statuses: const [CampaignStatus.active],
        limit: 2,
      ),
      _fetchProfileName(),
    ).wait;
    if (displayName != null) {
      _cachedDisplayName = displayName;
    }
    final goodsIds = [
      for (final c in urgent)
        if (!c.isMoney) c.id,
      for (final c in activeGoods) c.id,
    ];
    final needs = await CampaignService.fetchPrimaryGoodsNeeds(goodsIds);
    return _HomeData(
      urgent: urgent,
      activeMoney: activeMoney,
      activeGoods: activeGoods,
      goodsNeeds: needs,
      displayName: displayName,
    );
  }

  Future<void> _refresh() async {
    setState(() {
      _future = _load();
    });
    await _future;
  }

  Future<void> _open(Campaign campaign, {bool donate = false}) async {
    await Navigator.pushNamed(
      context,
      resolveCampaignCardRoute(campaign, donate: donate),
      arguments: campaign,
    );
    if (mounted) _refresh(); // perolehan bisa berubah setelah berdonasi
  }

  @override
  void didUpdateWidget(covariant HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    User? user;
    try {
      user = Supabase.instance.client.auth.currentUser;
    } catch (_) {
      user = null;
    }
    final onOpenDonasiTab = widget.onOpenDonasiTab;

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder<_HomeData>(
          future: _future,
          builder: (context, snap) {
            final data = snap.data;
            final name = resolveGreetingName(
              profileFullName: data?.displayName ?? _cachedDisplayName,
              metadataFullName: user?.userMetadata?['full_name']?.toString(),
              email: user?.email,
            );
            final urgent = data?.urgent ?? const <Campaign>[];
            final activeMoney = data?.activeMoney ?? const <Campaign>[];
            final activeGoods = data?.activeGoods ?? const <Campaign>[];
            final goodsNeeds = data?.goodsNeeds ?? const <String, GoodsNeed>{};
            final loading =
                snap.connectionState != ConnectionState.done && !snap.hasData;
            return ListView(
              children: [
                // Header: logo, sapaan, notifikasi
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
                  child: Row(
                    children: [
                      Image.asset('assets/images/logo_itsbisa.png', height: 36),
                      const Spacer(),
                      Flexible(
                        child: Text(
                          'Halo, $name',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.navy),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.notifications_none),
                        color: AppColors.navy,
                        onPressed: () => Navigator.pushNamed(
                          context,
                          AppRoutes.notifications,
                        ),
                      ),
                    ],
                  ),
                ),

                // Kolom pencarian: hasil ditampilkan di tab Donasi.
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: TextField(
                    textInputAction: TextInputAction.search,
                    onSubmitted: (q) => widget.onSearch?.call(q),
                    decoration: const InputDecoration(
                      hintText: 'Mulai memberi bantuan...',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ),

                if (snap.hasError)
                  SizedBox(
                    height: 240,
                    child: ErrorRetry(error: snap.error!, onRetry: _refresh),
                  ),

                if (!snap.hasError) ...[
                  const SectionHeader(title: 'Kampanye Mendesak'),
                  _HorizontalCampaigns(
                    campaigns: urgent,
                    goodsNeeds: goodsNeeds,
                    loading: loading,
                    emptyText: 'Belum ada kampanye mendesak.',
                    onOpen: _open,
                  ),
                ],
                SectionHeader(
                  title: 'Bersama pasti bisa!',
                  onSeeAll: onOpenDonasiTab,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _QuickAction(
                          icon: Icons.volunteer_activism,
                          label: 'Donasi',
                          onTap: onOpenDonasiTab,
                        ),
                      ),
                      Expanded(
                        child: _QuickAction(
                          icon: Icons.favorite,
                          label: 'Galang Dana',
                          onTap: () async {
                            await Navigator.pushNamed(
                              context,
                              AppRoutes.createCampaign,
                            );
                            if (mounted) _refresh();
                          },
                        ),
                      ),
                      Expanded(
                        child: _QuickAction(
                          icon: Icons.handshake,
                          label: 'Kampanye',
                          onTap: onOpenDonasiTab,
                        ),
                      ),
                    ],
                  ),
                ),

                if (!snap.hasError) ...[
                  SectionHeader(
                    title: 'Kampanye Aktif',
                    onSeeAll: onOpenDonasiTab,
                  ),
                  if (loading && activeMoney.isEmpty && activeGoods.isEmpty)
                    const SizedBox(
                      height: 220,
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (activeMoney.isEmpty && activeGoods.isEmpty)
                    const SizedBox(
                      height: 80,
                      child: Center(
                        child: Text(
                          'Belum ada kampanye aktif.',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ),
                    )
                  else ...[
                    if (activeMoney.isNotEmpty) ...[
                      const CampaignListSubheader(
                        'Bantuan Dana',
                        padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
                      ),
                      HorizontalMoneyCampaignList(
                        campaigns: activeMoney,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        onOpen: _open,
                      ),
                      if (activeGoods.isNotEmpty) const SizedBox(height: 20),
                    ],
                    if (activeGoods.isNotEmpty) ...[
                      const CampaignListSubheader(
                        'Bantuan Barang',
                        padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
                      ),
                      VerticalGoodsCampaignList(
                        campaigns: activeGoods,
                        goodsNeeds: goodsNeeds,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        onOpen: _open,
                      ),
                    ],
                  ],
                ],
                // Sisakan ruang agar item terakhir tidak tertutup tombol
                // shortcut Ajukan Kampanye (MainShell).
                const SizedBox(height: CampaignShortcutFab.bottomClearance),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _HomeData {
  const _HomeData({
    required this.urgent,
    required this.activeMoney,
    required this.activeGoods,
    required this.goodsNeeds,
    this.displayName,
  });

  final List<Campaign> urgent;
  final List<Campaign> activeMoney;
  final List<Campaign> activeGoods;
  final Map<String, GoodsNeed> goodsNeeds;
  final String? displayName;
}

class _HorizontalCampaigns extends StatelessWidget {
  const _HorizontalCampaigns({
    required this.campaigns,
    required this.goodsNeeds,
    required this.onOpen,
    this.loading = false,
    this.emptyText = '',
  });

  final List<Campaign> campaigns;
  final Map<String, GoodsNeed> goodsNeeds;
  final void Function(Campaign c, {bool donate}) onOpen;
  final bool loading;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    if (loading && campaigns.isEmpty) {
      return const SizedBox(
        height: 220,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (campaigns.isEmpty) {
      return SizedBox(
        height: 80,
        child: Center(
          child: Text(
            emptyText,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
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
                goodsSummary: goodsNeeds[campaigns[i].id],
                onTap: () => onOpen(campaigns[i]),
                onDonate:
                    (campaigns[i].isMoney
                        ? campaigns[i].acceptsDonation
                        : campaigns[i].isActive)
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

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: AppColors.primaryLight,
              child: Icon(icon, color: AppColors.primary),
            ),
            const SizedBox(height: 6),
            Text(label, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
