import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/json_reader.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';
import 'package:histoguessr/core/api/supabase_game_api.dart';
import 'package:histoguessr/l10n/admin_l10n.dart';
import 'package:histoguessr/l10n/app_localizations.dart';
import 'package:histoguessr/l10n/app_localizations_en.dart';
import 'package:histoguessr/l10n/app_localizations_tr.dart';
import 'package:histoguessr/l10n/game_error_l10n.dart';

Map<String, Object?> detailJson({bool withAnswer = true}) => {
  'id': '83000000-0000-4000-8000-0000000000aa',
  'kind': 'real',
  'status': 'draft',
  'archived_at': null,
  'revision': 3,
  'era_id': 'modern',
  'region_id': 'europe',
  'country_code': 'DE',
  'storage_key': '0123456789abcdef0123456789abcdef.webp',
  'width': 1600,
  'height': 1067,
  'internal_title': 'Internal',
  'ai_checks': {
    'clothing': false,
    'architecture': false,
    'objects_text': false,
  },
  'created_at': '2026-11-24T10:00:00.123456+00:00',
  'updated_at': '2026-11-24T10:05:00+00:00',
  'in_use': false,
  'daily_locked': false,
  'publish_problems': ['story_missing'],
  'answer': withAnswer
      ? {
          'year_min': 1881,
          'year_max': 1885,
          'lat': 41.01,
          'lng': 28.97,
          'acceptance_radius_km': 3.5,
          'location_label_tr': 'Yer',
          'location_label_en': 'Place',
          'result_title_tr': 'Başlık',
          'result_title_en': 'Title',
          'source_url': 'https://example.org/x',
          'author': 'Author',
          'license': 'CC0',
          'source_name': 'Archive',
          'ai_model': null,
          'ai_prompt': null,
          'ai_generated_on': null,
          'story_tr': 'Hikâye',
          'story_en': null,
          'story_source_url': null,
          'theme_tags': ['harbour', 'ottoman'],
        }
      : null,
  'hints': [
    for (var p = 1; p <= (withAnswer ? 3 : 0); p++)
      {
        'position': p,
        'title_tr': 'T$p',
        'title_en': 'E$p',
        'body_tr': 'B$p',
        'body_en': 'F$p',
      },
  ],
};

