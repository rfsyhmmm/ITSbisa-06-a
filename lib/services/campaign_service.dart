import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/campaign_extras.dart';
import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/services/file_pick_service.dart';
import 'package:itsbisa/services/storage_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/utils/parse.dart';
import 'package:itsbisa/services/donation_service.dart';
import 'package:uuid/uuid.dart';

/// Data yang diisi penggalang di form Galang Dana (F05).
class CampaignDraft {
  CampaignDraft({
    required this.categoryId,
    required this.title,
    required this.story,
    required this.targetAmount,
    required this.deadline,
    required this.isSelf,
    required this.recipientType,
    required this.recipientName,
    this.identityNumber,
    this.contactPhone,
    this.cover,
    this.documents = const [],
    this.consent,
    this.campaignType = 'money',
    this.goodsNeeds = const [],
  });

  final String id = const Uuid().v4();

  /// 'money' (Bantuan Dana) atau 'goods' (Bantuan Barang).
  final String campaignType;
  bool get isGoods => campaignType == 'goods';

  /// Wajib minimal satu untuk kampanye barang (S03.04).
  final List<GoodsNeedDraft> goodsNeeds;

  CampaignDraft withGoodsNeeds(List<GoodsNeedDraft> needs) => CampaignDraft._copy(this, needs);

  CampaignDraft._copy(CampaignDraft d, this.goodsNeeds)
    : categoryId = d.categoryId,
      title = d.title,
      story = d.story,
      targetAmount = d.targetAmount,
      deadline = d.deadline,
      isSelf = d.isSelf,
      recipientType = d.recipientType,
      recipientName = d.recipientName,
      identityNumber = d.identityNumber,
      contactPhone = d.contactPhone,
      cover = d.cover,
      documents = d.documents,
      consent = d.consent,
      campaignType = d.campaignType;
  final String categoryId;
  final String title;
  final String story;
  final int targetAmount; // diabaikan untuk kampanye barang (target_amount NULL)
  final DateTime deadline;
  final bool isSelf; // bantuan untuk diri sendiri
  final String recipientType; // contoh: Mahasiswa, Keluarga, Organisasi
  final String recipientName;
  final String? identityNumber;
  final String? contactPhone;
  final PickedFile? cover;
  final List<({String type, PickedFile file})> documents;
  final PickedFile? consent; // wajib jika bukan untuk diri sendiri
}

/// Semua akses data kampanye: daftar, detail, pengajuan, pencairan, laporan.
class CampaignService {
  CampaignService._();

  static SupabaseClient get _db => Supabase.instance.client;
  static String get _uid {
    final id = _db.auth.currentUser?.id;
    if (id == null) {
      throw const ItsbisaException('Silakan masuk terlebih dahulu');
    }
    return id;
  }

  static final Map<String, DateTime> _lastSubmittedAt = {};

  static bool wasSubmittedSince(String type, DateTime since) {
    final at = _lastSubmittedAt[type];
    return at != null && !at.isBefore(since);
  }

  static void markCampaignSubmitted(String type, {DateTime? at}) {
    _lastSubmittedAt[type] = at ?? DateTime.now();
  }

  static void resetSubmittedTrackingForTest() => _lastSubmittedAt.clear();

  static bool shouldSaveDraft({
    required String type,
    required DateTime formStartedAt,
  }) => !wasSubmittedSince(type, formStartedAt);

  static Future<String?> _fetchRawCampaignStatus(String id) async {
    final row = await _db
        .from('campaigns')
        .select('status')
        .eq('id', id)
        .maybeSingle();
    return row?['status'] as String?;
  }

  static Future<void> _deleteFormDraftBestEffort(String type) async {
    try {
      await deleteFormDraft(type);
      return;
    } catch (_) {}
    await Future<void>.delayed(const Duration(milliseconds: 250));
    try {
      await deleteFormDraft(type);
    } catch (_) {}
  }

