import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/widgets/stub_scaffold.dart';

// KERANGKA, milik Thoriq (donasi barang sisi donatur, F15).
// Ganti isi class di bawah ini, jangan ubah nama class-nya.

/// Form "Tawarkan Barang" untuk donatur.
class GoodsOfferPage extends StatelessWidget {
  const GoodsOfferPage({super.key, required this.campaign});

  final Campaign campaign;

  @override
  Widget build(BuildContext context) {
    return const StubScaffold(title: 'Tawarkan Barang', owner: 'Thoriq');
  }
}

/// Detail satu tawaran barang (dibuka dari Riwayat).
class GoodsOfferDetailPage extends StatelessWidget {
  const GoodsOfferDetailPage({super.key, required this.offerId});

  final String offerId;

  @override
  Widget build(BuildContext context) {
    return const StubScaffold(title: 'Detail Tawaran', owner: 'Thoriq');
  }
}