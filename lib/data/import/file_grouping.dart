import 'package:collection/collection.dart';

/// Files that probably belong in one note.
class const SuggestedGroup({
  /// The part that the file names have in common, e.g. "Unit 10 Set 2".
  required final String name,

  /// Indices into the given file names, in the order of the note's pages.
  required final List<int> files,
});

/// Finds files which share their numbers and labels (e.g. unit 10, set 2)
/// but contain different skills or parts (e.g. reading, listening, part 2).
///
/// Anything else that differs between two names keeps them apart,
/// since a missing suggestion is better than a wrong one.
List<SuggestedGroup> suggestGroups(List<String> fileNames) {
  final names = [for (final fileName in fileNames) _FileName.parse(fileName)];
  final candidates = <String, List<int>>{};
  for (final (i, name) in names.indexed) {
    if (!name.hasLabel) continue;
    candidates.putIfAbsent(name.identity, () => []).add(i);
  }

  final groups = <SuggestedGroup>[];
  for (final indices in candidates.values) {
    // Two files with the same contents, e.g. a second download,
    // shouldn't both be in the note
    final distinct = <String, int>{};
    for (final i in indices) {
      final previous = distinct[names[i].contents];
      if (previous == null || names[previous].isCopy && !names[i].isCopy) {
        distinct[names[i].contents] = i;
      }
    }
    if (distinct.length < 2) continue;

    final files = distinct.values.toList()
      ..sort((a, b) => _FileName.compareContents(names[a], names[b]));
    groups.add(SuggestedGroup(name: names[files.first].common, files: files));
  }
  return groups..sort((a, b) => compareNames(a.name, b.name));
}

/// Orders files that go into one note: by what they're about ("Unit 2" before
/// "Unit 10"), then reading, listening, writing, others and answer keys.
int compareForMerging(String a, String b) {
  final (nameA, nameB) = (_FileName.parse(a), _FileName.parse(b));
  final common = compareNames(nameA.common, nameB.common);
  return common != 0 ? common : _FileName.compareContents(nameA, nameB);
}

/// Natural order: ignores case, and "Part 2" is before "Part 10".
int compareNames(String a, String b) => compareNatural(_fold(a), _fold(b));

String _fold(String text) {
  final buffer = StringBuffer();
  for (final char
      in text.replaceAll(RegExp('[Iİı]'), 'i').toLowerCase().split('')) {
    buffer.write(_plainLetters[char] ?? char);
  }
  return buffer.toString().replaceAll(RegExp('[\u0300-\u036f]'), '');
}

const _plainLetters = {
  'ç': 'c',
  'ğ': 'g',
  'ö': 'o',
  'ş': 's',
  'ü': 'u',
  'â': 'a',
  'î': 'i',
  'û': 'u',
};

/// Letters are sometimes stored as a letter and a separate accent.
const _composedLetters = {
  'c\u0327': 'ç',
  'C\u0327': 'Ç',
  'g\u0306': 'ğ',
  'G\u0306': 'Ğ',
  'o\u0308': 'ö',
  'O\u0308': 'Ö',
  's\u0327': 'ş',
  'S\u0327': 'Ş',
  'u\u0308': 'ü',
  'U\u0308': 'Ü',
  'I\u0307': 'İ',
};

/// Words that say what a number counts. The number tells documents apart.
const _labels = {
  'unit': 'unit',
  'unite': 'unit',
  'unitesi': 'unit',
  'u': 'unit',
  'set': 'set',
  'seti': 'set',
  's': 'set',
  'chapter': 'chapter',
  'ch': 'chapter',
  'bolum': 'chapter',
  'week': 'week',
  'hafta': 'week',
  'lesson': 'lesson',
  'ders': 'lesson',
  'module': 'module',
  'modul': 'module',
  'test': 'test',
  'testi': 'test',
  'quiz': 'quiz',
  'exam': 'exam',
  'sinav': 'exam',
  'deneme': 'exam',
  'book': 'book',
  'kitap': 'book',
  'level': 'level',
  'seviye': 'level',
  'section': 'section',
  'topic': 'topic',
  'konu': 'topic',
  'theme': 'theme',
  'tema': 'theme',
};

/// Like [_labels], but for pieces of the same document.
const _partLabels = {
  'part': 'part',
  'pt': 'part',
  'kisim': 'part',
  'parca': 'part',
  'page': 'page',
  'pg': 'page',
  'sayfa': 'page',
};

