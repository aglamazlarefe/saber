import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/i18n/strings.g.dart';

/// The contents of the eraser's card.
class EraserModal extends StatelessWidget {
  const new({super.key, required this.onChanged});

  final VoidCallback onChanged;

  static const double minSize = 2;
  static const double maxSize = 50;

  @override
  Widget build(BuildContext context) {
    final size = stows.lastEraserSize.value;
    final label = size.round().toString();
    return Row(
      children: [
        Text('${t.editor.penOptions.size} $label'),
        Expanded(
          child: Slider(
            value: max(minSize, min(size, maxSize)),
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
    );
  }
}
