import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/features/admin/image_form/image_form_state.dart';

import '../../../helpers/fake_game_api.dart';

ImageFormValues valid() => const ImageFormValues(
  eraId: 'modern',
  regionId: 'europe',
  countryCode: 'DE',
  title: 'Brandenburger Tor',
);

void main() {
  group('draft fields (what "Save as draft" sends)', () {
    test('a new image sends exactly the five draft keys', () {
      final fields = valid().draftFields().toJson();
      expect(fields.keys.toSet(), {
        'kind',
        'era_id',
        'region_id',
        'country_code',
        'internal_title',
      });
      expect(fields['internal_title'], 'Brandenburger Tor');
    });

    test('year and source values are never part of the draft fields', () {
      final v = valid().copyWith(
        yearMin: '1900',
        yearMax: '1910',
        sourceUrl: 'https://example.org',
        sourceName: 'Archive',
        author: 'Someone',
        license: 'CC0 1.0',
      );
      expect(v.draftFields().toJson().keys, isNot(contains('year_min')));
      expect(v.draftFields().toJson().values.join(), isNot(contains('1900')));
    });

    test('an update sends only the changed draft keys, trimmed', () {
      final base = valid();
      final next = base.copyWith(title: '  Neues Tor  ', countryCode: 'AT');
      expect(next.draftChanges(base)!.toJson(), {
        'country_code': 'AT',
        'internal_title': 'Neues Tor',
      });
      expect(base.draftChanges(base), isNull);
    });

    test('a change only in held-back fields sends nothing but is dirty', () {
      final base = valid();
      final next = base.copyWith(yearMin: '1900');
      expect(next.draftChanges(base), isNull);
      expect(next.draftDiffers(base), isFalse);
      expect(next.differs(base), isTrue);
    });
  });

  test('values of a stored image come from the detail', () {
    final v = ImageFormValues.fromDetail(makeAdminDetail());
    expect(v.title, 'Galata Köprüsü');
    expect(v.countryCode, 'TR');
    expect(v.yearMin, '1881');
    expect(v.license, 'CC0 1.0');
    final noAnswer = ImageFormValues.fromDetail(
      makeAdminDetail(withAnswer: false),
    );
    expect(noAnswer.yearMin, '');
    expect(noAnswer.sourceUrl, '');
  });

  group('help checks', () {
    test('a good draft has no issue', () {
      expect(checkImageForm(valid()), isEmpty);
      expect(draftValid(valid()), isTrue);
    });

    test('required fields', () {
      final issues = checkImageForm(const ImageFormValues());
      expect(issues[ImageFormField.title], ImageFormIssue.titleRequired);
      expect(issues[ImageFormField.era], ImageFormIssue.eraRequired);
      expect(issues[ImageFormField.region], ImageFormIssue.regionRequired);
      expect(issues[ImageFormField.country], ImageFormIssue.countryFormat);
    });

    test('country is two capital letters; TR needs the Turkey region', () {
      for (final bad in ['T', 'tr', 'TUR', '1A']) {
        expect(
          checkImageForm(
            valid().copyWith(countryCode: bad),
          )[ImageFormField.country],
          ImageFormIssue.countryFormat,
          reason: bad,
        );
      }
      expect(
        checkImageForm(
          valid().copyWith(countryCode: 'TR'),
        )[ImageFormField.country],
        ImageFormIssue.countryRegion,
      );
      expect(
        checkImageForm(valid().copyWith(countryCode: 'TR', regionId: 'turkey')),
        isEmpty,
      );
    });

    test('years: whole numbers, range, order; BC is negative', () {
      ImageFormIssue? years(String a, String b) => checkImageForm(
        valid().copyWith(yearMin: a, yearMax: b),
      )[ImageFormField.years];
      expect(years('', ''), isNull);
      expect(years('-500', '-499'), isNull);
      expect(years('−500', '1'), isNull);
      expect(years('abc', ''), ImageFormIssue.yearNotNumber);
      expect(years('1.5', ''), ImageFormIssue.yearNotNumber);
      expect(years('-10000', ''), ImageFormIssue.yearRange);
      expect(years('', '2101'), ImageFormIssue.yearRange);
      expect(years('1950', '1940'), ImageFormIssue.yearOrder);
      expect(years('1940', '1940'), isNull);
    });

    test('source link must be http(s); lengths', () {
      ImageFormIssue? url(String u) => checkImageForm(
        valid().copyWith(sourceUrl: u),
      )[ImageFormField.sourceUrl];
      expect(url(''), isNull);
      expect(url('https://example.org/a'), isNull);
      expect(url('http://example.org'), isNull);
      expect(url('ftp://example.org'), ImageFormIssue.urlFormat);
      expect(url('javascript:alert(1)'), ImageFormIssue.urlFormat);
      expect(url('example.org'), ImageFormIssue.urlFormat);
      expect(
        checkImageForm(
          valid().copyWith(title: 'x' * 201),
        )[ImageFormField.title],
        ImageFormIssue.titleTooLong,
      );
    });
  });

  test('server error codes point at the right input', () {
    expect(fieldForErrorCode('invalid_internal_title'), ImageFormField.title);
    expect(fieldForErrorCode('invalid_country'), ImageFormField.country);
    expect(
      fieldForErrorCode('region_country_mismatch'),
      ImageFormField.country,
    );
    expect(fieldForErrorCode('invalid_era'), ImageFormField.era);
    expect(fieldForErrorCode('invalid_region'), ImageFormField.region);
    expect(fieldForErrorCode('invalid_year'), ImageFormField.years);
    expect(fieldForErrorCode('invalid_url'), ImageFormField.sourceUrl);
    expect(fieldForErrorCode('invalid_source_name'), ImageFormField.sourceName);
    expect(fieldForErrorCode('invalid_author'), ImageFormField.author);
    expect(fieldForErrorCode('invalid_license'), ImageFormField.license);
    expect(fieldForErrorCode('stale_image'), isNull);
    expect(fieldForErrorCode('something_else'), isNull);
  });
}
