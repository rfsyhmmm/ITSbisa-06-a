import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:itsbisa/models/badge.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/utils/parse.dart';

/// Akses data lencana donatur (F17) dari Supabase.
///
/// Membaca tabel:
/// - `public.badges` (daftar lencana aktif; RLS `badges_read`)
/// - `public.user_badges` (lencana yang sudah diperoleh pengguna; RLS `user_badges_read`)
/// - `public.donations` (`status = 'paid'`, metrik `money_count`)
/// - `public.goods_donations` (`status = 'received'`, metrik `goods_count`)
class BadgeService {
  BadgeService._();

  static SupabaseClient get _db => Supabase.instance.client;

  /// Memuat katalog aktif dan koleksi pengguna serta menghitung pencapaian
  /// berdasarkan donasi dana yang dibayar dan donasi barang yang diterima.
  static Future<BadgesOverview> fetchMyBadges() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) {
      throw const ItsbisaException('Silakan masuk terlebih dahulu');
    }

    final results = await Future.wait<List<Map<String, dynamic>>>([
      _db
          .from('badges')
          .select(
            'id, slug, name, description, icon_path, metric_type, threshold, is_active, created_at',
          )
          .eq('is_active', true)
          .order('threshold', ascending: true)
          .order('name', ascending: true),
      _db
          .from('user_badges')
          .select('badge_id, awarded_at')
          .eq('user_id', uid)
          .order('awarded_at', ascending: false),
      _db
          .from('donations')
          .select('id')
          .eq('donor_id', uid)
          .eq('status', 'paid'),
      _db
          .from('goods_donations')
          .select('id')
          .eq('donor_id', uid)
          .eq('status', 'received'),
    ]);

    final badgeRows = results[0];
    final userBadgeRows = results[1];
    final paidMoneyRows = results[2];
    final receivedGoodsRows = results[3];

    final awardedByBadgeId = <String, DateTime>{};
    for (final row in userBadgeRows) {
      final badgeId = row['badge_id']?.toString();
      final awardedAt = asDate(row['awarded_at']);
      if (badgeId != null && awardedAt != null) {
        awardedByBadgeId[badgeId] = awardedAt;
      }
    }

    final badges = <BadgeItem>[
      for (final row in badgeRows)
        BadgeItem.fromMap(
          row,
          awardedAt: awardedByBadgeId[row['id']?.toString()],
        ),
    ];

    return BadgesOverview.withDonationMilestones(
      catalog: badges,
      moneyDonationCount: paidMoneyRows.length,
      goodsDonationCount: receivedGoodsRows.length,
    );
  }
}
