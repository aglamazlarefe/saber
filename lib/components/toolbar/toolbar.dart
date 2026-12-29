import 'dart:io';

import 'package:collapsible/collapsible.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:keybinder/keybinder.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/theming/adaptive_icon.dart';
import 'package:saber/components/theming/dynamic_material_app.dart';
import 'package:saber/components/theming/uni_icon.dart';
import 'package:saber/components/toolbar/color_bar.dart';
import 'package:saber/components/toolbar/drag_handle.dart';
import 'package:saber/components/toolbar/editor_menu_button.dart';
import 'package:saber/components/toolbar/eraser_modal.dart';
import 'package:saber/components/toolbar/export_bar.dart';
import 'package:saber/components/toolbar/favourite_pen_button.dart';
import 'package:saber/components/toolbar/pen_modal.dart';
import 'package:saber/components/toolbar/selection_bar.dart';
import 'package:saber/components/toolbar/tape_modal.dart';
import 'package:saber/components/toolbar/tool_card.dart';
import 'package:saber/components/toolbar/tool_slots.dart';
import 'package:saber/components/toolbar/toolbar_button.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/editor/recent_colors.dart';
import 'package:saber/data/editor/tape_stroke.dart';
import 'package:saber/data/editor/tape_tool.dart';
import 'package:saber/data/extensions/color_extensions.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/tools/_tool.dart';
import 'package:saber/data/tools/eraser.dart';
import 'package:saber/data/tools/favourite_pen.dart';
import 'package:saber/data/tools/highlighter.dart';
import 'package:saber/data/tools/pen.dart';
import 'package:saber/data/tools/pencil.dart';
import 'package:saber/data/tools/select.dart';
import 'package:saber/data/tools/shape_pen.dart';
import 'package:saber/i18n/strings.g.dart';

class Toolbar extends StatefulWidget {
  const new({
    super.key,
    required this.readOnly,
    required this.invert,
    required this.setTool,
    required this.currentTool,
    required this.setColor,
    required this.recentColors,
    required this.quillFocus,
    required this.textEditing,
    required this.toggleTextEditing,
    required this.undo,
    required this.isUndoPossible,
    required this.redo,
    required this.isRedoPossible,
    required this.toggleFingerDrawing,
    required this.pickPhoto,
    required this.paste,
    required this.clearStrokes,
    required this.duplicateSelection,
    required this.deleteSelection,
    required this.exportAsSba,
    required this.exportAsPdf,
    required this.exportAsPng,
    this.tapeActions,
    this.addFlashcard,
  });

  final bool readOnly;

  /// Whether the current page is color inverted.
  final bool invert;

  final ValueChanged<Tool> setTool;
  final Tool currentTool;
  final ValueChanged<Color> setColor;
  final RecentColors recentColors;

  final ValueNotifier<QuillStruct?> quillFocus;
  final bool textEditing;
  final VoidCallback toggleTextEditing;

  final VoidCallback undo;
  final bool isUndoPossible;
  final VoidCallback redo;
  final bool isRedoPossible;

  final VoidCallback toggleFingerDrawing;

  final VoidCallback pickPhoto;

  final VoidCallback paste;

  final VoidCallback clearStrokes;
  final VoidCallback duplicateSelection;
  final VoidCallback deleteSelection;

  final Future Function(BuildContext)? exportAsSba;
  final Future Function(BuildContext)? exportAsPdf;
  final Future Function(BuildContext)? exportAsPng;

  final TapeActions? tapeActions;
  final VoidCallback? addFlashcard;

  @override
  State<Toolbar> createState() => ToolbarState();

  static const _buttonPadding = EdgeInsets.all(2);
}

class ToolbarState extends State<Toolbar> {
  ValueNotifier<bool> showExportOptions = ValueNotifier(false);
  ValueNotifier<bool> showColorOptions = ValueNotifier(false);

  /// The card that's open beside the toolbar.
  ToolOptions _card = .hide;
  final _cardController = OverlayPortalController();
  Offset _cardAnchor = .zero;
  final _barKey = GlobalKey();

  @override
  void initState() {
    _assignKeybindings();

    DynamicMaterialApp.addFullscreenListener(_setState);

    super.initState();
  }

  void _setState() => setState(_hideCard);

  @override
  void didUpdateWidget(Toolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // e.g. the stylus button switched to the eraser
    if (widget.readOnly || _card != _optionsFor(widget.currentTool)) {
      _card = .hide;
    }
  }

