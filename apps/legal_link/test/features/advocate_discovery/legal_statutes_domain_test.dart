import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/features/advocate_discovery/data/models/legal_statute_dto.dart';
import 'package:legal_link/features/advocate_discovery/data/repositories/mock_advocate_discovery_repository.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/legal_statute.dart';
import 'package:legal_link/features/advocate_discovery/domain/use_cases/get_statutes_for_case_type.dart';

void main() {
  group('LegalStatuteDto parsing', () {
    test('maps the full whitelisted row', () {
      final dto = LegalStatuteDto.fromJson({
        'act_id': 75,
        'title': 'The Code of Criminal Procedure, 1898',
        'year': 1898,
        'language': 'en',
        'needs_2026_review': true,
        'amendment_note_en': 'Amended by Ordinance 2025 (act id 1549).',
        'amendment_note_bn': 'অধ্যাদেশ, ২০২৫ (act id 1549) দ্বারা সংশোধিত।',
        'note_en': 'Procedure for arrest, investigation, trial.',
        'note_bn': 'গ্রেপ্তার, তদন্ত, বিচারের প্রক্রিয়া।',
        'source_url': 'https://bdlaws.minlaw.gov.bd/act-print-75.html',
        'source_attribution': 'bdlaws.minlaw.gov.bd (metadata index)',
      });
      final entity = dto.toEntity();
      expect(entity.actId, 75);
      expect(entity.year, 1898);
      expect(entity.needs2026Review, isTrue);
      expect(entity.amendmentNoteEn, contains('1549'));
      expect(entity.noteBn, contains('তদন্ত'));
      expect(entity.sourceUrl, startsWith('https://bdlaws.minlaw.gov.bd/'));
    });

    test('nullable notes/amendments and demo defaults parse safely', () {
      final entity = LegalStatuteDto.fromJson({
        'act_id': 952,
        'title': 'বাংলাদেশ শ্রম আইন, ২০০৬',
        'year': 2006,
        'language': 'bn',
        'needs_2026_review': false,
        'amendment_note_en': null,
        'amendment_note_bn': null,
        'note_en': null,
        'note_bn': null,
        'source_url': 'https://bdlaws.minlaw.gov.bd/act-print-952.html',
        'source_attribution': '',
      }).toEntity();
      expect(entity.needs2026Review, isFalse);
      expect(entity.amendmentNoteFor('bn'), isNull);
      expect(entity.noteFor('bn'), isNull);
      expect(entity.language, 'bn');
    });
  });

  group('LegalStatuteRef locale note pickers', () {
    const law = LegalStatuteRef(
      actId: 1,
      title: 'T',
      year: 2000,
      language: 'mixed',
      noteEn: 'english note',
      noteBn: 'বাংলা নোট',
      amendmentNoteEn: 'amendment en',
      sourceUrl: 'https://bdlaws.minlaw.gov.bd/act-print-1.html',
      sourceAttribution: 'a',
    );

    test('prefers the active locale with graceful fallbacks', () {
      expect(law.noteFor('bn'), 'বাংলা নোট');
      expect(law.noteFor('en'), 'english note');
      expect(law.amendmentNoteFor('bn'), 'amendment en'); // bn missing -> en
      expect(law.amendmentNoteFor('en'), 'amendment en');
    });

    test('blank strings fall through to the other locale', () {
      const blankBn = LegalStatuteRef(
        actId: 2,
        title: 'T',
        year: 2000,
        language: 'mixed',
        noteEn: 'english note',
        noteBn: '   ',
        sourceUrl: 'u',
        sourceAttribution: 'a',
      );
      expect(blankBn.noteFor('bn'), 'english note');
    });
  });

  group('GetStatutesForCaseType use case', () {
    test('rejects unknown case types before touching the repository', () async {
      final repo = MockAdvocateDiscoveryRepository();
      final useCase = GetStatutesForCaseType(repo);
      await expectLater(
        useCase.call('zzz'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'invalid_case_type',
          ),
        ),
      );
    });

    test('valid types pass through to the repository', () async {
      final repo = MockAdvocateDiscoveryRepository();
      final useCase = GetStatutesForCaseType(repo);
      final laws = await useCase.call('criminal');
      expect(laws, isNotEmpty);
      expect(laws.first.actId, 11); // Penal Code rank 1
    });
  });

  group('Mock catalog parity (all six PR #82 case types)', () {
    test('every case type yields ranked metadata-only rows', () async {
      const types = [
        'bail',
        'criminal',
        'family',
        'property',
        'labor',
        'women_child',
      ];
      for (final type in types) {
        final repo = MockAdvocateDiscoveryRepository();
        final laws = await repo.getStatutesForCaseType(type);
        expect(laws, isNotEmpty, reason: type);
        expect(laws.length, lessThanOrEqualTo(4));
        for (final law in laws) {
          expect(
            law.sourceUrl,
            matches(RegExp(r'^https://bdlaws\.minlaw\.gov\.bd/')),
            reason: '$type/${law.actId}',
          );
          expect(law.title.trim(), isNotEmpty);
          expect(law.year, greaterThan(1790));
        }
      }
    });

    test(
      'criminal catalog carries the 2026-review flag + amendment note',
      () async {
        final repo = MockAdvocateDiscoveryRepository();
        final laws = await repo.getStatutesForCaseType('criminal');
        final crpc = laws.firstWhere((l) => l.actId == 75);
        expect(crpc.needs2026Review, isTrue);
        expect(crpc.amendmentNoteBn, contains('২০২৫'));
        expect(crpc.noteBn, isNotNull);
      },
    );

    test('labor anchor is the consolidated Labour Act 2006', () async {
      final repo = MockAdvocateDiscoveryRepository();
      final laws = await repo.getStatutesForCaseType('labor');
      expect(laws.first.actId, 952);
      expect(laws.first.language, 'bn');
    });

    test('invalid types throw instead of faking an empty list', () async {
      final repo = MockAdvocateDiscoveryRepository();
      await expectLater(
        repo.getStatutesForCaseType('unknown_type'),
        throwsA(isA<StateError>()),
      );
    });
  });
}
