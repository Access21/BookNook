import '../../core/utils/app_dates.dart';
import '../../core/utils/id_generator.dart';
import 'book_format.dart';
import 'reading_status.dart';

const Object _unset = Object();

/// A book in the reader's library.
///
/// Calendar dates ([dateAdded], [dateStarted], [dateFinished]) carry no time
/// of day. [createdAt] and [updatedAt] are full timestamps.
class Book {
  const Book({
    this.id,
    required this.uuid,
    required this.title,
    this.author = '',
    this.isbn10,
    this.isbn13,
    this.publisher,
    this.publishedDate,
    this.genre,
    this.description,
    this.language,
    this.coverPath,
    this.format = BookFormat.physical,
    this.totalPages = 0,
    this.currentPage = 0,
    this.totalMinutes = 0,
    this.listenedMinutes = 0,
    this.status = ReadingStatus.wantToRead,
    required this.dateAdded,
    this.dateStarted,
    this.dateFinished,
    this.rating,
    this.review,
    this.notes,
    this.isFavorite = false,
    this.isArchived = false,
    required this.createdAt,
    required this.updatedAt,
  });

  /// A brand-new, unsaved book.
  factory Book.create({
    required String title,
    String author = '',
    DateTime? now,
  }) {
    final timestamp = now ?? DateTime.now();
    return Book(
      uuid: generateUuid(),
      title: title,
      author: author,
      dateAdded: AppDates.dateOnly(timestamp),
      createdAt: timestamp,
      updatedAt: timestamp,
    );
  }

  factory Book.fromMap(Map<String, Object?> map) {
    final now = DateTime.now();
    return Book(
      id: map['id'] as int?,
      uuid: map['uuid'] as String,
      title: map['title'] as String,
      author: (map['author'] as String?) ?? '',
      isbn10: map['isbn10'] as String?,
      isbn13: map['isbn13'] as String?,
      publisher: map['publisher'] as String?,
      publishedDate: map['published_date'] as String?,
      genre: map['genre'] as String?,
      description: map['description'] as String?,
      language: map['language'] as String?,
      coverPath: map['cover_path'] as String?,
      format: BookFormat.fromDb(map['format']),
      totalPages: (map['total_pages'] as int?) ?? 0,
      currentPage: (map['current_page'] as int?) ?? 0,
      totalMinutes: (map['total_minutes'] as int?) ?? 0,
      listenedMinutes: (map['listened_minutes'] as int?) ?? 0,
      status: ReadingStatus.fromDb(map['status']),
      dateAdded:
          AppDates.fromDbDate(map['date_added']) ?? AppDates.dateOnly(now),
      dateStarted: AppDates.fromDbDate(map['date_started']),
      dateFinished: AppDates.fromDbDate(map['date_finished']),
      rating: map['rating'] as int?,
      review: map['review'] as String?,
      notes: map['notes'] as String?,
      isFavorite: (map['is_favorite'] as int?) == 1,
      isArchived: (map['is_archived'] as int?) == 1,
      createdAt: AppDates.fromDbTimestamp(map['created_at'], now),
      updatedAt: AppDates.fromDbTimestamp(map['updated_at'], now),
    );
  }

  final int? id;
  final String uuid;
  final String title;
  final String author;
  final String? isbn10;
  final String? isbn13;
  final String? publisher;

  /// Free text such as "2019" or "2019-05-14", as printed on the book.
  final String? publishedDate;
  final String? genre;
  final String? description;
  final String? language;

  /// Cover image path relative to the app documents folder.
  final String? coverPath;
  final BookFormat format;
  final int totalPages;
  final int currentPage;

  /// Audiobook length and listening progress, in minutes.
  final int totalMinutes;
  final int listenedMinutes;
  final ReadingStatus status;
  final DateTime dateAdded;
  final DateTime? dateStarted;
  final DateTime? dateFinished;