  static ToolOptions _optionsFor(Tool tool) => switch (tool.toolId) {
    .fountainPen || .ballpointPen || .brushPen || .feltTipPen => .pen,
    .pencil => .pencil,
    .highlighter => .highlighter,
    .shapePen => .shape,
    .eraser => .eraser,
    .select => .select,
    .tape => .tape,
    _ => .hide,
  };

  void _hideCard() {
    _card = .hide;
    if (_cardController.isShowing) _cardController.hide();
  }

  /// Opens or closes the card, next to the button at [buttonContext].
  void _toggleCard(BuildContext buttonContext, ToolOptions options) {
    if (_card == options) return setState(_hideCard);
    final button = buttonContext.findRenderObject()! as RenderBox;
    final bar = _barKey.currentContext!.findRenderObject()! as RenderBox;
    setState(() {
      _card = options;
      _cardAnchor = button.localToGlobal(
        button.size.center(.zero),
        ancestor: bar,
      );
      _cardController.show();
    });
  }

  /// Sets the color of the current pen or selection,
  /// keeping the opacity of the pen.
  void _setColor(Color color) {
    final tool = widget.currentTool;
    widget.setColor(
      tool is Pen && tool.supportsOpacity
          ? color.withValues(alpha: tool.color.a)
          : color,
    );
  }

  void _dock(AxisDirection edge) {
    if (edge == stows.editorToolbarAlignment.value) return;
    setState(_hideCard);
    stows.editorToolbarAlignment.value = edge;
    // The editor lays out the toolbar but doesn't listen to the pref,
    // so select the current tool again to rebuild it.
    final tool = widget.currentTool;
    widget.setTool(tool);
    // selecting the eraser twice toggles it off and back on
    if (tool is Eraser) widget.setTool(tool);
  }

  void _selectFavourite(FavouritePen favourite) {
    setState(_hideCard);
    widget.setTool(favourite.createPen());
    widget.setColor(favourite.color);
  }

  Keybinding? _ctrlF;
  Keybinding? _ctrlE;
  Keybinding? _ctrlC;
  Keybinding? _ctrlShiftS;
  Keybinding? _f11;
  Keybinding? _ctrlV;
  void _assignKeybindings() {
    _ctrlF = Keybinding([
      KeyCode.ctrl,
      KeyCode.from(LogicalKeyboardKey.keyF),
    ], inclusive: true);
    _ctrlE = Keybinding([
      KeyCode.ctrl,
      KeyCode.from(LogicalKeyboardKey.keyE),
    ], inclusive: true);
    _ctrlC = Keybinding([
      KeyCode.ctrl,
      KeyCode.from(LogicalKeyboardKey.keyC),
    ], inclusive: true);
    _ctrlShiftS = Keybinding([
      KeyCode.ctrl,
      KeyCode.shift,
      KeyCode.from(LogicalKeyboardKey.keyS),
    ], inclusive: true);
    _f11 = Keybinding([KeyCode.from(LogicalKeyboardKey.f11)], inclusive: true);
    _ctrlV = Keybinding([
      KeyCode.ctrl,
      KeyCode.from(LogicalKeyboardKey.keyV),
    ], inclusive: true);

    Keybinder.bind(_ctrlF!, widget.toggleFingerDrawing);
    Keybinder.bind(_ctrlE!, toggleEraser);
    Keybinder.bind(_ctrlC!, toggleColorOptions);
    Keybinder.bind(_ctrlShiftS!, toggleExportBar);
    Keybinder.bind(_f11!, toggleFullscreen);
    Keybinder.bind(_ctrlV!, widget.paste);
  }

  void _removeKeybindings() {
    if (_ctrlF != null) Keybinder.remove(_ctrlF!);
    if (_ctrlE != null) Keybinder.remove(_ctrlE!);
    if (_ctrlC != null) Keybinder.remove(_ctrlC!);
    if (_ctrlShiftS != null) Keybinder.remove(_ctrlShiftS!);
    if (_f11 != null) Keybinder.remove(_f11!);
    if (_ctrlV != null) Keybinder.remove(_ctrlV!);
  }

  void toggleEraser() {
    setState(_hideCard);
    widget.setTool(Eraser()); // this toggles eraser
  }

  void toggleColorOptions() {
    showColorOptions.value = !showColorOptions.value;
  }

