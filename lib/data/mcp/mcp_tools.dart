import 'dart:math';

import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/mcp/mcp_access.dart';
import 'package:saber/data/mcp/mcp_note_creator.dart';
import 'package:saber/data/mcp/mcp_note_text.dart';
import 'package:saber/data/mcp/mcp_page_image.dart';
import 'package:saber/data/mcp/mcp_proposals.dart';
import 'package:saber/data/mcp/mcp_protocol.dart';
import 'package:saber/data/mcp/mcp_security.dart';
import 'package:saber/pages/editor/editor.dart';

/// What the tools can use. Built by McpService, or by tests.
class McpToolContext {
  const new({
    required this.access,
    required this.listNotes,
    required this.listFolders,
    required this.text,
    required this.proposals,
    required this.canCreateNotes,
    required this.creator,
    required this.canViewPages,
    required this.pageRenderer,
  });

  /// Read on each call, so changes in the app apply at once.
  final McpAccess Function() access;

  /// Note paths (without extension) to modified times.
  final Future<Map<String, DateTime>> Function() listNotes;

  /// All folder paths, e.g. `/Physics`. Access is checked by the tools.
  final Future<List<String>> Function() listFolders;
  final McpNoteText text;
  final McpProposalStore proposals;

  /// Whether the user lets Claude add notes. Read on each call.
  final bool Function() canCreateNotes;
  final McpNoteCreator creator;

  /// Whether the user lets Claude see pictures of pages. Read on each call.
  final bool Function() canViewPages;
  final McpPageRenderer pageRenderer;
}

