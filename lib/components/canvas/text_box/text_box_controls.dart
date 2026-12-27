import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/canvas/text_box/text_box_controller.dart';
import 'package:saber/components/canvas/text_box/text_box_layer.dart';
import 'package:saber/data/editor/dark_mode_inversion.dart';
import 'package:saber/data/extensions/color_extensions.dart';
import 'package:saber/i18n/strings.g.dart';

/// Wraps the canvas to make its text boxes editable.
///
/// The border and controls of the box being edited are drawn here, above the
/// canvas, so they keep the same size at any zoom level and dragging them
/// doesn't pan or draw.
class TextBoxHost extends StatelessWidget {
  const new({
    super.key,
    required this.controller,
    required this.transformation,
    required this.child,
  });

  final TextBoxController controller;
  final TransformationController transformation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TextBoxScope(
      controller: controller,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ListenableBuilder(
            listenable: controller,
            builder: (context, child) => GestureDetector(
              behavior: HitTestBehavior.translucent,
              // Taps between pages also finish editing.
              // No recognizer otherwise, so drawing isn't affected.
              onTap: controller.activeBox == null ? null : controller.finish,
              child: child,
            ),
            child: child,
          ),
          TextBoxControls(
            controller: controller,
            transformation: transformation,
          ),
        ],
      ),
    );
  }
}

class TextBoxControls extends StatefulWidget {
  const new({
    super.key,
    required this.controller,
    required this.transformation,
  });

  final TextBoxController controller;
  final TransformationController transformation;

  static const moveKey = ValueKey('textBoxMove');
  static const resizeKey = ValueKey('textBoxResize');
  static const smallerKey = ValueKey('textBoxSmaller');
  static const largerKey = ValueKey('textBoxLarger');
  static const colorKey = ValueKey('textBoxColor');
  static const boldKey = ValueKey('textBoxBold');
  static const deleteKey = ValueKey('textBoxDelete');

  static const colors = [
    Color(0xFF000000),
    Color(0xFFD32F2F),
    Color(0xFF1565C0),
    Color(0xFF2E7D32),
    Color(0xFFEF6C00),
    Color(0xFF7B1FA2),
  ];

  /// How far to scroll so that [box] is visible within [view],
  /// which shrinks when the keyboard opens.
  static Offset revealShift(Rect box, Size view) {
    const margin = 8.0;

    var dy = 0.0;
    if (box.bottom > view.height - margin) {
      dy = view.height - margin - box.bottom;
    }
    // If the box is too tall to fit, keep its end (where the typing is)
    if (box.top + dy < margin && box.height <= view.height - 2 * margin) {
      dy = margin - box.top;
    }

    var dx = 0.0;
    if (box.width <= view.width - 2 * margin) {
      if (box.right > view.width - margin) dx = view.width - margin - box.right;
      if (box.left + dx < margin) dx = margin - box.left;
    } else if (box.right < margin || box.left > view.width - margin) {
      dx = margin - box.left;
    }

    return Offset(dx, dy);
  }

  @override
  State<TextBoxControls> createState() => _TextBoxControlsState();
}

class _TextBoxControlsState extends State<TextBoxControls> {
  static const _buttonSize = 44.0;
  static const _barWidth = 5 * _buttonSize;

  /// The active box in the coordinates of this widget.
  Rect? _rect;
  var _scale = 1.0;
  var _showColors = false;
  var _isDragging = false;
  var _dragOffset = Offset.zero;

  /// Scrolls to the box only when this changes, so the user can still pan away.
  Object? _revealedFor;

  /// The size of this widget when it was last laid out.
  var _view = Size.zero;
  var _isSyncScheduled = false;

  @override
  void initState() {
    super.initState();
    widget.transformation.addListener(_onTransformed);
  }

