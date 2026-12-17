import 'package:itsbisa/utils/parse.dart';

/// Jenis metrik progres lencana sesuai constraint `public.badges.metric_type`.
class BadgeMetricType {
  BadgeMetricType._();

  static const moneyCount = 'money_count';
  static const goodsCount = 'goods_count';
  static const totalCount = 'total_count';
}

/// Definisi lencana donatur dan status kepemilikannya.
class BadgeItem {
  const BadgeItem({
    required this.id,
    required this.slug,
    required this.name,
    required this.metricType,
    required this.threshold,
    this.description,
    this.iconPath,
    this.isActive = true,
    this.createdAt,
    this.awardedAt,
    bool isEarned = false,
  }) : isEarned = isEarned || awardedAt != null;

  final String id;
  final String slug;
  final String name;
  final String? description;
  final String? iconPath;
  final String metricType;
  final int threshold;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? awardedAt;
  final bool isEarned;

  /// Menghitung progres saat ini sesuai logika `itsbisa_private.refresh_user_badges`.
  int currentProgress({required int moneyCount, required int goodsCount}) =>
      switch (metricType) {
        BadgeMetricType.moneyCount => moneyCount,
        BadgeMetricType.goodsCount => goodsCount,
        BadgeMetricType.totalCount => moneyCount + goodsCount,
        _ => 0,
      };

  /// Rasio progres 0.0..1.0 menuju target [threshold].
  double progressRatio({required int moneyCount, required int goodsCount}) {
    if (threshold <= 0) return isEarned ? 1.0 : 0.0;
    final current = currentProgress(
      moneyCount: moneyCount,
      goodsCount: goodsCount,
    );
    return (current / threshold).clamp(0.0, 1.0);
  }

  /// Sisa donasi yang dibutuhkan untuk membuka lencana ini.
  int remaining({required int moneyCount, required int goodsCount}) {
    final current = currentProgress(
      moneyCount: moneyCount,
      goodsCount: goodsCount,
    );
    final diff = threshold - current;
    return diff > 0 ? diff : 0;
  }

  /// Label satuan metrik untuk teks progres dan syarat.
  String get metricUnitLabel => switch (metricType) {
    BadgeMetricType.moneyCount => 'donasi dana berhasil',
    BadgeMetricType.goodsCount => 'donasi barang diterima',
    BadgeMetricType.totalCount => 'donasi berhasil',
    _ => 'donasi',
  };

  /// Keterangan syarat default bila kolom `description` kosong.
  String get requirementText => 'Selesaikan $threshold $metricUnitLabel';

  /// Ringkasan progres seperti "3 dari 5 donasi berhasil".
  String progressSummary({required int moneyCount, required int goodsCount}) {
    final current = currentProgress(
      moneyCount: moneyCount,
      goodsCount: goodsCount,
    );
    final capped = current > threshold ? threshold : current;
    return '$capped dari $threshold $metricUnitLabel';
  }

  BadgeItem copyWith({DateTime? awardedAt, bool? isEarned}) => BadgeItem(
    id: id,
    slug: slug,
    name: name,
    description: description,
    iconPath: iconPath,
    metricType: metricType,
    threshold: threshold,
    isActive: isActive,
    createdAt: createdAt,
    awardedAt: awardedAt ?? this.awardedAt,
    isEarned: isEarned ?? this.isEarned,
  );

  factory BadgeItem.fromMap(Map<String, dynamic> m, {DateTime? awardedAt}) {
    final rawDesc = (m['description'] as String?)?.trim();
    final rawIcon = (m['icon_path'] as String?)?.trim();
    return BadgeItem(
      id: (m['id'] ?? '').toString(),
      slug: (m['slug'] ?? '').toString(),
      name: (m['name'] ?? 'Lencana').toString(),
      description: (rawDesc == null || rawDesc.isEmpty) ? null : rawDesc,
      iconPath: (rawIcon == null || rawIcon.isEmpty) ? null : rawIcon,
      metricType: (m['metric_type'] ?? BadgeMetricType.totalCount).toString(),
      threshold: asInt(m['threshold']),
      isActive: (m['is_active'] ?? true) as bool,
      createdAt: asDate(m['created_at']),
      awardedAt: awardedAt,
    );
  }
}

