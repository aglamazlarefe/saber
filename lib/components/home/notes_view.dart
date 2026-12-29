import 'package:collapsible/collapsible.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/home/delete_folder_button.dart';
import 'package:saber/components/home/delete_note_button.dart';
import 'package:saber/components/home/export_note_button.dart';
import 'package:saber/components/home/home_layout_button.dart';
import 'package:saber/components/home/home_side_menu.dart';
import 'package:saber/components/home/move_note_button.dart';
import 'package:saber/components/home/new_item_target.dart';
import 'package:saber/components/home/note_search_results.dart';
import 'package:saber/components/home/preview_card.dart';
import 'package:saber/components/home/refresh_when_visible.dart';
import 'package:saber/components/home/rename_folder_button.dart';
import 'package:saber/components/home/rename_note_button.dart';
import 'package:saber/components/home/shelf_cards.dart';
import 'package:saber/components/home/sort_button.dart';
import 'package:saber/components/home/syncing_button.dart';
import 'package:saber/components/navbar/responsive_navbar.dart';
import 'package:saber/data/extensions/change_notifier_extensions.dart';
import 'package:saber/data/file_manager/favourites.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/search/note_text_search.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';
import 'package:saber/pages/import/merge_notes_dialog.dart';

enum _NoteAction { rename, move, exportPdf, exportSba, favourite, delete }

enum _ViewAction { select, sort, settings }

/// A shelf or list of folders and notes, with search and selection.
class NotesView extends StatefulWidget {
  const new({
    super.key,
    required this.menuItem,
    required this.title,
    required this.files,
    this.folders = const [],
    this.folder,
    this.header,
    this.emptyChild,
    this.canCreate = true,
    this.canSort = true,
    this.onBack,
    this.onFolderTap,
    this.onFoldersChanged,
  });

  final HomeMenuItem menuItem;
  final String title;

  /// Note paths without extensions, or null while loading.
  final List<String>? files;

  /// The names of the folders in [folder].
  final List<String> folders;

  /// The folder being shown, or null for the root folder.
  final String? folder;

  final Widget? header;
  final Widget? emptyChild;
  final bool canCreate;
  final bool canSort;

  /// Goes to the parent folder, if not at the root.
  final VoidCallback? onBack;
  final ValueChanged<String>? onFolderTap;
  final VoidCallback? onFoldersChanged;

  @override
  State<NotesView> createState() => _NotesViewState();
}

class _NotesViewState extends State<NotesView> with RefreshWhenVisible {
  final selectedFiles = ValueNotifier<List<String>>([]);
  final searchController = TextEditingController();
  var selecting = false;
  var searching = false;

  late final changes = Listenable.merge([
    selectedFiles,
    NoteIndex.notes,
    NoteIndex.previews,
    stows.homeLayout,
    stows.favouriteNotes,
    stows.browseSortMetric,
  ]);

  @override
  void initState() {
    super.initState();
    changes.addListener(_onChange);
    NoteIndex.watch();
  }

