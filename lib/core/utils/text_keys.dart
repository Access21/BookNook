/// Builds comparison keys for duplicate detection: lower-case, letters and
/// digits only, with a leading article removed. "The Hobbit!" and "hobbit"
/// produce the same key.
String comparisonKey(String? value) {
  if (value == null) {
    return '';
  }
  var key = value.toLowerCase().trim();
  for (final article in const ['the ', 'a ', 'an ']) {
    if (key.startsWith(article)) {
      key = key.substring(article.length);
      break;
    }
  }
  return key.replaceAll(RegExp(r'[^a-z0-9]'), '');
}

/// Returns null for blank strings, otherwise the trimmed string.
String? cleanText(String? value) {
  if (value == null) {
    return null;
  }
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
