// Developer-only API check page (A5.3a). Exempt from the l10n rule (lib/dev)
// for its own controls; never shown in production. Talks to the real dev
// database. Open with:
//   flutter run -d chrome --dart-define-from-file=config/dev.local.json --dart-define=DEV_PAGE=api
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_router.dart';
import '../../core/api/game_error.dart';
import '../../core/api/models/game_models.dart';
import '../../core/api/models/round_models.dart';
import '../../core/map/geo_point.dart';
import '../../core/providers.dart';
import '../../core/storage/image_variant.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';

class ApiPage extends ConsumerStatefulWidget {
  const ApiPage({super.key});

  @override
  ConsumerState<ApiPage> createState() => _ApiPageState();
}

class _ApiPageState extends ConsumerState<ApiPage> {
  String? _gameId;
  String? _roundId;
  String _output = 'Bir düğmeye basın.';
  bool _isError = false;
  bool _busy = false;
  Uri? _preview;

  Future<void> _run(
    String name,
    Future<Map<String, Object?>> Function() call,
  ) async {
    setState(() {
      _busy = true;
      _preview = null;
    });
    try {
      final result = await call();
      if (!mounted) return;
      setState(() {
        _isError = false;
        _output = '$name\n${_pretty(result)}';
      });
    } on Object catch (e) {
      final err = GameError.fromException(e);
      if (!mounted) return;
      setState(() {
        _isError = true;
        _output =
            '$name\nHATA ${err.runtimeType}  kod=${err.code}  sqlstate=${err.sqlState}'
            '${err is ParseError ? '\n${err.detail}' : ''}';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _pretty(Object? v, [int depth = 0]) {
    final pad = '  ' * depth;
    if (v is Map) {
      return v.entries
          .map((e) {
            final val = e.value;
            final nested = val is Map || (val is List && val.isNotEmpty);
            return '$pad${e.key}:${nested ? '\n' : ' '}${_pretty(val, depth + 1)}';
          })
          .join('\n');
    }
    if (v is List) {
      return v.isEmpty
          ? '[]'
          : v
                .map((x) => '$pad- ${_pretty(x, depth + 1).trimLeft()}')
                .join('\n');
    }
    return '$v';
  }

  FreeGameFilters get _filters => const FreeGameFilters();

  /// Round time limit for create_free_game: null (untimed), 30, 60 or 120.
  int? _timeLimit;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final api = ref.read(gameApiProvider);
    final sessionText = session.when(
      data: (s) => 'Oturum: ${s.shortId}…  anonim=${s.isAnonymous}',
      loading: () => 'Oturum açılıyor…',
      error: (e, _) => 'Oturum HATASI: ${GameError.fromException(e)}',
    );
    final disabled = _busy || !session.hasValue;

    Widget btn(String label, VoidCallback? onTap) => FilledButton.tonal(
      onPressed: disabled ? null : onTap,
      child: Text(label),
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.s24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('API kontrolü (dev)', style: AppTextStyles.headline2),
            const SizedBox(height: AppSpacing.s8),
            Text(sessionText, style: AppTextStyles.body),
            Text(
              'game=${_gameId?.substring(0, 8) ?? '-'}  round=${_roundId?.substring(0, 8) ?? '-'}',
              style: AppTextStyles.caption,
            ),
            const SizedBox(height: AppSpacing.s16),
            Wrap(
              spacing: AppSpacing.s8,
              runSpacing: AppSpacing.s8,
              children: [
                btn(
                  'Sayım',
                  () => _run('count_free_game_images', () async {
                    final r = await api.countFreeGameImages(_filters);
                    return {'count': r.count, 'enough': r.enough};
                  }),
                ),
                DropdownButton<int?>(
                  key: const ValueKey('time-limit'),
                  value: _timeLimit,
                  items: const [
                    DropdownMenuItem(value: null, child: Text('Süresiz')),
                    DropdownMenuItem(value: 30, child: Text('30 sn')),
                    DropdownMenuItem(value: 60, child: Text('60 sn')),
                    DropdownMenuItem(value: 120, child: Text('120 sn')),
                  ],
                  onChanged: disabled
                      ? null
                      : (v) => setState(() => _timeLimit = v),
                ),
                btn(
                  'Serbest oyun oluştur',
                  () => _run('create_free_game', () async {
                    final r = await api.createFreeGame(
                      _filters,
                      roundTimeLimitSeconds: _timeLimit,
                    );
                    setState(() => _gameId = r.gameId);
                    return {
                      'game_id': r.gameId,
                      'mode': r.mode,
                      'status': r.status,
                      'round_count': r.roundCount,
                      'time_limit': r.roundTimeLimitSeconds,
                      'filters': {
                        'era_ids': r.filters.eraIds,
                        'region_id': r.filters.regionId,
                        'kind': r.filters.kind,
                      },
                    };
                  }),
                ),
                btn(
                  'Ekranda aç',
                  _gameId == null
                      ? null
                      : () =>
                            GoRouter.maybeOf(context)
                                ?.go(AppRoutes.game(_gameId!)),
                ),
                btn(
                  'Tur başlat',
                  _gameId == null
                      ? null
                      : () => _run('start_round', () async {
                          final r = await api.startRound(_gameId!);
                          final round = r.round;
                          setState(() => _roundId = round?.roundId);
                          if (round != null) _setPreview(round.image);
                          return {
                            'game': {
                              'status': r.game.status,
                              'total_score': r.game.totalScore,
                              'rounds_played': r.game.roundsPlayed,
                            },
                            'round': round == null
                                ? null
                                : {
                                    'round_id': round.roundId,
                                    'round_number': round.roundNumber,
                                    'deadline_at': round.deadlineAt,
                                    'resumed': round.resumed,
                                    'hints':
                                        '${round.hintsRevealed}/${round.hintsAvailable}',
                                    'image':
                                        '${round.image.kind} ${round.image.width}x${round.image.height}',
                                  },
                          };
                        }),
                ),
                btn(
                  'İpucu',
                  _roundId == null
                      ? null
                      : () => _run('reveal_hint', () async {
                          final r = await api.revealHint(_roundId!);
                          return {
                            'hints_revealed': r.hintsRevealed,
                            'title_tr': r.hint.titleTr,
                            'body_tr': r.hint.bodyTr,
                          };
                        }),
                ),
                btn(
                  'Örnek tahmin (1900, Ankara)',
                  _roundId == null
                      ? null
                      : () => _run('submit_guess', () async {
                          final r = await api.submitGuess(
                            _roundId!,
                            year: 1900,
                            point: const GeoPoint(39.93, 32.86),
                          );
                          return {
                            'timed_out': r.timedOut,
                            'score': {
                              'year': r.score.yearScore,
                              'location': r.score.locationScore,
                              'hint_penalty': r.score.hintPenalty,
                              'round': r.score.roundScore,
                              'distance_km': r.score.distanceKm,
                            },
                            'answer': {
                              'years':
                                  '${r.answer.yearMin}..${r.answer.yearMax}',
                              'point':
                                  '${r.answer.point.lat}, ${r.answer.point.lng}',
                              'title_tr': r.answer.resultTitleTr,
                            },
                            'game': {
                              'status': r.game.status,
                              'total_score': r.game.totalScore,
                              'rounds_played': r.game.roundsPlayed,
                            },
                          };
                        }),
                ),
                btn(
                  'Günlük başlat',
                  () => _run('start_daily_game', () async {
                    final r = await api.startDailyGame();
                    setState(() => _gameId = r.gameId);
                    return {
                      'game_id': r.gameId,
                      'status': r.status,
                      'daily_date': r.dailyDate,
                      'time_limit': r.roundTimeLimitSeconds,
                      'rounds_played': r.roundsPlayed,
                      'existing': r.existing,
                    };
                  }),
                ),
                btn(
                  'Günlük durum',
                  () => _run('get_daily_status', () async {
                    final r = await api.getDailyStatus();
                    return {
                      'daily_date': r.dailyDate,
                      'state': r.state.wire,
                      'total_score': r.totalScore,
                      'rounds': [
                        for (final x in r.rounds)
                          '#${x.roundNumber} ${x.roundScore} (yıl ${x.yearScore}, konum ${x.locationScore}) timedOut=${x.timedOut}',
                      ],
                      'next_daily_starts_at': r.nextDailyStartsAt,
                    };
                  }),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s16),
            SelectableText(
              _output,
              key: const ValueKey('api-output'),
              style: AppTextStyles.bodySmall.copyWith(
                color: _isError ? AppColors.danger : AppColors.textPrimary,
              ),
            ),
            if (_preview != null) ...[
              const SizedBox(height: AppSpacing.s16),
              Image.network(_preview!.toString(), height: 160),
            ],
          ],
        ),
      ),
    );
  }

  void _setPreview(RoundImage image) {
    try {
      _preview = image.urlFor(
        ref.read(imageUrlBuilderProvider),
        variant: ImageVariant.thumb,
      );
    } on Object {
      _preview = null;
    }
  }
}
