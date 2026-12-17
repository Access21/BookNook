import 'package:flutter/material.dart';

enum BookFormat {
  physical('physical', 'Physical book', 'Physical', Icons.menu_book_rounded),
  ebook('ebook', 'eBook', 'eBook', Icons.tablet_android_rounded),
  audiobook('audiobook', 'Audiobook', 'Audio', Icons.headphones_rounded);

  const BookFormat(this.dbValue, this.label, this.shortLabel, this.icon);

  /// Value stored in SQLite. Never rename these once released.
  final String dbValue;
  final String label;
  final String shortLabel;
  final IconData icon;

  bool get isAudio => this == BookFormat.audiobook;

  static BookFormat fromDb(Object? value) {
    for (final format in values) {
      if (format.dbValue == value) {
        return format;
      }
    }
    return BookFormat.physical;
  }
}
