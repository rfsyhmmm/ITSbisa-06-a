import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/widgets/stub_scaffold.dart';

// KERANGKA, milik Satya (donasi barang sisi pemilik, F15).
// Ganti isi class di bawah ini, jangan ubah nama class-nya.

/// Form kebutuhan barang (nama, jumlah, satuan) saat mengajukan kampanye barang.
class GoodsNeedsFormPage extends StatelessWidget {
  const GoodsNeedsFormPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const StubScaffold(title: 'Kebutuhan Barang', owner: 'Satya');
  }
}

/// Kelola kampanye barang: tawaran masuk dan tombol "Tandai diterima".
class GoodsManagePage extends StatelessWidget {
  const GoodsManagePage({super.key, required this.campaign});

  final Campaign campaign;

  @override
  Widget build(BuildContext context) {
    return const StubScaffold(title: 'Kelola Kampanye Barang', owner: 'Satya');
  }
}