/// The tools offered to Claude. None of them changes an existing note:
/// proposals are only stored, and create_note only adds notes.
List<McpToolDef> buildMcpTools(McpToolContext context) => [
  McpToolDef(
    name: 'list_notes',
    description:
        'List notes the user allowed, sorted by path. Use folder to list one '
        'folder and its subfolders. Pass nextCursor back as cursor for more.',
    inputSchema: _schema({
      'folder': {
        'type': 'string',
        'description': 'Folder path such as /Physics. Omit for all notes.',
      },
      'limit': {'type': 'integer', 'minimum': 1, 'maximum': 200},
      'cursor': {'type': 'string', 'description': 'nextCursor from a reply.'},
    }),
    readOnly: true,
    handler: (args) => _listNotes(context, args),
  ),
  McpToolDef(
    name: 'list_folders',
    description: 'List the folders the user allowed, with their paths.',
    inputSchema: _schema({}),
    readOnly: true,
    handler: (args) => _listFolders(context),
  ),
  McpToolDef(
    name: 'search_notes',
    description:
        'Find notes whose name or text contains the query. Matching ignores '
        'case and Turkish dotted and dotless i. Text matches include a '
        'snippet and the page. If someNotesNotTextSearched is true, time ran '
        'out: search again to continue with the remaining notes.',
    inputSchema: _schema(
      {
        'query': {'type': 'string', 'minLength': 1, 'maxLength': 200},
        'limit': {'type': 'integer', 'minimum': 1, 'maximum': 50},
      },
      required: ['query'],
    ),
    readOnly: true,
    handler: (args) => _searchNotes(context, args),
  ),
  McpToolDef(
    name: 'read_note',
    description:
        'Read the text of a note, page by page. Covers typed text, text '
        'boxes and text in imported PDFs or Word files. Handwriting is NOT '
        'recognised: pagesWithOnlyHandwriting counts pages that have only '
        'handwriting, so an empty-looking note may not be empty. If the user '
        'allows it, view_page shows such pages; viewPageHint in the reply '
        'names the pages with little or no text.',
    inputSchema: _schema(
      {
        'path': {
          'type': 'string',
          'description': 'Note path from list_notes, e.g. /Physics/Week 3.',
        },
        'pages': {
          'type': 'string',
          'description':
              'Pages such as "1-5" or "2". At most 10 per call. '
              'Defaults to "1-5".',
        },
      },
      required: ['path'],
    ),
    readOnly: true,
    handler: (args) => _readNote(context, args),
  ),
  // Always listed, since clients ask for the list only once: the user can turn
  // it on while Claude is running, and Claude can say where.
  McpToolDef(
    name: 'view_page',
    description:
        'See one page of a note as an image, to read handwriting, drawings, '
        'diagrams, formulas and scanned pages. Use read_note first, and this '
        'only for pages where its text is missing or not enough. The user has '
        'to allow it in the app; until then it gives an error. Shows the '
        'saved note, so what the user wrote in the last few seconds may be '
        'missing. Opaque strips of tape hide answers that the user wants to '
        'remember by themselves: what is below is not shown, so don\'t guess '
        'or give it away unless asked.',
    inputSchema: _schema(
      {
        'path': {
          'type': 'string',
          'description': 'Note path from list_notes, e.g. /Physics/Week 3.',
        },
        'page': {
          'type': 'integer',
          'minimum': 1,
          'description': 'Page number as in read_note. The first page is 1.',
        },
      },
      required: ['path', 'page'],
    ),
    readOnly: true,
    handler: (args) => _viewPage(context, args),
  ),
  McpToolDef(
    name: 'propose_organization',
    description:
        'Suggest moving notes into folders. Nothing is moved: the user '
        'reviews the proposals in the app and applies the ones they accept.',
    inputSchema: _schema(
      {
        'proposals': {
          'type': 'array',
          'minItems': 1,
          'maxItems': 50,
          'items': {
            'type': 'object',
            'properties': {
              'note': {'type': 'string', 'description': 'Note path.'},
              'folder': {
                'type': 'string',
                'description': 'Target folder path, e.g. /Physics.',
              },
              'reason': {'type': 'string', 'maxLength': 300},
            },
            'required': ['note', 'folder', 'reason'],
            'additionalProperties': false,
          },
        },
      },
      required: ['proposals'],
    ),
    readOnly: false,
    handler: (args) => _propose(context, args),
  ),
  McpToolDef(
    name: 'create_note',
    description:
        'Create a NEW note with typed text, for example a summary or practice '
        'questions. It can\'t change, replace or delete existing notes; if the '
        'title is taken, a number is added to it. Ask the user if it is '
        'unclear which folder to use. Write in the language of the user. '
        'Limits: 200 KB of text, ${McpLimits.maxNotePages} pages (about 2000 '
        'characters each) and ${McpLimits.maxNotesPerHour} notes per hour.',
    inputSchema: _schema(
      {
        'title': {
          'type': 'string',
          'minLength': 1,
          'maxLength': McpLimits.maxTitleChars,
          'description':
              'Name of the note, without any of < > : " / \\ | ? * and '
              'without a dot at the start or end.',
        },
        'folder': {
          'type': 'string',
          'description':
              'Folder path from list_folders, e.g. /Physics. Defaults to the '
              'folder of source_note, or else the first allowed folder.',
        },
        'content': {
          'type': 'string',
          'minLength': 1,
          'description':
              'The text in simple Markdown: # ## ### headings, paragraphs, '
              '- bullet, 1. numbered and - [ ] check lists (indent by 2 to 4 '
              'spaces to nest), **bold**, *italic*. A line with only --- '
              'starts a new page, so don\'t use it as a separator. Every line '
              'break is kept. Tables become one list item per row. No HTML, '
              'images, formulas or clickable links: they show as plain text.',
        },
        'source_note': {
          'type': 'string',
          'description':
              'Path of the note this is based on. It is only named in a '
              'line at the end.',
        },
      },
      required: ['title', 'content'],
    ),
    readOnly: false,
    isEnabled: context.canCreateNotes,
    handler: (args) => _createNote(context, args),
  ),
  McpToolDef(
    name: 'list_proposals',
    description: 'List proposals and whether the user applied them.',
    inputSchema: _schema({
      'status': {
        'type': 'string',
        'enum': ['all', 'pending', 'applied', 'undone', 'missing', 'rejected'],
      },
    }),
    readOnly: true,
    handler: (args) => _listProposals(context, args),
  ),
];

