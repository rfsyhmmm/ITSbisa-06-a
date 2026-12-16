import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/donation.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/screens/not_found_page.dart';
import 'package:itsbisa/widgets/campaign_explore_lists.dart';
import 'package:itsbisa/widgets/primary_button.dart';

void main() {
  Campaign campaign({
    String type = 'money',
    String status = 'active',
    DateTime? deadline,
  }) => Campaign(
    id: 'campaign',
    title: 'UKT',
    organizer: 'Penggalang',
    category: 'UKT',
    targetAmount: 10000,
    collectedAmount: 5000,
    daysLeft: 1,
    campaignType: type,
    status: status,
    deadline: deadline,
  );
  Donation donation({
    String? url,
    DateTime? expiry,
    String status = 'pending',
  }) => Donation(
    id: 'donation',
    campaignId: 'campaign',
    campaignTitle: 'UKT',
    amount: 5000,
    status: status,
    redirectUrl: url,
    expiryTime: expiry,
  );

  test('Only active money campaigns before deadline accept donations', () {
    final future = DateTime.now().add(const Duration(days: 1));
    expect(campaign(deadline: future).acceptsDonation, isTrue);
    expect(campaign(type: 'goods', deadline: future).acceptsDonation, isFalse);
    expect(
      campaign(status: 'pending_review', deadline: future).acceptsDonation,
      isFalse,
    );
    expect(
      campaign(status: 'completed', deadline: future).acceptsDonation,
      isFalse,
    );
    expect(
      campaign(deadline: DateTime.now().subtract(const Duration(seconds: 1)))
          .acceptsDonation,
      isFalse,
    );
  });

  test('RPC parsing retains campaign type and partial remaining day', () {
    final c = Campaign.fromMap({
      'id': 'campaign',
      'campaign_type': 'goods',
      'deadline': DateTime.now()
          .add(const Duration(minutes: 15))
          .toIso8601String(),
      'target_amount': null,
      'collected_amount': '0.00',
    });
    expect(c.isMoney, isFalse);
    expect(c.acceptsDonation, isFalse);
    expect(c.daysLeft, 1);
    expect(c.progress, 0);
  });

  test('Missing checkout URL is not mislabeled as expired', () {
    expect(donation().statusLabel, 'Checkout perlu diperiksa');
    expect(donation().canResumePayment, isFalse);
    expect(
      donation(
        url: 'https://app.sandbox.midtrans.com',
        expiry: DateTime.now().add(const Duration(days: 1)),
      ).canResumePayment,
      isTrue,
    );
    final expired = donation(
      url: 'https://app.sandbox.midtrans.com',
      expiry: DateTime.now().subtract(const Duration(seconds: 1)),
    );
    expect(expired.canResumePayment, isFalse);
    expect(expired.statusLabel, 'Menunggu konfirmasi kedaluwarsa');
    expect(donation(status: 'paid').statusLabel, 'Berhasil');
  });

  test('Invalid arguments and goods cannot enter money routes', () {
    expect(
      AppRoutes.onGenerateRoute(
        const RouteSettings(name: AppRoutes.donationForm),
      ),
      isNull,
    );
    expect(
      AppRoutes.onGenerateRoute(
        RouteSettings(
          name: AppRoutes.disbursement,
          arguments: campaign(type: 'goods'),
        ),
      ),
      isNull,
    );
  });

  testWidgets('Donasi on a money card opens campaign detail first', (
    tester,
  ) async {
    final item = campaign();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => HorizontalMoneyCampaignList(
              campaigns: [item],
              onOpen: (c, {bool donate = false}) => Navigator.pushNamed(
                context,
                resolveCampaignCardRoute(c, donate: donate),
                arguments: c,
              ),
            ),
          ),
        ),
        routes: {
          AppRoutes.campaignDetail: (context) {
            expect(ModalRoute.of(context)?.settings.arguments, same(item));
            return const Scaffold(body: Text('UC05'));
          },
          AppRoutes.donationForm: (_) => const Scaffold(body: Text('Form')),
        },
      ),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Donasi'));
    await tester.pumpAndSettle();
    expect(find.text('UC05'), findsOneWidget);
    expect(find.text('Form'), findsNothing);
  });

  testWidgets('Unknown route presents recovery page', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: const NotFoundPage(routeName: '/invalid')),
    );
    expect(find.text('Halaman tidak ditemukan'), findsWidgets);
    expect(find.text('Kembali'), findsOneWidget);
  });

  testWidgets('Busy submit button prevents another request', (tester) async {
    var requests = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PrimaryButton(
            label: 'Kirim',
            isLoading: true,
            onPressed: () => requests++,
          ),
        ),
      ),
    );
    await tester.tap(find.byType(FilledButton));
    expect(requests, 0);
  });
}