  void toggleExportBar() {
    showExportOptions.value = !showExportOptions.value;
  }

  void toggleFullscreen() async {
    DynamicMaterialApp.setFullscreen(
      !DynamicMaterialApp.isFullscreen,
      updateSystem: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);

    final isToolbarVertical =
        stows.editorToolbarAlignment.value == .left ||
        stows.editorToolbarAlignment.value == .right;

    final bars = <Widget>[
      ValueListenableBuilder(
        valueListenable: showExportOptions,
        builder: (context, showExportOptions, child) {
          return Collapsible(
            axis: isToolbarVertical ? .horizontal : .vertical,
            maintainState: true,
            collapsed: !showExportOptions,
            child: child!,
          );
        },
        child: ExportBar(
          axis: isToolbarVertical ? .vertical : .horizontal,
          toggleExportBar: toggleExportBar,
          exportAsSba: widget.exportAsSba,
          exportAsPdf: widget.exportAsPdf,
          exportAsPng: widget.exportAsPng,
        ),
      ),
      ValueListenableBuilder(
        valueListenable: showColorOptions,
        builder: (context, showColorOptions, child) {
          return Collapsible(
            axis: isToolbarVertical ? .horizontal : .vertical,
            maintainState: true,
            collapsed: !showColorOptions,
            child: child!,
          );
        },
        child: ColorBar(
          axis: isToolbarVertical ? .vertical : .horizontal,
          setColor: _setColor,
          currentColor: _currentColor,
          recentColors: widget.recentColors,
          invert: widget.invert,
        ),
      ),
      ValueListenableBuilder(
        valueListenable: widget.quillFocus,
        builder: (context, quill, _) {
          final baseButtonStyle =
              IconButtonTheme.of(context).style ?? const ButtonStyle();

          final iconTheme = QuillIconTheme(
            iconButtonUnselectedData: IconButtonData(
              style: baseButtonStyle.copyWith(
                backgroundColor: WidgetStateProperty.all(Colors.transparent),
                foregroundColor: WidgetStateProperty.all(colorScheme.primary),
              ),
            ),
            iconButtonSelectedData: IconButtonData(
              style: baseButtonStyle.copyWith(
                backgroundColor: WidgetStateProperty.all(colorScheme.primary),
                foregroundColor: WidgetStateProperty.all(colorScheme.onPrimary),
              ),
            ),
          );
          return Collapsible(
            axis: isToolbarVertical ? .horizontal : .vertical,
            maintainState: false,
            collapsed: !widget.textEditing || quill == null,
            child: quill != null
                ? QuillSimpleToolbar(
                    controller: quill.controller,
                    config: QuillSimpleToolbarConfig(
                      axis: isToolbarVertical ? .vertical : .horizontal,
                      buttonOptions: QuillSimpleToolbarButtonOptions(
                        base: QuillToolbarBaseButtonOptions(
                          iconTheme: iconTheme,
                        ),
                      ),
                      // scrollable on Android and iOS
                      multiRowsDisplay: !Platform.isAndroid && !Platform.isIOS,
                      showUndo: false,
                      showRedo: false,
                      showFontSize: false,
                      showFontFamily: false,
                      showClearFormat: false,
                    ),
                  )
                : const SizedBox.shrink(),
          );
        },
      ),
      _buildMainBar(context, isToolbarVertical ? .vertical : .horizontal),
    ];

    return Flex(
      direction: isToolbarVertical ? .horizontal : .vertical,
      textDirection: switch (stows.editorToolbarAlignment.value) {
        .left => .rtl,
        .right => .ltr,
        _ => null,
      },
      verticalDirection: switch (stows.editorToolbarAlignment.value) {
        .down => .down,
        .up => .up,
        _ => .down,
      },
      children: bars,
    );
  }

  Color? get _currentColor => switch (widget.currentTool) {
    final Pen pen => pen.color,
    final Select select => select.getDominantStrokeColor(),
    _ => null,
  };