Map<String, Object?> _schema(
  Map<String, Object?> properties, {
  List<String> required = const [],
}) => {
  'type': 'object',
  'properties': properties,
  if (required.isNotEmpty) 'required': required,
  'additionalProperties': false,
};

const _notFound = 'Note not found.';

/// The notes the connection may see, sorted by path.
Future<List<MapEntry<String, DateTime>>> _visibleNotes(
  McpToolContext context, {
  String? folder,
}) async {
  final access = context.access();
  if (access.isEmpty) return const [];
  final notes = await context.listNotes();
  return [
    for (final entry in notes.entries)
      if (access.allows(entry.key) &&
          (folder == null || McpAccess.isWithin(entry.key, folder)))
        entry,
  ]..sort((a, b) => a.key.compareTo(b.key));
}

/// The path of a visible note, or null. Hidden, trashed and missing notes
/// all give null, so they can't be told apart.
Future<MapEntry<String, DateTime>?> _visibleNote(
  McpToolContext context,
  String raw,
) async {
  final normalised = McpAccess.normalisePath(raw);
  if (normalised == null) return null;
  final path = McpAccess.stripNoteExtension(normalised);
  final access = context.access();
  if (!access.allows(path)) return null;
  final modified = (await context.listNotes())[path];
  return modified == null ? null : MapEntry(path, modified);
}

Map<String, Object?> _noteJson(String path, DateTime modified) => {
  'path': path,
  'name': _nameOf(path),
  'folder': McpAccess.folderOf(path),
  'modified': modified.toUtc().toIso8601String(),
};

String _nameOf(String path) => path.substring(path.lastIndexOf('/') + 1);

String? _optionalString(Map<String, Object?> args, String key) {
  final value = args[key];
  if (value == null) return null;
  if (value is! String) throw McpToolError('"$key" must be a string.');
  return value;
}

int _limit(Map<String, Object?> args, {int fallback = 50, int max = 200}) {
  final value = args['limit'];
  if (value == null) return fallback;
  if (value is! num || value < 1) {
    throw const McpToolError('"limit" must be a positive integer.');
  }
  return min(value.toInt(), max);
}

Future<Object?> _listNotes(
  McpToolContext context,
  Map<String, Object?> args,
) async {
  final limit = _limit(args);
  final cursor = _optionalString(args, 'cursor');
  final folderArg = _optionalString(args, 'folder');
  String? folder;
  if (folderArg != null) {
    folder = McpAccess.normalisePath(folderArg);
    if (folder == '/') folder = null;
    // A folder that is hidden or missing gives the same empty answer.
    if (folder == null
        ? McpAccess.normalisePath(folderArg) == null
        : !context.access().allows(folder)) {
      return {'notes': <Object>[]};
    }
  }

  var entries = await _visibleNotes(context, folder: folder);
  if (cursor != null) {
    entries = [
      for (final entry in entries)
        if (entry.key.compareTo(cursor) > 0) entry,
    ];
  }
  final page = entries.take(limit).toList();
  return {
    'notes': [for (final entry in page) _noteJson(entry.key, entry.value)],
    if (entries.length > limit) 'nextCursor': page.last.key,
  };
}

Future<Object?> _listFolders(McpToolContext context) async {
  final access = context.access();
  if (access.isEmpty) return {'folders': <Object>[]};
  final folders = [
    for (final folder in await context.listFolders())
      if (access.allows(folder)) folder,
  ]..sort();
  return {
    'folders': [
      for (final folder in folders) {'path': folder, 'name': _nameOf(folder)},
    ],
  };
}

