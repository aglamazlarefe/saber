import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/editor/open_notes.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';

/// Opens notes in tabs. Only the active note is loaded into an [Editor];
/// switching saves it completely before the next note is loaded.
///
/// There is one host at a time. Opening a note while a host is already
/// shown switches that host to the note and removes the new host.
class EditorTabsHost extends StatefulWidget {
  /// Opens [path] in a tab, or a new note if [path] is `null`.
  const new({super.key, this.path, this.pdfPath, this.pageIndex});

  final String? path;

  /// A PDF to import into the note at [path].
  final String? pdfPath;

  /// The page of [path] to show, instead of the last viewed one.
  final int? pageIndex;

  @override
  State<EditorTabsHost> createState() => _EditorTabsHostState();
}

class _EditorTabsHostState extends State<EditorTabsHost> {
  static final _log = Logger('EditorTabsHost');

  /// The host that is currently shown, if any.
  static _EditorTabsHostState? _current;

  final _notes = OpenNotes.instance;

  /// Recreated for every loaded note, so that a stale editor is never used.
  var _editorKey = GlobalKey<EditorState>();

  /// The tab of the note in the editor, or `null` while none is loaded.
  /// Its path follows renames, since it is the object kept in [OpenNotes].
  OpenNote? _loadedNote;
  String? get _loadedPath => _loadedNote?.path;

  var _loadedIsNew = false;
  var _promptName = false;
  String? _pdfPath;
  Matrix4? _initialViewport;
  int? _pageIndex;

  /// All tab actions run one after another, so switching quickly can't mix notes.
  Future<void> _queue = Future.value();

  @override
  void initState() {
    super.initState();
    final existing = _current;
    if (existing != null &&
        existing.mounted &&
        ModalRoute.of(existing.context)?.isActive == true) {
      // another tab host is shown: use it and remove this one
      existing._enqueue(
        () => existing._open(widget.path, widget.pdfPath, widget.pageIndex),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _popThisRoute();
      });
      return;
    }

