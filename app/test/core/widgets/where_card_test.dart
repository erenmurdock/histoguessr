import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/coordinate_format.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/core/map/guess_map.dart';
import 'package:histoguessr/core/map/map_overlay.dart';
import 'package:histoguessr/core/map/map_regions.dart';
import 'package:histoguessr/core/map/nearest_place.dart';
import 'package:histoguessr/core/widgets/app_icon_button.dart';
import 'package:histoguessr/core/widgets/where_card.dart';

import '../../helpers/fake_guess_map.dart';
import 'test_helpers.dart';

final labels = WhereLabels(
  title: 'Nerede?',
  maxPoints: '5.000 puan',
  hint: 'Haritaya tıkla, iğneni bırak. Yakınlaştırıp ince ayar yapabilirsin.',
  mapSemanticLabel: 'Tahmin haritası',
  mapSemanticHint: 'İğneyi harita merkezine bırak',
  zoomIn: 'Yakınlaştır',
  zoomOut: 'Uzaklaştır',
  noPin: 'Henüz iğne bırakılmadı',
  nearPlace: (n) => '$n civarı',
  nearestPlace: (n) => 'En yakın: $n',
  mapLoading: 'Loading the map',
  mapFailed: 'The map could not be loaded',
  mapRetry: 'Try again',
  coordinates: const CoordinateLabels(
    north: 'K',
    south: 'G',
    east: 'D',
    west: 'B',
  ),
);

const sampleResult = WhereResult(
  correct: GeoPoint(39.9334, 32.8597),
  acceptanceRadiusKm: 100,
);

class _Host extends StatefulWidget {
  const _Host({
    required this.probe,
    this.initial,
    this.regionId,
    this.result,
    this.onChangedSpy,
    this.controller,
  });

  final FakeMapProbe probe;
  final GeoPoint? initial;
  final String? regionId;
  final WhereResult? result;
  final ValueChanged<GeoPoint>? onChangedSpy;
  final GuessMapController? controller;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late GeoPoint? selected = widget.initial;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 560,
    child: WhereCard(
      selected: selected,
      regionId: widget.regionId,
      result: widget.result,
      labels: labels,
      languageCode: 'tr',
      mapBuilder: widget.probe.build,
      controller: widget.controller,
      onChanged: (p) {
        widget.onChangedSpy?.call(p);
        setState(() => selected = p);
      },
    ),
  );
}

PlaceCandidate place(
  String name,
  PlaceClass cls, {
  double lat = 41.05,
  double lng = 29.01,
}) => PlaceCandidate(point: GeoPoint(lat, lng), placeClass: cls, name: name);

