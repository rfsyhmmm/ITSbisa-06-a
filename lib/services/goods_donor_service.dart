import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/services/campaign_service.dart';
import 'package:itsbisa/services/file_pick_service.dart';
import 'package:itsbisa/services/storage_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';

/// Donasi barang sisi donatur (F15/F08): kebutuhan, tawaran, foto, dan riwayat.
/// Terhubung langsung ke tabel `campaign_goods_needs`, `goods_donations`,
/// `goods_donation_photos`, dan `goods_handovers`.
class GoodsDonorService {
  GoodsDonorService._();

  static const bool useDemoData = false;

  static SupabaseClient get _db => Supabase.instance.client;

  static String get _uid {
    final id = _db.auth.currentUser?.id;
    if (id == null) {
      throw const ItsbisaException('Silakan masuk terlebih dahulu');
    }
    return id;
  }

  /// Daftar kebutuhan barang suatu kampanye beserta progres diterima & kuota disetujui.
  static Future<List<GoodsNeed>> fetchNeeds(String campaignId) async {
    final rows = await _db
        .from('campaign_goods_needs')
        .select('id, campaign_id, item_name, target_quantity, unit, description, created_at')
        .eq('campaign_id', campaignId)
        .order('created_at');
    final needs = rows.map(GoodsNeed.fromMap).toList();
    if (needs.isEmpty) return needs;

    final receivedTotals = <String, int>{};
    final acceptedTotals = <String, int>{};
    var loadedFromRpc = false;

    try {
      final quotaRows = await _db.rpc(
        'get_goods_need_quotas',
        params: {'p_campaign_id': campaignId},
      );
      if (quotaRows is List && quotaRows.isNotEmpty) {
        for (final row in quotaRows) {
          if (row is! Map) continue;
          final needId = row['need_id'] as String?;
          if (needId == null) continue;
          receivedTotals[needId] =
              (row['received_quantity'] as num?)?.toInt() ?? 0;
          acceptedTotals[needId] =
              (row['accepted_quantity'] as num?)?.toInt() ?? 0;
        }
        loadedFromRpc = true;
      }
    } catch (_) {
      // Fallback di bawah jika RPC migrasi 008 belum tersedia di database.
    }

    if (!loadedFromRpc) {
      final totals = await _fetchReceivedTotals([campaignId]);
      receivedTotals.addAll(totals);
    }

    return [
      for (final n in needs)
        n.withQuotas(
          received: receivedTotals[n.id] ?? 0,
          accepted: acceptedTotals[n.id] ?? 0,
        ),
    ];
  }

  static Future<Map<String, int>> _fetchReceivedTotals(
    List<String> campaignIds,
  ) async {
    if (campaignIds.isEmpty) return const {};
    try {
      final rows = await _db
          .from('goods_donations')
          .select('need_id, quantity')
          .inFilter('campaign_id', campaignIds)
          .eq('status', GoodsOfferStatus.received);
      final totals = <String, int>{};
      for (final r in rows) {
        final needId = r['need_id'] as String?;
        if (needId == null) continue;
        totals[needId] =
            (totals[needId] ?? 0) + ((r['quantity'] as num?)?.toInt() ?? 0);
      }
      return totals;
    } catch (_) {
      return const {};
    }
  }

