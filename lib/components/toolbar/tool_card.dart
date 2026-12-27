import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// The dark rounded card shown beside the toolbar.
class ToolCard extends StatelessWidget {
  const new({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  static const double width = 300;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final darkTheme = ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: theme.colorScheme.primary,
        brightness: .dark,
      ),
      platform: theme.platform,
    );
    return Theme(
      data: darkTheme,
      child: Material(
        color: darkTheme.colorScheme.surfaceContainerHigh,
        elevation: 6,
        borderRadius: const .all(.circular(20)),
        clipBehavior: .antiAlias,
        child: SingleChildScrollView(
          padding: const .all(12),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            children: [
              Text(
                title,
                textAlign: .center,
                style: darkTheme.textTheme.titleMedium,
              ),
              const Divider(),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Puts a [ToolCard] on the [side] of the toolbar at [bar],
/// next to [anchor] (relative to the toolbar), without leaving the screen.
class ToolCardLayoutDelegate extends SingleChildLayoutDelegate {
  new({
    required this.bar,
    required this.anchor,
    required this.side,
    required this.screenPadding,
  });

  final Rect bar;
  final Offset anchor;
  final AxisDirection side;
  final EdgeInsets screenPadding;

  static const _gap = 8.0;

  Rect _area(Size size) =>
      screenPadding.deflateRect(Offset.zero & size).deflate(_gap);

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final area = _area(constraints.biggest);
    final maxWidth = switch (side) {
      .right => area.right - bar.right - _gap,
      .left => bar.left - _gap - area.left,
      .up || .down => area.width,
    };
    final maxHeight = switch (side) {
      .up => bar.top - _gap - area.top,
      .down => area.bottom - bar.bottom - _gap,
      .left || .right => area.height,
    };
    final width = max(0.0, min(ToolCard.width, maxWidth));
    return BoxConstraints(
      minWidth: width,
      maxWidth: width,
      maxHeight: max(0.0, maxHeight),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final area = _area(size);
    double along(double center, double length, double start, double end) =>
        max(start, min(center - length / 2, end - length));
    final x = along(
      bar.left + anchor.dx,
      childSize.width,
      area.left,
      area.right,
    );
    final y = along(
      bar.top + anchor.dy,
      childSize.height,
      area.top,
      area.bottom,
    );
    return switch (side) {
      .right => Offset(bar.right + _gap, y),
      .left => Offset(bar.left - _gap - childSize.width, y),
      .up => Offset(x, bar.top - _gap - childSize.height),
      .down => Offset(x, bar.bottom + _gap),
    };
  }

  @override
  bool shouldRelayout(ToolCardLayoutDelegate oldDelegate) =>
      bar != oldDelegate.bar ||
      anchor != oldDelegate.anchor ||
      side != oldDelegate.side ||
      screenPadding != oldDelegate.screenPadding;
}
