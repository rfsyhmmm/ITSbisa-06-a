import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/widgets/share_campaign_sheet.dart';

void main() {
  Campaign sample({
    String type = 'money',
    int target = 5000000,
    int collected = 1250000,
    int daysLeft = 10,
  }) => Campaign(
    id: 'camp-1',
    title: 'Bantuan UKT Mahasiswa ITS',
    organizer: 'BEM ITS',
    category: 'Pendidikan',
    targetAmount: target,
    collectedAmount: collected,
    daysLeft: daysLeft,
    campaignType: type,
  );

  test('buildCampaignShareText formats money campaign with progress', () {
    final text = buildCampaignShareText(sample());
    expect(text, contains('Bantuan UKT Mahasiswa ITS'));
    expect(text, contains('Jenis: Bantuan Dana (Pendidikan)'));
    expect(text, contains('Penggalang: BEM ITS'));
    expect(text, contains('Terkumpul: Rp1.250.000 dari Rp5.000.000'));
    expect(text, contains('Sisa waktu: 10 hari'));
  });

  test('buildCampaignShareText formats goods campaign without rupiah target', () {
    final text = buildCampaignShareText(
      sample(type: 'goods', target: 0, collected: 0, daysLeft: 5),
    );
    expect(text, contains('Bantuan UKT Mahasiswa ITS'));
    expect(text, contains('Jenis: Bantuan Barang (Pendidikan)'));
    expect(text, isNot(contains('Terkumpul:')));
    expect(text, contains('Sisa waktu: 5 hari'));
  });

  testWidgets('ShareCampaignSheet renders preview and share actions', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => ShareCampaignSheet.show(context, sample()),
              child: const Text('Buka'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();

    expect(find.text('Bagikan Kampanye'), findsOneWidget);
    expect(find.text('Salin Pesan Kampanye'), findsOneWidget);
    expect(find.text('Bagikan ke WhatsApp'), findsOneWidget);
    expect(find.text('Bagikan lewat Email'), findsOneWidget);
  });
}
