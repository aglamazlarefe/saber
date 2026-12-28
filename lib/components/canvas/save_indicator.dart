import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/theming/adaptive_circular_progress_indicator.dart';

/// The back button of the editor. The note is saved by leaving it, so there
/// is no separate save button.
class EditorBackButton extends StatelessWidget {
  const new({super.key, required this.isLeaving, required this.onPressed});

  /// Whether the note is being saved before going back.
  final ValueListenable<bool> isLeaving;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: isLeaving,
      builder: (context, isLeaving, _) => IconButton(
        onPressed: isLeaving ? null : onPressed,
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        icon: isLeaving
            ? const AdaptiveCircularProgressIndicator()
            : const Icon(Icons.arrow_back),
      ),
    );
  }
}

enum SavingState { waitingToSave, saving, saved }
