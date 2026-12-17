import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:booknook/core/services/cover_downloader.dart';
import 'package:booknook/core/services/network.dart';
import 'package:booknook/features/search/data/book_search_service.dart';
import 'package:booknook/features/search/domain/book_search_result.dart';
import 'package:booknook/shared/models/book_format.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _googleJson = {
  'items': [
    {
      'volumeInfo': {
        'title': 'Piranesi',
        'authors': ['Susanna Clarke'],
        'publisher': 'Bloomsbury',
        'publishedDate': '2020-09-15',
        'description': '<p>A house of <b>endless</b> halls.</p>',
        'industryIdentifiers': [
          {'type': 'ISBN_13', 'identifier': '9780306406157'},
          {'type': 'ISBN_10', 'identifier': '0306406152'},
        ],
        'pageCount': 272,
        'categories': ['Fiction'],
        'imageLinks': {
          'thumbnail':
              'http://books.google.com/books/content?id=x&img=1&zoom=1&edge=curl',
        },
        'language': 'en',
      },
    },
    {
      'volumeInfo': {'subtitle': 'No title, so skipped'},
    },
  ],
};

const _openLibraryJson = {
  'docs': [
    {
      'title': 'Piranesi',
      'author_name': ['Susanna Clarke'],
      'first_publish_year': 2020,
      'isbn': ['9780306406157', '0306406152'],
      'number_of_pages_median': 270,
      'cover_i': 12345,
      'language': ['eng'],
      'publisher': ['Bloomsbury Publishing'],
    },
    {
      'title': 'Jonathan Strange & Mr Norrell',
      'author_name': ['Susanna Clarke'],
      'first_publish_year': 2004,
      'cover_i': 777,
    },
  ],
};

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json'},
);

void main() {
  group('parsers', () {
    test('Google Books results are parsed and cleaned', () {
      final results = BookSearchService.parseGoogleBooks(_googleJson);
      expect(results, hasLength(1));
      final book = results.single;
      expect(book.title, 'Piranesi');
      expect(book.authors, ['Susanna Clarke']);
      expect(book.isbn13, '9780306406157');
      expect(book.isbn10, '0306406152');
      expect(book.pageCount, 272);
      expect(book.language, 'English');
      expect(book.genre, 'Fiction');
      expect(book.description, 'A house of endless halls.');
      expect(book.coverUrl, startsWith('https://'));
      expect(book.coverUrl, isNot(contains('edge=curl')));
    });

    test('Open Library results are parsed', () {
      final results = BookSearchService.parseOpenLibrary(_openLibraryJson);
      expect(results, hasLength(2));
      expect(results.first.publishedDate, '2020');
      expect(results.first.language, 'English');
      expect(
        results.first.coverUrl,
        'https://covers.openlibrary.org/b/id/12345-L.jpg?default=false',
      );
    });

    test('unexpected JSON gives no results instead of crashing', () {
      expect(BookSearchService.parseGoogleBooks('nonsense'), isEmpty);
      expect(BookSearchService.parseOpenLibrary({'docs': 'x'}), isEmpty);
    });
  });

  group('search', () {
    test('merges both services and removes duplicates', () async {
      final client = MockClient((request) async {
        if (request.url.host == 'www.googleapis.com') {
          return _json(_googleJson);
        }
        return _json(_openLibraryJson);
      });
      final outcome = await BookSearchService(client).search('clarke');
      expect(outcome.error, isNull);
      expect(outcome.failedSources, isEmpty);
      expect(outcome.results, hasLength(2));
      expect(outcome.results.first.source, SearchSource.googleBooks);
      expect(outcome.results.first.publisher, 'Bloomsbury');
    });

    test('still shows results when one service is down', () async {
      final client = MockClient((request) async {
        if (request.url.host == 'www.googleapis.com') {
          return http.Response('oops', 503);
        }
        return _json(_openLibraryJson);
      });
      final outcome = await BookSearchService(client).search('clarke');
      expect(outcome.error, isNull);
      expect(outcome.failedSources, [SearchSource.googleBooks]);
      expect(outcome.results, hasLength(2));
    });

    test('reports offline when nothing answers', () async {
      final client = MockClient((request) async {
        throw const SocketException('no network');
      });
      final outcome = await BookSearchService(client).search('clarke');
      expect(outcome.results, isEmpty);
      expect(outcome.error, isA<NetworkException>());
      expect(
        (outcome.error! as NetworkException).kind,
        NetworkErrorKind.offline,
      );
    });

    test('an ISBN query does an exact lookup and keeps the ISBN', () async {
      final requested = <Uri>[];
      final client = MockClient((request) async {
        requested.add(request.url);
        if (request.url.host == 'www.googleapis.com') {
          return _json(const {'totalItems': 0});
        }
        return _json({
          'docs': [
            {
              'title': 'Found by ISBN',
              'author_name': ['Someone'],
            },
          ],
        });
      });
      final outcome = await BookSearchService(
        client,
      ).search('978-0-306-40615-7');
      expect(
        requested.any((u) => u.queryParameters['q'] == 'isbn:9780306406157'),
        isTrue,
      );
      expect(
        requested.any((u) => u.queryParameters['isbn'] == '9780306406157'),
        isTrue,
      );
      final book = outcome.results.single;
      expect(book.title, 'Found by ISBN');
      expect(book.isbn13, '9780306406157');
      expect(book.isbn10, '0306406152');
    });
  });

  test('a result becomes a valid new book', () {
    final result = BookSearchService.parseGoogleBooks(_googleJson).single;
    final book = result.toBook(coverPath: 'covers/x.jpg');
    expect(book.id, isNull);
    expect(book.title, 'Piranesi');
    expect(book.author, 'Susanna Clarke');
    expect(book.totalPages, 272);
    expect(book.format, BookFormat.physical);
    expect(book.coverPath, 'covers/x.jpg');
  });

  group('downloads', () {
    test('reports progress and refuses files that are too big', () async {
      final bytes = Uint8List.fromList(List.filled(1000, 7));
      final client = MockClient(
        (request) async => http.Response.bytes(bytes, 200),
      );
      final progress = <double?>[];
      final result = await Network.download(
        client,
        Uri.parse('https://example.com/file'),
        onProgress: progress.add,
      );
      expect(result, hasLength(1000));
      expect(progress, isNotEmpty);

      await expectLater(
        Network.download(
          client,
          Uri.parse('https://example.com/file'),
          maxBytes: 10,
        ),
        throwsA(
          isA<NetworkException>().having(
            (e) => e.kind,
            'kind',
            NetworkErrorKind.tooLarge,
          ),
        ),
      );
    });

    test('recognises cover images and rejects placeholders', () {
      final jpeg = Uint8List(400)
        ..[0] = 0xFF
        ..[1] = 0xD8;
      final png = Uint8List(400)
        ..[0] = 0x89
        ..[1] = 0x50
        ..[2] = 0x4E;
      expect(CoverDownloader.imageExtension(jpeg), '.jpg');
      expect(CoverDownloader.imageExtension(png), '.png');
      expect(CoverDownloader.imageExtension(Uint8List(43)), isNull);
      expect(CoverDownloader.imageExtension(Uint8List(400)), isNull);
    });
  });
}
