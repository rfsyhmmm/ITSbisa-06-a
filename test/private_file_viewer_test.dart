import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:itsbisa/services/storage_service.dart';
import 'package:itsbisa/widgets/private_file_viewer.dart';

// 1x1 transparent PNG bytes valid untuk Image.memory di widget test.
final _tinyPng = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

void main() {
  test('isPrivatePdfFile detects PDF extensions case-insensitively', () {
    expect(isPrivatePdfFile('surat.pdf'), isTrue);
    expect(isPrivatePdfFile('SURAT.PDF'), isTrue);
    expect(isPrivatePdfFile('uid/camp/file.pdf '), isTrue);
    expect(isPrivatePdfFile('ktm.jpg'), isFalse);
    expect(isPrivatePdfFile('bukti.png'), isFalse);
  });

  test('StorageService default signedUrl duration is 60 seconds', () {
    expect(StorageService.privateSignedUrlSeconds, 60);
  });

  testWidgets(
    'Image document downloads via JWT and renders in-app without signed URL',
    (tester) async {
      final downloaded = <(String, String)>[];
      var signedUrlCalls = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => PrivateFileViewer.show(
                  context,
                  bucket: Buckets.documents,
                  filePath: 'uid-1/camp-1/ktm.png',
                  fileName: 'ktm.png',
                  title: 'Dokumen pendukung',
                  downloadFile: (bucket, path) async {
                    downloaded.add((bucket, path));
                    return _tinyPng;
                  },
                  createShortSignedUrl: (_, _) async {
                    signedUrlCalls++;
                    return 'https://should-not-be-called.invalid';
                  },
                ),
                child: const Text('Buka'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Buka'));
      await tester.pumpAndSettle();

      expect(downloaded, [(Buckets.documents, 'uid-1/camp-1/ktm.png')]);
      expect(signedUrlCalls, 0);
      expect(find.text('Dokumen pendukung'), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);

      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
    },
  );

  testWidgets('Image download failure shows retry option and recovers', (
    tester,
  ) async {
    var attempts = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => PrivateFileViewer.show(
                context,
                bucket: Buckets.transferProofs,
                filePath: 'camp-1/proof.png',
                fileName: 'proof.png',
                title: 'Bukti pencairan',
                downloadFile: (_, _) async {
                  attempts++;
                  if (attempts == 1) throw Exception('network error');
                  return _tinyPng;
                },
              ),
              child: const Text('Buka'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();

    expect(find.text('Coba Lagi'), findsOneWidget);
    await tester.tap(find.text('Coba Lagi'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets(
    'PDF on Web downloads via JWT and opens from Blob without signed URL',
    (tester) async {
      var downloadCalls = 0;
      var signedUrlCalls = 0;
      String? openedName;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => PrivateFileViewer.show(
                  context,
                  bucket: Buckets.documents,
                  filePath: 'uid-1/camp-1/surat.pdf',
                  fileName: 'surat.pdf',
                  isWebOverride: true,
                  downloadFile: (_, _) async {
                    downloadCalls++;
                    return Uint8List.fromList([0x25, 0x50, 0x44, 0x46]);
                  },
                  openPdfInBrowser: (bytes, name) {
                    openedName = name;
                    return bytes.isNotEmpty;
                  },
                  createShortSignedUrl: (_, _) async {
                    signedUrlCalls++;
                    return 'https://should-not-be-called.invalid';
                  },
                ),
                child: const Text('Buka PDF'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Buka PDF'));
      await tester.pumpAndSettle();

      expect(downloadCalls, 1);
      expect(signedUrlCalls, 0);
      expect(openedName, 'surat.pdf');
    },
  );

  testWidgets(
    'PDF on non-Web generates on-demand short-lived signed URL and launches',
    (tester) async {
      var signedUrlCalls = 0;
      Uri? launchedUri;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => PrivateFileViewer.show(
                  context,
                  bucket: Buckets.documents,
                  filePath: 'uid-1/camp-1/surat.pdf',
                  fileName: 'surat.pdf',
                  isWebOverride: false,
                  createShortSignedUrl: (bucket, path) async {
                    signedUrlCalls++;
                    expect(bucket, Buckets.documents);
                    expect(path, 'uid-1/camp-1/surat.pdf');
                    return 'https://example.invalid/signed?token=short60s';
                  },
                  launchExternal: (uri) async {
                    launchedUri = uri;
                    return true;
                  },
                ),
                child: const Text('Buka PDF'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Buka PDF'));
      await tester.pumpAndSettle();

      expect(signedUrlCalls, 1);
      expect(launchedUri?.toString(), 'https://example.invalid/signed?token=short60s');
    },
  );
}
