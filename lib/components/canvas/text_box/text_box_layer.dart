import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/canvas/text_box/text_box_controller.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/editor/text_box.dart';
import 'package:saber/data/extensions/color_extensions.dart';
import 'package:sbn/font_fallbacks.dart';

/// Gives the pages below it access to the [TextBoxController].
/// Previews and exports have no scope, so they only show plain text.
class TextBoxScope extends InheritedNotifier<TextBoxController> {
  const new({
    super.key,
    required TextBoxController controller,
    required super.child,
  }) : super(notifier: controller);

  static TextBoxController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TextBoxScope>()?.notifier;
}

/// The text boxes of one page.
class TextBoxLayer extends StatelessWidget {
  const new({
    super.key,
    required this.page,
    required this.pageIndex,
    required this.lineHeight,
    required this.interactive,
    required this.invert,
  });

  final EditorPage page;
  final int pageIndex;
  final int lineHeight;

  /// Whether boxes can be created and edited,
  /// i.e. the text tool is selected and the note isn't read-only.
  final bool interactive;
  final bool invert;

  /// Whether [position] is within the text of the full-page Quill editor.
  /// Taps there go to Quill, so that text from older notes stays editable.
  static bool isInQuillArea(
    Offset position, {
    required EditorPage page,
    required int lineHeight,
  }) {
    final document = page.quill.controller.document;
    if (document.isEmpty()) return false;

    final painter = TextPainter(
      text: TextSpan(
        text: document.toPlainText().trimRight(),
        style: TextStyle(
          fontFamily: 'Neucha',
          fontFamilyFallback: saberHandwritingFontFallbacks,
          fontSize: lineHeight * 0.7,
          height: TextBox.lineFactor,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: page.size.width - lineHeight);
    // the editor's top padding, its text, and one spare line
    final bottom = lineHeight * 1.2 + painter.height + lineHeight;
    painter.dispose();

    return position.dy <= bottom;
  }

  @override
  Widget build(BuildContext context) {
    final controller = TextBoxScope.maybeOf(context);
    final editor = interactive ? controller : null;
    if (editor == null && page.textBoxes.isEmpty) {
      return const SizedBox.shrink();
    }
    final activeId = editor?.activePage == page ? editor?.activeBox?.id : null;

    return MediaQuery.withNoTextScaling(
      child: IgnorePointer(
        ignoring: editor == null,
        child: Stack(
          children: [
            if (editor != null)
              Positioned.fill(
                child: _HitTestExclude(
                  exclude: (position) => isInQuillArea(
                    position,
                    page: page,
                    lineHeight: lineHeight,
                  ),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (details) =>
                        editor.tapEmpty(page, pageIndex, details.localPosition),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            for (final box in page.textBoxes)
              Positioned(
                key: ValueKey(box.id),
                left: box.position.dx,
                top: box.position.dy,
                width: box.width,
                child: box.id == activeId
                    ? _buildField(editor!, box)
                    : GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: editor == null
                            ? null
                            : () => editor.edit(page, pageIndex, box),
                        child: Padding(
                          padding: const .only(right: TextBox.cursorMargin),
                          child: Text(
                            box.text,
                            style: box.textStyle(
                              box.color.withInversion(invert),
                            ),
                            strutStyle: box.strutStyle,
                          ),
                        ),
                      ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildField(TextBoxController controller, TextBox box) {
    final color = box.color.withInversion(invert);
    return Material(
      type: MaterialType.transparency,
      child: TextField(
        key: ObjectKey(controller.textController),
        controller: controller.textController,
        focusNode: controller.focusNode,
        style: box.textStyle(color),
        strutStyle: box.strutStyle,
        cursorColor: color,
        maxLines: null,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
        keyboardAppearance: invert ? .dark : .light,
        decoration: null,
        scrollPadding: EdgeInsets.zero,
        scrollPhysics: const NeverScrollableScrollPhysics(),
        // Editing ends through the controller, not by losing focus to a tap
        onTapOutside: (_) {},
      ),
    );
  }
}

/// Lets hits pass through the parts of [child] where [exclude] is true.
class _HitTestExclude extends SingleChildRenderObjectWidget {
  const new({required this.exclude, required Widget super.child});

  final bool Function(Offset position) exclude;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHitTestExclude(exclude);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderHitTestExclude renderObject,
  ) => renderObject.exclude = exclude;
}

class _RenderHitTestExclude extends RenderProxyBox {
  new(this.exclude);

  bool Function(Offset position) exclude;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      size.contains(position) &&
      !exclude(position) &&
      super.hitTest(result, position: position);
}
