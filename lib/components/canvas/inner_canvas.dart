import 'package:defer_pointer/defer_pointer.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';
import 'package:one_dollar_unistroke_recognizer/one_dollar_unistroke_recognizer.dart';
import 'package:saber/components/canvas/_canvas_background_painter.dart';
import 'package:saber/components/canvas/_canvas_painter.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/components/canvas/canvas_image.dart';
import 'package:saber/components/canvas/image/editor_image.dart';
import 'package:saber/components/canvas/text_box/text_box_layer.dart';
import 'package:saber/data/editor/dark_mode_inversion.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/extensions/color_extensions.dart';
import 'package:saber/data/tools/select.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:sbn/canvas_background_pattern.dart';
import 'package:sbn/quill_styles.dart';

class InnerCanvas extends StatefulWidget {
  const new({
    super.key,
    required this.pageIndex,
    this.redrawPageListenable,
    required this.width,
    required this.height,
    this.showPageIndicator = true,
    this.textEditing = false,
    required this.coreInfo,
    required this.currentStroke,
    required this.currentStrokeDetectedShape,
    required this.currentSelection,
    this.setAsBackground,
    this.onRenderObjectChange,
    required this.currentToolIsSelect,
    required this.currentScale,
    this.interactiveTapes = false,
  });

  final int pageIndex;
  final Listenable? redrawPageListenable;
  final double width;
  final double height;
  final bool showPageIndicator;
  final bool textEditing;
  final EditorCoreInfo coreInfo;
  final Stroke? currentStroke;
  final RecognizedUnistroke? currentStrokeDetectedShape;
  final SelectResult? currentSelection;
  final void Function(EditorImage image)? setAsBackground;
  final ValueChanged<RenderObject>? onRenderObjectChange;

  final bool currentToolIsSelect;

  final double currentScale;

  /// See [CanvasPainter.interactiveTapes].
  final bool interactiveTapes;

  static const defaultBackgroundColor = Color(0xFFFCFCFC);

  @override
  State<InnerCanvas> createState() => _InnerCanvasState();
}

