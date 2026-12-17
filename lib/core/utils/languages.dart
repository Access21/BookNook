/// Turns language codes from book services ("en", "eng", "fil") into names.
String? languageName(String? code) {
  if (code == null) {
    return null;
  }
  final key = code.trim().toLowerCase();
  if (key.isEmpty) {
    return null;
  }
  const names = {
    'en': 'English',
    'eng': 'English',
    'fil': 'Filipino',
    'tl': 'Filipino',
    'tgl': 'Filipino',
    'es': 'Spanish',
    'spa': 'Spanish',
    'fr': 'French',
    'fre': 'French',
    'fra': 'French',
    'de': 'German',
    'ger': 'German',
    'deu': 'German',
    'it': 'Italian',
    'ita': 'Italian',
    'pt': 'Portuguese',
    'por': 'Portuguese',
    'nl': 'Dutch',
    'dut': 'Dutch',
    'nld': 'Dutch',
    'ru': 'Russian',
    'rus': 'Russian',
    'ja': 'Japanese',
    'jpn': 'Japanese',
    'zh': 'Chinese',
    'chi': 'Chinese',
    'zho': 'Chinese',
    'ko': 'Korean',
    'kor': 'Korean',
    'la': 'Latin',
    'lat': 'Latin',
    'el': 'Greek',
    'gre': 'Greek',
    'fi': 'Finnish',
    'fin': 'Finnish',
    'sv': 'Swedish',
    'swe': 'Swedish',
  };
  return names[key] ?? key.toUpperCase();
}

/// Cuts text to [max] characters, ending with an ellipsis when shortened.
String? limitText(String? value, int max) {
  if (value == null) {
    return null;
  }
  final trimmed = value.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  if (trimmed.length <= max) {
    return trimmed;
  }
  return '${trimmed.substring(0, max - 1).trimRight()}…';
}
