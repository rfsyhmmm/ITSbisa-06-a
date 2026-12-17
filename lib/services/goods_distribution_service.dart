import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/models/goods_distribution.dart';
import 'package:itsbisa/services/campaign_service.dart';
import 'package:itsbisa/services/file_pick_service.dart';
import 'package:itsbisa/services/storage_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/utils/parse.dart';

/// Layanan penyaluran dan laporan barang (F16).
/// Terpisah dari `goods_service.dart` agar tidak menimbulkan konflik merge.
class GoodsDistributionService {
  GoodsDistributionService._();

  static SupabaseClient get _db => Supabase.instance.client;

  static String get _uid {
    final id = _db.auth.currentUser?.id;
    if (id == null) {
      throw const ItsbisaException('Silakan masuk terlebih dahulu');
    }
    return id;
  }

  /// Mengambil ringkasan persediaan, riwayat penyaluran, dan laporan untuk pemilik.
  static Future<GoodsDistributionOverview> fetchOwnerOverview(
    Campaign fallbackCampaign,
  ) async {
    final id = fallbackCampaign.id;
    final campaign = await CampaignService.fetchCampaign(id) ?? fallbackCampaign;

    final (
      beneficiaryRow,
      donationRows,
      distributionRows,
      reportRow,
    ) = await (
      _db
          .from('campaign_beneficiaries')
          .select('recipient_name, recipient_type')
          .eq('campaign_id', id)
          .maybeSingle(),
      _db
          .from('goods_donations')
          .select('id, need_id, item_name, unit, quantity, status, is_anonymous, created_at')
          .eq('campaign_id', id)
          .inFilter('status', [GoodsOfferStatus.received, GoodsOfferStatus.accepted])
          .order('created_at'),
      _db
          .from('goods_distributions')
          .select(
            'id, campaign_id, beneficiary_id, distributed_at, proof_photo_path, notes, '
            'goods_distribution_items(id, distribution_id, goods_donation_id, quantity)',
          )
          .eq('campaign_id', id)
          .order('distributed_at', ascending: false),
      _db
          .from('goods_delivery_reports')
          .select('id, campaign_id, description, published_at, created_at, updated_at')
          .eq('campaign_id', id)
          .maybeSingle(),
    ).wait;

    final beneficiaryName =
        (beneficiaryRow?['recipient_name'] as String?)?.trim().isNotEmpty == true
            ? (beneficiaryRow!['recipient_name'] as String).trim()
            : 'Penerima Bantuan Kampanye';
    final beneficiaryType =
        (beneficiaryRow?['recipient_type'] as String?) ?? '';

    final donationMap = <String, Map<String, dynamic>>{};
    var pendingAcceptedCount = 0;
    for (final row in donationRows) {
      final status = (row['status'] ?? '') as String;
      if (status == GoodsOfferStatus.accepted) {
        pendingAcceptedCount++;
      } else if (status == GoodsOfferStatus.received) {
        donationMap[row['id'] as String] = row;
      }
    }

    final distributedByDonation = <String, int>{};
    final rawDistributions = <GoodsDistributionRecord>[];
    for (final row in distributionRows) {
      final distId = row['id'] as String;
      final itemRows = (row['goods_distribution_items'] as List? ?? const [])
          .whereType<Map<String, dynamic>>();
      final entries = <GoodsDistributionItemEntry>[];
      for (final item in itemRows) {
        final donationId = item['goods_donation_id'] as String;
        final qty = asInt(item['quantity']);
        distributedByDonation[donationId] =
            (distributedByDonation[donationId] ?? 0) + qty;
        final source = donationMap[donationId];
        entries.add(
          GoodsDistributionItemEntry(
            id: item['id'] as String,
            distributionId: distId,
            goodsDonationId: donationId,
            itemName: (source?['item_name'] ?? 'Barang') as String,
            unit: (source?['unit'] ?? 'unit') as String,
            quantity: qty,
          ),
        );
      }

      final photoPath = (row['proof_photo_path'] ?? '') as String;
      rawDistributions.add(
        GoodsDistributionRecord(
          id: distId,
          campaignId: (row['campaign_id'] ?? id) as String,
          beneficiaryId: (row['beneficiary_id'] ?? '') as String,
          beneficiaryName: beneficiaryName,
          distributedAt: asDate(row['distributed_at']),
          proofPhotoPath: photoPath,
          proofPhotoUrl: await _safeSignedUrl(photoPath),
          notes: row['notes'] as String?,
          items: entries,
        ),
      );
    }

    final stocks = <ReceivedGoodsStock>[];
    final summaryMap = <String, GoodsStockSummary>{};
    for (final row in donationMap.values) {
      final donationId = row['id'] as String;
      final itemName = (row['item_name'] ?? '') as String;
      final unit = (row['unit'] ?? '') as String;
      final received = asInt(row['quantity']);
      final distributed = distributedByDonation[donationId] ?? 0;
      final isAnon = (row['is_anonymous'] ?? false) as bool;

      stocks.add(
        ReceivedGoodsStock(
          goodsDonationId: donationId,
          needId: row['need_id'] as String?,
          itemName: itemName,
          unit: unit,
          receivedQuantity: received,
          distributedQuantity: distributed,
          donorLabel: isAnon ? 'Anonim' : 'Donatur ITS',
          createdAt: asDate(row['created_at']),
        ),
      );

      final key = '${itemName.trim().toLowerCase()}|${unit.trim().toLowerCase()}';
      final prev = summaryMap[key];
      summaryMap[key] = GoodsStockSummary(
        itemName: itemName,
        unit: unit,
        receivedQuantity: (prev?.receivedQuantity ?? 0) + received,
        distributedQuantity: (prev?.distributedQuantity ?? 0) + distributed,
      );
    }

    return GoodsDistributionOverview(
      campaign: campaign,
      beneficiaryName: beneficiaryName,
      beneficiaryType: beneficiaryType,
      stocks: stocks,
      summaries: summaryMap.values.toList(),
      distributions: rawDistributions,
      report: reportRow == null ? null : GoodsDeliveryReport.fromMap(reportRow),
      pendingAcceptedCount: pendingAcceptedCount,
    );
  }

