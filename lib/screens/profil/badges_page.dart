import 'package:flutter/material.dart';

import 'package:itsbisa/models/badge.dart';
import 'package:itsbisa/services/badge_service.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/refresh_visible_page.dart';
import 'package:itsbisa/widgets/status_chip.dart';

/// Halaman Daftar Lencana dan Progres Lencana Donatur (F17).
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
  List<String> get refreshTables => const ['donations'];

  @override
  Future<void> refreshVisibleData() => _load(silent: true);

  BadgesOverview? _overview;
  bool _loading = true;
  bool _refreshing = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    final hasData = _overview != null;
    if (mounted) {
      setState(() {
        if (!hasData && !silent) {
          _loading = true;
        } else {
          _refreshing = true;
        }
        _error = null;
      });
    }

    try {
      final loader = widget.onLoadBadges ?? BadgeService.fetchMyBadges;
      final data = await loader();
      if (!mounted) return;
      setState(() {
        _overview = data;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ItsPage(
      title: 'Lencana',
      onRefresh: () => _load(silent: true),
      children: _buildContent(context),
    );
  }

  List<Widget> _buildContent(BuildContext context) {
    if (_loading && _overview == null) {
      return const [_LoadingBadgesCard()];
    }

    if (_error != null && _overview == null) {
      return [
        InfoCard(
          children: [ErrorRetry(error: _error!, onRetry: _load)],
        ),
      ];
    }

    final overview = _overview;
    if (overview == null || !overview.hasBadges) {
      return [
        if (_refreshing) const LinearProgressIndicator(minHeight: 2),
        if (_error != null)
          InfoCard(
            children: [ErrorRetry(error: _error!, onRetry: _load)],
          ),
        const InfoCard(
          children: [
            EmptyState(
              icon: Icons.workspace_premium_outlined,
              message:
                  'Belum ada lencana yang tersedia saat ini.\n'
                  'Lencana akan muncul secara otomatis saat program lencana aktif.',
            ),
          ],
        ),
      ];
    }

    final earned = overview.earnedBadges;
    final locked = overview.lockedBadges;
    final nextBadge = overview.nextBadge;

    return [
      if (_refreshing) const LinearProgressIndicator(minHeight: 2),
      if (_error != null)
        InfoCard(
          children: [ErrorRetry(error: _error!, onRetry: _load)],
        ),
      _BadgesSummaryCard(overview: overview),
      if (overview.allEarned)
        _AllBadgesCompletedCard(overview: overview)
      else if (nextBadge != null)
        _NextBadgeProgressCard(
          badge: nextBadge,
          moneyCount: overview.moneyDonationCount,
          goodsCount: overview.goodsDonationCount,
        ),
      if (earned.isNotEmpty) ...[
        _BadgeGroupHeader(
          title: 'Lencana Diperoleh',
          count: earned.length,
          accentColor: AppColors.success,
        ),
        for (final badge in earned)
          _BadgeTileCard(
            badge: badge,
            moneyCount: overview.moneyDonationCount,
            goodsCount: overview.goodsDonationCount,
          ),
      ],
      if (locked.isNotEmpty) ...[
        _BadgeGroupHeader(
          title: 'Belum Diperoleh',
          count: locked.length,
          accentColor: AppColors.textSecondary,
        ),
        for (final badge in locked)
          _BadgeTileCard(
            badge: badge,
            moneyCount: overview.moneyDonationCount,
            goodsCount: overview.goodsDonationCount,
          ),
      ],
    ];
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

class _BadgesSummaryCard extends StatelessWidget {
  const _BadgesSummaryCard({required this.overview});

  final BadgesOverview overview;

  @override
  Widget build(BuildContext context) {
    final earnedCount = overview.earnedBadges.length;
    final totalBadges = overview.badges.length;

    return InfoCard(
      overline: 'Koleksi Lencana',
      title: '$earnedCount dari $totalBadges lencana diperoleh',
      titleColor: AppColors.navy,
      titleSize: 20,
      children: [
        const CardText(
          'Lencana diberikan otomatis dari donasi dana yang berhasil '
          'dibayar dan donasi barang yang telah diterima penggalang.',
          muted: true,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _StatPill(
              icon: Icons.volunteer_activism_outlined,
              label: '${overview.moneyDonationCount} donasi dana',
            ),
            _StatPill(
              icon: Icons.inventory_2_outlined,
              label: '${overview.goodsDonationCount} donasi barang',
            ),
            _StatPill(
              icon: Icons.favorite_outline,
              label: '${overview.totalDonationCount} total donasi',
            ),
          ],
        ),
      ],
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppColors.primaryDark),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.navy,
            ),
          ),
        ],
      ),
    );
  }
}

