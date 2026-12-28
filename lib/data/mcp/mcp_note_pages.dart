import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show FocusNode;
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/mcp/mcp_markdown.dart';
import 'package:sbn/quill_styles.dart';

/// The text needs more pages than allowed.
class McpTooManyPages implements Exception {
  const new();
}

/// Divides text into pages of typed text.
///
/// A page of typed text doesn't flow into the next one, and what doesn't fit
/// is drawn over the page below. So the text is measured in the same styles
/// and widths as in the editor.
class McpPaginator {
  new({
    required this.lineHeight,
    this.pageSize = EditorPage.defaultSize,
    this.textScaler = TextScaler.noScaling,
    required this.maxPages,
  });

  final int lineHeight;
  final Size pageSize;

  /// The editor follows the text size of the device.
  final TextScaler textScaler;
  final int maxPages;

  late final _styles = SaberQuillStyles.get(
    invert: false,
    secondary: const Color(0xFF000000),
    lineHeight: lineHeight,
  );

  // The padding of the Quill editor in InnerCanvas
  late final double _width = pageSize.width - lineHeight;

  /// One line is left empty, so that small edits or another text size
  /// don't push text off the page, and the page number stays readable.
  late final double _height = pageSize.height - lineHeight * (1.2 + 0.5 + 1);

  final _pages = <List<McpLine>>[];
  var _page = <McpLine>[];
  var _heights = <double>[];

  double get _used => _heights.fold(0, (sum, height) => sum + height);

  /// Lays out [sections], each starting on a new page.
  Future<List<List<McpLine>>> paginate(List<List<McpLine>> sections) async {
    _pages.clear();
    for (final section in sections) {
      for (final line in section) {
        await _add(line);
      }
      await _endPage(keepHeadings: true);
    }
    return _pages;
  }

  Future<void> _add(McpLine line) async {
    if (line.isBlank && _page.isEmpty) return;

    while (true) {
      final painter = _layout(line);
      final int split;
      try {
        final height = painter.height;
        final room = _height - _used;
        if (height <= room) {
          _page.add(line);
          _heights.add(height);
          return;
        }
        if (line.isBlank) {
          await _endPage();
          return;
        }
        // List items stay together if they can
        split = line.kind == McpLineKind.text || height > _height
            ? _splitOffset(painter, room)
            : 0;
        if (split == 0 && _page.isEmpty) {
          // Not even one line fits, and an empty page won't help
          _page.add(line);
          _heights.add(height);
          return;
        }
      } finally {
        painter.dispose();
      }

      if (split > 0) {
        final (head, tail) = line.split(split);
        _page.add(head);
        _heights.add(_height - _used);
        line = tail;
      }
      await _endPage();
    }
  }

  /// Finishes the page. Headings at its end move to the next one, unless
  /// [keepHeadings] is set.
  Future<void> _endPage({bool keepHeadings = false}) async {
    while (_page.isNotEmpty && _page.last.isBlank) {
      _page.removeLast();
      _heights.removeLast();
    }
    if (_page.isEmpty) return;

    var end = _page.length;
    if (!keepHeadings) {
      while (end > 0 && _page[end - 1].isHeading) end--;
      if (end == 0) end = _page.length;
    }
    final next = _page.sublist(end);
    final nextHeights = _heights.sublist(end);
    _page.length = end;
    while (_page.last.isBlank) _page.removeLast();
    if (_pages.length >= maxPages) throw const McpTooManyPages();
    _pages.add(_page);
    _page = next;
    _heights = nextHeights;
    // Measuring can take a while, so let the app draw in between
    await Future<void>.delayed(Duration.zero);
  }

  /// Where to split the text so that the first part is at most [room] high,
  /// or 0 if nothing fits.
  static int _splitOffset(TextPainter painter, double room) {
    var bottom = 0.0;
    var fits = false;
    for (final line in painter.computeLineMetrics()) {
      if (bottom + line.height > room) {
        if (!fits) return 0;
        final position = painter.getPositionForOffset(
          Offset(0, bottom + line.height / 2),
        );
        return painter.getLineBoundary(position).start;
      }
      bottom += line.height;
      fits = true;
    }
    return 0;
  }

  /// Like TextLine and TextBlockUtils in flutter_quill.
  TextPainter _layout(McpLine line) {
    final paragraph = _styles.paragraph!.style;
    final style = switch (line.kind) {
      McpLineKind.text => paragraph,
      McpLineKind.heading1 => _styles.h1!.style,
      McpLineKind.heading2 => _styles.h2!.style,
      McpLineKind.heading3 => _styles.h3!.style,
      _ => paragraph.merge(_styles.lists!.style),
    };
    final indent = line.indent + (line.isListItem ? 2 : 0);
    return TextPainter(
      text: TextSpan(
        style: style,
        children: [
          for (final span in line.spans)
            TextSpan(
              text: span.text,
              style: TextStyle(
                fontWeight: span.bold ? FontWeight.bold : null,
                fontStyle: span.italic ? FontStyle.italic : null,
              ),
            ),
        ],
      ),
      strutStyle: StrutStyle.fromTextStyle(style),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout(maxWidth: _width - paragraph.fontSize! * indent);
  }
}

/// A page with [lines] as typed text that can be edited.
EditorPage createTypedPage(List<McpLine> lines) {
  final delta = Delta();
  void insert(String text, Map<String, Object?> attributes) =>
      delta.insert(text, attributes.isEmpty ? null : attributes);

  for (final line in lines) {
    for (final span in line.spans) {
      if (span.text.isEmpty) continue;
      insert(span.text, {
        if (span.bold) 'bold': true,
        if (span.italic) 'italic': true,
      });
    }
    insert('\n', {
      ...switch (line.kind) {
        McpLineKind.text => const {},
        McpLineKind.heading1 => const {'header': 1},
        McpLineKind.heading2 => const {'header': 2},
        McpLineKind.heading3 => const {'header': 3},
        McpLineKind.bullet => const {'list': 'bullet'},
        McpLineKind.unchecked => const {'list': 'unchecked'},
        McpLineKind.checked => const {'list': 'checked'},
      },
      if (line.indent > 0) 'indent': line.indent,
    });
  }
  return EditorPage(
    quill: QuillStruct(
      controller: QuillController(
        document: Document.fromDelta(delta),
        selection: const TextSelection.collapsed(offset: 0),
      ),
      focusNode: FocusNode(debugLabel: 'Quill Focus Node'),
    ),
  );
}
