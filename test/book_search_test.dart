import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:booknook/core/services/cover_downloader.dart';
import 'package:booknook/core/services/network.dart';
import 'package:booknook/features/search/data/book_search_service.dart';
import 'package:booknook/features/ebooks/data/catalog_cache.dart';
import 'package:booknook/features/ebooks/ebook_providers.dart';
import 'package:booknook/features/search/domain/book_search_result.dart';
import 'package:booknook/features/search/search_providers.dart';
import 'package:booknook/shared/models/book_format.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
      'key': '/works/OL5735363W',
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

  group('synopsis', () {
    test('Open Library work keys are kept, other keys ignored', () {
      final results = BookSearchService.parseOpenLibrary(_openLibraryJson);
      expect(results.first.openLibraryKey, isNull);
      expect(results.last.openLibraryKey, '/works/OL5735363W');
      expect(BookSearchService.isWorkKey('/works/OL1W'), isTrue);
      expect(BookSearchService.isWorkKey('/books/OL1M'), isFalse);
      expect(BookSearchService.isWorkKey('/works/OL1W/../x'), isFalse);
    });

    test('merging keeps the work key from either side', () {
      const google = BookSearchResult(
        source: SearchSource.googleBooks,
        title: 'Piranesi',
      );
      const openLibrary = BookSearchResult(
        source: SearchSource.openLibrary,
        title: 'Piranesi',
        openLibraryKey: '/works/OL1W',
      );
      expect(google.mergeWith(openLibrary).openLibraryKey, '/works/OL1W');
    });

    test('Open Library descriptions are read in both shapes', () {
      expect(
        BookSearchService.parseOpenLibrarySynopsis({
          'description': 'Plain text.',
        }),
        'Plain text.',
      );
      expect(
        BookSearchService.parseOpenLibrarySynopsis({
          'description': {'type': '/type/text', 'value': 'Typed text.'},
        }),
        'Typed text.',
      );
      expect(
        BookSearchService.parseOpenLibrarySynopsis({'title': 'x'}),
        isNull,
      );
      expect(BookSearchService.parseOpenLibrarySynopsis('nonsense'), isNull);
    });

    test('Markdown links and source lists are tidied away', () {
      final text = BookSearchService.parseOpenLibrarySynopsis({
        'description':
            'A tale of [magic](https://example.com) in [England][1].\r\n\r\n'
            '----------\r\nSee also:\r\n[1]: https://example.com/england',
      });
      expect(text, 'A tale of magic in England.');
    });

    test('a fetched synopsis fills only a missing description', () {
      const empty = BookSearchResult(
        source: SearchSource.openLibrary,
        title: 'Piranesi',
      );
      expect(empty.withSynopsis('Found.').description, 'Found.');
      expect(empty.withSynopsis(null).description, isNull);
      const described = BookSearchResult(
        source: SearchSource.googleBooks,
        title: 'Piranesi',
        description: 'Original.',
      );
      expect(described.withSynopsis('Other.').description, 'Original.');
    });

    test('the synopsis is fetched from the work page', () async {
      Uri? asked;
      final client = MockClient((request) async {
        asked = request.url;
        return _json({'description': 'Fetched.'});
      });
      final service = BookSearchService(client);
      expect(await service.openLibrarySynopsis('/works/OL1W'), 'Fetched.');
      expect(asked.toString(), 'https://openlibrary.org/works/OL1W.json');
      expect(await service.openLibrarySynopsis('/not/a/work'), isNull);
    });
  });

  group('ratings', () {
    test('Open Library ratings give a 5 to 1 star breakdown', () {
      final ratings = BookSearchService.parseRatings({
        'summary': {'average': 4.2, 'count': 10},
        'counts': {'1': 0, '2': 1, '3': 1, '4': 3, '5': 5},
      })!;
      expect(ratings.total, 10);
      expect(ratings.average, closeTo(4.2, 0.0001));
      expect(ratings.countFor(5), 5);
      expect(ratings.countFor(1), 0);
      expect(ratings.shareOf(4), closeTo(0.3, 0.0001));
    });

    test('a book nobody rated has no ratings', () {
      expect(
        BookSearchService.parseRatings({
          'summary': {'average': null, 'count': 0},
          'counts': {'1': 0, '2': 0, '3': 0, '4': 0, '5': 0},
        }),
        isNull,
      );
      expect(BookSearchService.parseRatings({'counts': 'x'}), isNull);
      expect(BookSearchService.parseRatings(null), isNull);
    });

    test('odd counts are ignored', () {
      final ratings = BookSearchService.parseRatings({
        'counts': {'1': -4, '2': 'two', '5': 2},
      })!;
      expect(ratings.counts, [0, 0, 0, 0, 2]);
      expect(ratings.average, 5);
    });

    test('search answers carry the readers\' average', () {
      final google = BookSearchService.parseGoogleBooks({
        'items': [
          {
            'volumeInfo': {
              'title': 'Rated',
              'averageRating': 3.5,
              'ratingsCount': 40,
            },
          },
          {
            'volumeInfo': {'title': 'Odd', 'averageRating': 9},
          },
        ],
      });
      expect(google.first.averageRating, 3.5);
      expect(google.first.ratingsCount, 40);
      expect(google.last.averageRating, isNull);
      final openLibrary = BookSearchService.parseOpenLibrary({
        'docs': [
          {'title': 'Rated', 'ratings_average': 4.25, 'ratings_count': 8},
        ],
      });
      expect(openLibrary.single.averageRating, 4.25);
      expect(openLibrary.single.ratingsCount, 8);
    });

    test('merging keeps the rating based on more readers', () {
      const few = BookSearchResult(
        source: SearchSource.googleBooks,
        title: 'X',
        averageRating: 5,
        ratingsCount: 2,
      );
      const many = BookSearchResult(
        source: SearchSource.openLibrary,
        title: 'X',
        averageRating: 3.9,
        ratingsCount: 900,
      );
      final merged = few.mergeWith(many);
      expect(merged.averageRating, 3.9);
      expect(merged.ratingsCount, 900);
    });

    test('a book is found on Open Library by ISBN, then by title', () async {
      final asked = <Map<String, String>>[];
      final client = MockClient((request) async {
        final query = request.url.queryParameters;
        if (request.url.path == '/search.json') {
          asked.add(query);
          // Nothing by ISBN; found by title and author.
          return _json({
            'docs': query.containsKey('isbn')
                ? <Object>[]
                : [
                    {'key': '/works/OL7W'},
                  ],
          });
        }
        if (request.url.path == '/works/OL7W/ratings.json') {
          return _json({
            'counts': {'1': 1, '2': 0, '3': 0, '4': 0, '5': 3},
          });
        }
        return _json({'description': 'Seven.'});
      });
      final info = await BookSearchService(client).communityInfo(
        title: 'Seven',
        author: 'An Author',
        isbn13: '9780306406157',
      );
      expect(asked.first['isbn'], '9780306406157');
      expect(asked.last['title'], 'Seven');
      expect(asked.last['author'], 'An Author');
      expect(info.workKey, '/works/OL7W');
      expect(info.ratings!.total, 4);
      expect(info.ratings!.average, 4);
      expect(info.synopsis, 'Seven.');
    });

    test('a known work is not looked up again', () async {
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        return _json({'description': 'Known.'});
      });
      final info = await BookSearchService(
        client,
      ).communityInfo(workKey: '/works/OL9W', title: 'Known');
      expect(
        paths,
        unorderedEquals(['/works/OL9W/ratings.json', '/works/OL9W.json']),
      );
      expect(info.ratings, isNull);
      expect(info.synopsis, 'Known.');
    });

    test('a book Open Library doesn\'t know has no community info', () async {
      final client = MockClient((request) async => _json({'docs': <Object>[]}));
      final info = await BookSearchService(
        client,
      ).communityInfo(title: 'Unknown');
      expect(info.workKey, isNull);
      expect(info.ratings, isNull);
      expect(info.error, isNull);
    });
  });

  group('popular books (Open Library trending)', () {
    const trendingJson = {
      'query': '/trending/monthly',
      'works': [
        {
          'key': '/works/OL1W',
          'title': 'Atomic Habits',
          'author_name': ['James Clear'],
          'number_of_pages_median': 320,
          'ratings_average': 4.3,
          'ratings_count': 120,
        },
        {'key': '/works/OL1W', 'title': 'Atomic Habits (listed twice)'},
        {
          'key': '/works/OL2W',
          'title': 'Frankenstein',
          'author_name': ['Mary Shelley'],
          'id_project_gutenberg': ['42324', '84'],
        },
        {'key': '/works/OL3W'},
      ],
    };

    test('trending works are parsed, once each', () {
      final books = BookSearchService.parseTrending(trendingJson);
      expect(books.map((b) => b.title), ['Atomic Habits', 'Frankenstein']);
      expect(books.first.pageCount, 320);
      expect(books.first.averageRating, 4.3);
      expect(books.first.ratingsCount, 120);
      expect(books.first.openLibraryKey, '/works/OL1W');
      expect(books.first.gutenbergId, isNull);
      expect(books.last.gutenbergId, 84, reason: 'lowest number kept');
      expect(BookSearchService.parseTrending({'works': 'x'}), isEmpty);
    });

    test('a page asks for 32 works with the fields the page needs', () async {
      Uri? asked;
      final client = MockClient((request) async {
        asked = request.url;
        return _json(trendingJson);
      });
      final books = await BookSearchService(client).trending(3);
      expect(books, hasLength(2));
      expect(asked!.host, 'openlibrary.org');
      expect(asked!.path, '/trending/monthly.json');
      expect(asked!.queryParameters['limit'], '32');
      expect(asked!.queryParameters['page'], '3');
      expect(
        asked!.queryParameters['fields'],
        allOf(contains('ratings_average'), contains('id_project_gutenberg')),
      );
    });

    test('an unexpected answer is reported, not shown as empty', () async {
      final client = MockClient((request) async => _json({'oops': true}));
      await expectLater(
        BookSearchService(client).trending(1),
        throwsA(isA<NetworkException>()),
      );
    });

    test('a found book survives being saved and loaded', () {
      const original = BookSearchResult(
        source: SearchSource.openLibrary,
        title: 'Frankenstein',
        authors: ['Mary Shelley'],
        isbn13: '9780306406157',
        publishedDate: '1818',
        pageCount: 280,
        language: 'English',
        coverUrl: 'https://covers.openlibrary.org/b/id/1-L.jpg',
        openLibraryKey: '/works/OL2W',
        averageRating: 4.1,
        ratingsCount: 33,
        gutenbergId: 84,
      );
      final copy = BookSearchResult.fromJson(
        jsonDecode(jsonEncode(original.toJson())),
      )!;
      expect(copy.title, original.title);
      expect(copy.authors, original.authors);
      expect(copy.isbn13, original.isbn13);
      expect(copy.publishedDate, original.publishedDate);
      expect(copy.pageCount, original.pageCount);
      expect(copy.coverUrl, original.coverUrl);
      expect(copy.openLibraryKey, original.openLibraryKey);
      expect(copy.averageRating, original.averageRating);
      expect(copy.ratingsCount, original.ratingsCount);
      expect(copy.gutenbergId, original.gutenbergId);
      expect(BookSearchResult.fromJson({'title': ''}), isNull);
    });

    test('Home shows a saved page at once and saves new ones', () async {
      var calls = 0;
      final cache = InMemoryCatalogCache();
      final container = ProviderContainer(
        overrides: [
          catalogCacheProvider.overrideWithValue(cache),
          httpClientProvider.overrideWithValue(
            MockClient((request) async {
              calls++;
              return _json(trendingJson);
            }),
          ),
        ],
      );
      addTearDown(container.dispose);

      final first = await container.read(trendingBooksPageProvider(1).future);
      expect(first.books, hasLength(2));
      expect(first.savedAt, isNull);
      expect(calls, 1);
      expect(await cache.readText(CatalogCache.trendingKey(1)), isNotNull);

      // A second container (like reopening the app) uses the saved copy.
      final again = ProviderContainer(
        overrides: [
          catalogCacheProvider.overrideWithValue(cache),
          httpClientProvider.overrideWithValue(
            MockClient((request) async {
              calls++;
              return _json(trendingJson);
            }),
          ),
        ],
      );
      addTearDown(again.dispose);
      final saved = await again.read(trendingBooksPageProvider(1).future);
      expect(saved.books.map((b) => b.title), [
        'Atomic Habits',
        'Frankenstein',
      ]);
      expect(saved.savedAt, isNotNull);
      expect(calls, 1);
    });

    test('without saved pages or internet, Home reports the error', () async {
      final container = ProviderContainer(
        overrides: [
          catalogCacheProvider.overrideWithValue(InMemoryCatalogCache()),
          httpClientProvider.overrideWithValue(
            MockClient((request) async => http.Response('down', 404)),
          ),
        ],
      );
      addTearDown(container.dispose);
      final page = await container.read(trendingBooksPageProvider(2).future);
      expect(page.failed, isTrue);
      expect(page.page, 2);
    });
  });

  group('descriptions from Google Books', () {
    test('only a description for the same title is used', () {
      const candidates = [
        BookSearchResult(
          source: SearchSource.googleBooks,
          title: 'Atomic Habits Study Guide',
          description: 'Not this one.',
        ),
        BookSearchResult(
          source: SearchSource.googleBooks,
          title: 'Atomic habits',
          description: 'The real one.',
        ),
      ];
      expect(
        BookSearchService.pickDescription(candidates, 'Atomic Habits'),
        'The real one.',
        reason: 'an exact title wins over a longer one',
      );
      expect(
        BookSearchService.pickDescription(
          candidates.take(1).toList(),
          'Atomic Habits',
        ),
        'Not this one.',
        reason: 'a title that starts the same way is the fallback',
      );
      expect(BookSearchService.pickDescription(candidates, 'Dune'), isNull);
    });

    test('the lookup asks by title and author', () async {
      Uri? asked;
      final client = MockClient((request) async {
        asked = request.url;
        return _json({
          'items': [
            {
              'volumeInfo': {
                'title': 'Atomic Habits',
                'description': 'Tiny changes.',
              },
            },
          ],
        });
      });
      final text = await BookSearchService(
        client,
      ).googleDescription(title: 'Atomic Habits', author: 'James Clear');
      expect(text, 'Tiny changes.');
      expect(
        asked!.queryParameters['q'],
        'intitle:"Atomic Habits" inauthor:"James Clear"',
      );
    });

    test('a book page gets a description when it had none', () async {
      final client = MockClient((request) async {
        if (request.url.host == 'www.googleapis.com') {
          return _json({
            'items': [
              {
                'volumeInfo': {'title': 'Seven', 'description': 'From Google.'},
              },
            ],
          });
        }
        return _json({'description': 'From Open Library.'});
      });
      final info = await BookSearchService(client).communityInfo(
        workKey: '/works/OL7W',
        title: 'Seven',
        needsDescription: true,
      );
      expect(info.description, 'From Google.');
      expect(info.synopsis, 'From Open Library.');
    });

    test(
      'a failed description lookup leaves only the description out',
      () async {
        final client = MockClient((request) async {
          if (request.url.host == 'www.googleapis.com') {
            return http.Response('busy', 503);
          }
          return _json({'description': 'From Open Library.'});
        });
        final info = await BookSearchService(client).communityInfo(
          workKey: '/works/OL7W',
          title: 'Seven',
          needsDescription: true,
        );
        expect(info.description, isNull);
        expect(info.synopsis, 'From Open Library.');
        expect(info.error, isNull);
      },
    );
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
