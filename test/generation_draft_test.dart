// Tests generated question draft validation, PDF quote matching, and visual
// summary node-limit scaling.

import 'package:askagain/services/generation_draft.dart';
import 'package:askagain/services/visual_summary_generation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const samplePage = 'Photosynthesis uses light energy to make glucose.';
  final defaultSettings = <String, dynamic>{
    'subject': 'biology',
    'chapter': 'plants',
  };
  final sampleDraft = <String, dynamic>{
    'prompt': 'What does photosynthesis use?',
    'answer': '• Light energy.\n• Carbon dioxide and water.',
    'page': 12,
    'evidence': 'uses light energy to make glucose',
    'responseFormat': 'Written answer',
    'type': 'Definition',
  };

  // --- Draft Validation ---
  group('buildGeneratedQuestion', () {
    test('accepts a sourced draft with an inferred question type', () {
      final question = buildGeneratedQuestion(
        sampleDraft,
        {12: samplePage},
        {},
        defaultSettings,
        'notes-1',
        0,
      );
      expect(question?['type'], 'Definition');
      expect(question?['page'], 12);
      expect(question?['approved'], false);
    });

    test('rejects unsupported and duplicate drafts', () {
      expect(
        buildGeneratedQuestion(
          {...sampleDraft, 'evidence': 'a passage absent from the page'},
          {12: samplePage},
          {},
          defaultSettings,
          'notes-1',
          0,
        ),
        isNull,
      );
      expect(
        buildGeneratedQuestion(
          sampleDraft,
          {12: samplePage},
          {normalizedQuestion(sampleDraft['prompt'] as String)},
          defaultSettings,
          'notes-1',
          0,
        ),
        isNull,
      );
    });
  });

  // --- Source Quote Matching ---
  group('matchesSourceQuote', () {
    test('tolerates PDF extraction artifacts', () {
      const pdfPage =
          'Carbon dioxide (CO2\r\n) is an invisible gas. It bakes a sweet, '
          'energy\uFFFDpacked sugar called glucose—releasing oxygen.';
      expect(
        matchesSourceQuote(pdfPage, 'Carbon dioxide (CO2) is an invisible gas'),
        isTrue,
      );
      expect(
        matchesSourceQuote(
          pdfPage,
          'energy-packed sugar called glucose - releasing oxygen',
        ),
        isTrue,
      );
      expect(
        matchesSourceQuote(
          pdfPage,
          'completely unrelated sentence not in text',
        ),
        isFalse,
      );
    });
  });

  // --- Visual Summary Node Limits ---
  group('visualSummaryAutoNodeLimit', () {
    test('scales logically by explanation depth', () {
      final fivePages = {
        for (var i = 1; i <= 5; i++) i: List.filled(1400, 'a').join(),
      };
      final quick = visualSummaryAutoNodeLimit(
        fivePages,
        explanationDepth: 'Quick review',
      );
      final balanced = visualSummaryAutoNodeLimit(
        fivePages,
        explanationDepth: 'Balanced',
      );
      final inDepth = visualSummaryAutoNodeLimit(
        fivePages,
        explanationDepth: 'In-depth',
      );

      expect(quick, inInclusiveRange(5, 9));
      expect(balanced, inInclusiveRange(11, 15));
      expect(inDepth, inInclusiveRange(17, 22));
      expect(quick, lessThan(balanced));
      expect(balanced, lessThan(inDepth));
    });
  });
}
