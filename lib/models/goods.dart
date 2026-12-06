import 'package:itsbisa/utils/parse.dart';

/// Status tawaran barang dari donatur (tabel goods_donations).
class GoodsOfferStatus {
  GoodsOfferStatus._();

  static const offered = 'offered';
  static const accepted = 'accepted';
  static const received = 'received';
  static const rejected = 'rejected';
  static const cancelled = 'cancelled';

  static String label(String status) => switch (status) {
    offered => 'Menunggu Persetujuan',
    accepted => 'Disetujui',
    received => 'Barang Diterima',
    rejected => 'Ditolak',
    cancelled => 'Dibatalkan',
    _ => status,
  };
}

/// Satu baris kebutuhan barang pada kampanye barang (campaign_goods_needs).
class GoodsNeed {
  const GoodsNeed({
    required this.id,
    required this.campaignId,
    required this.itemName,
    required this.unit,
    required this.quantityNeeded,
    this.quantityReceived = 0,
  });

  final String id;
  final String campaignId;
  final String itemName;
  final String unit;
  final int quantityNeeded;
  final int quantityReceived;

  /// Sisa yang masih dibutuhkan.
  int get remaining =>
      quantityNeeded > quantityReceived ? quantityNeeded - quantityReceived : 0;

  /// Nilai 0.0 sampai 1.0 untuk progress bar.
  double get progress {
    if (quantityNeeded <= 0) return 0;
    return (quantityReceived / quantityNeeded).clamp(0.0, 1.0).toDouble();
  }

  factory GoodsNeed.fromMap(Map<String, dynamic> m) => GoodsNeed(
    id: m['id'] as String,
    campaignId: (m['campaign_id'] ?? '') as String,
    itemName: (m['item_name'] ?? '') as String,
    unit: (m['unit'] ?? 'pcs') as String,
    quantityNeeded: asInt(m['quantity_needed']),
    quantityReceived: asInt(m['quantity_received']),
  );
}

/// Tawaran barang dari donatur (goods_donations).
class GoodsOffer {
  const GoodsOffer({
    required this.id,
    required this.campaignId,
    required this.campaignTitle,
    required this.needId,
    required this.itemName,
    required this.unit,
    required this.quantity,
    required this.status,
    this.note,
    this.createdAt,
  });

  final String id;
  final String campaignId;
  final String campaignTitle;
  final String needId;
  final String itemName;
  final String unit;
  final int quantity;
  final String status;
  final String? note;
  final DateTime? createdAt;

  String get statusLabel => GoodsOfferStatus.label(status);

  factory GoodsOffer.fromMap(Map<String, dynamic> m) => GoodsOffer(
    id: m['id'] as String,
    campaignId: (m['campaign_id'] ?? '') as String,
    campaignTitle: (m['campaign_title'] ?? '') as String,
    needId: (m['need_id'] ?? '') as String,
    itemName: (m['item_name'] ?? '') as String,
    unit: (m['unit'] ?? 'pcs') as String,
    quantity: asInt(m['quantity']),
    status: (m['status'] ?? GoodsOfferStatus.offered) as String,
    note: m['note'] as String?,
    createdAt: asDate(m['created_at']),
  );
}