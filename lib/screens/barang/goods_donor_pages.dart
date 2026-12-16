import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/services/file_pick_service.dart';
import 'package:itsbisa/services/goods_donor_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/image_preview_dialog.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/primary_button.dart';
import 'package:itsbisa/widgets/refresh_visible_page.dart';
import 'package:itsbisa/widgets/status_chip.dart';

// Milik Thoriq (donasi barang sisi donatur, F15/F08).
// Mengikuti Figma S06.02 "Tawarkan Barang" dan S06.04 "Detail Tawaran".

/// Warna label status tawaran barang.
StatusTone goodsOfferTone(String status) => switch (status) {
  GoodsOfferStatus.offered => StatusTone.warning,
  GoodsOfferStatus.accepted => StatusTone.info,
  GoodsOfferStatus.received => StatusTone.success,
  GoodsOfferStatus.rejected => StatusTone.danger,
  _ => StatusTone.neutral,
};

Color _offerOverlineColor(String status) => switch (status) {
  GoodsOfferStatus.received => AppColors.success,
  GoodsOfferStatus.rejected || GoodsOfferStatus.cancelled => AppColors.danger,
  GoodsOfferStatus.offered => AppColors.warning,
  _ => AppColors.primary,
};

String _shortOfferRef(String id) {
  final head = id.split('-').first;
  return 'BRG-${head.toUpperCase()}';
}

/// S06.02 "Tawarkan Barang": form tawaran barang donatur sesuai Figma.
class GoodsOfferPage extends StatefulWidget {
  const GoodsOfferPage({super.key, required this.campaign});

  final Campaign campaign;

  @override
  State<GoodsOfferPage> createState() => _GoodsOfferPageState();
}

class _GoodsOfferPageState extends State<GoodsOfferPage> {
  static const _maxPhotos = 5;
  static const _conditions = ['Layak pakai', 'Baru', 'Bekas layak pakai'];

