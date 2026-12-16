import 'package:itsbisa/utils/parse.dart';

// Model donasi barang, dipakai bersama:
// - sisi pemilik (Satya): GoodsNeedDraft, GoodsHandover, GoodsService
// - sisi donatur: GoodsDonorService, goods_donor_pages, goods_offers_history
// Getter "alias" (quantityNeeded, quantityReceived, remaining, progress, note)
// dipertahankan supaya kode sisi donatur tetap jalan tanpa diubah.

/// Kebutuhan barang yang diisi saat mengajukan kampanye barang (S03.04).
/// Belum tersimpan di database.
class GoodsNeedDraft {
  const GoodsNeedDraft({
    required this.itemName,
    required this.targetQuantity,
    required this.unit,
    this.description,
  });

  final String itemName;
  final int targetQuantity;
  final String unit;
  final String? description;

  String get label => '$itemName · $targetQuantity $unit';
}

/// Satu baris `campaign_goods_needs` + jumlah yang sudah diterima & disetujui.
class GoodsNeed {
  const GoodsNeed({
    required this.id,
    this.campaignId = '',
    required this.itemName,
    required this.targetQuantity,
    required this.unit,
    this.description,
    this.receivedQuantity = 0,
    this.acceptedQuantity = 0,
  });

  final String id;
  final String campaignId;
  final String itemName;

  /// Kolom `target_quantity`.
  final int targetQuantity;
  final String unit;
  final String? description;

  /// Jumlah dari tawaran berstatus `received` untuk kebutuhan ini.
  final int receivedQuantity;

  /// Jumlah dari tawaran berstatus `accepted` (disetujui/dijadwalkan) untuk kebutuhan ini.
  final int acceptedQuantity;

  /// Alias untuk kode sisi donatur.
  int get quantityNeeded => targetQuantity;
  int get quantityReceived => receivedQuantity;

  /// Total jumlah yang sudah terikat (diterima + disetujui/dijadwalkan).
  int get committedQuantity => receivedQuantity + acceptedQuantity;

  /// Sisa yang masih dibutuhkan (berdasarkan barang yang benar-benar diterima).
  int get remaining =>
      targetQuantity > receivedQuantity ? targetQuantity - receivedQuantity : 0;

  /// Sisa kuota yang masih dapat ditawarkan / disetujui tanpa melampaui target.
  int get remainingForApproval => targetQuantity > committedQuantity
      ? targetQuantity - committedQuantity
      : 0;

  /// True jika barang yang benar-benar diterima sudah mencapai target.
  bool get isTargetFulfilled => receivedQuantity >= targetQuantity;

  /// True jika total diterima + disetujui sudah memenuhi target.
  bool get isQuotaFull => committedQuantity >= targetQuantity;

  /// Nilai 0.0 sampai 1.0 untuk progress bar.
  double get progress {
    if (targetQuantity <= 0) return 0;
    return (receivedQuantity / targetQuantity).clamp(0.0, 1.0).toDouble();
  }

  factory GoodsNeed.fromMap(
    Map<String, dynamic> m, {
    int received = 0,
    int accepted = 0,
  }) => GoodsNeed(
    id: m['id'] as String,
    campaignId: (m['campaign_id'] ?? '') as String,
    itemName: (m['item_name'] ?? '') as String,
    targetQuantity: asInt(m['target_quantity']),
    unit: (m['unit'] ?? '') as String,
    description: m['description'] as String?,
    receivedQuantity: received,
    acceptedQuantity: accepted,
  );

  GoodsNeed withQuotas({required int received, int accepted = 0}) => GoodsNeed(
    id: id,
    campaignId: campaignId,
    itemName: itemName,
    targetQuantity: targetQuantity,
    unit: unit,
    description: description,
    receivedQuantity: received,
    acceptedQuantity: accepted,
  );

  GoodsNeed withReceived(int value) =>
      withQuotas(received: value, accepted: acceptedQuantity);
}

/// Status `goods_donations.status` di database.
class GoodsOfferStatus {
  GoodsOfferStatus._();