  /// Personal rating from 1 to 5 stars, or null when unrated.
  final int? rating;
  final String? review;
  final String? notes;
  final bool isFavorite;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isNew => id == null;

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'uuid': uuid,
      'title': title,
      'author': author,
      'isbn10': isbn10,
      'isbn13': isbn13,
      'publisher': publisher,
      'published_date': publishedDate,
      'genre': genre,
      'description': description,
      'language': language,
      'cover_path': coverPath,
      'format': format.dbValue,
      'total_pages': totalPages,
      'current_page': currentPage,
      'total_minutes': totalMinutes,
      'listened_minutes': listenedMinutes,
      'status': status.dbValue,
      'date_added': AppDates.toDbDate(dateAdded),
      'date_started': dateStarted == null
          ? null
          : AppDates.toDbDate(dateStarted!),
      'date_finished': dateFinished == null
          ? null
          : AppDates.toDbDate(dateFinished!),
      'rating': rating,
      'review': review,
      'notes': notes,
      'is_favorite': isFavorite ? 1 : 0,
      'is_archived': isArchived ? 1 : 0,
      'created_at': AppDates.toDbTimestamp(createdAt),
      'updated_at': AppDates.toDbTimestamp(updatedAt),
    };
  }

  /// Returns a copy with the given fields replaced. Nullable fields accept an
  /// explicit `null` to clear them.
  Book copyWith({
    Object? id = _unset,
    String? uuid,
    String? title,
    String? author,
    Object? isbn10 = _unset,
    Object? isbn13 = _unset,
    Object? publisher = _unset,
    Object? publishedDate = _unset,
    Object? genre = _unset,
    Object? description = _unset,
    Object? language = _unset,
    Object? coverPath = _unset,
    BookFormat? format,
    int? totalPages,
    int? currentPage,
    int? totalMinutes,
    int? listenedMinutes,
    ReadingStatus? status,
    DateTime? dateAdded,
    Object? dateStarted = _unset,
    Object? dateFinished = _unset,
    Object? rating = _unset,
    Object? review = _unset,
    Object? notes = _unset,
    bool? isFavorite,
    bool? isArchived,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Book(
      id: identical(id, _unset) ? this.id : id as int?,
      uuid: uuid ?? this.uuid,
      title: title ?? this.title,
      author: author ?? this.author,
      isbn10: identical(isbn10, _unset) ? this.isbn10 : isbn10 as String?,
      isbn13: identical(isbn13, _unset) ? this.isbn13 : isbn13 as String?,
      publisher: identical(publisher, _unset)
          ? this.publisher
          : publisher as String?,
      publishedDate: identical(publishedDate, _unset)
          ? this.publishedDate
          : publishedDate as String?,
      genre: identical(genre, _unset) ? this.genre : genre as String?,
      description: identical(description, _unset)
          ? this.description
          : description as String?,
      language: identical(language, _unset)
          ? this.language
          : language as String?,
      coverPath: identical(coverPath, _unset)
          ? this.coverPath
          : coverPath as String?,
      format: format ?? this.format,
      totalPages: totalPages ?? this.totalPages,
      currentPage: currentPage ?? this.currentPage,
      totalMinutes: totalMinutes ?? this.totalMinutes,
      listenedMinutes: listenedMinutes ?? this.listenedMinutes,
      status: status ?? this.status,
      dateAdded: dateAdded ?? this.dateAdded,
      dateStarted: identical(dateStarted, _unset)
          ? this.dateStarted
          : dateStarted as DateTime?,
      dateFinished: identical(dateFinished, _unset)
          ? this.dateFinished
          : dateFinished as DateTime?,
      rating: identical(rating, _unset) ? this.rating : rating as int?,
      review: identical(review, _unset) ? this.review : review as String?,
      notes: identical(notes, _unset) ? this.notes : notes as String?,
      isFavorite: isFavorite ?? this.isFavorite,
      isArchived: isArchived ?? this.isArchived,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  String toString() =>
      'Book(id: $id, title: $title, status: ${status.dbValue})';
}
