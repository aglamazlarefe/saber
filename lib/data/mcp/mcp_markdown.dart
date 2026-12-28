import 'dart:convert';
import 'dart:math';

enum McpLineKind {
  text,
  heading1,
  heading2,
  heading3,
  bullet,
  unchecked,
  checked,
}

/// A piece of text with one style.
class McpSpan {
  const new(this.text, {this.bold = false, this.italic = false});

  final String text;
  final bool bold;
  final bool italic;
}

/// One line of a note, before it is wrapped to the width of the page.
class McpLine {
  const new(this.spans, {this.kind = McpLineKind.text, this.indent = 0});

  static const blank = McpLine([]);

  final List<McpSpan> spans;
  final McpLineKind kind;
  final int indent;

  String get text => spans.map((span) => span.text).join();
  bool get isBlank => kind == McpLineKind.text && text.trim().isEmpty;
  bool get isHeading => switch (kind) {
    McpLineKind.heading1 ||
    McpLineKind.heading2 ||
    McpLineKind.heading3 => true,
    _ => false,
  };
  bool get isListItem => switch (kind) {
    McpLineKind.bullet || McpLineKind.unchecked || McpLineKind.checked => true,
    _ => false,
  };

  /// Splits the text at [offset]. The second part of a list item has no
  /// bullet, but starts where the text of the first part does.
  (McpLine, McpLine) split(int offset) {
    final head = <McpSpan>[];
    final tail = <McpSpan>[];
    var start = 0;
    for (final span in spans) {
      final cut = (offset - start).clamp(0, span.text.length);
      McpSpan part(String text) =>
          McpSpan(text, bold: span.bold, italic: span.italic);
      if (cut > 0) head.add(part(span.text.substring(0, cut)));
      if (cut < span.text.length) tail.add(part(span.text.substring(cut)));
      start += span.text.length;
    }
    return (
      McpLine(head, kind: kind, indent: indent),
      isListItem
          ? McpLine(tail, indent: indent + 2)
          : McpLine(tail, kind: kind, indent: indent),
    );
  }
}

/// Reads the small part of Markdown that `create_note` supports.
///
/// Everything else, such as HTML, stays as the text it is. Links and images
/// become plain text, and nothing is ever loaded.
/// All steps take linear time, as the input can be anything.
abstract final class McpMarkdown {
  static const _maxListLevel = 3;

  static final _controls = RegExp(
    // control characters, embedded objects, and marks that reorder text
    '[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F-\u009F'
    '\u200E\u200F\u202A-\u202E\u2066-\u2069\uFEFF\uFFFC]',
  );
  static final _lineBreak = RegExp('\r\n|[\r\u2028\u2029]');
  static final _notQuote = RegExp(r'[^>\s]');
  static final _heading = RegExp(r'^(#{1,6})\s+(\S.*)$');
  static final _bullet = RegExp(r'^[-*+•]\s+(\S.*)$');
  static final _checkbox = RegExp(r'^\[([ xX])\]\s+(\S.*)$');
  static final _number = RegExp(r'^(\d{1,9})([.)])\s+(\S.*)$');
  static final _tableDivider = RegExp(r'^:?-+:?$');

  /// Replaces or removes characters that can't be shown or saved.
  static String clean(String text) => utf8
      // half of a surrogate pair can't be laid out
      .decode(utf8.encode(text), allowMalformed: true)
      .replaceAll(_lineBreak, '\n')
      .replaceAll(_controls, '');

