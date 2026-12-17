import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../shared/models/book.dart';
import '../../shared/models/book_format.dart';
import '../../shared/models/reading_status.dart';
import '../ebooks/ebook_providers.dart';
import '../settings/data/settings_store.dart';
import '../settings/settings_providers.dart';
import 'data/book_repository.dart';
import 'domain/book_rules.dart';
import 'domain/library_query.dart';

final bookRepositoryProvider = Provider<BookRepository>(
  (ref) => BookRepository(ref.watch(appDatabaseProvider)),
);

/// The library's current search, filters and sort order.
class LibraryQueryController extends Notifier<LibraryQuery> {
  @override
  LibraryQuery build() => const LibraryQuery();

  void setSearch(String search) => state = state.copyWith(search: search);

  void setSort(LibrarySort sort) {
    if (sort == state.sort) {
      state = state.copyWith(descending: !state.descending);
    } else {
      state = state.copyWith(sort: sort, descending: sort.descendingByDefault);
    }
  }

  void toggleStatus(ReadingStatus status) {
    final statuses = {...state.statuses};
    if (!statuses.remove(status)) {
      statuses.add(status);
    }
    state = state.copyWith(statuses: statuses);
  }

  /// Shows only books with [status], replacing other filters. Used by the
  /// dashboard shortcuts.
  void showOnlyStatus(ReadingStatus? status) {
    state = state.withoutFilters().copyWith(
      search: '',
      archived: false,
      statuses: status == null ? const <ReadingStatus>{} : {status},
    );
  }

  void applyFilters(LibraryQuery filters) {
    state = state.copyWith(
      statuses: filters.statuses,
      formats: filters.formats,
      genre: filters.genre,
      minRating: filters.minRating,
      favoritesOnly: filters.favoritesOnly,
    );
  }

  void clearFilters() => state = state.withoutFilters();

  void resetSearchAndFilters() =>
      state = state.withoutFilters().copyWith(search: '');

  void setArchived(bool archived) =>
      state = state.withoutFilters().copyWith(archived: archived, search: '');
}

final libraryQueryProvider =
    NotifierProvider<LibraryQueryController, LibraryQuery>(
      LibraryQueryController.new,
    );

/// Grid (bookshelf) or list view. Remembered between app launches.
class LibraryViewModeController extends Notifier<LibraryViewMode> {
  @override
  LibraryViewMode build() {
    _restore();
    return LibraryViewMode.grid;
  }

  Future<void> _restore() async {
    try {
      final saved = await ref
          .read(settingsStoreProvider)
          .read(SettingKeys.libraryViewMode);
      if (saved == LibraryViewMode.list.name) {
        state = LibraryViewMode.list;
      }
    } on Object {
      // Falling back to the default view is harmless.
    }
  }

  Future<void> toggle() async {
    state = state == LibraryViewMode.grid
        ? LibraryViewMode.list
        : LibraryViewMode.grid;
    await ref
        .read(settingsStoreProvider)
        .write(SettingKeys.libraryViewMode, state.name);
  }
}

final libraryViewModeProvider =
    NotifierProvider<LibraryViewModeController, LibraryViewMode>(
      LibraryViewModeController.new,
    );

/// Books for the library screen.
final libraryBooksProvider = FutureProvider<List<Book>>((ref) {
  ref.watch(dataRevisionProvider);
  final query = ref.watch(libraryQueryProvider);
  return ref.watch(bookRepositoryProvider).query(query);
});

/// Genres already used in the library.
final genresProvider = FutureProvider<List<String>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.watch(bookRepositoryProvider).genres();
});

/// A single book, refreshed whenever data changes. Null once deleted.
final bookByIdProvider = FutureProvider.family<Book?, int>((ref, id) {
  ref.watch(dataRevisionProvider);
  return ref.watch(bookRepositoryProvider).getById(id);
});

/// All changes to books go through here so every screen refreshes.
class BookActions extends Notifier<void> {
  @override
  void build() {}

  BookRepository get _repository => ref.read(bookRepositoryProvider);

  void _changed() => ref.read(dataRevisionProvider.notifier).bump();

  Future<List<Book>> findPossibleDuplicates(Book book) =>
      _repository.findPossibleDuplicates(book);

  Future<Book> add(Book book) async {
    final saved = await _repository.insert(book);
    _changed();
    return saved;
  }

  Future<Book> save(Book book) async {
    final saved = await _repository.update(book);
    _changed();
    return saved;
  }

  Future<Book> changeStatus(Book book, ReadingStatus status) =>
      save(BookRules.applyStatus(book, status, DateTime.now()));

  Future<Book> updateProgress(
    Book book, {
    int? currentPage,
    int? listenedMinutes,
  }) {
    return save(
      BookRules.withProgress(
        book,
        currentPage: currentPage,
        listenedMinutes: listenedMinutes,
        now: DateTime.now(),
      ),
    );
  }

  Future<Book> setRating(Book book, int? rating) =>
      save(book.copyWith(rating: rating));

  Future<void> setFavorite(Book book, bool favorite) async {
    await _repository.setFavorite(_idOf(book), favorite);
    _changed();
  }

  Future<void> setArchived(Book book, bool archived) async {
    await _repository.setArchived(_idOf(book), archived);
    _changed();
  }

  /// Deletes the book, its stored cover image and any downloaded ebook.
  Future<void> delete(Book book) async {
    final id = _idOf(book);
    final ebook = await ref.read(ebookRepositoryProvider).forBook(id);
    await _repository.delete(id);
    await ref.read(coverStorageProvider).delete(book.coverPath);
    if (ebook != null) {
      await ref.read(ebookFilesProvider).delete(ebook.filePath);
    }
    _changed();
  }

  static int _idOf(Book book) {
    final id = book.id;
    if (id == null) {
      throw ArgumentError('This book has not been saved yet');
    }
    return id;
  }
}

final bookActionsProvider = NotifierProvider<BookActions, void>(
  BookActions.new,
);

/// Formats that exist in the enum, exposed for filter UIs.
const List<BookFormat> allFormats = BookFormat.values;
