import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/widgets/async_states.dart';

void main() {
  for (final code in ['PGRST202', 'PGRST204', '42703', '42883']) {
    testWidgets('Missing backend $code hides SQL and pointless retry', (
      tester,
    ) async {
      final error = PostgrestException(
        message: 'internal SQL schema details',
        code: code,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ErrorRetry(error: error, onRetry: () {}),
          ),
        ),
      );
      expect(
        find.text('Layanan belum siap. Hubungi pengelola.'),
        findsOneWidget,
      );
      expect(find.textContaining('internal SQL'), findsNothing);
      expect(find.text('Coba lagi'), findsNothing);
    });
  }
  testWidgets('Transient failure permits retry', (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ErrorRetry(
            error: Exception('network disconnected'),
            onRetry: () => retries++,
          ),
        ),
      ),
    );
    expect(find.textContaining('network disconnected'), findsNothing);
    await tester.tap(find.text('Coba lagi'));
    expect(retries, 1);
  });
  test('Expected validation preserved; database internals hidden', () {
    expect(
      friendlyError(
        const PostgrestException(
          message: 'Nominal donasi minimal Rp5.000',
          code: 'P0001',
        ),
      ),
      'Nominal donasi minimal Rp5.000',
    );
    expect(
      friendlyError(
        const PostgrestException(
          message: 'sensitive table constraint',
          code: '23514',
        ),
      ),
      isNot(contains('constraint')),
    );
    expect(
      isBackendUnavailable(
        FunctionException(
          status: 400,
          details: {'error': 'column redirect_url does not exist'},
        ),
      ),
      isTrue,
    );
  });
}
