/// ISBN-10 and ISBN-13 validation and conversion.
abstract final class Isbn {
  static final RegExp _isbn10Pattern = RegExp(r'^\d{9}[\dX]$');
  static final RegExp _isbn13Pattern = RegExp(r'^\d{13}$');

  /// Removes spaces and hyphens and upper-cases a trailing x.
  static String normalize(String input) =>
      input.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

  static bool isValidIsbn10(String input) {
    final s = normalize(input);
    if (!_isbn10Pattern.hasMatch(s)) {
      return false;
    }
    var sum = 0;
    for (var i = 0; i < 10; i++) {
      final char = s[i];
      final value = char == 'X' ? 10 : int.parse(char);
      sum += value * (10 - i);
    }
    return sum % 11 == 0;
  }

  static bool isValidIsbn13(String input) {
    final s = normalize(input);
    if (!_isbn13Pattern.hasMatch(s)) {
      return false;
    }
    return _isbn13CheckDigit(s.substring(0, 12)) == int.parse(s[12]);
  }

  /// Converts a valid ISBN-10 to ISBN-13 (978 prefix), or returns null.
  static String? isbn10To13(String input) {
    final s = normalize(input);
    if (!isValidIsbn10(s)) {
      return null;
    }
    final core = '978${s.substring(0, 9)}';
    return '$core${_isbn13CheckDigit(core)}';
  }

  /// Converts a valid 978-prefixed ISBN-13 to ISBN-10, or returns null.
  static String? isbn13To10(String input) {
    final s = normalize(input);
    if (!isValidIsbn13(s) || !s.startsWith('978')) {
      return null;
    }
    final core = s.substring(3, 12);
    var sum = 0;
    for (var i = 0; i < 9; i++) {
      sum += int.parse(core[i]) * (10 - i);
    }
    final check = (11 - sum % 11) % 11;
    return '$core${check == 10 ? 'X' : check}';
  }

  static int _isbn13CheckDigit(String first12) {
    var sum = 0;
    for (var i = 0; i < 12; i++) {
      sum += int.parse(first12[i]) * (i.isEven ? 1 : 3);
    }
    return (10 - sum % 10) % 10;
  }
}
