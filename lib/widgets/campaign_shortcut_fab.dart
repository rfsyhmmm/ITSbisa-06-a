import 'package:flutter/material.dart';

import 'package:itsbisa/theme/app_colors.dart';

/// F05 "Ajukan Kampanye" dari Home: tombol (+) di kanan bawah yang membuka
/// pilihan Bantuan Dana dan Bantuan Barang (mirip menu shortcut Twitter/X).
///
/// Widget ini *controlled*: status buka/tutup dipegang induknya ([open]) agar
/// MainShell bisa menutup menu saat pindah tab, tombol back, atau navigasi.
/// Pasang di dalam `Stack` dengan `Positioned.fill`; saat menu tertutup,
/// area di luar tombol tidak menangkap sentuhan sehingga Home tetap bisa
/// di-scroll dan diketuk seperti biasa.
class CampaignShortcutFab extends StatelessWidget {
  const CampaignShortcutFab({
    super.key,
    required this.open,
    required this.onToggle,
    required this.onClose,
    required this.onSelectMoney,
    required this.onSelectGoods,
  });

  /// Jarak dari tepi kanan/bawah area konten (di atas bottom navigation).
  static const double margin = 16;

  /// Diameter tombol utama.
  static const double mainSize = 56;

  /// Diameter tombol pilihan (lebih kecil dari tombol utama).
  static const double optionSize = 44;

  /// Ruang kosong yang perlu disisakan di akhir konten yang bisa di-scroll
  /// agar item terakhir tidak tertutup tombol utama.
  static const double bottomClearance = mainSize + margin * 2;

  static const _duration = Duration(milliseconds: 220);

  final bool open;

  /// Tombol utama (+ / ×) ditekan.
  final VoidCallback onToggle;

  /// Menu perlu ditutup (ketuk area kosong di luar menu).
  final VoidCallback onClose;

  /// Pilihan "Bantuan Dana" ditekan.
  final VoidCallback onSelectMoney;

  /// Pilihan "Bantuan Barang" ditekan.
  final VoidCallback onSelectGoods;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Latar semi-transparan: ketuk di luar menu untuk menutup.
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !open,
            child: AnimatedOpacity(
              opacity: open ? 1 : 0,
              duration: _duration,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onClose,
                child: ColoredBox(
                  color: AppColors.surface.withValues(alpha: 0.85),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: margin,
          bottom: margin,
          left: margin,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Tombol pilihan digeser agar sejajar tengah dengan tombol utama.
              Padding(
                padding: const EdgeInsets.only(
                  right: (mainSize - optionSize) / 2,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // Dana paling atas, muncul sedikit lebih lambat
                    // sehingga kedua pilihan terlihat naik bertahap.
                    _ShortcutOption(
                      visible: open,
                      duration: const Duration(milliseconds: 260),
                      icon: Icons.volunteer_activism_outlined,
                      label: 'Bantuan Dana',
                      onTap: onSelectMoney,
                    ),
                    const SizedBox(height: 12),
                    _ShortcutOption(
                      visible: open,
                      duration: const Duration(milliseconds: 180),
                      icon: Icons.inventory_2_outlined,
                      label: 'Bantuan Barang',
                      onTap: onSelectGoods,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _MainButton(open: open, onPressed: onToggle),
            ],
          ),
        ),
      ],
    );
  }
}

class _MainButton extends StatelessWidget {
  const _MainButton({required this.open, required this.onPressed});

  final bool open;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton(
      // Hindari bentrok Hero dengan FAB lain di rute yang sama.
      heroTag: null,
      tooltip: 'Ajukan Kampanye',
      onPressed: onPressed,
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      elevation: 4,
      highlightElevation: 6,
      shape: const CircleBorder(),
      child: AnimatedSwitcher(
        duration: CampaignShortcutFab._duration,
        transitionBuilder: (child, animation) => RotationTransition(
          turns: Tween<double>(begin: 0.75, end: 1).animate(animation),
          child: FadeTransition(opacity: animation, child: child),
        ),
        child: Icon(
          open ? Icons.close : Icons.add,
          key: ValueKey(open),
          size: 28,
        ),
      ),
    );
  }
}

/// Satu pilihan menu: label + tombol bulat sebagai satu area ketuk.
class _ShortcutOption extends StatelessWidget {
  const _ShortcutOption({
    required this.visible,
    required this.duration,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final bool visible;
  final Duration duration;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeSemantics(
        excluding: !visible,
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(0, 0.4),
          duration: duration,
          curve: Curves.easeOutCubic,
          child: AnimatedScale(
            scale: visible ? 1 : 0.8,
            alignment: Alignment.centerRight,
            duration: duration,
            curve: Curves.easeOutCubic,
            child: AnimatedOpacity(
              opacity: visible ? 1 : 0,
              duration: duration,
              child: Semantics(
                button: true,
                label: label,
                excludeSemantics: true,
                onTap: onTap,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: onTap,
                    customBorder: const StadiumBorder(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(child: _Label(label)),
                          const SizedBox(width: 12),
                          _OptionCircle(icon),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.border),
      boxShadow: const [
        BoxShadow(color: Color(0x14000000), blurRadius: 8, offset: Offset(0, 2)),
      ],
    ),
    child: Text(
      text,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.fade,
      style: const TextStyle(
        color: AppColors.textPrimary,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _OptionCircle extends StatelessWidget {
  const _OptionCircle(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: CampaignShortcutFab.optionSize,
    height: CampaignShortcutFab.optionSize,
    decoration: BoxDecoration(
      color: AppColors.surface,
      shape: BoxShape.circle,
      border: Border.all(color: AppColors.primary, width: 1.5),
      boxShadow: const [
        BoxShadow(color: Color(0x1A000000), blurRadius: 8, offset: Offset(0, 2)),
      ],
    ),
    child: Icon(icon, color: AppColors.primary, size: 22),
  );
}