    _current = this;
    // a new note that was just closed may not be on disk yet
    _enqueue(EditorState.waitForFinalSaves);
    _enqueue(() => _pruneMissing());
    _enqueue(() => _open(widget.path, widget.pdfPath, widget.pageIndex));
  }

  @override
  void dispose() {
    if (_current == this) _current = null;
    super.dispose();
  }

  void _enqueue(Future<void> Function() task) {
    _queue = _queue.then((_) => task()).catchError((Object e, StackTrace st) {
      _log.severe('Tab action failed: $e', e, st);
    });
  }

  /// Pops this host's route, if it is the route on top.
  void _popThisRoute() {
    if (ModalRoute.of(context)?.isCurrent == true &&
        Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  /// Opens [path] (or a new note) and shows it.
  Future<void> _open(String? path, [String? pdfPath, int? pageIndex]) async {
    if (path == null) {
      final newPath = await FileManager.newFilePath('/');
      await _activate(newPath, isNew: true, promptName: true);
      return;
    }
    // A missing file from a route is a new note, unless it is already a tab.
    final isNew =
        pdfPath != null ||
        (!_notes.contains(path) && !EditorState.noteFileExists(path));
    await _activate(path, isNew: isNew, pdfPath: pdfPath, pageIndex: pageIndex);
  }

  /// Shows the note at [path] in the editor.
  Future<void> _activate(
    String path, {
    bool isNew = false,
    bool promptName = false,
    String? pdfPath,
    int? pageIndex,
  }) async {
    if (!mounted) return;
    if (path == _loadedPath && pdfPath == null) {
      _notes.activate(path);
      if (pageIndex != null) {
        unawaited(_editorKey.currentState?.jumpToPage(pageIndex));
      }
      return;
    }

    if (!await _leaveLoaded()) return;
    if (!mounted) return;

    if (!isNew && !EditorState.noteFileExists(path)) {
      _notes.close(path);
      _showMessage(t.editor.tabs.noteNotFound);
      final next = _notes.activePath;
      if (next == null) {
        _goHome();
      } else {
        await _activate(next);
      }
      return;
    }

    final note = _notes.open(path);
    _notes.activate(path);
    if (!mounted) return;
    setState(() {
      _loadedNote = note;
      _loadedIsNew = isNew;
      _promptName = promptName;
      _pdfPath = pdfPath;
      _initialViewport = note.viewport;
      _pageIndex = pageIndex;
      _editorKey = GlobalKey<EditorState>();
    });
  }

  /// Saves the loaded note. Returns false if it couldn't be saved, in which
  /// case it stays loaded.
  Future<bool> _leaveLoaded() async {
    final editor = _editorKey.currentState;
    if (_loadedNote == null || editor == null) {
      _loadedNote = null;
      return true;
    }

    if (!await editor.flushForSwitch()) {
      _showMessage(t.editor.tabs.saveFailed);
      return false;
    }

    final current = _loadedPath;
    if (current != null && !EditorState.noteFileExists(current)) {
      // gone, and nothing was unsaved: close it without writing it again
      _notes.close(current);
      // an untitled note that was never written has nothing to keep
      if (editor.hasBeenWritten) _showMessage(t.editor.tabs.noteNotFound);
    }
    _loadedNote = null;
    return true;
  }

  /// Closes the tab at [path], saving it first if it is loaded.
  Future<void> _close(String path) async {
    if (path == _loadedPath && !await _leaveLoaded()) return;
    if (!mounted) return;

    _notes.close(path);
    final next = _notes.activePath;
    if (next == null) {
      _goHome();
    } else if (_loadedNote == null) {
      await _activate(next);
    }
  }

  void _goHome() {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route != null && route.isCurrent && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.go('/');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// Removes tabs of notes that were moved or deleted from the home screen.
  Future<void> _pruneMissing() async {
    for (final note in List.of(_notes.notes)) {
      if (note.path == _loadedPath) continue;
      if (!EditorState.noteFileExists(note.path)) {
        _notes.close(note.path);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loadedNote == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Editor(
      key: _editorKey,
      path: _loadedPath,
      isNew: _loadedIsNew,
      promptName: _promptName,
      pdfPath: _pdfPath,
      initialViewport: _initialViewport,
      jumpToPageIndex: _pageIndex,
      tabListener: _TabOfEditor(_loadedNote!),
      tabBar: PreferredSize(
        preferredSize: const Size.fromHeight(_tabBarHeight),
        // the app bar doesn't limit the height of its bottom widget
        child: SizedBox(
          height: _tabBarHeight,
          child: EditorTabStrip(
            onSelect: (path) => _enqueue(() => _activate(path)),
            onClose: (path) => _enqueue(() => _close(path)),
            onNew: () => _enqueue(() => _open(null)),
          ),
        ),
      ),
    );
  }

  static const _tabBarHeight = 40.0;
}

/// Ties an editor to its own tab. An editor is disposed after the next note
/// has become the loaded one, so it must never ask the host for its path.
class _TabOfEditor implements EditorTabListener {
  new(this.note);

  final OpenNote note;

  @override
  String get currentPath => note.path;

  @override
  void onNotePathChanged(String oldPath, String newPath) =>
      OpenNotes.instance.rename(oldPath, newPath);

  @override
  void onNoteLeft(String path, Matrix4 viewport) => note.viewport = viewport;
}

/// The row of open note tabs shown under the app bar of the editor.
class EditorTabStrip extends StatelessWidget {
  const new({
    super.key,
    required this.onSelect,
    required this.onClose,
    required this.onNew,
  });

  final void Function(String path) onSelect;
  final void Function(String path) onClose;
  final void Function() onNew;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final notes = OpenNotes.instance;

    return ListenableBuilder(
      listenable: notes,
      builder: (context, _) {
        final activePath = notes.activePath;
        return Row(
          children: [
            Expanded(
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final note in notes.notes)
                    _Tab(
                      title: note.title,
                      selected: note.path == activePath,
                      selectedColor: colorScheme.surface,
                      onTap: () => onSelect(note.path),
                      onClose: () => onClose(note.path),
                    ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.add),
              tooltip: t.editor.tabs.newNote,
              onPressed: onNew,
            ),
          ],
        );
      },
    );
  }
}

class _Tab extends StatelessWidget {
  const new({
    required this.title,
    required this.selected,
    required this.selectedColor,
    required this.onTap,
    required this.onClose,
  });

  final String title;
  final bool selected;
  final Color selectedColor;
  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? selectedColor : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 96, maxWidth: 220),
          child: Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Row(
              mainAxisSize: .min,
              children: [
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: selected ? FontWeight.w600 : null,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: t.editor.tabs.closeTab,
                  onPressed: onClose,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
