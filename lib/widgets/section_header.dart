import 'package:flutter/material.dart';

import 'package:google_fonts/google_fonts.dart';

/// Judul bagian, contoh: "Kampanye Aktif" + tautan "Lihat semua".
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.onSeeAll});

  final String title;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: GoogleFonts.manrope(
                fontSize: 16,
                height: 22 / 16,
                fontWeight: FontWeight.bold,
                color: const Color(0xff3a3a3a),
              ),
            ),
          ),
          if (onSeeAll != null)
            TextButton(
              onPressed: onSeeAll,
              style: TextButton.styleFrom(
                minimumSize: Size.zero,
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'Lihat semua',
                style: GoogleFonts.manrope(
                  fontSize: 11,
                  decoration: TextDecoration.underline,
                  color: const Color(0xff3a3a3a),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