Future<Object?> _searchNotes(
  McpToolContext context,
  Map<String, Object?> args,
) async {
  final query = (_optionalString(args, 'query') ?? '').trim();
  if (query.isEmpty) throw const McpToolError('"query" is required.');
  if (query.length > 200) throw const McpToolError('"query" is too long.');
  final limit = _limit(args, fallback: 20, max: 50);
  final needle = NoteIndex.fold(query);

  final results = <Map<String, Object?>>[];
  final time = Stopwatch()..start();
  var textScanned = 0;
  var moreNotSearched = false;
  for (final entry in await _visibleNotes(context)) {
    if (results.length >= limit) break;
    final noteJson = _noteJson(entry.key, entry.value);

    if (NoteIndex.fold(_nameOf(entry.key)).contains(needle)) {
      results.add({...noteJson, 'matchIn': 'name'});
      continue;
    }
    if (time.elapsed >= McpLimits.maxSearchTime) {
      moreNotSearched = true;
      continue;
    }
    textScanned++;

    final pages = await _pagesOf(context, entry.key);
    if (pages == null) continue;
    for (var i = 0; i < pages.length; i++) {
      final index = NoteIndex.fold(pages[i].text).indexOf(needle);
      if (index < 0) continue;
      results.add({
        ...noteJson,
        'matchIn': 'text',
        'page': i + 1,
        'snippet': _snippet(pages[i].text, index, needle.length),
      });
      break;
    }
  }
  return {
    'results': results,
    'notesTextSearched': textScanned,
    if (moreNotSearched) 'someNotesNotTextSearched': true,
  };
}

/// The pages of a note, or null if it can't be read.
Future<List<McpPage>?> _pagesOf(McpToolContext context, String path) async {
  try {
    return await context.text.read(path);
  } on McpNoteUnreadable {
    return null;
  }
}

/// Text around a match. [index] is a position in the folded text, which is
/// the same as in the original unless folding changed its length.
String _snippet(String text, int index, int length) {
  final folded = NoteIndex.fold(text);
  final source = folded.length == text.length ? text : folded;
  final start = max(0, index - 40);
  final end = min(source.length, index + length + 80);
  final window = source.substring(start, end).replaceAll(RegExp(r'\s+'), ' ');
  return '${start > 0 ? '…' : ''}$window${end < source.length ? '…' : ''}';
}

/// Parses "2", or "2-4" (at most 10 pages).
(int, int) _pageRange(String spec) {
  final match = RegExp(r'^\s*(\d{1,6})\s*(?:-\s*(\d{1,6}))?\s*$')
      .firstMatch(spec);
  if (match == null) {
    throw const McpToolError('"pages" must look like "2" or "2-4".');
  }
  final from = int.parse(match.group(1)!);
  var to = int.parse(match.group(2) ?? match.group(1)!);
  if (from < 1 || to < from) {
    throw const McpToolError('"pages" must start at 1 or more.');
  }
  to = min(to, from + 9);
  return (from, to);
}

