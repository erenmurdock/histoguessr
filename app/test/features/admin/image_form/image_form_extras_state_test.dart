import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/features/admin/image_form/image_form_answer.dart';
import 'package:histoguessr/features/admin/image_form/image_form_state.dart';

import '../../../helpers/fake_game_api.dart';

ImageFormValues stored() => ImageFormValues.fromDetail(makeAdminDetail());

const HintDraft full = HintDraft(
  titleTr: 'a',
  titleEn: 'b',
  bodyTr: 'c',
  bodyEn: 'd',
);

void main() {
  group('slugifyTag (help only, the server decides)', () {
    test('lower case, Turkish letters, runs of other characters', () {
      expect(slugifyTag('Kıyafet Şapka!'), 'kiyafet_sapka');
      expect(slugifyTag('İstanbul'), 'istanbul');
      expect(slugifyTag('ISPARTA'), 'isparta');
      expect(slugifyTag('ÇAĞ ÖĞÜT'), 'cag_ogut');
      expect(slugifyTag('  a--b  '), 'a_b');
      expect(slugifyTag('x_y'), 'x_y');
      expect(slugifyTag('1923'), '1923');
    });

    test('nothing usable is null', () {
      expect(slugifyTag(''), isNull);
      expect(slugifyTag('  '), isNull);
      expect(slugifyTag('!!!'), isNull);
      expect(slugifyTag('___'), isNull);
    });

    test('the result is accepted by the server pattern (when 2-32 long)', () {
      final re = RegExp(r'^[a-z0-9_]{2,32}$');
      for (final raw in ['Kıyafet Şapka', 'İİİ', 'a b c', 'Çiçek', 'ab']) {
        expect(re.hasMatch(slugifyTag(raw)!), isTrue, reason: raw);
      }
    });
  });

  group('tagProblem', () {
    test('length, duplicate and the limit of 10', () {
      expect(tagProblem(null, const []), TagProblem.empty);
      expect(tagProblem('a', const []), TagProblem.length);
      expect(tagProblem('a' * 32, const []), isNull);
      expect(tagProblem('a' * 33, const []), TagProblem.length);
      expect(tagProblem('ab', const ['ab']), TagProblem.duplicate);
      final ten = [for (var i = 0; i < 10; i++) 'tag$i'];
      expect(tagProblem('more', ten), TagProblem.full);
      expect(tagProblem('more', ten.sublist(0, 9)), isNull);
    });

    test('more than 10 tags in the values is a help issue', () {
      final v = stored().copyWith(tags: [for (var i = 0; i < 11; i++) 't$i']);
      expect(
        checkImageForm(v)[ImageFormField.tags],
        ImageFormIssue.tagsTooMany,
      );
    });
  });

  group('the AI day', () {
    test('real days only, 2000-01-01 .. tomorrow', () {
      expect(parseIsoDay('2026-03-14'), DateTime.utc(2026, 3, 14));
      expect(parseIsoDay('2026-02-30'), isNull);
      expect(parseIsoDay('2026-3-1'), isNull);
      expect(parseIsoDay('14.03.2026'), isNull);
      final now = DateTime.utc(2026, 11, 25);
      expect(aiDayInRange(DateTime.utc(2000), now: now), isTrue);
      expect(aiDayInRange(DateTime.utc(1999, 12, 31), now: now), isFalse);
      expect(aiDayInRange(DateTime.utc(2026, 11, 26), now: now), isTrue);
      expect(aiDayInRange(DateTime.utc(2026, 11, 28), now: now), isFalse);
    });

    test('the help check only runs for AI images', () {
      final real = stored().copyWith(aiGeneratedOn: 'nonsense');
      expect(checkImageForm(real).containsKey(ImageFormField.aiDate), isFalse);
      final ai = real.copyWith(kind: 'ai');
      expect(
        checkImageForm(ai)[ImageFormField.aiDate],
        ImageFormIssue.aiDateFormat,
      );
    });
  });

  group('hint cards', () {
    test('empty / filled / partial / gap / too long', () {
      expect(hintsIssue(const [HintDraft(), HintDraft(), HintDraft()]), isNull);
      expect(hintsIssue(const [full, HintDraft(), HintDraft()]), isNull);
      expect(hintsIssue(const [full, full, full]), isNull);
      expect(
        hintsIssue(const [HintDraft(titleTr: 'x'), HintDraft(), HintDraft()]),
        ImageFormIssue.hintIncomplete,
      );
      expect(
        hintsIssue(const [HintDraft(), full, HintDraft()]),
        ImageFormIssue.hintGap,
      );
      expect(
        hintsIssue([full.copyWith(titleTr: 'x' * 81), const HintDraft()]),
        ImageFormIssue.tooLong,
      );
      expect(
        hintsIssue([full.copyWith(bodyEn: 'x' * 501)]),
        ImageFormIssue.tooLong,
      );
      expect(hintsIssue([full.copyWith(titleTr: 'x' * 80)]), isNull);
    });

    test('inputs: filled cards in order, trimmed', () {
      final v = stored().copyWith(
        hints: [
          full.copyWith(titleTr: '  one  '),
          const HintDraft(),
          full.copyWith(titleTr: 'three'),
        ],
      );
      expect(v.hintInputs.map((h) => h.titleTr), ['one', 'three']);
    });

    test('hints are read from the detail in position order', () {
      final v = ImageFormValues.fromDetail(
        makeAdminDetail(
          hints: const [
            {
              'title_tr': 'T1',
              'title_en': 'E1',
              'body_tr': 'a',
              'body_en': 'b',
            },
            {
              'title_tr': 'T2',
              'title_en': 'E2',
              'body_tr': 'a',
              'body_en': 'b',
            },
          ],
        ),
      );
      expect(v.hints[0].titleTr, 'T1');
      expect(v.hints[1].titleTr, 'T2');
      expect(v.hints[2].isEmpty, isTrue);
    });

    test('hintsDiffer ignores trimming and empty slots', () {
      final a = stored().copyWith(
        hints: [full, const HintDraft(), const HintDraft()],
      );
      final b = a.copyWith(
        hints: [
          full.copyWith(titleTr: ' a '),
          const HintDraft(),
          const HintDraft(),
        ],
      );
      expect(b.hintsDiffer(a), isFalse);
      expect(
        a
            .copyWith(
              hints: [
                full.copyWith(titleEn: 'z'),
                const HintDraft(),
                const HintDraft(),
              ],
            )
            .hintsDiffer(a),
        isTrue,
      );
    });
  });

  group('the answer plan with the new pieces', () {
    test('a stored answer, nothing typed: no answer part, no hints', () {
      final p = planAnswer(stored(), stored(), hasServerAnswer: true);
      expect(p.send, isFalse);
      expect(p.invalid, isEmpty);
    });

    test('hints on a stored row go as the whole array, only when changed', () {
      final base = stored();
      final next = base.copyWith(
        hints: [full, const HintDraft(), const HintDraft()],
      );
      final plan = planAnswer(next, base, hasServerAnswer: true);
      expect(plan.fields.keys, ['hints']);
      expect((plan.fields['hints']! as List), hasLength(1));
    });

    test('hints on a NEW row go with the answer; empty tags are not sent', () {
      final v = stored().copyWith(
        hints: [full, full, const HintDraft()],
        storyTr: 'Story',
      );
      final plan = planAnswer(
        v,
        const ImageFormValues(),
        hasServerAnswer: false,
      );
      expect(plan.send, isTrue);
      expect(plan.fields['hints'], hasLength(2));
      expect(plan.fields['story_tr'], 'Story');
      expect(plan.fields.containsKey('theme_tags'), isFalse);
      expect(plan.fields.containsKey('story_en'), isFalse);
    });

    test('tags: the list is compared by content, not by identity', () {
      final base = stored().copyWith(tags: ['a1', 'b2']);
      final same = base.copyWith(tags: ['a1', 'b2']);
      expect(planAnswer(same, base, hasServerAnswer: true).send, isFalse);
      final plan = planAnswer(
        base.copyWith(tags: ['b2']),
        base,
        hasServerAnswer: true,
      );
      expect(plan.fields, {
        'theme_tags': ['b2'],
      });
      final cleared = planAnswer(
        base.copyWith(tags: const []),
        base,
        hasServerAnswer: true,
      );
      expect(cleared.fields, {'theme_tags': <String>[]});
    });

    test('an invalid optional piece blocks the answer part, apart from the '
        'missing list', () {
      final base = stored();
      final cases = <InvalidPart, ImageFormValues>{
        InvalidPart.story: base.copyWith(storyEn: 'only en'),
        InvalidPart.storyUrl: base.copyWith(storySourceUrl: 'ftp://x'),
        InvalidPart.hints: base.copyWith(
          hints: const [
            HintDraft(titleTr: 'x'),
            HintDraft(),
            HintDraft(),
          ],
        ),
        InvalidPart.tags: base.copyWith(
          tags: [for (var i = 0; i < 11; i++) 't$i'],
        ),
      };
      cases.forEach((part, v) {
        final plan = planAnswer(
          v.copyWith(radius: '9'),
          base,
          hasServerAnswer: true,
        );
        expect(plan.invalid, [part], reason: '$part');
        expect(plan.missing, isEmpty, reason: '$part');
        expect(plan.send, isFalse, reason: '$part');
      });
    });

    test('missing and invalid are reported side by side', () {
      final v = const ImageFormValues(
        eraId: 'x',
        regionId: 'y',
        countryCode: 'DE',
        title: 't',
        storyEn: 'en only',
      );
      final plan = planAnswer(
        v,
        const ImageFormValues(),
        hasServerAnswer: false,
      );
      expect(plan.missing, isNotEmpty);
      expect(plan.invalid, [InvalidPart.story]);
    });

    test('switching AI -> real sends null AI keys; real -> AI sends none '
        'of the source keys', () {
      final ai = ImageFormValues.fromDetail(
        makeAdminDetail(
          kind: 'ai',
          answerJson: {
            ...mergeAnswerJson(null, {'year_min': 1})!,
            'year_min': 1881,
            'year_max': 1885,
            'lat': 41.01,
            'lng': 28.97,
            'acceptance_radius_km': 3.5,
            'location_label_tr': 'Yer',
            'location_label_en': 'Place',
            'result_title_tr': 'Başlık',
            'result_title_en': 'Title',
            'ai_model': 'M',
            'ai_prompt': 'P',
            'ai_generated_on': '2026-03-14',
          },
        ),
      );
      final real = ai.copyWith(
        kind: 'real',
        sourceUrl: 'https://example.org/a',
        author: 'A',
        license: 'CC0 1.0',
      );
      final plan = planAnswer(real, ai, hasServerAnswer: true);
      expect(plan.fields['ai_model'], isNull);
      expect(plan.fields.containsKey('ai_model'), isTrue);
      expect(plan.fields.containsKey('ai_prompt'), isTrue);
      expect(plan.fields.containsKey('ai_generated_on'), isTrue);
      expect(plan.fields['source_url'], 'https://example.org/a');
    });
  });

  group('the check boxes are draft fields', () {
    test('a new AI image sends all three, a real one none', () {
      final ai = stored().copyWith(kind: 'ai', aiClothing: true);
      expect(ai.draftFields().values['ai_check_clothing'], true);
      expect(ai.draftFields().values['ai_check_architecture'], false);
      expect(
        stored().draftFields().values.containsKey('ai_check_clothing'),
        isFalse,
      );
    });

    test('an update sends only the changed box; a real image that had ticks '
        'clears all three', () {
      final base = stored().copyWith(kind: 'ai');
      final next = base.copyWith(aiArchitecture: true);
      expect(next.draftChanges(base)!.values, {'ai_check_architecture': true});
      expect(base.draftChanges(base), isNull);
      final ticked = base.copyWith(aiClothing: true, aiObjectsText: true);
      final back = ticked.copyWith(kind: 'real');
      expect(back.draftChanges(ticked)!.values, {
        'kind': 'real',
        'ai_check_clothing': false,
        'ai_check_architecture': false,
        'ai_check_objects_text': false,
      });
    });

    test('a box alone makes the form dirty and savable', () {
      final base = stored().copyWith(kind: 'ai');
      expect(base.copyWith(aiClothing: true).differs(base), isTrue);
    });
  });

  group('server error codes map to the new fields', () {
    test('every code of the new inputs', () {
      expect(fieldForErrorCode('invalid_ai_model'), ImageFormField.aiModel);
      expect(fieldForErrorCode('invalid_ai_prompt'), ImageFormField.aiPrompt);
      expect(fieldForErrorCode('invalid_ai_date'), ImageFormField.aiDate);
      expect(fieldForErrorCode('invalid_ai_checks'), ImageFormField.aiChecks);
      expect(fieldForErrorCode('invalid_hints'), ImageFormField.hints);
      expect(fieldForErrorCode('invalid_story'), ImageFormField.story);
      expect(fieldForErrorCode('invalid_tags'), ImageFormField.tags);
      expect(fieldForErrorCode('invalid_url'), ImageFormField.sourceUrl);
    });
  });
}
