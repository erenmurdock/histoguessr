import 'geo_point.dart';

/// Initial map boxes for the database region ids (`regions` table).
///
/// FIRST ESTIMATE: boxes are generous so each region fits a 2:1 map; tune in
/// beta (A10.4) with the scoring scales. The player can always leave the box.
const Map<String, MapBounds> regionBounds = {
  'turkey': MapBounds(south: 35.6, west: 25.4, north: 42.4, east: 45.0),
  'europe': MapBounds(south: 34.0, west: -25.0, north: 71.5, east: 45.0),
  'middle_east': MapBounds(south: 11.5, west: 25.0, north: 42.5, east: 63.5),
  'asia': MapBounds(south: -11.0, west: 40.0, north: 77.8, east: 180.0),
  'africa': MapBounds(south: -35.0, west: -18.0, north: 37.5, east: 52.0),
  'americas': MapBounds(south: -56.0, west: -170.0, north: 72.0, east: -34.0),
  'oceania': MapBounds(south: -48.0, west: 110.0, north: -1.0, east: 180.0),
};

/// Box for [regionId]; null (world view) for null or an unknown id.
MapBounds? boundsForRegion(String? regionId) =>
    regionId == null ? null : regionBounds[regionId];