class _InnerCanvasState extends State<InnerCanvas> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final brightness = theme.brightness;
    final Color backgroundColor =
        widget.coreInfo.backgroundColor ?? InnerCanvas.defaultBackgroundColor;

    if (widget.coreInfo.pages.isEmpty) {
      return SizedBox(width: widget.width, height: widget.height);
    }

    final page = widget.coreInfo.pages[widget.pageIndex];

    final invert = isPageInverted(
      brightness,
      hasBackgroundImage: page.backgroundImage != null,
    );
    // Theme colors are made for dark pages, so undo that on light pages
    final invertColorScheme = brightness == .dark && !invert;
    final primaryColor = colorScheme.primary.withInversion(invertColorScheme);
    final secondaryColor = colorScheme.secondary.withInversion(
      invertColorScheme,
    );

    // Quill takes the cursor, selection and checkbox colors from the theme
    final quillTheme = invertColorScheme
        ? theme.copyWith(
            colorScheme: ColorScheme.light(
              primary: primaryColor,
              secondary: secondaryColor,
            ),
          )
        : theme;

    // The full-page editor is only for pages that already have text.
    // Other text goes into movable text boxes.
    final usesQuill =
        !page.quill.controller.document.isEmpty() ||
        page.quill.focusNode.hasFocus;

    final quillEditor = widget.coreInfo.pages.isNotEmpty
        ? QuillEditor(
            controller:
                widget.coreInfo.pages[widget.pageIndex].quill.controller,
            config: QuillEditorConfig(
              customStyles: SaberQuillStyles.get(
                invert: invert,
                secondary: secondaryColor,
                lineHeight: widget.coreInfo.lineHeight,
              ),
              scrollable: false,
              autoFocus: false,
              expands: true,
              placeholder: widget.textEditing && usesQuill
                  ? t.editor.quill.typeSomething
                  : null,
              showCursor: true,
              keyboardAppearance: invert ? .dark : .light,
              padding: .only(
                top: widget.coreInfo.lineHeight * 1.2,
                left: widget.coreInfo.lineHeight * 0.5,
                right: widget.coreInfo.lineHeight * 0.5,
                bottom: widget.coreInfo.lineHeight * 0.5,
              ),
              showCodeBlockLineNumbers: false,
            ),
            scrollController: ScrollController(),
            focusNode: widget.coreInfo.pages[widget.pageIndex].quill.focusNode,
          )
        : null;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: CanvasBackgroundPainter(
              invert: invert,
              backgroundColor: () {
                if (page.backgroundImage != null) {
                  return Colors.white;
                } else {
                  return backgroundColor;
                }
              }(),
              backgroundPattern: () {
                if (page.backgroundImage != null) {
                  return CanvasBackgroundPattern.none;
                } else {
                  return widget.coreInfo.backgroundPattern;
                }
              }(),
              lineHeight: widget.coreInfo.lineHeight,
              lineThickness: widget.coreInfo.lineThickness,
              primaryColor: primaryColor,
              secondaryColor: secondaryColor,
            ),
            foregroundPainter: CanvasPainter(
              repaint: widget.redrawPageListenable,
              invert: invert,
              strokes: page.strokes,
              strokesSnapshot: List.of(page.strokes),
              laserStrokes: page.laserStrokes,
              liveStrokeInProgress: widget.currentStroke != null,
              currentSelection: widget.currentSelection,
              primaryColor: primaryColor,
              page: page,
              currentScale: widget.currentScale,
              interactiveTapes: widget.interactiveTapes,
            ),
            isComplex: true,
            willChange: true,
            child: SizedBox(
              width: widget.width,
              height: widget.height,
              child: DeferredPointerHandler(
                child: Stack(
                  children: [
                    if (page.backgroundImage != null)
                      CanvasImage(
                        filePath: widget.coreInfo.filePath,
                        image: page.backgroundImage!,
                        pageSize: Size(widget.width, widget.height),
                        setAsBackground: null,
                        isBackground: true,
                        readOnly: true,
                      ),
                    Positioned(
                      top: 0,
                      left: 0,
                      width: widget.width,
                      height: widget.height,
                      child: IgnorePointer(
                        ignoring:
                            widget.coreInfo.readOnly ||
                            !widget.textEditing ||
                            !usesQuill,
                        child: Theme(
                          data: quillTheme,
                          // List bullets and numbers take the default text color
                          child: DefaultTextStyle.merge(
                            style: TextStyle(
                              color: invertColorScheme ? Colors.black : null,
                            ),
                            child: quillEditor ?? const SizedBox(),
                          ),
                        ),
                      ),
                    ),
                    for (int i = 0; i < page.images.length; i++)
                      CanvasImage(
                        filePath: widget.coreInfo.filePath,
                        image: page.images[i],
                        pageSize: Size(widget.width, widget.height),
                        setAsBackground: widget.setAsBackground,
                        readOnly:
                            widget.coreInfo.readOnly ||
                            !widget.currentToolIsSelect,
                        selected:
                            widget.currentSelection?.images.contains(
                              page.images[i],
                            ) ??
                            false,
                      ),
                    Positioned.fill(
                      child: TextBoxLayer(
                        page: page,
                        pageIndex: widget.pageIndex,
                        lineHeight: widget.coreInfo.lineHeight,
                        interactive:
                            widget.textEditing && !widget.coreInfo.readOnly,
                        invert: invert,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: CanvasLivePainter(
                  repaint: Listenable.merge([page, page.liveStrokeListenable]),
                  invert: invert,
                  currentStroke: widget.currentStroke,
                  currentSelection: widget.currentSelection,
                  primaryColor: primaryColor,
                  page: page,
                  showPageIndicator: widget.showPageIndicator,
                  pageIndex: widget.pageIndex,
                  totalPages: widget.coreInfo.pages.length,
                  currentScale: widget.currentScale,
                  defaultTextStyle: theme.textTheme.bodyMedium!,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
