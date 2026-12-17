import 'package:flutter/material.dart';

enum ReadingStatus {
  wantToRead('want_to_read', 'Want to Read', Icons.bookmark_border_rounded),
  reading('reading', 'Currently Reading', Icons.auto_stories_rounded),
  paused('paused', 'Paused', Icons.pause_circle_outline_rounded),
  completed('completed', 'Completed', Icons.check_circle_outline_rounded),
  abandoned('abandoned', 'Abandoned', Icons.do_not_disturb_on_outlined);

  const ReadingStatus(this.dbValue, this.label, this.icon);

  /// Value stored in SQLite. Never rename these once released.
  final String dbValue;
  final String label;
  final IconData icon;

  String get shortLabel => switch (this) {
    ReadingStatus.wantToRead => 'Want to read',
    ReadingStatus.reading => 'Reading',
    ReadingStatus.paused => 'Paused',
    ReadingStatus.completed => 'Completed',
    ReadingStatus.abandoned => 'Abandoned',
  };

  static ReadingStatus fromDb(Object? value) {
    for (final status in values) {
      if (status.dbValue == value) {
        return status;
      }
    }
    return ReadingStatus.wantToRead;
  }
}