Future<Object?> _readNote(
  McpToolContext context,
  Map<String, Object?> args,
) async {
  final rawPath = _optionalString(args, 'path');
  if (rawPath == null) throw const McpToolError('"path" is required.');
  final range = _pageRange(_optionalString(args, 'pages') ?? '1-5');

  final note = await _visibleNote(context, rawPath);
  if (note == null) throw const McpToolError(_notFound);
  final pages = await _pagesOf(context, note.key);
  if (pages == null) throw const McpToolError('This note could not be read.');

  var budget = McpLimits.maxTextCharsPerCall;
  var truncated = false;
  final returned = <Map<String, Object?>>[];
  for (var number = range.$1; number <= range.$2; number++) {
    if (number > pages.length) break;
    final page = pages[number - 1];
    var text = page.text;
    if (text.length > McpLimits.maxTextCharsPerPage) {
      text = text.substring(0, McpLimits.maxTextCharsPerPage);
      truncated = true;
    }
    if (text.length > budget) {
      text = text.substring(0, budget);
      truncated = true;
    }
    budget -= text.length;
    returned.add({
      'page': number,
      'kind': switch (page.kind) {
        McpPageKind.text => 'text',
        McpPageKind.handwriting => 'handwriting_only',
        McpPageKind.noText => 'no_text',
      },
      'text': text,
    });
  }

  final littleText = [
    if (context.canViewPages())
      for (var number = range.$1; number <= range.$2; number++)
        if (number <= pages.length &&
            pages[number - 1].text.length < _littleTextChars)
          number,
  ];
  final legacy =
      await McpNoteText.existingExtension(note.key) == Editor.extensionOldJson;
  return {
    ..._noteJson(note.key, note.value),
    'pageCount': pages.length,
    'pages': returned,
    'pagesWithOnlyHandwriting': pages
        .where((page) => page.kind == McpPageKind.handwriting)
        .length,
    'pagesWithoutText': pages
        .where((page) => page.kind == McpPageKind.noText)
        .length,
    if (truncated) 'truncated': true,
    if (littleText.isNotEmpty)
      'viewPageHint':
          'Little or no text on page ${littleText.join(', ')}. '
          'Use view_page to see handwriting, drawings or scans there.',
    if (legacy)
      'note':
          'This is an old .sbn note. Its text can\'t be read yet.'
          '${context.canViewPages() ? ' view_page can show its pages.' : ''}',
  };
}

/// Pages with less text are likely to have more to see, e.g. a scan with only
/// a page number as text.
const _littleTextChars = 80;

const _viewPagesOff = McpToolError(
  'The user has not allowed Claude to see pages as images. They can turn it '
  'on in the notes app, in the settings of the AI connection: "Claude may see '
  'pages as images" (Turkish: "Claude sayfaları görüntü olarak görebilsin"). '
  'It works right after that, without reconnecting.',
);

Future<Object?> _viewPage(
  McpToolContext context,
  Map<String, Object?> args,
) async {
  if (!context.canViewPages()) throw _viewPagesOff;
  final rawPath = _optionalString(args, 'path');
  if (rawPath == null) throw const McpToolError('"path" is required.');
  final number = args['page'];
  if (number is! num || number < 1 || number != number.truncate()) {
    throw const McpToolError('"page" must be a page number, 1 or more.');
  }

  final note = await _visibleNote(context, rawPath);
  if (note == null) throw const McpToolError(_notFound);
  final image = await context.pageRenderer.render(note.key, number.toInt());

  // The settings may have changed while this waited for other pages
  if (!context.canViewPages()) throw _viewPagesOff;
  if (!context.access().allows(note.key)) throw const McpToolError(_notFound);
  return McpImageResult(
    bytes: image.bytes,
    mimeType: image.mimeType,
    text: [
      'Page ${number.toInt()} of ${image.pageCount} of ${note.key}, as last '
          'saved.',
      if (image.hasTape)
        'The user covered parts of this page with tape to hide answers. They '
            'are covered in the image too.',
      if (image.incomplete)
        'An image or PDF on this page could not be loaded and is missing.',
    ].join(' '),
  );
}

String _cleanReason(String raw) {
  final cleaned = raw
      .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return cleaned.length > 300 ? cleaned.substring(0, 300) : cleaned;
}