  static Future<String?> _verifySubmittedOnServer(String id) async {
    try {
      final status = await _fetchRawCampaignStatus(id);
      if (status != null && status != CampaignStatus.draft) return status;
    } catch (_) {}
    await Future<void>.delayed(const Duration(milliseconds: 400));
    try {
      return await _fetchRawCampaignStatus(id);
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------------ daftar
  static Future<List<CampaignCategory>> fetchCategories() async {
    final rows = await _db
        .from('categories')
        .select('id, name, slug')
        .eq('is_active', true)
        .order('name');
    return rows.map(CampaignCategory.fromMap).toList();
  }

  /// Daftar kampanye dana publik. Dipakai Home dan tab Donasi (F03).
  static Future<List<Campaign>> fetchCampaigns({
    String? search,
    String? categoryId,
    bool urgentOnly = false,
    bool activeOnly = true,
    List<String>? statuses,
    int limit = 20,
    int offset = 0,
  }) async {
    final effectiveStatuses =
        statuses ?? (activeOnly ? const [CampaignStatus.active] : null);
    final rows = await _db.rpc(
      'get_money_campaigns',
      params: {
        'p_search': search,
        'p_category_id': categoryId,
        'p_urgent_only': urgentOnly,
        'p_statuses': effectiveStatuses,
        'p_limit': limit,
        'p_offset': offset,
      },
    );
    final list = _toCampaigns(rows);
    final activeListOnly =
        effectiveStatuses != null &&
        effectiveStatuses.length == 1 &&
        effectiveStatuses.first == CampaignStatus.active;
    if (activeListOnly) {
      return list.where((c) => !c.isDelisted).toList();
    }
    return list;
  }

  /// Home needs the newest eligible campaigns across both types. The money
  /// listing RPC orders by deadline before applying its limit.
  static Future<List<Campaign>> fetchLatestUrgentCampaigns() async {
    final now = DateTime.now().toUtc();
    final cutoff = now.add(const Duration(days: 7)).toIso8601String();
    final result = <Campaign>[];
    const pageSize = 20;
    for (var offset = 0; ; offset += pageSize) {
      final rows = await _db
          .from('campaigns')
          .select(
            'id, owner_id, category_id, title, story, cover_image_url, is_urgent, '
            'target_amount, collected_amount, deadline, status, created_at, '
            'campaign_type, categories(name), profiles(full_name)',
          )
          .eq('status', CampaignStatus.active)
          .inFilter('campaign_type', ['money', 'goods'])
          .or('is_urgent.eq.true,deadline.lte.$cutoff')
          .or('deadline.is.null,deadline.gt.${now.toIso8601String()}')
          .order('created_at', ascending: false)
          .order('id')
          .range(offset, offset + pageSize - 1);

      // A money campaign may have reached its goal before its status updates.
      for (final row in rows) {
        final campaign = Campaign.fromMap({
          ...row,
          'owner_name': asSingle(row['profiles'])?['full_name'],
          'category_name': asSingle(row['categories'])?['name'],
          'is_urgent': true,
        });
        if (campaign.isDelisted) continue;
        if (campaign.isMoney &&
            (campaign.deadline == null || campaign.targetAmount <= 0)) {
          continue;
        }
        result.add(campaign);
        if (result.length == 3) return result;
      }
      if (rows.length < pageSize) return result;
    }
  }

  /// Daftar gabungan kampanye Dana dan Barang dari database untuk Home & Donasi (F03).
  /// [campaignType]: `null`/'all', `'money'`, atau `'goods'`.
  static Future<List<Campaign>> fetchExploreCampaigns({
    String? search,
    String? categoryId,
    bool urgentOnly = false,
    String? campaignType,
    List<String>? statuses,
    int limit = 50,
  }) async {
    final effectiveStatuses = statuses ?? const [CampaignStatus.active];
    final includeMoney = campaignType == null || campaignType == 'all' || campaignType == 'money';
    final includeGoods = campaignType == null || campaignType == 'all' || campaignType == 'goods';

    final (money, goods) = await (
      includeMoney
          ? fetchCampaigns(
              search: search,
              categoryId: categoryId,
              urgentOnly: urgentOnly,
              statuses: effectiveStatuses,
              limit: limit,
            )
          : Future.value(const <Campaign>[]),
      includeGoods
          ? fetchGoodsCampaigns(
              search: search,
              categoryId: categoryId,
              urgentOnly: urgentOnly,
              statuses: effectiveStatuses,
              limit: limit,
            )
          : Future.value(const <Campaign>[]),
    ).wait;

    final combined = [...money, ...goods];
    combined.sort((a, b) {
      final aActive = a.isActive ? 0 : 1;
      final bActive = b.isActive ? 0 : 1;
      if (aActive != bActive) return aActive.compareTo(bActive);
      if (a.isActive) {
        final aEnd = a.deadline ?? DateTime(9999);
        final bEnd = b.deadline ?? DateTime(9999);
        return aEnd.compareTo(bEnd);
      }
      return (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0));
    });
    return combined.length > limit ? combined.sublist(0, limit) : combined;
  }

  /// Kampanye milik pengguna (semua status), untuk Riwayat > Kampanye Saya (F08).
  static Future<List<Campaign>> fetchMyCampaigns() async {
    final money = await _db.rpc(
      'get_money_campaigns',
      params: {'p_owner_only': true, 'p_limit': 100},
    );
    final goods = await fetchGoodsCampaigns(ownerId: _uid);
    final all = [..._toCampaigns(money), ...goods];
    all.sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
    return all;
  }

  static Future<Campaign?> fetchCampaign(String id) async {
    final rows = await _db.rpc(
      'get_money_campaigns',
      params: {'p_campaign_id': id, 'p_limit': 1},
    );
    final list = _toCampaigns(rows);
    if (list.isNotEmpty) return list.first;
    // get_money_campaigns hanya untuk kampanye dana; kampanye barang dibaca langsung.
    final goods = await fetchGoodsCampaigns(campaignId: id);
    return goods.isEmpty ? null : goods.first;
  }

  /// Kampanye barang dibaca langsung dari tabel `campaigns` (RLS campaign_select:
  /// publik untuk status aktif dst., pemilik, dan admin). Nama penggalang hanya
  /// terbaca oleh pemilik sendiri dan admin (RLS profiles).
  static Future<List<Campaign>> fetchGoodsCampaigns({
    String? campaignId,
    String? ownerId,
    String? search,
    String? categoryId,
    bool urgentOnly = false,
    List<String>? statuses,
    int limit = 100,
  }) async {
    var q = _db
        .from('campaigns')
        .select(
          'id, owner_id, category_id, title, story, cover_image_url, is_urgent, '
          'target_amount, collected_amount, deadline, status, created_at, campaign_type, '
          'categories(name), profiles(full_name)',
        )
        .eq('campaign_type', 'goods');
    if (campaignId != null) q = q.eq('id', campaignId);
    if (ownerId != null) q = q.eq('owner_id', ownerId);
    if (categoryId != null && categoryId.isNotEmpty) {
      q = q.eq('category_id', categoryId);
    }
    if (statuses != null) q = q.inFilter('status', statuses);
    final activeGoodsListOnly =
        ownerId == null &&
        campaignId == null &&
        statuses != null &&
        statuses.length == 1 &&
        statuses.first == CampaignStatus.active;
    final fetchLimit =
        (search != null && search.trim().isNotEmpty) ||
            urgentOnly ||
            activeGoodsListOnly
        ? 100
        : limit;
    final rows = await q.order('created_at', ascending: false).limit(fetchLimit);
    final qText = (search ?? '').trim().toLowerCase();
    final now = DateTime.now();
    final list = rows.map((r) {
      final m = Map<String, dynamic>.from(r);
      m['category_name'] = asSingle(r['categories'])?['name'];
      m['owner_name'] = asSingle(r['profiles'])?['full_name'] ?? 'Penggalang ITS';
      return Campaign.fromMap(m);
    }).where((c) {
      if (activeGoodsListOnly &&
          c.deadline != null &&
          !c.deadline!.isAfter(now)) {
        return false;
      }
      if (qText.isNotEmpty) {
        final matchTitle = c.title.toLowerCase().contains(qText);
        final matchCat = c.category.toLowerCase().contains(qText);
        if (!matchTitle && !matchCat) return false;
      }
      if (urgentOnly) {
        final soon = c.deadline != null && !c.deadline!.isAfter(now.add(const Duration(days: 7)));
        if (!c.isActive || (!c.isUrgent && !soon)) return false;
      }
      return true;
    }).toList();
    return list.length > limit ? list.sublist(0, limit) : list;
  }

  /// Mengambil kebutuhan barang utama (baris pertama) beserta progres diterima
  /// untuk kartu kampanye barang di Home & Donasi (S02.02).
  static Future<Map<String, GoodsNeed>> fetchPrimaryGoodsNeeds(
    List<String> campaignIds,
  ) async {
    final ids = campaignIds.toSet().toList();
    if (ids.isEmpty) return const {};

    final needRows = await _db
        .from('campaign_goods_needs')
        .select('id, campaign_id, item_name, target_quantity, unit, description, created_at')
        .inFilter('campaign_id', ids)
        .order('created_at');

    final firstByCampaign = <String, GoodsNeed>{};
    for (final row in needRows) {
      final cid = row['campaign_id'] as String?;
      if (cid == null || firstByCampaign.containsKey(cid)) continue;
      firstByCampaign[cid] = GoodsNeed.fromMap(row);
    }
    if (firstByCampaign.isEmpty) return const {};

    final totals = <String, int>{};
    try {
      final receivedRows = await _db
          .from('goods_donations')
          .select('need_id, quantity')
          .inFilter('campaign_id', ids)
          .eq('status', GoodsOfferStatus.received);
      for (final r in receivedRows) {
        final needId = r['need_id'] as String?;
        if (needId == null) continue;
        totals[needId] = (totals[needId] ?? 0) + asInt(r['quantity']);
      }
    } catch (_) {}

    return {
      for (final e in firstByCampaign.entries)
        e.key: e.value.withReceived(totals[e.value.id] ?? 0),
    };
  }

  static List<Campaign> _toCampaigns(dynamic rows) => (rows as List)
      .cast<Map<String, dynamic>>()
      .map(Campaign.fromMap)
      .toList();

  // ------------------------------------------------------------------ detail
  static Future<List<DonorEntry>> fetchDonors(
    String campaignId, {
    int limit = 50,
  }) async {
    final rows = await _db.rpc(
      'list_campaign_donors',
      params: {'p_campaign_id': campaignId, 'p_limit': limit},
    );
    return (rows as List)
        .cast<Map<String, dynamic>>()
        .map(DonorEntry.fromMap)
        .toList();
  }

  static Future<List<CampaignUpdate>> fetchUpdates(
    String campaignId, {
    bool onlyPublished = true,
  }) async {
    var query = _db
        .from('campaign_updates')
        .select('id, title, content, image_url, created_at')
        .eq('campaign_id', campaignId);
    if (onlyPublished) query = query.eq('is_published', true);
    final rows = await query.order('created_at', ascending: false);
    return rows.map(CampaignUpdate.fromMap).toList();
  }

  /// Menambah kabar terbaru (id null) atau mengubah kabar yang sudah ada
  /// (F09, operasi Create dan Update). RLS hanya mengizinkan pemilik kampanye.
  static Future<void> saveUpdate({
    required String campaignId,
    String? id,
    required String title,
    required String content,
  }) async {
    final values = {'title': title.trim(), 'content': content.trim()};
    final List<dynamic> rows = id == null
        ? await _db
              .from('campaign_updates')
              .insert({...values, 'campaign_id': campaignId})
              .select('id')
        : await _db
              .from('campaign_updates')
              .update(values)
              .eq('id', id)
              .select('id');
    if (rows.isEmpty) {
      throw const ItsbisaException(
        'Kabar tidak dapat disimpan. Pastikan ini kampanye milik Anda.',
      );
    }
  }

  /// Menghapus satu kabar terbaru milik pemilik kampanye (F09, operasi Delete).
  /// Hanya baris kabar yang dihapus; kampanye, donasi, dan laporan dana tetap.
  static Future<void> deleteUpdate(String id) async {
    final deleted = await _db
        .from('campaign_updates')
        .delete()
        .eq('id', id)
        .select('id');
    if (deleted.isEmpty) {
      throw const ItsbisaException(
        'Kabar tidak dapat dihapus. Pastikan ini kampanye milik Anda.',
      );
    }
  }

  static Future<List<FundReport>> fetchReports(String campaignId) async {
    final rows = await _db
        .from('fund_usage_reports')
        .select(
          'id, description, total_used, created_at, report_evidence(file_path)',
        )
        .eq('campaign_id', campaignId)
        .order('created_at', ascending: false);
    return rows.map((row) {
      final evidence = (row['report_evidence'] as List? ?? const [])
          .map(
            (e) => StorageService.publicUrl(
              Buckets.reportEvidence,
              e['file_path'] as String,
            ),
          )
          .toList();
      return FundReport(
        id: row['id'] as String?,
        description: (row['description'] ?? '') as String,
        totalUsed: asInt(row['total_used']),
        evidenceUrls: evidence,
        createdAt: asDate(row['created_at']),
      );
    }).toList();
  }

  static Future<FundReport?> fetchReport(String campaignId) async {
    final reports = await fetchReports(campaignId);
    return reports.isEmpty ? null : reports.first;
  }

  static Future<CampaignFundSummary?> fetchFundSummary(
    String campaignId, {
    Campaign? fallbackCampaign,
    List<FundReport>? fallbackReports,
  }) async {
    try {
      final res = await _db.rpc(
        'get_campaign_fund_summary',
        params: {'p_campaign_id': campaignId},
      );
      final row = asSingle(res);
      if (row != null) return CampaignFundSummary.fromMap(row);
    } catch (_) {
      // Fallback ke data lokal jika RPC belum tersedia di database.
    }
    if (fallbackCampaign == null || !fallbackCampaign.isMoney) return null;
    final reports = fallbackReports ?? const <FundReport>[];
    final totalReported = reports.fold<int>(0, (sum, r) => sum + r.totalUsed);
    final isDisbursed =
        fallbackCampaign.status == CampaignStatus.disbursed ||
        fallbackCampaign.status == CampaignStatus.reported ||
        reports.isNotEmpty;
    final disbursedAmount = isDisbursed ? fallbackCampaign.collectedAmount : 0;
    final remaining = calculateRemainingReportable(
      disbursedAmount: disbursedAmount,
      reports: reports,
    );
    return CampaignFundSummary(
      campaignId: fallbackCampaign.id,
      campaignStatus: fallbackCampaign.status,
      collectedAmount: fallbackCampaign.collectedAmount,
      disbursedAmount: disbursedAmount,
      totalReported: totalReported,
      remainingUnreported: remaining,
      reportCount: reports.length,
    );
  }

  static Future<CampaignReview?> fetchLatestReview(String campaignId) async {
    final row = await _db
        .from('campaign_reviews')
        .select('decision, reason, reviewed_at')
        .eq('campaign_id', campaignId)
        .order('reviewed_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return row == null ? null : CampaignReview.fromMap(row);
  }

  /// Rincian penerima & dokumen pengajuan untuk pemilik kampanye (Butir #8).
  static Future<CampaignSubmissionDetails> fetchSubmissionDetails(
    String campaignId,
  ) async {
    final (beneficiaryRow, docRows) = await (
      _db
          .from('campaign_beneficiaries')
          .select()
          .eq('campaign_id', campaignId)
          .maybeSingle(),
      _db
          .from('campaign_documents')
          .select('document_type, file_name, file_path')
          .eq('campaign_id', campaignId)
          .order('created_at'),
    ).wait;

    final beneficiary = beneficiaryRow == null
        ? null
        : CampaignBeneficiaryInfo.fromMap(beneficiaryRow);

    final documents = <CampaignDocumentItem>[];
    for (final r in docRows) {
      final path = r['file_path'] as String?;
      if (path == null || path.isEmpty) continue;
      documents.add(
        CampaignDocumentItem(
          type: (r['document_type'] ?? '') as String,
          fileName: (r['file_name'] ?? '') as String,
          filePath: path,
        ),
      );
    }

    return CampaignSubmissionDetails(
      beneficiary: beneficiary,
      documents: documents,
    );
  }

  // ------------------------------------------------------------------ profil & rekening
  static Future<PayoutInfo> fetchMyProfile() async {
    final row = await _db
        .from('profiles')
        .select(
          'full_name, payout_method, bank_name, account_number, account_holder, role',
        )
        .eq('id', _uid)
        .single();
    _publishMyName(row['full_name'] as String?);
    return PayoutInfo.fromMap(row);
  }

  /// Nama profil pengguna yang sedang login (`profiles.full_name`).
  /// Diperbarui setiap kali profil dibaca atau diubah, sehingga sapaan di
  /// Home langsung ikut berubah setelah nama diganti di halaman Profil.
  static final myProfileName = ValueNotifier<({String uid, String name})?>(
    null,
  );

  static void _publishMyName(String? fullName) {
    final uid = _db.auth.currentUser?.id;
    final name = fullName?.trim() ?? '';
    if (uid == null || name.isEmpty) return;
    myProfileName.value = (uid: uid, name: name);
  }

  /// Hanya membaca `full_name`, agar sapaan tidak gagal hanya karena kolom
  /// lain (rekening, role) tidak dapat dibaca.
  static Future<String?> fetchMyProfileName() async {
    final row = await _db
        .from('profiles')
        .select('full_name')
        .eq('id', _uid)
        .maybeSingle();
    final name = (row?['full_name'] as String?)?.trim() ?? '';
    if (name.isEmpty) return null;
    _publishMyName(name);
    return name;
  }

  static Future<void> updateProfileName(String fullName) async {
    await _db
        .from('profiles')
        .update({'full_name': fullName.trim()})
        .eq('id', _uid)
        .select('id')
        .single();
    _publishMyName(fullName);
  }

  static Future<void> updatePayout({
    required String fullName,
    required String payoutMethod,
    required String bankName,
    required String accountNumber,
    required String accountHolder,
  }) async {
    await _db
        .from('profiles')
        .update({
          'full_name': fullName.trim(),
          'payout_method': payoutMethod,
          'bank_name': bankName.trim(),
          'account_number': accountNumber.trim(),
          'account_holder': accountHolder.trim(),
        })
        .eq('id', _uid);
    _publishMyName(fullName);
  }

  // ------------------------------------------------------------------ pengajuan (F05)
  /// Urutan sesuai aturan database:
  /// sampul -> draf kampanye -> data penerima -> dokumen -> submit_campaign.
  /// Jika salah satu langkah gagal, draf dihapus supaya tidak menggantung.
  static Future<String> submitCampaign(CampaignDraft d) async {
    final uid = _uid;
    final uploaded = <({String bucket, String path})>[];
    String? campaignId;
    var submitStarted = false;

    if (d.documents.isEmpty || (!d.isSelf && d.consent == null)) {
      throw const ItsbisaException('Lengkapi dokumen dan persetujuan penerima');
    }
    if (d.isGoods) {
      if (d.goodsNeeds.isEmpty) {
        throw const ItsbisaException('Tambahkan minimal satu kebutuhan barang');
      }
    } else if (!(await fetchMyProfile()).isComplete) {
      // Rekening hanya wajib untuk kampanye dana (sama dengan submit_campaign).
      throw const ItsbisaException('Lengkapi rekening terlebih dahulu');
    }
    final previous = await fetchCampaign(d.id);
    if (previous != null) {
      if (previous.status != CampaignStatus.draft) {
        markCampaignSubmitted(d.campaignType);
        await _deleteFormDraftBestEffort(d.campaignType);
        return previous.id;
      }
      throw const ItsbisaException(
        'Draf tersimpan. Batalkan draf di Kampanye Saya sebelum mengajukan ulang.',
      );
    }
    try {
      String? coverUrl;
      if (d.cover != null) {
        final path = await StorageService.upload(Buckets.covers, uid, d.cover!);
        uploaded.add((bucket: Buckets.covers, path: path));
        coverUrl = StorageService.publicUrl(Buckets.covers, path);
      }

      final campaign = await _db
          .from('campaigns')
          .insert({
            'id': d.id,
            'campaign_type': d.campaignType,
            'category_id': d.categoryId,
            'title': d.title.trim(),
            'story': d.story.trim(),
            'cover_image_url': coverUrl,
            // Constraint: kampanye barang wajib target_amount NULL.
            'target_amount': d.isGoods ? null : d.targetAmount,
            'deadline': d.deadline.toUtc().toIso8601String(),
          })
          .select('id')
          .single();
      campaignId = campaign['id'] as String;

      await _db.from('campaign_beneficiaries').insert({
        'campaign_id': campaignId,
        'recipient_type': d.recipientType.trim(),
        'recipient_name': d.recipientName.trim(),
        'identity_number': _blankToNull(d.identityNumber),
        'contact_phone': _blankToNull(d.contactPhone),
        'is_self': d.isSelf,
      });

      // Kebutuhan barang hanya bisa disimpan selama kampanye masih draf (RLS needs_insert).
      if (d.isGoods) {
        await _db.from('campaign_goods_needs').insert([
          for (final n in d.goodsNeeds)
            {
              'campaign_id': campaignId,
              'item_name': n.itemName.trim(),
              'target_quantity': n.targetQuantity,
              'unit': n.unit.trim(),
              'description': _blankToNull(n.description),
            },
        ]);
      }

      final docs = [
        ...d.documents,
        if (!d.isSelf && d.consent != null) (type: 'consent', file: d.consent!),
      ];
      for (final doc in docs) {
        final path = await StorageService.upload(
          Buckets.documents,
          '$uid/$campaignId',
          doc.file,
        );
        uploaded.add((bucket: Buckets.documents, path: path));
        await _db.from('campaign_documents').insert({
          'campaign_id': campaignId,
          'document_type': doc.type,
          'file_path': path,
          'file_name': doc.file.name,
        });
      }

      submitStarted = true;
      await _db.rpc('submit_campaign', params: {'p_campaign_id': campaignId});
      // Pengajuan terkirim: tandai terlebih dahulu lalu hapus draf isian agar tidak tersimpan ulang.
      markCampaignSubmitted(d.campaignType);
      await _deleteFormDraftBestEffort(d.campaignType);
      return campaignId;
    } catch (_) {
      // A lost response may mean the server committed successfully. Keep files
      // until the state is known; never destroy a submitted campaign's evidence.
      if (submitStarted) {
        final serverStatus = await _verifySubmittedOnServer(d.id);
        if (serverStatus != null && serverStatus != CampaignStatus.draft) {
          markCampaignSubmitted(d.campaignType);
          await _deleteFormDraftBestEffort(d.campaignType);
          return d.id;
        }
        rethrow;
      }
      // Insert itself may have committed before its response was lost.
      campaignId ??= d.id;
      try {
        final existingStatus = await _fetchRawCampaignStatus(campaignId);
        if (existingStatus != null && existingStatus != CampaignStatus.draft) {
          markCampaignSubmitted(d.campaignType);
          await _deleteFormDraftBestEffort(d.campaignType);
          return campaignId;
        }
      } catch (_) {}
      // Delete only drafts, and verify deletion before removing their objects.
      try {
        await _db
            .from('campaigns')
            .delete()
            .eq('id', campaignId)
            .eq('status', CampaignStatus.draft);
        if (await fetchCampaign(campaignId) != null) rethrow;
      } catch (_) {
        rethrow;
      }
      for (final f in uploaded) {
        try {
          await StorageService.remove(f.bucket, [f.path]);
        } catch (_) {}
      }
      rethrow;
    }
  }

  // ------------------------------------------------------------------ draf isian form
  /// Draf isian form milik pengguna (satu per jenis kampanye).
  static Future<List<CampaignFormDraft>> fetchFormDrafts() async {
    final rows = await _db
        .from('campaign_drafts')
        .select('campaign_type, payload, updated_at')
        .eq('owner_id', _uid)
        .order('updated_at', ascending: false);
    return rows.map(CampaignFormDraft.fromMap).toList();
  }

  static Future<CampaignFormDraft?> fetchFormDraft(String type) async {
    final row = await _db
        .from('campaign_drafts')
        .select('campaign_type, payload, updated_at')
        .eq('owner_id', _uid)
        .eq('campaign_type', type)
        .maybeSingle();
    return row == null ? null : CampaignFormDraft.fromMap(row);
  }

  static Future<void> saveFormDraft(
    String type,
    Map<String, dynamic> payload, {
    DateTime? formStartedAt,
  }) async {
    if (formStartedAt != null &&
        !shouldSaveDraft(type: type, formStartedAt: formStartedAt)) {
      return;
    }
    await _db.from('campaign_drafts').upsert({
      'owner_id': _uid,
      'campaign_type': type,
      'payload': payload,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'owner_id,campaign_type');
  }

  static Future<void> deleteFormDraft(String type) async {
    await _db
        .from('campaign_drafts')
        .delete()
        .eq('owner_id', _uid)
        .eq('campaign_type', type);
  }

  static Future<void> cancelDraft(String id) async {
    final c = await fetchCampaign(id);
    if (c == null || c.ownerId != _uid || c.status != CampaignStatus.draft) {
      throw const ItsbisaException(
        'Hanya draf milik Anda yang dapat dibatalkan',
      );
    }
    final docs = await _db
        .from('campaign_documents')
        .select('file_path')
        .eq('campaign_id', id);
    await _db
        .from('campaigns')
        .delete()
        .eq('id', id)
        .eq('status', CampaignStatus.draft);
    if (await fetchCampaign(id) != null) {
      throw const ItsbisaException('Draf belum dibatalkan');
    }
    await StorageService.remove(
      Buckets.documents,
      docs.map((d) => d['file_path'] as String).toList(),
    );
    final url = c.coverImageUrl;
    final prefix = StorageService.publicUrl(Buckets.covers, '');
    if (url != null && url.startsWith(prefix)) {
      await StorageService.remove(Buckets.covers, [
        url.substring(prefix.length),
      ]);
    }
  }

  // ------------------------------------------------------------------ pencairan (F11)
  static Future<Disbursement?> fetchDisbursement(String campaignId) async {
    final row = await _db
        .from('disbursements')
        .select()
        .eq('campaign_id', campaignId)
        .maybeSingle();
    return row == null ? null : Disbursement.fromMap(row);
  }

  static Future<void> requestDisbursement(String campaignId) async {
    await DonationService.syncStatus(campaignId: campaignId);
    await _db.rpc(
      'request_disbursement',
      params: {'p_campaign_id': campaignId},
    );
  }

  /// Signed URL bukti transfer pencairan di bucket privat (Butir #10).
  static Future<String> fetchDisbursementProofUrl(String path) =>
      StorageService.signedUrl(Buckets.transferProofs, path);

  // ------------------------------------------------------------------ laporan (F12)
  static Future<void> submitReport({
    required String campaignId,
    required String description,
    required int totalUsed,
    required List<PickedFile> evidence,
  }) async {
    if (evidence.isEmpty || evidence.length > 6) {
      throw const ItsbisaException('Tambahkan minimal satu bukti');
    }
    final uid = _uid;
    final paths = <String>[];
    try {
      for (final file in evidence) {
        paths.add(
          await StorageService.upload(
            Buckets.reportEvidence,
            '$uid/$campaignId',
            file,
          ),
        );
      }
      await _db.rpc(
        'submit_fund_report',
        params: {
          'p_campaign_id': campaignId,
          'p_description': description.trim(),
          'p_total_used': totalUsed,
          'p_evidence_paths': paths,
        },
      );
    } catch (_) {
      try {
        await StorageService.remove(Buckets.reportEvidence, paths);
      } catch (_) {}
      rethrow;
    }
  }

  static String? _blankToNull(String? v) =>
      (v == null || v.trim().isEmpty) ? null : v.trim();
}