  /// Mencatat penyaluran barang via RPC `record_goods_distribution`.
  /// Foto diunggah ke bucket privat `itsbisa-goods-distributions` dengan path
  /// `campaign_id/user_id/file`.
  static Future<String> recordDistribution({
    required String campaignId,
    required List<({String goodsDonationId, int quantity})> items,
    required PickedFile proofPhoto,
    String? notes,
  }) async {
    if (items.isEmpty) {
      throw const ItsbisaException('Pilih minimal satu barang untuk disalurkan');
    }
    for (final item in items) {
      if (item.quantity <= 0) {
        throw const ItsbisaException('Jumlah penyaluran harus lebih dari 0');
      }
    }

    final uid = _uid;
    final photoPath = await StorageService.upload(
      Buckets.goodsDistributions,
      '$campaignId/$uid',
      proofPhoto,
    );

    final trimmedNotes = (notes ?? '').trim();
    try {
      final result = await _db.rpc(
        'record_goods_distribution',
        params: {
          'p_campaign_id': campaignId,
          'p_items': [
            for (final item in items)
              {
                'goods_donation_id': item.goodsDonationId,
                'quantity': item.quantity,
              },
          ],
          'p_proof_photo_path': photoPath,
          'p_notes': trimmedNotes.isEmpty ? null : trimmedNotes,
        },
      );
      return result.toString();
    } catch (_) {
      try {
        await StorageService.remove(Buckets.goodsDistributions, [photoPath]);
      } catch (_) {}
      rethrow;
    }
  }

  /// Menyimpan draf laporan penyaluran barang (`published_at IS NULL`).
  static Future<void> saveReportDraft({
    required String campaignId,
    required String description,
  }) async {
    final trimmed = description.trim();
    if (trimmed.isEmpty) {
      throw const ItsbisaException('Keterangan penyaluran wajib diisi');
    }
    _uid;
    final existing = await _db
        .from('goods_delivery_reports')
        .select('id, published_at')
        .eq('campaign_id', campaignId)
        .maybeSingle();

    if (existing == null) {
      await _db.from('goods_delivery_reports').insert({
        'campaign_id': campaignId,
        'description': trimmed,
      });
    } else {
      if (existing['published_at'] != null) {
        throw const ItsbisaException('Laporan sudah dipublikasikan');
      }
      await _db
          .from('goods_delivery_reports')
          .update({'description': trimmed})
          .eq('campaign_id', campaignId);
    }
  }

  /// Memublikasikan laporan penyaluran barang via RPC `publish_goods_delivery_report`.
  static Future<String> publishReport({
    required String campaignId,
    required String description,
  }) async {
    final trimmed = description.trim();
    if (trimmed.isEmpty) {
      throw const ItsbisaException('Keterangan penyaluran tidak boleh kosong');
    }
    _uid;
    final result = await _db.rpc(
      'publish_goods_delivery_report',
      params: {
        'p_campaign_id': campaignId,
        'p_description': trimmed,
      },
    );
    return result.toString();
  }

