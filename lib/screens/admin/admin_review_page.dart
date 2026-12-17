import 'package:itsbisa/widgets/refresh_visible_page.dart';
import 'package:itsbisa/services/campaign_service.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/screens/barang/goods_owner_pages.dart';
import 'package:itsbisa/services/admin_service.dart';
import 'package:itsbisa/services/storage_service.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/private_file_viewer.dart';

/// Figma S04.03 "Tinjau Kampanye" + S04.04 pratinjau dokumen privat (F06).
class AdminReviewPage extends StatefulWidget {
  const AdminReviewPage({super.key, required this.campaign});

  final Campaign campaign;

  @override
  State<AdminReviewPage> createState() => _AdminReviewPageState();
}

class _AdminReviewPageState extends State<AdminReviewPage>
    with RefreshVisiblePage<AdminReviewPage> {
  @override
  List<String> get refreshTables => const [
    'campaigns',
    'campaign_beneficiaries',
    'campaign_documents',
    'campaign_goods_needs',
    'campaign_reviews',
  ];

  @override
  Future<void> refreshVisibleData() async {
    setState(() {
      _future = _load();
    });
    await _future;
  }

  late Future<(Beneficiary?, List<CampaignDocument>, Campaign?)> _future =
      _load();

  Future<(Beneficiary?, List<CampaignDocument>, Campaign?)> _load() => (
    AdminService.fetchBeneficiary(widget.campaign.id),
    AdminService.fetchDocuments(widget.campaign.id),
    CampaignService.fetchCampaign(widget.campaign.id),
  ).wait;

  Future<void> _decide(bool approve, Campaign campaign) async {
    final done = await Navigator.pushNamed(
      context,
      AppRoutes.adminDecision,
      arguments: DecisionArgs(campaign: campaign, approve: approve),
    );
    if (done == true && mounted) Navigator.pop(context, true);
  }

  void _showDocuments(List<CampaignDocument> docs) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Dokumen privat',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),
            for (final d in docs)
              ListTile(
                leading: Icon(
                  d.fileName.toLowerCase().endsWith('.pdf')
                      ? Icons.picture_as_pdf_outlined
                      : Icons.image_outlined,
                  color: AppColors.primary,
                ),
                title: Text(
                  d.type == 'consent'
                      ? 'Surat persetujuan penerima'
                      : 'Dokumen pendukung',
                ),
                subtitle: Text(
                  d.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Icon(
                  d.fileName.toLowerCase().endsWith('.pdf')
                      ? Icons.open_in_new
                      : Icons.visibility_outlined,
                ),
                // Diunduh langsung via JWT (tanpa signed URL permanen).
                onTap: () => PrivateFileViewer.show(
                  context,
                  bucket: Buckets.documents,
                  filePath: d.filePath,
                  fileName: d.fileName,
                  title: d.type == 'consent'
                      ? 'Surat persetujuan penerima'
                      : 'Dokumen pendukung',
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(Beneficiary?, List<CampaignDocument>, Campaign?)>(
      future: _future,
      builder: (context, snap) {
        final c = snap.data?.$3 ?? widget.campaign;
        final pending = snap.data?.$3?.status == CampaignStatus.pendingReview;
        final b = snap.data?.$1;
        final docs = snap.data?.$2 ?? const <CampaignDocument>[];
        return ItsPage(
          title: 'Tinjau Kampanye',
          children: [
            InfoCard(
              overline: joinLabel([
                c.isMoney ? 'Dana' : 'Barang',
                c.statusLabel,
              ]),
              title: c.title,
              children: [
                CardText('Penggalang: ${c.organizer}'),
                if (b != null)
                  CardText(
                    'Penerima: ${b.recipientName} (${b.isSelf ? 'diri sendiri' : b.recipientType})',
                  ),
                if ((b?.identityNumber ?? '').isNotEmpty)
                  CardText('Identitas: ${b!.identityNumber}'),
                if ((b?.contactPhone ?? '').isNotEmpty)
                  CardText('HP: ${b!.contactPhone}'),
                CardText('Tenggat: ${formatDate(c.deadline)}'),
              ],
            ),
            InfoCard(
              title: 'Rincian kebutuhan',
              children: [
                if (c.isMoney)
                  CardText(
                    'Kategori ${c.category} · Target ${formatRupiah(c.targetAmount)}',
                  )
                else ...[
                  CardText('Kategori ${c.category}'),
                  GoodsNeedsList(campaignId: c.id),
                ],
                const SizedBox(height: 6),
                CardText(c.story),
              ],
            ),
            InfoCard(
              title: 'Dokumen privat',
              children: [
                if (snap.hasError)
                  ErrorRetry(
                    error: snap.error!,
                    onRetry: () => setState(() {
                      _future = _load();
                    }),
                  )
                else if (snap.connectionState != ConnectionState.done &&
                    !snap.hasData)
                  const LinearProgressIndicator()
                else ...[
                  for (final d in docs)
                    CardText(
                      d.type == 'consent'
                          ? 'Surat persetujuan penerima'
                          : 'Dokumen pendukung',
                    ),
                  if (docs.isEmpty)
                    const CardText('Tidak ada dokumen.', muted: true),
                  CardButton(
                    label: 'Lihat Dokumen',
                    onPressed: docs.isEmpty ? null : () => _showDocuments(docs),
                  ),
                ],
              ],
            ),
            InfoCard(
              title: 'Hasil pemeriksaan',
              children: [
                CardButton(
                  label: 'Setujui Kampanye',
                  onPressed: pending ? () => _decide(true, c) : null,
                ),
                CardButton(
                  label: 'Tolak dengan Alasan',
                  color: AppColors.danger,
                  onPressed: pending ? () => _decide(false, c) : null,
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Argumen halaman Keputusan Pemeriksaan.
class DecisionArgs {
  const DecisionArgs({required this.campaign, required this.approve});

  final Campaign campaign;
  final bool approve;
}