  /// Mengirim tawaran barang (`goods_donations`) beserta foto (`goods_donation_photos`).
  /// Mengembalikan id tawaran.
  static Future<String> submitOffer({
    required String campaignId,
    required String needId,
    required int quantity,
    String itemCondition = 'Layak pakai',
    String? note,
    List<PickedFile> photos = const [],
  }) async {
    final uid = _uid;
    final needs = await fetchNeeds(campaignId);
    final need = needs.where((n) => n.id == needId).firstOrNull;
    if (need == null) {
      throw const ItsbisaException('Barang kebutuhan tidak ditemukan.');
    }
    if (quantity <= 0) {
      throw const ItsbisaException('Jumlah harus lebih dari 0.');
    }
    if (need.remainingForApproval == 0) {
      throw const ItsbisaException(
        'Kebutuhan barang ini sudah terpenuhi atau sedang dalam proses serah terima.',
      );
    }
    if (quantity > need.remainingForApproval) {
      throw ItsbisaException(
        'Jumlah melebihi sisa kuota kebutuhan (${need.remainingForApproval} ${need.unit}).',
      );
    }
    if (photos.isEmpty) {
      throw const ItsbisaException('Lampirkan minimal satu foto kondisi barang.');
    }

    final condition = itemCondition.trim().isEmpty
        ? 'Layak pakai'
        : itemCondition.trim();
    final trimmedNote = (note ?? '').trim();

    // Jangan pakai .select('id') pada INSERT: policy SELECT `goods_offer_read`
    // memanggil `can_view_goods_donation(id)` (STABLE) yang men-query ulang
    // `goods_donations`, sehingga belum melihat baris baru di dalam INSERT ... RETURNING.
    await _db.from('goods_donations').insert({
      'campaign_id': campaignId,
      'need_id': need.id,
      'item_name': need.itemName,
      'item_condition': condition,
      'quantity': quantity,
      'unit': need.unit,
      if (trimmedNote.isNotEmpty) 'message': trimmedNote,
    });

    final created = await _db
        .from('goods_donations')
        .select('id')
        .eq('donor_id', uid)
        .eq('campaign_id', campaignId)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();

    final offerId = (created?['id'] as String?) ?? '';
    if (offerId.isEmpty) return '';

    final uploadedPaths = <String>[];
    try {
      for (final file in photos) {
        final path = await StorageService.upload(
          Buckets.goodsOffers,
          '$uid/$offerId',
          file,
        );
        uploadedPaths.add(path);
      }
      await _db.from('goods_donation_photos').insert([
        for (final path in uploadedPaths)
          {'goods_donation_id': offerId, 'file_path': path},
      ]);
    } catch (_) {
      if (uploadedPaths.isNotEmpty) {
        try {
          await StorageService.remove(Buckets.goodsOffers, uploadedPaths);
        } catch (_) {}
      }
      rethrow;
    }

    return offerId;
  }

  /// Semua tawaran barang milik donatur yang sedang login.
  static Future<List<GoodsOffer>> fetchMyOffers() async {
    final uid = _uid;
    final rows = await _db
        .from('goods_donations')
        .select(
          'id, campaign_id, need_id, item_name, item_description, quantity, unit, '
          'item_condition, status, message, is_anonymous, rejection_reason, created_at, '
          'campaigns(title), '
          'goods_handovers(location, scheduled_at, handed_over_at, received_at, notes, receipt_photo_path), '
          'goods_donation_photos(file_path)',
        )
        .eq('donor_id', uid)
        .order('created_at', ascending: false);
    return rows.map(GoodsOffer.fromMap).toList();
  }

  /// Satu tawaran berdasarkan id.
  static Future<GoodsOffer?> fetchOffer(String id) async {
    _uid;
    final row = await _db
        .from('goods_donations')
        .select(
          'id, campaign_id, need_id, item_name, item_description, quantity, unit, '
          'item_condition, status, message, is_anonymous, rejection_reason, created_at, '
          'campaigns(title), '
          'goods_handovers(location, scheduled_at, handed_over_at, received_at, notes, receipt_photo_path), '
          'goods_donation_photos(file_path)',
        )
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : GoodsOffer.fromMap(row);
  }

  /// Mengambil objek kampanye terkait untuk navigasi "Lihat Kampanye" di S06.04.
  static Future<Campaign?> fetchCampaign(String campaignId) =>
      CampaignService.fetchCampaign(campaignId);

  static Future<String?> offerPhotoUrl(String path) async {
    if (path.trim().isEmpty) return null;
    try {
      return await StorageService.signedUrl(Buckets.goodsOffers, path);
    } catch (_) {
      return null;
    }
  }

  static Future<String?> handoverReceiptUrl(String path) async {
    if (path.trim().isEmpty) return null;
    try {
      return await StorageService.signedUrl(Buckets.goodsHandovers, path);
    } catch (_) {
      return null;
    }
  }
}
