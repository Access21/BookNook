import '../../../shared/models/book_format.dart';
import '../../../shared/models/reading_status.dart';

enum LibrarySort {
  title('Title', descendingByDefault: false),
  author('Author', descendingByDefault: false),
  dateAdded('Date added', descendingByDefault: true),
  dateStarted('Date started', descendingByDefault: true),
  dateFinished('Date finished', descendingByDefault: true),
  progress('Reading progress', descendingByDefault: true),
  rating('Rating', descendingByDefault: true);

  const LibrarySort(this.label, {required this.descendingByDefault});

  final String label;
  final bool descendingByDefault;
}

enum LibraryViewMode { grid, list }

const Object _unset = Object();

/// Search, filter and sort options for the library. Immutable.
class LibraryQuery {
  const LibraryQuery({
    this.search = '',
    this.statuses = const <ReadingStatus>{},
    this.formats = const <BookFormat>{},
    this.genre,
    this.minRating,
    this.favoritesOnly = false,
    this.archived = false,
    this.sort = LibrarySort.dateAdded,
    this.descending = true,
  });

  final String search;
  final Set<ReadingStatus> statuses;
  final Set<BookFormat> formats;
  final String? genre;
  final int? minRating;
  final bool favoritesOnly;

  /// When true the library shows archived books instead of active ones.
  final bool archived;
  final LibrarySort sort;
  final bool descending;

  int get activeFilterCount =>
      (statuses.isEmpty ? 0 : 1) +
      (formats.isEmpty ? 0 : 1) +
      (genre == null ? 0 : 1) +
      (minRating == null ? 0 : 1) +
      (favoritesOnly ? 1 : 0);

  bool get hasActiveFilters => activeFilterCount > 0;

  bool get isSearching => search.trim().isNotEmpty;

  LibraryQuery copyWith({
    String? search,
    Set<ReadingStatus>? statuses,
    Set<BookFormat>? formats,
    Object? genre = _unset,
    Object? minRating = _unset,
    bool? favoritesOnly,
    bool? archived,
    LibrarySort? sort,
    bool? descending,
  }) {
    return LibraryQuery(
      search: search ?? this.search,
      statuses: statuses ?? this.statuses,
      formats: formats ?? this.formats,
      genre: identical(genre, _unset) ? this.genre : genre as String?,
      minRating: identical(minRating, _unset)
          ? this.minRating
          : minRating as int?,
      favoritesOnly: favoritesOnly ?? this.favoritesOnly,
      archived: archived ?? this.archived,
      sort: sort ?? this.sort,
      descending: descending ?? this.descending,
    );
  }

  /// Same search, sort and archive view, with every filter removed.
  LibraryQuery withoutFilters() => LibraryQuery(
    search: search,
    archived: archived,
    sort: sort,
    descending: descending,
  );
}
