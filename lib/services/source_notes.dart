import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../data/study_rules.dart';

/// Represents extracted study material (pasted text or a PDF document) split
/// into numbered pages and identified by a content fingerprint.
class Notes {
  static const _maxPages = 80;
  static const _maxPastedCharacters = 160000;
  static const _maxTextChunkCharacters = 4000;
  static const _minChunkBreakOffset = 1000;
  static const _maxPdfBytes = 24 * 1024 * 1024;
  static const _minPdfPageCharacters = 30;

  static final _ignoredPdfHeadingPattern = RegExp(
    r'^(table of contents|references|bibliography)\s*[\r\n]',
    caseSensitive: false,
  );
  static final _codeModePattern = RegExp(
    r'\b(function|class|return|compile|for loop)\b',
    caseSensitive: false,
  );
  static final _statsModePattern = RegExp(
    r'\b(variance|standard deviation|p-value|regression)\b',
    caseSensitive: false,
  );
  static final _mathModePattern = RegExp(
    r'[=√∑]|\b(calculate|equation)\b',
    caseSensitive: false,
  );

  Notes(this.name, this.pages, this.fingerprint, {this.isPdf = false}) {
    if (pages.isEmpty) {
      throw const FormatException(
        'No readable text found. Paste the text from your notes.',
      );
    }
    if (pages.length > _maxPages) {
      throw const FormatException(
        'Choose a document with at most 80 meaningful pages.',
      );
    }
  }

  /// Creates [Notes] from raw pasted text, splitting long inputs into
  /// ~4,000-character pages on natural paragraph, line, or word boundaries.
  factory Notes.text(String name, String raw) {
    final clean = raw.trim();
    if (clean.length > _maxPastedCharacters) {
      throw const FormatException('Paste up to 160,000 characters.');
    }

    final pages = _splitTextIntoPages(clean);
    return Notes(name, pages, digest(clean.replaceAll(RegExp(r'\s+'), ' ')));
  }

  final String name;
  final String fingerprint;
  final Map<int, String> pages;
  final bool isPdf;

  // --- Derived Properties ---

  /// Heuristically classifies the source material's primary study mode.
  String get mode {
    final text = pages.values.join(' ');
    final hasCode = _codeModePattern.hasMatch(text);
    final hasStats = _statsModePattern.hasMatch(text);
    final hasMath = _mathModePattern.hasMatch(text);

    if (hasCode && hasMath) return 'Mixed';
    if (hasCode) return 'Programming';
    if (hasStats) return 'Statistics';
    if (hasMath) return 'Calculation';
    return 'Theory';
  }

  // --- Static Utilities & Loaders ---

  /// Computes a SHA-256 hex digest of [text] for deduplication and resume keys.
  static String digest(String text) =>
      sha256.convert(utf8.encode(text)).toString();

  /// Returns the maximum question count allowed for [pages].
  static int limit(Map<int, String> pages) => questionLimit(pages);

  /// Opens the system file picker for a PDF and extracts its meaningful pages.
  /// Returns `null` if the user cancels the picker.
  static Future<Notes?> pdf() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (file == null) return null;

    if ((await file.length() ?? 0) > _maxPdfBytes) {
      throw const FormatException('Choose a PDF smaller than 24 MB.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw const FormatException('Could not read the selected PDF.');
    }
    if (bytes.length > _maxPdfBytes) {
      throw const FormatException('Choose a PDF smaller than 24 MB.');
    }

    final extracted = _extractPdfPages(bytes);
    final pages = _filterMeaningfulPages(extracted);
    return Notes(
      file.name,
      pages,
      digest(pages.values.join(' ').replaceAll(RegExp(r'\s+'), ' ')),
      isPdf: true,
    );
  }

  // --- Private Helpers ---

  static Map<int, String> _splitTextIntoPages(String clean) {
    final pages = <int, String>{};
    if (clean.isEmpty) return pages;
    if (clean.length <= _maxTextChunkCharacters) {
      pages[1] = clean;
      return pages;
    }

    var offset = 0;
    var page = 1;
    while (offset < clean.length) {
      var end = offset + _maxTextChunkCharacters;
      if (end >= clean.length) {
        end = clean.length;
      } else {
        end = _findChunkBoundary(clean, offset, end);
      }

      final slice = clean.substring(offset, end).trim();
      if (slice.isNotEmpty) {
        pages[page++] = slice;
      }

      offset = end;
      while (offset < clean.length &&
          (clean[offset] == '\n' || clean[offset] == ' ')) {
        offset++;
      }
    }
    return pages;
  }

  static int _findChunkBoundary(String text, int offset, int maxEnd) {
    final minBreak = offset + _minChunkBreakOffset;
    final paragraphBreak = text.lastIndexOf('\n\n', maxEnd);
    if (paragraphBreak > minBreak) return paragraphBreak;

    final lineBreak = text.lastIndexOf('\n', maxEnd);
    if (lineBreak > minBreak) return lineBreak;

    final spaceBreak = text.lastIndexOf(' ', maxEnd);
    if (spaceBreak > minBreak) return spaceBreak;

    return maxEnd;
  }

  static List<String> _extractPdfPages(List<int> bytes) {
    PdfDocument? document;
    try {
      document = PdfDocument(inputBytes: bytes);
      final extractor = PdfTextExtractor(document);
      return List<String>.generate(
        document.pages.count,
        (index) =>
            extractor.extractText(startPageIndex: index, endPageIndex: index),
        growable: false,
      );
    } catch (_) {
      throw const FormatException(
        'Could not read this PDF. Use an unlocked PDF with selectable text.',
      );
    } finally {
      document?.dispose();
    }
  }

  static Map<int, String> _filterMeaningfulPages(List<String> extracted) {
    final pages = <int, String>{};
    for (var i = 0; i < extracted.length; i++) {
      final text = extracted[i].trim();
      if (text.length >= _minPdfPageCharacters &&
          !_ignoredPdfHeadingPattern.hasMatch(text)) {
        pages[i + 1] = text;
      }
    }
    return pages;
  }
}