  /// The lines of [source], in a new section after each page break.
  static List<List<McpLine>> parse(String source) {
    final lines = clean(source).split('\n');
    final sections = <List<McpLine>>[[]];
    final lists = _ListLevels();
    var inCode = false;

    void add(McpLine line) {
      final section = sections.last;
      if (line.isBlank) {
        if (section.isEmpty || section.last.isBlank) return;
        if (section.last.isHeading) return;
      } else if (line.isHeading &&
          section.isNotEmpty &&
          !section.last.isBlank &&
          !section.last.isHeading) {
        section.add(McpLine.blank);
      }
      section.add(line);
    }

    for (var i = 0; i < lines.length; i++) {
      final raw = lines[i].replaceAll('\t', '    ').trimRight();
      var line = raw.trimLeft();
      if (line.startsWith('```')) {
        inCode = !inCode;
        continue;
      }
      if (inCode) {
        add(McpLine([McpSpan(raw)]));
        continue;
      }
      if (line.isEmpty) {
        add(McpLine.blank);
        continue;
      }
      final column = raw.length - line.length;

      if (_isPageBreak(line)) {
        lists.reset();
        if (sections.last.isNotEmpty) sections.add([]);
        continue;
      }

      if (line.contains('|') && i + 1 < lines.length) {
        final divider = _tableCells(lines[i + 1]);
        if (lines[i + 1].contains('|') &&
            divider.every(_tableDivider.hasMatch)) {
          lists.reset();
          final headers = _tableCells(line).map(parseInline).toList();
          i += 2;
          for (; i < lines.length && lines[i].contains('|'); i++) {
            final row = _tableRow(headers, _tableCells(lines[i]));
            if (row.spans.isNotEmpty) add(row);
          }
          i--;
          continue;
        }
      }

      if (line.startsWith('>')) {
        final start = line.indexOf(_notQuote);
        line = start == -1 ? '' : line.substring(start);
      }
      if (line.isEmpty) {
        add(McpLine.blank);
        continue;
      }

      if (_heading.firstMatch(line) case final match?) {
        lists.reset();
        final text = match[2]!.replaceFirst(RegExp(r'\s#+$'), '');
        add(
          McpLine(
            parseInline(text),
            kind: switch (match[1]!.length) {
              1 => McpLineKind.heading1,
              2 => McpLineKind.heading2,
              _ => McpLineKind.heading3,
            },
          ),
        );
      } else if (_bullet.firstMatch(line) case final match?) {
        final level = lists.enter(column, 2);
        final checkbox = _checkbox.firstMatch(match[1]!);
        add(
          McpLine(
            parseInline(checkbox?[2] ?? match[1]!),
            kind: checkbox == null
                ? McpLineKind.bullet
                : checkbox[1] == ' '
                ? McpLineKind.unchecked
                : McpLineKind.checked,
            indent: level,
          ),
        );
      } else if (_number.firstMatch(line) case final match?) {
        // Numbers are written as text. The numbers of a real list would
        // start again at 1 on every page.
        final level = lists.enter(column, 0);
        final number = lists.nextNumber(int.parse(match[1]!));
        add(
          McpLine([
            McpSpan('$number${match[2]} '),
            ...parseInline(match[3]!),
          ], indent: level == 0 ? 0 : level + 1),
        );
      } else {
        // An indented line belongs to the list item above it
        if (column < 2) lists.reset();
        add(McpLine(parseInline(line), indent: lists.textIndent));
      }
    }

    for (final section in sections) {
      while (section.isNotEmpty && section.last.isBlank) section.removeLast();
    }
    return [
      for (final section in sections)
        if (section.isNotEmpty) section,
    ];
  }

  static bool _isPageBreak(String line) =>
      line.length >= 3 &&
      const ['-', '*', '_'].any((c) => line == c * line.length);

  static List<String> _tableCells(String line) {
    line = line.trim();
    if (line.startsWith('|')) line = line.substring(1);
    if (line.endsWith('|') && !line.endsWith(r'\|')) {
      line = line.substring(0, line.length - 1);
    }
    return [
      for (final cell in line.split(RegExp(r'(?<!\\)\|')))
        cell.trim().replaceAll(r'\|', '|'),
    ];
  }

  /// A table row as a list item, such as "**Ankara** – Population: 5.8".
  static McpLine _tableRow(List<List<McpSpan>> headers, List<String> cells) {
    final spans = <McpSpan>[];
    for (final (i, cell) in cells.indexed) {
      if (cell.isEmpty) continue;
      if (spans.isNotEmpty)
        spans.add(McpSpan(spans.length == 1 ? ' – ' : '; '));
      if (i == 0) {
        spans.add(McpSpan(_plain(parseInline(cell)), bold: true));
        continue;
      }
      final header = i < headers.length ? _plain(headers[i]) : '';
      if (header.isNotEmpty) spans.add(McpSpan('$header: '));
      spans.addAll(parseInline(cell));
    }
    return McpLine(spans, kind: McpLineKind.bullet);
  }

  static String _plain(List<McpSpan> spans) =>
      spans.map((span) => span.text).join();

