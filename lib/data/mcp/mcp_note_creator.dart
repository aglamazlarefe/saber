import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:mutex/mutex.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/editor_exporter.dart';
import 'package:saber/data/editor/open_notes.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/import/note_writer.dart';
import 'package:saber/data/mcp/mcp_access.dart';
import 'package:saber/data/mcp/mcp_markdown.dart';
import 'package:saber/data/mcp/mcp_note_pages.dart';
import 'package:saber/data/mcp/mcp_proposals.dart';
import 'package:saber/data/mcp/mcp_protocol.dart';
import 'package:saber/data/mcp/mcp_security.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/i18n/strings.g.dart';

typedef McpCreatedNote = ({String path, int pageCount});

/// Writes new notes for the AI connection. It never touches existing notes.
class McpNoteCreator {
  new({this.renderCover, this.onCreated});

  static final log = Logger('McpNoteCreator');

  /// Draws the cover for the home screen, or gives null to go without.
  final Future<Uint8List?> Function(EditorCoreInfo coreInfo)? renderCover;

  /// Called with the path of each new note.
  final void Function(String path)? onCreated;

  final _lock = Mutex();

  /// When notes were created in the last hour.
  final _created = <DateTime>[];

  /// Creates a note, one at a time. Throws [McpToolError] if it is refused.
  Future<McpCreatedNote> create({
    required String title,
    required String folder,
    required String content,
    required String? source,
    required McpAccess Function() access,
    required bool Function() isAllowed,
  }) => _lock.protect(() async {
    _checkRate();
    final folderPath = _checkFolder(folder, access());
    final name = _checkTitle(title);
    final path = folderPath == '/' ? '/$name' : '$folderPath/$name';
    final pages = await _paginate(content, source);

    if (!isAllowed()) {
      throw const McpToolError('The user turned off creating notes.');
    }
    // The access may have changed in the meantime
    if (!access().allows(folderPath) || !access().allows(path)) {
      throw const McpToolError('Folder is not allowed.');
    }
    final newPath = await _write(path, pages);
    _created.add(DateTime.now());
    onCreated?.call(newPath);
    return (path: newPath, pageCount: pages.length);
  });

  void _checkRate() {
    final hourAgo = DateTime.now().subtract(const Duration(hours: 1));
    _created.removeWhere((time) => time.isBefore(hourAgo));
    if (_created.length >= McpLimits.maxNotesPerHour) {
      throw const McpToolError(
        'Too many new notes. At most ${McpLimits.maxNotesPerHour} can be '
        'created per hour. Try again later.',
      );
    }
  }

  static String _checkFolder(String raw, McpAccess access) {
    final error = checkTargetFolder(raw, access);
    if (error != null) throw McpToolError(error);
    final folder = McpAccess.normalisePath(raw)!;
    for (final segment in folder.split('/')) {
      if (segment.startsWith('.') ||
          utf8.encode(segment).length > McpLimits.maxNameBytes) {
        throw const McpToolError('Invalid folder path.');
      }
    }
    return folder;
  }

  static String _checkTitle(String raw) {
    final title = McpAccess.stripNoteExtension(
      McpMarkdown.clean(raw).replaceAll(RegExp(r'\s+'), ' ').trim(),
    ).trim();
    if (title.isEmpty) throw const McpToolError('"title" is required.');
    if (title.length > McpLimits.maxTitleChars ||
        utf8.encode(title).length > McpLimits.maxNameBytes) {
      throw const McpToolError(
        '"title" is too long. Use at most ${McpLimits.maxTitleChars} '
        'characters.',
      );
    }
    if (FileManager.validateFilename(title) != null ||
        title.startsWith('.') ||
        // would look like a part of another note
        RegExp(r'\.sbn2?(\.|$)').hasMatch(title)) {
      throw const McpToolError(
        '"title" can\'t be a reserved name, start or end with a dot, or '
        r'contain any of < > : " / \ | ? *',
      );
    }
    return title;
  }

  static Future<List<EditorPage>> _paginate(
    String content,
    String? source,
  ) async {
    if (content.length > McpLimits.maxNoteContentBytes ||
        utf8.encode(content).length > McpLimits.maxNoteContentBytes) {
      throw const McpToolError(
        '"content" is too long. Use at most '
        '${McpLimits.maxNoteContentBytes ~/ 1024} KB, or several notes.',
      );
    }
    final sections = McpMarkdown.parse(content);
    if (sections.isEmpty) throw const McpToolError('"content" is required.');
    if (source != null) {
      final text = McpMarkdown.clean(t.mcp.createdSource(note: source));
      sections.last.addAll([
        McpLine.blank,
        McpLine([McpSpan(text, italic: true)]),
      ]);
    }

    try {
      final pages = await McpPaginator(
        // what a new note uses
        lineHeight: stows.lastLineHeight.value,
        textScaler: deviceTextScaler(),
        maxPages: McpLimits.maxNotePages,
      ).paginate(sections);
      return [for (final lines in pages) createTypedPage(lines)];
    } on McpTooManyPages {
      throw const McpToolError(
        '"content" needs more than ${McpLimits.maxNotePages} pages. Shorten '
        'it, or use several notes.',
      );
    }
  }

  /// The text size of the device, but not smaller than normal. Text has to
  /// fit on the page with other settings too.
  @visibleForTesting
  static TextScaler deviceTextScaler() {
    final view = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
    if (view == null) return TextScaler.noScaling;
    final scaler = MediaQueryData.fromView(view).textScaler;
    return scaler.scale(28) > 28 ? scaler : TextScaler.noScaling;
  }

  Future<String> _write(String path, List<EditorPage> pages) async {
    path = await _unusedPath(path);
    // There is no note at this path, so this gives an empty one with the
    // paper that the user likes for new notes
    final coreInfo = await EditorCoreInfo.loadFromFilePath(path);
    try {
      coreInfo.pages.addAll(pages);
      final cover = await renderCover?.call(coreInfo);
      final (bson, assets) = coreInfo.saveToBinary(currentPageIndex: 0);
      return await writeNewNote(
        path,
        contents: bson,
        numAssets: assets.length,
        readAsset: assets.getBytes,
        preview: cover,
      );
    } catch (e, st) {
      log.warning('Failed to write a note: ${e.runtimeType}', null, st);
      throw const McpToolError('The note could not be saved.');
    } finally {
      coreInfo.dispose();
    }
  }

  /// [path], or a similar path if there is already a note, or a tab with a
  /// new note that hasn't been saved yet.
  static Future<String> _unusedPath(String path) async {
    var candidate = await FileManager.suffixFilePathToMakeItUnique(path);
    for (var i = 2; OpenNotes.instance.contains(candidate); i++) {
      candidate = await FileManager.suffixFilePathToMakeItUnique('$path ($i)');
    }
    return candidate;
  }
}

/// Draws the first page like the editor does when it saves a note.
Future<Uint8List?> renderNoteCover(EditorCoreInfo coreInfo) async {
  try {
    final page = coreInfo.pages.first;
    final height = page.previewHeight(lineHeight: coreInfo.lineHeight);
    final image = await EditorExporter.screenshotPage(
      coreInfo: coreInfo,
      pageIndex: 0,
      rasterizeAllStrokes: true,
      targetSize: Size(720, 720 * height / page.size.width),
      cropHeight: height,
      pixelRatio: 1,
    ).timeout(const Duration(seconds: 5));
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return png?.buffer.asUint8List();
  } catch (e) {
    // A note without a cover is fine
    McpNoteCreator.log.warning('Failed to draw a cover: ${e.runtimeType}');
    return null;
  }
}
