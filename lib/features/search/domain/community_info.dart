/// How readers on Open Library rated a book: how many gave each star value.
class RatingSummary {
  RatingSummary({required List<int> counts})
    : assert(counts.length == 5, 'One count per star value, 1 to 5'),
      counts = List.unmodifiable(counts);

  /// Ratings per star value: `counts[0]` is 1 star, `counts[4]` is 5 stars.
  final List<int> counts;

  int get total => counts.fold(0, (sum, count) => sum + count);

  /// The mean star rating, or 0 when nobody has rated the book.
  double get average {
    final total = this.total;
    if (total == 0) {
      return 0;
    }
    var weighted = 0;
    for (var star = 1; star <= 5; star++) {
      weighted += star * counts[star - 1];
    }
    return weighted / total;
  }

  /// How many readers gave exactly [stars] stars (1 to 5).
  int countFor(int stars) => counts[stars - 1];

  /// The share of ratings with exactly [stars] stars, from 0.0 to 1.0.
  double shareOf(int stars) => total == 0 ? 0 : countFor(stars) / total;
}

/// What is known about a book beyond the first answer: its Open Library
/// work, readers' ratings and synopsis, and a Google Books description.
class CommunityInfo {
  const CommunityInfo({
    this.workKey,
    this.ratings,
    this.synopsis,
    this.description,
    this.error,
  });

  /// The Open Library work, or null if the book wasn't found there.
  final String? workKey;

  /// Readers' ratings, or null if nobody has rated it yet.
  final RatingSummary? ratings;

  /// The work's synopsis, or null if it has none.
  final String? synopsis;

  /// The publisher's description from Google Books, when the book page
  /// had none of its own.
  final String? description;

  /// Set when Open Library couldn't be reached.
  final Object? error;
}
