import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart';

/// Membuka PDF privat langsung dari memori browser (`blob:` URL) hasil unduhan
/// terautentikasi JWT — tidak ada URL HTTPS publik yang bisa disalin/dibagikan.
/// `blob:` URL otomatis dicabut setelah 60 detik.
bool openPrivatePdfInBrowser(Uint8List bytes, String fileName) {
  final blob = Blob(
    [bytes.toJS].toJS,
    BlobPropertyBag(type: 'application/pdf'),
  );
  final url = URL.createObjectURL(blob);
  final opened = window.open(url, '_blank', 'noopener,noreferrer');
  Timer(const Duration(seconds: 60), () => URL.revokeObjectURL(url));
  if (opened != null) return true;

  // Fallback jika pop-up diblokir browser: unduh langsung dari Blob lokal.
  final anchor = HTMLAnchorElement()
    ..href = url
    ..download = fileName.trim().isEmpty ? 'dokumen.pdf' : fileName.trim();
  anchor.click();
  return true;
}
