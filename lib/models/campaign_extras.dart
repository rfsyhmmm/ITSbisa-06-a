import 'package:itsbisa/utils/parse.dart';

/// Kategori bantuan (tabel `categories`).
class CampaignCategory {
  const CampaignCategory({
    required this.id,
    required this.name,
    required this.slug,
  });

  final String id;
  final String name;
  final String slug;

  factory CampaignCategory.fromMap(Map<String, dynamic> m) => CampaignCategory(
    id: m['id'] as String,
    name: m['name'] as String,
    slug: (m['slug'] ?? '') as String,
  );
}

/// Satu baris daftar donatur (RPC `list_campaign_donors`).
class DonorEntry {
  const DonorEntry({
    required this.name,
    required this.amount,
    this.message,
    this.paidAt,
  });

  final String name;
  final int amount;
  final String? message;
  final DateTime? paidAt;

  factory DonorEntry.fromMap(Map<String, dynamic> m) => DonorEntry(
    name: (m['donor_name'] ?? 'Donatur') as String,
    amount: asInt(m['amount']),
    message: m['message'] as String?,
    paidAt: asDate(m['paid_at']),
  );
}

/// Kabar terbaru kampanye (tabel `campaign_updates`).
class CampaignUpdate {
  const CampaignUpdate({
    required this.id,
    required this.title,
    required this.content,
    this.imageUrl,
    this.createdAt,
  });

  final String id;
  final String title;
  final String content;
  final String? imageUrl;
  final DateTime? createdAt;

  factory CampaignUpdate.fromMap(Map<String, dynamic> m) => CampaignUpdate(
    id: m['id'] as String,
    title: m['title'] as String,
    content: m['content'] as String,
    imageUrl: m['image_url'] as String?,
    createdAt: asDate(m['created_at']),
  );
}

/// Laporan penggunaan dana (tabel `fund_usage_reports` + `report_evidence`).
class FundReport {
  const FundReport({
    this.id,
    required this.description,
    required this.totalUsed,
    required this.evidenceUrls,
    this.createdAt,
  });

  final String? id;
  final String description;
  final int totalUsed;
  final List<String> evidenceUrls;
  final DateTime? createdAt;
}

/// Ringkasan alokasi & pelaporan dana kampanye (RPC `get_campaign_fund_summary`).
class CampaignFundSummary {
  const CampaignFundSummary({
    required this.campaignId,
    required this.campaignStatus,
    required this.collectedAmount,
    required this.disbursedAmount,
    this.disbursedAt,
    required this.totalReported,
    required this.remainingUnreported,
    required this.reportCount,
  });

  final String campaignId;
  final String campaignStatus;
  final int collectedAmount;
  final int disbursedAmount;
  final DateTime? disbursedAt;
  final int totalReported;
  final int remainingUnreported;
  final int reportCount;

  bool get isDisbursed =>
      disbursedAmount > 0 ||
      campaignStatus == 'disbursed' ||
      campaignStatus == 'reported';

  bool get hasRemainingToReport =>
      disbursedAmount > 0 && remainingUnreported > 0;

  bool get isFullyReported =>
      disbursedAmount > 0 && remainingUnreported <= 0 && reportCount > 0;

  factory CampaignFundSummary.fromMap(Map<String, dynamic> m) =>
      CampaignFundSummary(
        campaignId: (m['campaign_id'] ?? '') as String,
        campaignStatus: (m['campaign_status'] ?? '') as String,
        collectedAmount: asInt(m['collected_amount']),
        disbursedAmount: asInt(m['disbursed_amount']),
        disbursedAt: asDate(m['disbursed_at']),
        totalReported: asInt(m['total_reported']),
        remainingUnreported: asInt(m['remaining_unreported']),
        reportCount: asInt(m['report_count']),
      );
}

/// Menghitung sisa dana pencairan yang belum dilaporkan dari daftar laporan.
int calculateRemainingReportable({
  required int disbursedAmount,
  required List<FundReport> reports,
}) {
  if (disbursedAmount <= 0) return 0;
  final totalReported = reports.fold<int>(0, (sum, r) => sum + r.totalUsed);
  return (disbursedAmount - totalReported).clamp(0, disbursedAmount);
}

/// Status pencairan (tabel `disbursements`).
class Disbursement {
  const Disbursement({
    required this.id,
    required this.campaignId,
    required this.amount,
    required this.status,
    required this.bankName,
    required this.accountNumber,
    required this.accountHolder,
    this.adminNote,
    this.transferProofPath,
    this.requestedAt,
    this.processedAt,
    this.campaignTitle,
    this.campaignCollected,
  });

  final String id;
  final String campaignId;
  final int amount;
  final String status; // requested, needs_revision, paid
  final String bankName;
  final String accountNumber;
  final String accountHolder;
  final String? adminNote;
  final String? transferProofPath;
  final DateTime? requestedAt;
  final DateTime? processedAt;
  final String? campaignTitle;
  final int? campaignCollected; // dana berhasil (untuk admin)

  String get statusLabel => switch (status) {
    'requested' => 'Menunggu diproses admin',
    'needs_revision' => 'Perlu diperbaiki',
    'paid' => 'Sudah ditransfer',
    _ => status,
  };