void main() {
  testWidgets('shows title, points, hint and the no-pin text', (tester) async {
    final probe = FakeMapProbe();
    await pumpApp(tester, _Host(probe: probe));
    expect(find.text('Nerede?'), findsOneWidget);
    expect(find.text('5.000 puan'), findsOneWidget);
    expect(find.textContaining('Haritaya tıkla'), findsOneWidget);
    expect(find.text('Henüz iğne bırakılmadı'), findsOneWidget);
    expect(find.byKey(const ValueKey('fake-guess')), findsNothing);
  });

  testWidgets('map box is 2:1', (tester) async {
    final probe = FakeMapProbe();
    await pumpApp(tester, _Host(probe: probe));
    final size = tester.getSize(find.byKey(const ValueKey('fake-map')));
    expect(size.width / size.height, moreOrLessEquals(2, epsilon: 0.05));
  });

  testWidgets('a click on the map reports the point and shows the pin', (
    tester,
  ) async {
    final probe = FakeMapProbe(
      candidates: [place('Beşiktaş', PlaceClass.town)],
    );
    final reported = <GeoPoint>[];
    await pumpApp(tester, _Host(probe: probe, onChangedSpy: reported.add));
    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await tester.pump();
    await tester.pump();
    expect(reported, [const GeoPoint(41.05, 29.01)]);
    expect(find.byKey(const ValueKey('fake-guess')), findsOneWidget);
    expect(find.text('Beşiktaş civarı'), findsOneWidget);
    expect(find.text('41.05° K, 29.01° D'), findsOneWidget);
    expect(find.text('Henüz iğne bırakılmadı'), findsNothing);
    expect(probe.placeQueries, [const GeoPoint(41.05, 29.01)]);
  });

  testWidgets('a far place reads "En yakın: ..."', (tester) async {
    // Village 1 degree (about 111 km) away: beyond its 5 km limit.
    final probe = FakeMapProbe(
      candidates: [place('Uzak Köy', PlaceClass.village, lat: 42.05)],
    );
    await pumpApp(
      tester,
      _Host(probe: probe, initial: const GeoPoint(41.05, 29.01)),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('En yakın: Uzak Köy'), findsOneWidget);
  });

  testWidgets('no place found: only the coordinates are shown', (tester) async {
    final probe = FakeMapProbe();
    await pumpApp(
      tester,
      _Host(probe: probe, initial: const GeoPoint(-33.87, -151.21)),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('33.87° G, 151.21° B'), findsOneWidget);
    expect(find.textContaining('civarı'), findsNothing);
    expect(find.textContaining('En yakın'), findsNothing);
  });

  testWidgets('zoom buttons drive the map and are 44 px targets', (
    tester,
  ) async {
    final probe = FakeMapProbe();
    await pumpApp(tester, _Host(probe: probe));
    await tester.tap(find.bySemanticsLabel('Yakınlaştır'));
    await tester.tap(find.bySemanticsLabel('Uzaklaştır'));
    await tester.tap(find.bySemanticsLabel('Uzaklaştır'));
    expect(probe.zoomIns, 1);
    expect(probe.zoomOuts, 2);
    final buttons = find.byType(AppIconButton);
    expect(buttons, findsNWidgets(2));
    for (var i = 0; i < 2; i++) {
      expectMinTouchTarget(tester, buttons.at(i));
    }
  });

  testWidgets('region id reaches the map as its initial bounds', (
    tester,
  ) async {
    final probe = FakeMapProbe();
    await pumpApp(tester, _Host(probe: probe, regionId: 'turkey'));
    expect(probe.lastConfig!.initialBounds, regionBounds['turkey']);
  });

  testWidgets('no region means the world view', (tester) async {
    final probe = FakeMapProbe();
    await pumpApp(tester, _Host(probe: probe));
    expect(probe.lastConfig!.initialBounds, isNull);
    expect(probe.lastConfig!.tapEnabled, isTrue);
  });

  testWidgets('result mode: both markers, click does not move the pin', (
    tester,
  ) async {
    final probe = FakeMapProbe();
    final reported = <GeoPoint>[];
    await pumpApp(
      tester,
      _Host(
        probe: probe,
        initial: const GeoPoint(41.05, 29.01),
        result: sampleResult,
        onChangedSpy: reported.add,
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('fake-guess')), findsOneWidget);
    expect(find.byKey(const ValueKey('fake-correct')), findsOneWidget);
    final cfg = probe.lastConfig!;
    expect(cfg.tapEnabled, isFalse);
    expect(cfg.overlay.correct, sampleResult.correct);
    expect(cfg.overlay.line, isNotNull);
    expect(cfg.overlay.acceptanceRing, isNotNull);
    expect(cfg.overlay.fitBounds, isNotNull);

    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await tester.pump();
    expect(reported, isEmpty);
  });

  testWidgets('Enter on the focused map drops the pin at the map centre', (
    tester,
  ) async {
    final probe = FakeMapProbe(centerPoint: const GeoPoint(39.0, 35.0));
    final reported = <GeoPoint>[];
    await pumpApp(tester, _Host(probe: probe, onChangedSpy: reported.add));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab); // map box
    await tester.pump();
    expect(find.byKey(const ValueKey('where-map-focus-ring')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(reported, [const GeoPoint(39.0, 35.0)]);
    expect(find.text('39.00° K, 35.00° D'), findsOneWidget);
  });

  testWidgets('arrow keys pan and +/- zoom while the map is focused', (
    tester,
  ) async {
    final probe = FakeMapProbe();
    await pumpApp(tester, _Host(probe: probe));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.equal);
    await tester.sendKeyEvent(LogicalKeyboardKey.minus);
    expect(probe.pans, [const Offset(80, 0), const Offset(0, -80)]);
    expect(probe.zoomIns, 1);
    expect(probe.zoomOuts, 1);
  });

  testWidgets('Enter does nothing in result mode', (tester) async {
    final probe = FakeMapProbe();
    final reported = <GeoPoint>[];
    await pumpApp(
      tester,
      _Host(probe: probe, result: sampleResult, onChangedSpy: reported.add),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(reported, isEmpty);
  });

  testWidgets('the focus ring is hidden after a mouse click on the map', (
    tester,
  ) async {
    final probe = FakeMapProbe();
    await pumpApp(tester, _Host(probe: probe));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey('fake-map')),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('where-map-focus-ring')), findsNothing);
  });

  testWidgets('semantics: label, value and the drop-at-centre action', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final probe = FakeMapProbe();
    await pumpApp(
      tester,
      _Host(probe: probe, initial: const GeoPoint(41.05, 29.01)),
    );
    await tester.pump();
    final node = tester.getSemantics(find.bySemanticsLabel('Tahmin haritası'));
    expect(node.value, contains('41.05° K, 29.01° D'));
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });

  testWidgets('an external controller is used for zoom', (tester) async {
    final probe = FakeMapProbe();
    final controller = GuessMapController();
    await pumpApp(tester, _Host(probe: probe, controller: controller));
    controller.zoomIn();
    expect(probe.zoomIns, 1);
    expect(controller.isAttached, isTrue);
  });
}
