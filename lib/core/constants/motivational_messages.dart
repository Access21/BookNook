// Gentle reading encouragements shown on the dashboard. One is picked per
// day so the message stays the same while the user hops between tabs.

abstract final class MotivationalMessages {
  static const List<String> all = [
    'Every page is a little adventure.',
    'A few pages a day still turns into whole worlds.',
    'Your next favorite book might be the one on your nightstand.',
    'Reading is a gift you give your future self.',
    'Slow reading is still reading. Enjoy the story.',
    'One more chapter? We won\'t tell anyone.',
    'Cozy up, open a book, and let the day go quiet.',
    'Books are the quietest and most patient of friends.',
    'Small reading moments add up to big adventures.',
    'There is always room on the shelf for one more story.',
    'Finished or not, every book teaches you something.',
    'Your reading nook misses you. Visit it today.',
  ];

  static String forDay(DateTime date) {
    final dayOfYear = date.difference(DateTime(date.year)).inDays;
    return all[dayOfYear % all.length];
  }
}
