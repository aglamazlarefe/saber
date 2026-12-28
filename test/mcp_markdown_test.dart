import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/mcp/mcp_markdown.dart';

/// A short form of a line, e.g. `bullet1 <b>Bold</b> text`.
String _show(McpLine line) {
  final text = line.spans.map((span) {
    var text = span.text;
    if (span.italic) text = '<i>$text</i>';
    if (span.bold) text = '<b>$text</b>';
    return text;
  }).join();
  final kind = line.kind == McpLineKind.text ? '' : line.kind.name;
  final indent = line.indent == 0 ? '' : '${line.indent}';
  return '$kind$indent $text'.trim();
}

List<String> _parse(String source) {
  final sections = McpMarkdown.parse(source);
  return [
    for (final (i, section) in sections.indexed) ...[
      if (i > 0) '=== page ===',
      ...section.map(_show),
    ],
  ];
}

String _inline(String text) => _show(McpLine(McpMarkdown.parseInline(text)));

void main() {
  test('headings, paragraphs and page breaks', () {
    expect(
      _parse(
        '# Başlık #\n\nBir satır\nİkinci satır\n\n\n\nYeni\n## Alt\n'
        '---\n\n#### Dört\n#hashtag\n---\n',
      ),
      [
        'heading1 Başlık',
        'Bir satır',
        'İkinci satır',
        '',
        'Yeni',
        '',
        'heading2 Alt',
        '=== page ===',
        'heading3 Dört',
        '#hashtag',
      ],
    );
  });

  test('nested lists and check lists', () {
    expect(
      _parse(
        '- one\n  - two\n    * three\n- four\n- [ ] open\n- [x] done\n'
        '1. first\n   - inside\n2. second\n   more\nend',
      ),
      [
        'bullet one',
        'bullet1 two',
        'bullet2 three',
        'bullet four',
        'unchecked open',
        'checked done',
        '1. first',
        'bullet1 inside',
        '2. second',
        'more',
        'end',
      ],
    );
  });

  test('numbers count up if they are all written as 1', () {
    expect(_parse('1. a\n1. b\n   1) x\n   1) y\n1. c\n\ntext\n5. d\n6. e'), [
      '1. a',
      '2. b',
      '2 1) x',
      '2 2) y',
      '3. c',
      '',
      'text',
      '5. d',
      '6. e',
    ]);
  });

  test('bold and italic', () {
    expect(
      _inline('a **b** *c* ***d*** __e__ _f_'),
      'a <b>b</b> <i>c</i> <b><i>d</i></b> <b>e</b> <i>f</i>',
    );
    expect(_inline('**a *b* c**'), '<b>a </b><b><i>b</i></b><b> c</b>');
    // not marks
    expect(_inline('2 * 3 * 4 ** 5'), '2 * 3 * 4 ** 5');
    expect(_inline('snake_case_name'), 'snake_case_name');
    expect(_inline('**open and *open'), '**open and *open');
    expect(_inline(r'\*plain\* `a*b*c`'), '*plain* a*b*c');
  });

  test('tables become list items', () {
    expect(
      _parse(
        '| Şehir | Nüfus | Not |\n|---|:-:|---|\n| Ankara | 5,8 | *a* |'
        '\n| İzmir | 4,4 | |\nson',
      ),
      [
        'bullet <b>Ankara</b> – Nüfus: 5,8; Not: <i>a</i>',
        'bullet <b>İzmir</b> – Nüfus: 4,4',
        'son',
      ],
    );
    expect(_parse('a | b\nc | d'), ['a | b', 'c | d']);
  });

  test('HTML, images and links stay plain text', () {
    expect(_parse('<img src="http://x.y/a.png" onerror="x">'), [
      '<img src="http://x.y/a.png" onerror="x">',
    ]);
    expect(_inline('![pic](file:///etc/passwd)'), 'pic (file:///etc/passwd)');
    expect(_inline('see [site](https://a.b) ok'), 'see site (https://a.b) ok');
    expect(_inline('[https://a.b](https://a.b)'), 'https://a.b');
  });

  test('code blocks are kept as they are', () {
    expect(_parse('```dart\n**x**\n---\n```\n*y*'), [
      '**x**',
      '---',
      '<i>y</i>',
    ]);
  });

  test('odd characters are removed', () {
    expect(
      McpMarkdown.clean('a\u0000b\u202Ec\uFFFCd\r\ne\u2028f\uD800g 😀'),
      'abcd\ne\nf\uFFFDg 😀',
    );
  });

  test('odd input takes linear time', () {
    const size = 200 * 1024;
    for (final part in [
      '*a ', '**a', '*', '_a', '[', '[a](', '`', '` a', '|', '| -', '- ', //
      '> ', ' ', '# ', '\\', '***a** *',
    ]) {
      final time = Stopwatch()..start();
      McpMarkdown.parse(part * (size ~/ part.length));
      McpMarkdown.parse('$part\n' * (size ~/ (part.length + 1)));
      expect(time.elapsed, lessThan(const Duration(seconds: 3)), reason: part);
    }
  });

  test('a split line keeps its styles', () {
    final line = McpLine(
      McpMarkdown.parseInline('aa **bb** cc'),
      kind: McpLineKind.bullet,
      indent: 1,
    );
    final (head, tail) = line.split(4);
    expect(_show(head), 'bullet1 aa <b>b</b>');
    expect(_show(tail), '3 <b>b</b> cc');
  });
}
