import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/services/goods_donor_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/primary_button.dart';
import 'package:itsbisa/widgets/status_chip.dart';

// Milik Thoriq (donasi barang sisi donatur, F15).

/// Warna label status tawaran barang.
StatusTone goodsOfferTone(String status) => switch (status) {
  GoodsOfferStatus.offered => StatusTone.warning,
  GoodsOfferStatus.accepted => StatusTone.info,
  GoodsOfferStatus.received => StatusTone.success,
  GoodsOfferStatus.rejected => StatusTone.danger,
  _ => StatusTone.neutral,
};

/// Form "Tawarkan Barang" untuk donatur.
class GoodsOfferPage extends StatefulWidget {
  const GoodsOfferPage({super.key, required this.campaign});

  final Campaign campaign;

  @override
  State<GoodsOfferPage> createState() => _GoodsOfferPageState();
}

class _GoodsOfferPageState extends State<GoodsOfferPage> {
  late Future<List<GoodsNeed>> _needs = GoodsDonorService.fetchNeeds(
    widget.campaign.id,
  );
  final _qty = TextEditingController();
  final _note = TextEditingController();
  String? _needId;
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

  Future<void> _submit(List<GoodsNeed> needs) async {
    final need = needs.where((n) => n.id == _needId).firstOrNull;
    final qty = int.tryParse(_qty.text.trim()) ?? 0;
    if (need == null) {
      setState(() => _error = 'Pilih barang yang ingin Anda tawarkan.');
      return;
    }
    if (qty <= 0) {
      setState(() => _error = 'Isi jumlah barang lebih dari 0.');
      return;
    }
    if (qty > need.remaining) {
      setState(
            () => _error =
        'Jumlah melebihi sisa kebutuhan (${need.remaining} ${need.unit}).',
      );
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final id = await GoodsDonorService.submitOffer(
        campaignId: widget.campaign.id,
        needId: need.id,
        quantity: qty,
        note: _note.text,
      );
      if (!mounted) return;
      Navigator.pushReplacementNamed(
        context,
        AppRoutes.goodsOfferDetail,
        arguments: id,
      );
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
          return Scaffold(
            appBar: AppBar(title: const Text('Tawarkan Barang')),
            body: ErrorRetry(error: snap.error!, onRetry: _reload),
          );
        }
        final needs = snap.data;
        if (needs == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Tawarkan Barang')),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        final open = needs.where((n) => n.remaining > 0).toList();
        final selected = open.where((n) => n.id == _needId).firstOrNull;
        return ItsPage(
          title: 'Tawarkan Barang',
          bottom: PrimaryButton(
            label: 'Kirim Tawaran',
            isLoading: _submitting,
            onPressed: open.isEmpty ? null : () => _submit(open),
          ),
          children: [
            InfoCard(
              overline: 'Kampanye',
              title: widget.campaign.title,
              titleSize: 16,
            ),
            InfoCard(
              title: 'Pilih barang',
              titleSize: 16,
              children: [
                if (open.isEmpty)
                  const CardText(
                    'Semua kebutuhan sudah terpenuhi. Terima kasih!',
                    muted: true,
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final n in open)
                        ChoiceChip(
                          label: Text(
                            '${n.itemName} (sisa ${n.remaining} ${n.unit})',
                          ),
                          selected: _needId == n.id,
                          onSelected: (_) => setState(() => _needId = n.id),
                        ),
                    ],
                  ),
              ],
            ),
            InfoCard(
              title: 'Jumlah dan catatan',
              titleSize: 16,
              children: [
                TextField(
                  controller: _qty,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: selected == null
                        ? 'Jumlah'
                        : 'Jumlah (${selected.unit})',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _note,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Catatan (opsional)',
                    hintText: 'Kondisi barang, rencana waktu pengantaran, dll.',
                  ),
                ),
              ],
            ),
            if (_error != null)
              CardText(_error!, color: AppColors.danger),
          ],
        );
      },
    );
  }
}

/// Detail satu tawaran barang (dibuka dari Riwayat).
class GoodsOfferDetailPage extends StatefulWidget {
  const GoodsOfferDetailPage({super.key, required this.offerId});

  final String offerId;

  @override
  State<GoodsOfferDetailPage> createState() => _GoodsOfferDetailPageState();
}

class _GoodsOfferDetailPageState extends State<GoodsOfferDetailPage> {
  late Future<GoodsOffer?> _future = GoodsDonorService.fetchOffer(
    widget.offerId,
  );

  Future<void> _refresh() async {
    setState(() {
      _future = GoodsDonorService.fetchOffer(widget.offerId);
    });
    try {
      await _future;
    } catch (_) {
      // Kesalahan ditampilkan oleh FutureBuilder.
    }
  }

  static String _nextStep(String status) => switch (status) {
    GoodsOfferStatus.offered =>
    'Tunggu pemilik kampanye menyetujui tawaran Anda. Statusnya akan '
        'tampil di sini dan di tab Riwayat.',
    GoodsOfferStatus.accepted =>
    'Tawaran disetujui. Antar barang sesuai kesepakatan dengan pemilik '
        'kampanye.',
    GoodsOfferStatus.received =>
    'Barang sudah diterima pemilik kampanye. Terima kasih atas kebaikan '
        'Anda.',
    GoodsOfferStatus.rejected => 'Tawaran ini ditolak oleh pemilik kampanye.',
    GoodsOfferStatus.cancelled => 'Tawaran ini dibatalkan.',
    _ => '',
  };

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<GoodsOffer?>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Detail Tawaran')),
            body: ErrorRetry(error: snap.error!, onRetry: _refresh),
          );
        }
        if (snap.connectionState != ConnectionState.done) {
          return Scaffold(
            appBar: AppBar(title: const Text('Detail Tawaran')),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        final o = snap.data;
        if (o == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Detail Tawaran')),
            body: const EmptyState(
              icon: Icons.inventory_2_outlined,
              message: 'Tawaran tidak ditemukan.',
            ),
          );
        }
        return ItsPage(
          title: 'Detail Tawaran',
          onRefresh: _refresh,
          children: [
            InfoCard(
              overline: joinLabel(['Barang', o.statusLabel]),
              title: o.itemName,
              children: [
                AmountText('${formatThousands(o.quantity)} ${o.unit}'),
                CardText('Kampanye: ${o.campaignTitle}'),
                CardText('Diajukan ${formatDateTime(o.createdAt)}', muted: true),
                if ((o.note ?? '').isNotEmpty) CardText('Catatan: ${o.note}'),
              ],
            ),
            InfoCard(
              title: 'Langkah berikutnya',
              titleSize: 16,
              children: [CardText(_nextStep(o.status))],
            ),
          ],
        );
      },
    );
  }
}