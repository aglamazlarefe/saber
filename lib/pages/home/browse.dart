import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:saber/components/home/no_files.dart';
import 'package:saber/components/home/notes_view.dart';
import 'package:saber/components/home/path_components.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/routes.dart';
import 'package:saber/i18n/strings.g.dart';

class BrowsePage extends StatefulHookWidget {
  const new({super.key, String? path}) : initialPath = path;

  final String? initialPath;

  @visibleForTesting
  static DirectoryChildren? overrideChildren;

  @override
  State<BrowsePage> createState() => _BrowsePageState();
}

class _BrowsePageState extends State<BrowsePage> {
  DirectoryChildren? children;

  String? path;

  @override
  void initState() {
    path = widget.initialPath;

    findChildrenOfPath();
    fileWriteSubscription = FileManager.fileWriteStream.stream.listen(
      fileWriteListener,
    );

    super.initState();
  }

  @override
  void didUpdateWidget(BrowsePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // e.g. "All notes" was chosen while inside a folder
    if (widget.initialPath == oldWidget.initialPath) return;
    if (widget.initialPath == path) return;
    path = widget.initialPath;
    findChildrenOfPath();
  }

  @override
  void dispose() {
    fileWriteSubscription?.cancel();
    super.dispose();
  }

  StreamSubscription? fileWriteSubscription;
  void fileWriteListener(FileOperation event) {
    if (!event.filePath.startsWith(path ?? '/')) return;
    findChildrenOfPath(fromFileListener: true);
  }

  Future findChildrenOfPath({bool fromFileListener = false}) async {
    if (!mounted) return;

    if (fromFileListener) {
      // don't refresh if we're not on the home page
      final location = GoRouterState.of(context).uri.toString();
      if (!location.startsWith(RoutePaths.prefixOfHome)) return;
    }

    children =
        BrowsePage.overrideChildren ??
        await FileManager.getChildrenOfDirectory(
          path ?? '/',
          sortMetric: stows.browseSortMetric.value,
        );

    if (mounted) setState(() {});
  }

  void onDirectoryTap(String folder) {
    if (folder == '..') {
      path = p.dirname(path ?? '/');
      if (path == '/') path = null;
    } else {
      path = p.join(path ?? '/', folder);
    }
    context.go(HomeRoutes.browseFilePath(path ?? '/'));
    findChildrenOfPath();
  }

  void onPathComponentTap(String? newPath) {
    if (newPath == null || newPath.isEmpty || newPath == '/') {
      newPath = null;
    }
    path = newPath;
    context.go(HomeRoutes.browseFilePath(path ?? '/'));
    findChildrenOfPath();
  }

  @override
  Widget build(BuildContext context) {
    useOnListenableChange(stows.browseSortMetric, findChildrenOfPath);

    final isAtRoot = path?.isEmpty ?? true;
    return NotesView(
      menuItem: .allNotes,
      title: isAtRoot ? t.home.library.allNotes : p.basename(path!),
      folder: isAtRoot ? null : path,
      header: isAtRoot
          ? null
          : PathComponents(path, onPathComponentTap: onPathComponentTap),
      folders: children?.directories ?? const [],
      files: children == null
          ? null
          : [for (final filePath in children!.files) "${path ?? ""}/$filePath"],
      emptyChild: const NoFiles(),
      onBack: isAtRoot ? null : () => onDirectoryTap('..'),
      onFolderTap: onDirectoryTap,
      onFoldersChanged: findChildrenOfPath,
    );
  }
}
