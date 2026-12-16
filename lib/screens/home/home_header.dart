import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/widgets/wave_background.dart';

class HomeBottomWave extends StatelessWidget {
  const HomeBottomWave({super.key});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width.clamp(0.0, 500.0);
    return IgnorePointer(
      child: Opacity(
        opacity: .2,
        child: Stack(
          children: [
            Positioned(
              bottom: -width * .07,
              left: -width * .26,
              width: width,
              child: Transform.rotate(
                angle: .5,
                child: Transform.flip(
                  flipX: true,
                  child: const WaveBackground(atBottom: true),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HomeHeader extends StatelessWidget {
  const HomeHeader({super.key, required this.name, this.onSearch});

  final String name;
  final ValueChanged<String>? onSearch;

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xff04275f);
    final body = GoogleFonts.manrope(fontSize: 13, color: navy);
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(16)),
      borderSide: BorderSide(color: Color(0xffe6e6e6)),
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: FractionallySizedBox(
              widthFactor: .68,
              alignment: Alignment.centerRight,
              // Tuck the PNG's straight top edge under the header.
              child: FractionalTranslation(
                translation: const Offset(0, .94),
                child: Opacity(
                  opacity: .2,
                  child: Transform.flip(
                    flipX: true,
                    child: const WaveBackground(),
                  ),
                ),
              ),
            ),
          ),
        ),
        DecoratedBox(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
            boxShadow: [
              BoxShadow(
                color: Color(0x40000000),
                offset: Offset(0, 2),
                blurRadius: 4,
              ),
            ],
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 32, 16, 16),
              child: Column(
                spacing: 24,
                children: [
                  Row(
                    children: [
                      Image.asset(
                        'assets/images/home_logo.png',
                        width: 106,
                        height: 41,
                        fit: BoxFit.cover,
                        semanticLabel: 'ITSBisa',
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Halo, $name',
                          textAlign: TextAlign.end,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: body,
                        ),
                      ),
                      const SizedBox(width: 4),
                      // Sama dengan avatar di halaman Profil.
                      const CircleAvatar(
                        radius: 14,
                        backgroundColor: AppColors.avatarLight,
                        child: Icon(
                          Icons.person_outline,
                          size: 16,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Notifikasi',
                        constraints: const BoxConstraints.tightFor(
                          width: 36,
                          height: 40,
                        ),
                        style: IconButton.styleFrom(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        padding: const EdgeInsets.only(left: 12),
                        icon: SvgPicture.asset('assets/images/home_bell.svg'),
                        onPressed: () => Navigator.pushNamed(
                          context,
                          AppRoutes.notifications,
                        ),
                      ),
                    ],
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x0a000000),
                          offset: Offset(0, 2),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: TextField(
                      style: body,
                      textInputAction: TextInputAction.search,
                      onSubmitted: onSearch,
                      decoration: InputDecoration(
                        hintText: 'Mulai memberi bantuan...',
                        hintStyle: body.copyWith(
                          color: const Color(0xff999999),
                        ),
                        isDense: true,
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.only(right: 12),
                        enabledBorder: border,
                        focusedBorder: border.copyWith(
                          borderSide: const BorderSide(color: navy),
                        ),
                        prefixIconConstraints: const BoxConstraints.tightFor(
                          width: 44,
                          height: 48,
                        ),
                        prefixIcon: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
                          child: SvgPicture.asset(
                            'assets/images/home_search.svg',
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
