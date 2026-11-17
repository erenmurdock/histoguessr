import '../../storage/image_url_builder.dart';
import '../../storage/image_variant.dart';
import '../json_reader.dart';
import 'game_models.dart';

/// One revealed hint card (tr/en).
class HintCard {
  const HintCard({
    required this.position,
    required this.titleTr,
    required this.titleEn,
    required this.bodyTr,
    required this.bodyEn,
  });

  factory HintCard.fromJson(JsonReader r) => HintCard(
    position: r.integer('position'),
    titleTr: r.string('title_tr'),
    titleEn: r.string('title_en'),
    bodyTr: r.string('body_tr'),
    bodyEn: r.string('body_en'),
  );

  final int position;
  final String titleTr;
  final String titleEn;
  final String bodyTr;
  final String bodyEn;
}

/// The image of a round. Carries no year or place information.
class RoundImage {
  const RoundImage({
    required this.storageKey,
    required this.kind,
    required this.width,
    required this.height,
  });

  factory RoundImage.fromJson(JsonReader r) => RoundImage(
    storageKey: r.string('storage_key'),
    kind: r.string('kind'),
    width: r.integer('width'),
    height: r.integer('height'),
  );

  final String storageKey;

  /// `real` | `ai`.
  final String kind;
  final int width;
  final int height;

  /// Public address via [ImageUrlBuilder] (validates the key).
  Uri urlFor(
    ImageUrlBuilder builder, {
    ImageVariant variant = ImageVariant.full,
  }) => builder.urlFor(storageKey, variant: variant);
}

/// An open round as the server shows it before a guess: no answer fields.
class RoundView {
  const RoundView({
    required this.roundId,
    required this.roundNumber,
    required this.startedAt,
    required this.deadlineAt,
    required this.serverNow,
    required this.resumed,
    required this.hintsRevealed,
    required this.hintsAvailable,
    required this.hints,
    required this.image,
  });

  factory RoundView.fromJson(JsonReader r) => RoundView(
    roundId: r.string('round_id'),
    roundNumber: r.integer('round_number'),
    startedAt: r.dateTime('started_at'),
    deadlineAt: r.optDateTime('deadline_at'),
    serverNow: r.dateTime('server_now'),
    resumed: r.boolean('resumed'),
    hintsRevealed: r.integer('hints_revealed'),
    hintsAvailable: r.integer('hints_available'),
    hints: [for (final h in r.objects('hints')) HintCard.fromJson(h)],
    image: RoundImage.fromJson(r.object('image')),
  );

  final String roundId;
  final int roundNumber;
  final DateTime startedAt;

  /// Null = untimed round.
  final DateTime? deadlineAt;

  /// Server clock at response time (use it to correct local clock skew).
  final DateTime serverNow;
  final bool resumed;
  final int hintsRevealed;

  /// 0 in the Daily Challenge.
  final int hintsAvailable;
  final List<HintCard> hints;
  final RoundImage image;
}

/// `start_round` result. [round] is null when the game ended on this call.
class RoundStart {
  const RoundStart({required this.game, required this.round});

  factory RoundStart.fromJson(Object? json) {
    final r = JsonReader.root(json);
    return RoundStart(
      game: GameSummary.fromJson(r.object('game')),
      round: r.optObject('round') == null
          ? null
          : RoundView.fromJson(r.object('round')),
    );
  }

  final GameSummary game;
  final RoundView? round;
}

/// `reveal_hint` result: only the newly revealed hint.
class HintReveal {
  const HintReveal({
    required this.roundId,
    required this.hintsRevealed,
    required this.hint,
  });

  factory HintReveal.fromJson(Object? json) {
    final r = JsonReader.root(json);
    return HintReveal(
      roundId: r.string('round_id'),
      hintsRevealed: r.integer('hints_revealed'),
      hint: HintCard.fromJson(r.object('hint')),
    );
  }

  final String roundId;
  final int hintsRevealed;
  final HintCard hint;
}