  factory Disbursement.fromMap(Map<String, dynamic> m) => Disbursement(
    id: m['id'] as String,
    campaignId: m['campaign_id'] as String,
    amount: asInt(m['amount']),
    status: m['status'] as String,
    bankName: (m['bank_name'] ?? '') as String,
    accountNumber: (m['account_number'] ?? '') as String,
    accountHolder: (m['account_holder'] ?? '') as String,
    adminNote: m['admin_note'] as String?,
    transferProofPath: m['transfer_proof_url'] as String?,
    requestedAt: asDate(m['requested_at']),
    processedAt: asDate(m['processed_at']),
    campaignTitle: asSingle(m['campaigns'])?['title'] as String?,
    campaignCollected: asSingle(m['campaigns']) == null
        ? null
        : asInt(asSingle(m['campaigns'])!['collected_amount']),
  );
}

/// Hasil verifikasi admin terakhir (tabel `campaign_reviews`).
class CampaignReview {
  const CampaignReview({required this.decision, this.reason, this.reviewedAt});

  final String decision; // approved / rejected
  final String? reason;
  final DateTime? reviewedAt;

  factory CampaignReview.fromMap(Map<String, dynamic> m) => CampaignReview(
    decision: m['decision'] as String,
    reason: m['reason'] as String?,
    reviewedAt: asDate(m['reviewed_at']),
  );
}

/// Data rekening penggalang (kolom payout di `profiles`).
class PayoutInfo {
  const PayoutInfo({
    this.fullName,
    this.payoutMethod,
    this.bankName,
    this.accountNumber,
    this.accountHolder,
    this.role = 'user',
  });

  final String? fullName;
  final String? payoutMethod; // bank / ewallet
  final String? bankName;
  final String? accountNumber;
  final String? accountHolder;
  final String role;

  bool get isComplete =>
      payoutMethod != null &&
      (bankName ?? '').trim().isNotEmpty &&
      (accountNumber ?? '').trim().isNotEmpty &&
      (accountHolder ?? '').trim().isNotEmpty;

  bool get isAdmin => role == 'admin';

  factory PayoutInfo.fromMap(Map<String, dynamic> m) => PayoutInfo(
    fullName: m['full_name'] as String?,
    payoutMethod: m['payout_method'] as String?,
    bankName: m['bank_name'] as String?,
    accountNumber: m['account_number'] as String?,
    accountHolder: m['account_holder'] as String?,
    role: (m['role'] ?? 'user') as String,
  );
}

/// Draf isian form pengajuan yang tersimpan otomatis (tabel `campaign_drafts`).
class CampaignFormDraft {
  const CampaignFormDraft({
    required this.type,
    required this.payload,
    this.updatedAt,
  });

  final String type; // 'money' | 'goods'
  final Map<String, dynamic> payload;
  final DateTime? updatedAt;

  bool get isGoods => type == 'goods';

  String get title {
    final t = (payload['title'] as String?)?.trim() ?? '';
    return t.isEmpty ? 'Draf tanpa judul' : t;
  }

  factory CampaignFormDraft.fromMap(Map<String, dynamic> m) =>
      CampaignFormDraft(
        type: m['campaign_type'] as String,
        payload: Map<String, dynamic>.from((m['payload'] as Map?) ?? const {}),
        updatedAt: asDate(m['updated_at']),
      );
}

/// Data penerima bantuan untuk tampilan rincian pengajuan (owner/admin, Butir #8).
class CampaignBeneficiaryInfo {
  const CampaignBeneficiaryInfo({
    required this.recipientType,
    required this.recipientName,
    required this.isSelf,
    this.identityNumber,
    this.contactPhone,
  });

  final String recipientType;
  final String recipientName;
  final bool isSelf;
  final String? identityNumber;
  final String? contactPhone;

  factory CampaignBeneficiaryInfo.fromMap(Map<String, dynamic> m) =>
      CampaignBeneficiaryInfo(
        recipientType: (m['recipient_type'] ?? '') as String,
        recipientName: (m['recipient_name'] ?? '') as String,
        isSelf: (m['is_self'] ?? false) as bool,
        identityNumber: m['identity_number'] as String?,
        contactPhone: m['contact_phone'] as String?,
      );
}

/// Dokumen pengajuan yang dapat dilihat pemilik kampanye / admin via JWT download.
class CampaignDocumentItem {
  const CampaignDocumentItem({
    required this.type,
    required this.fileName,
    this.filePath = '',
    this.url = '',
  });

  final String type;
  final String fileName;
  final String filePath;
  final String url;

  bool get isPdf => fileName.toLowerCase().endsWith('.pdf');
  String get label => type == 'consent'
      ? 'Surat persetujuan penerima'
      : 'Dokumen pendukung';
}

/// Rincian pengajuan kampanye pada status pending_review (Butir #8).
class CampaignSubmissionDetails {
  const CampaignSubmissionDetails({
    this.beneficiary,
    this.documents = const [],
  });

  final CampaignBeneficiaryInfo? beneficiary;
  final List<CampaignDocumentItem> documents;

  bool get isEmpty => beneficiary == null && documents.isEmpty;
}