void main() {
  group('AdminImageDetail', () {
    test('parses an image with answer, hints, story and tags', () {
      final d = AdminImageDetail.fromJson(detailJson());
      expect(d.revision, 3);
      expect(d.isArchived, isFalse);
      expect(d.publishProblems, ['story_missing']);
      expect(d.canPublish, isFalse);
      expect(d.coreLocked, isFalse);
      expect(d.answer!.storyTr, 'Hikâye');
      expect(d.answer!.sourceName, 'Archive');
      expect(d.answer!.themeTags, ['harbour', 'ottoman']);
      expect(d.hints.map((h) => h.position), [1, 2, 3]);
      expect(d.hints.first.bodyEn, 'F1');
    });

    test('a draft without answer: answer null, no hints', () {
      final d = AdminImageDetail.fromJson(detailJson(withAnswer: false));
      expect(d.answer, isNull);
      expect(d.hints, isEmpty);
    });

    test('published or played images have locked core fields', () {
      final published = AdminImageDetail.fromJson({
        ...detailJson(),
        'status': 'published',
        'publish_problems': <String>[],
      });
      expect(published.coreLocked, isTrue);
      expect(published.canPublish, isTrue);
      final used = AdminImageDetail.fromJson({...detailJson(), 'in_use': true});
      expect(used.coreLocked, isTrue);
      final archived = AdminImageDetail.fromJson({
        ...detailJson(),
        'archived_at': '2026-11-24T11:00:00+00:00',
      });
      expect(archived.isArchived, isTrue);
    });

    test('a missing field names its path', () {
      for (final key in [
        'revision',
        'in_use',
        'daily_locked',
        'hints',
        'storage_key',
      ]) {
        final bad = Map<String, Object?>.of(detailJson())..remove(key);
        try {
          AdminImageDetail.fromJson(bad);
          fail('should throw for $key');
        } on ApiParseException catch (e) {
          expect(e.path, contains(key));
        }
      }
    });
  });

  group('A8.3 additions to the A8.2 models', () {
    test(
      'list item: archived_at and revision are read, default when absent',
      () {
        final base = {
          'id': 'x',
          'kind': 'real',
          'status': 'draft',
          'era_id': 'modern',
          'region_id': 'europe',
          'country_code': 'DE',
          'storage_key': 'k',
          'width': 1,
          'height': 1,
          'internal_title': 't',
          'ai_checks': {
            'clothing': false,
            'architecture': false,
            'objects_text': false,
          },
          'created_at': '2026-11-24T10:00:00Z',
          'updated_at': '2026-11-24T10:00:00Z',
          'hint_count': 0,
          'answer': null,
        };
        final old = AdminImage.fromJson(JsonReader(base));
        expect(old.revision, 0);
        expect(old.isArchived, isFalse);
        final now = AdminImage.fromJson(
          JsonReader({
            ...base,
            'revision': 4,
            'archived_at': '2026-11-24T11:00:00Z',
          }),
        );
        expect(now.revision, 4);
        expect(now.isArchived, isTrue);
      },
    );

    test('pool stats: archived is read, 0 when absent', () {
      final base = {
        'published': 1,
        'in_review': 2,
        'draft': 3,
        'target': 300,
        'daily_scheduled_days': 4,
      };
      expect(AdminPoolStats.fromJson(base).archived, 0);
      expect(AdminPoolStats.fromJson({...base, 'archived': 5}).archived, 5);
    });
  });

  group('AdminImageFields', () {
    test('accepts exactly the server whitelist', () {
      expect(AdminImageFields.keys, hasLength(29));
      expect(AdminImageFields.keys, containsAll(AdminImageFields.draftKeys));
      for (final forbidden in [
        'status',
        'storage_key',
        'width',
        'revision',
        'archived_at',
        'id',
      ]) {
        expect(
          () => AdminImageFields({forbidden: 'x'}),
          throwsArgumentError,
          reason: forbidden,
        );
      }
    });

    test('keeps "absent" and "null" apart and is not changeable', () {
      final f = AdminImageFields({'story_en': null, 'year_min': 1900});
      final json = f.toJson();
      expect(json.containsKey('story_en'), isTrue);
      expect(json['story_en'], isNull);
      expect(json.containsKey('story_tr'), isFalse);
      expect(() => f.values['x'] = 1, throwsUnsupportedError);
      expect(AdminImageFields().isEmpty, isTrue);
    });

    test('hints are sent in order with the four text keys', () {
      final json = AdminImageFields.hintsJson(const [
        AdminHintInput(titleTr: 'a', titleEn: 'b', bodyTr: 'c', bodyEn: 'd'),
        AdminHintInput(titleTr: 'e', titleEn: 'f', bodyTr: 'g', bodyEn: 'h'),
      ]);
      expect(json, [
        {'title_tr': 'a', 'title_en': 'b', 'body_tr': 'c', 'body_en': 'd'},
        {'title_tr': 'e', 'title_en': 'f', 'body_tr': 'g', 'body_en': 'h'},
      ]);
    });
  });

  group('SupabaseGameApi (A8.3)', () {
    late String fn;
    late Map<String, dynamic> params;

    SupabaseGameApi api(Object? response) => SupabaseGameApi((f, p) async {
      fn = f;
      params = p;
      return response;
    });

    test('adminGetImage', () async {
      final d = await api(detailJson()).adminGetImage('img-1');
      expect(fn, 'admin_get_image');
      expect(params, {'p_image_id': 'img-1'});
      expect(d.revision, 3);
    });

    test('adminCreateImage sends the upload and the fields', () async {
      await api(detailJson()).adminCreateImage(
        uploadId: 'up-1',
        fields: AdminImageFields({'kind': 'real', 'country_code': 'DE'}),
      );
      expect(fn, 'admin_create_image');
      expect(params, {
        'p_upload_id': 'up-1',
        'p_fields': {'kind': 'real', 'country_code': 'DE'},
      });
    });

    test('adminUpdateImage: revision always, upload only when set', () async {
      await api(detailJson()).adminUpdateImage('img-1', revision: 3);
      expect(fn, 'admin_update_image');
      expect(params, {
        'p_image_id': 'img-1',
        'p_expected_revision': 3,
        'p_fields': <String, Object?>{},
      });
      await api(detailJson()).adminUpdateImage(
        'img-1',
        revision: 4,
        fields: AdminImageFields({'story_tr': null}),
        uploadId: 'up-2',
      );
      expect(params, {
        'p_image_id': 'img-1',
        'p_expected_revision': 4,
        'p_fields': {'story_tr': null},
        'p_upload_id': 'up-2',
      });
    });

    test('adminSetImageStatus', () async {
      await api(detailJson()).adminSetImageStatus(
        'img-1',
        revision: 5,
        status: AdminImageStatus.archived,
      );
      expect(fn, 'admin_set_image_status');
      expect(params, {
        'p_image_id': 'img-1',
        'p_expected_revision': 5,
        'p_status': 'archived',
      });
    });

    test('an answer that breaks the contract is a ParseError', () async {
      final bad = detailJson()..remove('revision');
      await expectLater(
        api(bad).adminGetImage('x'),
        throwsA(isA<ParseError>()),
      );
    });
  });

  group('GameError codes (A8.3)', () {
    test('every admin image code maps to AdminImageError with its state', () {
      GameError.adminImageCodes.forEach((code, state) {
        final e = GameError.fromPostgrest(state, code);
        expect(e, isA<AdminImageError>(), reason: code);
        expect(e.code, code);
        expect(e.sqlState, state);
      });
      // 32 from A8.3 + invalid_ids, image_not_deletable, image_in_use (A8.5)
      expect(GameError.adminImageCodes, hasLength(35));
    });

    test('the older codes keep their own types', () {
      GameError of(String code, String state) =>
          GameError.fromPostgrest(state, code);
      expect(of('invalid_kind', '22023'), isA<InvalidKind>());
      expect(of('invalid_era', '22023'), isA<InvalidEra>());
      expect(of('invalid_region', '22023'), isA<InvalidRegion>());
      expect(of('invalid_year', '22023'), isA<InvalidYear>());
      expect(of('invalid_latitude', '22023'), isA<InvalidLatitude>());
      expect(of('invalid_longitude', '22023'), isA<InvalidLongitude>());
      expect(of('invalid_filter', '22023'), isA<InvalidFilter>());
      expect(of('admin_required', '42501'), isA<AdminRequired>());
      expect(of('mfa_required', '42501'), isA<MfaRequired>());
      // the profile rule mapping is unchanged
      expect(
        GameError.fromPostgrest('23514', 'new row violates check constraint'),
        isA<InvalidDisplayName>(),
      );
    });

    test('an admin write hit by a table rule is not a display name error', () {
      final failing = SupabaseGameApi(
        (f, p) async => throw const InvalidDisplayName(),
      );
      expect(
        failing.adminSetImageStatus('x', revision: 1, status: 'published'),
        throwsA(
          isA<AdminImageError>().having(
            (e) => e.code,
            'code',
            'constraint_violation',
          ),
        ),
      );
    });
  });

  group('l10n', () {
    for (final AppLocalizations l in [
      AppLocalizationsTr(),
      AppLocalizationsEn(),
    ]) {
      test('${l.localeName}: every admin image code has its own text', () {
        final codes = [
          ...GameError.adminImageCodes.keys,
          'constraint_violation',
        ];
        final texts = {for (final c in codes) l.adminImageErrorMessage(c)};
        expect(texts, hasLength(codes.length), reason: 'no shared texts');
        expect(texts, isNot(contains(l.adminImageErrorGeneric)));
        for (final c in codes) {
          expect(l.adminImageErrorMessage(c), isNot(contains(c)));
        }
        expect(l.adminImageErrorMessage('nope'), l.adminImageErrorGeneric);
        expect(
          l.messageFor(const AdminImageError('image_locked', '55000')),
          l.adminImageErrorImageLocked,
        );
      });
    }
  });
}
