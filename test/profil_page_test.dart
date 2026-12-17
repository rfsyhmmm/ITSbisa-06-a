import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:itsbisa/models/campaign_extras.dart';
import 'package:itsbisa/models/profile_data.dart';
import 'package:itsbisa/screens/profil/profil_page.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/widgets/primary_button.dart';

void main() {
  testWidgets('Admin loaded from profile can open named admin route', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ProfilPage(
          onLoadProfile: () async => ProfileViewData.fromPayoutInfo(
            const PayoutInfo(fullName: 'Admin ITS', role: 'admin'),
            email: 'admin@its.ac.id',
          ),
        ),
        routes: {
          AppRoutes.admin: (_) =>
              const Scaffold(body: Text('Dashboard admin uji')),
        },
      ),
    );
    await tester.pumpAndSettle();
    final panel = find.text('Panel Admin');
    expect(panel, findsOneWidget);
    await tester.ensureVisible(panel);
    await tester.tap(panel);
    await tester.pumpAndSettle();
    expect(find.text('Dashboard admin uji'), findsOneWidget);
  });

  test('Profile edits retain admin identity independently of payout data', () {
    final admin = ProfileViewData.fromPayoutInfo(
      const PayoutInfo(role: 'admin'),
      email: 'admin@its.ac.id',
    );
    expect(admin.isAdmin, isTrue);
    expect(
      admin.copyWith(fullName: 'Nama Baru', payout: const PayoutInfo()).isAdmin,
      isTrue,
    );
    expect(ProfileViewData.sample().isAdmin, isFalse);
  });

  testWidgets('ProfilPage renders S01.05 layout without admin section', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: ProfilPage()));

    expect(find.text('Profil'), findsOneWidget);
    expect(find.text('Sahabat ITS'), findsNWidgets(2));
    expect(find.text('sahabat@student.its.ac.id'), findsOneWidget);
    expect(find.text('Ubah Profil'), findsOneWidget);
    expect(find.text('Rekening & e-wallet'), findsOneWidget);
    expect(find.text('Bank Contoh · • • • • 0000'), findsOneWidget);
    expect(find.text('Atur Rekening'), findsOneWidget);
    expect(find.text('Lencana donatur'), findsOneWidget);
    expect(
      find.text('Koleksi lencana dari partisipasi donasi berhasil Anda.'),
      findsOneWidget,
    );
    expect(find.text('Keluar dari akun'), findsOneWidget);
    expect(find.text('Perubahan berhasil disimpan'), findsNothing);
    expect(find.text('Panel Admin'), findsNothing);
    expect(find.text('Ajukan kampanye'), findsNothing);
  });

  testWidgets('ProfilPage displays saved feedback when initialized', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: ProfilPage(initialSavedFeedback: true)),
    );

    expect(find.text('Perubahan berhasil disimpan'), findsOneWidget);
  });

  testWidgets('Lihat Lencana opens the donor badges route', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: const ProfilPage(),
        routes: {
          AppRoutes.badges: (_) =>
              const Scaffold(body: Text('Daftar lencana uji')),
        },
      ),
    );

    final button = find.text('Lihat Lencana');
    final primaryButton = find.ancestor(
      of: button,
      matching: find.byType(PrimaryButton),
    );
    expect(tester.widget<PrimaryButton>(primaryButton).height, 46);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.text('Daftar lencana uji'), findsOneWidget);
  });

  testWidgets('Ubah Profil updates name and shows saved feedback', (
    tester,
  ) async {
    String? savedName;
    await tester.pumpWidget(
      MaterialApp(
        home: ProfilPage(
          onSaveProfile: (name) async {
            savedName = name;
          },
        ),
      ),
    );

    await tester.tap(find.text('Ubah Profil'));
    await tester.pumpAndSettle();

    final nameField = find.byType(TextFormField).first;
    await tester.enterText(nameField, 'Budi Santoso');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(savedName, 'Budi Santoso');
    expect(find.text('Budi Santoso'), findsOneWidget);
    expect(find.text('Perubahan berhasil disimpan'), findsOneWidget);
  });

  testWidgets('Atur Rekening updates payout summary and shows saved feedback', (
    tester,
  ) async {
    PayoutInfo? savedPayout;
    await tester.pumpWidget(
      MaterialApp(
        home: ProfilPage(
          onSavePayout: (updated) async {
            savedPayout = updated;
          },
        ),
      ),
    );

    await tester.tap(find.text('Atur Rekening'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Siti Aminah');
    await tester.enterText(fields.at(1), 'BNI');
    await tester.enterText(fields.at(2), '0123456789');
    await tester.enterText(fields.at(3), 'Siti Aminah');

    await tester.ensureVisible(find.text('Simpan'));
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(savedPayout?.bankName, 'BNI');
    expect(find.text('BNI · • • • • 6789'), findsOneWidget);
    expect(find.text('Perubahan berhasil disimpan'), findsOneWidget);
  });

  testWidgets('Back button and Keluar dari akun trigger callbacks', (
    tester,
  ) async {
    var wentBack = false;
    var signedOut = false;

    await tester.pumpWidget(
      MaterialApp(
        home: ProfilPage(
          onBack: () => wentBack = true,
          onSignOut: () async => signedOut = true,
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pump();
    expect(wentBack, isTrue);

    final logoutButton = find.text('Keluar dari akun');
    await tester.ensureVisible(logoutButton);
    await tester.tap(logoutButton);
    await tester.pumpAndSettle();

    expect(find.text('Keluar dari akun?'), findsOneWidget);
    expect(
      find.text(
        'Anda perlu masuk kembali untuk berdonasi atau mengelola kampanye.',
      ),
      findsOneWidget,
    );
    expect(find.text('Tetap Masuk'), findsOneWidget);
    expect(find.text('Ya, Keluar'), findsOneWidget);

    await tester.tap(find.text('Tetap Masuk'));
    await tester.pumpAndSettle();
    expect(signedOut, isFalse);
    expect(find.text('Keluar dari akun?'), findsNothing);

    await tester.tap(logoutButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya, Keluar'));
    await tester.pumpAndSettle();

    expect(signedOut, isTrue);
  });

  test('ProfileViewData maps PayoutInfo and masks account numbers', () {
    const info = PayoutInfo(
      fullName: '',
      payoutMethod: 'bank',
      bankName: 'Mandiri',
      accountNumber: '9876543210',
      accountHolder: 'Mahasiswa ITS',
    );
    final data = ProfileViewData.fromPayoutInfo(
      info,
      email: 'mhs@student.its.ac.id',
    );

    expect(data.fullName, 'Sahabat ITS');
    expect(data.email, 'mhs@student.its.ac.id');
    expect(data.hasPayout, isTrue);
    expect(data.payoutSummaryLine, 'Mandiri · • • • • 3210');
    expect(data.payoutHolderName, 'Mahasiswa ITS');
  });
}
