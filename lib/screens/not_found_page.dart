import 'package:flutter/material.dart';

import 'package:itsbisa/widgets/placeholder_view.dart';
import 'package:itsbisa/widgets/primary_button.dart';

/// Ditampilkan kalau Navigator.pushNamed memanggil rute yang tidak terdaftar,
/// atau rute yang butuh data (arguments) tetapi datanya tidak dikirim.
class NotFoundPage extends StatelessWidget {
  const NotFoundPage({super.key, this.routeName});

  final String? routeName;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Halaman tidak ditemukan')),
      body: Column(
        children: [
          Expanded(
            child: PlaceholderView(
              icon: Icons.explore_off_outlined,
              title: 'Halaman tidak ditemukan',
              message:
                  'Rute "${routeName ?? '-'}" belum tersedia '
                  'atau datanya tidak lengkap.',
            ),
          ),
          SafeArea(
            minimum: const EdgeInsets.all(16),
            child: PrimaryButton(
              label: 'Kembali',
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
        ],
      ),
    );
  }
}
