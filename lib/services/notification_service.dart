import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:itsbisa/models/notification_item.dart';
import 'package:itsbisa/services/supabase_errors.dart';

/// Akses notifikasi pengguna (F18) dari tabel `public.notifications`.
///
/// RLS (migration 012) membatasi setiap pengguna hanya pada notifikasinya
/// sendiri: baca, tandai dibaca (`is_read`), dan hapus.
class NotificationService {
  NotificationService._();

  static SupabaseClient get _db => Supabase.instance.client;

  static String _uid() {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) {
      throw const ItsbisaException('Silakan masuk terlebih dahulu');
    }
    return uid;
  }

  /// Memuat notifikasi terbaru milik pengguna (maksimal [limit]).
  static Future<List<NotificationItem>> fetchMine({int limit = 100}) async {
    final uid = _uid();
    final rows = await _db
        .from('notifications')
        .select('id, type, title, message, reference_id, is_read, created_at')
        .eq('user_id', uid)
        .order('created_at', ascending: false)
        .limit(limit);
    return rows.map(NotificationItem.fromMap).toList();
  }

  /// Jumlah notifikasi yang belum dibaca (untuk titik merah di lonceng).
  static Future<int> unreadCount() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return 0;
    final rows = await _db
        .from('notifications')
        .select('id')
        .eq('user_id', uid)
        .eq('is_read', false);
    return rows.length;
  }

  static Future<void> markRead(String id) async {
    _uid();
    await _db.from('notifications').update({'is_read': true}).eq('id', id);
  }

  static Future<void> markAllRead() async {
    final uid = _uid();
    await _db
        .from('notifications')
        .update({'is_read': true})
        .eq('user_id', uid)
        .eq('is_read', false);
  }

  /// Menghapus satu notifikasi.
  static Future<void> delete(String id) async {
    _uid();
    final deleted =
        await _db.from('notifications').delete().eq('id', id).select('id');
    if (deleted.isEmpty) {
      throw const ItsbisaException('Notifikasi tidak dapat dihapus.');
    }
  }

  /// Menghapus semua notifikasi milik pengguna.
  static Future<void> deleteAll() async {
    final uid = _uid();
    await _db.from('notifications').delete().eq('user_id', uid);
  }

  /// Mencari id kampanye dari sebuah tawaran barang (untuk notifikasi
  /// `goods_offer` milik pemilik kampanye).
  static Future<String?> fetchOfferCampaignId(String offerId) async {
    final row = await _db
        .from('goods_donations')
        .select('campaign_id')
        .eq('id', offerId)
        .maybeSingle();
    return row?['campaign_id']?.toString();
  }
}