  static const offered = 'offered';
  static const accepted = 'accepted';
  static const rejected = 'rejected';
  static const received = 'received';
  static const cancelled = 'cancelled';

  static String label(String status, {bool scheduled = false}) =>
      switch (status) {
        offered => 'Menunggu tinjauan',
        accepted => scheduled ? 'Dijadwalkan' : 'Disetujui',
        rejected => 'Ditolak',
        received => 'Diterima',
        cancelled => 'Dibatalkan',
        _ => status,
      };
}

/// Jadwal serah terima (`goods_handovers`).
class GoodsHandover {
  const GoodsHandover({
    required this.location,
    this.scheduledAt,
    this.handedOverAt,
    this.receivedAt,
    this.notes,
    this.receiptPhotoPath,
  });

  final String location;
  final DateTime? scheduledAt;
  final DateTime? handedOverAt;
  final DateTime? receivedAt;
  final String? notes;
  final String? receiptPhotoPath;

  factory GoodsHandover.fromMap(Map<String, dynamic> m) => GoodsHandover(
    location: (m['location'] ?? '') as String,
    scheduledAt: asDate(m['scheduled_at']),
    handedOverAt: asDate(m['handed_over_at']),
    receivedAt: asDate(m['received_at']),
    notes: m['notes'] as String?,
    receiptPhotoPath: m['receipt_photo_path'] as String?,
  );
}

/// Tawaran barang dari donatur (`goods_donations`).
class GoodsOffer {
  const GoodsOffer({
    required this.id,
    required this.campaignId,
    required this.itemName,
    required this.quantity,
    required this.unit,
    required this.status,
    this.campaignTitle = '',
    this.itemCondition = '',
    this.needId,
    this.itemDescription,
    this.message,
    this.isAnonymous = false,
    this.rejectionReason,
    this.createdAt,
    this.handover,
    this.photoPaths = const [],
  });

  final String id;
  final String campaignId;

  /// Judul kampanye (dari embed `campaigns(title)`), untuk riwayat donatur.
  final String campaignTitle;
  final String? needId;
  final String itemName;
  final String? itemDescription;
  final int quantity;
  final String unit;
  final String itemCondition;
  final String status;

  /// Kolom `message`: catatan dari donatur.
  final String? message;
  final bool isAnonymous;
  final String? rejectionReason;
  final DateTime? createdAt;
  final GoodsHandover? handover;
  final List<String> photoPaths;

  /// Alias untuk kode sisi donatur.
  String? get note => message;

  bool get isScheduled => handover != null;
  String get statusLabel =>
      GoodsOfferStatus.label(status, scheduled: isScheduled);

  /// Profil donatur privat (RLS), jadi pemilik hanya melihat label umum.
  String get donorLabel => isAnonymous ? 'Anonim' : 'Donatur ITS';

  String get summary => '$quantity $unit $itemName';

  factory GoodsOffer.fromMap(Map<String, dynamic> m) {
    final handover = asSingle(m['goods_handovers']);
    final campaign = asSingle(m['campaigns']);
    final photos = (m['goods_donation_photos'] as List? ?? const [])
        .map((p) => (p as Map)['file_path'] as String)
        .toList();
    return GoodsOffer(
      id: m['id'] as String,
      campaignId: m['campaign_id'] as String,
      campaignTitle:
          (campaign?['title'] ?? m['campaign_title'] ?? '') as String,
      needId: m['need_id'] as String?,
      itemName: (m['item_name'] ?? '') as String,
      itemDescription: m['item_description'] as String?,
      quantity: asInt(m['quantity']),
      unit: (m['unit'] ?? '') as String,
      itemCondition: (m['item_condition'] ?? '') as String,
      status: (m['status'] ?? GoodsOfferStatus.offered) as String,
      message: m['message'] as String?,
      isAnonymous: (m['is_anonymous'] ?? false) as bool,
      rejectionReason: m['rejection_reason'] as String?,
      createdAt: asDate(m['created_at']),
      handover: handover == null ? null : GoodsHandover.fromMap(handover),
      photoPaths: photos,
    );
  }
}

/// Aturan integritas aksi donasi barang di sisi klien (cermin dari migrasi 008).
class GoodsPolicy {
  GoodsPolicy._();