Future<Object?> _propose(
  McpToolContext context,
  Map<String, Object?> args,
) async {
  final items = args['proposals'];
  if (items is! List || items.isEmpty || items.length > 50) {
    throw const McpToolError('"proposals" must hold 1 to 50 items.');
  }

  final access = context.access();
  final existing = await context.proposals.all();
  final pendingNotes = {
    for (final p in existing)
      if (p.status == McpProposalStatus.pending) p.notePath,
  };
  final accepted = <Map<String, Object?>>[];
  final rejected = <Map<String, Object?>>[];
  final toAdd = <McpProposal>[];

  for (final item in items) {
    final map = item is Map ? item : const <Object?, Object?>{};
    final noteRaw = map['note'] is String ? map['note'] as String : '';
    final folderRaw = map['folder'] is String ? map['folder'] as String : '';
    final reasonRaw = map['reason'] is String ? map['reason'] as String : '';
    Map<String, Object?> reject(String reason) => {
      'note': noteRaw.length > 200 ? noteRaw.substring(0, 200) : noteRaw,
      'reason': reason,
    };

    final note = await _visibleNote(context, noteRaw);
    if (note == null) {
      rejected.add(reject(_notFound));
      continue;
    }
    final folderError = checkTargetFolder(folderRaw, access);
    if (folderError != null) {
      rejected.add(reject(folderError));
      continue;
    }
    final folder = McpAccess.normalisePath(folderRaw)!;
    if (folder == McpAccess.folderOf(note.key)) {
      rejected.add(reject('The note is already in this folder.'));
      continue;
    }
    final reason = _cleanReason(reasonRaw);
    if (reason.isEmpty) {
      rejected.add(reject('A reason is required.'));
      continue;
    }
    if (!pendingNotes.add(note.key)) {
      rejected.add(reject('A pending proposal already exists for this note.'));
      continue;
    }

    final proposal = McpProposal(
      id: McpSecurity.newToken().substring(0, 12),
      notePath: note.key,
      folder: folder,
      reason: reason,
      created: DateTime.now(),
    );
    toAdd.add(proposal);
    accepted.add({'id': proposal.id, 'note': note.key, 'folder': folder});
  }

  if (toAdd.isNotEmpty) {
    await context.proposals.mutate((stored) async {
      stored.addAll(toAdd);
    });
  }
  return {
    'accepted': accepted,
    'rejected': rejected,
    'note': 'Nothing has been moved. The user decides in the app.',
  };
}

Future<Object?> _listProposals(
  McpToolContext context,
  Map<String, Object?> args,
) async {
  final status = _optionalString(args, 'status') ?? 'all';
  final access = context.access();
  final proposals = [
    for (final proposal in await context.proposals.all())
      if (access.allows(proposal.notePath) &&
          (status == 'all' || proposal.status.name == status))
        proposal,
  ];
  return {
    'proposals': [
      for (final proposal in proposals)
        {
          'id': proposal.id,
          'note': proposal.notePath,
          'folder': proposal.folder,
          'reason': proposal.reason,
          'status': proposal.status.name,
          'created': proposal.created.toUtc().toIso8601String(),
        },
    ],
  };
}

Future<Object?> _createNote(
  McpToolContext context,
  Map<String, Object?> args,
) async {
  if (!context.canCreateNotes()) {
    throw const McpToolError('The user turned off creating notes.');
  }
  final access = context.access();
  if (access.isEmpty) {
    throw const McpToolError('The user has not allowed any folder yet.');
  }

  final sourceArg = _optionalString(args, 'source_note');
  String? source;
  if (sourceArg != null && sourceArg.trim().isNotEmpty) {
    source = (await _visibleNote(context, sourceArg))?.key;
    if (source == null) throw const McpToolError('Source note not found.');
  }

  final folderArg = _optionalString(args, 'folder');
  final String folder;
  if (folderArg != null && folderArg.trim().isNotEmpty) {
    folder = folderArg.trim();
  } else if (source != null) {
    folder = McpAccess.folderOf(source);
  } else {
    folder = access.folders.firstOrNull ?? '/';
  }

  final created = await context.creator.create(
    title: _optionalString(args, 'title') ?? '',
    folder: folder,
    content: _optionalString(args, 'content') ?? '',
    source: source,
    // The settings may change while this waits for another note
    access: context.access,
    isAllowed: context.canCreateNotes,
  );
  return {
    'path': created.path,
    'name': _nameOf(created.path),
    'folder': McpAccess.folderOf(created.path),
    'pageCount': created.pageCount,
  };
}
