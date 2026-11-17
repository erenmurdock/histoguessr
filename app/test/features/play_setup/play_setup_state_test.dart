import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/features/play_setup/play_setup_state.dart';

const _order = ['ancient', 'medieval', 'early_modern', 'modern'];

void main() {
  group('era selection', () {
    test('defaults: all eras, world, both kinds, untimed', () {
      const s = PlaySetup.defaults;
      expect(s.allEras, isTrue);
      expect(s.toFilters().eraIds, isNull);
      expect(s.toFilters().regionId, isNull);
      expect(s.toFilters().kind, isNull);
      expect(s.time.seconds, isNull);
    });

    test('picking eras leaves "all eras"; the list follows the era order', () {
      final s = PlaySetup.defaults
          .toggleEra('modern', _order)
          .toggleEra('ancient', _order);
      expect(s.allEras, isFalse);
      expect(s.eraIds, ['ancient', 'modern']);
      expect(s.toFilters().eraIds, ['ancient', 'modern']);
    });

    test('removing the last era falls back to "all eras"', () {
      final s = PlaySetup.defaults
          .toggleEra('ancient', _order)
          .toggleEra('ancient', _order);
      expect(s.allEras, isTrue);
      expect(s.toFilters().eraIds, isNull);
    });

    test('"all eras" clears the choice', () {
      final s = PlaySetup.defaults
          .toggleEra('ancient', _order)
          .toggleEra('medieval', _order)
          .clearEras();
      expect(s.allEras, isTrue);
    });

    test('picking every era does not turn into "all eras"', () {
      var s = PlaySetup.defaults;
      for (final e in _order) {
        s = s.toggleEra(e, _order);
      }
      expect(s.allEras, isFalse);
      expect(s.eraIds, _order);
    });
  });

  group('other choices', () {
    test('wire values', () {
      expect(PlayKind.real.wire, 'real');
      expect(PlayKind.ai.wire, 'ai');
      expect(PlayKind.all.wire, isNull);
      expect(PlayTime.twoMinutes.seconds, 120);
      expect(PlayTime.oneMinute.seconds, 60);
      expect(PlayTime.thirtySeconds.seconds, 30);
    });

    test('region can be set back to the world (null)', () {
      final s = PlaySetup.defaults
          .copyWith(regionId: 'europe')
          .copyWith(regionId: null);
      expect(s.regionId, isNull);
    });

    test('equality compares eras in order', () {
      expect(
        PlaySetup.defaults.toggleEra('ancient', _order),
        PlaySetup.defaults.toggleEra('ancient', _order),
      );
      expect(
        PlaySetup.defaults.toggleEra('ancient', _order),
        isNot(PlaySetup.defaults),
      );
    });
  });

  group('storage format', () {
    test('encode → tryDecode round trip', () {
      final s = PlaySetup.defaults
          .toggleEra('medieval', _order)
          .copyWith(
            regionId: 'turkey',
            kind: PlayKind.ai,
            time: PlayTime.thirtySeconds,
          );
      expect(PlaySetup.tryDecode(s.encode()), s);
    });

    test('junk gives null (defaults)', () {
      for (final raw in [
        null,
        '',
        'not json',
        '[]',
        '42',
        '{}',
        '{"eras": "x", "region": null, "kind": "all", "time": "none"}',
        '{"eras": [1], "region": null, "kind": "all", "time": "none"}',
        '{"eras": [], "region": 5, "kind": "all", "time": "none"}',
        '{"eras": [], "region": null, "kind": "nope", "time": "none"}',
        '{"eras": [], "region": null, "kind": "all", "time": "nope"}',
      ]) {
        expect(PlaySetup.tryDecode(raw), isNull, reason: '$raw');
      }
    });

    test('sanitized drops ids the server no longer lists', () {
      const saved = PlaySetup(
        eraIds: ['ancient', 'gone_era'],
        regionId: 'gone_region',
        kind: PlayKind.real,
        time: PlayTime.oneMinute,
      );
      final s = saved.sanitized(
        const FilterOptions(
          eraIds: ['ancient', 'medieval'],
          regionIds: ['europe'],
        ),
      );
      expect(s.eraIds, ['ancient']);
      expect(s.regionId, isNull);
      expect(s.kind, PlayKind.real);
      expect(s.time, PlayTime.oneMinute);
    });
  });
}