  static bool canApproveOffer({
    required String campaignStatus,
    DateTime? deadline,
    required GoodsOffer offer,
    GoodsNeed? need,
    DateTime? now,
  }) {
    if (campaignStatus != 'active') return false;
    final referenceNow = now ?? DateTime.now();
    if (deadline != null && !deadline.isAfter(referenceNow)) return false;
    if (offer.status != GoodsOfferStatus.offered) return false;
    if (need != null && offer.quantity > need.remainingForApproval) {
      return false;
    }
    return true;
  }

  /// Jumlah maksimal yang dapat disetujui untuk sebuah tawaran (mendukung
  /// persetujuan sebagian sesuai sisa kuota kebutuhan).
  static int maxApprovableQuantity({
    required String campaignStatus,
    DateTime? deadline,
    required GoodsOffer offer,
    GoodsNeed? need,
    DateTime? now,
  }) {
    if (campaignStatus != 'active') return 0;
    final referenceNow = now ?? DateTime.now();
    if (deadline != null && !deadline.isAfter(referenceNow)) return 0;
    if (offer.status != GoodsOfferStatus.offered) return 0;
    if (offer.quantity <= 0) return 0;
    if (need == null) return offer.quantity;
    final remaining = need.remainingForApproval;
    if (remaining <= 0) return 0;
    return offer.quantity < remaining ? offer.quantity : remaining;
  }

  /// True jika [approvedQuantity] valid untuk disetujui pada tawaran [offer].
  static bool canApproveOfferWithQuantity({
    required String campaignStatus,
    DateTime? deadline,
    required GoodsOffer offer,
    required int approvedQuantity,
    GoodsNeed? need,
    DateTime? now,
  }) {
    final maxQty = maxApprovableQuantity(
      campaignStatus: campaignStatus,
      deadline: deadline,
      offer: offer,
      need: need,
      now: now,
    );
    return maxQty > 0 && approvedQuantity > 0 && approvedQuantity <= maxQty;
  }

  /// Memfilter daftar tawaran berdasarkan kebutuhan barang ([needId] atau
  /// pencocokan nama barang jika tawaran belum memiliki `needId`).
  static List<GoodsOffer> filterOffersByNeed(
    List<GoodsOffer> offers, {
    String? needId,
    String? needItemName,
  }) {
    if (needId == null || needId.isEmpty) return List<GoodsOffer>.of(offers);
    final normalizedName = needItemName?.trim().toLowerCase();
    return offers.where((o) {
      if (o.needId == needId) return true;
      if (o.needId == null &&
          normalizedName != null &&
          normalizedName.isNotEmpty &&
          o.itemName.trim().toLowerCase() == normalizedName) {
        return true;
      }
      return false;
    }).toList();
  }

  static bool canRejectOffer({
    required String campaignStatus,
    required GoodsOffer offer,
  }) {
    if (campaignStatus != 'active' && campaignStatus != 'completed') {
      return false;
    }
    return offer.status == GoodsOfferStatus.offered;
  }

  static bool canScheduleHandover({
    required String campaignStatus,
    required GoodsOffer offer,
  }) {
    if (campaignStatus != 'active' && campaignStatus != 'completed') {
      return false;
    }
    return offer.status == GoodsOfferStatus.accepted;
  }

  static bool canConfirmReceipt({
    required String campaignStatus,
    required GoodsOffer offer,
    GoodsNeed? need,
  }) {
    if (campaignStatus != 'active' && campaignStatus != 'completed') {
      return false;
    }
    if (offer.status != GoodsOfferStatus.accepted) return false;
    if (offer.handover == null) return false;
    if (need != null && offer.quantity > need.remaining) return false;
    return true;
  }
}

/// Helper murni untuk memfilter tawaran barang berdasarkan kebutuhan barang.
List<GoodsOffer> filterGoodsOffers(
  List<GoodsOffer> offers, {
  String? needId,
  String? needItemName,
}) => GoodsPolicy.filterOffersByNeed(
  offers,
  needId: needId,
  needItemName: needItemName,
);
