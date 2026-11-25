import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/json_reader.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';
import 'package:histoguessr/core/api/models/resume_models.dart';
import 'package:histoguessr/core/api/models/summary_models.dart';
import 'package:histoguessr/core/api/supabase_game_api.dart';

Map<String, dynamic> _game({String status = 'in_progress'}) => {
  'game_id': 'g1',
  'status': status,
  'total_score': 7000,
  'rounds_played': 1,
  'round_count': 5,
};

Map<String, dynamic> _round({List<Map<String, dynamic>> hints = const []}) => {
  'round_id': 'r1',
  'round_number': 1,
  'started_at': '2026-11-25T10:00:00+00:00',
  'deadline_at': '2026-11-25T10:01:00+00:00',
  'server_now': '2026-11-25T10:00:30+00:00',
  'resumed': true,
  'hints_revealed': hints.length,
  'hints_available': 3,
  'hints': hints,
  'image': {
    'storage_key': '0123456789abcdef0123456789abcdef.webp',
    'kind': 'real',
    'width': 1600,
    'height': 1067,
  },
};

Map<String, dynamic> _hint(int n) => {
  'position': n,
  'title_tr': 'Başlık $n',
  'title_en': 'Title $n',
  'body_tr': 'Gövde $n',
  'body_en': 'Body $n',
};

/// The A3.2 submit_guess response (+ A11.1 hints / story when given).
Map<String, dynamic> _result({
  bool withExtras = true,
  Map<String, dynamic>? story,
}) => {
  'round_id': 'r1',
  'round_number': 1,
  'timed_out': false,
  'guess': {'year': 1900, 'lat': 39.0, 'lng': 35.0},
  'score': {
    'year_score': 4000,
    'location_score': 3000,
    'hint_penalty': 0,
    'round_score': 7000,
    'year_error': 5,
    'distance_km': 321.5,
    'distance_scale_km': 1500,
  },
  'answer': {
    'year_min': 1905,
    'year_max': 1905,
    'lat': 41.0,
    'lng': 29.0,
    'acceptance_radius_km': 10,
    'location_label_tr': 'İstanbul',
    'location_label_en': 'Istanbul',
    'result_title_tr': 'Galata',
    'result_title_en': 'Galata Bridge',
    'source_url': null,
    'author': null,
    'license': null,
    'ai_model': null,
    'ai_generated_on': null,
  },
  'game': _game(),
  if (withExtras) 'hints': [_hint(3), _hint(1), _hint(2)],
  if (withExtras) 'story': story,
};

