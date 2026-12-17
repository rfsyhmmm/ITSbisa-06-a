import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/goods_distribution.dart';
import 'package:itsbisa/services/file_pick_service.dart';
import 'package:itsbisa/services/goods_distribution_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/image_preview_dialog.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/primary_button.dart';
import 'package:itsbisa/widgets/refresh_visible_page.dart';

// Milik Lafrel (penyaluran dan laporan barang, F16).
// Figma S09: S09.01 Daftar & Rincian, S09.02 Catat Penyaluran,
// S09.04 Editor Laporan, S09.05 Pratinjau & Publik.

/// S09.01 "Penyaluran Barang": persediaan diterima vs disalurkan,
/// riwayat penyaluran, dan akses ke form catat penyaluran & editor laporan.
class GoodsDistributionPage extends StatefulWidget {
  const GoodsDistributionPage({super.key, required this.campaign});

  final Campaign campaign;

  @override
  State<GoodsDistributionPage> createState() => _GoodsDistributionPageState();
}

class _GoodsDistributionPageState extends State<GoodsDistributionPage>
    with RefreshVisiblePage<GoodsDistributionPage> {
  @override
  List<String> get refreshTables => const [
    'campaigns',
    'goods_donations',
    'goods_distributions',
    'goods_distribution_items',
    'goods_delivery_reports',
  ];

  @override
  Future<void> refreshVisibleData() => _refresh();

  late Future<GoodsDistributionOverview> _future =
      GoodsDistributionService.fetchOwnerOverview(widget.campaign);

  Future<void> _refresh() async {
    setState(() {
      _future = GoodsDistributionService.fetchOwnerOverview(widget.campaign);
    });
    try {
      await _future;
    } catch (_) {
      // Kesalahan ditangani oleh FutureBuilder.
    }
  }

  Future<void> _open(Widget page) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
    if (changed == true && mounted) {
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<GoodsDistributionOverview>(
      future: _future,
      builder: (context, snap) {
        final overview = snap.data;
        if (overview == null) {
          return ItsPage(
            title: 'Penyaluran Barang',
            onRefresh: _refresh,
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

        final c = overview.campaign;
        final isCompleted = c.status == CampaignStatus.completed;
        final isReported =
            c.status == CampaignStatus.reported ||
            (overview.report?.isPublished ?? false);

        return ItsPage(
          title: 'Penyaluran Barang',
          onRefresh: _refresh,
          children: [
            InfoCard(
              overline: joinLabel(['Barang', c.statusLabel]),
              overlineColor: isReported ? AppColors.success : AppColors.primary,
              title: c.title,
              children: [
                CardText('Penerima: ${overview.beneficiaryName}', muted: true),
                if (overview.summaries.isEmpty)
                  const CardText(
                    'Belum ada barang berstatus diterima untuk disalurkan.',
                    muted: true,
                  )
                else ...[
                  const SizedBox(height: 6),
                  const CardText('Persediaan untuk disalurkan', bold: true),
                  for (final s in overview.summaries)
                    CardText(
                      '${s.itemName}: ${s.distributedQuantity} disalurkan · '
                      '${s.availableQuantity} tersedia (dari ${s.receivedQuantity} ${s.unit})',
                    ),
                ],
                if (isCompleted && overview.hasAvailableStock)
                  CardButton(
                    label: 'Catat Penyaluran',
                    onPressed: () =>
                        _open(_RecordDistributionPage(overview: overview)),
                  ),
              ],
            ),
            if (!isCompleted && !isReported)
              const InfoCard(
                title: 'Menunggu kampanye selesai',
                titleSize: 16,
                children: [
                  CardText(
                    'Pencatatan penyaluran dan publikasi laporan hanya tersedia '
                    'setelah masa kampanye selesai.',
                    muted: true,
                  ),
                ],
              ),
            _ReportSummaryCard(
              overview: overview,
              onOpenEditor: () =>
                  _open(_GoodsReportEditorPage(overview: overview)),
              onOpenPublic: () => _open(GoodsReportPage(campaign: c)),
            ),
            InfoCard(
              overline: 'Riwayat penyaluran',
              title: overview.distributions.isEmpty
                  ? 'Belum ada penyaluran'
                  : '${overview.distributions.length} catatan penyaluran',
              titleSize: 16,
              children: [
                if (overview.distributions.isEmpty)
                  const CardText(
                    'Catatan penyaluran barang yang Anda simpan akan tampil di sini.',
                    muted: true,
                  ),
              ],
            ),
            for (final dist in overview.distributions)
              _DistributionHistoryCard(record: dist),
          ],
        );
      },
    );
  }
}

class _ReportSummaryCard extends StatelessWidget {
  const _ReportSummaryCard({
    required this.overview,
    required this.onOpenEditor,
    required this.onOpenPublic,
  });

  final GoodsDistributionOverview overview;
  final VoidCallback onOpenEditor;
  final VoidCallback onOpenPublic;

  @override
  Widget build(BuildContext context) {
    final report = overview.report;
    final isPublished = report?.isPublished ?? false;
    final isCompleted = overview.campaign.status == CampaignStatus.completed;

    if (isPublished) {
      return InfoCard(
        overline: 'Laporan penyaluran',
        overlineColor: AppColors.success,
        title: 'Laporan telah dipublikasikan',
        titleSize: 16,
        children: [
          if (report?.publishedAt != null)
            CardText('Dipublikasikan ${formatDate(report!.publishedAt)}', muted: true),
          CardText(report!.description),
          CardButton(label: 'Lihat Laporan Publik', onPressed: onOpenPublic),
        ],
      );
    }

    if (!isCompleted) return const SizedBox.shrink();

    final blockers = <String>[
      if (overview.distributions.isEmpty)
        'Catat minimal satu penyaluran barang terlebih dahulu.',
      if (overview.pendingAcceptedCount > 0)
        'Masih ada ${overview.pendingAcceptedCount} tawaran disetujui yang belum diserahterimakan.',
      if (overview.hasAvailableStock)
        'Seluruh barang yang diterima harus habis disalurkan sebelum laporan dipublikasikan.',
    ];

    return InfoCard(
      overline: 'Laporan penyaluran',
      title: report == null ? 'Buat Laporan Penyaluran' : 'Draf Laporan Tersimpan',
      titleSize: 16,
      children: [
        if (blockers.isEmpty)
          const CardText(
            'Seluruh barang diterima telah disalurkan. Anda dapat meninjau dan memublikasikan laporan.',
            muted: true,
          )
        else
          for (final b in blockers) CardText('• $b', muted: true),
        CardButton(
          label: report == null
              ? 'Buat Laporan Penyaluran'
              : 'Lanjutkan Draf Laporan',
          onPressed: onOpenEditor,
        ),
      ],
    );
  }
}

class _DistributionHistoryCard extends StatelessWidget {
  const _DistributionHistoryCard({required this.record});

  final GoodsDistributionRecord record;

  @override
  Widget build(BuildContext context) {
    return InfoCard(
      overline: formatDateTime(record.distributedAt),
      title: 'Penerima: ${record.beneficiaryName}',
      titleSize: 16,
      children: [
        for (final item in record.items)
          CardText('• ${item.itemName}: ${item.quantity} ${item.unit}', bold: true),
        if ((record.notes ?? '').trim().isNotEmpty)
          CardText(record.notes!.trim(), muted: true),
        if ((record.proofPhotoUrl ?? '').isNotEmpty) ...[
          const SizedBox(height: 8),
          TappableImagePreview(
            onTap: () => ImagePreviewDialog.showNetwork(
              context,
              record.proofPhotoUrl!,
              title: 'Bukti penyaluran barang',
            ),
            child: Image.network(
              record.proofPhotoUrl!,
              height: 140,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const CardText(
                'Bukti penyaluran terlampir (pratinjau belum dapat dimuat).',
                muted: true,
              ),
            ),
          ),
        ] else
          const CardText('Bukti penyerahan terlampir', muted: true),
      ],
    );
  }
}

// ---------------------------------------------------------------------------

class _DistributionItemDraft {
  _DistributionItemDraft({required this.stock})
    : controller = TextEditingController(
        text: stock.remainingQuantity.toString(),
      );

  ReceivedGoodsStock stock;
  final TextEditingController controller;

  void dispose() => controller.dispose();
}

/// S09.02 "Catat Penyaluran": form pemilik mencatat barang diterima yang disalurkan.
class _RecordDistributionPage extends StatefulWidget {
  const _RecordDistributionPage({required this.overview});

  final GoodsDistributionOverview overview;

  @override
  State<_RecordDistributionPage> createState() =>
      _RecordDistributionPageState();
}

class _RecordDistributionPageState extends State<_RecordDistributionPage> {
  final _formKey = GlobalKey<FormState>();
  final _recipientDetail = TextEditingController();
  final _notes = TextEditingController();
  late final List<ReceivedGoodsStock> _availableStocks = [
    for (final s in widget.overview.stocks)
      if (s.remainingQuantity > 0) s,
  ];
  final List<_DistributionItemDraft> _rows = [];
  DateTime _selectedDate = DateTime.now();
  PickedFile? _proofPhoto;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _recipientDetail.text = widget.overview.beneficiaryName;
    if (_availableStocks.isNotEmpty) {
      _rows.add(_DistributionItemDraft(stock: _availableStocks.first));
    }
  }

  @override
  void dispose() {
    _recipientDetail.dispose();
    _notes.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2024),
      lastDate: now.add(const Duration(days: 30)),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _pickPhoto() async {
    try {
      final file = await FilePickService.pickImage();
      if (file != null && mounted) setState(() => _proofPhoto = file);
    } catch (e) {
      if (mounted) {
        showSnack(context, e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  void _addRow() {
    final usedIds = {for (final r in _rows) r.stock.goodsDonationId};
    final next = _availableStocks
        .where((s) => !usedIds.contains(s.goodsDonationId))
        .firstOrNull;
    if (next == null) {
      showSnack(context, 'Semua stok barang yang tersedia sudah dipilih.');
      return;
    }
    setState(() => _rows.add(_DistributionItemDraft(stock: next)));
  }

  String? _composeNotes() {
    final parts = <String>[];
    final rec = _recipientDetail.text.trim();
    if (rec.isNotEmpty && rec != widget.overview.beneficiaryName) {
      parts.add('Penerima: $rec');
    }
    final today = DateTime.now();
    final isDifferentDay =
        _selectedDate.year != today.year ||
        _selectedDate.month != today.month ||
        _selectedDate.day != today.day;
    if (isDifferentDay) {
      parts.add('Tanggal penyaluran: ${formatDate(_selectedDate)}');
    }
    final desc = _notes.text.trim();
    if (desc.isNotEmpty) {
      parts.add(desc);
    }
    return parts.isEmpty ? null : parts.join('\n');
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    if (_rows.isEmpty) {
      showSnack(context, 'Tambahkan minimal satu barang yang disalurkan.');
      return;
    }
    final seenIds = <String>{};
    final items = <({String goodsDonationId, int quantity})>[];
    for (final row in _rows) {
      if (!seenIds.add(row.stock.goodsDonationId)) {
        showSnack(
          context,
          'Barang "${row.stock.itemName}" dipilih lebih dari sekali.',
        );
        return;
      }
      final qty = int.tryParse(row.controller.text.trim()) ?? 0;
      items.add((goodsDonationId: row.stock.goodsDonationId, quantity: qty));
    }
    final photo = _proofPhoto;
    if (photo == null) {
      showSnack(context, 'Lampirkan bukti foto penyerahan barang.');
      return;
    }

    setState(() => _saving = true);
    try {
      await GoodsDistributionService.recordDistribution(
        campaignId: widget.overview.campaign.id,
        items: items,
        proofPhoto: photo,
        notes: _composeNotes(),
      );
      if (!mounted) return;
      showSnack(context, 'Penyaluran barang berhasil dicatat.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: ItsPage(
        title: 'Catat Penyaluran',
        bottom: PrimaryButton(
          label: 'Simpan Penyaluran',
          isLoading: _saving,
          onPressed: _availableStocks.isEmpty ? null : _submit,
        ),
        children: [
          InfoCard(
            title: 'Penerima bantuan',
            titleSize: 16,
            children: [
              const FieldLabel('Penerima'),
              TextFormField(
                controller: _recipientDetail,
                decoration: const InputDecoration(
                  hintText: 'Nama pihak atau posko penerima',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
              ),
              if (widget.overview.beneficiaryType.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: CardText(
                    'Terdaftar pada kampanye: ${widget.overview.beneficiaryName} '
                    '(${widget.overview.beneficiaryType})',
                    muted: true,
                  ),
                ),
              const FieldLabel('Tanggal penyaluran'),
              InkWell(
                onTap: _pickDate,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    suffixIcon: Icon(Icons.calendar_today, size: 18),
                  ),
                  child: Text(formatDate(_selectedDate)),
                ),
              ),
            ],
          ),
          InfoCard(
            title: 'Barang yang disalurkan',
            titleSize: 16,
            children: [
              if (_availableStocks.isEmpty)
                const CardText(
                  'Tidak ada stok barang yang tersisa untuk disalurkan.',
                  muted: true,
                )
              else ...[
                for (var i = 0; i < _rows.length; i++) ...[
                  if (i > 0) const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Item ${i + 1}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppColors.navy,
                        ),
                      ),
                      if (_rows.length > 1)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            setState(() {
                              final removed = _rows.removeAt(i);
                              removed.dispose();
                            });
                          },
                        ),
                    ],
                  ),
                  const FieldLabel('Barang diterima yang dipilih'),
                  DropdownButtonFormField<String>(
                    initialValue: _rows[i].stock.goodsDonationId,
                    isExpanded: true,
                    items: [
                      for (final s in _availableStocks)
                        DropdownMenuItem(
                          value: s.goodsDonationId,
                          child: Text(
                            s.optionLabel,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (val) {
                      if (val == null) return;
                      final chosen = _availableStocks.firstWhere(
                        (s) => s.goodsDonationId == val,
                      );
                      setState(() {
                        _rows[i].stock = chosen;
                        _rows[i].controller.text =
                            chosen.remainingQuantity.toString();
                      });
                    },
                  ),
                  const FieldLabel('Jumlah'),
                  TextFormField(
                    controller: _rows[i].controller,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      suffixText: _rows[i].stock.unit,
                      hintText:
                          'Maks. ${_rows[i].stock.remainingQuantity}',
                    ),
                    validator: (v) {
                      final qty = int.tryParse((v ?? '').trim());
                      if (qty == null || qty <= 0) {
                        return 'Isi jumlah lebih dari 0';
                      }
                      if (qty > _rows[i].stock.remainingQuantity) {
                        return 'Melebihi stok tersedia (${_rows[i].stock.remainingQuantity} ${_rows[i].stock.unit})';
                      }
                      return null;
                    },
                  ),
                ],
                const SizedBox(height: 6),
                const CardText(
                  'Jumlah tidak boleh melebihi barang yang telah diterima dan belum disalurkan.',
                  muted: true,
                ),
                if (_rows.length < _availableStocks.length)
                  CardButton(
                    label: 'Tambah Barang Lain',
                    color: AppColors.navy,
                    onPressed: _addRow,
                  ),
              ],
            ],
          ),
          InfoCard(
            title: 'Dokumentasi & Keterangan',
            titleSize: 16,
            children: [
              const FieldLabel('Keterangan'),
              TextFormField(
                controller: _notes,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Jelaskan pelaksanaan penyaluran.',
                ),
              ),
              const SizedBox(height: 12),
              UploadTile(
                title: 'Bukti penyerahan',
                caption:
                    'Dokumentasikan barang yang diserahkan kepada penerima.',
                onTap: _pickPhoto,
                files: [
                  if (_proofPhoto != null)
                    (
                      name: _proofPhoto!.name,
                      onRemove: () => setState(() => _proofPhoto = null),
                    ),
                ],
              ),
              if (_proofPhoto != null) ...[
                const SizedBox(height: 10),
                TappableImagePreview(
                  onTap: () => ImagePreviewDialog.showMemory(
                    context,
                    _proofPhoto!.bytes,
                    title: 'Pratinjau bukti penyaluran',
                  ),
                  child: Image.memory(
                    _proofPhoto!.bytes,
                    height: 150,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

/// S09.04 "Laporan Penyaluran Barang": editor laporan pemilik sebelum pratinjau/publikasi.
class _GoodsReportEditorPage extends StatefulWidget {
  const _GoodsReportEditorPage({required this.overview});

  final GoodsDistributionOverview overview;

  @override
  State<_GoodsReportEditorPage> createState() => _GoodsReportEditorPageState();
}

class _GoodsReportEditorPageState extends State<_GoodsReportEditorPage> {
  final _formKey = GlobalKey<FormState>();
  late final _description = TextEditingController(
    text: widget.overview.report?.description ?? '',
  );
  bool _savingDraft = false;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _saveDraft() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _savingDraft = true);
    try {
      await GoodsDistributionService.saveReportDraft(
        campaignId: widget.overview.campaign.id,
        description: _description.text,
      );
      if (!mounted) return;
      showSnack(context, 'Draf laporan tersimpan.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _savingDraft = false);
    }
  }

  Future<void> _openPreview() async {
    if (!_formKey.currentState!.validate()) return;
    final o = widget.overview;
    final items = [
      for (final s in o.summaries)
        if (s.distributedQuantity > 0)
          (
            itemName: s.itemName,
            unit: s.unit,
            quantity: s.distributedQuantity,
          ),
    ];
    final photoUrls = [
      for (final d in o.distributions)
        if ((d.proofPhotoUrl ?? '').isNotEmpty) d.proofPhotoUrl!,
    ];

    final published = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => GoodsReportPage.preview(
          campaign: o.campaign,
          previewDescription: _description.text.trim(),
          previewBeneficiaryName: o.beneficiaryName,
          previewItems: items,
          previewPhotoUrls: photoUrls,
        ),
      ),
    );
    if (published == true && mounted) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.overview;
    return Form(
      key: _formKey,
      child: ItsPage(
        title: 'Laporan Penyaluran Barang',
        bottom: PrimaryButton(
          label: 'Tinjau Laporan Barang',
          onPressed: _openPreview,
        ),
        children: [
          InfoCard(
            overline: 'Ringkasan barang',
            title: o.campaign.title,
            children: [
              if (o.summaries.isEmpty)
                const CardText('Belum ada barang diterima.', muted: true)
              else
                for (final s in o.summaries)
                  CardText(
                    '${s.itemName}: ${s.distributedQuantity}/${s.receivedQuantity} ${s.unit} disalurkan',
                  ),
              const CardText(
                'Data setiap jenis barang dicatat terpisah.',
                muted: true,
              ),
            ],
          ),
          InfoCard(
            title: 'Laporan bantuan',
            titleSize: 16,
            children: [
              const FieldLabel('Keterangan penyaluran'),
              TextFormField(
                controller: _description,
                maxLines: 5,
                decoration: const InputDecoration(
                  hintText:
                      'Jelaskan barang yang disalurkan, penerima, dan manfaat bantuan.',
                ),
                validator: (v) => (v == null || v.trim().length < 15)
                    ? 'Minimal 15 karakter'
                    : null,
              ),
              CardButton(
                label: 'Simpan Draf Laporan',
                color: AppColors.navy,
                isLoading: _savingDraft,
                onPressed: _savingDraft ? null : _saveDraft,
              ),
            ],
          ),
          const InfoCard(
            title: 'Tinjau sebelum publikasi',
            titleSize: 16,
            children: [
              CardText(
                'Pastikan seluruh barang diterima telah disalurkan dan rincian '
                'laporan sesuai dengan catatan penyaluran serta bukti yang tersedia.',
                muted: true,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

/// S09.05 "Laporan Bantuan Barang":
/// - Mode publik (dipakai dari Detail Kampanye / AppRoutes.goodsReport)
/// - Mode pratinjau pemilik (dari editor laporan dengan CTA Publikasikan).
class GoodsReportPage extends StatefulWidget {
  const GoodsReportPage({super.key, required this.campaign})
    : _isPreview = false,
      previewDescription = null,
      previewBeneficiaryName = null,
      previewItems = const [],
      previewPhotoUrls = const [];

  const GoodsReportPage.preview({
    super.key,
    required this.campaign,
    required String this.previewDescription,
    required String this.previewBeneficiaryName,
    required this.previewItems,
    required this.previewPhotoUrls,
  }) : _isPreview = true;

  final Campaign campaign;
  final bool _isPreview;
  final String? previewDescription;
  final String? previewBeneficiaryName;
  final List<({String itemName, String unit, int quantity})> previewItems;
  final List<String> previewPhotoUrls;

  @override
  State<GoodsReportPage> createState() => _GoodsReportPageState();
}

class _GoodsReportPageState extends State<GoodsReportPage> {
  late Future<GoodsPublicReportData>? _future = widget._isPreview
      ? null
      : GoodsDistributionService.fetchPublicReport(widget.campaign);
  bool _publishing = false;

  Future<void> _refresh() async {
    if (widget._isPreview) return;
    setState(() {
      _future = GoodsDistributionService.fetchPublicReport(widget.campaign);
    });
    try {
      await _future;
    } catch (_) {
      // Kesalahan ditangani oleh FutureBuilder.
    }
  }

  Future<void> _publish() async {
    if (_publishing) return;
    setState(() => _publishing = true);
    try {
      await GoodsDistributionService.publishReport(
        campaignId: widget.campaign.id,
        description: widget.previewDescription ?? '',
      );
      if (!mounted) return;
      showSnack(context, 'Laporan penyaluran barang dipublikasikan!');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget._isPreview) {
      return ItsPage(
        title: 'Laporan Bantuan Barang',
        bottom: PrimaryButton(
          label: 'Publikasikan Laporan Barang',
          isLoading: _publishing,
          onPressed: _publish,
        ),
        children: _buildReportCards(
          campaign: widget.campaign,
          description: widget.previewDescription ?? '',
          publishedAt: null,
          beneficiaryName: widget.previewBeneficiaryName,
          itemTotals: widget.previewItems,
          photoUrls: widget.previewPhotoUrls,
          distributions: const [],
        ),
      );
    }

    return FutureBuilder<GoodsPublicReportData>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done && !snap.hasData) {
          return ItsPage(
            title: 'Laporan Bantuan Barang',
            onRefresh: _refresh,
            children: const [
              Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
          );
        }
        if (snap.hasError) {
          return ItsPage(
            title: 'Laporan Bantuan Barang',
            onRefresh: _refresh,
            children: [ErrorRetry(error: snap.error!, onRetry: _refresh)],
          );
        }

        final data = snap.data!;
        if (!data.isPublished || data.report == null) {
          return ItsPage(
            title: 'Laporan Bantuan Barang',
            onRefresh: _refresh,
            children: const [
              EmptyState(
                icon: Icons.inventory_2_outlined,
                message: 'Belum ada laporan penyaluran barang yang dipublikasikan.',
              ),
            ],
          );
        }

        return ItsPage(
          title: 'Laporan Bantuan Barang',
          onRefresh: _refresh,
          children: _buildReportCards(
            campaign: data.campaign,
            description: data.report!.description,
            publishedAt: data.report!.publishedAt,
            beneficiaryName: null,
            itemTotals: data.itemTotals,
            photoUrls: data.photoUrls,
            distributions: data.distributions,
          ),
        );
      },
    );
  }

  List<Widget> _buildReportCards({
    required Campaign campaign,
    required String description,
    required DateTime? publishedAt,
    required String? beneficiaryName,
    required List<({String itemName, String unit, int quantity})> itemTotals,
    required List<String> photoUrls,
    required List<GoodsDistributionRecord> distributions,
  }) {
    return [
      InfoCard(
        overline: 'Laporan penyaluran',
        title: campaign.title,
        children: [
          if ((beneficiaryName ?? '').isNotEmpty)
            CardText('Penerima: $beneficiaryName'),
          if (publishedAt != null)
            CardText('Dipublikasikan: ${formatDate(publishedAt)}', muted: true),
          if (itemTotals.isNotEmpty) ...[
            const SizedBox(height: 6),
            const CardText('Bantuan tersalurkan', bold: true),
            for (final item in itemTotals)
              CardText('${item.quantity} ${item.unit} ${item.itemName}'),
          ],
        ],
      ),
      InfoCard(
        title: 'Ringkasan kegiatan',
        titleSize: 16,
        children: [CardText(description)],
      ),
      if (distributions.isNotEmpty)
        InfoCard(
          title: 'Riwayat penyaluran',
          titleSize: 16,
          children: [
            for (final d in distributions) ...[
              CardText(
                '${formatDate(d.distributedAt)} — ${d.beneficiaryName}',
                bold: true,
              ),
              if ((d.notes ?? '').trim().isNotEmpty)
                CardText(d.notes!.trim(), muted: true),
            ],
          ],
        ),
      if (photoUrls.isNotEmpty)
        InfoCard(
          title: 'Bukti penyaluran',
          titleSize: 16,
          children: [
            SizedBox(
              height: 110,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: photoUrls.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) => TappableImagePreview(
                  onTap: () => ImagePreviewDialog.showNetwork(
                    context,
                    photoUrls[i],
                    title: 'Dokumentasi penyaluran',
                  ),
                  child: Image.network(
                    photoUrls[i],
                    width: 110,
                    height: 110,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      width: 110,
                      height: 110,
                      color: AppColors.primaryLight,
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.broken_image_outlined,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      const InfoCard(
        title: 'Informasi publik',
        titleSize: 16,
        children: [
          CardText(
            'Laporan menampilkan bantuan barang tersalurkan; dokumen pengajuan '
            'dan data pribadi penerima tetap privat.',
            muted: true,
          ),
        ],
      ),
    ];
  }
}
