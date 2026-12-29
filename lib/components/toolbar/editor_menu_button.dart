import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/theming/adaptive_icon.dart';
import 'package:saber/components/theming/dynamic_material_app.dart';
import 'package:saber/data/editor/tape_stroke.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/tools/_tool.dart';
import 'package:saber/data/tools/laser_pointer.dart';
import 'package:saber/i18n/strings.g.dart';

/// The editor's ⋮ menu: in the app bar,
/// or in the toolbar while the app bar is hidden in fullscreen.
class EditorMenuButton extends StatelessWidget {
  const new({
    super.key,
    required this.readOnly,
    required this.currentTool,
    required this.setTool,
    required this.toggleFingerDrawing,
    required this.toggleExportBar,
    required this.toggleFullscreen,
    this.openPageOptions,
    this.addFlashcard,
    this.tapeActions,
  });

  final bool readOnly;
  final Tool currentTool;
  final ValueChanged<Tool> setTool;
  final VoidCallback toggleFingerDrawing;
  final VoidCallback toggleExportBar;
  final VoidCallback toggleFullscreen;
  final VoidCallback? openPageOptions;
  final VoidCallback? addFlashcard;
  final TapeActions? tapeActions;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<VoidCallback>(
      icon: const AdaptiveIcon(
        icon: Icons.more_vert,
        cupertinoIcon: CupertinoIcons.ellipsis_vertical,
      ),
      onSelected: (action) => action(),
      itemBuilder: (context) {
        final isFullscreen = DynamicMaterialApp.isFullscreen;
        return [
          _item(
            icon: Symbols.stylus_laser_pointer,
            label: t.editor.pens.laserPointer,
            checked: currentTool == LaserPointer.currentLaserPointer,
            action: () => setTool(LaserPointer.currentLaserPointer),
          ),
          if (!stows.hideFingerDrawingToggle.value)
            _item(
              icon: CupertinoIcons.hand_draw,
              label: t.editor.toolbar.toggleFingerDrawing,
              checked: stows.editorFingerDrawing.value,
              enabled: !readOnly,
              action: toggleFingerDrawing,
            ),
          _item(
            icon: Icons.share,
            label: t.editor.toolbar.export,
            enabled: !readOnly,
            action: toggleExportBar,
          ),
          _item(
            icon: isFullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
            label: t.editor.toolbar.fullscreen,
            // never trap the user in fullscreen
            enabled: !readOnly || isFullscreen,
            action: toggleFullscreen,
          ),
          if (tapeActions case final actions? when actions.hasTapes()) ...[
            _item(
              icon: Icons.visibility_off,
              label: t.editor.tape.coverAll,
              action: () => actions.setRevealed(revealed: false),
            ),
            _item(
              icon: Icons.visibility,
              label: t.editor.tape.revealAll,
              action: () => actions.setRevealed(revealed: true),
            ),
          ],
          if (addFlashcard case final addFlashcard?)
            _item(
              icon: Icons.style_outlined,
              label: t.flashcards.addFromNote,
              action: addFlashcard,
            ),
          if (openPageOptions case final openPageOptions?)
            _item(
              icon: Icons.tune,
              label: t.editor.menu.pageOptions,
              action: openPageOptions,
            ),
        ];
      },
    );
  }

  static PopupMenuItem<VoidCallback> _item({
    required IconData icon,
    required String label,
    required VoidCallback action,
    bool enabled = true,
    bool checked = false,
  }) => PopupMenuItem(
    value: action,
    enabled: enabled,
    child: Row(
      spacing: 12,
      children: [
        Icon(icon),
        Expanded(child: Text(label)),
        if (checked) const Icon(Icons.check),
      ],
    ),
  );
}