  @override
  void didUpdateWidget(NotesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.folder == widget.folder) return;
    selecting = false;
    searching = false;
    searchController.clear();
    selectedFiles.value = [];
  }

  @override
  void dispose() {
    changes.removeListener(_onChange);
    searchController.dispose();
    selectedFiles.dispose();
    super.dispose();
  }

  void _onChange() => refreshWhenVisible(_setState);

  void _setState() {
    if (mounted) setState(() {});
  }

  bool get isSelecting => selecting || selectedFiles.value.isNotEmpty;

  void toggleSelection(String filePath, bool selected) {
    if (selected) {
      selectedFiles.value.add(filePath);
    } else {
      selectedFiles.value.remove(filePath);
    }
    selectedFiles.notifyListenersPlease();
  }

  void unselectNotes() {
    selecting = false;
    selectedFiles.value = [];
    _setState();
  }

  void stopSearching() => setState(() {
    searching = false;
    searchController.clear();
  });

  /// The notes to show: [NotesView.files], or the search results.
  List<String>? get shownFiles {
    final query = searchController.text.trim();
    if (!searching || query.isEmpty) return widget.files;

    final index = NoteIndex.notes.value ?? const <String, DateTime>{};
    final results = NoteIndex.search(index.keys, query);
    int byName(String a, String b) =>
        NoteIndex.fold(NoteIndex.nameOf(a))
            .compareTo(NoteIndex.fold(NoteIndex.nameOf(b)));
    results.sort(switch (stows.browseSortMetric.value) {
      .nameAToZ => byName,
      .nameZToA => (a, b) => byName(b, a),
      .lastModifiedNewToOld => (a, b) => index[b]!.compareTo(index[a]!),
      .lastModifiedOldToNew => (a, b) => index[a]!.compareTo(index[b]!),
    });
    return results;
  }

  String formatDate(DateTime date) {
    final localizations = MaterialLocalizations.of(context);
    return date.year == DateTime.now().year
        ? localizations.formatShortMonthDay(date)
        : localizations.formatCompactDate(date);
  }

  DateTime? modifiedOf(String notePath) {
    final indexed = NoteIndex.notes.value?[notePath];
    if (indexed != null) return indexed;
    for (final extension in [Editor.extension, Editor.extensionOldJson]) {
      final file = FileManager.getFile('$notePath$extension');
      if (file.existsSync()) return file.lastModifiedSync();
    }
    return null;
  }

  Widget noteMenu(String notePath) => PopupMenuButton<_NoteAction>(
    tooltip: t.home.library.noteOptions,
    padding: .zero,
    icon: const Icon(Icons.more_vert, size: 20),
    onSelected: (action) async {
      // This widget may be gone by the time an action finishes
      final context = this.context;
      switch (action) {
        case .rename:
          await showRenameNoteDialog(
            context,
            existingPath: notePath,
            unselectNotes: unselectNotes,
          );
        case .move:
          await showMoveNoteDialog(
            context,
            filesToMove: [notePath],
            unselectNotes: unselectNotes,
          );
        case .exportPdf || .exportSba:
          await exportNotes(context, [
            notePath,
          ], exportPdf: action == .exportPdf);
        case .favourite:
          Favourites.toggle(notePath);
        case .delete:
          await showDeleteNoteDialog(
            context,
            filesToDelete: [notePath],
            unselectNotes: unselectNotes,
          );
      }
    },
    itemBuilder: (context) => [
      for (final (action, icon, label) in [
        (_NoteAction.rename, Icons.edit_square, t.home.renameNote.rename),
        (_NoteAction.move, Icons.drive_file_move, t.home.moveNote.move),
        (_NoteAction.exportPdf, Icons.share, t.home.library.exportPdf),
        (_NoteAction.exportSba, Icons.share, t.home.library.exportSba),
        (
          _NoteAction.favourite,
          Favourites.contains(notePath) ? Icons.star : Icons.star_outline,
          Favourites.contains(notePath)
              ? t.home.library.removeFavourite
              : t.home.library.addFavourite,
        ),
        (_NoteAction.delete, Icons.delete, t.home.deleteNoteDialog.delete),
      ])
        PopupMenuItem(
          value: action,
          child: ListTile(leading: Icon(icon), title: Text(label)),
        ),
    ],
  );

  String folderPath(String name) => '${widget.folder ?? ''}/$name';

  Widget folderMenu(String name) => PopupMenuButton<bool>(
    tooltip: t.home.library.folderOptions,
    padding: .zero,
    icon: const Icon(Icons.more_vert, size: 20),
    onSelected: (delete) async {
      if (delete) {
        await showDeleteFolderDialog(
          context,
          folderName: name,
          isFolderEmpty: (name) async {
            final children = await FileManager.getChildrenOfDirectory(
              folderPath(name),
            );
            return children?.isEmpty ?? true;
          },
          deleteFolder: (name) async {
            await TrashManager.trashDirectory(folderPath(name));
            widget.onFoldersChanged?.call();
          },
        );
      } else {
        await showRenameFolderDialog(
          context,
          folderName: name,
          doesFolderExist: (name) => widget.folders.contains(name),
          renameFolder: (newName) async {
            await FileManager.renameDirectory(folderPath(name), newName);
            widget.onFoldersChanged?.call();
          },
        );
      }
    },
    itemBuilder: (context) => [
      PopupMenuItem(
        value: false,
        child: ListTile(
          leading: const Icon(Icons.edit_square),
          title: Text(t.home.renameFolder.rename),
        ),
      ),
      PopupMenuItem(
        value: true,
        child: ListTile(
          leading: const Icon(Icons.delete),
          title: Text(t.home.deleteFolder.delete),
        ),
      ),
    ],
  );

  /// The notes anywhere inside the folder called [name], in name order.
  List<String> notesInFolder(String name) {
    final prefix = '${folderPath(name)}/';
    return [
      for (final path in NoteIndex.notes.value?.keys ?? const <String>[])
        if (path.startsWith(prefix)) path,
    ]..sort();
  }

  Widget noteCard(String notePath, ShelfMetrics? metrics) {
    final name = NoteIndex.nameOf(notePath);
    final modified = modifiedOf(notePath);
    final date = modified == null ? null : formatDate(modified);
    final favourite = Favourites.contains(notePath);
    final star = Icon(
      Icons.star,
      size: 20,
      color: Colors.amber,
      semanticLabel: t.home.library.favourites,
    );
    final menu = isSelecting ? null : noteMenu(notePath);

    return PreviewCard(
      filePath: notePath,
      toggleSelection: toggleSelection,
      selected: selectedFiles.value.contains(notePath),
      isAnythingSelected: isSelecting,
      layout: (context, thumbnail) {
        final cover = !favourite
            ? thumbnail
            : Stack(
                fit: .expand,
                children: [
                  thumbnail,
                  PositionedDirectional(top: 4, end: 4, child: star),
                ],
              );
        if (metrics != null) {
          return ShelfCell(
            metrics: metrics,
            cover: cover,
            title: name,
            date: date,
            menu: menu,
          );
        }
        return Padding(
          padding: const .symmetric(horizontal: 16, vertical: 6),
          child: Row(
            spacing: 16,
            children: [
              SizedBox(
                width: 48,
                height: 64,
                child: ClipRRect(
                  borderRadius: const .all(.circular(6)),
                  child: cover,
                ),
              ),
              Expanded(
                child: Column(
                  mainAxisSize: .min,
                  crossAxisAlignment: .start,
                  children: [
                    Text(name, maxLines: 2, overflow: .ellipsis),
                    if (date != null)
                      Text(date, style: TextTheme.of(context).bodySmall),
                  ],
                ),
              ),
              ?menu,
            ],
          ),
        );
      },
    );
  }

  Widget folderCard(String name, ShelfMetrics? metrics) {
    final notes = notesInFolder(name);
    DateTime? newest;
    for (final path in notes) {
      final modified = NoteIndex.notes.value![path]!;
      if (newest == null || modified.isAfter(newest)) newest = modified;
    }
    final date = newest == null ? null : formatDate(newest);
    void open() {
      unselectNotes();
      widget.onFolderTap?.call(name);
    }

    if (metrics == null) {
      return ListTile(
        leading: const Icon(Icons.folder, size: 40),
        title: Text(name),
        subtitle: date == null ? null : Text(date),
        trailing: folderMenu(name),
        onTap: open,
      );
    }
    return InkWell(
      onTap: open,
      child: ShelfCell(
        metrics: metrics,
        cover: FolderCover(
          notePaths: notes.take(4).toList(),
          previewRevision: NoteIndex.previews.value,
        ),
        title: name,
        date: date,
        menu: folderMenu(name),
      ),
    );
  }

  /// The "+" and back cards.
  List<Widget> leadingCards(ShelfMetrics? metrics) {
    if (searching) return const [];

    Widget content(IconData icon, String label) => metrics == null
        ? ListTile(leading: Icon(icon, size: 40), title: Text(label))
        : ShelfCell(
            metrics: metrics,
            cover: PlainCover(icon: icon),
            title: label,
          );

    return [
      if (widget.canCreate)
        NewItemTarget(
          folder: widget.folder,
          onFolderCreated: () => widget.onFoldersChanged?.call(),
          child: content(Icons.add, t.home.create.newNote),
        ),
      if (widget.onBack != null)
        InkWell(
          onTap: () {
            unselectNotes();
            widget.onBack!();
          },
          child: content(Icons.arrow_back, t.home.backFolder),
        ),
    ];
  }

  Widget buildContent(List<String> files, List<String> folders) {
    Widget sliver(ShelfMetrics? metrics) {
      final leading = leadingCards(metrics);
      final count = leading.length + folders.length + files.length;
      Widget itemBuilder(BuildContext context, int i) {
        if (i < leading.length) return leading[i];
        i -= leading.length;
        if (i < folders.length) return folderCard(folders[i], metrics);
        return noteCard(files[i - folders.length], metrics);
      }

      if (metrics == null) {
        return SliverList.builder(itemCount: count, itemBuilder: itemBuilder);
      }
      return SliverPadding(
        padding: const .symmetric(horizontal: 16),
        sliver: SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: metrics.columns,
            mainAxisExtent: metrics.cellHeight,
            mainAxisSpacing: 16,
          ),
          itemCount: count,
          itemBuilder: itemBuilder,
        ),
      );
    }

    if (stows.homeLayout.value == .list) return sliver(null);
    return SliverLayoutBuilder(
      builder: (context, constraints) =>
          sliver(ShelfMetrics(context, constraints.crossAxisExtent - 32)),
    );
  }

  List<Widget> buildActions() {
    if (searching) {
      return [
        IconButton(
          tooltip: t.common.cancel,
          icon: const Icon(Icons.close),
          onPressed: stopSearching,
        ),
      ];
    }
    if (isSelecting) {
      return [
        IconButton(
          tooltip: t.common.cancel,
          icon: const Icon(Icons.close),
          onPressed: unselectNotes,
        ),
      ];
    }
    return [
      const HomeLayoutButton(),
      IconButton(
        tooltip: t.home.library.search,
        icon: const Icon(Icons.search),
        onPressed: () => setState(() => searching = true),
      ),
      const SyncingButton(),
      PopupMenuButton<_ViewAction>(
        tooltip: t.home.library.more,
        icon: const Icon(Icons.more_horiz),
        onSelected: (action) {
          switch (action) {
            case .select:
              setState(() => selecting = true);
            case .sort:
              showSortDialog(context);
            case .settings:
              goToHomeMenuItem(context, widget.menuItem, .settings);
          }
        },
        itemBuilder: (context) => [
          for (final (action, icon, label) in [
            (
              _ViewAction.select,
              Icons.check_box_outlined,
              t.home.library.selectNotes,
            ),
            if (widget.canSort)
              (_ViewAction.sort, Icons.swap_vert, t.home.sort.sortBy),
            (_ViewAction.settings, Icons.settings, t.home.tabs.settings),
          ])
            PopupMenuItem(
              value: action,
              child: ListTile(leading: Icon(icon), title: Text(label)),
            ),
        ],
      ),
    ];
  }

  List<Widget>? buildSelectionButtons() {
    final selected = selectedFiles.value;
    if (selected.isEmpty) return null;
    return [
      Collapsible(
        axis: .vertical,
        collapsed: selected.length != 1,
        child: RenameNoteButton(
          existingPath: selected.first,
          unselectNotes: unselectNotes,
        ),
      ),
      Collapsible(
        axis: .vertical,
        collapsed: selected.length < 2,
        child: MergeNotesButton(
          notePaths: selected,
          unselectNotes: unselectNotes,
        ),
      ),
      MoveNoteButton(filesToMove: selected, unselectNotes: unselectNotes),
      DeleteNoteButton(filesToDelete: selected, unselectNotes: unselectNotes),
      ExportNoteButton(selectedFiles: selected),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = TextTheme.of(context);
    final files = shownFiles;
    final folders = searching ? const <String>[] : widget.folders;
    final searchingInside =
        searching && NoteTextSearch.isSearchable(searchController.text);

    return PopScope(
      canPop: !searching && !isSelecting,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (searching) stopSearching();
        unselectNotes();
      },
      child: Scaffold(
        drawer: ResponsiveNavbar.isLargeScreen
            ? null
            : Drawer(
                width: HomeSideMenu.width,
                child: Builder(
                  builder: (context) => HomeSideMenu(
                    selected: widget.menuItem,
                    showDestinations: false,
                    onSelected: (item) {
                      Scaffold.of(context).closeDrawer();
                      goToHomeMenuItem(context, widget.menuItem, item);
                    },
                  ),
                ),
              ),
        body: CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              scrolledUnderElevation: 1,
              title: searching
                  ? TextField(
                      controller: searchController,
                      autofocus: true,
                      textInputAction: .search,
                      decoration: InputDecoration(
                        hintText: t.noteSearch.hint,
                        border: InputBorder.none,
                      ),
                      onChanged: (_) => setState(() {}),
                    )
                  : isSelecting
                  ? Text(
                      t.home.library.nSelected(n: selectedFiles.value.length),
                    )
                  : null,
              actions: buildActions(),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const .fromLTRB(24, 0, 24, 8),
                child: Text(widget.title, style: textTheme.headlineMedium),
              ),
            ),
            if (widget.header != null && !searching)
              SliverToBoxAdapter(child: widget.header),
            if (files != null) ...[
              SliverPadding(
                padding: const .only(top: 8),
                sliver: buildContent(files, folders),
              ),
              if (searchingInside)
                NoteSearchResults(
                  query: searchController.text.trim(),
                  hasNameMatches: files.isNotEmpty,
                )
              else if (files.isEmpty && folders.isEmpty)
                SliverToBoxAdapter(
                  child: searching
                      ? Padding(
                          padding: const .all(24),
                          child: Center(
                            child: Text(
                              searchController.text.trim().isEmpty
                                  ? ''
                                  : t.home.library.noResults,
                            ),
                          ),
                        )
                      : widget.emptyChild,
                ),
            ],
            const SliverSafeArea(
              top: false,
              sliver: SliverToBoxAdapter(child: SizedBox(height: 16)),
            ),
          ],
        ),
        persistentFooterButtons: buildSelectionButtons(),
      ),
    );
  }
}
