import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';

bool isBackendUnavailable(Object error) {
  if (error is PostgrestException) {
    return const {
      'PGRST202',
      'PGRST204',
      '42883',
      '42703',
      '42P01',
    }.contains(error.code);
  }
  if (error is FunctionException) {
    final details = error.details;
    final message = details is Map ? details['error'] : null;
    return error.status == 404 ||
        (message is String &&
            RegExp(
              r'could not find the function|schema cache|column .+ does not exist',
              caseSensitive: false,
            ).hasMatch(message));
  }
  return false;
}

/// Mengubah error Supabase menjadi pesan yang bisa ditampilkan ke pengguna.
/// Pesan `raise exception` dari fungsi SQL sudah berbahasa Indonesia,
/// jadi cukup diteruskan.
String friendlyError(Object error) {
  if (isBackendUnavailable(error)) {
    if (kDebugMode) {
      // Only the category/code is logged: never payloads, documents or tokens.
      debugPrint(
        'ITSbisa backend unavailable: ${error is PostgrestException ? error.code : "function-not-deployed"}',
      );
    }
    return 'Layanan belum siap. Hubungi pengelola.';
  }
  if (error is PostgrestException) {
    if (error.code == 'P0001') return error.message;
    if (error.code == '42501') {
      return 'Anda tidak memiliki akses untuk tindakan ini.';
    }
    return 'Data belum dapat dimuat. Silakan coba lagi.';
  }
  if (error is StorageException) {
    return 'Berkas belum dapat diproses. Periksa ukuran dan jenis berkas, lalu coba lagi.';
  }
  if (error is AuthException) {
    return 'Sesi atau informasi login tidak valid. Silakan masuk kembali.';
  }
  if (error is FunctionException) {
    final details = error.details;
    if (details is Map && details['error'] is String) {
      return details['error'] as String;
    }
    return 'Layanan pembayaran sedang bermasalah (${error.status}).';
  }
  if (error is ItsbisaException) return error.message;
  return 'Terjadi kesalahan. Periksa koneksi lalu coba lagi.';
}

/// Error buatan aplikasi sendiri (validasi sebelum memanggil server).
class ItsbisaException implements Exception {
  const ItsbisaException(this.message);
  final String message;

  @override
  String toString() => message;
}
