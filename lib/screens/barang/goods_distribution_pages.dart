import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/widgets/stub_scaffold.dart';

// KERANGKA, milik Lafrel (penyaluran dan laporan barang, F16).
// Ganti isi class di bawah ini, jangan ubah nama class-nya.

/// Pemilik mencatat penyaluran barang (kebutuhan, jumlah, penerima, tanggal).
class GoodsDistributionPage extends StatelessWidget {
  const GoodsDistributionPage({super.key, required this.campaign});

  final Campaign campaign;

  @override
  Widget build(BuildContext context) {
    return const StubScaffold(title: 'Catat Penyaluran', owner: 'Lafrel');
  }
}

/// Laporan penyaluran barang yang bisa dilihat publik.
class GoodsReportPage extends StatelessWidget {
  const GoodsReportPage({super.key, required this.campaign});

  final Campaign campaign;

  @override
  Widget build(BuildContext context) {
    return const StubScaffold(title: 'Laporan Penyaluran', owner: 'Lafrel');
  }
}