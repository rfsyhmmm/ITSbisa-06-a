import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'package:itsbisa/services/file_pick_service.dart';

/// Nama bucket Storage (dibuat oleh 002_alur_kampanye_donasi.sql).
class Buckets {
  Buckets._();

  static const covers = 'campaign-covers'; // publik
  static const documents = 'campaign-documents'; // privat
  static const reportEvidence = 'report-evidence'; // publik
  static const transferProofs = 'transfer-proofs'; // privat

  /// Foto tawaran donatur (schema v2). Path: `donor_id/goods_donation_id/file`.
  static const goodsOffers = 'itsbisa-goods-offers'; // privat
  /// Bukti penerimaan barang oleh penggalang (schema v2).
  /// Path wajib: `campaign_id/goods_donation_id/file`, hanya saat tawaran berstatus accepted.
  static const goodsHandovers = 'itsbisa-goods-handovers'; // privat
  /// Bukti penyaluran barang oleh penggalang (F16, schema v2).
  /// Path wajib: `campaign_id/user_id/file`, hanya saat kampanye barang berstatus completed.
  static const goodsDistributions = 'itsbisa-goods-distributions'; // privat
}

class StorageService {
  StorageService._();

  static SupabaseStorageClient get _storage => Supabase.instance.client.storage;

  /// Mengunggah berkas dan mengembalikan path di dalam bucket.
  /// [folder] contoh: `uid/campaignId`. Nama file dibuat unik.
  static Future<String> upload(
    String bucket,
    String folder,
    PickedFile file,
  ) async {
    final stamp = const Uuid().v4();
    final safeExt = file.extension.isEmpty ? 'bin' : file.extension;
    final path = '$folder/$stamp.$safeExt';
    await _storage
        .from(bucket)
        .uploadBinary(
          path,
          file.bytes,
          fileOptions: FileOptions(
            contentType: file.contentType,
            upsert: false,
          ),
        );
    return path;
  }

  static String publicUrl(String bucket, String path) =>
      _storage.from(bucket).getPublicUrl(path);

  static const privateSignedUrlSeconds = 60;

  /// Mengunduh berkas privat langsung lewat JWT sesi (Authorization header)
  /// tanpa membuat URL publik/signed URL.
  static Future<Uint8List> download(String bucket, String path) =>
      _storage.from(bucket).download(path);

  /// URL sementara berumur pendek (default 60 detik) untuk fallback berkas privat.
  static Future<String> signedUrl(
    String bucket,
    String path, {
    int seconds = privateSignedUrlSeconds,
  }) => _storage.from(bucket).createSignedUrl(path, seconds);

  static Future<void> remove(String bucket, List<String> paths) async {
    if (paths.isEmpty) return;
    await _storage.from(bucket).remove(paths);
  }
}
