import 'dart:convert';
import 'dart:io';

import 'package:histoguessr/core/api/models/guess_models.dart';
import 'package:histoguessr/core/api/models/room_models.dart';
import 'package:histoguessr/core/api/models/round_models.dart';
import 'package:histoguessr/core/map/geo_point.dart';

/// Real server answers, made by `supabase/tests/a13_4_room_samples.py`.
final Map<String, Object?> roomFixtures = {
  for (final f in Directory('test/fixtures/room').listSync().whereType<File>())
    f.uri.pathSegments.last.replaceFirst('.json', ''): jsonDecode(
      f.readAsStringSync(),
    ),
};

/// Every plain value inside [value], through all room classes. Fails on a
/// class it does not know, so nothing can hide in a new one.
Iterable<Object> leaves(Object? value) sync* {
  switch (value) {
    case null:
      return;
    case RoomValue(:final props):
      yield* leaves(props);
    case Iterable<Object?>():
      for (final v in value) {
        yield* leaves(v);
      }
    case String() || num() || bool() || DateTime() || Duration() || Enum():
      yield value;
    case GeoPoint(:final lat, :final lng):
      yield* [lat, lng];
    case RoundImage():
      yield* [value.storageKey, value.kind, value.width, value.height];
    case RoundStory():
      yield* leaves([value.tr, value.en, value.sourceUrl]);
    case RoundAnswer():
      yield* leaves([
        value.yearMin,
        value.yearMax,
        value.point,
        value.acceptanceRadiusKm,
        value.locationLabelTr,
        value.locationLabelEn,
        value.resultTitleTr,
        value.resultTitleEn,
        value.sourceUrl,
        value.author,
        value.license,
        value.aiModel,
        value.aiGeneratedOn,
      ]);
    case Exception():
      yield value;
    default:
      throw StateError('unknown class in the room state: ${value.runtimeType}');
  }
}
