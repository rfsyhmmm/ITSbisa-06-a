import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:itsbisa/models/campaign_extras.dart';
import 'package:itsbisa/services/campaign_service.dart';
import 'package:itsbisa/widgets/refresh_visible_page.dart';

class _PollingTestPage extends StatefulWidget {
  const _PollingTestPage({
    required this.onRefresh,
    required this.active,
  });

  final VoidCallback onRefresh;
  final bool active;

  @override
  State<_PollingTestPage> createState() => _PollingTestPageState();
}

class _PollingTestPageState extends State<_PollingTestPage>
    with RefreshVisiblePage<_PollingTestPage> {
  @override
  bool get activeForRefresh => widget.active;

  @override
  Duration? get fallbackPollInterval => const Duration(milliseconds: 50);

  @override
  Future<void> refreshVisibleData() async => widget.onRefresh();

  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('Polling'));
}

class _DefaultPollTestPage extends StatefulWidget {
  const _DefaultPollTestPage({required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  State<_DefaultPollTestPage> createState() => _DefaultPollTestPageState();
}

class _DefaultPollTestPageState extends State<_DefaultPollTestPage>
    with RefreshVisiblePage<_DefaultPollTestPage> {
  @override
  Future<void> refreshVisibleData() async => widget.onRefresh();

  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('Default'));
}

void main() {
  group('Draft submission tracking (#5/#6)', () {
    setUp(CampaignService.resetSubmittedTrackingForTest);
    tearDown(CampaignService.resetSubmittedTrackingForTest);

    test('shouldSaveDraft is true before any submission', () {
      final t0 = DateTime.utc(2026, 4, 1, 10, 0, 0);

      expect(
        CampaignService.shouldSaveDraft(type: 'money', formStartedAt: t0),
        isTrue,
      );
      expect(
        CampaignService.shouldSaveDraft(type: 'goods', formStartedAt: t0),
        isTrue,
      );
      expect(CampaignService.wasSubmittedSince('money', t0), isFalse);
      expect(CampaignService.wasSubmittedSince('goods', t0), isFalse);
    });

    test(
      'marking money submitted suppresses saving draft for earlier form',
      () {
        final t0 = DateTime.utc(2026, 4, 1, 10, 0, 0);
        final t1 = DateTime.utc(2026, 4, 1, 10, 5, 0);

        CampaignService.markCampaignSubmitted('money', at: t1);

        expect(CampaignService.wasSubmittedSince('money', t0), isTrue);
        expect(CampaignService.wasSubmittedSince('money', t1), isTrue);
        expect(
          CampaignService.shouldSaveDraft(type: 'money', formStartedAt: t0),
          isFalse,
        );
      },
    );

    test('goods draft tracking is independent from money submission', () {
      final t0 = DateTime.utc(2026, 4, 1, 10, 0, 0);
      final t1 = DateTime.utc(2026, 4, 1, 10, 5, 0);

      CampaignService.markCampaignSubmitted('money', at: t1);

      expect(
        CampaignService.shouldSaveDraft(type: 'goods', formStartedAt: t0),
        isTrue,
      );
      expect(CampaignService.wasSubmittedSince('goods', t0), isFalse);
    });

    test('new money form opened after submission allows saving draft again', () {
      final t1 = DateTime.utc(2026, 4, 1, 10, 5, 0);
      final t2 = DateTime.utc(2026, 4, 1, 10, 6, 0);

      CampaignService.markCampaignSubmitted('money', at: t1);

      expect(CampaignService.wasSubmittedSince('money', t2), isFalse);
      expect(
        CampaignService.shouldSaveDraft(type: 'money', formStartedAt: t2),
        isTrue,
      );
    });

    test(
      'saveFormDraft returns immediately without touching Supabase when already submitted',
      () async {
        final t0 = DateTime.utc(2026, 4, 1, 10, 0, 0);
        final t1 = DateTime.utc(2026, 4, 1, 10, 5, 0);

        CampaignService.markCampaignSubmitted('money', at: t1);

        await expectLater(
          CampaignService.saveFormDraft(
            'money',
            const {'title': 'Draf yang tidak boleh tersimpan ulang'},
            formStartedAt: t0,
          ),
          completes,
        );
      },
    );
  });

  group('Pending review submission details (#8)', () {
    test(
      'CampaignBeneficiaryInfo.fromMap parses populated and nullable fields',
      () {
        final full = CampaignBeneficiaryInfo.fromMap({
          'recipient_type': 'Mahasiswa',
          'recipient_name': 'Budi Santoso',
          'is_self': false,
          'identity_number': '5025211001',
          'contact_phone': '081234567890',
        });

        expect(full.recipientType, 'Mahasiswa');
        expect(full.recipientName, 'Budi Santoso');
        expect(full.isSelf, isFalse);
        expect(full.identityNumber, '5025211001');
        expect(full.contactPhone, '081234567890');

        final minimal = CampaignBeneficiaryInfo.fromMap({
          'recipient_type': 'Keluarga',
          'recipient_name': 'Siti Aminah',
          'is_self': true,
          'identity_number': null,
          'contact_phone': null,
        });

        expect(minimal.recipientType, 'Keluarga');
        expect(minimal.recipientName, 'Siti Aminah');
        expect(minimal.isSelf, isTrue);
        expect(minimal.identityNumber, isNull);
        expect(minimal.contactPhone, isNull);
      },
    );

    test('CampaignDocumentItem detects PDF extensions and maps labels', () {
      const lowerPdf = CampaignDocumentItem(
        type: 'consent',
        fileName: 'surat_izin.pdf',
        url: 'https://example.com/surat_izin.pdf',
      );
      const upperPdf = CampaignDocumentItem(
        type: 'pendukung',
        fileName: 'KWITANSI.PDF',
        url: 'https://example.com/KWITANSI.PDF',
      );
      const jpgDoc = CampaignDocumentItem(
        type: 'pendukung',
        fileName: 'ktm.jpg',
        url: 'https://example.com/ktm.jpg',
      );
      const pngDoc = CampaignDocumentItem(
        type: 'pendukung',
        fileName: 'bukti.png',
        url: 'https://example.com/bukti.png',
      );

      expect(lowerPdf.isPdf, isTrue);
      expect(upperPdf.isPdf, isTrue);
      expect(jpgDoc.isPdf, isFalse);
      expect(pngDoc.isPdf, isFalse);

      expect(lowerPdf.label, 'Surat persetujuan penerima');
      expect(upperPdf.label, 'Dokumen pendukung');
      expect(jpgDoc.label, 'Dokumen pendukung');
    });

    test('CampaignSubmissionDetails.isEmpty reflects beneficiary and documents', () {
      const beneficiary = CampaignBeneficiaryInfo(
        recipientType: 'Mahasiswa',
        recipientName: 'Ani Wijaya',
        isSelf: true,
      );
      const doc = CampaignDocumentItem(
        type: 'pendukung',
        fileName: 'bukti.pdf',
        url: 'https://example.com/bukti.pdf',
      );

      expect(const CampaignSubmissionDetails().isEmpty, isTrue);
      expect(
        const CampaignSubmissionDetails(beneficiary: beneficiary).isEmpty,
        isFalse,
      );
      expect(
        const CampaignSubmissionDetails(documents: [doc]).isEmpty,
        isFalse,
      );
      expect(
        const CampaignSubmissionDetails(
          beneficiary: beneficiary,
          documents: [doc],
        ).isEmpty,
        isFalse,
      );
    });
  });

  group('RefreshVisiblePage fallback polling & lifecycle (#9/#20)', () {
    testWidgets(
      'periodic polling runs while visible, pauses on inactive/route push, resumes on pop, and cleans up timers',
      (tester) async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        var refreshes = 0;
        final navigator = GlobalKey<NavigatorState>();
        final observers = <NavigatorObserver>[dataRouteObserver];

        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navigator,
            navigatorObservers: observers,
            home: _PollingTestPage(
              active: true,
              onRefresh: () => refreshes++,
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 160));
        expect(refreshes, greaterThanOrEqualTo(3));

        // Deactivating stops periodic polling.
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navigator,
            navigatorObservers: observers,
            home: _PollingTestPage(
              active: false,
              onRefresh: () => refreshes++,
            ),
          ),
        );
        final countAfterInactive = refreshes;
        await tester.pump(const Duration(milliseconds: 160));
        expect(refreshes, countAfterInactive);

        // Re-activating resumes periodic polling.
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navigator,
            navigatorObservers: observers,
            home: _PollingTestPage(
              active: true,
              onRefresh: () => refreshes++,
            ),
          ),
        );
        final countOnReactivate = refreshes;
        await tester.pump(const Duration(milliseconds: 160));
        expect(refreshes, greaterThanOrEqualTo(countOnReactivate + 3));

        // Pushing another route triggers didPushNext and stops polling.
        navigator.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => const Scaffold()),
        );
        await tester.pumpAndSettle();
        final countWhileCovered = refreshes;
        await tester.pump(const Duration(milliseconds: 160));
        expect(refreshes, countWhileCovered);

        // Popping back triggers didPopNext and resumes polling.
        navigator.currentState!.pop();
        await tester.pumpAndSettle();
        final countAfterPop = refreshes;
        expect(countAfterPop, greaterThan(countWhileCovered));
        await tester.pump(const Duration(milliseconds: 160));
        expect(refreshes, greaterThanOrEqualTo(countAfterPop + 3));

        // Unmounting disposes timers cleanly (zero pending timers).
        await tester.pumpWidget(const SizedBox());
        final countAfterDispose = refreshes;
        await tester.pump(const Duration(milliseconds: 160));
        expect(refreshes, countAfterDispose);
      },
    );

    testWidgets(
      'default fallbackPollInterval (null) does not fire periodic refreshes',
      (tester) async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        var refreshes = 0;

        await tester.pumpWidget(
          MaterialApp(
            navigatorObservers: [dataRouteObserver],
            home: _DefaultPollTestPage(onRefresh: () => refreshes++),
          ),
        );

        await tester.pump(const Duration(seconds: 5));
        expect(refreshes, 0);

        await tester.pumpWidget(const SizedBox());
      },
    );
  });
}
