import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/campaign_extras.dart';
import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/screens/campaign/submit_review_page.dart';
import 'package:itsbisa/services/campaign_service.dart';
import 'package:itsbisa/services/file_pick_service.dart';
import 'package:itsbisa/services/goods_service.dart';
import 'package:itsbisa/services/storage_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/image_preview_dialog.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/primary_button.dart';
import 'package:itsbisa/widgets/private_file_viewer.dart';
import 'package:itsbisa/widgets/refresh_visible_page.dart';

// Milik Satya (donasi barang sisi pemilik, F15).
// Figma: S03.04 Kebutuhan Barang, S03.09 Kelola Kampanye (barang),
// S06.05 Tawaran Barang Masuk, S06.06 Tinjau Tawaran, S06.08 Konfirmasi Penerimaan.

/// S03.04 "Kebutuhan Barang": daftar barang yang dibutuhkan (nama, jumlah, satuan).
/// Dibuka dari form Informasi Kampanye (jenis Barang) dengan `arguments: SubmitReviewArgs`,
/// lalu meneruskan ke Tinjau Pengajuan dengan kebutuhan yang sudah diisi.
class GoodsNeedsFormPage extends StatefulWidget {
  const GoodsNeedsFormPage({super.key});

  @override
  State<GoodsNeedsFormPage> createState() => _GoodsNeedsFormPageState();
}