enum _Skill {
  reading,
  listening,
  writing,
  speaking,
  grammar,
  vocabulary,
  worksheet,
  homework,
  script,
  answerKey,
}

const _skills = <String, _Skill>{
  'reading': .reading,
  'okuma': .reading,
  'listening': .listening,
  'dinleme': .listening,
  'writing': .writing,
  'yazma': .writing,
  'speaking': .speaking,
  'konusma': .speaking,
  'grammar': .grammar,
  'gramer': .grammar,
  'dilbilgisi': .grammar,
  'vocabulary': .vocabulary,
  'vocab': .vocabulary,
  'kelime': .vocabulary,
  'kelimeler': .vocabulary,
  'sozcuk': .vocabulary,
  'sozcukler': .vocabulary,
  'worksheet': .worksheet,
  'homework': .homework,
  'odev': .homework,
  'odevi': .homework,
  'script': .script,
  'transcript': .script,
  'tapescript': .script,
  'answer': .answerKey,
  'answers': .answerKey,
  'key': .answerKey,
  'answerkey': .answerKey,
  'cevap': .answerKey,
  'cevaplar': .answerKey,
  'cevaplari': .answerKey,
  'anahtar': .answerKey,
  'anahtari': .answerKey,
  'cozum': .answerKey,
  'cozumler': .answerKey,
  'cozumleri': .answerKey,
  'solution': .answerKey,
  'solutions': .answerKey,
};

const _fillers = {'and', 've'};

class _Token {
  new(Match match)
    : text = match[0]!,
      folded = _fold(match[0]!),
      start = match.start,
      end = match.end;

  final String text;
  final String folded;
  final int start;
  final int end;

  late final isNumber = RegExp(r'^\d').hasMatch(text);
  late final number = folded.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  late _Skill? skill = _skills[folded];
  bool get isLabel =>
      _labels.containsKey(folded) || _partLabels.containsKey(folded);

  /// The number that this label belongs to, or the other way around.
  _Token? partner;

  bool get isPart =>
      _partLabels.containsKey(isNumber ? partner?.folded : folded) &&
      partner != null;
}

class _FileName {
  new _({
    required this.identity,
    required this.hasLabel,
    required this.common,
    required this.skills,
    required this.parts,
    required this.isCopy,
    required this.fileName,
  });

  /// Equal for files that are about the same thing.
  final String identity;

  /// Whether [identity] has a number with a label.
  final bool hasLabel;

  /// The file name without its skills and parts.
  final String common;

  final List<_Skill> skills;

  /// The numbers of the parts.
  final List<String> parts;

  /// Whether the name ends with e.g. "(1)" or "- Copy".
  final bool isCopy;

  final String fileName;

  /// Equal for files that have the same role in a group.
  late final contents =
      '${skills.map((skill) => skill.name).join(',')}|${parts.join(',')}';

  int get _rank {
    if (skills.contains(_Skill.answerKey)) return 4;
    if (skills.contains(_Skill.reading)) return 0;
    if (skills.contains(_Skill.listening)) return 1;
    if (skills.contains(_Skill.writing)) return 2;
    return 3;
  }

  static int compareContents(_FileName a, _FileName b) {
    if (a._rank != b._rank) return a._rank.compareTo(b._rank);
    final parts = compareNatural(a.parts.join(' '), b.parts.join(' '));
    return parts != 0 ? parts : compareNames(a.fileName, b.fileName);
  }

  static final _tokenRegex = RegExp(
    r'\d+|\p{Lu}+(?!\p{Ll})|\p{Lu}?\p{Ll}+|\p{L}+',
    unicode: true,
  );

  static List<_Token> _tokenize(String text) =>
      _tokenRegex.allMatches(text).map(_Token.new).toList();

  static final _copyWord = RegExp(
    r'[\s_-]+\(?(copy|kopya|kopyası)\)?([\s_]*\(?\d{1,2}\)?)?$',
    caseSensitive: false,
    unicode: true,
  );
  static final _copyNumber = RegExp(r'[\s_]*\(\d{1,2}\)$');

  static (String stem, bool isCopy) _removeCopySuffix(String stem) {
    var isCopy = false;
    while (true) {
      var match = _copyWord.firstMatch(stem);
      if (match == null) {
        match = _copyNumber.firstMatch(stem);
        if (match == null) return (stem, isCopy);
        // "Unit (10)" isn't a copy
        final before = _tokenize(stem.substring(0, match.start));
        if (before.isEmpty || before.last.isLabel) return (stem, isCopy);
      }
      stem = stem.substring(0, match.start);
      isCopy = true;
    }
  }

