import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/services/file_pick_service.dart';
import 'package:itsbisa/services/storage_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';

/// Donasi barang sisi pemilik kampanye (F15): kebutuhan, tawaran masuk,
/// tinjauan, jadwal serah terima, dan konfirmasi penerimaan.
///
/// Perubahan status tawaran selalu lewat RPC (tabel goods_donations dan
/// goods_handovers tidak bisa diubah langsung oleh pengguna):
///   offered --review_goods_donation--> accepted / rejected
///   accepted --schedule_goods_handover--> accepted + jadwal
///   accepted --confirm_goods_receipt--> received (menambah progres kebutuhan)
class GoodsService {
  GoodsService._();

  static SupabaseClient get _db => Supabase.instance.client;

  /// Kebutuhan barang + jumlah yang sudah diterima & disetujui per kebutuhan.
  static Future<List<GoodsNeed>> fetchNeeds(String campaignId) async {
    final rows = await _db
        .from('campaign_goods_needs')
        .select('id, item_name, target_quantity, unit, description, created_at')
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
      final donations = await _db
          .from('goods_donations')
          .select('need_id, quantity, status')
          .eq('campaign_id', campaignId)
          .inFilter('status', [
            GoodsOfferStatus.received,
            GoodsOfferStatus.accepted,
          ]);
      for (final r in donations) {
        final needId = r['need_id'] as String?;
        if (needId == null) continue;
        final qty = (r['quantity'] as num?)?.toInt() ?? 0;
        final status = r['status'] as String?;
        if (status == GoodsOfferStatus.received) {
          receivedTotals[needId] = (receivedTotals[needId] ?? 0) + qty;
        } else if (status == GoodsOfferStatus.accepted) {
          acceptedTotals[needId] = (acceptedTotals[needId] ?? 0) + qty;
        }
      }
    }

    return [
      for (final n in needs)
        n.withQuotas(
          received: receivedTotals[n.id] ?? 0,
          accepted: acceptedTotals[n.id] ?? 0,
        ),
    ];
  }

  /// Semua tawaran untuk kampanye ini (pemilik dan admin dapat membaca).
  static Future<List<GoodsOffer>> fetchOffers(String campaignId) async {
    final rows = await _db
        .from('goods_donations')
        .select(
          'id, campaign_id, need_id, item_name, item_description, quantity, unit, '
          'item_condition, status, message, is_anonymous, rejection_reason, created_at, '
          'goods_handovers(location, scheduled_at, handed_over_at, received_at, notes, receipt_photo_path)',
        )
        .eq('campaign_id', campaignId)
        .order('created_at', ascending: false);
    final offers = rows.map(GoodsOffer.fromMap).toList();
    return _withPhotos(offers);
  }

  /// Foto lampiran donatur dibaca terpisah: jika belum ada akses, daftar tawaran tetap tampil.
  static Future<List<GoodsOffer>> _withPhotos(List<GoodsOffer> offers) async {
    if (offers.isEmpty) return offers;
    try {
      final rows = await _db
          .from('goods_donation_photos')
          .select('goods_donation_id, file_path')
          .inFilter('goods_donation_id', [for (final o in offers) o.id]);
      final byOffer = <String, List<String>>{};
      for (final r in rows) {
        byOffer.putIfAbsent(r['goods_donation_id'] as String, () => []).add(r['file_path'] as String);
      }
      return [
        for (final o in offers)
          GoodsOffer(
            id: o.id,
            campaignId: o.campaignId,
            needId: o.needId,
            itemName: o.itemName,
            itemDescription: o.itemDescription,
            quantity: o.quantity,
            unit: o.unit,
            itemCondition: o.itemCondition,
            status: o.status,
            message: o.message,
            isAnonymous: o.isAnonymous,
            rejectionReason: o.rejectionReason,
            createdAt: o.createdAt,
            handover: o.handover,
            photoPaths: byOffer[o.id] ?? const [],
          ),
      ];
    } catch (_) {
      return offers;
    }
  }

  /// URL sementara untuk foto lampiran donatur.
  static Future<String?> photoUrl(String path) async {
    try {
      return await StorageService.signedUrl(Buckets.goodsOffers, path);
    } catch (_) {
      return null;
    }
  }

  /// S06.06: terima (penuh atau sebagian sesuai sisa kuota) atau tolak tawaran.
  /// Alasan wajib jika ditolak.
  static Future<void> reviewOffer(
    String offerId, {
    required bool approve,
    String? reason,
    int? approvedQuantity,
  }) async {
    if (!approve && (reason == null || reason.trim().isEmpty)) {
      throw const ItsbisaException('Tuliskan alasan penolakan');
    }
    if (approve && approvedQuantity != null && approvedQuantity <= 0) {
      throw const ItsbisaException('Jumlah yang disetujui harus lebih dari 0');
    }
    final params = <String, dynamic>{
      'p_goods_donation_id': offerId,
      'p_approve': approve,
      'p_reason': approve ? null : reason!.trim(),
      if (approve && approvedQuantity != null)
        'p_approved_quantity': approvedQuantity,
    };
    await _db.rpc('review_goods_donation', params: params);
  }

  /// S06.06: lokasi dan waktu serah terima untuk tawaran yang sudah diterima.
  static Future<void> scheduleHandover(
    String offerId, {
    required String location,
    required DateTime scheduledAt,
    String? notes,
  }) async {
    if (location.trim().isEmpty) throw const ItsbisaException('Isi lokasi serah terima');
    await _db.rpc('schedule_goods_handover', params: {
      'p_goods_donation_id': offerId,
      'p_location': location.trim(),
      'p_scheduled_at': scheduledAt.toUtc().toIso8601String(),
      'p_notes': (notes ?? '').trim().isEmpty ? null : notes!.trim(),
    });
  }

  /// S06.08 "Tandai diterima": unggah bukti lalu konfirmasi. Database mewajibkan
  /// receipt_photo_path saat received_at diisi.
  static Future<void> confirmReceipt(GoodsOffer offer, PickedFile photo) async {
    // Policy itsbisa_goods_handover_file_upload: folder campaign_id/goods_donation_id,
    // pemilik kampanye, tawaran berstatus accepted.
    final path = await StorageService.upload(
      Buckets.goodsHandovers,
      '${offer.campaignId}/${offer.id}',
      photo,
    );
    try {
      await _db.rpc('confirm_goods_receipt', params: {
        'p_goods_donation_id': offer.id,
        'p_receipt_photo_path': path,
      });
    } catch (_) {
      try {
        await StorageService.remove(Buckets.goodsHandovers, [path]);
      } catch (_) {}
      rethrow;
    }
  }
}
