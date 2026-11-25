import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/features/admin/image_form/image_form_answer.dart';
import 'package:histoguessr/features/admin/image_form/image_form_state.dart';

import '../../../helpers/fake_game_api.dart';

ImageFormValues draft() => const ImageFormValues(
  eraId: 'nineteenth_century',
  regionId: 'europe',
  countryCode: 'DE',
  title: 'Brandenburger Tor',
);

ImageFormValues complete() => draft().copyWith(
  yearMin: '1881',
  yearMax: '1885',
  lat: '41.0136',
  lng: '28.955',
  radius: '3.5',
  locationLabelTr: 'Galata Köprüsü, İstanbul',
  locationLabelEn: 'Galata Bridge, Istanbul',
  resultTitleTr: 'Galata Köprüsü',
  resultTitleEn: 'Galata Bridge',
  sourceUrl: 'https://example.org/a',
  author: 'Biri',
  license: 'CC0 1.0',
);

void main() {
  group('typed numbers', () {
    test('decimals: point or comma, U+2212, no junk', () {
      expect(parseDecimal('41.0136'), 41.0136);
      expect(parseDecimal(' 41,0136 '), 41.0136);
      expect(parseDecimal('−12.5'), -12.5);
      expect(parseDecimal('-0.5'), -0.5);
      expect(parseDecimal('.5'), 0.5);
      for (final bad in [
        '',
        ' ',
        'abc',
        '1e5',
        '--1',
        '1.2.3',
        'NaN',
        'Infinity',
        '4 1',
      ]) {
        expect(parseDecimal(bad), isNull, reason: bad);
      }
    });

    test('numbers print without a useless .0', () {
      expect(formatNumber(5), '5');
      expect(formatNumber(3.5), '3.5');
      expect(formatNumber(41.0136), '41.0136');
    });

    test('map clicks write five decimals and never "-0.00000"', () {
      expect(formatCoordinateInput(41.01364999), '41.01365');
      expect(formatCoordinateInput(-12.3456789), '-12.34568');
      expect(formatCoordinateInput(-0.000001), '0.00000');
    });
  });

  group('fields -> pin', () {
    test('both coordinates valid -> a pin; otherwise none', () {
      expect(
        pinOf(draft().copyWith(lat: '41,5', lng: '−28.9')),
        const GeoPoint(41.5, -28.9),
      );
      expect(pinOf(draft().copyWith(lat: '41.5')), isNull);
      expect(pinOf(draft().copyWith(lat: 'x', lng: '10')), isNull);
      expect(pinOf(draft().copyWith(lat: '90.1', lng: '10')), isNull);
      expect(pinOf(draft().copyWith(lat: '10', lng: '-180.5')), isNull);
      expect(pinOf(draft().copyWith(lat: '90', lng: '-180')), isNotNull);
    });
  });

  group('help checks for the place', () {
    ImageFormIssue? issue(ImageFormField f, ImageFormValues v) =>
        checkImageForm(v)[f];

    test('latitude and longitude', () {
      final v = draft();
      expect(issue(ImageFormField.latitude, v.copyWith(lat: '')), isNull);
      expect(
        issue(ImageFormField.latitude, v.copyWith(lat: 'abc')),
        ImageFormIssue.coordinateNotNumber,
      );
      expect(
        issue(ImageFormField.latitude, v.copyWith(lat: '91')),
        ImageFormIssue.latitudeRange,
      );
      expect(issue(ImageFormField.latitude, v.copyWith(lat: '-90')), isNull);
      expect(
        issue(ImageFormField.longitude, v.copyWith(lng: '180.01')),
        ImageFormIssue.longitudeRange,
      );
      expect(issue(ImageFormField.longitude, v.copyWith(lng: '-180')), isNull);
    });

    test('radius: above 0, at most 5000', () {
      final v = draft();
      expect(issue(ImageFormField.radius, v.copyWith(radius: '0.1')), isNull);
      expect(issue(ImageFormField.radius, v.copyWith(radius: '5000')), isNull);
      expect(
        issue(ImageFormField.radius, v.copyWith(radius: '0')),
        ImageFormIssue.radiusRange,
      );
      expect(
        issue(ImageFormField.radius, v.copyWith(radius: '5000.5')),
        ImageFormIssue.radiusRange,
      );
      expect(
        issue(ImageFormField.radius, v.copyWith(radius: 'many')),
        ImageFormIssue.radiusNotNumber,
      );
    });

    test('texts: 200 characters at most', () {
      expect(
        issue(
          ImageFormField.locationLabels,
          draft().copyWith(locationLabelEn: 'x' * 201),
        ),
        ImageFormIssue.tooLong,
      );
      expect(
        issue(
          ImageFormField.resultTitles,
          draft().copyWith(resultTitleTr: 'x' * 201),
        ),
        ImageFormIssue.tooLong,
      );
    });
  });

  group('what is still missing', () {
    List<AnswerPart> missing(ImageFormValues v, {bool server = false}) =>
        missingAnswerParts(v, hasServerAnswer: server);

    test('a complete real photo misses nothing', () {
      expect(missing(complete()), isEmpty);
    });

    test('an empty form misses every piece of a real photo', () {
      expect(
        missing(draft()),
        unorderedEquals([
          AnswerPart.yearMin,
          AnswerPart.yearMax,
          AnswerPart.latitude,
          AnswerPart.longitude,
          AnswerPart.radius,
          AnswerPart.locationLabelTr,
          AnswerPart.locationLabelEn,
          AnswerPart.resultTitleTr,
          AnswerPart.resultTitleEn,
          AnswerPart.sourceUrl,
          AnswerPart.author,
          AnswerPart.license,
        ]),
      );
    });

    test('each piece alone is reported when it is the only one blank', () {
      final cases = <AnswerPart, ImageFormValues>{
        AnswerPart.yearMin: complete().copyWith(yearMin: ''),
        AnswerPart.yearMax: complete().copyWith(yearMax: ' '),
        AnswerPart.latitude: complete().copyWith(lat: ''),
        AnswerPart.longitude: complete().copyWith(lng: ''),
        AnswerPart.radius: complete().copyWith(radius: ''),
        AnswerPart.locationLabelTr: complete().copyWith(locationLabelTr: ''),
        AnswerPart.locationLabelEn: complete().copyWith(locationLabelEn: ' '),
        AnswerPart.resultTitleTr: complete().copyWith(resultTitleTr: ''),
        AnswerPart.resultTitleEn: complete().copyWith(resultTitleEn: ''),
        AnswerPart.sourceUrl: complete().copyWith(sourceUrl: ''),
        AnswerPart.author: complete().copyWith(author: ''),
        AnswerPart.license: complete().copyWith(license: ''),
      };
      cases.forEach((part, v) => expect(missing(v), [part], reason: '$part'));
    });

    test('an invalid value counts as missing', () {
      expect(missing(complete().copyWith(lat: '95')), [AnswerPart.latitude]);
      expect(missing(complete().copyWith(radius: '0')), [AnswerPart.radius]);
      expect(missing(complete().copyWith(radius: '6000')), [AnswerPart.radius]);
      expect(missing(complete().copyWith(sourceUrl: 'ftp://x.org')), [
        AnswerPart.sourceUrl,
      ]);
      expect(missing(complete().copyWith(yearMin: '1990', yearMax: '1980')), [
        AnswerPart.yearMin,
        AnswerPart.yearMax,
      ]);
      expect(missing(complete().copyWith(yearMin: '-10000')), [
        AnswerPart.yearMin,
      ]);
    });

    test('an AI image: model, prompt and day are asked for (A8.3c-2b)', () {
      final ai = complete().copyWith(kind: 'ai');
      expect(missing(ai), [
        AnswerPart.aiModel,
        AnswerPart.aiPrompt,
        AnswerPart.aiDate,
      ]);
      // The source fields are not asked for.
      expect(missing(ai.copyWith(sourceUrl: '', author: '', license: '')), [
        AnswerPart.aiModel,
        AnswerPart.aiPrompt,
        AnswerPart.aiDate,
      ]);
      // Filled, the AI answer is complete (also with a stored row).
      final full = ai.copyWith(
        aiModel: 'Model X',
        aiPrompt: 'a street',
        aiGeneratedOn: '2026-03-14',
      );
      expect(missing(full), isEmpty);
      expect(missing(full, server: true), isEmpty);
      expect(missing(full.copyWith(aiGeneratedOn: '2026-02-30')), [
        AnswerPart.aiDate,
      ]);
      expect(missing(full.copyWith(aiGeneratedOn: '1999-12-31')), [
        AnswerPart.aiDate,
      ]);
      expect(missing(full.copyWith(aiModel: 'x' * 101)), [AnswerPart.aiModel]);
    });
  });

  group('answer part of a save', () {
    test('a complete NEW answer sends every key with a value, parsed', () {
      final plan = planAnswer(complete(), draft(), hasServerAnswer: false);
      expect(plan.missing, isEmpty);
      expect(plan.fields, {
        'year_min': 1881,
        'year_max': 1885,
        'lat': 41.0136,
        'lng': 28.955,
        'acceptance_radius_km': 3.5,
        'location_label_tr': 'Galata Köprüsü, İstanbul',
        'location_label_en': 'Galata Bridge, Istanbul',
        'result_title_tr': 'Galata Köprüsü',
        'result_title_en': 'Galata Bridge',
        'source_url': 'https://example.org/a',
        'author': 'Biri',
        'license': 'CC0 1.0',
      });
    });

    test('values are trimmed and a comma decimal is sent as a number', () {
      final v = complete().copyWith(
        lat: ' 41,5 ',
        locationLabelTr: '  Yer  ',
        sourceName: ' Arşiv ',
      );
      final f = planAnswer(v, draft(), hasServerAnswer: false).fields;
      expect(f['lat'], 41.5);
      expect(f['location_label_tr'], 'Yer');
      expect(f['source_name'], 'Arşiv');
    });

    test('an incomplete answer sends nothing and lists what is missing', () {
      final v = complete().copyWith(lat: '', lng: '', locationLabelEn: '');
      final plan = planAnswer(v, draft(), hasServerAnswer: false);
      expect(plan.send, isFalse);
      expect(plan.fields, isEmpty);
      expect(plan.missing, [
        AnswerPart.latitude,
        AnswerPart.longitude,
        AnswerPart.locationLabelEn,
      ]);
    });

    test('a complete NEW AI image sends its AI details, no source keys', () {
      final plan = planAnswer(
        complete().copyWith(
          kind: 'ai',
          aiModel: ' Model X ',
          aiPrompt: 'a street',
          aiGeneratedOn: '2026-03-14',
          sourceName: 'x',
        ),
        draft(),
        hasServerAnswer: false,
      );
      expect(plan.missing, isEmpty);
      expect(plan.send, isTrue);
      expect(plan.fields['ai_model'], 'Model X');
      expect(plan.fields['ai_prompt'], 'a street');
      expect(plan.fields['ai_generated_on'], '2026-03-14');
      for (final k in ['source_url', 'author', 'license', 'source_name']) {
        expect(plan.fields.containsKey(k), isFalse, reason: k);
      }
    });

    test('a stored answer: only the changed keys', () {
      final base = ImageFormValues.fromDetail(makeAdminDetail());
      final next = base.copyWith(radius: '7', author: '  Başkası ');
      final plan = planAnswer(next, base, hasServerAnswer: true);
      expect(plan.fields, {'acceptance_radius_km': 7.0, 'author': 'Başkası'});
    });

    test('a stored answer, nothing changed -> no answer part', () {
      final base = ImageFormValues.fromDetail(makeAdminDetail());
      expect(planAnswer(base, base, hasServerAnswer: true).send, isFalse);
      // The same number typed differently is not a change.
      expect(
        planAnswer(
          base.copyWith(lat: '41.010', radius: '3,50'),
          base,
          hasServerAnswer: true,
        ).send,
        isFalse,
      );
    });

    test('clearing the optional source name sends null', () {
      final base = ImageFormValues.fromDetail(makeAdminDetail());
      final plan = planAnswer(
        base.copyWith(sourceName: ' '),
        base,
        hasServerAnswer: true,
      );
      expect(plan.fields, {'source_name': null});
    });

    test('clearing a required field of a stored answer withholds it', () {
      final base = ImageFormValues.fromDetail(makeAdminDetail());
      final plan = planAnswer(
        base.copyWith(locationLabelTr: ''),
        base,
        hasServerAnswer: true,
      );
      expect(plan.send, isFalse);
      expect(plan.missing, [AnswerPart.locationLabelTr]);
    });

    test('a stored draft without an answer row gets every key', () {
      final base = ImageFormValues.fromDetail(
        makeAdminDetail(withAnswer: false),
      );
      final plan = planAnswer(complete(), base, hasServerAnswer: false);
      expect(plan.fields.keys, contains('year_min'));
      expect(plan.fields.keys, contains('license'));
    });
  });

  group('dirty state', () {
    test('answer values count as changes; equal numbers do not', () {
      final base = ImageFormValues.fromDetail(makeAdminDetail());
      expect(base.differs(base), isFalse);
      expect(base.copyWith(lat: '41.010').differs(base), isFalse);
      expect(base.copyWith(lat: '41.02').differs(base), isTrue);
      expect(base.copyWith(resultTitleEn: 'X').differs(base), isTrue);
      // Draft keys are still told apart from answer keys.
      expect(base.copyWith(lat: '41.02').draftDiffers(base), isFalse);
    });

    test('values of a stored image fill the place and the texts', () {
      final v = ImageFormValues.fromDetail(makeAdminDetail());
      expect(v.lat, '41.01');
      expect(v.lng, '28.97');
      expect(v.radius, '3.5');
      expect(v.locationLabelTr, 'Yer');
      expect(v.resultTitleEn, 'Title');
      final none = ImageFormValues.fromDetail(
        makeAdminDetail(withAnswer: false),
      );
      expect(none.lat, '');
      expect(none.radius, '');
    });
  });

  test('server codes of the place point at the right input', () {
    expect(fieldForErrorCode('invalid_latitude'), ImageFormField.latitude);
    expect(fieldForErrorCode('invalid_longitude'), ImageFormField.longitude);
    expect(fieldForErrorCode('invalid_radius'), ImageFormField.radius);
    expect(
      fieldForErrorCode('invalid_location_label'),
      ImageFormField.locationLabels,
    );
    expect(
      fieldForErrorCode('invalid_result_title'),
      ImageFormField.resultTitles,
    );
    expect(fieldForErrorCode('answer_incomplete'), isNull);
  });
}