  /// Mengambil laporan penyaluran untuk tampilan publik di Detail Kampanye & S09.05.
  /// Mengikuti aturan RLS:
  /// - `goods_delivery_reports` terbaca publik saat `published_at IS NOT NULL`.
  /// - `campaign_goods_needs` terbaca publik untuk daftar kebutuhan.
  /// - `goods_distributions` / `goods_distribution_items` / foto bukti dibaca
  ///   secara aman sesuai hak akses pengguna saat ini.
  static Future<GoodsPublicReportData> fetchPublicReport(
    Campaign fallbackCampaign,
  ) async {
    final id = fallbackCampaign.id;
    final campaign = await CampaignService.fetchCampaign(id) ?? fallbackCampaign;

    final reportRow = await _db
        .from('goods_delivery_reports')
        .select('id, campaign_id, description, published_at, created_at, updated_at')
        .eq('campaign_id', id)
        .maybeSingle();

    final report = reportRow == null ? null : GoodsDeliveryReport.fromMap(reportRow);

    final needs = await _fetchNeedsSafe(id);

    if (report == null || !report.isPublished) {
      return GoodsPublicReportData(
        campaign: campaign,
        report: report,
        needs: needs,
      );
    }

    final distributions = await _fetchDistributionsSafe(campaign);
    final items = await _fetchDistributedItemsSafe(id, distributions);
    final photoUrls = await _fetchPublicPhotoUrlsSafe(campaign, distributions);

    return GoodsPublicReportData(
      campaign: campaign,
      report: report,
      needs: needs,
      distributions: distributions,
      distributedItems: items,
      photoUrls: photoUrls,
    );
  }

  static Future<List<GoodsNeed>> _fetchNeedsSafe(String campaignId) async {
    try {
      final rows = await _db
          .from('campaign_goods_needs')
          .select('id, campaign_id, item_name, target_quantity, unit, description')
          .eq('campaign_id', campaignId)
          .order('created_at');
      return rows.map(GoodsNeed.fromMap).toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<List<GoodsDistributionRecord>> _fetchDistributionsSafe(
    Campaign campaign,
  ) async {
    try {
      final rows = await _db
          .from('goods_distributions')
          .select(
            'id, campaign_id, beneficiary_id, distributed_at, proof_photo_path, notes',
          )
          .eq('campaign_id', campaign.id)
          .order('distributed_at', ascending: false);

      final out = <GoodsDistributionRecord>[];
      for (final row in rows) {
        final photoPath = (row['proof_photo_path'] ?? '') as String;
        out.add(
          GoodsDistributionRecord(
            id: row['id'] as String,
            campaignId: (row['campaign_id'] ?? campaign.id) as String,
            beneficiaryId: (row['beneficiary_id'] ?? '') as String,
            beneficiaryName: 'Penerima Bantuan',
            distributedAt: asDate(row['distributed_at']),
            proofPhotoPath: photoPath,
            proofPhotoUrl: await _safeSignedUrl(photoPath),
            notes: row['notes'] as String?,
          ),
        );
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static Future<List<GoodsDistributionItemEntry>> _fetchDistributedItemsSafe(
    String campaignId,
    List<GoodsDistributionRecord> distributions,
  ) async {
    try {
      final distIds = [for (final d in distributions) d.id];
      final query = _db
          .from('goods_distribution_items')
          .select(
            'id, distribution_id, goods_donation_id, quantity, '
            'goods_donations!inner(campaign_id, item_name, unit)',
          )
          .eq('goods_donations.campaign_id', campaignId);

      final rows = distIds.isNotEmpty
          ? await _db
              .from('goods_distribution_items')
              .select(
                'id, distribution_id, goods_donation_id, quantity, '
                'goods_donations(item_name, unit)',
              )
              .inFilter('distribution_id', distIds)
          : await query;

      return [
        for (final row in rows)
          () {
            final donation = asSingle(row['goods_donations']);
            return GoodsDistributionItemEntry(
              id: row['id'] as String,
              distributionId: (row['distribution_id'] ?? '') as String,
              goodsDonationId: (row['goods_donation_id'] ?? '') as String,
              itemName: (donation?['item_name'] ?? 'Barang') as String,
              unit: (donation?['unit'] ?? 'unit') as String,
              quantity: asInt(row['quantity']),
            );
          }(),
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<List<String>> _fetchPublicPhotoUrlsSafe(
    Campaign campaign,
    List<GoodsDistributionRecord> distributions,
  ) async {
    final fromDist = [
      for (final d in distributions)
        if ((d.proofPhotoUrl ?? '').isNotEmpty) d.proofPhotoUrl!,
    ];
    if (fromDist.isNotEmpty) return fromDist;

    if (campaign.status != CampaignStatus.reported ||
        campaign.ownerId.isEmpty) {
      return const [];
    }
    try {
      final folder = '${campaign.id}/${campaign.ownerId}';
      final objects = await _db.storage
          .from(Buckets.goodsDistributions)
          .list(path: folder);
      final urls = <String>[];
      for (final obj in objects) {
        if (obj.name.isEmpty) continue;
        final url = await _safeSignedUrl('$folder/${obj.name}');
        if (url != null) urls.add(url);
      }
      return urls;
    } catch (_) {
      return const [];
    }
  }

  static Future<String?> _safeSignedUrl(String path) async {
    if (path.trim().isEmpty) return null;
    try {
      return await StorageService.signedUrl(Buckets.goodsDistributions, path);
    } catch (_) {
      return null;
    }
  }
}