/// Ringkasan koleksi lencana dan progres donatur yang sedang login.
class BadgesOverview {
  const BadgesOverview({
    required this.badges,
    required this.moneyDonationCount,
    required this.goodsDonationCount,
  });

  /// Memakai aturan bawaan ketika katalog belum memuat jenis lencana tersebut.
  factory BadgesOverview.withDonationMilestones({
    required List<BadgeItem> catalog,
    required int moneyDonationCount,
    required int goodsDonationCount,
  }) {
    final configuredMilestones = {
      for (final badge in catalog) (badge.metricType, badge.threshold),
    };

    return BadgesOverview(
      badges: [
        // Lencana dari database juga dianggap diperoleh begitu targetnya
        // tercapai, walaupun baris user_badges belum tercatat.
        for (final badge in catalog)
          badge.isEarned
              ? badge
              : badge.copyWith(
                  isEarned:
                      badge.currentProgress(
                        moneyCount: moneyDonationCount,
                        goodsCount: goodsDonationCount,
                      ) >=
                      badge.threshold,
                ),
        for (final badge in _donationMilestones)
          if (!configuredMilestones.contains((
            badge.metricType,
            badge.threshold,
          )))
            badge.copyWith(
              isEarned:
                  badge.currentProgress(
                    moneyCount: moneyDonationCount,
                    goodsCount: goodsDonationCount,
                  ) >=
                  badge.threshold,
            ),
      ],
      moneyDonationCount: moneyDonationCount,
      goodsDonationCount: goodsDonationCount,
    );
  }

  /// Katalog bawaan; dipakai bila baris yang sama (jenis metrik + target)
  /// belum ada di tabel `badges`. Sama dengan migration 012.
  static const _donationMilestones = [
    BadgeItem(
      id: 'local:donasi-dana-pertama',
      slug: 'donasi-dana-pertama',
      name: 'Hello, World!',
      description: 'Donasi dana pertama Anda berhasil dibayar.',
      iconPath: 'assets/images/badge_first_money_donation.png',
      metricType: BadgeMetricType.moneyCount,
      threshold: 1,
    ),
    BadgeItem(
      id: 'local:donatur-rutin',
      slug: 'donatur-rutin',
      name: 'Combo x3',
      description: 'Selesaikan 3 donasi dana yang berhasil dibayar.',
      metricType: BadgeMetricType.moneyCount,
      threshold: 3,
    ),
    BadgeItem(
      id: 'local:penyokong-setia',
      slug: 'penyokong-setia',
      name: 'Sultan',
      description: 'Selesaikan 10 donasi dana yang berhasil dibayar.',
      metricType: BadgeMetricType.moneyCount,
      threshold: 10,
    ),
    BadgeItem(
      id: 'local:pilar-kebaikan',
      slug: 'pilar-kebaikan',
      name: 'Infinite Money Glitch',
      description: 'Selesaikan 25 donasi dana yang berhasil dibayar.',
      metricType: BadgeMetricType.moneyCount,
      threshold: 25,
    ),
    BadgeItem(
      id: 'local:donasi-barang-pertama',
      slug: 'donasi-barang-pertama',
      name: 'Pakeeet!',
      description: 'Donasi barang pertama Anda diterima penggalang.',
      metricType: BadgeMetricType.goodsCount,
      threshold: 1,
    ),
    BadgeItem(
      id: 'local:berbagi-barang',
      slug: 'berbagi-barang',
      name: 'Inventory Penuh',
      description: 'Selesaikan 3 donasi barang hingga diterima penggalang.',
      metricType: BadgeMetricType.goodsCount,
      threshold: 3,
    ),
    BadgeItem(
      id: 'local:gudang-kebaikan',
      slug: 'gudang-kebaikan',
      name: 'Gacha Lootbox',
      description: 'Selesaikan 10 donasi barang hingga diterima penggalang.',
      metricType: BadgeMetricType.goodsCount,
      threshold: 10,
    ),
    BadgeItem(
      id: 'local:donasi-5-kali',
      slug: 'donasi-5-kali',
      name: 'Full Party',
      description: 'Selesaikan 5 donasi dana atau barang secara total.',
      metricType: BadgeMetricType.totalCount,
      threshold: 5,
    ),
    BadgeItem(
      id: 'local:sahabat-kampus',
      slug: 'sahabat-kampus',
      name: 'Main Character',
      description: 'Selesaikan 15 donasi dana atau barang secara total.',
      metricType: BadgeMetricType.totalCount,
      threshold: 15,
    ),
    BadgeItem(
      id: 'local:pahlawan-its',
      slug: 'pahlawan-its',
      name: 'Certified Orang Baik',
      description: 'Selesaikan 30 donasi dana atau barang secara total.',
      metricType: BadgeMetricType.totalCount,
      threshold: 30,
    ),
    BadgeItem(
      id: 'local:legenda-itsbisa',
      slug: 'legenda-itsbisa',
      name: 'LOH YA BOLEH WONG DIDONASIKAN KOK',
      description: 'Selesaikan 50 donasi dana atau barang secara total.',
      metricType: BadgeMetricType.totalCount,
      threshold: 50,
    ),
  ];

