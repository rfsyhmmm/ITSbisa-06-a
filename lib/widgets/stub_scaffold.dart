import 'package:flutter/material.dart';

import 'package:itsbisa/widgets/placeholder_view.dart';

class StubScaffold extends StatelessWidget {
  const StubScaffold({super.key, required this.title, required this.owner});

  final String title;
  final String owner;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: PlaceholderView(
        icon: Icons.construction_outlined,
        title: title,
        message: 'Sedang dikerjakan oleh $owner.',
      ),
    );
  }
}