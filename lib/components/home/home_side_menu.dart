import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/file_manager/favourites.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/routes.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/home/home.dart';
import 'package:saber/pages/home/trash.dart';
import 'package:saber/pages/home/whiteboard.dart';

enum HomeMenuItem(final String subpage) {
  allNotes(HomePage.browseSubpage),
  recent(HomePage.recentSubpage),
  favourites(HomePage.favouritesSubpage),
  whiteboard(HomePage.whiteboardSubpage),
  settings(HomePage.settingsSubpage);

  String get route => '${RoutePaths.prefixOfHome}/$subpage';

  static HomeMenuItem of(String subpage) => values.firstWhere(
    (item) => item.subpage == subpage,
    orElse: () => recent,
  );
}

/// Goes from [current] to [target], saving the whiteboard first if needed.
void goToHomeMenuItem(
  BuildContext context,
  HomeMenuItem current,
  HomeMenuItem target,
) {
  if (current == .whiteboard) {
    if (target == current) return;
    switch (Whiteboard.savingState) {
      case null:
      case .saved:
        break;
      case .waitingToSave:
        Whiteboard.triggerSave();
        return;
      case .saving:
        return;
    }
  }
  context.go(target.route);
}

/// The destinations of the home page, with the number of notes in each.
class HomeSideMenu extends StatefulWidget {
  const new({
    super.key,
    required this.selected,
    required this.onSelected,
    this.showDestinations = true,
  });

  final HomeMenuItem selected;
  final ValueChanged<HomeMenuItem> onSelected;

  /// Whether to include the whiteboard and settings,
  /// which narrow screens have in the bottom navbar instead.
  final bool showDestinations;

  static const width = 260.0;

  @override
  State<HomeSideMenu> createState() => _HomeSideMenuState();
}

class _HomeSideMenuState extends State<HomeSideMenu> {
  late final changes = Listenable.merge([
    NoteIndex.notes,
    TrashManager.changes,
    stows.favouriteNotes,
    stows.locale,
  ]);

  @override
  void initState() {
    super.initState();
    NoteIndex.watch();
  }

  Widget tile({
    required IconData icon,
    required String label,
    int? count,
    bool selected = false,
    required VoidCallback onTap,
  }) => ListTile(
    leading: Icon(icon),
    title: Text(label, maxLines: 1, overflow: .ellipsis),
    trailing: count == null ? null : Text('$count'),
    selected: selected,
    selectedTileColor: ColorScheme.of(context).secondaryContainer,
    shape: const RoundedRectangleBorder(borderRadius: .all(.circular(16))),
    onTap: onTap,
  );

  Widget destination(
    HomeMenuItem item,
    IconData icon,
    String label, [
    int? count,
  ]) => tile(
    icon: icon,
    label: label,
    count: count,
    selected: widget.selected == item,
    onTap: () => widget.onSelected(item),
  );

  void openTrash() {
    final navigator = Navigator.of(context);
    Scaffold.maybeOf(context)?.closeDrawer();
    navigator.push(MaterialPageRoute<void>(builder: (_) => const TrashPage()));
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ColorScheme.of(context).surfaceContainerLow,
      child: SafeArea(
        right: false,
        child: ListenableBuilder(
          listenable: changes,
          builder: (context, _) => ListView(
            padding: const .all(12),
            children: [
              Padding(
                padding: const .fromLTRB(16, 16, 16, 12),
                child: Text(
                  t.home.library.myNotes,
                  style: TextTheme.of(context).labelLarge,
                ),
              ),
              destination(
                .allNotes,
                Icons.description_outlined,
                t.home.library.allNotes,
                NoteIndex.notes.value?.length,
              ),
              destination(.recent, Icons.history, t.home.library.recent),
              destination(
                .favourites,
                Icons.star_outline,
                t.home.library.favourites,
                Favourites.existing().length,
              ),
              tile(
                icon: Icons.delete_outline,
                label: t.home.trash.title,
                count: TrashManager.itemCount,
                onTap: openTrash,
              ),
              if (widget.showDestinations) ...[
                const Divider(),
                destination(
                  .whiteboard,
                  Icons.draw_outlined,
                  t.home.tabs.whiteboard,
                ),
                destination(
                  .settings,
                  Icons.settings_outlined,
                  t.home.tabs.settings,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
