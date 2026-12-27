import 'package:material_ui/material_ui.dart';
import 'package:saber/i18n/strings.g.dart';

/// A grip that's dragged to an edge of the screen to dock the toolbar there.
class ToolbarDragHandle extends StatefulWidget {
  const new({super.key, required this.axis, required this.onDock});

  /// The axis of the toolbar.
  final Axis axis;
  final ValueChanged<AxisDirection> onDock;

  /// How close to an edge the handle has to be dropped,
  /// as a fraction of the shortest side of the screen.
  static const _dockDistance = 0.25;

  /// The edge to dock to if dropped at [position],
  /// or null if it's too far from all of them.
  static AxisDirection? edgeFor(Offset position, Size screen) {
    final distances = <AxisDirection, double>{
      .left: position.dx,
      .right: screen.width - position.dx,
      .up: position.dy,
      .down: screen.height - position.dy,
    };
    final nearest = distances.entries.reduce(
      (a, b) => a.value <= b.value ? a : b,
    );
    if (nearest.value > screen.shortestSide * _dockDistance) return null;
    return nearest.key;
  }

  @override
  State<ToolbarDragHandle> createState() => _ToolbarDragHandleState();
}

class _ToolbarDragHandleState extends State<ToolbarDragHandle> {
  Offset? _position;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final vertical = widget.axis == .vertical;
    final grip = SizedBox(
      width: vertical ? 40 : 24,
      height: vertical ? 24 : 40,
      child: RotatedBox(
        quarterTurns: vertical ? 1 : 0,
        child: Icon(Icons.drag_indicator, color: colorScheme.outline),
      ),
    );
    return Tooltip(
      message: t.editor.toolbar.move,
      // a long press is already the start of a drag
      triggerMode: .manual,
      child: Draggable<ToolbarDragHandle>(
        maxSimultaneousDrags: 1,
        rootOverlay: true,
        onDragStarted: () => _position = null,
        onDragUpdate: (details) => _position = details.globalPosition,
        onDragEnd: (_) {
          final position = _position;
          if (position == null) return;
          final edge = ToolbarDragHandle.edgeFor(
            position,
            MediaQuery.sizeOf(context),
          );
          if (edge != null) widget.onDock(edge);
        },
        feedback: Material(
          color: colorScheme.surfaceContainerHigh,
          elevation: 6,
          shape: const CircleBorder(),
          child: const Padding(
            padding: .all(12),
            child: Icon(Icons.drag_indicator),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.3, child: grip),
        child: grip,
      ),
    );
  }
}