  Widget _buildMainBar(BuildContext context, Axis axis) {
    final vertical = axis == .vertical;
    final divider = vertical
        ? const SizedBox(width: 32, child: Divider(height: 9))
        : const SizedBox(height: 32, child: VerticalDivider(width: 9));
    final contextual = _buildContextual();
    final favourites = _buildFavourites();

    final bar = SingleChildScrollView(
      scrollDirection: axis,
      padding: const .all(4),
      child: Flex(
        direction: axis,
        mainAxisSize: .min,
        children: [
          ToolbarDragHandle(axis: axis, onDock: _dock),
          if (DynamicMaterialApp.isFullscreen) ...[
            EditorMenuButton(
              readOnly: widget.readOnly,
              currentTool: widget.currentTool,
              setTool: widget.setTool,
              toggleFingerDrawing: widget.toggleFingerDrawing,
              toggleExportBar: toggleExportBar,
              toggleFullscreen: toggleFullscreen,
              tapeActions: widget.tapeActions,
              addFlashcard: widget.addFlashcard,
            ),
            divider,
          ],
          ToolbarIconButton(
            tooltip: t.editor.toolbar.undo,
            enabled: !widget.readOnly && widget.isUndoPossible,
            onPressed: widget.undo,
            padding: Toolbar._buttonPadding,
            child: const AdaptiveIcon(
              icon: Icons.undo,
              cupertinoIcon: CupertinoIcons.arrow_uturn_left,
            ),
          ),
          ToolbarIconButton(
            tooltip: t.editor.toolbar.redo,
            enabled: !widget.readOnly && widget.isRedoPossible,
            onPressed: widget.redo,
            padding: Toolbar._buttonPadding,
            child: const AdaptiveIcon(
              icon: Icons.redo,
              cupertinoIcon: CupertinoIcons.arrow_uturn_right,
            ),
          ),
          divider,
          _toolButton(
            options: .pen,
            tool: () => Pen.currentPen,
            tooltip: Pen.currentPen.name,
            child: UniIcon(Pen.currentPen.icon, size: 16),
          ),
          _toolButton(
            options: .pencil,
            tool: () => Pencil.currentPencil,
            tooltip: t.editor.pens.pencil,
            child: const FaIcon(Pencil.pencilIcon, size: 16),
          ),
          _toolButton(
            options: .highlighter,
            tool: () => Highlighter.currentHighlighter,
            tooltip: t.editor.pens.highlighter,
            child: const FaIcon(Highlighter.highlighterIcon, size: 16),
          ),
          _toolButton(
            options: .eraser,
            tool: Eraser.new,
            tooltip: t.editor.toolbar.toggleEraser,
            child: const FaIcon(FontAwesomeIcons.eraser, size: 16),
          ),
          _toolButton(
            options: .select,
            tool: () => Select.currentSelect,
            tooltip: t.editor.toolbar.select,
            child: const Icon(CupertinoIcons.lasso),
          ),
          ToolbarIconButton(
            tooltip: t.editor.toolbar.text,
            selected: widget.textEditing,
            enabled: !widget.readOnly,
            onPressed: widget.toggleTextEditing,
            padding: Toolbar._buttonPadding,
            child: const AdaptiveIcon(
              icon: Icons.text_fields,
              cupertinoIcon: CupertinoIcons.text_cursor,
            ),
          ),
          _toolButton(
            options: .shape,
            tool: ShapePen.new,
            tooltip: t.editor.pens.shapePen,
            child: const FaIcon(ShapePen.shapePenIcon, size: 16),
          ),
          _toolButton(
            options: .tape,
            tool: () => TapeTool.currentTape,
            tooltip: t.editor.tape.tape,
            child: const FaIcon(TapeTool.tapeIcon, size: 16),
          ),
          ToolbarIconButton(
            tooltip: t.editor.toolbar.photo,
            enabled: !widget.readOnly,
            onPressed: widget.pickPhoto,
            padding: Toolbar._buttonPadding,
            child: const AdaptiveIcon(
              icon: Icons.photo,
              cupertinoIcon: CupertinoIcons.photo,
            ),
          ),
          if (Pen.straightLine && !widget.readOnly)
            ToolbarIconButton(
              key: const ValueKey('straight-line'),
              tooltip: t.editor.penOptions.straightLine,
              selected: true,
              onPressed: () => setState(() {
                _hideCard();
                Pen.straightLine = false;
              }),
              padding: Toolbar._buttonPadding,
              child: const Icon(Icons.straighten),
            ),
          if (favourites.isNotEmpty) ...[divider, ...favourites],
          if (contextual.isNotEmpty) ...[divider, ...contextual],
        ],
      ),
    );

    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _cardController,
      overlayChildBuilder: _buildCard,
      child: TapRegion(
        groupId: this,
        behavior: .opaque,
        child: Material(
          key: _barKey,
          color: ColorScheme.of(context).surfaceContainerLow,
          child: Align(
            alignment: vertical ? .topCenter : .center,
            widthFactor: vertical ? 1 : null,
            heightFactor: vertical ? null : 1,
            child: bar,
          ),
        ),
      ),
    );
  }

  Widget _toolButton({
    required ToolOptions options,
    required Tool Function() tool,
    required String tooltip,
    required Widget child,
  }) {
    final selected = _optionsFor(widget.currentTool) == options;
    return Builder(
      key: ValueKey('tool-${options.name}'),
      builder: (context) => ToolbarIconButton(
        tooltip: tooltip,
        selected: selected,
        enabled: !widget.readOnly,
        onPressed: () {
          if (selected) return _toggleCard(context, options);
          setState(_hideCard);
          widget.setTool(tool());
        },
        padding: Toolbar._buttonPadding,
        child: child,
      ),
    );
  }

  List<Widget> _buildFavourites() {
    if (widget.readOnly || !stows.showFavouritePens.value) return const [];
    final current = switch (widget.currentTool) {
      final Pen pen => FavouritePen.of(pen),
      _ => null,
    };
    return [
      for (final (i, favourite) in FavouritePen.all.indexed)
        Padding(
          padding: Toolbar._buttonPadding,
          child: FavouritePenButton(
            key: ValueKey('favourite-$i'),
            favourite: favourite,
            selected: favourite == current,
            invert: widget.invert,
            onPressed: () => _selectFavourite(favourite),
            onRemove: () => setState(() => FavouritePen.remove(favourite)),
          ),
        ),
    ];
  }

  /// The part of the toolbar that depends on the current tool.
  List<Widget> _buildContextual() {
    if (widget.readOnly) return const [];
    final options = _optionsFor(widget.currentTool);

    /// A slot that opens the card if it's already [selected].
    Widget slot({
      required String key,
      required String tooltip,
      required bool selected,
      required double diameter,
      Color? color,
      required VoidCallback apply,
    }) => Builder(
      key: ValueKey(key),
      builder: (context) => ToolSlot(
        tooltip: tooltip,
        selected: selected,
        diameter: diameter,
        color: color,
        onPressed: () {
          if (selected) return _toggleCard(context, options);
          apply();
        },
      ),
    );

    List<Widget> colors() {
      final current = _currentColor?.withAlpha(255).toARGB32();
      final slots = colorSlots(widget.recentColors, _currentColor);
      return [
        for (final (i, color) in slots.indexed)
          slot(
            key: 'color-$i',
            tooltip: ColorBar.findColorName(color),
            selected: color.toARGB32() == current,
            diameter: 24,
            color: color.withInversion(widget.invert),
            apply: () => _setColor(color),
          ),
      ];
    }

    switch (widget.currentTool) {
      case final Pen pen:
        final sizes = sizeSlots(switch (pen.toolId) {
          .highlighter => const [30, 50, 80],
          .pencil => const [3, 5, 9],
          _ => const [3, 5, 10],
        }, pen.options.size);
        return [
          for (final (i, size) in sizes.indexed)
            slot(
              key: 'thickness-$i',
              tooltip: '${t.editor.penOptions.size}: ${size.round()}',
              selected: size == pen.options.size,
              diameter: 6 + 6.0 * i,
              apply: () => setState(() => Highlighter.setSizeOf(pen, size)),
            ),
          ...colors(),
        ];
      case Eraser():
        final current = stows.lastEraserSize.value;
        return [
          for (final (i, size) in sizeSlots(const [5, 10, 25], current).indexed)
            slot(
              key: 'eraser-size-$i',
              tooltip: '${t.editor.penOptions.size}: ${size.round()}',
              selected: size == current,
              diameter: 10 + 8.0 * i,
              color: ColorScheme.of(context).outline,
              apply: () => setState(() => stows.lastEraserSize.value = size),
            ),
        ];
      case TapeTool():
        final current = stows.lastTapeThickness.value;
        return [
          for (final (i, size) in sizeSlots(const [
            25,
            40,
            80,
          ], current).indexed)
            slot(
              key: 'tape-thickness-$i',
              tooltip: '${t.editor.penOptions.size}: ${size.round()}',
              selected: size == current,
              diameter: 10 + 6.0 * i,
              apply: () => setState(() => stows.lastTapeThickness.value = size),
            ),
          for (final (i, color) in TapeTool.colors.indexed)
            slot(
              key: 'tape-color-$i',
              tooltip: t.editor.tape.color,
              selected: color.toARGB32() == stows.lastTapeColor.value,
              diameter: 24,
              color: color.withInversion(widget.invert),
              apply: () =>
                  setState(() => stows.lastTapeColor.value = color.toARGB32()),
            ),
        ];
      case Select(doneSelecting: true):
        return [
          ToolbarIconButton(
            tooltip: t.editor.selectionBar.duplicate,
            onPressed: widget.duplicateSelection,
            padding: Toolbar._buttonPadding,
            child: const AdaptiveIcon(
              icon: Icons.content_copy,
              cupertinoIcon: CupertinoIcons.doc_on_clipboard,
            ),
          ),
          ToolbarIconButton(
            tooltip: t.editor.selectionBar.delete,
            onPressed: widget.deleteSelection,
            padding: Toolbar._buttonPadding,
            child: const AdaptiveIcon(
              icon: Icons.delete,
              cupertinoIcon: CupertinoIcons.delete,
            ),
          ),
          // images alone can't be recolored
          if (_currentColor != null) ...colors(),
        ];
      default:
        return const [];
    }
  }

  Widget _buildCard(BuildContext context, OverlayChildLayoutInfo info) {
    if (_card == .hide) return const SizedBox.shrink();

    final colorBar = ColorBar(
      axis: .horizontal,
      wrap: true,
      setColor: _setColor,
      currentColor: _currentColor,
      recentColors: widget.recentColors,
      invert: widget.invert,
    );

    final (String title, Widget child) = switch (widget.currentTool) {
      final Pen pen => (
        pen.name,
        PenModal(
          pen: pen,
          setTool: widget.setTool,
          onChanged: () => setState(() {}),
          setColor: widget.setColor,
          invert: widget.invert,
          colorBar: colorBar,
        ),
      ),
      Eraser() => (
        t.editor.toolbar.eraser,
        EraserModal(
          onChanged: () => setState(() {}),
          clearStrokes: () {
            setState(_hideCard);
            widget.clearStrokes();
          },
        ),
      ),
      TapeTool() => (
        t.editor.tape.tape,
        TapeModal(
          onChanged: () => setState(() {}),
          invert: widget.invert,
          tapeActions: widget.tapeActions,
        ),
      ),
      Select(:final doneSelecting) => (
        t.editor.toolbar.select,
        Column(
          children: [
            if (doneSelecting) ...[
              SelectionBar(
                duplicateSelection: widget.duplicateSelection,
                deleteSelection: widget.deleteSelection,
              ),
              if (_currentColor != null) colorBar,
            ] else
              Text(t.editor.selectionBar.hint, textAlign: .center),
            SwitchListTile(
              contentPadding: .zero,
              title: Text(t.editor.lasso.selectImages),
              value: stows.lassoSelectImages.value,
              onChanged: (value) =>
                  setState(() => stows.lassoSelectImages.value = value),
            ),
          ],
        ),
      ),
      _ => ('', const SizedBox.shrink()),
    };

    return CustomSingleChildLayout(
      delegate: ToolCardLayoutDelegate(
        bar: MatrixUtils.transformRect(
          info.childPaintTransform,
          Offset.zero & info.childSize,
        ),
        anchor: _cardAnchor,
        side: switch (stows.editorToolbarAlignment.value) {
          .left => .right,
          .right => .left,
          .up => .down,
          .down => .up,
        },
        screenPadding:
            MediaQuery.paddingOf(context) + MediaQuery.viewInsetsOf(context),
      ),
      child: TapRegion(
        groupId: this,
        onTapOutside: (_) {
          // e.g. taps in the color picker dialog
          if (ModalRoute.of(this.context)?.isCurrent == false) return;
          setState(_hideCard);
        },
        child: ToolCard(title: title, child: child),
      ),
    );
  }

  @override
  void dispose() {
    DynamicMaterialApp.removeFullscreenListener(_setState);
    DynamicMaterialApp.setFullscreen(false, updateSystem: true);

    _removeKeybindings();
    super.dispose();
  }
}

enum ToolOptions { hide, pen, highlighter, pencil, shape, eraser, select, tape }
