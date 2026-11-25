import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/core/theme/app_opacity.dart';
import 'package:histoguessr/core/theme/app_sizes.dart';
import 'package:histoguessr/core/widgets/admin_form_field.dart';
import 'package:histoguessr/core/widgets/where_map_box.dart';

import '../../../helpers/fake_game_api.dart';
import '../../../helpers/tap_target_audit.dart';
import 'image_form_env.dart';
import 'image_form_test.dart'
    show
        appButton,
        buttonOf,
        existing,
        fillNew,
        inputOf,
        tall,
        tapButton,
        textOf,
        typeInto;

const String _lat = 'Enlem';
const String _lng = 'Boylam';
const String _radius = 'Kabul yarıçapı (km)';

Finder get _map => find.byKey(const ValueKey('fake-map'));

Future<void> _tapMap(WidgetTester tester) async {
  await tester.ensureVisible(_map);
  await tester.tap(_map);
  await tester.pump();
}

Future<void> _fillAnswer(WidgetTester tester) async {
  await typeInto(tester, 'En erken yıl', '1880');
  await typeInto(tester, 'En geç yıl', '1890');
  await typeInto(tester, _lat, '52.5163');
  await typeInto(tester, _lng, '13.3777');
  await typeInto(tester, _radius, '2');
  await typeInto(tester, 'Yer adı (TR)', 'Brandenburg Kapısı, Berlin');
  await typeInto(tester, 'Yer adı (EN)', 'Brandenburg Gate, Berlin');
  await typeInto(tester, 'Cevap başlığı (TR)', 'Brandenburg Kapısı');
  await typeInto(tester, 'Cevap başlığı (EN)', 'Brandenburg Gate');
  await typeInto(tester, 'Kaynak bağlantısı', 'https://example.org/tor');
  await typeInto(tester, 'Eser sahibi', 'Biri');
  await tester.ensureVisible(find.text('Lisans').first);
  await tester.tap(
    find.byWidgetPredicate(
      (w) => w is AdminSelect<String> && w.semanticLabel == 'Lisans',
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('CC BY 4.0').last);
  await tester.pumpAndSettle();
}

AdminTextInput _input(WidgetTester tester, String label) =>
    tester.widget<AdminTextInput>(
      find.byWidgetPredicate(
        (w) => w is AdminTextInput && w.semanticLabel == label,
      ),
    );

void main() {
  group('the location card', () {
    testWidgets('has the map, the fields, the slider and the help', (
      tester,
    ) async {
      final env = FormEnv();
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      expect(find.text('Konum'), findsOneWidget);
      expect(_map, findsOneWidget);
      expect(find.byType(WhereMapBox), findsOneWidget);
      for (final label in [
        _lat,
        _lng,
        _radius,
        'Yer adı (TR)',
        'Yer adı (EN)',
        'Cevap başlığı (TR)',
        'Cevap başlığı (EN)',
      ]) {
        expect(inputOf(label), findsOneWidget, reason: label);
      }
      expect(find.byType(Slider), findsOneWidget);
      expect(find.textContaining('1 km'), findsOneWidget); // the help
      // A NEW image has no default radius: the field starts empty.
      expect(textOf(tester, _radius), '');
      expect(textOf(tester, _lat), '');
      expect(find.text('Kabul yarıçapı: – km'), findsOneWidget);
    });

    testWidgets('a stored place opens on its pin and ring', (tester) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      final cfg = env.probe.lastConfig!;
      expect(cfg.overlay.guess, const GeoPoint(41.01, 28.97));
      expect(cfg.overlay.acceptanceRing, isNotNull);
      // The camera opens around the stored point, not on the whole world.
      expect(cfg.initialBounds, isNotNull);
      expect(cfg.initialBounds!.south, lessThan(41.01));
      expect(cfg.initialBounds!.north, greaterThan(41.01));
      expect(cfg.initialBounds!.north - cfg.initialBounds!.south, lessThan(2));
      expect(textOf(tester, _lat), '41.01');
      expect(textOf(tester, _radius), '3.5');
      expect(find.text('Kabul yarıçapı: 3.5 km'), findsOneWidget);
    });

    testWidgets('the ring looks calmer than the game\'s (fill 20 %, 1 px)', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      final style = env.probe.lastConfig!.ringStyle!;
      expect(style.fillOpacity, AppOpacity.adminRingFill);
      expect(style.lineWidth, AppSizes.adminRingLineWidth);
      expect(AppOpacity.adminRingFill, 0.2);
      expect(AppSizes.adminRingLineWidth, 1);
    });
  });

  group('map <-> fields', () {
    testWidgets('a map click fills the fields with five decimals', (
      tester,
    ) async {
      final env = FormEnv();
      env.probe.tapPoint = const GeoPoint(41.0136449, 28.9550001);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      expect(env.probe.lastConfig!.overlay.guess, isNull);
      await _tapMap(tester);
      expect(textOf(tester, _lat), '41.01364');
      expect(textOf(tester, _lng), '28.95500');
      expect(
        env.probe.lastConfig!.overlay.guess,
        const GeoPoint(41.01364, 28.955),
      );
      // A second click moves the pin.
      env.probe.tapPoint = const GeoPoint(-33.8688, 151.2093);
      await _tapMap(tester);
      expect(textOf(tester, _lat), '-33.86880');
      expect(
        env.probe.lastConfig!.overlay.guess,
        const GeoPoint(-33.8688, 151.2093),
      );
    });

    testWidgets('a longitude past the date line is wrapped back', (
      tester,
    ) async {
      final env = FormEnv();
      env.probe.tapPoint = const GeoPoint(10, 190);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await _tapMap(tester);
      expect(textOf(tester, _lng), '-170.00000');
    });

    testWidgets('typed coordinates move the pin; junk keeps the last one', (
      tester,
    ) async {
      final env = FormEnv();
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await typeInto(tester, _lat, '39,92');
      expect(env.probe.lastConfig!.overlay.guess, isNull); // half done
      await typeInto(tester, _lng, '32.85');
      expect(env.probe.lastConfig!.overlay.guess, const GeoPoint(39.92, 32.85));
      // Out of range: the pin stays, the field says why.
      await typeInto(tester, _lat, '95');
      expect(env.probe.lastConfig!.overlay.guess, const GeoPoint(39.92, 32.85));
      expect(find.text('Enlem −90 ile 90 arasında olmalı.'), findsOneWidget);
      await typeInto(tester, _lng, '1.2.3');
      expect(find.text('Sayı yaz, ör. 41.0136.'), findsOneWidget);
      expect(env.probe.lastConfig!.overlay.guess, const GeoPoint(39.92, 32.85));
      // Cleared: the pin goes.
      await typeInto(tester, _lat, '');
      await typeInto(tester, _lng, '');
      expect(env.probe.lastConfig!.overlay.guess, isNull);
    });

    testWidgets('the radius slider, the number and the ring agree', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      final before = env.probe.lastConfig!.overlay.acceptanceRing;
      await typeInto(tester, _radius, '1200');
      expect(find.text('Kabul yarıçapı: 1200 km'), findsOneWidget);
      expect(
        tester.widget<Slider>(find.byType(Slider)).value,
        100, // parked at the end of 1–100
      );
      expect(env.probe.lastConfig!.overlay.acceptanceRing, isNot(before));
      await typeInto(tester, _radius, '0');
      expect(env.probe.lastConfig!.overlay.acceptanceRing, isNull);
      expect(
        find.text('Yarıçap 0\'dan büyük, en fazla 5000 km olmalı.'),
        findsOneWidget,
      );
      await typeInto(tester, _radius, '6000');
      expect(env.probe.lastConfig!.overlay.acceptanceRing, isNull);
      // The slider writes whole kilometres into the field.
      tester.widget<Slider>(find.byType(Slider)).onChanged!(25);
      await tester.pump();
      expect(textOf(tester, _radius), '25');
      expect(find.text('Kabul yarıçapı: 25 km'), findsOneWidget);
    });

    testWidgets('Enter on the map drops the pin at the centre', (tester) async {
      final env = FormEnv();
      env.probe.centerPoint = const GeoPoint(48.8584, 2.2945);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      final box = tester.widget<Focus>(
        find
            .descendant(
              of: find.byType(WhereMapBox),
              matching: find.byType(Focus),
            )
            .first,
      );
      box.focusNode!.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(textOf(tester, _lat), '48.85840');
      expect(textOf(tester, _lng), '2.29450');
    });
  });

  group('saving the answer', () {
    testWidgets('a COMPLETE new answer goes with the draft in one create', (
      tester,
    ) async {
      final env = FormEnv();
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await fillNew(tester);
      await _fillAnswer(tester);
      expect(find.textContaining('Cevap henüz kaydedilmedi'), findsNothing);

      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);

      expect(env.api.adminCreates, hasLength(1));
      expect(env.api.adminCreates.single.fields, {
        'kind': 'real',
        'era_id': 'nineteenth_century',
        'region_id': 'europe',
        'country_code': 'DE',
        'internal_title': 'Brandenburger Tor',
        'year_min': 1880,
        'year_max': 1890,
        'lat': 52.5163,
        'lng': 13.3777,
        'acceptance_radius_km': 2.0,
        'location_label_tr': 'Brandenburg Kapısı, Berlin',
        'location_label_en': 'Brandenburg Gate, Berlin',
        'result_title_tr': 'Brandenburg Kapısı',
        'result_title_en': 'Brandenburg Gate',
        'source_url': 'https://example.org/tor',
        'author': 'Biri',
        'license': 'CC BY 4.0',
      });
      expect(env.path, '/admin/gorsel/99999999-9999-4999-8999-999999999999');
      // Saved as the answer of the new image: the form is clean there.
      expect(textOf(tester, _lat), '52.5163');
      expect(find.textContaining('Cevap henüz kaydedilmedi'), findsNothing);
    });

    testWidgets('an INCOMPLETE answer: only the draft is sent, the gaps are '
        'named, the values stay', (tester) async {
      final env = FormEnv();
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await fillNew(tester);
      await typeInto(tester, 'En erken yıl', '1880');
      await typeInto(tester, _lat, '52.5');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);

      final fields = env.api.adminCreates.single.fields;
      expect(fields.keys.toSet(), {
        'kind',
        'era_id',
        'region_id',
        'country_code',
        'internal_title',
      });
      // On the new page the typed values are still there and listed as open.
      expect(env.path, '/admin/gorsel/99999999-9999-4999-8999-999999999999');
      expect(textOf(tester, _lat), '52.5');
      expect(textOf(tester, 'En erken yıl'), '1880');
      expect(find.textContaining('Cevap henüz kaydedilmedi'), findsOneWidget);
      expect(find.textContaining('Boylam'), findsWidgets);
      expect(find.textContaining('Yer adı (TR)'), findsWidgets);
    });

    testWidgets('after a save attempt, empty pieces say "required"', (
      tester,
    ) async {
      final env = FormEnv();
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await fillNew(tester);
      expect(find.text('Bu alan zorunlu.'), findsNothing);
      expect(find.textContaining('Cevap henüz kaydedilmedi'), findsNothing);
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      // The new image page: a fresh page shows no complaints before a try ...
      expect(env.path, startsWith('/admin/gorsel/9999'));
      await typeInto(tester, 'Başlık', 'Anders');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      expect(find.text('Bu alan zorunlu.'), findsWidgets);
      expect(find.textContaining('Cevap henüz kaydedilmedi'), findsOneWidget);
    });

    testWidgets('a new AI image without its AI details: no answer, the note '
        'names them (A8.3c-2b)', (tester) async {
      final env = FormEnv();
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await fillNew(tester);
      await tester.ensureVisible(find.text('AI canlandırma'));
      await tester.tap(find.text('AI canlandırma'));
      await env.settleMore(tester);
      await typeInto(tester, _lat, '52.5');
      await typeInto(tester, _lng, '13.4');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      final fields = env.api.adminCreates.single.fields;
      expect(fields.keys, isNot(contains('lat')));
      // The check boxes are draft fields: they go with the draft.
      expect(fields['ai_check_clothing'], false);
      expect(find.textContaining('Cevap henüz kaydedilmedi'), findsOneWidget);
      expect(find.textContaining('Üretim tarihi'), findsWidgets);
    });

    testWidgets('editing: only the changed answer keys + the revision', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      expect(appButton(tester, 'Taslak olarak kaydet').onPressed, isNull);
      await typeInto(tester, _radius, '7');
      expect(appButton(tester, 'Taslak olarak kaydet').onPressed, isNotNull);
      await typeInto(tester, 'Yer adı (EN)', ' New place ');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      final call = env.api.adminUpdates.single;
      expect(call.revision, 3);
      expect(call.fields, {
        'acceptance_radius_km': 7.0,
        'location_label_en': 'New place',
      });
      expect(find.text('Taslak kaydedildi.'), findsOneWidget);
      expect(appButton(tester, 'Taslak olarak kaydet').onPressed, isNull);
    });

    testWidgets('editing: clearing a required text withholds the answer, the '
        'draft change still goes', (tester) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await typeInto(tester, 'Yer adı (TR)', '');
      await typeInto(tester, 'Başlık', 'Yeni');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      expect(env.api.adminUpdates.single.fields, {'internal_title': 'Yeni'});
      expect(find.textContaining('Cevap henüz kaydedilmedi'), findsOneWidget);
      expect(textOf(tester, 'Yer adı (TR)'), '');
    });

    testWidgets('editing: an incomplete answer alone leaves the button off', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await typeInto(tester, _lat, '');
      expect(appButton(tester, 'Taslak olarak kaydet').onPressed, isNull);
      expect(find.textContaining('Cevap henüz kaydedilmedi'), findsOneWidget);
      expect(env.api.adminUpdates, isEmpty);
    });

    testWidgets('a draft with no answer row yet: a complete answer sends '
        'every key', (tester) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminDetail = makeAdminDetail(withAnswer: false);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await _fillAnswer(tester);
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      final fields = env.api.adminUpdates.single.fields!;
      expect(fields.keys, containsAll(['lat', 'lng', 'year_min', 'license']));
      expect(fields.keys, isNot(contains('internal_title')));
    });
  });

  group('locked image', () {
    testWidgets('place, radius and years are read only; texts stay open', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminDetail = makeAdminDetail(status: 'published');
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      for (final label in [_lat, _lng, _radius, 'En erken yıl', 'En geç yıl']) {
        expect(_input(tester, label).enabled, isFalse, reason: label);
      }
      for (final label in [
        'Yer adı (TR)',
        'Yer adı (EN)',
        'Cevap başlığı (TR)',
        'Cevap başlığı (EN)',
        'Kaynak bağlantısı',
        'Eser sahibi',
      ]) {
        expect(_input(tester, label).enabled, isTrue, reason: label);
      }
      expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
      expect(env.probe.lastConfig!.tapEnabled, isFalse);
      await _tapMap(tester);
      expect(textOf(tester, _lat), '41.01');
      // The map still shows the stored place.
      expect(env.probe.lastConfig!.overlay.guess, isNotNull);
    });

    testWidgets('a text edit of a locked image sends only that key', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminDetail = makeAdminDetail(status: 'published');
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await typeInto(tester, 'Cevap başlığı (TR)', 'Düzeltildi');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      expect(env.api.adminUpdates.single.fields, {
        'result_title_tr': 'Düzeltildi',
      });
    });
  });

  group('server errors of the answer', () {
    Future<FormEnv> saveWith(WidgetTester tester, Object error) async {
      final env = FormEnv();
      env.api.adminWriteError = error;
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await fillNew(tester);
      await _fillAnswer(tester);
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      return env;
    }

    testWidgets('invalid_radius sits under the radius', (tester) async {
      await saveWith(tester, const AdminImageError('invalid_radius', '22023'));
      expect(
        find.text('Kabul yarıçapı 0\'dan büyük, en fazla 5000 km olmalı.'),
        findsOneWidget,
      );
    });

    testWidgets('invalid_location_label sits under the place names', (
      tester,
    ) async {
      await saveWith(
        tester,
        const AdminImageError('invalid_location_label', '22023'),
      );
      expect(
        find.text('Yer adı 1–200 karakter olmalı (TR ve EN).'),
        findsOneWidget,
      );
    });

    testWidgets('invalid_result_title sits under the titles', (tester) async {
      await saveWith(
        tester,
        const AdminImageError('invalid_result_title', '22023'),
      );
      expect(
        find.text('Başlık 1–200 karakter olmalı (TR ve EN).'),
        findsOneWidget,
      );
    });

    testWidgets('invalid_latitude / invalid_longitude sit under their field', (
      tester,
    ) async {
      // The server's own codes arrive as the game's coordinate errors.
      await saveWith(tester, const InvalidLatitude());
      expect(find.text('Konum geçersiz (enlem).'), findsOneWidget);
    });

    testWidgets('answer_incomplete is a notice at the top of the form', (
      tester,
    ) async {
      await saveWith(
        tester,
        const AdminImageError('answer_incomplete', '22023'),
      );
      expect(find.textContaining('Cevap eksik:'), findsOneWidget);
    });
  });

  group('layout and targets', () {
    testWidgets('wide: the map sits left of the fields', (tester) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      final map = tester.getTopLeft(_map);
      final lat = tester.getTopLeft(inputOf(_lat));
      expect(lat.dx, greaterThan(map.dx + 200));
      final size = tester.getSize(find.byType(WhereMapBox));
      expect(size.width / size.height, closeTo(11 / 6, 0.05));
    });

    testWidgets('narrow: the map is on top, the fields below it', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: const Size(390, 3600));
      await env.settleMore(tester);
      final map = tester.getBottomLeft(_map);
      final lat = tester.getTopLeft(inputOf(_lat));
      expect(lat.dy, greaterThanOrEqualTo(map.dy));
      expect(tester.takeException(), isNull);
    });

    for (final size in const [
      Size(360, 740),
      Size(768, 1024),
      Size(1440, 900),
    ]) {
      testWidgets('${size.width.toInt()}x${size.height.toInt()}: no overflow, '
          'targets at least 44 px', (tester) async {
        final env = FormEnv(initialLocation: existing);
        await env.open(tester, size: size);
        await env.settleMore(tester);
        expect(tester.takeException(), isNull);
        expect(smallTapTargets(tester), isEmpty);
        expect(buttonOf('Taslak olarak kaydet'), findsOneWidget);
      });
    }

    testWidgets('the map and the slider are announced', (tester) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      final handle = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Cevap konumu haritası'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Kabul yarıçapı kaydırıcısı (1–100 km)'),
        findsOneWidget,
      );
      handle.dispose();
    });
  });
}
