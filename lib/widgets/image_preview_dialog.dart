import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:itsbisa/theme/app_colors.dart';

/// Popup overlay pratinjau gambar utuh tanpa crop (`BoxFit.contain`) dengan
/// dukungan zoom/geser (`InteractiveViewer`).
class ImagePreviewDialog extends StatelessWidget {
  const ImagePreviewDialog({
    super.key,
    required this.image,
    this.title = 'Pratinjau Gambar',
  });

  final Widget image;
  final String title;

  static Future<void> showNetwork(
    BuildContext context,
    String url, {
    String title = 'Pratinjau Gambar',
  }) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return Future<void>.value();
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (_) => ImagePreviewDialog(
        title: title,
        image: Image.network(
          trimmed,
          fit: BoxFit.contain,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return const SizedBox(
              height: 220,
              child: Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            );
          },
          errorBuilder: (_, _, _) => const _ImagePreviewError(),
        ),
      ),
    );
  }

  static Future<void> showMemory(
    BuildContext context,
    Uint8List bytes, {
    String title = 'Pratinjau Gambar',
  }) {
    if (bytes.isEmpty) return Future<void>.value();
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (_) => ImagePreviewDialog(
        title: title,
        image: Image.memory(
          bytes,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const _ImagePreviewError(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: size.width - 24,
          maxHeight: size.height * 0.88,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Colors.white24),
            Flexible(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4,
                child: Center(child: image),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pembungkus thumbnail gambar agar bisa diklik (cursor pointer di web)
/// untuk membuka [ImagePreviewDialog].
class TappableImagePreview extends StatelessWidget {
  const TappableImagePreview({
    super.key,
    required this.onTap,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
  });

  final VoidCallback onTap;
  final Widget child;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(borderRadius: borderRadius, child: child),
      ),
    );
  }
}

class _ImagePreviewError extends StatelessWidget {
  const _ImagePreviewError();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.broken_image_outlined,
            size: 40,
            color: AppColors.textSecondary,
          ),
          SizedBox(height: 8),
          Text(
            'Gambar gagal dimuat.',
            style: TextStyle(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}
