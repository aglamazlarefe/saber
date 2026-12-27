import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/theming/adaptive_alert_dialog.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/i18n/strings.g.dart';

/// The contents of the eraser's card.
class EraserModal extends StatelessWidget {
  const new({super.key, required this.onChanged, required this.clearStrokes});

  final VoidCallback onChanged;

  /// Erases the strokes of the current page.
  final VoidCallback clearStrokes;

  static const double minSize = 2;
  static const double maxSize = 50;

  Future<void> _confirmClear(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AdaptiveAlertDialog(
        title: Text(t.editor.eraserOptions.clearStrokes),
        content: Text(t.editor.eraserOptions.clearStrokesDescription),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context),
            child: Text(t.common.cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.editor.eraserOptions.clearStrokes),
          ),
        ],
      ),
    );
    if (confirmed ?? false) clearStrokes();
  }

  @override
  Widget build(BuildContext context) {
    final size = stows.lastEraserSize.value;
    final label = size.round().toString();
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        Row(
          children: [
            Text('${t.editor.penOptions.size} $label'),
            Expanded(
              child: Slider(
                value: size.clamp(minSize, maxSize),
                min: minSize,
                max: maxSize,
                divisions: (maxSize - minSize).round(),
                label: label,
                onChanged: (value) {
                  stows.lastEraserSize.value = value.roundToDouble();
                  onChanged();
                },
              ),
            ),
          ],
        ),
        for (final (stow, title) in [
          (stows.eraserWholeStrokes, t.editor.eraserOptions.wholeStrokes),
          (stows.eraserOnlyHighlighter, t.editor.eraserOptions.onlyHighlighter),
        ])
          SwitchListTile(
            contentPadding: .zero,
            title: Text(title),
            value: stow.value,
            onChanged: (value) {
              stow.value = value;
              onChanged();
            },
          ),
        const SizedBox(height: 8),
        FilledButton.tonal(
          onPressed: () => _confirmClear(context),
          child: Text(t.editor.eraserOptions.clearStrokes),
        ),
      ],
    );
  }
}
