import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/utils/parse.dart';

/// Ringkasan stok per jenis barang (diterima, disalurkan, tersedia).
class GoodsStockSummary {
  const GoodsStockSummary({
    required this.itemName,
    required this.unit,
    required this.receivedQuantity,
    required this.distributedQuantity,
  });

  final String itemName;
  final String unit;
  final int receivedQuantity;
  final int distributedQuantity;

  int get availableQuantity => receivedQuantity > distributedQuantity
      ? receivedQuantity - distributedQuantity
      : 0;
}

/// Satu tawaran barang berstatus `received` beserta sisa stok yang dapat disalurkan.
class ReceivedGoodsStock {
  const ReceivedGoodsStock({
    required this.goodsDonationId,
    this.needId,
    required this.itemName,
    required this.unit,
    required this.receivedQuantity,
    required this.distributedQuantity,
    this.donorLabel = 'Donatur',
    this.createdAt,
  });

  final String goodsDonationId;
  final String? needId;
  final String itemName;
  final String unit;
  final int receivedQuantity;
  final int distributedQuantity;
  final String donorLabel;
  final DateTime? createdAt;

  int get remainingQuantity => receivedQuantity > distributedQuantity
      ? receivedQuantity - distributedQuantity
      : 0;

  String get optionLabel =>
      '$itemName ($remainingQuantity $unit tersedia · $donorLabel)';
}

/// Satu rincian item di dalam catatan penyaluran (`goods_distribution_items`).
class GoodsDistributionItemEntry {
  const GoodsDistributionItemEntry({
    required this.id,
    required this.distributionId,
    required this.goodsDonationId,
    required this.itemName,
    required this.unit,
    required this.quantity,
  });

  final String id;
  final String distributionId;
  final String goodsDonationId;
  final String itemName;
  final String unit;
  final int quantity;

  String get quantityLabel => '$quantity $unit';
}

/// Satu catatan penyaluran barang (`goods_distributions`).
class GoodsDistributionRecord {
  const GoodsDistributionRecord({
    required this.id,
    required this.campaignId,
    required this.beneficiaryId,
    required this.beneficiaryName,
    this.distributedAt,
    required this.proofPhotoPath,
    this.proofPhotoUrl,
    this.notes,
    this.items = const [],
  });

  final String id;
  final String campaignId;
  final String beneficiaryId;
  final String beneficiaryName;
  final DateTime? distributedAt;
  final String proofPhotoPath;
  final String? proofPhotoUrl;
  final String? notes;
  final List<GoodsDistributionItemEntry> items;
}

/// Laporan penyaluran barang (`goods_delivery_reports`).
class GoodsDeliveryReport {
  const GoodsDeliveryReport({
    required this.id,
    required this.campaignId,
    required this.description,
    this.publishedAt,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String campaignId;
  final String description;
  final DateTime? publishedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isPublished => publishedAt != null;

  factory GoodsDeliveryReport.fromMap(Map<String, dynamic> m) =>
      GoodsDeliveryReport(
        id: m['id'] as String,
        campaignId: (m['campaign_id'] ?? '') as String,
        description: (m['description'] ?? '') as String,
        publishedAt: asDate(m['published_at']),
        createdAt: asDate(m['created_at']),
        updatedAt: asDate(m['updated_at']),
      );
}

/// Data lengkap halaman pemilik Penyaluran Barang (S09.01).
class GoodsDistributionOverview {
  const GoodsDistributionOverview({
    required this.campaign,
    required this.beneficiaryName,
    required this.beneficiaryType,
    required this.stocks,
    required this.summaries,
    required this.distributions,
    this.report,
    this.pendingAcceptedCount = 0,
  });

  final Campaign campaign;
  final String beneficiaryName;
  final String beneficiaryType;
  final List<ReceivedGoodsStock> stocks;
  final List<GoodsStockSummary> summaries;
  final List<GoodsDistributionRecord> distributions;
  final GoodsDeliveryReport? report;
  final int pendingAcceptedCount;

  bool get hasAvailableStock => stocks.any((s) => s.remainingQuantity > 0);

  int get totalReceivedItems =>
      stocks.fold(0, (sum, s) => sum + s.receivedQuantity);

  int get totalDistributedItems =>
      stocks.fold(0, (sum, s) => sum + s.distributedQuantity);

  bool get canRecordDistribution =>
      campaign.status == CampaignStatus.completed && hasAvailableStock;

  bool get canPublishReport =>
      campaign.status == CampaignStatus.completed &&
      distributions.isNotEmpty &&
      pendingAcceptedCount == 0 &&
      !hasAvailableStock &&
      !(report?.isPublished ?? false);
}

/// Data laporan penyaluran untuk tampilan publik & pratinjau (S09.05 / Detail Kampanye).
class GoodsPublicReportData {
  const GoodsPublicReportData({
    required this.campaign,
    this.report,
    this.needs = const [],
    this.distributions = const [],
    this.distributedItems = const [],
    this.photoUrls = const [],
  });

  final Campaign campaign;
  final GoodsDeliveryReport? report;
  final List<GoodsNeed> needs;
  final List<GoodsDistributionRecord> distributions;
  final List<GoodsDistributionItemEntry> distributedItems;
  final List<String> photoUrls;

  bool get isPublished => report?.isPublished ?? false;

  /// Menggabungkan item yang disalurkan per nama barang dan satuan (unit dipisah).
  List<({String itemName, String unit, int quantity})> get itemTotals {
    final map = <String, ({String itemName, String unit, int quantity})>{};
    for (final item in distributedItems) {
      final key =
          '${item.itemName.trim().toLowerCase()}|${item.unit.trim().toLowerCase()}';
      final prev = map[key];
      map[key] = (
        itemName: item.itemName,
        unit: item.unit,
        quantity: (prev?.quantity ?? 0) + item.quantity,
      );
    }
    return map.values.toList();
  }
}