class _GoodsNeedsFormPageState extends State<GoodsNeedsFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _quantity = TextEditingController();
  final _unit = TextEditingController();
  final _description = TextEditingController();
  final List<GoodsNeedDraft> _needs = [];
  bool _submitted = false;
  bool _navigating = false;

  @override
  void initState() {
    super.initState();
    // Tombol "Bantuan Barang" (develop) membuka halaman ini tanpa argumen.
    // Informasi kampanye diisi dulu, lalu form itu kembali ke halaman ini
    // dengan SubmitReviewArgs (urutan sesuai Figma S03.02 -> S03.04).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _args == null) {
        Navigator.pushReplacementNamed(
          context,
          AppRoutes.submitCampaign,
          arguments: 'goods',
        );
      }
    });
  }

  @override
  void dispose() {
    for (final c in [_name, _quantity, _unit, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  SubmitReviewArgs? get _args {
    final a = ModalRoute.of(context)?.settings.arguments;
    return a is SubmitReviewArgs ? a : null;
  }

  bool get _formEmpty =>
      _name.text.trim().isEmpty &&
      _quantity.text.trim().isEmpty &&
      _unit.text.trim().isEmpty &&
      _description.text.trim().isEmpty;

  String? _required(String? v, [String message = 'Wajib diisi']) =>
      (v == null || v.trim().isEmpty) ? message : null;

  String? _validateQuantity(String? v) {
    final raw = (v ?? '').trim();
    if (raw.isEmpty) return 'Jumlah barang wajib diisi';
    final n = int.tryParse(raw);
    if (n == null || n <= 0) {
      return 'Jumlah barang harus berupa angka lebih dari 0';
    }
    if (n > 100000) return 'Jumlah barang maksimal 100.000';
    return null;
  }

  /// Memindahkan isi form ke daftar kebutuhan. Mengembalikan false jika belum valid.
  bool _addCurrent() {
    if (!_submitted) setState(() => _submitted = true);
    if (!_formKey.currentState!.validate()) {
      showSnack(context, 'Periksa kembali data kebutuhan barang');
      return false;
    }
    final name = _name.text.trim();
    final unit = _unit.text.trim();
    if (_needs.any(
      (n) =>
          n.itemName.toLowerCase() == name.toLowerCase() &&
          n.unit.toLowerCase() == unit.toLowerCase(),
    )) {
      showSnack(context, '$name sudah ada di daftar kebutuhan');
      return false;
    }
    setState(() {
      _needs.add(
        GoodsNeedDraft(
          itemName: name,
          targetQuantity: int.parse(_quantity.text.trim()),
          unit: unit,
          description: _description.text.trim().isEmpty
              ? null
              : _description.text.trim(),
        ),
      );
      for (final c in [_name, _quantity, _unit, _description]) {
        c.clear();
      }
      _submitted = false;
    });
    _formKey.currentState!.reset();
    return true;
  }

  Future<void> _continue() async {
    if (_navigating) return;
    final args = _args;
    if (args == null) {
      showSnack(context, 'Isi informasi kampanye terlebih dahulu');
      Navigator.pop(context);
      return;
    }
    // Isian yang belum ditambahkan ikut disimpan.
    if (!_formEmpty && !_addCurrent()) return;
    if (_needs.isEmpty) {
      if (!_submitted) setState(() => _submitted = true);
      _formKey.currentState!.validate();
      showSnack(context, 'Tambahkan minimal satu kebutuhan barang');
      return;
    }
    setState(() => _navigating = true);
    try {
      await Navigator.pushNamed(
        context,
        AppRoutes.submitReview,
        arguments: SubmitReviewArgs(
          draft: args.draft.withGoodsNeeds(List.of(_needs)),
          categoryName: args.categoryName,
          organizer: args.organizer,
        ),
      );
    } finally {
      if (mounted) setState(() => _navigating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      autovalidateMode: _submitted
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      // Pesan error lama langsung hilang begitu kolom diperbaiki.
      onChanged: () {
        if (_submitted) _formKey.currentState?.validate();
      },
      child: ItsPage(
        title: 'Kebutuhan Barang',
        bottom: PrimaryButton(
          label: 'Lanjutkan Pengajuan',
          isLoading: _navigating,
          onPressed: _continue,
        ),
        children: [
          const ItsHeadline(
            'Apa yang dibutuhkan?',
            subtitle: 'Untuk kampanye barang, catat target setiap jenis barang beserta satuannya.',
          ),
          InfoCard(
            title: 'Kebutuhan ${_needs.length + 1}',
            children: [
              const FieldLabel('Nama barang'),
              TextFormField(
                controller: _name,
                maxLength: 100,
                decoration: const InputDecoration(
                  hintText: 'Buku bacaan',
                  counterText: '',
                ),
                validator: (v) => _required(v, 'Nama barang wajib diisi'),
              ),
              const FieldLabel('Jumlah yang dibutuhkan'),
              TextFormField(
                controller: _quantity,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(hintText: '50'),
                validator: _validateQuantity,
              ),
              const FieldLabel('Satuan'),
              TextFormField(
                controller: _unit,
                maxLength: 30,
                decoration: const InputDecoration(
                  hintText: 'Buku',
                  counterText: '',
                ),
                validator: (v) => _required(v, 'Satuan barang wajib diisi'),
              ),
              const FieldLabel('Keterangan'),
              TextFormField(
                controller: _description,
                maxLines: 2,
                decoration: const InputDecoration(
                  hintText: 'Buku bacaan dalam kondisi layak',
                ),
              ),
            ],
          ),
          InfoCard(
            title: 'Kebutuhan lainnya',
            children: [
              if (_needs.isEmpty)
                const CardText(
                  'Belum ada kebutuhan yang ditambahkan.',
                  muted: true,
                )
              else
                for (var i = 0; i < _needs.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CardText(
                                _needs[i].label,
                                bold: true,
                                color: AppColors.navy,
                              ),
                              if (_needs[i].description != null)
                                CardText(_needs[i].description!, muted: true),
                            ],
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Hapus',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setState(() => _needs.removeAt(i)),
                        ),
                      ],
                    ),
                  ),
              CardButton(
                label: 'Tambah Kebutuhan Barang',
                onPressed: _addCurrent,
              ),
            ],
          ),
          const InfoCard(
            title: 'Target dihitung per barang',
            titleSize: 16,
            children: [
              CardText(
                'Jumlah barang bertambah setelah penggalang mengonfirmasi penerimaan. '
                'Kampanye barang tidak menggunakan pembayaran atau pencairan dana.',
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

/// S03.09 Kelola Kampanye (barang) + S06.05 Tawaran Barang Masuk.
/// Menampilkan progres per kebutuhan dan tawaran masuk beserta aksinya:
/// Tinjau (terima/tolak + jadwal) dan "Tandai diterima".
class GoodsManagePage extends StatefulWidget {
  const GoodsManagePage({super.key, required this.campaign});

  final Campaign campaign;

  @override
  State<GoodsManagePage> createState() => _GoodsManagePageState();
}

class _ManageData {
  const _ManageData(
    this.campaign,
    this.needs,
    this.offers,
    this.review, {
    this.submission,
  });

  final Campaign campaign;
  final List<GoodsNeed> needs;
  final List<GoodsOffer> offers;
  final CampaignReview? review;
  final CampaignSubmissionDetails? submission;
}

enum _OfferFilter { all, waiting, accepted, rejected, received }

class _GoodsManagePageState extends State<GoodsManagePage>
    with RefreshVisiblePage<GoodsManagePage> {
  @override
  List<String> get refreshTables => const [
    'campaigns',
    'campaign_goods_needs',
    'goods_donations',
    'goods_handovers',
    'campaign_reviews',
    'campaign_beneficiaries',
    'campaign_documents',
  ];

  @override
  Future<void> refreshVisibleData() => _refresh();

  late Future<_ManageData> _future = _load();
  _OfferFilter _filter = _OfferFilter.all;
  String? _selectedNeedId;

  Future<CampaignSubmissionDetails?> _loadSubmission(String id) async {
    try {
      return await CampaignService.fetchSubmissionDetails(id);
    } catch (_) {
      return null;
    }
  }

  Future<_ManageData> _load() async {
    final id = widget.campaign.id;
    final campaign = await CampaignService.fetchCampaign(id) ?? widget.campaign;
    final submissionFuture = campaign.status == CampaignStatus.pendingReview
        ? _loadSubmission(id)
        : Future<CampaignSubmissionDetails?>.value(null);
    final (needs, offers, review, submission) = await (
      GoodsService.fetchNeeds(id),
      GoodsService.fetchOffers(id),
      CampaignService.fetchLatestReview(id),
      submissionFuture,
    ).wait;
    return _ManageData(
      campaign,
      needs,
      offers,
      review,
      submission: submission,
    );
  }

  Future<void> _refresh() async {
    setState(() {
      _future = _load();
    });
    try {
      await _future;
    } catch (_) {
      // Kesalahan ditampilkan oleh FutureBuilder.
    }
  }

  Future<void> _open(Widget page) async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
    if (mounted) _refresh();
  }

  bool _matches(GoodsOffer o) => switch (_filter) {
    _OfferFilter.all => o.status != GoodsOfferStatus.cancelled,
    _OfferFilter.waiting => o.status == GoodsOfferStatus.offered,
    _OfferFilter.accepted => o.status == GoodsOfferStatus.accepted,
    _OfferFilter.rejected => o.status == GoodsOfferStatus.rejected,
    _OfferFilter.received => o.status == GoodsOfferStatus.received,
  };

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
        final needById = {for (final n in data.needs) n.id: n};
        final activeNeedId =
            _selectedNeedId != null &&
                data.needs.any((n) => n.id == _selectedNeedId)
            ? _selectedNeedId
            : null;
        final activeNeed = activeNeedId == null ? null : needById[activeNeedId];
        final nonCancelledOffers = data.offers
            .where((o) => o.status != GoodsOfferStatus.cancelled)
            .toList();
        final visible = GoodsPolicy.filterOffersByNeed(
          data.offers.where(_matches).toList(),
          needId: activeNeedId,
          needItemName: activeNeed?.itemName,
        );
        final waiting = data.offers
            .where((o) => o.status == GoodsOfferStatus.offered)
            .length;

        return ItsPage(
          title: 'Kelola Kampanye',
          onRefresh: _refresh,
          children: [
            InfoCard(
              overline: joinLabel(['Barang', c.statusLabel]),
              overlineColor: c.status == CampaignStatus.rejected
                  ? AppColors.danger
                  : AppColors.primary,
              title: c.title,
              children: [
                for (final n in data.needs)
                  CardText(
                    n.acceptedQuantity > 0
                        ? '${n.itemName}: ${n.receivedQuantity}/${n.targetQuantity} ${n.unit} diterima (${n.acceptedQuantity} dijadwalkan/disetujui)'
                        : '${n.itemName}: ${n.receivedQuantity}/${n.targetQuantity} ${n.unit} diterima',
                  ),
                if (c.isActive) CardText('Sisa ${c.daysLeft} hari'),
                if (!c.isActive && c.deadline != null)
                  CardText('Tenggat ${formatDate(c.deadline)}', muted: true),
              ],
            ),
            ..._statusCards(data),
            if (c.status != CampaignStatus.pendingReview &&
                c.status != CampaignStatus.rejected) ...[
              InfoCard(
                title: 'Tawaran barang masuk',
                overline: waiting > 0 ? '$waiting menunggu tinjauan' : null,
                children: [
                  _FilterChips(
                    value: _filter,
                    onChanged: (f) => setState(() => _filter = f),
                  ),
                  if (data.needs.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const CardText('Filter barang', muted: true),
                    _NeedFilterChips(
                      needs: data.needs,
                      counts: {
                        for (final n in data.needs)
                          n.id: GoodsPolicy.filterOffersByNeed(
                            nonCancelledOffers,
                            needId: n.id,
                            needItemName: n.itemName,
                          ).length,
                      },
                      selectedNeedId: activeNeedId,
                      onChanged: (id) => setState(() => _selectedNeedId = id),
                    ),
                  ],
                  if (visible.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: CardText(
                        'Belum ada tawaran pada filter ini.',
                        muted: true,
                      ),
                    ),
                ],
              ),
              for (final o in visible)
                _OfferCard(
                  campaign: c,
                  offer: o,
                  need: needById[o.needId],
                  onReview: () => _open(
                    _OfferReviewPage(
                      campaign: c,
                      offer: o,
                      need: needById[o.needId],
                    ),
                  ),
                  onReceive: () => _open(
                    _ReceiptPage(
                      campaign: c,
                      offer: o,
                      need: needById[o.needId],
                    ),
                  ),
                ),
            ],
            InfoCard(
              title: 'Informasi kampanye',
              children: [
                CardButton(
                  label: 'Lihat Halaman Publik',
                  onPressed: () => Navigator.pushNamed(
                    context,
                    AppRoutes.campaignDetail,
                    arguments: c,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  List<Widget> _statusCards(_ManageData d) => switch (d.campaign.status) {
    CampaignStatus.pendingReview => [
      const InfoCard(
        title: 'Menunggu verifikasi admin',
        titleColor: AppColors.navy,
        children: [
          CardText(
            'Kampanye baru dapat menerima tawaran barang setelah disetujui admin.',
          ),
        ],
      ),
      if (d.submission != null && !d.submission!.isEmpty)
        _submissionDetailsCard(d.submission!),
    ],
    CampaignStatus.rejected => [
      InfoCard(
        title: 'Pengajuan ditolak',
        titleColor: AppColors.danger,
        children: [CardText('Alasan: ${d.review?.reason ?? '-'}')],
      ),
    ],
    CampaignStatus.completed => const [
      InfoCard(
        title: 'Kampanye selesai',
        children: [
          CardText(
            'Tawaran baru tidak lagi diterima. Tawaran yang sudah dijadwalkan tetap dapat dikonfirmasi.',
          ),
        ],
      ),
    ],
    _ => const [],
  };

  Widget _submissionDetailsCard(CampaignSubmissionDetails submission) {
    final b = submission.beneficiary;
    final roleLabel = b == null
        ? ''
        : b.isSelf
        ? 'diri sendiri'
        : (b.recipientType.isNotEmpty ? b.recipientType : 'orang lain');
    return InfoCard(
      title: 'Rincian pengajuan',
      children: [
        if (b != null) ...[
          CardText('Penerima: ${b.recipientName} ($roleLabel)'),
          if ((b.identityNumber ?? '').isNotEmpty)
            CardText('Identitas: ${b.identityNumber}', muted: true),
          if ((b.contactPhone ?? '').isNotEmpty)
            CardText('Kontak: ${b.contactPhone}', muted: true),
        ],
        if (submission.documents.isNotEmpty) ...[
          if (b != null) const SizedBox(height: 8),
          const CardText('Dokumen yang diunggah', bold: true),
          for (final doc in submission.documents)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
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
              trailing: Icon(
                doc.isPdf ? Icons.open_in_new : Icons.visibility_outlined,
                size: 18,
                color: AppColors.textSecondary,
              ),
              onTap: () => _openDocument(doc),
            ),
        ],
      ],
    );
  }

  Future<void> _openDocument(CampaignDocumentItem doc) =>
      PrivateFileViewer.show(
        context,
        bucket: Buckets.documents,
        filePath: doc.filePath,
        fileName: doc.fileName,
        title: doc.label,
      );
}

class _FilterChips extends StatelessWidget {
  const _FilterChips({required this.value, required this.onChanged});

  final _OfferFilter value;
  final ValueChanged<_OfferFilter> onChanged;

  static const _labels = {
    _OfferFilter.all: 'Semua',
    _OfferFilter.waiting: 'Menunggu',
    _OfferFilter.accepted: 'Disetujui',
    _OfferFilter.rejected: 'Ditolak',
    _OfferFilter.received: 'Diterima',
  };

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final e in _labels.entries)
          ChoiceChip(
            label: Text(e.value),
            selected: value == e.key,
            onSelected: (_) => onChanged(e.key),
            showCheckmark: false,
            selectedColor: AppColors.primary,
            backgroundColor: AppColors.primaryLight,
            side: BorderSide.none,
            labelStyle: TextStyle(
              fontWeight: FontWeight.w600,
              color: value == e.key ? Colors.white : AppColors.textPrimary,
            ),
          ),
      ],
    );
  }
}

class _NeedFilterChips extends StatelessWidget {
  const _NeedFilterChips({
    required this.needs,
    required this.counts,
    required this.selectedNeedId,
    required this.onChanged,
  });

  final List<GoodsNeed> needs;
  final Map<String, int> counts;
  final String? selectedNeedId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        ChoiceChip(
          label: const Text('Semua barang'),
          selected: selectedNeedId == null,
          onSelected: (_) => onChanged(null),
          showCheckmark: false,
          selectedColor: AppColors.primary,
          backgroundColor: AppColors.primaryLight,
          side: BorderSide.none,
          labelStyle: TextStyle(
            fontWeight: FontWeight.w600,
            color: selectedNeedId == null
                ? Colors.white
                : AppColors.textPrimary,
          ),
        ),
        for (final n in needs)
          ChoiceChip(
            label: Text('${n.itemName} (${counts[n.id] ?? 0})'),
            selected: selectedNeedId == n.id,
            onSelected: (_) => onChanged(n.id),
            showCheckmark: false,
            selectedColor: AppColors.primary,
            backgroundColor: AppColors.primaryLight,
            side: BorderSide.none,
            labelStyle: TextStyle(
              fontWeight: FontWeight.w600,
              color: selectedNeedId == n.id
                  ? Colors.white
                  : AppColors.textPrimary,
            ),
          ),
      ],
    );
  }
}

/// Kartu satu tawaran di daftar S06.05.
class _OfferCard extends StatelessWidget {
  const _OfferCard({
    required this.campaign,
    required this.offer,
    required this.need,
    required this.onReview,
    required this.onReceive,
  });

  final Campaign campaign;
  final GoodsOffer offer;
  final GoodsNeed? need;
  final VoidCallback onReview;
  final VoidCallback onReceive;

  @override
  Widget build(BuildContext context) {
    final c = campaign;
    final o = offer;
    final h = o.handover;
    final isCampaignActionable =
        c.status == CampaignStatus.active ||
        c.status == CampaignStatus.completed;
    final isCampaignOpenForApproval =
        c.isActive &&
        (c.deadline == null || c.deadline!.isAfter(DateTime.now()));
    final canReject = GoodsPolicy.canRejectOffer(
      campaignStatus: c.status,
      offer: o,
    );
    final canSchedule = GoodsPolicy.canScheduleHandover(
      campaignStatus: c.status,
      offer: o,
    );
    final canConfirm = GoodsPolicy.canConfirmReceipt(
      campaignStatus: c.status,
      offer: o,
      need: need,
    );
    final color = switch (o.status) {
      GoodsOfferStatus.rejected ||
      GoodsOfferStatus.cancelled => AppColors.danger,
      GoodsOfferStatus.received => AppColors.success,
      _ => AppColors.primary,
    };
    return InfoCard(
      overline: o.statusLabel,
      overlineColor: color,
      title: '${o.donorLabel} · ${o.quantity} ${o.unit}',
      titleSize: 17,
      children: [
        CardText(joinLabel([o.itemName, o.itemCondition])),
        if (need != null)
          CardText('Untuk kebutuhan: ${need!.itemName}', muted: true),
        if ((o.message ?? '').isNotEmpty)
          CardText('Pesan: ${o.message}', muted: true),
        if (o.status == GoodsOfferStatus.rejected &&
            (o.rejectionReason ?? '').isNotEmpty)
          CardText('Alasan: ${o.rejectionReason}', muted: true),
        if (h != null && o.status != GoodsOfferStatus.received) ...[
          CardText('Serah terima: ${h.location}'),
          CardText(formatDateTime(h.scheduledAt), muted: true),
        ],
        if (o.status == GoodsOfferStatus.received)
          CardText('Diterima ${formatDateTime(h?.receivedAt)}', muted: true),
        if (o.status == GoodsOfferStatus.offered && canReject)
          CardButton(
            label: isCampaignOpenForApproval
                ? 'Tinjau Tawaran'
                : 'Tolak Tawaran',
            onPressed: onReview,
          )
        else if (o.status == GoodsOfferStatus.accepted &&
            h == null &&
            canSchedule)
          CardButton(label: 'Atur Jadwal Serah Terima', onPressed: onReview)
        else if (o.status == GoodsOfferStatus.accepted && h != null) ...[
          if (canConfirm)
            CardButton(label: 'Tandai Diterima', onPressed: onReceive)
          else if (isCampaignActionable &&
              need != null &&
              o.quantity > need!.remaining)
            CardText(
              'Melebihi sisa target (${need!.remaining} ${need!.unit})',
              muted: true,
              color: AppColors.danger,
            ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------

/// S06.06 "Tinjau Tawaran Barang": terima/tolak, lalu jadwal serah terima.
/// Jika tawaran sudah diterima tetapi belum dijadwalkan, hanya bagian jadwal yang tampil.
class _OfferReviewPage extends StatefulWidget {
  const _OfferReviewPage({
    required this.campaign,
    required this.offer,
    this.need,
  });

  final Campaign campaign;
  final GoodsOffer offer;
  final GoodsNeed? need;

  @override
  State<_OfferReviewPage> createState() => _OfferReviewPageState();
}

class _OfferReviewPageState extends State<_OfferReviewPage> {
  final _formKey = GlobalKey<FormState>();
  final _reasonKey = GlobalKey();
  final _reason = TextEditingController();
  final _approvedQty = TextEditingController();
  final _location = TextEditingController();
  final _notes = TextEditingController();
  late bool _approve;
  DateTime? _schedule;
  bool _saving = false;
  late final Future<List<String?>> _photos = Future.wait(
    widget.offer.photoPaths.map(GoodsService.photoUrl),
  );

  bool get _alreadyAccepted => widget.offer.status == GoodsOfferStatus.accepted;

  int get _maxApprovableQty => GoodsPolicy.maxApprovableQuantity(
    campaignStatus: widget.campaign.status,
    deadline: widget.campaign.deadline,
    offer: widget.offer,
    need: widget.need,
  );

  bool get _canApproveAny => _maxApprovableQty > 0;

  bool get _requiresPartialAdjustment =>
      _canApproveAny && _maxApprovableQty < widget.offer.quantity;

  int? get _parsedApprovedQty => int.tryParse(_approvedQty.text.trim());

  bool get _canReject => GoodsPolicy.canRejectOffer(
    campaignStatus: widget.campaign.status,
    offer: widget.offer,
  );

  bool get _canSchedule => GoodsPolicy.canScheduleHandover(
    campaignStatus: widget.campaign.status,
    offer: widget.offer,
  );

  @override
  void initState() {
    super.initState();
    _approve = _canApproveAny;
    if (_requiresPartialAdjustment) {
      _approvedQty.text = '$_maxApprovableQty';
    }
    if (!_alreadyAccepted && !_canApproveAny) {
      final need = widget.need;
      _reason.text = need != null && need.remainingForApproval <= 0
          ? 'Kuota kebutuhan ${need.itemName} sudah terpenuhi.'
          : 'Kampanye sudah selesai atau melewati tenggat.';
    }
  }

  String _cannotApproveReason() {
    final c = widget.campaign;
    final o = widget.offer;
    final need = widget.need;
    if (!c.isActive ||
        (c.deadline != null && !c.deadline!.isAfter(DateTime.now()))) {
      return 'Kampanye sudah selesai atau melewati tenggat; tawaran baru tidak dapat disetujui.';
    }
    if (need != null && o.quantity > need.remainingForApproval) {
      return 'Tawaran (${o.quantity} ${o.unit}) melebihi sisa kuota (${need.remainingForApproval} ${need.unit}).';
    }
    return 'Tawaran tidak dapat disetujui pada status kampanye saat ini.';
  }

  @override
  void dispose() {
    _reason.dispose();
    _approvedQty.dispose();
    _location.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final deadline = widget.campaign.deadline;
    final date = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 90)),
      helpText: 'Tanggal serah terima',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 10, minute: 0),
    );
    if (time == null || !mounted) return;
    final picked = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (picked.isBefore(now)) {
      showSnack(context, 'Pilih waktu yang belum lewat');
      return;
    }
    if (deadline != null &&
        picked.isAfter(deadline.add(const Duration(days: 30)))) {
      showSnack(context, 'Jadwal terlalu jauh dari tenggat kampanye');
      return;
    }
    setState(() => _schedule = picked);
  }

  Future<void> _save() async {
    if (_saving) return;
    final canApprove = _canApproveAny;
    final requiresPartial = _requiresPartialAdjustment;
    final approve = _alreadyAccepted || (canApprove && _approve);
    if (!_alreadyAccepted && _approve && !canApprove) {
      setState(() => _approve = false);
      showSnack(context, _cannotApproveReason());
      return;
    }
    if (!_alreadyAccepted && !approve && !_canReject) {
      showSnack(
        context,
        'Tawaran tidak dapat diproses pada status kampanye saat ini.',
      );
      return;
    }
    if (_alreadyAccepted && !_canSchedule) {
      showSnack(
        context,
        'Jadwal serah terima tidak dapat diatur pada status kampanye saat ini.',
      );
      return;
    }
    final valid = _formKey.currentState!.validate();
    if (!approve && _reason.text.trim().isEmpty) {
      final reasonContext = _reasonKey.currentContext;
      if (reasonContext == null) {
        showSnack(context, 'Alasan wajib diisi');
      } else {
        await Scrollable.ensureVisible(reasonContext, alignment: 0.5);
      }
      return;
    }
    if (!valid) return;
    final approvedQty = requiresPartial
        ? (_parsedApprovedQty ?? 0)
        : widget.offer.quantity;
    if (!_alreadyAccepted &&
        approve &&
        !GoodsPolicy.canApproveOfferWithQuantity(
          campaignStatus: widget.campaign.status,
          deadline: widget.campaign.deadline,
          offer: widget.offer,
          approvedQuantity: approvedQty,
          need: widget.need,
        )) {
      showSnack(
        context,
        'Jumlah yang disetujui harus antara 1 dan $_maxApprovableQty ${widget.offer.unit}.',
      );
      return;
    }
    if (approve && _schedule == null) {
      showSnack(context, 'Pilih jadwal serah terima');
      return;
    }
    setState(() => _saving = true);
    try {
      if (!_alreadyAccepted) {
        await GoodsService.reviewOffer(
          widget.offer.id,
          approve: approve,
          reason: _reason.text,
          approvedQuantity: approve && requiresPartial ? approvedQty : null,
        );
      }
      if (approve) {
        await GoodsService.scheduleHandover(
          widget.offer.id,
          location: _location.text,
          scheduledAt: _schedule!,
          notes: _notes.text,
        );
      }
      if (!mounted) return;
      final isAdjusted = !_alreadyAccepted && approve && requiresPartial;
      showSnack(
        context,
        !approve
            ? 'Tawaran ditolak.'
            : isAdjusted
            ? 'Tawaran disetujui sebanyak $approvedQty ${widget.offer.unit} dan dijadwalkan.'
            : 'Tawaran diterima dan dijadwalkan.',
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        showSnack(context, friendlyError(e));
        // Keputusan mungkin sudah tersimpan walau jadwal gagal: muat ulang daftar saat kembali.
        if (!_alreadyAccepted && approve) Navigator.pop(context, true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.offer;
    final need = widget.need;
    final canApprove = _canApproveAny;
    final requiresPartial = _requiresPartialAdjustment;
    final effectiveApprove = canApprove && _approve;
    final approve = _alreadyAccepted || effectiveApprove;
    final canSubmit = _alreadyAccepted
        ? _canSchedule
        : (effectiveApprove ? canApprove : _canReject);
    return Form(
      key: _formKey,
      child: ItsPage(
        title: _alreadyAccepted
            ? 'Jadwal Serah Terima'
            : 'Tinjau Tawaran Barang',
        bottom: PrimaryButton(
          label: _alreadyAccepted
              ? 'Simpan Jadwal'
              : approve
              ? (requiresPartial
                    ? 'Terima ${_parsedApprovedQty ?? _maxApprovableQty} ${o.unit}'
                    : 'Terima Tawaran')
              : 'Tolak Tawaran',
          color: approve ? null : AppColors.danger,
          isLoading: _saving,
          onPressed: canSubmit ? _save : null,
        ),
        children: [
          InfoCard(
            title: '${o.donorLabel} · ${o.quantity} ${o.unit}',
            children: [
              CardText(widget.campaign.title),
              CardText('Barang: ${o.itemName}'),
              CardText('Kondisi: ${o.itemCondition}'),
              if ((o.itemDescription ?? '').isNotEmpty)
                CardText('Keterangan: ${o.itemDescription}'),
              if ((o.message ?? '').isNotEmpty)
                CardText('Catatan: ${o.message}'),
              if (need != null)
                CardText(
                  'Kuota kebutuhan: ${need.receivedQuantity} diterima, '
                  '${need.acceptedQuantity} disetujui/dijadwalkan · '
                  'sisa kuota ${need.remainingForApproval} dari ${need.targetQuantity} ${need.unit}',
                  muted: true,
                ),
            ],
          ),
          InfoCard(
            title: 'Dokumentasi barang',
            children: [
              if (o.photoPaths.isEmpty)
                const CardText(
                  'Belum ada foto yang dapat ditampilkan.',
                  muted: true,
                )
              else
                FutureBuilder<List<String?>>(
                  future: _photos,
                  builder: (context, snap) {
                    final urls = (snap.data ?? const <String?>[])
                        .whereType<String>()
                        .toList();
                    if (snap.connectionState != ConnectionState.done) {
                      return const LinearProgressIndicator();
                    }
                    if (urls.isEmpty) {
                      return CardText(
                        '${o.photoPaths.length} foto dilampirkan.',
                        muted: true,
                      );
                    }
                    return SizedBox(
                      height: 96,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: urls.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, i) => TappableImagePreview(
                          onTap: () => ImagePreviewDialog.showNetwork(
                            context,
                            urls[i],
                            title: 'Foto dokumentasi barang ${i + 1}',
                          ),
                          child: Image.network(
                            urls[i],
                            width: 96,
                            height: 96,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              const CardText(
                'Foto aktual ditampilkan dari lampiran tawaran. Tawaran tanpa foto tidak dapat diterima.',
                muted: true,
              ),
            ],
          ),
          if (!_alreadyAccepted)
            InfoCard(
              title: 'Keputusan penggalang',
              children: [
                if (!canApprove)
                  CardText(_cannotApproveReason(), color: AppColors.danger),
                const FieldLabel('Keputusan'),
                DropdownButtonFormField<bool>(
                  key: ValueKey(canApprove),
                  initialValue: effectiveApprove,
                  items: [
                    if (canApprove)
                      const DropdownMenuItem(
                        value: true,
                        child: Text('Terima'),
                      ),
                    const DropdownMenuItem(value: false, child: Text('Tolak')),
                  ],
                  onChanged: (_saving || !canApprove)
                      ? null
                      : (v) => setState(() => _approve = v ?? false),
                ),
                if (effectiveApprove && requiresPartial) ...[
                  const SizedBox(height: 10),
                  CardText(
                    'Tawaran (${o.quantity} ${o.unit}) melebihi sisa kuota (${need!.remainingForApproval} ${o.unit}). '
                    'Anda dapat menyetujui maksimal $_maxApprovableQty ${o.unit} tanpa meminta donatur mengajukan ulang.',
                    color: AppColors.warning,
                  ),
                  FieldLabel('Jumlah yang disetujui (${o.unit})'),
                  TextFormField(
                    controller: _approvedQty,
                    enabled: !_saving,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      hintText: '$_maxApprovableQty',
                      suffixText: o.unit,
                    ),
                    onChanged: (_) => setState(() {}),
                    validator: (v) {
                      if (!effectiveApprove || !requiresPartial) return null;
                      final raw = (v ?? '').trim();
                      if (raw.isEmpty) {
                        return 'Jumlah yang disetujui wajib diisi';
                      }
                      final qty = int.tryParse(raw);
                      if (qty == null || qty < 1) {
                        return 'Jumlah minimal 1 ${o.unit}';
                      }
                      if (qty > _maxApprovableQty) {
                        return 'Maksimal $_maxApprovableQty ${o.unit} sesuai sisa kuota';
                      }
                      return null;
                    },
                  ),
                ],
                if (!effectiveApprove) ...[
                  const FieldLabel('Alasan penolakan'),
                  TextFormField(
                    key: _reasonKey,
                    controller: _reason,
                    enabled: !_saving,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      hintText: 'Isi alasan jika tawaran ditolak.',
                    ),
                    validator: (v) =>
                        !effectiveApprove && (v == null || v.trim().isEmpty)
                        ? 'Alasan wajib diisi'
                        : null,
                  ),
                ],
              ],
            ),
          if (approve)
            InfoCard(
              title: _alreadyAccepted
                  ? 'Atur jadwal'
                  : 'Jadwal setelah disetujui',
              children: [
                const FieldLabel('Lokasi serah terima'),
                TextFormField(
                  controller: _location,
                  enabled: !_saving,
                  decoration: const InputDecoration(
                    hintText: 'Titik pengumpulan kampus ITS',
                  ),
                  validator: (v) => approve && (v == null || v.trim().isEmpty)
                      ? 'Wajib diisi'
                      : null,
                ),
                const FieldLabel('Jadwal'),
                InkWell(
                  onTap: _saving ? null : _pickSchedule,
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      suffixIcon: Icon(Icons.event),
                    ),
                    child: Text(
                      _schedule == null
                          ? 'Pilih tanggal dan jam'
                          : '${formatDateTime(_schedule)} WIB',
                      style: TextStyle(
                        color: _schedule == null
                            ? AppColors.textSecondary
                            : AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
                const FieldLabel('Catatan untuk donatur (opsional)'),
                TextFormField(
                  controller: _notes,
                  maxLines: 2,
                  enabled: !_saving,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

/// S06.08 "Konfirmasi Penerimaan" = tombol "Tandai diterima".
/// Bukti foto wajib (constraint goods_handovers: received_at butuh receipt_photo_path).
class _ReceiptPage extends StatefulWidget {
  const _ReceiptPage({
    required this.campaign,
    required this.offer,
    this.need,
  });

  final Campaign campaign;
  final GoodsOffer offer;
  final GoodsNeed? need;

  @override
  State<_ReceiptPage> createState() => _ReceiptPageState();
}

class _ReceiptPageState extends State<_ReceiptPage> {
  PickedFile? _photo;
  bool _saving = false;

  bool get _canConfirm => GoodsPolicy.canConfirmReceipt(
    campaignStatus: widget.campaign.status,
    offer: widget.offer,
    need: widget.need,
  );

  String _cannotConfirmReason() {
    final need = widget.need;
    if (need != null && widget.offer.quantity > need.remaining) {
      return 'Jumlah tawaran (${widget.offer.quantity} ${widget.offer.unit}) melebihi sisa target (${need.remaining} ${need.unit}).';
    }
    return 'Penerimaan barang tidak dapat dikonfirmasi pada status kampanye saat ini.';
  }

  Future<void> _pickPhoto() async {
    try {
      final file = await FilePickService.pickImage();
      if (file != null && mounted) setState(() => _photo = file);
    } catch (e) {
      if (mounted) {
        showSnack(context, e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _confirm() async {
    if (_saving) return;
    if (!_canConfirm) {
      showSnack(context, _cannotConfirmReason());
      return;
    }
    final photo = _photo;
    if (photo == null) {
      showSnack(context, 'Lampirkan foto barang yang telah diterima');
      return;
    }
    setState(() => _saving = true);
    try {
      await GoodsService.confirmReceipt(widget.offer, photo);
      if (!mounted) return;
      showSnack(
        context,
        'Barang dicatat diterima. Progres kebutuhan diperbarui.',
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.offer;
    final h = o.handover;
    final need = widget.need;
    final canConfirm = _canConfirm;
    return ItsPage(
      title: 'Konfirmasi Penerimaan',
      bottom: PrimaryButton(
        label: 'Konfirmasi Barang Diterima',
        isLoading: _saving,
        onPressed: canConfirm ? _confirm : null,
      ),
      children: [
        InfoCard(
          overline: 'Penggalang kampanye',
          title: widget.campaign.title,
          children: [
            CardText('Tawaran ${o.donorLabel} · ${o.itemName}'),
            CardText('Jumlah ditawarkan: ${o.quantity} ${o.unit}'),
            if (need != null)
              CardText(
                'Sisa target kebutuhan: ${need.remaining} dari ${need.targetQuantity} ${need.unit}',
                muted: true,
              ),
            if (h != null)
              CardText(
                'Serah terima: ${h.location}, ${formatDateTime(h.scheduledAt)}',
                muted: true,
              ),
            if (!canConfirm)
              CardText(_cannotConfirmReason(), color: AppColors.danger),
          ],
        ),
        InfoCard(
          title: 'Barang diterima',
          children: [
            CardText(
              'Jumlah diterima: ${o.quantity} ${o.unit} (sesuai tawaran)',
            ),
            const SizedBox(height: 8),
            UploadTile(
              title: 'Bukti penerimaan',
              caption: 'Lampirkan foto barang yang telah diterima.',
              onTap: _pickPhoto,
              files: [
                if (_photo != null)
                  (
                    name: _photo!.name,
                    onRemove: () => setState(() => _photo = null),
                  ),
              ],
            ),
            if (_photo != null) ...[
              const SizedBox(height: 8),
              TappableImagePreview(
                onTap: () => ImagePreviewDialog.showMemory(
                  context,
                  _photo!.bytes,
                  title: 'Pratinjau bukti penerimaan',
                ),
                child: Image.memory(
                  _photo!.bytes,
                  height: 140,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
            ],
          ],
        ),
        const InfoCard(
          title: 'Konfirmasi penggalang',
          children: [
            CardText(
              'Konfirmasi mencatat penerimaan dan memperbarui jumlah barang terkumpul.',
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------

/// Daftar kebutuhan barang (nama, jumlah, satuan, progres). Dipakai di
/// halaman Tinjau Kampanye admin (S04.03 "Rincian kebutuhan").
class GoodsNeedsList extends StatefulWidget {
  const GoodsNeedsList({
    super.key,
    required this.campaignId,
    this.showProgress = false,
  });

  final String campaignId;
  final bool showProgress;

  @override
  State<GoodsNeedsList> createState() => _GoodsNeedsListState();
}

class _GoodsNeedsListState extends State<GoodsNeedsList> {
  late Future<List<GoodsNeed>> _future = GoodsService.fetchNeeds(
    widget.campaignId,
  );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<GoodsNeed>>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return ErrorRetry(
            error: snap.error!,
            onRetry: () => setState(() {
              _future = GoodsService.fetchNeeds(widget.campaignId);
            }),
          );
        }
        if (snap.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
        }
        final needs = snap.data!;
        if (needs.isEmpty) {
          return const CardText('Belum ada kebutuhan barang.', muted: true);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final n in needs) ...[
              CardText(
                widget.showProgress
                    ? '${n.itemName}: ${n.receivedQuantity}/${n.targetQuantity} ${n.unit}'
                    : '${n.itemName} — ${n.targetQuantity} ${n.unit}',
                bold: true,
              ),
              if ((n.description ?? '').isNotEmpty)
                CardText(n.description!, muted: true),
            ],
          ],
        );
      },
    );
  }
}
