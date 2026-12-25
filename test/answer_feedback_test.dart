// Tests retry policies and user-facing error formatting for AI answer checks.

import 'dart:async';

import 'package:askagain/services/answer_feedback.dart';
import 'package:askagain/services/generation_quota.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const testModels = ['primary-model', 'backup-model'];
  const connectionAbortError =
      'ClientException: Software caused connection abort, '
      'uri=https://firebasevertexai.googleapis.com/v1beta/projects/askagain/models/gemini-3.8-flash:generateContent';

  // --- Network Retry Policy ---
  group('AnswerFeedback.runCheckRequest', () {
    test('retries once on transient connection abort and succeeds', () async {
      var attempts = 0;
      final retryDelays = <Duration>[];

      final result = await AnswerFeedback.runCheckRequest<String>(
        models: testModels,
        wait: (delay) async => retryDelays.add(delay),
        run: (model) async {
          attempts++;
          if (attempts == 1) {
            throw Exception(connectionAbortError);
          }
          return 'ok:$model';
        },
      );

      expect(result, 'ok:primary-model');
      expect(attempts, 2);
      expect(retryDelays, [AnswerFeedback.networkRetryDelay]);
    });

    test('stops after one network retry so attempts stay bounded', () async {
      var attempts = 0;

      await expectLater(
        AnswerFeedback.runCheckRequest<String>(
          models: testModels,
          wait: (_) async {},
          run: (_) async {
            attempts++;
            throw Exception(connectionAbortError);
          },
        ),
        throwsException,
      );

      expect(attempts, 2);
    });

    test('does not retry timeouts or quota errors', () async {
      var timeoutAttempts = 0;
      await expectLater(
        AnswerFeedback.runCheckRequest<String>(
          models: testModels,
          wait: (_) async {},
          run: (_) async {
            timeoutAttempts++;
            throw TimeoutException('Timed out', const Duration(seconds: 60));
          },
        ),
        throwsA(isA<TimeoutException>()),
      );
      expect(timeoutAttempts, 1);

      var quotaAttempts = 0;
      await expectLater(
        AnswerFeedback.runCheckRequest<String>(
          models: testModels,
          wait: (_) async {},
          run: (_) async {
            quotaAttempts++;
            throw Exception('Quota exceeded [429]');
          },
        ),
        throwsException,
      );
      expect(quotaAttempts, 1);
    });
  });

  // --- User-Facing Error Formatting ---
  group('AnswerFeedback.failureMessage', () {
    test('formats clean user-facing error messages without raw URLs', () {
      final networkMessage = AnswerFeedback.failureMessage(
        Exception(connectionAbortError),
      );
      expect(networkMessage, contains('Connection was interrupted'));
      expect(networkMessage, isNot(contains('https://')));
      expect(networkMessage, isNot(contains('ClientException')));

      final timeoutMessage = AnswerFeedback.failureMessage(
        TimeoutException('Timed out', const Duration(seconds: 60)),
      );
      expect(timeoutMessage, contains('took too long'));

      final busyMessage = AnswerFeedback.failureMessage(
        Exception('Server Error [503]: Service unavailable'),
      );
      expect(busyMessage, contains('temporarily busy'));

      final stateMessage = AnswerFeedback.failureMessage(
        StateError('Write an answer first.'),
      );
      expect(stateMessage, 'Write an answer first.');

      final quotaMessage = AnswerFeedback.failureMessage(
        GenerationQuotaPause(
          'Gemini reached a per-minute limit.',
          DateTime.utc(2026, 12, 24, 10, 5),
        ),
      );
      expect(quotaMessage, contains('per-minute limit'));

      final unknownMessage = AnswerFeedback.failureMessage(
        Exception('Unexpected internal failure at https://internal.example'),
      );
      expect(unknownMessage, contains('Could not check your answer with AI'));
      expect(unknownMessage, isNot(contains('https://')));
    });
  });
}
