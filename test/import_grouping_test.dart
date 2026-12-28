import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/import/file_grouping.dart';

/// The suggested groups as group name to file names.
Map<String, List<String>> groupsOf(List<String> names) => {
  for (final group in suggestGroups(names))
    group.name: [for (final i in group.files) names[i]],
};

void main() {
  group('Files are grouped', () {
    test('by unit and set, in the order of skills', () {
      expect(
        groupsOf([
          'Answer Key Unit 10 Set 2.pdf',
          'Listening Unit 10 Set 2.docx',
          'Vocabulary Unit 10 Set 2.pdf',
          'Writing Unit 10 Set 2.pdf',
          'Reading Unit 10 Set 2.pdf',
        ]),
        {
          'Unit 10 Set 2': [
            'Reading Unit 10 Set 2.pdf',
            'Listening Unit 10 Set 2.docx',
            'Writing Unit 10 Set 2.pdf',
            'Vocabulary Unit 10 Set 2.pdf',
            'Answer Key Unit 10 Set 2.pdf',
          ],
        },
      );
    });

    test('whatever the separators, case and word order', () {
      expect(
        groupsOf([
          'Reading Unit 10 Set 2.pdf',
          'LISTENING_UNIT-10_SET-2.pdf',
          'unit10set2writing.pdf',
          'SpeakingUnit10Set2.pdf',
          'U10S2 grammar.pdf',
          'Set 02 Unit 010 [Answer Key].pdf',
        ]).values.single,
        hasLength(6),
      );
    });

    test('with Turkish names', () {
      expect(
        groupsOf([
          'Cevap Anahtarı 10. ünite 2. set.pdf',
          'DİNLEME 10. ÜNİTE 2. SET.pdf',
          'Okuma 10. Ünite 2. Set.pdf',
          // letters with separate accents
          'U\u0308nite 3 dil bilgisi.pdf',
          'Ünite 3 yazma ödevi.pdf',
        ]),
        {
          '10. Ünite 2. Set': [
            'Okuma 10. Ünite 2. Set.pdf',
            'DİNLEME 10. ÜNİTE 2. SET.pdf',
            'Cevap Anahtarı 10. ünite 2. set.pdf',
          ],
          'Ünite 3': [
            'Ünite 3 yazma ödevi.pdf',
            'U\u0308nite 3 dil bilgisi.pdf',
          ],
        },
      );
    });

    test('by part, in natural order', () {
      expect(
        groupsOf([
          'Unit 5 Part 10.pdf',
          'Unit 5 Part 2.pdf',
          'Unit 5 Part 1.pdf',
        ]),
        {
          'Unit 5': [
            'Unit 5 Part 1.pdf',
            'Unit 5 Part 2.pdf',
            'Unit 5 Part 10.pdf',
          ],
        },
      );
    });

    test('with other words and numbers in common', () {
      expect(
        groupsOf([
          'Cambridge IELTS 15 Test 1 Listening.pdf',
          'Cambridge IELTS 15 Test 1 Reading.pdf',
          'English B1 Unit 10A Reading.pdf',
          'English B1 Unit 10A Listening.pdf',
          'Reading Unit 1.2.pdf',
          'Listening Unit 1.2.pdf',
        ]).keys,
        ['Cambridge IELTS 15 Test 1', 'English B1 Unit 10A', 'Unit 1.2'],
      );
    });

    test('without second copies of the same file', () {
      expect(
        groupsOf([
          'Reading Unit 4 (1).pdf',
          'Reading Unit 4.pdf',
          'Listening Unit 4 (2).pdf',
          'Reading Unit 4 - Kopya.pdf',
        ]),
        {
          'Unit 4': ['Reading Unit 4.pdf', 'Listening Unit 4 (2).pdf'],
        },
      );
    });
  });

  group('Files are not grouped', () {
    for (final names in [
      ['Reading Unit 1.pdf', 'Listening Unit 10.pdf'],
      ['Reading Unit 10 Set 1.pdf', 'Listening Unit 10 Set 2.pdf'],
      ['Reading Unit 1 Set 10.pdf', 'Listening Unit 10 Set 1.pdf'],
      ['Reading Unit 11 Set 1.pdf', 'Listening Unit 1 Set 11.pdf'],
      ['Reading Unit (10).pdf', 'Listening Unit (11).pdf'],
      ['Reading Unit 10A.pdf', 'Listening Unit 10B.pdf'],
      ['Reading Unit 1.2.pdf', 'Listening Unit 1.3.pdf'],
      ['Okuma 1. Ünite.pdf', 'Dinleme 11. Ünite.pdf'],
      // different subjects, books or dates
      ['Math Unit 3 Homework.pdf', 'Physics Unit 3 Homework.pdf'],
      ['B1 Unit 3 Reading.pdf', 'B2 Unit 3 Listening.pdf'],
      ['2024-12-01 Unit 3 Reading.pdf', '2024-12-02 Unit 3 Listening.pdf'],
      ['Cambridge 15 Test 1 Reading.pdf', 'Cambridge 16 Test 1 Listening.pdf'],
      // different labels
      ['Unit 3 Reading.pdf', 'Set 3 Listening.pdf'],
      ['Unit 3 Reading.pdf', 'Unit 3 Set 1 Listening.pdf'],
      // nothing says that these belong together
      ['Reading.pdf', 'Listening.pdf'],
      ['Reading 10.pdf', 'Listening 10.pdf'],
      ['IMG_20241201_101112.pdf', 'IMG_20241201_101113.pdf'],
      ['Part 1.pdf', 'Part 2.pdf'],
      // the same document twice
      ['Reading Unit 4.pdf', 'Reading Unit 4 (1).pdf'],
      ['Reading Unit 4.pdf', 'reading_unit_4.docx'],
      ['Reading Unit 4.pdf', 'Reading Unit 4 - Copy (2).pdf'],
      ['', '.pdf', '(1).pdf', '-.pdf'],
    ])
      test(names.join(', '), () => expect(groupsOf(names), isEmpty));
  });

  test('compareNames is natural and ignores case', () {
    final names = ['part 10', 'Part 2', 'Ünite 3', 'part 1', 'Unite 20']
      ..sort(compareNames);
    expect(names, ['part 1', 'Part 2', 'part 10', 'Ünite 3', 'Unite 20']);
  });

  test('compareForMerging keeps units together', () {
    final names = [
      'Unit 10 Reading.pdf',
      'Unit 2 Answer Key.pdf',
      'Unit 2 Listening.pdf',
      'Unit 2 Reading.pdf',
    ]..sort(compareForMerging);
    expect(names, [
      'Unit 2 Reading.pdf',
      'Unit 2 Listening.pdf',
      'Unit 2 Answer Key.pdf',
      'Unit 10 Reading.pdf',
    ]);
  });
}
