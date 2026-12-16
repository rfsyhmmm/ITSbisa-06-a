import 'package:file_picker/file_picker.dart';
import 'package:file_picker_web/file_picker_web.dart';

/// Di Chrome/browser modern, listener `window.focus` (cancelUploadOnWindowBlur)
/// dapat membatalkan sesi pemilihan berkas lebih cepat dari event `change`
/// saat dialog sistem baru dibuka/ditutup pada percobaan pertama.
/// Mematikannya membuat browser mengandalkan event `change` & `cancel` bawaan `<input type="file">`.
WebOptions buildFilePickerWebOptions() =>
    const FilePickerWebOptions(cancelUploadOnWindowBlur: false);
