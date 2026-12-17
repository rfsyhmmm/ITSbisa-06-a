import 'package:flutter/material.dart';

import 'package:itsbisa/models/badge.dart';
import 'package:itsbisa/services/badge_service.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/primary_button.dart';
import 'package:itsbisa/widgets/refresh_visible_page.dart';
import 'package:itsbisa/widgets/status_chip.dart';

/// S10.03 Detail Lencana Donatur, dibuka dari Profil.
class BadgesPage extends StatefulWidget {
  const BadgesPage({super.key, this.onLoadBadges});

  /// Callback opsional untuk pengujian widget tanpa koneksi Supabase.
  final Future<BadgesOverview> Function()? onLoadBadges;

  @override
  State<BadgesPage> createState() => _BadgesPageState();
}

class _BadgesPageState extends State<BadgesPage>
    with RefreshVisiblePage<BadgesPage> {
  @override
  List<String> get refreshTables => const ['donations', 'goods_donations'];

  @override
  Future<void> refreshVisibleData() => _load();

  BadgesOverview? _overview;
  Future<void>? _loadRequest;
  bool _refreshing = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() =>
      _loadRequest ??= Future<void>.microtask(_fetchBadges).whenComplete(() {
        _loadRequest = null;
      });

  Future<void> _fetchBadges() async {
    if (!mounted) return;
    setState(() {
      _refreshing = _overview != null;
      _error = null;
    });

    try {
      final loader = widget.onLoadBadges ?? BadgeService.fetchMyBadges;
      final overview = await loader();
      if (mounted) setState(() => _overview = overview);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryLight,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        centerTitle: false,
        titleSpacing: 16,
        title: const Text('Detail Lencana'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _buildCards(),
              ),
            ),
            ColoredBox(
              color: AppColors.surface,
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                child: PrimaryButton(
                  label: 'Kembali ke Koleksi',
                  onPressed: () => Navigator.maybePop(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildCards() {
    final overview = _overview;
    final error = _error;
    final errorCard = error == null
        ? null
        : InfoCard(
            children: [ErrorRetry(error: error, onRetry: _load)],
          );
    if (overview == null) {
      return [errorCard ?? const _LoadingBadgesCard()];
    }

    final earned = overview.earnedBadges;
    final locked = overview.lockedBadges;
    final total = overview.badges.length;
    return [
      if (_refreshing) ...[
        const LinearProgressIndicator(minHeight: 2),
        const SizedBox(height: 16),
      ],
      if (errorCard != null) ...[errorCard, const SizedBox(height: 16)],
      _BadgeDetailCard(
        overline: 'LENCANA DONATUR',
        title: 'Partisipasi yang bermakna',
        description: 'Terima kasih telah ikut membantu warga ITS.',
        children: [
          if (total > 0) _BadgeSummary(earned: earned.length, total: total),
        ],
      ),
      const SizedBox(height: 16),
      const _BadgeDetailCard(
        title: 'Cara memperoleh',
        description:
            'Lencana diberikan berdasarkan pencapaian jumlah partisipasi donasi '
            'yang berhasil.',
      ),
      const SizedBox(height: 16),
      if (earned.isEmpty) ...[
        const _BadgeDetailCard(
          title: 'Yang dihitung',
          description:
              'Satu donasi dana berhasil = satu partisipasi.\n'
              'Satu tawaran barang diterima = satu partisipasi.',
        ),
        const SizedBox(height: 16),
      ],
      _BadgeDetailCard(
        title: 'Koleksi Anda',
        description: earned.isEmpty
            ? 'Setiap jenis lencana diberikan satu kali dan tetap menjadi '
                  'bagian dari koleksi Anda.'
            : null,
        children: [
          for (var index = 0; index < earned.length; index++) ...[
            if (index > 0) const SizedBox(height: 12),
            _BadgeTileCard(badge: earned[index]),
          ],
        ],
      ),
      if (locked.isNotEmpty) ...[
        const SizedBox(height: 16),
        _BadgeDetailCard(
          title: 'Lencana Terkunci (${locked.length})',
          description:
              'Lencana yang masih bisa Anda raih beserta cara mendapatkannya.',
          children: [
            const SizedBox(height: 12),
            for (var index = 0; index < locked.length; index++) ...[
              if (index > 0) const SizedBox(height: 12),
              _LockedBadgeTile(
                badge: locked[index],
                moneyCount: overview.moneyDonationCount,
                goodsCount: overview.goodsDonationCount,
              ),
            ],
          ],
        ),
      ],
    ];
  }
}

/// Ringkasan seperti pencapaian Steam: "3/11 lencana diperoleh (27%)".
class _BadgeSummary extends StatelessWidget {
  const _BadgeSummary({required this.earned, required this.total});

  final int earned;
  final int total;

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : earned / total;
    final percent = (ratio * 100).round();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$earned/$total lencana diperoleh ($percent%)',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              backgroundColor: AppColors.border,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Lencana yang belum diperoleh: ikon abu-abu, syarat, dan progress bar.
class _LockedBadgeTile extends StatelessWidget {
  const _LockedBadgeTile({
    required this.badge,
    required this.moneyCount,
    required this.goodsCount,
  });

  final BadgeItem badge;
  final int moneyCount;
  final int goodsCount;

  @override
  Widget build(BuildContext context) {
    final ratio = badge.progressRatio(
      moneyCount: moneyCount,
      goodsCount: goodsCount,
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _BadgeAvatar(badge: badge, locked: true),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  badge.name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  badge.description ?? badge.requirementText,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 6,
                    backgroundColor: AppColors.border,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  badge.progressSummary(
                    moneyCount: moneyCount,
                    goodsCount: goodsCount,
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingBadgesCard extends StatelessWidget {
  const _LoadingBadgesCard();

  @override
  Widget build(BuildContext context) {
    return const InfoCard(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 36),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: AppColors.primary),
                SizedBox(height: 14),
                Text(
                  'Memuat lencana Anda...',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _BadgeDetailCard extends StatelessWidget {
  const _BadgeDetailCard({
    required this.title,
    this.overline,
    this.description,
    this.children = const [],
  });

  final String title;
  final String? overline;
  final String? description;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleLarge;
    return InfoCard(
      children: [
        if (overline case final label?) ...[
          Text(
            label,
            style: style?.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              height: 1.45,
              color: AppColors.primaryDark,
            ),
          ),
          const SizedBox(height: 12),
        ],
        Text(
          title,
          style: style?.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            height: 1.45,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        if (description case final text?)
          Text(
            text,
            style: style?.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              height: 1.45,
              color: AppColors.textPrimary,
            ),
          ),
        ...children,
      ],
    );
  }
}

class _BadgeTileCard extends StatelessWidget {
  const _BadgeTileCard({required this.badge});

  final BadgeItem badge;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _BadgeAvatar(badge: badge),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      badge.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                    ),
                    const StatusChip(
                      label: 'Diperoleh',
                      tone: StatusTone.success,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  badge.description ?? badge.requirementText,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BadgeAvatar extends StatelessWidget {
  const _BadgeAvatar({required this.badge, this.locked = false});

  final BadgeItem badge;
  final bool locked;

  IconData _fallbackIcon() => switch ((badge.metricType, badge.threshold)) {
    (BadgeMetricType.moneyCount, 1) => Icons.volunteer_activism_rounded,
    (BadgeMetricType.moneyCount, 3) => Icons.favorite_rounded,
    (BadgeMetricType.moneyCount, 10) => Icons.handshake_rounded,
    (BadgeMetricType.moneyCount, 25) => Icons.account_balance_rounded,
    (BadgeMetricType.goodsCount, 1) => Icons.inventory_2_rounded,
    (BadgeMetricType.goodsCount, 3) => Icons.card_giftcard_rounded,
    (BadgeMetricType.goodsCount, 10) => Icons.warehouse_rounded,
    (BadgeMetricType.totalCount, 5) => Icons.emoji_events_rounded,
    (BadgeMetricType.totalCount, 15) => Icons.groups_rounded,
    (BadgeMetricType.totalCount, 30) => Icons.military_tech_rounded,
    (BadgeMetricType.totalCount, 50) => Icons.auto_awesome_rounded,
    (BadgeMetricType.moneyCount, _) => Icons.volunteer_activism_rounded,
    (BadgeMetricType.goodsCount, _) => Icons.inventory_2_rounded,
    _ => Icons.workspace_premium_rounded,
  };

  @override
  Widget build(BuildContext context) {
    const size = 52.0;
    const imageSize = size * 0.65;
    final icon = Icon(
      _fallbackIcon(),
      size: size * 0.52,
      color: AppColors.primary,
    );
    Widget fallback(BuildContext context, Object error, StackTrace? stack) =>
        icon;

    final path = badge.iconPath;
    final Widget content;
    if (path != null && path.startsWith('assets/images/')) {
      content = Image.asset(
        path,
        width: imageSize,
        height: imageSize,
        fit: BoxFit.contain,
        errorBuilder: fallback,
      );
    } else if (path != null &&
        (path.startsWith('http://') || path.startsWith('https://'))) {
      content = Image.network(
        path,
        width: imageSize,
        height: imageSize,
        fit: BoxFit.contain,
        errorBuilder: fallback,
      );
    } else {
      content = icon;
    }

    final tile = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: locked ? AppColors.border : AppColors.primaryLight,
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: content,
    );
    if (!locked) return tile;
    // Lencana terkunci ditampilkan abu-abu dengan ikon gembok kecil.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            0.2126, 0.7152, 0.0722, 0, 0,
            0.2126, 0.7152, 0.0722, 0, 0,
            0.2126, 0.7152, 0.0722, 0, 0,
            0, 0, 0, 0.6, 0,
          ]),
          child: tile,
        ),
        const Positioned(
          right: -4,
          bottom: -4,
          child: CircleAvatar(
            radius: 10,
            backgroundColor: AppColors.surface,
            child: Icon(
              Icons.lock_rounded,
              size: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}
