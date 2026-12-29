import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:saber/components/home/notes_view.dart';
import 'package:saber/components/home/refresh_when_visible.dart';
import 'package:saber/data/file_manager/favourites.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/i18n/strings.g.dart';

class const FavouritesPage({super.key}) extends StatefulWidget {
  @override
  State<FavouritesPage> createState() => _FavouritesPageState();
}

class _FavouritesPageState extends State<FavouritesPage>
    with RefreshWhenVisible {
  late final changes = Listenable.merge([
    stows.favouriteNotes,
    stows.browseSortMetric,
  ]);
  StreamSubscription? fileWriteSubscription;

  @override
  void initState() {
    super.initState();
    changes.addListener(_onChange);
    fileWriteSubscription = FileManager.fileWriteStream.stream.listen((event) {
      if (FileManager.assetFileRegex.hasMatch(event.filePath)) return;
      _onChange();
    });
  }

  @override
  void dispose() {
    changes.removeListener(_onChange);
    fileWriteSubscription?.cancel();
    super.dispose();
  }

  void _onChange() => refreshWhenVisible(_setState);

  void _setState() {
    if (mounted) setState(() {});
  }

  List<String> get files {
    int byName(String a, String b) =>
        NoteIndex.fold(NoteIndex.nameOf(a))
            .compareTo(NoteIndex.fold(NoteIndex.nameOf(b)));
    DateTime modified(String path) => FileManager.lastModified('$path.sbn2');
    return Favourites.existing()..sort(switch (stows.browseSortMetric.value) {
      .nameAToZ => byName,
      .nameZToA => (a, b) => byName(b, a),
      .lastModifiedNewToOld => (a, b) => modified(b).compareTo(modified(a)),
      .lastModifiedOldToNew => (a, b) => modified(a).compareTo(modified(b)),
    });
  }

  @override
  Widget build(BuildContext context) {
    return NotesView(
      menuItem: .favourites,
      title: t.home.library.favourites,
      files: files,
      canCreate: false,
      emptyChild: Padding(
        padding: const .all(24),
        child: Center(child: Text(t.home.library.noFavourites)),
      ),
    );
  }
}