  factory parse(String fileName) {
    final dot = fileName.lastIndexOf('.');
    var stem = dot > 0 ? fileName.substring(0, dot) : fileName;
    for (final MapEntry(:key, :value) in _composedLetters.entries) {
      stem = stem.replaceAll(key, value);
    }
    stem = stem.replaceAll(RegExp("['’`´]"), '').trim();
    final bool isCopy;
    (stem, isCopy) = _removeCopySuffix(stem);

    final tokens = _tokenize(stem);
    for (var i = 1; i < tokens.length; i++) {
      if (tokens[i - 1].folded == 'dil' && tokens[i].folded == 'bilgisi') {
        tokens[i - 1].skill = tokens[i].skill = .grammar;
      }
    }
    _pairNumbers(tokens);

    bool isFiller(int i) =>
        _fillers.contains(tokens[i].folded) &&
        (i > 0 && tokens[i - 1].skill != null ||
            i + 1 < tokens.length && tokens[i + 1].skill != null);

    final labelled = <String>[], numbers = <String>[], words = <String>[];
    final skills = <_Skill>{}, parts = <String>[], common = <int>[];
    for (final (i, token) in tokens.indexed) {
      if (token.skill != null) {
        skills.add(token.skill!);
        continue;
      }
      if (token.isPart) {
        if (token.isNumber) parts.add(token.number);
        continue;
      }
      if (isFiller(i)) continue;

      common.add(i);
      if (token.isNumber) {
        final label = token.partner;
        if (label == null) {
          numbers.add(token.number);
        } else {
          labelled.add('${_labels[label.folded]} ${token.number}');
        }
      } else if (token.partner == null) {
        words.add(token.folded);
      }
    }

    return _FileName._(
      identity: [
        (labelled..sort()).join(','),
        numbers.join(','),
        (words..sort()).join(','),
      ].join('|'),
      hasLabel: labelled.isNotEmpty,
      common: _joinTokens(stem, tokens, common),
      skills: skills.sortedBy<num>((skill) => skill.index),
      parts: parts,
      isCopy: isCopy,
      fileName: fileName,
    );
  }

  /// Finds the number of each label: "Unit 10", or "10. Ünite" in Turkish.
  static void _pairNumbers(List<_Token> tokens) {
    List<(_Token, _Token)> pairs({required bool labelFirst}) => [
      for (var i = 1; i < tokens.length; i++)
        if (tokens[i - 1].isNumber != tokens[i].isNumber &&
            tokens[i - 1].isNumber != labelFirst &&
            (tokens[i - 1].isLabel || tokens[i].isLabel))
          (tokens[i - 1], tokens[i]),
    ];

    final labelFirst = pairs(labelFirst: true);
    final numberFirst = pairs(labelFirst: false);
    for (final (a, b)
        in numberFirst.length > labelFirst.length
            ? numberFirst.followedBy(labelFirst)
            : labelFirst.followedBy(numberFirst)) {
      if (a.partner != null || b.partner != null) continue;
      a.partner = b;
      b.partner = a;
    }
  }

  /// Writes the tokens at [indices] with tidy spaces between them.
  static String _joinTokens(
    String stem,
    List<_Token> tokens,
    List<int> indices,
  ) {
    final buffer = StringBuffer();
    for (final (n, i) in indices.indexed) {
      final token = tokens[i];
      if (n > 0) {
        final previous = tokens[i - 1];
        final gap = indices[n - 1] == i - 1
            ? stem.substring(previous.end, token.start)
            : ' ';
        final bothNumbers = previous.isNumber && token.isNumber;
        buffer.write(switch (gap) {
          // e.g. "B1" or "10A"
          '' when token.partner == null && previous.partner == null => '',
          '' when token.text.length == 1 && !token.isNumber && !token.isLabel =>
            '',
          '.' || '-' when bothNumbers => gap,
          _ when gap.startsWith('.') => '. ',
          _ => ' ',
        });
      }
      buffer.write(_displayText(token));
    }
    return buffer.toString();
  }

  static String _displayText(_Token token) {
    if (token.isNumber || token.partner == null) return token.text;
    if (token.folded == 'u') return 'Unit';
    if (token.folded == 's') return 'Set';
    // The capital of "i" depends on the language
    if (token.text.startsWith('i')) return token.text;
    return token.text[0].toUpperCase() + token.text.substring(1);
  }
}
