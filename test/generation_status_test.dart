// Tests generation overload/fallback rules and the GenerationStatusAction
// status dialog interactions.

import 'package:askagain/services/generation.dart';
import 'package:askagain/services/generation_input.dart';
import 'package:askagain/services/generation_job.dart';
import 'package:askagain/ui/generation_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const overloadedError =
      'FirebaseAIException: Server Error [500]: '
      '{"error":{"code":500,"message":"This model is currently experiencing '
      'high demand. Please try again later.","status":"INTERNAL"}}';

  // --- Overload Classification & Model Chain ---
  group('Generation failure rules and model chain', () {
    test(
      'provider overload is retryable but quota and other 500 errors are not',
      () {
        expect(isTemporaryGenerationFailure(overloadedError), isTrue);
        expect(
          isTemporaryGenerationFailure('Server Error [500]: broken config'),
          isFalse,
        );
        expect(
          isTemporaryGenerationFailure('Server Error [429]: quota exceeded'),
          isFalse,
        );

        final message = generationFailureMessage(overloadedError);
        expect(message, contains('server-capacity'));
        expect(message, isNot(contains('FirebaseAIException')));
        expect(message, isNot(contains('"error"')));
      },
    );

    test('model fallback chain uses active Gemini 3 models instead of deprecated 2.5 models', () {
      expect(Generation.modelChain, contains('gemini-3.5-flash-lite'));
      expect(Generation.modelChain, isNot(contains('gemini-2.5-flash')));
      expect(Generation.modelChain, isNot(contains('gemini-2.5-flash-lite')));
      expect(
        isModelUnavailableForFallback(
          'This model models/gemini-2.5-flash is no longer available to new users.',
        ),
        isTrue,
      );
    });
  });

  // --- Status Dialog Widget Behavior ---
  group('GenerationStatusAction dialog', () {
    final job = GenerationJob.instance;

    setUp(() {
      job.visible = true;
      job.running = false;
      job.cancelling = false;
      job.resultId = null;
      job.error = null;
      job.retryAfter = null;
      job.stage = 'Writing batch 1 of 1…';
      job.totalBatches = 1;
      job.completedBatches = 0;
    });

    tearDown(() {
      job.running = false;
      job.cancelling = false;
      job.error = null;
      job.resultId = null;
      job.retryAfter = null;
      job.dismiss();
    });

    Future<void> openStatusDialog(WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: GenerationStatusAction())),
      );
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets(
      'running dialog has Cancel left of Close and Close preserves work',
      (tester) async {
        job.running = true;
        await openStatusDialog(tester);

        expect(find.text('Dismiss'), findsNothing);
        expect(
          tester.getCenter(find.text('Cancel')).dx,
          lessThan(tester.getCenter(find.text('Close')).dx),
        );

        await tester.tap(find.text('Close'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(job.running, isTrue);
        expect(job.visible, isTrue);
      },
    );

    testWidgets(
      'paused dialog has Cancel, Close, Retry and Cancel ends the job',
      (tester) async {
        job.error = generationFailureMessage(overloadedError);
        job.stage = 'Generation paused';
        await openStatusDialog(tester);

        expect(find.text('Dismiss'), findsNothing);
        expect(
          tester.getCenter(find.text('Cancel')).dx,
          lessThan(tester.getCenter(find.text('Close')).dx),
        );
        expect(
          tester.getCenter(find.text('Close')).dx,
          lessThan(tester.getCenter(find.text('Retry')).dx),
        );

        await tester.tap(find.text('Cancel'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(job.visible, isFalse);
        expect(job.stage, 'Generation cancelled');
        expect(job.error, isNull);
      },
    );

    testWidgets('saving cannot be cancelled and completion offers review', (
      tester,
    ) async {
      job.running = true;
      job.stage = 'Saving question set…';
      await openStatusDialog(tester);

      expect(find.text('Cancel'), findsNothing);
      await tester.tap(find.text('Close'));
      await tester.pump(const Duration(milliseconds: 300));

      job.running = false;
      job.resultId = 'notes-demo';
      await openStatusDialog(tester);
      expect(find.text('Review Questions'), findsOneWidget);
      expect(find.text('Cancel'), findsNothing);
    });
  });
}