  @override
  void didUpdateWidget(TextBoxControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transformation == widget.transformation) return;
    oldWidget.transformation.removeListener(_onTransformed);
    widget.transformation.addListener(_onTransformed);
  }

  @override
  void dispose() {
    widget.transformation.removeListener(_onTransformed);
    super.dispose();
  }

  /// The canvas also sets its transformation while it's being built,
  /// so this must not call [setState] directly.
  void _onTransformed() {
    if (widget.controller.activeBox == null) return;
    _scheduleSync();
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _scheduleSync() {
    if (_isSyncScheduled) return;
    _isSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _isSyncScheduled = false;
      _sync(_view);
    });
  }

  /// Reads the position of the box once the page has been laid out.
  void _sync(Size view) {
    if (!mounted) return;
    final box = widget.controller.activeBox;
    if (box == null) {
      _revealedFor = null;
      _showColors = false;
      _isDragging = false;
      if (_rect != null) setState(() => _rect = null);
      return;
    }

    final page = widget.controller.activePage!;
    final pageBox = page.innerCanvasKey.currentContext?.findRenderObject();
    final ownBox = context.findRenderObject();
    if (pageBox is! RenderBox || !pageBox.hasSize || ownBox is! RenderBox) {
      return;
    }
    final boxRect = box.rect;
    final rect = Rect.fromPoints(
      ownBox.globalToLocal(pageBox.localToGlobal(boxRect.topLeft)),
      ownBox.globalToLocal(pageBox.localToGlobal(boxRect.bottomRight)),
    );

    final revealFor = (view, box.id, box.text, box.fontSize);
    final shouldReveal = !_isDragging && revealFor != _revealedFor;
    _revealedFor = revealFor;

    final scale = rect.width / box.width;
    if (rect != _rect || scale != _scale) {
      setState(() {
        _rect = rect;
        _scale = scale;
      });
    }

    if (!shouldReveal) return;
    final shift = TextBoxControls.revealShift(rect, view);
    if (shift == Offset.zero) return;
    widget.transformation.value = widget.transformation.value.clone()
      ..leftTranslateByDouble(shift.dx, shift.dy, 0, 1);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          _view = constraints.biggest;
          _scheduleSync();
          return _buildControls(context, _view);
        },
      ),
    );
  }

  static double _within(double value, double max_) =>
      value.clamp(0, max(0.0, max_));

  Widget _buildControls(BuildContext context, Size view) {
    final box = widget.controller.activeBox;
    final rect = _rect;
    if (box == null || rect == null) return const SizedBox.shrink();
    if (!_isDragging && !rect.overlaps(Offset.zero & view)) {
      return const SizedBox.shrink();
    }

    final colorScheme = ColorScheme.of(context);
    final invert = isPageInverted(
      Theme.brightnessOf(context),
      hasBackgroundImage: widget.controller.activePage!.backgroundImage != null,
    );

    final move = Offset(
      _within(rect.left - _buttonSize, view.width - _buttonSize),
      _within(rect.top - _buttonSize, view.height - _buttonSize),
    );

    final barHeight = _showColors ? 2 * _buttonSize : _buttonSize;
    var barTop = rect.top - barHeight - 4;
    if (barTop < 0) barTop = rect.bottom + 4;
    barTop = _within(barTop, view.height - barHeight);
    var barLeft = rect.left;
    // don't cover the move handle
    if (barTop < move.dy + _buttonSize && barTop + barHeight > move.dy) {
      barLeft = max(barLeft, move.dx + _buttonSize + 4);
    }
    barLeft = _within(barLeft, view.width - _barWidth);

    return Stack(
      children: [
        Positioned.fromRect(
          rect: rect.inflate(2),
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: colorScheme.primary),
              ),
            ),
          ),
        ),
        Positioned(
          left: move.dx,
          top: move.dy,
          child: _buildHandle(
            key: TextBoxControls.moveKey,
            icon: Icons.open_with,
            label: t.editor.textBox.move,
            onDrag: (delta) => widget.controller.moveBy(delta),
          ),
        ),
        Positioned(
          left: _within(rect.right, view.width - _buttonSize),
          top: _within(
            rect.center.dy - _buttonSize / 2,
            view.height - _buttonSize,
          ),
          child: _buildHandle(
            key: TextBoxControls.resizeKey,
            icon: Icons.swap_horiz,
            label: t.editor.textBox.resize,
            onDrag: (delta) => widget.controller.resizeBy(delta.dx),
          ),
        ),
        Positioned(
          left: barLeft,
          top: barTop,
          width: _barWidth,
          child: _buildBar(context, invert),
        ),
      ],
    );
  }

  /// A round button that reports how far it has been dragged,
  /// in page coordinates.
  Widget _buildHandle({
    required Key key,
    required IconData icon,
    required String label,
    required void Function(Offset delta) onDrag,
  }) {
    final colorScheme = ColorScheme.of(context);
    void end() {
      widget.controller.endDrag();
      _isDragging = false;
    }

    return Semantics(
      key: key,
      label: label,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onPanStart: (_) {
          _isDragging = true;
          _dragOffset = Offset.zero;
          widget.controller.startDrag();
        },
        onPanUpdate: (details) {
          _dragOffset += details.delta;
          onDrag(_dragOffset / _scale);
        },
        onPanEnd: (_) => end(),
        onPanCancel: end,
        child: SizedBox.square(
          dimension: _buttonSize,
          child: Padding(
            padding: const .all(6),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colorScheme.primary,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: colorScheme.onPrimary),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBar(BuildContext context, bool invert) {
    final controller = widget.controller;
    final box = controller.activeBox!;
    final colorScheme = ColorScheme.of(context);

    Widget button({
      required Key key,
      required String tooltip,
      required Widget icon,
      required VoidCallback onPressed,
      bool selected = false,
    }) => SizedBox.square(
      dimension: _buttonSize,
      child: IconButton(
        key: key,
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        isSelected: selected,
        style: selected
            ? IconButton.styleFrom(
                backgroundColor: colorScheme.secondaryContainer,
              )
            : null,
        onPressed: onPressed,
        icon: icon,
      ),
    );

    // Pressing these must not take focus away from the text field
    return TextFieldTapRegion(
      child: ExcludeFocus(
        child: Material(
          elevation: 3,
          color: colorScheme.surfaceContainerHigh,
          borderRadius: const .all(.circular(8)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  button(
                    key: TextBoxControls.smallerKey,
                    tooltip: t.editor.textBox.smaller,
                    icon: const Icon(Icons.text_decrease),
                    onPressed: () => controller.changeFontSize(-1),
                  ),
                  button(
                    key: TextBoxControls.largerKey,
                    tooltip: t.editor.textBox.larger,
                    icon: const Icon(Icons.text_increase),
                    onPressed: () => controller.changeFontSize(1),
                  ),
                  button(
                    key: TextBoxControls.colorKey,
                    tooltip: t.editor.textBox.color,
                    icon: Icon(
                      Icons.circle,
                      color: box.color.withInversion(invert),
                      shadows: [
                        Shadow(color: colorScheme.outline, blurRadius: 3),
                      ],
                    ),
                    onPressed: () => setState(() {
                      _showColors = !_showColors;
                    }),
                  ),
                  button(
                    key: TextBoxControls.boldKey,
                    tooltip: t.editor.textBox.bold,
                    icon: const Icon(Icons.format_bold),
                    selected: box.bold,
                    onPressed: () => controller.restyle(bold: !box.bold),
                  ),
                  button(
                    key: TextBoxControls.deleteKey,
                    tooltip: t.editor.textBox.delete,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: controller.delete,
                  ),
                ],
              ),
              if (_showColors)
                SizedBox(
                  height: _buttonSize,
                  child: Row(
                    children: [
                      for (final color in TextBoxControls.colors)
                        Expanded(
                          child: InkResponse(
                            onTap: () {
                              setState(() => _showColors = false);
                              controller.restyle(color: color);
                            },
                            child: SizedBox.expand(
                              child: Icon(
                                Icons.circle,
                                color: color.withInversion(invert),
                                shadows: [
                                  Shadow(
                                    color: colorScheme.outline,
                                    blurRadius: 3,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
