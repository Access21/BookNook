/// Turns a downloaded Project Gutenberg plain-text file into pages for the
/// in-app reader. Pure functions, so they can run in a background isolate
/// and be unit tested.
abstract final class EbookText {
  /// Roughly one printed page.
  static const int targetPageChars = 1600;

  static final RegExp _start = RegExp(
    r'^\*\*\*\s*START OF (THE|THIS) PROJECT GUTENBERG EBOOK.*$',
    multiLine: true,
    caseSensitive: false,
  );
  static final RegExp _end = RegExp(
    r'^\*\*\*\s*END OF (THE|THIS) PROJECT GUTENBERG EBOOK.*$',
    multiLine: true,
    caseSensitive: false,
  );

  /// The book itself, without Project Gutenberg's header and license
  /// footer (the full file, license included, stays on the device).
  static String body(String raw) {
    final text = raw
        .replaceAll('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    final start = _start.firstMatch(text);
    final from = start == null ? 0 : start.end;
    final end = _end.firstMatch(text.substring(from));
    final to = end == null ? text.length : from + end.start;
    return text.substring(from, to).trim();
  }

  /// Paragraphs separated by blank lines, with Gutenberg's hard line breaks
  /// joined back together.
  static List<String> paragraphs(String body) {
    return body
        .split(RegExp(r'\n[ \t]*\n+'))
        .map(
          (block) => block
              .split('\n')
              .map((line) => line.trim())
              .where((line) => line.isNotEmpty)
              .join(' '),
        )
        .where((paragraph) => paragraph.isNotEmpty)
        .toList(growable: false);
  }

  /// Groups paragraphs into pages of about [target] characters. Very long
  /// paragraphs are split between sentences.
  static List<String> paginate(
    List<String> paragraphs, {
    int target = targetPageChars,
  }) {
    final pages = <String>[];
    final buffer = StringBuffer();
    for (final paragraph in paragraphs) {
      for (final piece in _pieces(paragraph, target * 2)) {
        if (buffer.isNotEmpty && buffer.length + piece.length > target) {
          pages.add(buffer.toString());
          buffer.clear();
        }
        if (buffer.isNotEmpty) {
          buffer.write('\n\n');
        }
        buffer.write(piece);
      }
    }
    if (buffer.isNotEmpty) {
      pages.add(buffer.toString());
    }
    return pages;
  }

  /// Everything at once: raw file text to reader pages.
  static List<String> pagesFromRaw(String raw) =>
      paginate(paragraphs(body(raw)));

  static Iterable<String> _pieces(String paragraph, int max) sync* {
    if (paragraph.length <= max) {
      yield paragraph;
      return;
    }
    final buffer = StringBuffer();
    for (final sentence in paragraph.split(RegExp(r'(?<=[.!?])\s+'))) {
      if (buffer.isNotEmpty && buffer.length + sentence.length + 1 > max) {
        yield buffer.toString();
        buffer.clear();
      }
      if (buffer.isNotEmpty) {
        buffer.write(' ');
      }
      buffer.write(sentence);
    }
    if (buffer.isNotEmpty) {
      yield buffer.toString();
    }
  }
}
