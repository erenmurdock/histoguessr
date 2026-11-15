import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/storage/image_url_builder.dart';
import 'package:histoguessr/core/storage/image_variant.dart';

const _hex = '0123456789abcdef0123456789abcdef';

void main() {
  const base = 'https://pub-x.r2.dev';

  group('urlFor', () {
    test('valid key -> full and thumb addresses', () {
      final b = ImageUrlBuilder(base);
      expect(b.urlFor('$_hex.webp').toString(), '$base/full/$_hex.webp');
      expect(
        b.urlFor('$_hex.webp', variant: ImageVariant.thumb).toString(),
        '$base/thumb/$_hex.webp',
      );
    });

    for (final ext in ['webp', 'jpg', 'jpeg', 'png', 'avif']) {
      test('accepts .$ext', () {
        expect(
          ImageUrlBuilder(base).urlFor('$_hex.$ext').path,
          '/full/$_hex.$ext',
        );
      });
    }

    test('variants share the file name, only the prefix differs', () {
      final b = ImageUrlBuilder(base);
      final names = ImageVariant.values
          .map((v) => b.urlFor('$_hex.webp', variant: v))
          .toList();
      expect(names.map((u) => u.pathSegments.first).toSet().length, 2);
      expect(names.map((u) => u.pathSegments.last).toSet(), {'$_hex.webp'});
    });

    final bad = <String, String>{
      'upper-case hex': '0123456789ABCDEF0123456789abcdef.webp',
      '31 chars': '${_hex.substring(1)}.webp',
      '33 chars': '${_hex}a.webp',
      'path': 'a/$_hex.webp',
      'dotdot': '../$_hex.webp',
      'readable name': 'istanbul_1923.jpg',
      'gif': '$_hex.gif',
      'upper-case ext': '$_hex.WEBP',
      'no ext': _hex,
      'empty': '',
      'trailing newline': '$_hex.webp\n',
      'non-hex chars': '${'g' * 32}.webp',
    };
    bad.forEach((name, key) {
      test('rejects $name', () {
        expect(
          () => ImageUrlBuilder(base).urlFor(key),
          throwsA(isA<InvalidStorageKeyException>()),
        );
        expect(ImageUrlBuilder.isValidStorageKey(key), isFalse);
      });
    });
  });

  group('base address', () {
    test('trailing slashes and spaces do not matter', () {
      final expected = ImageUrlBuilder(base).urlFor('$_hex.webp');
      for (final raw in ['$base/', '$base///', '  $base  ', ' $base/ ']) {
        expect(ImageUrlBuilder(raw).urlFor('$_hex.webp'), expected);
      }
    });

    test('path prefix is kept', () {
      expect(
        ImageUrlBuilder('$base/img/').urlFor('$_hex.webp').toString(),
        '$base/img/full/$_hex.webp',
      );
    });
  });

  group('missing or bad configuration', () {
    for (final raw in [
      '',
      '   ',
      'ftp://host',
      'pub-x.r2.dev',
      'https://',
      '$base?x=1',
      '$base#f',
    ]) {
      test('rejects "$raw"', () {
        expect(
          () => ImageUrlBuilder(raw),
          throwsA(isA<ImageStorageConfigException>()),
        );
      });
    }

    test('message names the define', () {
      expect(
        () => ImageUrlBuilder(''),
        throwsA(
          isA<ImageStorageConfigException>().having(
            (e) => e.message,
            'message',
            contains('--dart-define=R2_PUBLIC_BASE_URL'),
          ),
        ),
      );
    });

    test('fromEnvironment without define throws', () {
      expect(
        ImageUrlBuilder.fromEnvironment,
        throwsA(isA<ImageStorageConfigException>()),
      );
    });
  });
}
