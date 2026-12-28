import 'package:material_ui/material_ui.dart';
import 'package:saber/components/toolbar/tool_slots.dart';
import 'package:saber/data/editor/tape_stroke.dart';
import 'package:saber/data/editor/tape_tool.dart';
import 'package:saber/data/extensions/color_extensions.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/i18n/strings.g.dart';

/// The contents of the tape's card.
class TapeModal extends StatelessWidget {
  const new({
    super.key,
    required this.onChanged,
    required this.invert,
    this.tapeActions,
  });

  final VoidCallback onChanged;

  /// Whether the current page is color inverted.
  final bool invert;
  final TapeActions? tapeActions;

  @override
  Widget build(BuildContext context) {
    final thickness = stows.lastTapeThickness.value;
    final label = thickness.round().toString();
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        Row(
          children: [
            Text('${t.editor.penOptions.size} $label'),
            Expanded(
              child: Slider(
                value: thickness.clamp(
                  TapeStroke.minThickness,
                  TapeStroke.maxThickness,
                ),
                min: TapeStroke.minThickness,
                max: TapeStroke.maxThickness,
                label: label,
                onChanged: (value) {
                  stows.lastTapeThickness.value = value.roundToDouble();
                  onChanged();
                },
              ),
            ),
          ],
        ),
        Wrap(
          alignment: .center,
          children: [
            for (final color in TapeTool.colors)
              ToolSlot(
                tooltip: t.editor.tape.color,
                selected: color.toARGB32() == stows.lastTapeColor.value,
                diameter: 24,
                color: color.withInversion(invert),
                onPressed: () {
                  stows.lastTapeColor.value = color.toARGB32();
                  onChanged();
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(t.editor.tape.hint, textAlign: .center),
        if (tapeActions case final actions? when actions.hasTapes()) ...[
          const SizedBox(height: 8),
          FilledButton.tonal(
            onPressed: () => actions.setRevealed(revealed: false),
            child: Text(t.editor.tape.coverAll),
          ),
          const SizedBox(height: 8),
          FilledButton.tonal(
            onPressed: () => actions.setRevealed(revealed: true),
            child: Text(t.editor.tape.revealAll),
          ),
        ],
      ],
    );
  }
}