  final List<BadgeItem> badges;
  final int moneyDonationCount;
  final int goodsDonationCount;

  int get totalDonationCount => moneyDonationCount + goodsDonationCount;

  bool get hasBadges => badges.isNotEmpty;

  List<BadgeItem> get earnedBadges {
    final list = badges.where((b) => b.isEarned).toList();
    list.sort((a, b) {
      final da = a.awardedAt;
      final db = b.awardedAt;
      if (da == null && db != null) return 1;
      if (da != null && db == null) return -1;
      if (da != null && db != null) {
        final cmp = db.compareTo(da);
        if (cmp != 0) return cmp;
      }
      return a.threshold.compareTo(b.threshold);
    });
    return list;
  }

  List<BadgeItem> get lockedBadges {
    final list = badges.where((b) => !b.isEarned).toList();
    list.sort(_compareLocked);
    return list;
  }

  bool get allEarned => badges.isNotEmpty && lockedBadges.isEmpty;

  /// Lencana belum diperoleh yang paling dekat untuk dicapai pengguna.
  BadgeItem? get nextBadge {
    final locked = lockedBadges;
    return locked.isEmpty ? null : locked.first;
  }

  int _compareLocked(BadgeItem a, BadgeItem b) {
    final ratioA = a.progressRatio(
      moneyCount: moneyDonationCount,
      goodsCount: goodsDonationCount,
    );
    final ratioB = b.progressRatio(
      moneyCount: moneyDonationCount,
      goodsCount: goodsDonationCount,
    );
    final ratioCmp = ratioB.compareTo(ratioA);
    if (ratioCmp != 0) return ratioCmp;

    final remA = a.remaining(
      moneyCount: moneyDonationCount,
      goodsCount: goodsDonationCount,
    );
    final remB = b.remaining(
      moneyCount: moneyDonationCount,
      goodsCount: goodsDonationCount,
    );
    final remCmp = remA.compareTo(remB);
    if (remCmp != 0) return remCmp;

    final threshCmp = a.threshold.compareTo(b.threshold);
    if (threshCmp != 0) return threshCmp;

    final metricCmp = _metricOrder(a.metricType)
        .compareTo(_metricOrder(b.metricType));
    if (metricCmp != 0) return metricCmp;

    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  }

  static int _metricOrder(String metricType) => switch (metricType) {
    BadgeMetricType.totalCount => 0,
    BadgeMetricType.moneyCount => 1,
    BadgeMetricType.goodsCount => 2,
    _ => 3,
  };
}
