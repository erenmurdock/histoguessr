import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/core/map/nearest_place.dart';

PlaceCandidate c(
  double lat,
  double lng,
  PlaceClass cls, {
  String? name,
  Map<String, String> localized = const {},
}) => PlaceCandidate(
  point: GeoPoint(lat, lng),
  placeClass: cls,
  name: name,
  localizedNames: localized,
);

void main() {
  const click = GeoPoint(41.0, 29.0);

  test('class tags map to classes', () {
    expect(placeClassFromTag('city'), PlaceClass.city);
    expect(placeClassFromTag('suburb'), PlaceClass.neighbourhood);
    expect(placeClassFromTag('hamlet'), PlaceClass.village);
    expect(placeClassFromTag('country'), PlaceClass.country);
    expect(placeClassFromTag('province'), PlaceClass.state);
    expect(placeClassFromTag('locality'), PlaceClass.city);
    expect(placeClassFromTag(null), PlaceClass.other);
  });

  test('nearest named candidate wins', () {
    final r = pickNearestPlace(click, [
      c(41.5, 29.0, PlaceClass.village, name: 'Far'),
      c(41.01, 29.0, PlaceClass.village, name: 'Close'),
    ], languageCode: 'tr');
    expect(r?.name, 'Close');
    expect(r?.near, isTrue);
  });

  test('language name first, local name as fallback', () {
    final cand = c(
      41.0,
      29.0,
      PlaceClass.city,
      name: 'Istanbul-local',
      localized: {'tr': 'İstanbul', 'en': 'Istanbul'},
    );
    expect(
      pickNearestPlace(click, [cand], languageCode: 'tr')?.name,
      'İstanbul',
    );
    expect(
      pickNearestPlace(click, [cand], languageCode: 'en')?.name,
      'Istanbul',
    );
    expect(
      pickNearestPlace(click, [cand], languageCode: 'de')?.name,
      'Istanbul-local',
    );
  });

  test('candidates without any name are skipped', () {
    final r = pickNearestPlace(click, [
      c(41.0, 29.0, PlaceClass.city),
      c(41.1, 29.0, PlaceClass.town, name: 'Named'),
    ], languageCode: 'tr');
    expect(r?.name, 'Named');
  });

  test('empty list or only unnamed gives null', () {
    expect(pickNearestPlace(click, [], languageCode: 'tr'), isNull);
    expect(
      pickNearestPlace(click, [c(41, 29, PlaceClass.city)], languageCode: 'tr'),
      isNull,
    );
  });

  test('within 1 km the larger class wins', () {
    final r = pickNearestPlace(click, [
      c(41.0, 29.0, PlaceClass.neighbourhood, name: 'District'),
      c(41.003, 29.0, PlaceClass.city, name: 'City'),
    ], languageCode: 'tr');
    expect(r?.name, 'City');
  });

  test('thresholds decide "around" vs "nearest"', () {
    // 0.1 degree of latitude is about 11 km.
    final village = pickNearestPlace(click, [
      c(41.1, 29.0, PlaceClass.village, name: 'V'),
    ], languageCode: 'tr');
    expect(village?.near, isFalse); // village limit is 5 km
    final city = pickNearestPlace(click, [
      c(41.1, 29.0, PlaceClass.city, name: 'C'),
    ], languageCode: 'tr');
    expect(city?.near, isTrue); // city limit is 30 km
    final country = pickNearestPlace(click, [
      c(45.0, 29.0, PlaceClass.country, name: 'Land'),
    ], languageCode: 'tr');
    expect(country?.near, isTrue); // about 445 km, country limit 1500 km
    final state = pickNearestPlace(click, [
      c(45.0, 29.0, PlaceClass.state, name: 'Prov'),
    ], languageCode: 'tr');
    expect(state?.near, isFalse); // state limit is 300 km
  });

  test('thresholds grow with the class size', () {
    expect(
      nearThresholdKm(PlaceClass.neighbourhood),
      lessThan(nearThresholdKm(PlaceClass.city)),
    );
    expect(
      nearThresholdKm(PlaceClass.city),
      lessThan(nearThresholdKm(PlaceClass.state)),
    );
    expect(
      nearThresholdKm(PlaceClass.state),
      lessThan(nearThresholdKm(PlaceClass.country)),
    );
  });
}
