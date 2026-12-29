import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/home/flashcards_menu_tile.dart';
import 'package:saber/components/home/refresh_when_visible.dart';
import 'package:saber/data/file_manager/favourites.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/mcp/mcp_service.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/routes.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/flashcards/flashcards_page.dart';
import 'package:saber/pages/home/home.dart';
import 'package:saber/pages/home/trash.dart';
import 'package:saber/pages/home/whiteboard.dart';
import 'package:saber/pages/mcp/mcp_settings_page.dart';
import 'package:saber/pages/mcp/proposals_page.dart';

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
Future<void> goToHomeMenuItem(
  BuildContext context,
  HomeMenuItem current,
  HomeMenuItem target,
) async {
  if (current == .whiteboard) {
    if (target == current) return;
    if (!await Whiteboard.saveBeforeLeaving() || !context.mounted) return;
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

class _HomeSideMenuState extends State<HomeSideMenu> with RefreshWhenVisible {
  late final changes = Listenable.merge([
    NoteIndex.notes,
    TrashManager.changes,
    stows.favouriteNotes,
    stows.locale,
    McpService.isRunning,
    McpService.pendingProposals,
  ]);

  @override
  void initState() {
    super.initState();
    changes.addListener(_onChange);
    NoteIndex.watch();
  }

  @override
  void dispose() {
    changes.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() => refreshWhenVisible(_setState);

  void _setState() {
    if (mounted) setState(() {});
  }

  Widget tile({
    required IconData icon,
    required String label,
    int? count,
    Widget? trailing,
    bool selected = false,
    required VoidCallback onTap,
  }) => ListTile(
    leading: Icon(icon),
    title: Text(label, maxLines: 1, overflow: .ellipsis),
    trailing: trailing ?? (count == null ? null : Text('$count')),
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

  void openPage(Widget page) {
    final navigator = Navigator.of(context);
    Scaffold.maybeOf(context)?.closeDrawer();
    navigator.push(MaterialPageRoute<void>(builder: (_) => page));
  }

  var togglingAi = false;

  Future<void> toggleAi(bool on) async {
    // Claude wouldn't see anything yet, so let the user choose folders first
    if (on && !stows.mcpAllowAll.value && stows.mcpFolders.value.isEmpty) {
      return openPage(const McpSettingsPage());
    }
    setState(() => togglingAi = true);
    try {
      await (on ? McpService.start() : McpService.stop());
    } finally {
      if (mounted) setState(() => togglingAi = false);
    }
    // The page says what went wrong
    if (mounted && on && !McpService.isRunning.value) {
      openPage(const McpSettingsPage());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ColorScheme.of(context).surfaceContainerLow,
      child: SafeArea(
        right: false,
        child: ListView(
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
            FlashcardsMenuTile(onTap: () => openPage(const FlashcardsPage())),
            tile(
              icon: Icons.delete_outline,
              label: t.home.trash.title,
              count: TrashManager.itemCount,
              onTap: () => openPage(const TrashPage()),
            ),
            const Divider(),
            tile(
              icon: Icons.auto_awesome_outlined,
              label: t.mcp.menu,
              trailing: Switch(
                value: McpService.isRunning.value,
                onChanged: togglingAi ? null : toggleAi,
              ),
              onTap: () => openPage(const McpSettingsPage()),
            ),
            tile(
              icon: Icons.drive_file_move_outlined,
              label: t.mcp.proposalsTitle,
              count: McpService.pendingProposals.value,
              onTap: () => openPage(const ProposalsPage()),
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
    );
  }
}
