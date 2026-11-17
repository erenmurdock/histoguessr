import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/json_reader.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';
import 'package:histoguessr/core/api/models/round_models.dart';
import 'package:histoguessr/core/storage/image_url_builder.dart';
import 'package:histoguessr/core/storage/image_variant.dart';

const _key = '0123456789abcdef0123456789abcdef.webp';

Map<String, Object?> _game({String status = 'in_progress'}) => {
  'game_id': 'g-1',
  'status': status,
  'total_score': 0,
  'rounds_played': 0,
  'round_count': 5,
};

Map<String, Object?> _round() => {
  'round_id': 'r-1',
  'round_number': 1,
  'started_at': '2026-11-17T10:00:00+00:00',
  'deadline_at': '2026-11-17T10:02:00+00:00',
  'server_now': '2026-11-17T10:00:01+00:00',
  'resumed': false,
  'hints_revealed': 1,
  'hints_available': 3,
  'hints': [
    {
      'position': 1,
      'title_tr': 'Başlık',
      'title_en': 'Title',
      'body_tr': 'Metin',
      'body_en': 'Body',
    },
  ],
  'image': {'storage_key': _key, 'kind': 'real', 'width': 1600, 'height': 900},
};

Map<String, Object?> _guess({bool timedOut = false}) => {
  'round_id': 'r-1',
  'round_number': 1,
  'timed_out': timedOut,
  'guess': {
    'year': timedOut ? null : 1900,
    'lat': timedOut ? null : 39.93,
    'lng': timedOut ? null : 32.86,
  },
  'score': <String, Object?>{
    'year_score': 4000,
    'location_score': 3000,
    'hint_penalty': 500,
    'round_score': 6500,
    'year_error': 5,
    'distance_km': 12.5,
    'distance_scale_km': 1500,
  },
  'answer': {
    'year_min': 1890,
    'year_max': 1895,
    'lat': 41.0,
    'lng': 29.0,
    'acceptance_radius_km': 10,
    'location_label_tr': 'İstanbul',
    'location_label_en': 'Istanbul',
    'result_title_tr': 'T',
    'result_title_en': 'T',
    'source_url': 'https://example.invalid',
    'author': null,
    'license': 'CC0',
    'ai_model': null,
    'ai_generated_on': null,
  },
  'game': _game(),
};

void main() {
  test('FreeGameCount', () {
    final c = FreeGameCount.fromJson({'count': 7, 'enough': true});
    expect(c.count, 7);
    expect(c.enough, isTrue);
    expect(
      () => FreeGameCount.fromJson({'count': 7}),
      throwsA(isA<ApiParseException>().having((e) => e.path, 'path', 'enough')),
    );
  });

  test('FreeGameCreated', () {
    final g = FreeGameCreated.fromJson({
      'game_id': 'g-1',
      'mode': 'free',
      'status': 'in_progress',
      'round_count': 5,
      'round_time_limit_seconds': null,
      'filters': {
        'era_ids': ['a'],
        'region_id': null,
        'kind': 'ai',
      },
      'total_score': 0,
    });
    expect(g.roundTimeLimitSeconds, isNull);
    expect(g.filters.eraIds, ['a']);
    expect(g.filters.kind, 'ai');
  });

  test('RoundStart with a round: image url and hints', () {
    final s = RoundStart.fromJson({'game': _game(), 'round': _round()});
    final round = s.round!;
    expect(round.roundNumber, 1);
    expect(round.hints.single.titleTr, 'Başlık');
    expect(round.deadlineAt, isNotNull);
    final b = ImageUrlBuilder('https://img.example.invalid');
    expect(
      round.image.urlFor(b, variant: ImageVariant.thumb).toString(),
      'https://img.example.invalid/thumb/$_key',
    );
  });

  test('RoundStart ignores leaked answer fields (models have none)', () {
    final r = _round()
      ..['year_min'] = 1890
      ..['lat'] = 41.0;
    final s = RoundStart.fromJson({'game': _game(), 'round': r});
    expect(s.round, isNotNull);
    // Answer data exists only on GuessResult.answer.
    expect(GuessResult.fromJson(_guess()).answer.yearMin, 1890);
  });

  test('RoundStart: game over has no round; untimed has no deadline', () {
    expect(
      RoundStart.fromJson({'game': _game(status: 'completed'), 'round': null})
          .round,
      isNull,
    );
    final r = _round()..['deadline_at'] = null;
    expect(
      RoundStart.fromJson({'game': _game(), 'round': r}).round!.deadlineAt,
      isNull,
    );
  });

  test('missing nested field reports its path', () {
    final r = _round();
    (r['image'] as Map).remove('storage_key');
    expect(
      () => RoundStart.fromJson({'game': _game(), 'round': r}),
      throwsA(
        isA<ApiParseException>().having(
          (e) => e.path,
          'path',
          'round.image.storage_key',
        ),
      ),
    );
  });

  test('wrong type is rejected', () {
    final r = _round()..['round_number'] = 'one';
    expect(
      () => RoundStart.fromJson({'game': _game(), 'round': r}),
      throwsA(isA<ApiParseException>()),
    );
    expect(() => RoundStart.fromJson('x'), throwsA(isA<ApiParseException>()));
  });

  test('HintReveal', () {
    final h = HintReveal.fromJson({
      'round_id': 'r-1',
      'hints_revealed': 2,
      'hint': (_round()['hints'] as List).first,
    });
    expect(h.hintsRevealed, 2);
    expect(h.hint.bodyEn, 'Body');
  });

  test('GuessResult carries the answer', () {
    final g = GuessResult.fromJson(_guess());
    expect(g.guess!.year, 1900);
    expect(g.guess!.point.lat, 39.93);
    expect(g.score.roundScore, 6500);
    expect(g.score.distanceScaleKm, 1500);
    expect(g.answer.yearMin, 1890);
    expect(g.answer.point.lng, 29.0);
    expect(g.answer.acceptanceRadiusKm, 10);
    expect(g.answer.author, isNull);
  });

  test('GuessResult timed out: no guess echo', () {
    final j = _guess(timedOut: true);
    (j['score'] as Map)
      ..['year_error'] = null
      ..['distance_km'] = null;
    final g = GuessResult.fromJson(j);
    expect(g.timedOut, isTrue);
    expect(g.guess, isNull);
    expect(g.score.distanceKm, isNull);
  });

  test('DailyGame and DailyStatus', () {
    final d = DailyGame.fromJson({
      'game_id': 'g-1',
      'mode': 'daily',
      'status': 'in_progress',
      'daily_date': '2026-11-17',
      'round_count': 5,
      'round_time_limit_seconds': 120,
      'total_score': 0,
      'rounds_played': 0,
      'existing': false,
    });
    expect(d.existing, isFalse);
    expect(d.roundTimeLimitSeconds, 120);

    final status = {
      'daily_date': '2026-11-17',
      'status': 'in_progress',
      'total_score': 6500,
      'round_count': 5,
      'rounds': [
        {
          'round_number': 1,
          'year_score': 4000,
          'location_score': 2500,
          'round_score': 6500,
          'timed_out': false,
        },
      ],
      'next_daily_starts_at': '2026-11-17T21:00:00+00:00',
      'server_now': '2026-11-17T10:00:00+00:00',
    };
    final s = DailyStatus.fromJson(status);
    expect(s.state, DailyState.inProgress);
    expect(s.rounds.single.roundScore, 6500);
    status['status'] = 'weird';
    expect(
      () => DailyStatus.fromJson(status),
      throwsA(isA<ApiParseException>()),
    );
  });
}
