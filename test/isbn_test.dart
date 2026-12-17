import 'package:booknook/core/utils/id_generator.dart';
import 'package:booknook/core/utils/isbn.dart';
import 'package:booknook/core/utils/text_keys.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Isbn', () {
    test('validates ISBN-10 including an X check digit', () {
      expect(Isbn.isValidIsbn10('0-306-40615-2'), isTrue);
      expect(Isbn.isValidIsbn10('080442957X'), isTrue);
      expect(Isbn.isValidIsbn10('0306406153'), isFalse);
      expect(Isbn.isValidIsbn10('12345'), isFalse);
    });

    test('validates ISBN-13', () {
      expect(Isbn.isValidIsbn13('978-0-306-40615-7'), isTrue);
      expect(Isbn.isValidIsbn13('9780306406158'), isFalse);
      expect(Isbn.isValidIsbn13('abc'), isFalse);
    });

    test('converts between ISBN-10 and ISBN-13', () {
      expect(Isbn.isbn10To13('0306406152'), '9780306406157');
      expect(Isbn.isbn13To10('9780306406157'), '0306406152');
      expect(Isbn.isbn13To10('9790000000001'), isNull);
    });
  });

  test('comparison keys ignore case, punctuation and leading articles', () {
    expect(comparisonKey('The Name of the Wind!'), 'nameofthewind');
    expect(comparisonKey('  a Little Life '), 'littlelife');
    expect(comparisonKey(null), '');
  });

  test('cleanText turns blanks into null', () {
    expect(cleanText('  '), isNull);
    expect(cleanText(' Hi '), 'Hi');
  });

  test('generated ids are unique version 4 UUIDs', () {
    final ids = {for (var i = 0; i < 200; i++) generateUuid()};
    expect(ids, hasLength(200));
    expect(
      ids.first,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
  });
}
