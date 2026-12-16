import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:itsbisa/services/storage_service.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/private_file_web_stub.dart'
    if (dart.library.js_interop) 'package:itsbisa/widgets/private_file_web_impl.dart';

/// Memeriksa apakah berkas adalah PDF berdasarkan nama file atau path.
bool isPrivatePdfFile(String fileNameOrPath) =>
    fileNameOrPath.trim().toLowerCase().endsWith('.pdf');

typedef PrivateFileDownloader =
    Future<Uint8List> Function(String bucket, String path);
typedef PrivatePdfBrowserOpener = bool Function(Uint8List bytes, String name);
typedef PrivateShortUrlCreator =
    Future<String> Function(String bucket, String path);
typedef PrivateUrlLauncher = Future<bool> Function(Uri uri);

/// Penampil berkas privat (dokumen pendukung, surat persetujuan, bukti pencairan)
/// dengan autentikasi JWT (`storage.download`) + `Image.memory`:
/// - Gambar: diunduh langsung dengan JWT dan ditampilkan in-app (`Image.memory`)
///   tanpa URL HTTPS publik maupun jejak di riwayat browser.
/// - PDF di Web: diunduh dengan JWT lalu dibuka lewat `blob:` URL memori lokal
///   yang otomatis dicabut (tanpa URL HTTPS yang bisa dibagikan).
/// - PDF di Mobile/Desktop: membuat signed URL berumur pendek (60 detik)
///   secara on-demand tepat saat tombol ditekan.
class PrivateFileViewer {
  PrivateFileViewer._();

  static Future<void> show(
    BuildContext context, {
    required String bucket,
    required String filePath,
    required String fileName,
    String? title,
    PrivateFileDownloader downloadFile = StorageService.download,
    PrivatePdfBrowserOpener openPdfInBrowser = openPrivatePdfInBrowser,
    PrivateShortUrlCreator createShortSignedUrl = _defaultShortSignedUrl,
    PrivateUrlLauncher launchExternal = _defaultLaunchExternal,
    bool? isWebOverride,
  }) async {
    final trimmedPath = filePath.trim();
    if (trimmedPath.isEmpty) {
      showSnack(context, 'Berkas tidak tersedia.');
      return;
    }

    final isPdf = isPrivatePdfFile(fileName) || isPrivatePdfFile(trimmedPath);
    final isWeb = isWebOverride ?? kIsWeb;

    if (isPdf) {
      await _openPdf(
        context,
        bucket: bucket,
        filePath: trimmedPath,
        fileName: fileName,
        isWeb: isWeb,
        downloadFile: downloadFile,
        openPdfInBrowser: openPdfInBrowser,
        createShortSignedUrl: createShortSignedUrl,
        launchExternal: launchExternal,
      );
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (_) => _PrivateImageDialog(
        bucket: bucket,
        filePath: trimmedPath,
        fileName: fileName,
        title: title ?? (fileName.isEmpty ? 'Pratinjau Dokumen' : fileName),
        downloadFile: downloadFile,
      ),
    );
  }

  static Future<String> _defaultShortSignedUrl(String bucket, String path) =>
      StorageService.signedUrl(
        bucket,
        path,
        seconds: StorageService.privateSignedUrlSeconds,
      );

  static Future<bool> _defaultLaunchExternal(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  static Future<void> _openPdf(
    BuildContext context, {
    required String bucket,
    required String filePath,
    required String fileName,
    required bool isWeb,
    required PrivateFileDownloader downloadFile,
    required PrivatePdfBrowserOpener openPdfInBrowser,
    required PrivateShortUrlCreator createShortSignedUrl,
    required PrivateUrlLauncher launchExternal,
  }) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    var loadingVisible = true;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Dialog(
          backgroundColor: AppColors.surface,
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(width: 16),
                Flexible(child: Text('Membuka dokumen privat…')),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() => loadingVisible = false);

    void closeLoading() {
      if (loadingVisible && navigator.mounted) {
        loadingVisible = false;
        navigator.pop();
      }
    }

    try {
      if (isWeb) {
        final bytes = await downloadFile(bucket, filePath);
        closeLoading();
        final opened = openPdfInBrowser(bytes, fileName);
        if (!opened && context.mounted) {
          showSnack(context, 'Tidak dapat membuka dokumen PDF.');
        }
        return;
      }

      final url = await createShortSignedUrl(bucket, filePath);
      closeLoading();
      final uri = Uri.tryParse(url);
      if (uri == null) {
        if (context.mounted) {
          showSnack(context, 'Dokumen PDF tidak dapat dibuka.');
        }
        return;
      }
      final opened = await launchExternal(uri);
      if (!opened && context.mounted) {
        showSnack(context, 'Tidak dapat membuka dokumen PDF.');
      }
    } catch (e) {
      closeLoading();
      if (context.mounted) showSnack(context, friendlyError(e));
    }
  }
}

class _PrivateImageDialog extends StatefulWidget {
  const _PrivateImageDialog({
    required this.bucket,
    required this.filePath,
    required this.fileName,
    required this.title,
    required this.downloadFile,
  });

  final String bucket;
  final String filePath;
  final String fileName;
  final String title;
  final PrivateFileDownloader downloadFile;

  @override
  State<_PrivateImageDialog> createState() => _PrivateImageDialogState();
}

class _PrivateImageDialogState extends State<_PrivateImageDialog> {
  late Future<Uint8List> _future = widget.downloadFile(
    widget.bucket,
    widget.filePath,
  );

  void _retry() {
    setState(() {
      _future = widget.downloadFile(widget.bucket, widget.filePath);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.navy,
                        ),
                      ),
                      if (widget.fileName.isNotEmpty &&
                          widget.fileName != widget.title)
                        Text(
                          widget.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.65,
              ),
              child: FutureBuilder<Uint8List>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const SizedBox(
                      height: 220,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snap.hasError || !snap.hasData) {
                    return Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.lock_outline,
                            size: 40,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            snap.hasError
                                ? friendlyError(snap.error!)
                                : 'Gagal memuat dokumen privat.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextButton(
                            onPressed: _retry,
                            child: const Text('Coba Lagi'),
                          ),
                        ],
                      ),
                    );
                  }
                  return InteractiveViewer(
                    minScale: 0.5,
                    maxScale: 4,
                    child: Image.memory(
                      snap.data!,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Padding(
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
                              'Format gambar tidak dapat ditampilkan.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