  static final _inlineToken = RegExp(
    r'\\([\\`*_{}\[\]()#+\-.!|~>])' // 1: escaped character
    r'|`([^`]{1,500})`' // 2: code
    r'|!?\[([^\[\]]{0,500})\]\(([^()\s]{1,2000})\)' // 3, 4: link or image
    r'|(\*+|_+)', // 5: bold and italic
  );
  static final _wordCharacter = RegExp(r'[\p{L}\p{N}_]', unicode: true);

  /// Reads bold and italic text. Marks without a partner stay as they are.
  static List<McpSpan> parseInline(String text) {
    final tokens = _inlineToken.allMatches(text).toList();

    /// Whether a run of marks can start and end a style.
    (bool, bool) sides(Match token) {
      final before = token.start == 0 ? ' ' : text[token.start - 1];
      final after = token.end == text.length ? ' ' : text[token.end];
      var canOpen = after.trim().isNotEmpty;
      var canClose = before.trim().isNotEmpty;
      if (token[5]!.startsWith('_')) {
        canOpen = canOpen && !_wordCharacter.hasMatch(before);
        canClose = canClose && !_wordCharacter.hasMatch(after);
      }
      return (canOpen, canClose);
    }

    List<String> stylesOf(String marks) => switch (marks.length) {
      1 => [marks],
      2 => [marks],
      3 => [marks.substring(0, 2), marks.substring(0, 1)],
      _ => const [],
    };

    // The last place where each style can end, so that every style that is
    // started also ends.
    final lastEnd = <String, int>{};
    for (final token in tokens) {
      final marks = token[5];
      if (marks == null || !sides(token).$2) continue;
      for (final style in stylesOf(marks)) lastEnd[style] = token.start;
    }

    final spans = <McpSpan>[];
    final active = <String>{};
    final buffer = StringBuffer();
    void flush() {
      if (buffer.isEmpty) return;
      spans.add(
        McpSpan(
          buffer.toString(),
          bold: active.any((style) => style.length == 2),
          italic: active.any((style) => style.length == 1),
        ),
      );
      buffer.clear();
    }

    var end = 0;
    for (final token in tokens) {
      buffer.write(text.substring(end, token.start));
      end = token.end;
      if (token[1] case final escaped?) {
        buffer.write(escaped);
      } else if (token[2] case final code?) {
        buffer.write(code);
      } else if (token[4] case final url?) {
        final label = token[3]!.trim();
        buffer.write(label.isEmpty || label == url ? url : '$label ($url)');
      } else {
        final marks = token[5]!;
        final styles = stylesOf(marks);
        if (styles.isEmpty) buffer.write(marks);
        final (canOpen, canClose) = sides(token);
        for (final style in styles) {
          if (canClose && active.contains(style)) {
            flush();
            active.remove(style);
          } else if (canOpen &&
              !active.contains(style) &&
              (lastEnd[style] ?? -1) > token.start) {
            flush();
            active.add(style);
          } else {
            buffer.write(style);
          }
        }
      }
    }
    buffer.write(text.substring(end));
    flush();
    return spans;
  }
}

/// Tracks how deeply lists are nested, from the columns their items start at.
class _ListLevels {
  final _columns = <int>[];

  /// The last number at each level.
  final _numbers = <int?>[];

  /// The number as it was written for the first item at each level.
  final _firstNumbers = <int?>[];

  /// Where text that belongs to the last item starts.
  var textIndent = 0;

  void reset() {
    _columns.clear();
    _numbers.clear();
    _firstNumbers.clear();
    textIndent = 0;
  }

  /// Starts an item at [column], and returns its level.
  int enter(int column, int textOffset) {
    // Items may be off by one column
    while (_columns.length > 1 && column < _columns.last - 1) {
      _columns.removeLast();
      _numbers.removeLast();
      _firstNumbers.removeLast();
    }
    if (_columns.isEmpty || column > _columns.last + 1) {
      _columns.add(column);
      _numbers.add(null);
      _firstNumbers.add(null);
    }
    final level = min(_columns.length - 1, McpMarkdown._maxListLevel);
    textIndent = textOffset == 0
        ? (level == 0 ? 0 : level + 1)
        : level + textOffset;
    return level;
  }

  /// Markdown allows "1." for every item, which means 1, 2, 3...
  int nextNumber(int written) {
    final last = _numbers.last;
    final first = _firstNumbers.last ??= written;
    return _numbers.last = last != null && written == first
        ? last + 1
        : written;
  }
}
