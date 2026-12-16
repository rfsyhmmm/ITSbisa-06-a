import 'dart:typed_data';

/// Stub non-web: PDF pada Android/iOS/desktop dibuka lewat viewer sistem
/// menggunakan signed URL berumur pendek on-demand.
bool openPrivatePdfInBrowser(Uint8List bytes, String fileName) => false;