class _NextBadgeProgressCard extends StatelessWidget {
  const _NextBadgeProgressCard({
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
    final percent = (ratio * 100).round();
    final remaining = badge.remaining(
      moneyCount: moneyCount,
      goodsCount: goodsCount,
    );
    final summary = badge.progressSummary(
      moneyCount: moneyCount,
      goodsCount: goodsCount,
    );

    return InfoCard(
      overline: 'Progres Menuju Lencana Berikutnya',
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _BadgeAvatar(badge: badge, earned: true, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          badge.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navy,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      StatusChip(label: '$percent%', tone: StatusTone.info),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    badge.description ?? badge.requirementText,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 10,
            backgroundColor: AppColors.border,
            valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                summary,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              remaining > 0 ? 'Kurang $remaining lagi' : 'Target tercapai',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryDark,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AllBadgesCompletedCard extends StatelessWidget {
  const _AllBadgesCompletedCard({required this.overview});

  final BadgesOverview overview;

  @override
  Widget build(BuildContext context) {
    return InfoCard(
      overline: 'Pencapaian Lengkap',
      overlineColor: AppColors.success,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.successLight,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.emoji_events_rounded,
                color: AppColors.success,
                size: 26,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Semua lencana telah diperoleh!',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Terima kasih atas ${overview.totalDonationCount} kontribusi '
                    'donasi Anda untuk sivitas ITS. Seluruh lencana aktif '
                    'berhasil Anda koleksi.',
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _BadgeGroupHeader extends StatelessWidget {
  const _BadgeGroupHeader({
    required this.title,
    required this.count,
    required this.accentColor,
  });

  final String title;
  final int count;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppColors.navy,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: accentColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BadgeTileCard extends StatelessWidget {
  const _BadgeTileCard({
    required this.badge,
    required this.moneyCount,
    required this.goodsCount,
  });

  final BadgeItem badge;
  final int moneyCount;
  final int goodsCount;

  @override
  Widget build(BuildContext context) {
    final earned = badge.isEarned;
    final ratio = badge.progressRatio(
      moneyCount: moneyCount,
      goodsCount: goodsCount,
    );
    final summary = badge.progressSummary(
      moneyCount: moneyCount,
      goodsCount: goodsCount,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: earned ? AppColors.surface : AppColors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: earned
              ? AppColors.primary.withValues(alpha: 0.25)
              : AppColors.border,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _BadgeAvatar(badge: badge, earned: earned, size: 52),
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
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: earned
                            ? AppColors.navy
                            : AppColors.textSecondary,
                      ),
                    ),
                    StatusChip(
                      label: earned ? 'Diperoleh' : 'Belum diperoleh',
                      tone: earned ? StatusTone.success : StatusTone.neutral,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  badge.description ?? badge.requirementText,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: earned
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                if (earned)
                  Row(
                    children: [
                      const Icon(
                        Icons.event_available_outlined,
                        size: 15,
                        color: AppColors.success,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Diperoleh ${formatDate(badge.awardedAt)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.success,
                          ),
                        ),
                      ),
                    ],
                  )
                else ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 6,
                      backgroundColor: AppColors.border,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    summary,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BadgeAvatar extends StatelessWidget {
  const _BadgeAvatar({
    required this.badge,
    required this.earned,
    required this.size,
  });

  final BadgeItem badge;
  final bool earned;
  final double size;

  static const _grayscaleMatrix = <double>[
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0, 0, 0, 0.65, 0,
  ];

  bool get _hasNetworkIcon {
    final path = badge.iconPath;
    if (path == null) return false;
    return path.startsWith('http://') || path.startsWith('https://');
  }

  IconData _fallbackIcon() {
    final slug = badge.slug.toLowerCase();
    if (slug.contains('first') || slug.contains('pertama')) {
      return Icons.stars_rounded;
    }
    if (slug.contains('hero') ||
        slug.contains('juara') ||
        slug.contains('legend') ||
        badge.threshold >= 10) {
      return Icons.emoji_events_rounded;
    }
    return switch (badge.metricType) {
      BadgeMetricType.moneyCount => Icons.volunteer_activism_rounded,
      BadgeMetricType.goodsCount => Icons.inventory_2_rounded,
      _ => Icons.workspace_premium_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final iconWidget = Icon(
      _fallbackIcon(),
      size: size * 0.52,
      color: earned ? AppColors.primary : AppColors.textSecondary,
    );

    Widget content = iconWidget;
    if (_hasNetworkIcon) {
      final image = Image.network(
        badge.iconPath!,
        width: size * 0.65,
        height: size * 0.65,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => iconWidget,
      );
      content = earned
          ? image
          : ColorFiltered(
              colorFilter: const ColorFilter.matrix(_grayscaleMatrix),
              child: image,
            );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: earned ? AppColors.primaryLight : AppColors.border,
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: content,
    );
  }
}