  final _formKey = GlobalKey<FormState>();
  final _qty = TextEditingController();
  final _note = TextEditingController();
  late Future<List<GoodsNeed>> _needs = GoodsDonorService.fetchNeeds(
    widget.campaign.id,
  );
  String? _needId;
  String _condition = _conditions.first;
  final List<PickedFile> _photos = [];
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _qty.dispose();
    _note.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _needs = GoodsDonorService.fetchNeeds(widget.campaign.id);
    });
  }

  Future<void> _pickPhoto() async {
    if (_photos.length >= _maxPhotos) {
      showSnack(context, 'Maksimal $_maxPhotos foto barang');
      return;
    }
    try {
      final file = await FilePickService.pickImage();
      if (file != null && mounted) {
        setState(() {
          _photos.add(file);
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        showSnack(context, e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  bool get _isCampaignOpen =>
      widget.campaign.isActive &&
      (widget.campaign.deadline == null ||
          widget.campaign.deadline!.isAfter(DateTime.now()));

  Future<void> _submit(List<GoodsNeed> openNeeds) async {
    if (_submitting) return;
    if (!_isCampaignOpen) {
      setState(
        () => _error =
            'Kampanye ini sudah berakhir atau melewati tenggat sehingga tidak lagi menerima tawaran barang.',
      );
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    final selectedId = _needId ?? openNeeds.firstOrNull?.id;
    final need = openNeeds.where((n) => n.id == selectedId).firstOrNull;
    if (need == null) {
      setState(() => _error = 'Pilih kebutuhan yang ingin Anda bantu.');
      return;
    }
    if (_photos.isEmpty) {
      setState(
        () => _error = 'Lampirkan minimal satu foto kondisi barang Anda.',
      );
      return;
    }
    final qty = int.tryParse(_qty.text.trim()) ?? 0;

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final id = await GoodsDonorService.submitOffer(
        campaignId: widget.campaign.id,
        needId: need.id,
        quantity: qty,
        itemCondition: _condition,
        note: _note.text,
        photos: List.of(_photos),
      );
      if (!mounted) return;
      if (id.isEmpty) {
        showSnack(context, 'Tawaran barang berhasil dikirim.');
        Navigator.pop(context, true);
      } else {
        Navigator.pushReplacementNamed(
          context,
          AppRoutes.goodsOfferDetail,
          arguments: id,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<GoodsNeed>>(
      future: _needs,
      builder: (context, snap) {
        if (snap.hasError) {
          return ItsPage(
            title: 'Tawarkan Barang',
            onRefresh: () async => _reload(),
            children: [ErrorRetry(error: snap.error!, onRetry: _reload)],
          );
        }
        final needs = snap.data;
        if (needs == null) {
          return const ItsPage(
            title: 'Tawarkan Barang',
            children: [
              Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
          );
        }

        final isOpen = _isCampaignOpen;
        final open = needs.where((n) => n.remainingForApproval > 0).toList();
        final activeNeedId = open.any((n) => n.id == _needId)
            ? _needId
            : open.firstOrNull?.id;
        final selected = open.where((n) => n.id == activeNeedId).firstOrNull;

        return Form(
          key: _formKey,
          child: ItsPage(
            title: 'Tawarkan Barang',
            bottom: PrimaryButton(
              label: 'Kirim Tawaran',
              isLoading: _submitting,
              onPressed: (!isOpen || open.isEmpty) ? null : () => _submit(open),
            ),
            children: [
              InfoCard(
                overline: joinLabel(['Barang', widget.campaign.statusLabel]),
                title: widget.campaign.title,
                children: const [
                  CardText(
                    'Pilih kebutuhan yang dapat Anda bantu.',
                    muted: true,
                  ),
                ],
              ),
              InfoCard(
                title: 'Rincian tawaran',
                titleSize: 16,
                children: [
                  if (!isOpen)
                    const CardText(
                      'Kampanye ini sudah berakhir atau melewati tenggat sehingga tidak lagi menerima tawaran barang.',
                      color: AppColors.danger,
                    )
                  else if (open.isEmpty)
                    const CardText(
                      'Semua kebutuhan barang telah terpenuhi atau sedang dalam proses serah terima. Terima kasih!',
                      muted: true,
                    )
                  else ...[
                    const FieldLabel('Kebutuhan yang dibantu'),
                    DropdownButtonFormField<String>(
                      initialValue: activeNeedId,
                      isExpanded: true,
                      items: [
                        for (final n in open)
                          DropdownMenuItem(
                            value: n.id,
                            child: Text(
                              '${n.itemName} · Tersisa ${n.remainingForApproval} ${n.unit}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (val) => setState(() => _needId = val),
                      validator: (v) =>
                          v == null ? 'Pilih kebutuhan barang' : null,
                    ),
                    if (selected != null && selected.acceptedQuantity > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: CardText(
                          '${selected.acceptedQuantity} ${selected.unit} sedang diproses · '
                          'sisa kuota ${selected.remainingForApproval} ${selected.unit}',
                          muted: true,
                        ),
                      ),
                    const FieldLabel('Jumlah'),
                    TextFormField(
                      controller: _qty,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        hintText: selected == null
                            ? '0'
                            : 'Maks. ${selected.remainingForApproval}',
                        suffixText: selected?.unit,
                      ),
                      validator: (v) {
                        final qty = int.tryParse((v ?? '').trim());
                        if (qty == null || qty <= 0) {
                          return 'Isi jumlah lebih dari 0';
                        }
                        if (selected != null &&
                            qty > selected.remainingForApproval) {
                          return 'Melebihi sisa kuota (${selected.remainingForApproval} ${selected.unit})';
                        }
                        return null;
                      },
                    ),
                    const FieldLabel('Kondisi barang'),
                    DropdownButtonFormField<String>(
                      initialValue: _condition,
                      isExpanded: true,
                      items: [
                        for (final c in _conditions)
                          DropdownMenuItem(
                            value: c,
                            child: Text(c, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _condition = v);
                      },
                    ),
                    const FieldLabel('Keterangan (opsional)'),
                    TextFormField(
                      controller: _note,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        hintText: 'Jelaskan kondisi dan detail barang.',
                      ),
                    ),
                    const SizedBox(height: 12),
                    UploadTile(
                      title: 'Foto barang',
                      caption:
                          'Tampilkan kondisi barang yang Anda tawarkan (maks. $_maxPhotos foto).',
                      onTap: _pickPhoto,
                      files: [
                        for (var i = 0; i < _photos.length; i++)
                          (
                            name: _photos[i].name,
                            onRemove: () => setState(() => _photos.removeAt(i)),
                          ),
                      ],
                    ),
                    if (_photos.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 88,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _photos.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, i) => TappableImagePreview(
                            onTap: () => ImagePreviewDialog.showMemory(
                              context,
                              _photos[i].bytes,
                              title: 'Foto barang ${i + 1}',
                            ),
                            child: Image.memory(
                              _photos[i].bytes,
                              width: 88,
                              height: 88,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
              if (_error != null)
                InfoCard(
                  overline: 'Periksa kembali',
                  overlineColor: AppColors.danger,
                  children: [CardText(_error!, color: AppColors.danger)],
                ),
              const InfoCard(
                title: 'Setelah mengirim',
                titleSize: 16,
                children: [
                  CardText(
                    'Penggalang meninjau tawaran terlebih dahulu. Jadwal serah terima '
                    'diatur setelah tawaran disetujui.',
                    muted: true,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------

class _OfferDetailBundle {
  const _OfferDetailBundle({
    required this.offer,
    this.campaign,
    this.photoUrls = const [],
    this.receiptPhotoUrl,
  });

  final GoodsOffer offer;
  final Campaign? campaign;
  final List<String> photoUrls;
  final String? receiptPhotoUrl;
}

/// S06.04 "Detail Tawaran": status tawaran, jadwal serah terima, perjalanan, dan kampanye terkait.
class GoodsOfferDetailPage extends StatefulWidget {
  const GoodsOfferDetailPage({super.key, required this.offerId});

  final String offerId;

  @override
  State<GoodsOfferDetailPage> createState() => _GoodsOfferDetailPageState();
}

class _GoodsOfferDetailPageState extends State<GoodsOfferDetailPage>
    with RefreshVisiblePage<GoodsOfferDetailPage> {
  @override
  List<String> get refreshTables => const [
    'goods_donations',
    'goods_handovers',
    'campaigns',
  ];

  @override
  Map<String, String> get refreshRowFilters => {
    'goods_donations': widget.offerId,
  };

  @override
  Future<void> refreshVisibleData() => _refresh();

  late Future<_OfferDetailBundle?> _future = _load();

  Future<_OfferDetailBundle?> _load() async {
    final offer = await GoodsDonorService.fetchOffer(widget.offerId);
    if (offer == null) return null;

    final campaignFuture = GoodsDonorService.fetchCampaign(offer.campaignId);
    final photoFutures = offer.photoPaths.map(GoodsDonorService.offerPhotoUrl);
    final receiptPath = offer.handover?.receiptPhotoPath ?? '';
    final receiptFuture = receiptPath.isNotEmpty
        ? GoodsDonorService.handoverReceiptUrl(receiptPath)
        : Future.value(null);

    final campaign = await campaignFuture;
    final photoResults = await Future.wait(photoFutures);
    final receiptUrl = await receiptFuture;

    return _OfferDetailBundle(
      offer: offer,
      campaign: campaign,
      photoUrls: photoResults.whereType<String>().toList(),
      receiptPhotoUrl: receiptUrl,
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

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_OfferDetailBundle?>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return ItsPage(
            title: 'Detail Tawaran',
            onRefresh: _refresh,
            children: [ErrorRetry(error: snap.error!, onRetry: _refresh)],
          );
        }
        if (snap.connectionState != ConnectionState.done && !snap.hasData) {
          return const ItsPage(
            title: 'Detail Tawaran',
            children: [
              Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
          );
        }
        final bundle = snap.data;
        if (bundle == null) {
          return ItsPage(
            title: 'Detail Tawaran',
            onRefresh: _refresh,
            children: const [
              EmptyState(
                icon: Icons.inventory_2_outlined,
                message: 'Tawaran tidak ditemukan.',
              ),
            ],
          );
        }

        final o = bundle.offer;
        final h = o.handover;
        return ItsPage(
          title: 'Detail Tawaran',
          onRefresh: _refresh,
          children: [
            InfoCard(
              overline: o.statusLabel,
              overlineColor: _offerOverlineColor(o.status),
              children: [
                AmountText(
                  '${formatThousands(o.quantity)} ${o.unit} ${o.itemName}',
                ),
                if (o.campaignTitle.isNotEmpty)
                  CardText(o.campaignTitle, bold: true),
                CardText(
                  'Ref ${_shortOfferRef(o.id)} · Kondisi: ${o.itemCondition.isEmpty ? '-' : o.itemCondition}',
                  muted: true,
                ),
                CardText(
                  'Diajukan ${formatDateTime(o.createdAt)}',
                  muted: true,
                ),
                if ((o.note ?? '').isNotEmpty)
                  CardText('Keterangan: ${o.note}'),
                if (o.status == GoodsOfferStatus.rejected &&
                    (o.rejectionReason ?? '').isNotEmpty)
                  CardText(
                    'Alasan ditolak: ${o.rejectionReason}',
                    color: AppColors.danger,
                  ),
                if (bundle.photoUrls.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 92,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: bundle.photoUrls.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, i) => TappableImagePreview(
                        onTap: () => ImagePreviewDialog.showNetwork(
                          context,
                          bundle.photoUrls[i],
                          title: 'Foto barang ${i + 1}',
                        ),
                        child: Image.network(
                          bundle.photoUrls[i],
                          width: 92,
                          height: 92,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            width: 92,
                            height: 92,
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
              ],
            ),
            if (h != null)
              InfoCard(
                title: 'Serah terima',
                titleSize: 16,
                children: [
                  if (h.scheduledAt != null)
                    CardText(
                      '${formatDateTime(h.scheduledAt)} WIB',
                      bold: true,
                    ),
                  if (h.location.isNotEmpty) CardText(h.location),
                  if ((h.notes ?? '').isNotEmpty)
                    CardText(h.notes!, muted: true),
                  if (h.receivedAt != null)
                    CardText(
                      'Diterima pada ${formatDateTime(h.receivedAt)} WIB',
                      color: AppColors.success,
                    )
                  else
                    const CardText(
                      'Lokasi dan jadwal serah terima dari penggalang.',
                      muted: true,
                    ),
                  if ((bundle.receiptPhotoUrl ?? '').isNotEmpty) ...[
                    const SizedBox(height: 10),
                    TappableImagePreview(
                      onTap: () => ImagePreviewDialog.showNetwork(
                        context,
                        bundle.receiptPhotoUrl!,
                        title: 'Bukti serah terima barang',
                      ),
                      child: Image.network(
                        bundle.receiptPhotoUrl!,
                        height: 140,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ],
                ],
              ),
            const InfoCard(
              title: 'Perjalanan tawaran',
              titleSize: 16,
              children: [
                CardText(
                  'Tawaran dikirim → Disetujui → Dijadwalkan → Diterima',
                  bold: true,
                ),
                CardText(
                  'Jumlah terkumpul baru bertambah setelah penggalang '
                  'mengonfirmasi penerimaan.',
                  muted: true,
                ),
              ],
            ),
            if (bundle.campaign != null)
              InfoCard(
                title: 'Kampanye terkait',
                titleSize: 16,
                children: [
                  CardText(bundle.campaign!.title, muted: true),
                  CardButton(
                    label: 'Lihat Kampanye',
                    onPressed: () => Navigator.pushNamed(
                      context,
                      AppRoutes.campaignDetail,
                      arguments: bundle.campaign,
                    ),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}
