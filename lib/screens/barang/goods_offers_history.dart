import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/services/goods_donor_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/its_ui.dart';

/// Daftar tawaran barang di tab Riwayat (F15). Dipasang di RiwayatPage.
class GoodsOffersHistory extends StatefulWidget {
  const GoodsOffersHistory({super.key});

  @override
  State<GoodsOffersHistory> createState() => _GoodsOffersHistoryState();
}

class _GoodsOffersHistoryState extends State<GoodsOffersHistory> {
  late Future<List<GoodsOffer>> _future = GoodsDonorService.fetchMyOffers();

  Future<void> _open(String route, Object? args) async {
    await Navigator.pushNamed(context, route, arguments: args);
    if (!mounted) return;
    setState(() => _future = GoodsDonorService.fetchMyOffers());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<GoodsOffer>>(
      future: _future,
      builder: (context, snap) {
        final offers = snap.data ?? const <GoodsOffer>[];
        return Column(
          children: [
            if (GoodsDonorService.useDemoData && kDebugMode) ...[
              InfoCard(
                overline: 'Mode uji',
                title: 'Donasi barang (data contoh)',
                titleSize: 16,
                children: [
                  const CardText(
                    'Data contoh hanya ada di memori dan hilang saat aplikasi '
                        'ditutup.',
                    muted: true,
                  ),
                  CardButton(
                    label: 'Buka Kampanye Barang Contoh',
                    onPressed: () => _open(
                      AppRoutes.campaignDetail,
                      GoodsDonorService.demoCampaign,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            if (snap.hasError)
              InfoCard(
                title: 'Tawaran barang',
                titleSize: 16,
                children: [CardText(friendlyError(snap.error!), muted: true)],
              ),
            for (final o in offers) ...[
              InfoCard(
                overline: joinLabel(['Barang', o.statusLabel]),
                title: o.campaignTitle,
                children: [
                  CardText('${o.itemName} · ${formatThousands(o.quantity)} ${o.unit}'),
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