void main() {
  group('GameResume.fromJson', () {
    test('open: the round, no answer data', () {
      final r = GameResume.fromJson({
        'state': 'open',
        'game': _game(),
        'round': _round(hints: [_hint(1)]),
      });
      expect(r, isA<ResumeOpen>());
      final open = r as ResumeOpen;
      expect(open.start.round!.roundId, 'r1');
      expect(open.start.round!.hints, hasLength(1));
      expect(open.game.status, 'in_progress');
    });

    test('result: round + full result with all hints in order and story', () {
      final r = GameResume.fromJson({
        'state': 'result',
        'game': _game(),
        'round': _round(),
        'result': _result(
          story: {
            'story_tr': 'Hikâye',
            'story_en': 'Story',
            'story_source_url': 'https://example.org/s',
          },
        ),
      });
      final res = r as ResumeResult;
      expect(res.round.roundId, 'r1');
      expect(res.result.score.roundScore, 7000);
      expect(res.result.allHints.map((h) => h.position), [1, 2, 3]);
      expect(res.result.story!.textFor('tr'), 'Hikâye');
      expect(res.result.story!.textFor('en'), 'Story');
    });

    test('no_round / completed / abandoned carry only the game', () {
      expect(
        GameResume.fromJson({'state': 'no_round', 'game': _game()}),
        isA<ResumeNoRound>(),
      );
      final done = GameResume.fromJson({
        'state': 'completed',
        'game': _game(status: 'completed'),
      });
      expect(done, isA<ResumeCompleted>());
      expect(done.game.status, 'completed');
      expect(
        GameResume.fromJson({
          'state': 'abandoned',
          'game': _game(status: 'abandoned'),
        }),
        isA<ResumeAbandoned>(),
      );
    });

    test('an unknown state or a missing result is a parse error', () {
      expect(
        () => GameResume.fromJson({'state': 'weird', 'game': _game()}),
        throwsA(isA<ApiParseException>()),
      );
      expect(
        () => GameResume.fromJson({
          'state': 'result',
          'game': _game(),
          'round': _round(),
        }),
        throwsA(isA<ApiParseException>()),
      );
    });
  });

  group('GuessResult (A11.1 extras)', () {
    test('a response without hints / story (older server) still parses', () {
      final r = GuessResult.fromJson(_result(withExtras: false));
      expect(r.allHints, isEmpty);
      expect(r.story, isNull);
    });

    test('story null = no story', () {
      final r = GuessResult.fromJson(_result());
      expect(r.story, isNull);
      expect(r.allHints, hasLength(3));
    });
  });

  group('RoundStory', () {
    RoundStory story({String? en, String? url}) =>
        RoundStory(tr: '  Türkçe  ', en: en, sourceUrl: url);

    test('English falls back to Turkish when empty', () {
      expect(story(en: 'English').textFor('en'), 'English');
      expect(story(en: '   ').textFor('en'), 'Türkçe');
      expect(story().textFor('en'), 'Türkçe');
      expect(story(en: 'English').textFor('tr'), 'Türkçe');
    });

    test('only absolute http(s) sources are usable', () {
      expect(
        story(url: 'https://example.org/a').sourceUri.toString(),
        'https://example.org/a',
      );
      expect(story(url: 'http://example.org').sourceUri, isNotNull);
      for (final bad in [
        null,
        '',
        '  ',
        'javascript:alert(1)',
        'data:text/html,x',
        'ftp://example.org',
        '/relative/path',
        'example.org',
        'https://',
      ]) {
        expect(story(url: bad).sourceUri, isNull, reason: '$bad');
      }
    });

    test('the story is plain text: markup is kept as typed', () {
      final r = RoundStory.fromJson(
        JsonReader({'story_tr': '<b>kalın</b> *yıldız*', 'story_en': null}),
      );
      expect(r.textFor('tr'), '<b>kalın</b> *yıldız*');
    });
  });

  test('get_game_summary rounds carry the story (or null)', () {
    Map<String, dynamic> round(Map<String, dynamic>? story) => {
      'round_number': 1,
      'image': {
        'storage_key': '0123456789abcdef0123456789abcdef.webp',
        'kind': 'real',
        'width': 1600,
        'height': 1067,
      },
      'answer': {'year_min': 1873, 'year_max': 1877, 'lat': 41.0, 'lng': 29},
      'guess': null,
      'timed_out': true,
      'score': {
        'year_score': 0,
        'location_score': 0,
        'hint_penalty': 0,
        'round_score': 0,
        'year_error': null,
        'distance_km': null,
      },
      'story': story,
    };
    final withStory = FinishedRound.fromJson(
      JsonReader(round({'story_tr': 'Hikâye', 'story_en': null})),
    );
    expect(withStory.story!.textFor('en'), 'Hikâye');
    final without = FinishedRound.fromJson(JsonReader(round(null)));
    expect(without.story, isNull);
  });

  test('resumeGame calls resume_game with the game id only', () async {
    final calls = <(String, Map<String, dynamic>)>[];
    final api = SupabaseGameApi((fn, params) async {
      calls.add((fn, params));
      return {'state': 'no_round', 'game': _game()};
    });
    final r = await api.resumeGame('game-1');
    expect(r, isA<ResumeNoRound>());
    expect(calls.single.$1, 'resume_game');
    expect(calls.single.$2, {'p_game_id': 'game-1'});
  });

  test('a contract violation becomes ParseError', () async {
    final api = SupabaseGameApi((fn, params) async => {'state': 'open'});
    await expectLater(api.resumeGame('g'), throwsA(isA<ParseError>()));
  });
}
