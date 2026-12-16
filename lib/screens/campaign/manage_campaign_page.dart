import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/campaign_extras.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/services/campaign_service.dart';
import 'package:itsbisa/services/donation_service.dart';
import 'package:itsbisa/services/storage_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/private_file_viewer.dart';
import 'package:itsbisa/widgets/refresh_visible_page.dart';

/// Figma S03.09 "Kelola Kampanye" + S07.04 "Kampanye Selesai" (owner hub).
/// Menunjukkan posisi kampanye di Proses A dan langkah berikutnya.
/// Tidak ada tombol tutup manual: kampanye ditutup otomatis (target/tenggat).
class ManageCampaignPage extends StatefulWidget {
  const ManageCampaignPage({super.key, required this.campaign});

  final Campaign campaign;

  @override
  State<ManageCampaignPage> createState() => _ManageCampaignPageState();
}

class _ManageData {
  const _ManageData(
    this.campaign,
    this.review,
    this.disbursement,
    this.reports,
    this.updates,
    this.submissionDetails,
  );

  final Campaign campaign;
  final CampaignReview? review;
  final Disbursement? disbursement;
  final List<FundReport> reports;
  final List<CampaignUpdate> updates;
  final CampaignSubmissionDetails? submissionDetails;
}

class _ManageCampaignPageState extends State<ManageCampaignPage>
    with RefreshVisiblePage<ManageCampaignPage> {
  @override
  List<String> get refreshTables => const [
    'campaigns',
    'campaign_beneficiaries',
    'campaign_documents',
    'campaign_reviews',
    'disbursements',
    'fund_usage_reports',
    'campaign_updates',
  ];

  @override
  Future<void> refreshVisibleData() => _refresh();

  late Future<_ManageData> _future = _load();

  Future<CampaignSubmissionDetails?> _loadSubmissionDetails(
    String id,
    String status,
  ) async {
    if (status != CampaignStatus.pendingReview) return null;
    try {
      return await CampaignService.fetchSubmissionDetails(id);
    } catch (_) {
      return null;
    }
  }

  Future<_ManageData> _load() async {
    final id = widget.campaign.id;
    var c = await CampaignService.fetchCampaign(id) ?? widget.campaign;
    // Kampanye dana yang sudah selesai: pembayaran tertunda dibatalkan
    // otomatis agar tidak bisa dibayar lagi dan tidak menghalangi pencairan.
    if (c.isMoney && c.status == CampaignStatus.completed) {
      final res = await DonationService.autoCancelPendingForClosedCampaign(id);
      if (res != null && res.settled > 0) {
        c = await CampaignService.fetchCampaign(id) ?? c;
      }
    }
    final r = await Future.wait<Object?>([
      CampaignService.fetchLatestReview(id),
      CampaignService.fetchDisbursement(id),
      CampaignService.fetchReports(id),
      CampaignService.fetchUpdates(id, onlyPublished: false),
      _loadSubmissionDetails(id, c.status),
    ]);
    return _ManageData(
      c,
      r[0] as CampaignReview?,
      r[1] as Disbursement?,
      r[2] as List<FundReport>,
      r[3] as List<CampaignUpdate>,
      r[4] as CampaignSubmissionDetails?,
    );
  }

  Future<void> _refresh() async {
    setState(() => _future = _load());
    await _future;
  }

  Future<void> _go(String route, [Object? args]) async {
    await Navigator.pushNamed(context, route, arguments: args);
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_ManageData>(
      future: _future,
      builder: (context, snap) {
        final data = snap.data;
        if (data == null) {
          return ItsPage(
            title: 'Kelola Kampanye',
            children: [
              if (snap.hasError)
                ErrorRetry(error: snap.error!, onRetry: _refresh)
              else
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          );
        }
        final c = data.campaign;
        final closed = const [
          CampaignStatus.completed,
          CampaignStatus.disbursed,
          CampaignStatus.reported,
        ].contains(c.status);
        return ItsPage(
          title: closed ? 'Kampanye Selesai' : 'Kelola Kampanye',
          onRefresh: _refresh,
          children: [
            InfoCard(
              overline: joinLabel([
                'Dana',
                c.statusLabel,
                if (closed) _closeReason(c),
              ]),
              overlineColor: c.status == CampaignStatus.rejected
                  ? AppColors.danger
                  : AppColors.primary,
              title: c.title,
              children: [
                if (c.status == CampaignStatus.pendingReview ||
                    c.status == CampaignStatus.rejected)
                  CardText(
                    'Target ${formatRupiah(c.targetAmount)} · Tenggat ${formatDate(c.deadline)}',
                  )
                else ...[
                  CardText(
                    '${formatRupiah(c.collectedAmount)} dari target ${formatRupiah(c.targetAmount)}',
                  ),
                  CardText('${c.donorCount} donatur'),
                  if (c.isActive) CardText('Sisa ${c.daysLeft} hari'),
                  if (closed)
                    const CardText(
                      'Bantuan baru tidak lagi diterima.',
                      muted: true,
                    ),
                ],
              ],
            ),
            ..._stepCards(data),
            if (_showUpdates(c)) _updatesCard(c, data.updates),
            InfoCard(
              title: 'Informasi kampanye',
              children: [
                CardButton(
                  label: 'Lihat Halaman Publik',
                  onPressed: () => _go(AppRoutes.campaignDetail, c),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  bool _showUpdates(Campaign c) => const [
    CampaignStatus.active,
    CampaignStatus.completed,
    CampaignStatus.disbursed,
    CampaignStatus.reported,
  ].contains(c.status);

  Widget _updatesCard(Campaign c, List<CampaignUpdate> updates) {
    return InfoCard(
      title: 'Kabar terbaru',
      children: [
        if (updates.isEmpty)
          const CardText('Belum ada kabar terbaru.', muted: true)
        else
          for (final u in updates)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(u.title),
              subtitle: Text(formatDate(u.createdAt)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Ubah kabar',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => _editUpdate(c, u),
                  ),
                  IconButton(
                    tooltip: 'Hapus kabar',
                    icon: const Icon(
                      Icons.delete_outline,
                      color: AppColors.danger,
                    ),
                    onPressed: () => _confirmDeleteUpdate(u),
                  ),
                ],
              ),
            ),
        CardButton(
          label: 'Tambah Kabar Terbaru',
          onPressed: () => _editUpdate(c, null),
        ),
      ],
    );
  }

  /// Form tambah/ubah kabar terbaru. [u] null berarti kabar baru.
  Future<void> _editUpdate(Campaign c, CampaignUpdate? u) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _UpdateDialog(campaignId: c.id, update: u),
    );
    if (saved != true || !mounted) return;
    showSnack(
      context,
      u == null ? 'Kabar terbaru ditambahkan' : 'Kabar terbaru diperbarui',
    );
    _refresh();
  }

  Future<void> _confirmDeleteUpdate(CampaignUpdate u) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus kabar terbaru?'),
        content: Text(
          'Kabar "${u.title}" akan dihapus dari halaman kampanye. '
          'Data kampanye, donasi, dan laporan dana tidak ikut terhapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Kembali'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await CampaignService.deleteUpdate(u.id);
      if (!mounted) return;
      showSnack(context, 'Kabar terbaru dihapus');
      _refresh();
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    }
  }

  String _closeReason(Campaign c) => c.collectedAmount >= c.targetAmount
      ? 'Target tercapai'
      : 'Tenggat berakhir';

  Future<void> _openDocument(CampaignDocumentItem doc) =>
      PrivateFileViewer.show(
        context,
        bucket: Buckets.documents,
        filePath: doc.filePath,
        fileName: doc.fileName,
        title: doc.label,
      );

  Widget _submissionDetailsCard(CampaignSubmissionDetails details) {
    final b = details.beneficiary;
    return InfoCard(
      title: 'Rincian pengajuan',
      children: [
        if (b != null) ...[
          CardText(
            'Penerima: ${b.recipientName} (${b.isSelf ? 'diri sendiri' : b.recipientType})',
          ),
          if ((b.identityNumber ?? '').trim().isNotEmpty)
            CardText('Identitas: ${b.identityNumber}'),
          if ((b.contactPhone ?? '').trim().isNotEmpty)
            CardText('Kontak: ${b.contactPhone}'),
        ],
        if (details.documents.isNotEmpty) ...[
          if (b != null) const SizedBox(height: 8),
          const CardText('Dokumen yang diunggah', bold: true),
          for (final doc in details.documents)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                doc.isPdf
                    ? Icons.picture_as_pdf_outlined
                    : Icons.image_outlined,
                color: AppColors.primary,
              ),
              title: Text(doc.label),
              subtitle: Text(
                doc.fileName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: TextButton(
                onPressed: () => _openDocument(doc),
                child: const Text('Lihat'),
              ),
              onTap: () => _openDocument(doc),
            ),
        ],
      ],
    );
  }

  /// Kartu langkah berikutnya sesuai status (Proses A).
  List<Widget> _stepCards(_ManageData data) {
    final c = data.campaign;
    final d = data.disbursement;
    switch (c.status) {
      case CampaignStatus.pendingReview:
        final details = data.submissionDetails;
        return [
          const InfoCard(
            title: 'Menunggu verifikasi admin',
            titleColor: AppColors.navy,
            children: [
              CardText(
                'Admin memeriksa data dan dokumen Anda. Kampanye baru dapat menerima '
                'bantuan setelah disetujui.',
              ),
            ],
          ),
          if (details != null && !details.isEmpty)
            _submissionDetailsCard(details),
        ];
      case CampaignStatus.rejected:
        return [
          InfoCard(
            title: 'Pengajuan ditolak',
            titleColor: AppColors.danger,
            children: [
              CardText('Alasan: ${data.review?.reason ?? '-'}'),
              const CardText(
                'Perbaiki data lalu ajukan kampanye baru.',
                muted: true,
              ),
              CardButton(
                label: 'Ajukan Kampanye Baru',
                onPressed: () => _go(AppRoutes.createCampaign),
              ),
            ],
          ),
        ];
      case CampaignStatus.active:
        return const [
          InfoCard(
            title: 'Setelah kampanye selesai',
            children: [
              CardText(
                'Kampanye ditutup otomatis saat target tercapai atau tenggat berakhir. '
                'Setelah itu ajukan pencairan dana dan unggah laporan.',
              ),
            ],
          ),
        ];
      case CampaignStatus.completed:
        return [
          InfoCard(
            title: 'Tahap berikutnya',
            children: [
              if (d == null) ...[
                const CardText(
                  'Ajukan pencairan dana ke rekening Anda, lalu unggah laporan penggunaan dana.',
                ),
                CardButton(
                  label: 'Ajukan Pencairan',
                  onPressed: () => _go(AppRoutes.disbursement, c),
                ),
              ] else ...[
                CardText(
                  'Pencairan ${formatRupiah(d.amount)}: ${d.statusLabel}.',
                ),
                CardButton(
                  label: 'Lihat Status Pencairan',
                  onPressed: () => _go(AppRoutes.disbursement, c),
                ),
              ],
            ],
          ),
        ];
      case CampaignStatus.disbursed:
        return [
          InfoCard(
            title: 'Dana sudah dicairkan',
            children: [
              const CardText(
                'Unggah laporan penggunaan dana beserta bukti, seperti foto nota.',
              ),
              CardButton(
                label: 'Buat Laporan',
                onPressed: () => _go(AppRoutes.fundReport, c),
              ),
            ],
          ),
        ];
      case CampaignStatus.reported:
        final disbursedAmount = d?.amount ?? c.collectedAmount;
        final totalReported = data.reports.fold<int>(
          0,
          (s, r) => s + r.totalUsed,
        );
        final remaining = calculateRemainingReportable(
          disbursedAmount: disbursedAmount,
          reports: data.reports,
        );
        return [
          InfoCard(
            title: 'Laporan dipublikasikan',
            children: [
              CardText('Total dana dicairkan: ${formatRupiah(disbursedAmount)}'),
              CardText('Total dana dilaporkan: ${formatRupiah(totalReported)}'),
              CardText(
                'Sisa dana belum dilaporkan: ${formatRupiah(remaining)}',
                bold: true,
                color: remaining > 0 ? AppColors.primary : AppColors.success,
              ),
              if (data.reports.isNotEmpty) ...[
                const SizedBox(height: 8),
                for (final report in data.reports)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      border: Border.all(color: AppColors.border),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              formatDate(report.createdAt),
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            Text(
                              formatRupiah(report.totalUsed),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.navy,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          report.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              if (remaining > 0)
                CardButton(
                  label: 'Tambah Laporan Sisa Dana',
                  onPressed: () => _go(AppRoutes.fundReport, c),
                )
              else
                const CardText(
                  'Seluruh dana pencairan telah dilaporkan.',
                  color: AppColors.success,
                  bold: true,
                ),
              const SizedBox(height: 4),
              const CardText(
                'Donatur dapat membaca laporan melalui halaman kampanye.',
                muted: true,
              ),
            ],
          ),
        ];
      case CampaignStatus.draft:
        return [
          InfoCard(
            title: 'Draf belum terkirim',
            children: [
              const CardText('Batalkan draf ini untuk mengisi pengajuan baru.'),
              CardButton(
                label: 'Batalkan Draf',
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Batalkan draf?'),
                      content: const Text(
                        'Data draf dan dokumen akan dihapus.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Kembali'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Batalkan Draf'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed != true || !mounted) return;
                  try {
                    await CampaignService.cancelDraft(c.id);
                    if (mounted) Navigator.pop(context, true);
                  } catch (e) {
                    if (mounted) showSnack(context, friendlyError(e));
                  }
                },
              ),
            ],
          ),
        ];
      default:
        return const [];
    }
  }
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.campaignId, this.update});

  final String campaignId;
  final CampaignUpdate? update;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.update?.title);
  late final _content = TextEditingController(text: widget.update?.content);
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null;

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await CampaignService.saveUpdate(
        campaignId: widget.campaignId,
        id: widget.update?.id,
        title: _title.text,
        content: _content.text,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showSnack(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.update == null ? 'Tambah kabar terbaru' : 'Ubah kabar terbaru',
      ),
      content: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _title,
                maxLength: 150,
                decoration: const InputDecoration(labelText: 'Judul'),
                validator: _required,
              ),
              TextFormField(
                controller: _content,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(labelText: 'Isi kabar'),
                validator: _required,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        TextButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Menyimpan…' : 'Simpan'),
        ),
      ],
    );
  }
}
