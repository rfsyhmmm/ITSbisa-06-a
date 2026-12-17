import 'package:flutter/material.dart';

import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/screens/barang/goods_donor_pages.dart';
import 'package:itsbisa/services/goods_donor_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/refresh_visible_page.dart';

/// Daftar tawaran barang di tab Riwayat (F15). Dipasang di RiwayatPage.
class GoodsOffersHistory extends StatefulWidget {
  const GoodsOffersHistory({
    super.key,
    this.active = true,
    this.refreshSignal = 0,
  });

  final bool active;
  final int refreshSignal;

  @override
  State<GoodsOffersHistory> createState() => _GoodsOffersHistoryState();
}

class _GoodsOffersHistoryState extends State<GoodsOffersHistory>
    with RefreshVisiblePage<GoodsOffersHistory> {
  @override
  bool get activeForRefresh => widget.active;

  @override
  List<String> get refreshTables => const [
    'goods_donations',
    'goods_handovers',
    'campaigns',
  ];

  @override
  Future<void> refreshVisibleData() => _reload();

  late Future<List<GoodsOffer>> _future = GoodsDonorService.fetchMyOffers();

  Future<void> _reload() async {
    setState(() {
      _future = GoodsDonorService.fetchMyOffers();
    });
    try {
      await _future;
    } catch (_) {
      // Kesalahan ditampilkan oleh FutureBuilder.
    }
  }

  @override
  void didUpdateWidget(covariant GoodsOffersHistory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((widget.active && !oldWidget.active) ||
        widget.refreshSignal != oldWidget.refreshSignal) {
      _reload();
    }
  }

  Future<void> _open(String route, Object? args) async {
    await Navigator.pushNamed(context, route, arguments: args);
    if (!mounted) return;
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<GoodsOffer>>(
      future: _future,
      builder: (context, snap) {
        final offers = snap.data ?? const <GoodsOffer>[];
        return Column(
          children: [
            if (snap.hasError)
              InfoCard(
                title: 'Tawaran barang',
                titleSize: 16,
                children: [CardText(friendlyError(snap.error!), muted: true)],
              ),
            for (final o in offers) ...[
              InfoCard(
                overline: joinLabel(['Barang', o.statusLabel]),
                overlineColor: goodsOfferColor(o.status),
                title: o.campaignTitle,
                children: [
                  CardText(
                    '${o.itemName} · ${formatThousands(o.quantity)} ${o.unit}',
                  ),
                  CardButton(
                    label: 'Lihat Detail Tawaran',
                    onPressed: () => _open(AppRoutes.goodsOfferDetail, o.id),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ],
        );
      },
    );
  }
}
