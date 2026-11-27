import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/profile/avatars.dart';
import 'package:histoguessr/core/profile/nickname.dart';

void main() {
  group('cleanNickname (mirror of private.nickname_clean)', () {
    test('trims spaces and collapses runs of spaces', () {
      expect(cleanNickname('  Eren   Makraç  '), 'Eren Makraç');
      expect(cleanNickname('Ada Bir'), 'Ada Bir');
      expect(cleanNickname(''), '');
      expect(cleanNickname('     '), '');
    });
  });

  group('nicknameProblem (mirror of private.nickname_problem)', () {
    test('valid names', () {
      for (final ok in [
        'Ada',
        'a' * 19 + 'b',
        'Çağrı Ünal İş',
        'Ada_1.b-2',
        'Kâşif Âlî',
        'Kâşif4821',
        'Ada     Bir',
        '  Abc  ',
      ]) {
        expect(nicknameProblem(ok), isNull, reason: ok);
      }
    });

    test('length 3-20 after cleaning (characters, not UTF-16 units)', () {
      expect(nicknameProblem('Ab'), NicknameProblem.tooShort);
      expect(nicknameProblem('  Ab  '), NicknameProblem.tooShort);
      expect(nicknameProblem(''), NicknameProblem.tooShort);
      expect(nicknameProblem('a' * 21), NicknameProblem.tooLong);
      expect(nicknameProblem('ş' * 20), isNull);
    });

    test('only ASCII + Turkish + circumflex letters, digits, space _ . -', () {
      for (final bad in [
        'René',
        'Peña',
        'Аdа', // Cyrillic a
        'Ada 🙂',
        'Ada\tBir',
        'Ada\nBir',
        'ada@bir',
        'Ada!',
      ]) {
        expect(
          nicknameProblem(bad),
          NicknameProblem.badCharacter,
          reason: bad.codeUnits.toString(),
        );
      }
    });

    test('at least one letter', () {
      expect(nicknameProblem('1234'), NicknameProblem.noLetter);
      expect(nicknameProblem('_._'), NicknameProblem.noLetter);
      expect(nicknameProblem('12 34'), NicknameProblem.noLetter);
    });
  });

  group('avatars', () {
    test('12 numbers, asset paths per variant', () {
      expect(avatarIds, List.generate(12, (i) => i + 1));
      expect(
        avatarAsset(3, AvatarVariant.chest256),
        'assets/avatars/avatar_03_256.webp',
      );
      expect(
        avatarAsset(12, AvatarVariant.chest512),
        'assets/avatars/avatar_12_512.webp',
      );
      expect(
        avatarAsset(7, AvatarVariant.full512),
        'assets/avatars/avatar_07_full_512.webp',
      );
    });

    test('an invalid number falls back to the default avatar', () {
      for (final bad in [null, 0, 13, -1]) {
        expect(isValidAvatarId(bad), isFalse);
        expect(
          avatarAsset(bad, AvatarVariant.chest256),
          'assets/avatars/avatar_01_256.webp',
        );
      }
    });
  });
}
