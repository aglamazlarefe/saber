import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:collapsible/collapsible.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kDebugMode, setEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as flutter_quill;
import 'package:flutter_quill/quill_delta.dart' show Delta;
import 'package:go_router/go_router.dart';
import 'package:keybinder/keybinder.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:saber/components/canvas/_asset_cache.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/components/canvas/canvas.dart';
import 'package:saber/components/canvas/canvas_gesture_detector.dart';
import 'package:saber/components/canvas/canvas_image.dart';
import 'package:saber/components/canvas/image/editor_image.dart';
import 'package:saber/components/canvas/save_indicator.dart';
import 'package:saber/components/canvas/text_box/text_box_controller.dart';
import 'package:saber/components/canvas/text_box/text_box_controls.dart';
import 'package:saber/components/editor/convert_word_to_pdf.dart';
import 'package:saber/components/editor/navigation_panel.dart';
import 'package:saber/components/editor/read_only_banner.dart';
import 'package:saber/components/editor/tape_taps.dart';
import 'package:saber/components/theming/adaptive_alert_dialog.dart';
import 'package:saber/components/theming/adaptive_icon.dart';
import 'package:saber/components/theming/dynamic_material_app.dart';
import 'package:saber/components/theming/saber_theme.dart';
import 'package:saber/components/toolbar/editor_bottom_sheet.dart';
import 'package:saber/components/toolbar/editor_menu_button.dart';
import 'package:saber/components/toolbar/editor_page_manager.dart';
import 'package:saber/components/toolbar/toolbar.dart';
import 'package:saber/data/editor/dark_mode_inversion.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/editor_exporter.dart';
import 'package:saber/data/editor/editor_history.dart';
import 'package:saber/data/editor/note_cover.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/editor/page_bookmark.dart';
import 'package:saber/data/editor/pdf_outlines.dart';
import 'package:saber/data/editor/tape_stroke.dart';
import 'package:saber/data/editor/tape_tool.dart';
import 'package:saber/data/extensions/change_notifier_extensions.dart';
import 'package:saber/data/extensions/matrix4_extensions.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_compressor.dart';
import 'package:saber/data/file_manager/note_usage.dart';
import 'package:saber/data/import/pdf_pages.dart';
import 'package:saber/data/nextcloud/saber_syncer.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/routes.dart';
import 'package:saber/data/stylus_keys.dart';
import 'package:saber/data/tools/_tool.dart';
import 'package:saber/data/tools/eraser.dart';
import 'package:saber/data/tools/highlighter.dart';
import 'package:saber/data/tools/laser_pointer.dart';
import 'package:saber/data/tools/pen.dart';
import 'package:saber/data/tools/pencil.dart';
import 'package:saber/data/tools/select.dart';
import 'package:saber/data/tools/shape_pen.dart';
import 'package:saber/data/word_converter.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/flashcards/flashcard_dialog.dart';
import 'package:saber/pages/home/whiteboard.dart';
import 'package:sbn/change.dart';
import 'package:super_clipboard/super_clipboard.dart';

class const _PhotoInfo(final Uint8List bytes, final String extension);

class Editor extends StatefulWidget {
  new({
    super.key,
    String? path,
    this.customTitle,
    this.pdfPath,
    this.isNew = false,
    this.promptName = false,
    this.tabBar,
    this.initialViewport,
    this.jumpToPageIndex,
    this.tabListener,
  }) : initialPath = path != null
           ? Future.value(path)
           : FileManager.newFilePath('/'),
       needsNaming = path == null || promptName;

  final Future<String> initialPath;
  final bool needsNaming;

  final String? customTitle;
  final String? pdfPath;

  /// Whether the file doesn't exist yet and may be created by the first save.
  final bool isNew;

  /// Whether to ask for the name of the note as soon as it is opened.
  final bool promptName;

  /// Shown under the app bar, e.g. the tabs of open notes.
  final PreferredSizeWidget? tabBar;

  /// The scroll and zoom to show when the note is opened.
  final Matrix4? initialViewport;

  /// The page to show when the note is opened, whatever was shown last time.
  final int? jumpToPageIndex;

  /// Notified about changes that the tabs need to follow.
  final EditorTabListener? tabListener;

  /// The file extension used by the app.
  /// Files with this extension are
  /// encoded in BSON format.
  static const extension = '.sbn2';

  /// The old file extension used by the app.
  /// Files with this extension are
  /// encoded in JSON format.
  static const extensionOldJson = '.sbn';

  static const double gapBetweenPages = 16;

  /// Returns true if [path] belongs to a hidden file
  /// used by other functions of the app
  static bool isReservedPath(String path) {
    return _reservedFilePaths.any((regex) => regex.hasMatch(path));
  }

  static final _reservedFilePaths = <RegExp>[
    RegExp(RegExp.escape(Whiteboard.filePath)),
  ];

  /// Whether the platform can rasterize a pdf
  static var canRasterPdf = true;

  @override
  State<Editor> createState() => EditorState();
}

/// Called by an [Editor] that is shown in tabs.
abstract interface class EditorTabListener {
  /// The note was renamed or moved while it was open.
  void onNotePathChanged(String oldPath, String newPath);

  /// The current path of the note that was given to this editor.
  /// Renames from elsewhere (e.g. folder moves) are only seen here.
  String get currentPath;

  /// The editor is going away; [viewport] can be restored later.
  void onNoteLeft(String path, Matrix4 viewport);
}

class _PendingDraw {
  new(this.start, this.pressure);

  final ScaleStartDetails start;
  final double? pressure;
  final updates = <(ScaleUpdateDetails, double?)>[];
}

class EditorState extends State<Editor> {
  final log = Logger('EditorState');

  late final _placeholderCoreInfo = EditorCoreInfo.placeholder();
  late var coreInfo = _placeholderCoreInfo;

  /// The save that is currently being written, if any.
  Future<void>? _inFlightSave;

  /// Saves of editors that were closed. Notes are only loaded again once
  /// these are done, so a file is never read while it is still being written.
  static final _finalSaves = <Future<void>>{};

  static Future<void> waitForFinalSaves() => Future.wait(_finalSaves.toList());

  /// Covers are updated one after another, so an older one is never written
  /// last. They may still be updated after their editor was closed.
  static Future<void> _coverQueue = Future.value();

  /// Completes when the covers of closed notes are written too.
  static Future<void> waitForCovers() => _coverQueue;

  /// Saves started in one widget test can never finish in the next one.
  @visibleForTesting
  static void forgetFinalSavesForTest() {
    _finalSaves.clear();
    _coverQueue = Future.value();
  }

  /// [NoteCover.signature] of the note file and of its cover file.
  /// The cover's is null if it is missing or may be outdated.
  int? _savedSignature, _coverSignature;

  /// Whether [coreInfo] was disposed along with this editor.
  var _coreInfoDisposed = false;

  /// Whether the file has been written at least once, so it should exist.
  late bool _writtenOnce = !widget.isNew;
  bool get hasBeenWritten => _writtenOnce;

  /// The future of loading the note, including any PDF import.
  late final Future<void> _initFuture;

  /// Whether a stroke, eraser drag or selection drag is in progress.
  bool get _isBusy => _isDrawing || Pen.currentStroke != null;

  /// Makes the tabs' path the path of the note, in case it was moved elsewhere.
  void _syncPathFromTabs() {
    final path = widget.tabListener?.currentPath;
    if (path == null || path.isEmpty || path == coreInfo.filePath) return;
    coreInfo.assetCache.onNoteMoved(
      coreInfo.filePath + Editor.extension,
      path + Editor.extension,
    );
    coreInfo.filePath = path;
  }

  /// The scroll and zoom of this note, for restoring it later.
  Matrix4 get viewport => _transformationController.value.clone();

  final _canvasGestureDetectorKey = GlobalKey<CanvasGestureDetectorState>();
  final _transformationController = TransformationController();
  @visibleForTesting
  TransformationController get transformationControllerForTest =>
      _transformationController;
  double get scrollY {
    final transformation = _transformationController.value;
    final scale = transformation.approxScale;
    final translation = transformation.getTranslation();
    final gestureDetector = _canvasGestureDetectorKey.currentState;

    if (gestureDetector == null) {
      log.warning('scrollY: Could not find CanvasGestureDetectorState');
      return translation.y / scale;
    } else {
      final middle = gestureDetector.containerBounds.maxHeight / 2;
      return (translation.y - middle) / scale + middle;
    }
  }

  var history = EditorHistory();

  late bool needsNaming = widget.needsNaming && stows.editorPromptRename.value;

  late Tool _currentTool;
  Tool get currentTool => _currentTool;
  set currentTool(Tool tool) {
    if (tool != Tool.textEditing) textBoxes.finish();
    _currentTool = tool;
    if (tool is! Eraser) _lastNonEraserTool = tool;
    stows.lastTool.value = tool.toolId;
  }

  /// The pens are shared between editors,
  /// so give them this note's colors before they're shown or drawn with.
  void _applyNoteColors() => coreInfo.colors.applyTo([
    currentTool,
    Pen.currentPen,
    Pencil.currentPencil,
    Highlighter.currentHighlighter,
  ]);

  ValueNotifier<SavingState> savingState = ValueNotifier(SavingState.saved);
  Timer? _delayedSaveTimer;
  Timer? _watchServerTimer;

  // used to prevent accidentally drawing when pinch zooming
  var lastSeenPointerCount = 0;
  Timer? _lastSeenPointerCountTimer;

  ValueNotifier<QuillStruct?> quillFocus = ValueNotifier(null);

  late final textBoxes = TextBoxController(
    history: () => history,
    lineHeight: () => coreInfo.lineHeight,
    isReadOnly: () => coreInfo.readOnly,
    createPage: createPage,
    removeExcessPages: removeExcessPages,
    onChanged: () {
      if (!mounted) return;
      setState(() {});
      autosaveAfterDelay();
    },
    // hide the toolbar of the full-page text editor
    onEditingStarted: () => quillFocus.value = null,
  );

  /// The full-page text editor is only used by pages that already have text.
  void _focusQuillIfUsed(int pageIndex) {
    final quill = coreInfo.pages[pageIndex].quill;
    if (quill.controller.document.isEmpty()) {
      quillFocus.value = null;
    } else {
      quillFocus.value = quill..focusNode.requestFocus();
    }
  }

  /// The last non-Eraser [currentTool] value.
  late Tool _lastNonEraserTool = Pen.currentPen;

  /// If the stylus button is pressed, or was pressed, during the current draw gesture.
  ///
  /// For now, this also includes when an [PointerDeviceKind.inverseStylus] is
  /// used since the stylus rear-end and stylus button currently act the same.
  /// If we add customized button bindings, we may have to separate this again.
  var stylusButtonWasPressed = false;

  final _toolbarKey = GlobalKey<ToolbarState>();
  StreamSubscription<void>? _doubleTapSubscription;
  var _isDrawing = false;

  /// How long the pen must be held still to erase until it's lifted.
  static const holdToEraseDelay = Duration(milliseconds: 600);

  /// How far (in screen pixels) the pen may move while being held still.
  static const _holdToEraseSlop = 8.0;
  Timer? _holdToEraseTimer;
  Offset _drawStartFocalPoint = .zero;

  /// The tool to return to once the pen is lifted.
  Tool? _toolBeforeHold;

  void _onPenHeldStill() {
    final pen = currentTool;
    if (!mounted || !_isDrawing || dragPageIndex == null || pen is! Pen) return;

    pen.onDragEnd(); // discard the dot drawn so far
    // Not using the [currentTool] setter because this is only temporary
    _toolBeforeHold = pen;
    _currentTool = Eraser();
    HapticFeedback.selectionClick();
    coreInfo.pages[dragPageIndex!].redrawStrokes();
    setState(() {});
  }

  late final _tapeTaps = TapeTaps(
    tapeAt: (position) {
      final pageIndex = onWhichPageIsFocalPoint(position);
      if (pageIndex == null) return null;
      final page = coreInfo.pages[pageIndex];
      return page.tapeAt(page.renderBox!.globalToLocal(position));
    },
    // Not a change to the note, so it's neither undoable nor saved
    onTap: (tape) => _setTapesRevealed([tape], revealed: !tape.revealed),
    onHeld: () {
      if (_pendingDraw == null) return;
      _startPendingDraw();
      _holdToEraseTimer?.cancel();
      _onPenHeldStill();
    },
    holdDelay: holdToEraseDelay,
  );

  /// A draw gesture that started on a tape,
  /// waiting until it's clear that it isn't a tap on the tape.
  _PendingDraw? _pendingDraw;

  void _startPendingDraw() {
    final pending = _pendingDraw;
    if (pending == null) return;
    _pendingDraw = null;

    final pressure = currentPressure;
    currentPressure = pending.pressure;
    onDrawStart(pending.start);
    for (final (details, pressure) in pending.updates) {
      currentPressure = pressure;
      onDrawUpdate(details);
    }
    currentPressure = pressure;
  }

  void _discardPendingDraw() {
    _pendingDraw = null;
    // Nothing was drawn, so a following zoom has no accidental stroke to undo
    lastSeenPointerCount = 0;
    if (!stylusButtonWasPressed) return;
    stylusButtonWasPressed = false;
    if (currentTool is Eraser) {
      setState(() => currentTool = _lastNonEraserTool);
    }
  }

  void _setTapesRevealed(Iterable<TapeStroke> tapes, {required bool revealed}) {
    for (final tape in tapes) tape.revealed = revealed;
    for (final page in coreInfo.pages) {
      if (page.tapes.isNotEmpty) page.redrawStrokes();
    }
  }

  late final TapeActions _tapeActions = (
    hasTapes: () => coreInfo.pages.any((page) => page.tapes.isNotEmpty),
    setRevealed: ({required revealed}) => _setTapesRevealed(
      coreInfo.pages.expand((page) => page.tapes),
      revealed: revealed,
    ),
  );

  void _addFlashcard() {
    textBoxes.finish();
    showAddFlashcardDialog(
      context,
      notePath: coreInfo.filePath,
      pageIndex: currentPageIndex,
    );
  }

  /// Kept for as long as the note is open. See [_openNavigationPanel].
  PdfOutlines? _pdfOutlines;

  void _openNavigationPanel() {
    textBoxes.finish();
    final coreInfo = this.coreInfo;
    if (!identical(_pdfOutlines?.coreInfo, coreInfo)) {
      _pdfOutlines = PdfOutlines(coreInfo);
    }
    final currentPageIndex = this.currentPageIndex;
    showDialog<void>(
      context: context,
      builder: (context) => NavigationPanel(
        pages: coreInfo.pages,
        currentPageIndex: currentPageIndex,
        outlines: _pdfOutlines!,
        readOnly: coreInfo.readOnly,
        goToPage: _goToPage,
        setBookmark: _setBookmark,
      ),
    );
  }

  void _goToPage(int pageIndex) => CanvasGestureDetector.scrollToPage(
    pageIndex: pageIndex,
    pages: coreInfo.pages,
    screenWidth: MediaQuery.sizeOf(context).width,
    transformationController: _transformationController,
  );

  /// Shows a page as soon as the note is loaded.
  Future<void> jumpToPage(int pageIndex) async {
    try {
      await _initFuture;
    } catch (_) {
      return;
    }
    // The canvas restores the last scroll position in the first frame
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || coreInfo.pages.isEmpty) return;
    _goToPage(pageIndex.clamp(0, coreInfo.pages.length - 1));
  }

  void _setBookmark(EditorPage page, PageBookmark? bookmark) {
    if (coreInfo.readOnly || page.bookmark == bookmark) return;
    textBoxes.finish();
    setState(() {
      history.recordChange(
        HistoricBookmarkChange(
          page: page,
          before: page.bookmark,
          after: bookmark,
        ),
      );
      page.bookmark = bookmark;
    });
    autosaveAfterDelay();
  }

  void _toggleBookmark() {
    final page = coreInfo.pages[currentPageIndex];
    _setBookmark(page, page.bookmark == null ? const PageBookmark() : null);
  }

  /// The page shown as current in the last build, for the bookmark button.
  var _builtPageIndex = 0;

  int get _visiblePageIndex =>
      _canvasGestureDetectorKey.currentState == null ? 0 : currentPageIndex;

  /// The value of [_isCurrentPageInverted] in the last build.
  var _builtInverted = false;

  bool get _isCurrentPageInverted {
    final brightness = Theme.brightnessOf(context);
    if (!isPageInverted(brightness, hasBackgroundImage: false)) return false;

    final pages = coreInfo.pages;
    if (pages.isEmpty) return true;
    final pageIndex = _canvasGestureDetectorKey.currentState == null
        ? 0
        : currentPageIndex.clamp(0, pages.length - 1);
    return isPageInverted(
      brightness,
      hasBackgroundImage: pages[pageIndex].backgroundImage != null,
    );
  }

  /// Rebuilds the toolbar when scrolling between inverted and
  /// uninverted pages, and the bookmark button when changing pages.
  void _onScroll() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase == .persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _onScroll());
    } else if (_isCurrentPageInverted != _builtInverted ||
        _visiblePageIndex != _builtPageIndex) {
      setState(() {});
    }
  }

  void _onStylusDoubleTap() {
    if (!mounted || coreInfo.readOnly || _isDrawing) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;

    // The initial tool doesn't go through the [currentTool] setter
    if (currentTool is! Eraser) _lastNonEraserTool = currentTool;
    _toolbarKey.currentState?.toggleEraser();
  }

  @override
  void initState() {
    Pen.selectDefaultPen();
    _currentTool = Pen.currentPen;
    if (widget.initialViewport != null) {
      _transformationController.value = widget.initialViewport!.clone();
    }

    DynamicMaterialApp.addFullscreenListener(_setState);
    _transformationController.addListener(_onScroll);
    _doubleTapSubscription = StylusKeys.doubleTaps.listen(
      (_) => _onStylusDoubleTap(),
    );

    NoteCompressor.instance.editorOpened();
    _initFuture = _initAsync();
    if (widget.jumpToPageIndex case final pageIndex?) {
      unawaited(jumpToPage(pageIndex));
    }
    _assignKeybindings();
    // The system may close the app without warning once it's in the background
    _lifecycleListener = AppLifecycleListener(
      onInactive: _saveInBackground,
      onHide: _saveInBackground,
    );

    super.initState();
  }

  Future<void> _initAsync() async {
    final filePath = await widget.initialPath;
    // with tabs, a note can be opened again while it is still being saved
    if (widget.tabListener != null) await waitForFinalSaves();
    filenameTextEditingController.text = p.basename(filePath);

    if (needsNaming) {
      filenameTextEditingController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: filenameTextEditingController.text.length,
      );
    }

    await _loadCoreInfo(filePath);

    if (widget.pdfPath != null) {
      await importPdfFromFilePath(widget.pdfPath!);
    }
  }

  Future _loadCoreInfo(String filePath) async {
    textBoxes.finish();
    unawaited(NoteUsage.markOpened(filePath));
    coreInfo = await EditorCoreInfo.loadFromFilePath(filePath);
    if (coreInfo.readOnly) {
      log.info('Loaded file as read-only: ${coreInfo.readOnlyReason}');
    }

    _disposeHiddenPages();
    for (final (pageIndex, page) in coreInfo.pages.indexed) {
      // Older versions saved wrong indices after a page was inserted
      page.updatePageIndex(pageIndex);
      listenToQuillChanges(page.quill);
    }

    if (coreInfo.isEmpty) {
      createPage(-1);
    } else {
      for (final page in coreInfo.pages) {
        page.backgroundImage?.onMoveImage = onMoveImage;
        page.backgroundImage?.onDeleteImage = onDeleteImage;
        page.backgroundImage?.onMiscChange = _saveUnrecordedChange;
        for (final image in page.images) {
          image.onMoveImage = onMoveImage;
          image.onDeleteImage = onDeleteImage;
          image.onMiscChange = _saveUnrecordedChange;
        }
      }
    }

    if (currentTool == Tool.textEditing) {
      int pageIndex;
      if (coreInfo.initialPageIndex != null) {
        pageIndex = coreInfo.initialPageIndex!;
      } else {
        pageIndex = 0;
      }
      assert(pageIndex < coreInfo.pages.length);

      _focusQuillIfUsed(pageIndex);
    }

    _savedSignature = NoteCover.signature(coreInfo);
    _coverSignature = NoteCover.isOutdated(coreInfo.filePath + Editor.extension)
        ? null
        : _savedSignature;

    if (coreInfo.filePath == Whiteboard.filePath &&
        stows.autoClearWhiteboardOnExit.value &&
        Whiteboard.needsToAutoClearWhiteboard) {
      // clear whiteboard (and add to history)
      clearAllPages();

      // save cleared whiteboard
      await saveToFile();
      Whiteboard.needsToAutoClearWhiteboard = false;
    } else if (mounted) {
      setState(() {});
    }
  }

  void _setState() => setState(() {});

  late final AppLifecycleListener _lifecycleListener;
  void _saveInBackground() {
    if (_isBusy) return;
    if (savingState.value == .waitingToSave) {
      // failures are logged, and the note stays marked as unsaved
      unawaited(
        saveToFile().catchError((Object _) {}).then((_) => _updateCover()),
      );
    } else {
      unawaited(_updateCover());
    }
  }

  Keybinding? _ctrlZ, _ctrlY, _ctrlShiftZ;
  void _assignKeybindings() {
    _ctrlZ = Keybinding([
      KeyCode.ctrl,
      KeyCode.from(LogicalKeyboardKey.keyZ),
    ], inclusive: true);
    _ctrlY = Keybinding([
      KeyCode.ctrl,
      KeyCode.from(LogicalKeyboardKey.keyY),
    ], inclusive: true);
    _ctrlShiftZ = Keybinding([
      KeyCode.ctrl,
      KeyCode.shift,
      KeyCode.from(LogicalKeyboardKey.keyZ),
    ], inclusive: true);
    Keybinder.bind(_ctrlZ!, undo);
    Keybinder.bind(_ctrlY!, redo);
    Keybinder.bind(_ctrlShiftZ!, redo);
  }

  void _removeKeybindings() {
    if (_ctrlZ != null) Keybinder.remove(_ctrlZ!);
    if (_ctrlY != null) Keybinder.remove(_ctrlY!);
    if (_ctrlShiftZ != null) Keybinder.remove(_ctrlShiftZ!);
  }

  /// The blank pages that [removeExcessPages] took off the end of the note,
  /// with the one that comes first last. [createPage] brings them back, since
  /// the history may still refer to them.
  final _hiddenPages = <EditorPage>[];

  void _disposeHiddenPages() {
    for (final page in _hiddenPages) page.dispose();
    _hiddenPages.clear();
  }

  /// Creates pages until the given page index exists,
  /// plus an extra blank page
  void createPage(int pageIndex) => _createPages(pageIndex + 2);

  /// Creates pages until there are at least [count].
  void _createPages(int count) {
    while (coreInfo.pages.length < count) {
      if (_hiddenPages.isNotEmpty) {
        coreInfo.pages.add(_hiddenPages.removeLast());
        continue;
      }
      final page = EditorPage();
      coreInfo.pages.add(page);
      listenToQuillChanges(page.quill);
    }
  }

  /// Every [change] to the order of the pages goes through here,
  /// so that whatever is on a page knows its new index.
  void _changePages(void Function(List<EditorPage> pages) change) {
    final pages = coreInfo.pages;
    final select = Select.currentSelect;
    final selectedPage = select.doneSelecting
        ? pages.elementAtOrNull(select.selectResult.pageIndex)
        : null;

    change(pages);
    _createPages(1);
    for (final (i, page) in pages.indexed) page.updatePageIndex(i);

    if (selectedPage == null) return;
    final selectedIndex = pages.indexOf(selectedPage);
    if (selectedIndex == -1) return select.unselect();
    select.selectResult.pageIndex = selectedIndex;
    select.selectResult.pageIndexStart = selectedIndex;
  }

  /// Moves a page while keeping the page being read where it is on screen.
  void _movePage(int from, int to) {
    final pages = coreInfo.pages;
    final screenWidth = MediaQuery.sizeOf(context).width;
    double topOf(EditorPage page) => CanvasGestureDetector.getTopOfPage(
      pageIndex: pages.indexOf(page),
      pages: pages,
      screenWidth: screenWidth,
    );
    final reading = pages[currentPageIndex];
    final topBefore = topOf(reading);
    _changePages((pages) => pages.insert(to, pages.removeAt(from)));
    _transformationController.value = _transformationController.value.clone()
      ..translateByDouble(0, topBefore - topOf(reading), 0, 1);
  }

  void removeExcessPages() {
    bool removedAPage = false;

    // remove excess pages if all pages >= this one are empty
    for (int i = coreInfo.pages.length - 1; i >= 1; --i) {
      final thisPage = coreInfo.pages[i];
      final prevPage = coreInfo.pages[i - 1];
      if (thisPage.isEmpty && prevPage.isEmpty && thisPage.bookmark == null) {
        _hiddenPages.add(coreInfo.pages.removeAt(i));
        removedAPage = true;
      } else {
        break;
      }
    }

    if (removedAPage) {
      // scroll to the last page (only if we're below the last page)

      final scrollY = this.scrollY;
      late final topOfLastPage = -CanvasGestureDetector.getTopOfPage(
        pageIndex: coreInfo.pages.length - 1,
        pages: coreInfo.pages,
        screenWidth: MediaQuery.sizeOf(context).width,
      );
      final bottomOfLastPage = -CanvasGestureDetector.getTopOfPage(
        pageIndex: coreInfo.pages.length,
        pages: coreInfo.pages,
        screenWidth: MediaQuery.sizeOf(context).width,
      );

      if (scrollY < bottomOfLastPage) {
        _transformationController.value = Matrix4.translationValues(
          0,
          // Slight upwards offset so that the page is not flush with the top of the screen
          topOfLastPage + 50,
          0,
        );
      }
    }
  }

  void undo([Historic? historic]) {
    if (historic == null) {
      // the pages must not change under the pen
      if (_isDrawing || coreInfo.readOnly) return;
      textBoxes.finish();
      if (!history.canUndo) return;

      // if we disabled redo, re-enable it
      if (!history.canRedo) {
        // no redo is possible, so clear the redo stack
        history.clearRedo();
        // don't disable redoing anymore
        history.canRedo = true;
      }

      historic = history.undo();
    }

    switch (historic) {
      case (final HistoricAdd historic):
        for (final stroke in historic.strokes) {
          coreInfo.pages[stroke.pageIndex].strokes.remove(stroke);
        }
        for (final image in historic.images) {
          coreInfo.pages[image.pageIndex].images.remove(image);
        }
        for (final placed in historic.textBoxes) {
          _textBoxPage(
            placed.page,
            placed.pageIndex,
          ).setTextBox(placed.box.id, null);
        }
        removeExcessPages();

      case (final HistoricDelete historic):
        for (final stroke in historic.strokes) {
          createPage(stroke.pageIndex);
          coreInfo.pages[stroke.pageIndex].insertStroke(stroke);
        }
        for (final image in historic.images) {
          createPage(image.pageIndex);
          coreInfo.pages[image.pageIndex].images.add(image);
          image.newImage = true;
        }
        for (final placed in historic.textBoxes) {
          final page = _textBoxPage(placed.page, placed.pageIndex);
          page.setTextBox(placed.box.id, placed.box);
          createPage(coreInfo.pages.indexOf(page));
        }

      case (final HistoricReplace historic):
        for (final stroke in historic.toRemove) {
          coreInfo.pages[stroke.pageIndex].strokes.remove(stroke);
        }
        for (final insertion in historic.insertions) {
          if (insertion.strokes.isEmpty) continue;
          final pageIndex = insertion.strokes.first.pageIndex;
          createPage(pageIndex);
          final strokes = coreInfo.pages[pageIndex].strokes;
          strokes.insertAll(
            insertion.index.clamp(0, strokes.length),
            insertion.strokes,
          );
        }

      case (final HistoricPageDelete historic):
        // make sure we already have a (blank/otherwise) page at this index
        createPage(historic.pageIndex - 1);

        // insert the page at the correct index
        _changePages(
          (pages) => pages.insert(historic.pageIndex, historic.page),
        );

      case (final HistoricMultiplePageDelete historic):
        // make sure we already have a (blank/otherwise) page at this index
        createPage(historic.pageIndex - 1);

        // insert the pages at the correct index
        _changePages(
          (pages) => pages.insertAll(historic.pageIndex, historic.pages),
        );

      case (final HistoricPageInsert historic):
        // the page may have been removed for being empty
        _createPages(historic.pageIndex + 1);
        // remove the page at the given index
        _changePages((pages) => pages.removeAt(historic.pageIndex));

      case (final HistoricMultiplePageInsert historic):
        final end = historic.pageIndex + historic.pages.length;
        _createPages(end);
        // remove the pages at the given index
        _changePages((pages) => pages.removeRange(historic.pageIndex, end));

      case (final HistoricPageMove historic):
        _createPages(max(historic.from, historic.to) + 1);
        _movePage(historic.to, historic.from);

      case (final HistoricMove historic):
        // the page may have been removed for being empty
        _createPages(historic.prevPageIndex + 1);
        for (final stroke in historic.strokes) {
          stroke.shift(Offset(-historic.offset.left, -historic.offset.top));
          if (historic.pageIndex != historic.prevPageIndex) {
            moveStrokeToPage(
              stroke,
              historic.pageIndex,
              historic.prevPageIndex,
            );
          }
        }
        final select = Select.currentSelect;
        if (!setEquals(
              select.selectResult.strokes.toSet(),
              historic.strokes.toSet(),
            ) ||
            !setEquals(
              select.selectResult.images.toSet(),
              historic.images.toSet(),
            )) {
          // something else is selected
          select.unselect();
        } else if (select.doneSelecting) {
          select.selectResult.path = select.selectResult.path.shift(
            Offset(-historic.offset.left, -historic.offset.top),
          );
          if (historic.pageIndex != historic.prevPageIndex) {
            select.selectResult.pageIndexStart = historic.prevPageIndex;
            select.selectResult.pageIndex = historic.prevPageIndex;
          }
        }
        for (final image in historic.images) {
          image.dstRect = .fromLTRB(
            image.dstRect.left - historic.offset.left,
            image.dstRect.top - historic.offset.top,
            image.dstRect.right - historic.offset.right,
            image.dstRect.bottom - historic.offset.bottom,
          );
          if (historic.pageIndex != historic.prevPageIndex) {
            moveImageToPage(image, historic.pageIndex, historic.prevPageIndex);
          }
        }

      case (final HistoricQuillChange historic):
        _createPages(historic.pageIndex + 1);
        final flutter_quill.DocChange(:before, :change) = historic.quillChange;
        _replayText(historic.pageIndex, change.invert(before));

      case (final HistoricQuillReverseChange historic):
        _createPages(historic.pageIndex + 1);
        _replayText(historic.pageIndex, historic.quillChange.change);

      case (final HistoricTextBoxChange historic):
        final page = _textBoxPage(historic.page, historic.pageIndex);
        page.setTextBox(historic.id, historic.before);
        if (historic.before == null) {
          removeExcessPages();
        } else {
          createPage(coreInfo.pages.indexOf(page));
        }

      case (final HistoricBookmarkChange historic):
        historic.page.bookmark = historic.before;
        // bring the page back if it was removed for being empty
        while (_hiddenPages.contains(historic.page)) {
          _createPages(coreInfo.pages.length + 1);
        }

      case (final HistoricColorChange historic):
        for (final entry in historic.colorChanges.entries) {
          entry.key.color = entry.value.previous;
        }

      case (final HistoricBackgroundPatternChange historic):
        coreInfo.backgroundPattern = historic.change.previous;

      case (final HistoricBackgroundImageChange historic):
        createPage(historic.pageIndex);
        final page = coreInfo.pages[historic.pageIndex];
        page.backgroundImage = historic.before.background;
        page.images
          ..clear()
          ..addAll(historic.before.images);
    }

    if (historic is! HistoricMove) {
      Select.currentSelect.unselect();
    }

    // Strokes may have been changed in place
    for (final page in coreInfo.pages) page.redrawStrokes();
    if (mounted) setState(() {});

    autosaveAfterDelay();
  }

  /// The page that a text box in the history belongs to.
  /// [page] itself may have been removed for being empty.
  EditorPage _textBoxPage(EditorPage page, int pageIndex) {
    if (coreInfo.pages.contains(page)) return page;
    createPage(pageIndex);
    return coreInfo.pages[pageIndex];
  }

  /// Undoes or redoes a change of the text, like Quill's own undo would.
  void _replayText(int pageIndex, Delta delta) {
    final controller = coreInfo.pages[pageIndex].quill.controller;
    // silent, since this isn't a new change
    controller.document.compose(delta, .silent);
    // put the cursor at the end of the change
    var offset = 0;
    for (final op in delta.toList()) {
      if (!op.isDelete) offset += op.length!;
    }
    controller.updateSelection(.collapsed(offset: offset), .local);
  }

  void redo() {
    if (_isDrawing || coreInfo.readOnly) return;
    textBoxes.finish();
    if (!history.canRedo) return;
    final historic = history.redo();
    undo(historic.reverse());
  }

  int? onWhichPageIsFocalPoint(Offset focalPoint) {
    for (int i = 0; i < coreInfo.pages.length; ++i) {
      final renderBox = coreInfo.pages[i].renderBox;
      if (renderBox == null) continue;

      final pageBounds = Offset.zero & coreInfo.pages[i].size;
      if (pageBounds.contains(renderBox.globalToLocal(focalPoint))) {
        return i;
      }
    }
    return null;
  }

  /// The position of the previous draw gesture event.
  /// Used to move a selection.
  Offset previousPosition = .zero;

  /// Whether redo was possible before the current touch.
  var _wasRedoPossible = false;

  /// What the last touch recorded in the history, if anything.
  Historic? _touchChange;

  /// The total offset of the current move gesture.
  /// Used to record a move in the history.
  Offset moveOffset = .zero;

  var isHovering = true;
  int? dragPageIndex;
  PointerDeviceKind? currentPointerKind;
  double? currentPressure;
  bool isDrawGesture(ScaleStartDetails details) {
    if (coreInfo.readOnly) return false;

    CanvasImage.activeListener
        .notifyListenersPlease(); // un-select active image

    _lastSeenPointerCountTimer?.cancel();
    if (lastSeenPointerCount >= 2) {
      // was a zoom gesture, ignore
      lastSeenPointerCount = lastSeenPointerCount;
      return false;
    } else if (details.pointerCount >= 2) {
      // is a zoom gesture, remove accidental stroke
      final item = _touchChange;
      _touchChange = null;
      if (lastSeenPointerCount == 1 &&
          stows.editorFingerDrawing.value &&
          item != null &&
          history.removeLast(item)) {
        history.canRedo = _wasRedoPossible;
        undo(item);
      }
      lastSeenPointerCount = details.pointerCount;
      return false;
    } else {
      // is a stroke
      lastSeenPointerCount = details.pointerCount;
      _touchChange = null;
      _wasRedoPossible = history.canRedo;
    }

    if (currentTool == Tool.textEditing) return false;

    if (!stows.editorFingerDrawing.value &&
        currentPointerKind != .stylus &&
        currentPointerKind != .invertedStylus &&
        currentPressure == null) {
      log.fine('Non-stylus found, rejected stroke');
      return false;
    }

    dragPageIndex = onWhichPageIsFocalPoint(details.focalPoint);
    return dragPageIndex != null;
  }

  static const changePageThreshold = 50.0;

  void onDrawStart(ScaleStartDetails details) {
    _isDrawing = true;
    if (_tapeTaps.isPossible) {
      _pendingDraw = _PendingDraw(details, currentPressure);
      return;
    }

    final page = coreInfo.pages[dragPageIndex!];
    final position = page.renderBox!.globalToLocal(details.focalPoint);
    history.canRedo = false;
    _applyNoteColors();

    if (currentTool is Pen) {
      (currentTool as Pen).onDragStart(
        position,
        page,
        dragPageIndex!,
        currentPressure,
      );
      _drawStartFocalPoint = details.focalPoint;
      _holdToEraseTimer?.cancel();
      _holdToEraseTimer = Timer(holdToEraseDelay, _onPenHeldStill);
    } else if (currentTool is Eraser) {
      (currentTool as Eraser).erase(position, position, page.strokes);
      page.redrawStrokes();
    } else if (currentTool is Select) {
      final select = currentTool as Select;
      if (select.doneSelecting &&
          select.selectResult.pageIndex == dragPageIndex! &&
          select.selectResult.path.contains(position)) {
        // drag selection in onDrawUpdate
      } else {
        select.onDragStart(position, dragPageIndex!);
        history.canRedo = true; // selection doesn't affect history
      }
    } else if (currentTool is LaserPointer) {
      (currentTool as LaserPointer).onDragStart(position, page, dragPageIndex!);
    } else if (currentTool is TapeTool) {
      (currentTool as TapeTool).onDragStart(position, page, dragPageIndex!);
    }

    previousPosition = position;
    moveOffset = .zero;

    if (currentTool is! Select) {
      Select.currentSelect.unselect();
    }

    // setState to let canvas know about currentStroke
    setState(() {});
  }

  void onDrawUpdate(ScaleUpdateDetails details) {
    if (dragPageIndex == null) {
      return;
    }
    if (_pendingDraw case final pending?) {
      if (_tapeTaps.isPossible) {
        pending.updates.add((details, currentPressure));
        return;
      }
      _startPendingDraw();
    }
    final page = coreInfo.pages[dragPageIndex!];
    Offset position = page.renderBox!.globalToLocal(details.focalPoint);
    Offset offset = position - previousPosition;

    if ((details.focalPoint - _drawStartFocalPoint).distance >
        _holdToEraseSlop) {
      _holdToEraseTimer?.cancel();
    }

    if (currentTool is Pen) {
      (currentTool as Pen).onDragUpdate(position, currentPressure);
      page.redrawLiveStroke();
    } else if (currentTool is Eraser) {
      // Most of the drag is often over empty paper
      if ((currentTool as Eraser).erase(
        previousPosition,
        position,
        page.strokes,
      )) {
        page.redrawStrokes();
      }
    } else if (currentTool is Select) {
      final select = currentTool as Select;
      if (select.doneSelecting) {
        // Between -1 and 1
        int pageOffset = 0;
        if (position.dy > page.size.height + changePageThreshold) {
          // Selection is dragged past the bottom of the original page
          if (coreInfo.pages.length > select.selectResult.pageIndex + 1) {
            offset = Offset(
              offset.dx,
              offset.dy - (page.size.height + changePageThreshold),
            );
            pageOffset = 1;
          }
        } else if (position.dy < -changePageThreshold) {
          // Selection is dragged past the top of the original page
          if (select.selectResult.pageIndex > 0) {
            offset = Offset(
              offset.dx,
              offset.dy + (page.size.height + changePageThreshold),
            );
            pageOffset = -1;
          }
        }
        for (final stroke in select.selectResult.strokes) {
          stroke.shift(offset);
        }
        for (final image in select.selectResult.images) {
          image.dstRect = image.dstRect.shift(offset);
        }
        select.selectResult.path = select.selectResult.path.shift(offset);

        if (pageOffset != 0) {
          offset = position - previousPosition;
          selectionOffsetPage(select, pageOffset);
          dragPageIndex = onWhichPageIsFocalPoint(details.focalPoint);

          if (dragPageIndex == null) {
            return;
          }
          final pageNew = coreInfo.pages[dragPageIndex!];
          // Recalculate position according new drag page
          position = pageNew.renderBox!.globalToLocal(details.focalPoint);
          // Recalculate the offset as if the selection were always moving to one page. Important for undo/redo
          offset = Offset(
            offset.dx,
            offset.dy - pageOffset * (page.size.height + changePageThreshold),
          );
          pageNew.redrawStrokes();
        }
        page.redrawStrokes();
      } else {
        select.onDragUpdate(position);
        page.redrawLiveStroke();
      }
    } else if (currentTool is LaserPointer) {
      (currentTool as LaserPointer).onDragUpdate(position);
      page.redrawLiveStroke();
    } else if (currentTool is TapeTool) {
      (currentTool as TapeTool).onDragUpdate(position);
      page.redrawLiveStroke();
    }
    previousPosition = position;
    moveOffset += offset;
  }

  bool moveStrokeToPage(Stroke stroke, int pageIndexOrig, int pageIndexDest) {
    if (pageIndexOrig == pageIndexDest ||
        pageIndexOrig == -1 ||
        pageIndexDest == -1) {
      return false;
    }
    if (pageIndexOrig < 0 || pageIndexOrig > coreInfo.pages.length - 1) {
      return false;
    }
    if (pageIndexDest < 0 || pageIndexDest > coreInfo.pages.length - 1) {
      return false;
    }
    final pageOrig = coreInfo.pages[pageIndexOrig];
    final pageDest = coreInfo.pages[pageIndexDest];

    pageOrig.strokes.remove(stroke);
    stroke.pageIndex = pageIndexDest;
    stroke.page = pageDest;
    pageDest.insertStroke(stroke);
    return true;
  }

  bool moveImageToPage(
    EditorImage image,
    int pageIndexOrig,
    int pageIndexDest,
  ) {
    if (pageIndexOrig == pageIndexDest ||
        pageIndexOrig == -1 ||
        pageIndexDest == -1) {
      return false;
    }
    if (pageIndexOrig < 0 || pageIndexOrig > coreInfo.pages.length - 1) {
      return false;
    }
    if (pageIndexDest < 0 || pageIndexDest > coreInfo.pages.length - 1) {
      return false;
    }
    final pageOrig = coreInfo.pages[pageIndexOrig];
    final pageDest = coreInfo.pages[pageIndexDest];

    pageOrig.images.remove(image);
    image.pageIndex = pageIndexDest;
    pageDest.images.add(image);
    return true;
  }

  void selectionOffsetPage(Select select, int pageOffset) {
    final int oldPage = select.selectResult.pageIndex;
    final int newPage = select.selectResult.pageIndex + pageOffset;
    if (oldPage < 0 || oldPage > coreInfo.pages.length - 1) {
      return;
    }
    if (newPage < 0 || newPage > coreInfo.pages.length - 1) {
      return;
    }
    final strokes = select.selectResult.strokes;
    final images = select.selectResult.images;

    setState(() {
      for (final stroke in strokes) {
        moveStrokeToPage(stroke, oldPage, newPage);
      }
      for (final image in images) {
        moveImageToPage(image, oldPage, newPage);
      }
      select.selectResult.pageIndex += pageOffset;
    });
  }

  void onDrawEnd(ScaleEndDetails details) {
    _isDrawing = false;
    if (_pendingDraw != null) return _discardPendingDraw();
    _holdToEraseTimer?.cancel();
    final toolBeforeHold = _toolBeforeHold;
    _toolBeforeHold = null;
    if (dragPageIndex == null) {
      return;
    }
    final page = coreInfo.pages[dragPageIndex!];
    final previousChange = history.lastChange;
    final wasSelecting = currentTool is Select;
    bool shouldSave = true;
    setState(() {
      if (currentTool is Pen) {
        final newStroke = (currentTool as Pen).onDragEnd();
        if (newStroke == null) return;
        if (newStroke.isEmpty) return;

        if (stows.autoStraightenLines.value &&
            currentTool is! ShapePen &&
            newStroke.isStraightLine()) {
          newStroke.convertToLine();
        }

        createPage(newStroke.pageIndex);
        page.insertStroke(newStroke);
        history.recordChange(HistoricAdd(strokes: [newStroke], images: []));
      } else if (currentTool is Eraser) {
        final erased = (currentTool as Eraser).finish();
        if (toolBeforeHold != null) {
          stylusButtonWasPressed = false;
          currentTool = toolBeforeHold;
        } else if (stylusButtonWasPressed ||
            stows.disableEraserAfterUse.value) {
          // restore previous tool
          stylusButtonWasPressed = false;
          currentTool = _lastNonEraserTool;
        }
        if (erased == null) return;
        history.recordChange(erased);
        // not while dragging, since the page may be the one being erased
        removeExcessPages();
      } else if (currentTool is Select) {
        if (moveOffset == .zero) return;
        final select = currentTool as Select;
        if (select.doneSelecting) {
          history.recordChange(
            HistoricMove(
              pageIndex: select.selectResult.pageIndex,
              prevPageIndex: select.selectResult.pageIndexStart!,
              strokes: select.selectResult.strokes,
              images: select.selectResult.images,
              offset: .fromLTRB(
                moveOffset.dx,
                moveOffset.dy,
                moveOffset.dx,
                moveOffset.dy,
              ),
            ),
          );
          select.selectResult.pageIndexStart = select.selectResult.pageIndex;
        } else {
          shouldSave = false;
          select.onDragEnd(page.strokes, page.images);

          if (select.selectResult.isEmpty) {
            Select.currentSelect.unselect();
          }
        }
      } else if (currentTool is LaserPointer) {
        shouldSave = false;
        final newStroke = (currentTool as LaserPointer).onDragEnd(
          page.redrawStrokes,
          (Stroke stroke) {
            page.laserStrokes.remove(stroke);
          },
        );
        if (newStroke != null) page.laserStrokes.add(newStroke);
      } else if (currentTool is TapeTool) {
        final tape = (currentTool as TapeTool).onDragEnd();
        if (tape == null) {
          shouldSave = false;
          lastSeenPointerCount = 0; // see [_discardPendingDraw]
          return;
        }
        createPage(tape.pageIndex);
        page.insertStroke(tape);
        history.recordChange(HistoricAdd(strokes: [tape], images: []));
      }
    });

    if (identical(history.lastChange, previousChange)) {
      // see [onDrawStart]
      if (_wasRedoPossible) history.canRedo = true;
    } else if (!wasSelecting) {
      _touchChange = history.lastChange;
    }

    if (shouldSave) autosaveAfterDelay();
  }

  void onInteractionEnd(ScaleEndDetails details) {
    // reset after 1ms to keep track of the same gesture only
    _lastSeenPointerCountTimer?.cancel();
    _lastSeenPointerCountTimer = Timer(const Duration(milliseconds: 10), () {
      lastSeenPointerCount = 0;
    });
  }

  void updatePointerData(PointerDeviceKind kind, double? pressure) {
    currentPointerKind = kind;
    currentPressure = pressure;
  }

  void onHovering() {
    isHovering = true;
  }

  void onHoveringEnd() {
    isHovering = false;
  }

  void onStylusButtonChanged(bool buttonIsPressed) {
    stylusButtonWasPressed |= buttonIsPressed;

    if (!isHovering) return;
    if (buttonIsPressed) {
      // button pressed while hovering, switch to Eraser
      if (currentTool is! Eraser) {
        currentTool = Eraser();
      }
    } else {
      // button was released while hovering, switch back to non-Eraser
      if (currentTool is Eraser) {
        currentTool = _lastNonEraserTool;
      }
    }

    if (mounted) setState(() {});
  }

  void onMoveImage(EditorImage image, Rect offset) {
    history.recordChange(
      HistoricMove(
        pageIndex: image.pageIndex,
        prevPageIndex: image.pageIndex,
        strokes: [],
        images: [image],
        offset: offset,
      ),
    );
    // setState to update undo button
    setState(() {});
    autosaveAfterDelay();
  }

  void onDeleteImage(EditorImage image) {
    final page = coreInfo.pages[image.pageIndex];
    if (page.backgroundImage == image) {
      return _setBackgroundImage(page, null, page.images);
    }

    history.recordChange(HistoricDelete(strokes: [], images: [image]));
    setState(() {
      coreInfo.pages[image.pageIndex].images.remove(image);
    });
    autosaveAfterDelay();
  }

  /// Changes the background of the [page], and its other [images].
  void _setBackgroundImage(
    EditorPage page,
    EditorImage? background,
    Iterable<EditorImage> images,
  ) {
    final pageIndex = coreInfo.pages.indexOf(page);
    if (coreInfo.readOnly || pageIndex == -1) return;

    final change = HistoricBackgroundImageChange(
      pageIndex: pageIndex,
      before: (background: page.backgroundImage, images: page.images.toList()),
      after: (background: background, images: images.toList()),
    );
    // the new background may be selected
    Select.currentSelect.unselect();
    setState(() {
      page.backgroundImage = background;
      page.images
        ..clear()
        ..addAll(change.after.images);
      history.recordChange(change);
    });
    autosaveAfterDelay();
  }

  void listenToQuillChanges(QuillStruct quill) {
    // Text is undone with [history] instead. Quill's own history merges and
    // drops steps without telling, and its Ctrl+Z would undo a second change.
    quill.controller.document.history.ignoreChange = true;
    quill.changeSubscription?.cancel();
    quill.changeSubscription = quill.controller.changes.listen((event) {
      // the page may have moved since this was called
      final pageIndex = coreInfo.pages.indexWhere(
        (page) => identical(page.quill, quill),
      );
      if (pageIndex == -1) return;
      final undoRedoButtons = (history.canUndo, history.canRedo);
      _addQuillChangeToHistory(
        quill: quill,
        pageIndex: pageIndex,
        event: event,
      );
      createPage(pageIndex); // create empty last page
      if (undoRedoButtons != (history.canUndo, history.canRedo)) {
        setState(() {});
      }
      autosaveAfterDelay();
    });
    quill.focusNode.addListener(_onQuillFocusChange);
  }

  void _onQuillFocusChange() {
    for (final page in coreInfo.pages) {
      if (!page.quill.focusNode.hasFocus) continue;
      quillFocus.value = page.quill;
    }
  }

  void _addQuillChangeToHistory({
    required QuillStruct quill,
    required int pageIndex,
    required flutter_quill.DocChange event,
  }) {
    if (event.source == .silent) return; // see [_replayText]

    var flutter_quill.DocChange(:before, :change) = event;
    final last = history.lastChange;
    final clock = quill.controller.document.history;
    final now = DateTime.now().millisecondsSinceEpoch;
    HistoricQuillChange? previous;
    if (last is HistoricQuillChange &&
        last.pageIndex == pageIndex &&
        !history.canRedo &&
        now < clock.lastRecorded + clock.interval) {
      // Typed without a pause, so it's undone together with the last change
      previous = last;
      before = last.quillChange.before;
      change = last.quillChange.change.compose(change);
    } else {
      clock.lastRecorded = now;
    }

    if (before.compose(change) == before) {
      // e.g. a letter was typed and deleted, so there is nothing to undo
      if (previous != null) history.removeLast(previous);
      return;
    }
    history.recordOrReplace(
      previous,
      HistoricQuillChange(
        pageIndex: pageIndex,
        quillChange: flutter_quill.DocChange(before, change, event.source),
      ),
    );
  }

  /// Shows the version of this note that was just downloaded.
  @visibleForTesting
  Future<void> reload(String filePath) async {
    await _loadCoreInfo(filePath);
    // these refer to the pages, strokes and images of the previous version
    history = EditorHistory();
    Select.currentSelect.unselect();
    cancelAutosaveAndMarkSaved();
  }

  void _refreshCurrentNote() async {
    if (coreInfo.readOnlyReason != .watchingServer) return;
    if (!stows.loggedIn) return;
    // don't replace changes that aren't on disk yet
    if (!history.isCurrentStateSaved || _inFlightSave != null) return;

    final relativeFilePath = coreInfo.filePath;
    assert(relativeFilePath.isNotEmpty, 'Cannot refresh unnamed file');
    final syncFile = await SaberSyncFile.relative(
      relativeFilePath + Editor.extension,
    );

    final bestFile = await SaberSyncInterface.getBestFile(
      syncFile,
      onLocalFileNotFound: .local,
      onEqualFiles: .local,
      preferCache: false,
    );
    if (bestFile != .remote) return;

    late final StreamSubscription<SaberSyncFile> subscription;
    void listener(SaberSyncFile transferred) {
      if (transferred != syncFile) return;
      subscription.cancel();
      bool isWatching() => mounted && _watchServerTimer != null;
      // The note may have been changed if it's not being watched anymore
      if (!isWatching() && (!mounted || !history.isCurrentStateSaved)) return;
      reload(relativeFilePath).then((_) {
        if (isWatching()) coreInfo.readOnlyReason ??= .watchingServer;
      });
    }

    subscription = syncer.downloader.transferStream.listen(listener);

    await syncer.downloader.enqueue(syncFile: syncFile);
    syncer.downloader.bringToFront(syncFile);
  }

  void autosaveAfterDelay() {
    if (history.isCurrentStateSaved) return cancelAutosaveAndMarkSaved();

    late final void Function() callback;

    void startTimer() {
      _delayedSaveTimer?.cancel();
      if (stows.autosaveDelay.value < 0) return;
      _delayedSaveTimer = Timer(
        Duration(milliseconds: stows.autosaveDelay.value),
        callback,
      );
    }

    callback = () {
      if (Pen.currentStroke != null) {
        // don't save yet if the pen is currently drawing
        startTimer();
        return;
      }
      saveToFile();
    };

    savingState.value = .waitingToSave;
    startTimer();
  }

  /// Like [autosaveAfterDelay], for changes that aren't in the [history].
  void _saveUnrecordedChange() {
    if (coreInfo.readOnly) return;
    history.markUnrecordedChange();
    autosaveAfterDelay();
  }

  void cancelAutosaveAndMarkSaved() {
    _delayedSaveTimer?.cancel();
    savingState.value = .saved;
    history.markLastChangeAsSaved();
  }

  /// Saves the note. If a save is already being written, waits for that one.
  Future<void> saveToFile() {
    if (coreInfo.readOnly) return Future.value();
    return _inFlightSave ??= _saveToFileNow().whenComplete(
      () => _inFlightSave = null,
    );
  }

  /// Whether the note at [path] is on disk, including the old `.sbn` format.
  static bool noteFileExists(String path) {
    return FileManager.getFile(path + Editor.extension).existsSync() ||
        FileManager.getFile(path + Editor.extensionOldJson).existsSync();
  }

  /// Waits until no stroke or drag is in progress. Returns false if one is
  /// still going after a few seconds.
  Future<bool> _waitUntilIdle() async {
    for (var i = 0; i < 100 && _isBusy; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return !_isBusy;
  }

  /// Saves everything before this note is left for another tab.
  /// Returns false if the note could not be saved; it must then stay open.
  Future<bool> flushForSwitch() async {
    try {
      // The initial load or a PDF import must finish first.
      // Until then the placeholder is shown, which is read-only.
      // If it failed, the note must still be possible to leave.
      await _initFuture.catchError(
        (Object e) => log.severe('Failed to open the note: $e', e),
      );
      if (coreInfo.readOnly) return true;
      textBoxes.finish();
      if (!await _waitUntilIdle()) return false;

      _renameTimer?.cancel();
      await _renameFileNow();

      for (var attempt = 0; attempt < 3; attempt++) {
        if (!await _waitUntilIdle()) return false;
        await _inFlightSave;
        if (!history.isCurrentStateSaved) {
          // force a write, even if the save state says nothing has changed
          if (savingState.value == .saved) savingState.value = .waitingToSave;
          await saveToFile();
        }
        // checked again right before returning, with no await in between
        if (history.isCurrentStateSaved && _inFlightSave == null && !_isBusy) {
          // started now so that it's soon ready, but not waited for
          unawaited(_updateCover());
          return true;
        }
      }
      return false;
    } catch (e, st) {
      log.severe('Failed to save before switching: $e', e, st);
      return false;
    }
  }

  Future<void> _saveToFileNow() async {
    _syncPathFromTabs();
    switch (savingState.value) {
      case .saved:
        // avoid saving if nothing has changed
        return;
      case .saving:
        // avoid saving if already saving
        log.warning('saveToFile() called while already saving');
        return;
      case .waitingToSave:
        // continue
        _delayedSaveTimer?.cancel();
        savingState.value = .saving;
    }
    if (history.isCurrentStateSaved) return cancelAutosaveAndMarkSaved();

    await _renameFileNow();

    // text may be typed while the file is being written
    final savedState = history.currentState;
    final filePath = coreInfo.filePath + Editor.extension;
    final Uint8List bson;
    final OrderedAssetCache assets;
    final signature = NoteCover.signature(coreInfo);
    coreInfo.assetCache.allowRemovingAssets = false;
    try {
      (bson, assets) = coreInfo.saveToBinary(
        currentPageIndex: currentPageIndex,
        keepAssetIndices: true,
      );
    } finally {
      coreInfo.assetCache.allowRemovingAssets = true;
    }
    try {
      // The assets come first, so that the note never refers to missing ones
      await coreInfo.assetCache.writeAssets(assets, filePath);
      await FileManager.writeFile(filePath, bson, awaitWrite: true);
      await FileManager.removeUnusedAssets(filePath, numAssets: assets.length);
      history.markAsSaved(savedState);
      _savedSignature = signature;
      _writtenOnce = true;
      if (history.isCurrentStateSaved) {
        savingState.value = .saved;
      } else if (mounted) {
        autosaveAfterDelay();
      }
    } catch (e, st) {
      log.severe('Failed to save file: $e', e, st);
      savingState.value = .waitingToSave;
      if (kDebugMode) rethrow;
      return;
    }

    // Later changes only reach the cover when the note is left
    if (!NoteCover.fileOf(filePath).existsSync()) unawaited(_updateCover());
  }

  /// Renders the cover if the saved note looks different by now.
  /// Never throws, and works without the widget until [coreInfo] is disposed.
  Future<void> _updateCover() => _coverQueue = _coverQueue.then((_) async {
    try {
      await _updateCoverNow();
    } catch (e, st) {
      log.warning('Failed to update the cover: $e', e, st);
    }
  });

  Future<void> _updateCoverNow() async {
    if (_coreInfoDisposed || coreInfo.readOnly) return;

    /// Null if the note was moved or deleted, or never written.
    String? findNote() {
      _syncPathFromTabs();
      final path = coreInfo.filePath + Editor.extension;
      return FileManager.getFile(path).existsSync() ? path : null;
    }

    var notePath = findNote();
    if (notePath == null) return;

    final coverFile = NoteCover.fileOf(notePath);
    if (_savedSignature == _coverSignature && coverFile.existsSync()) {
      // only other pages were saved, so it must not look outdated later
      if (NoteCover.isOutdated(notePath)) {
        await coverFile.setLastModified(DateTime.now());
      }
      return;
    }

    final signature = NoteCover.signature(coreInfo);
    final cover = await NoteCover.render(coreInfo);
    notePath = findNote();
    if (notePath == null) return;
    await FileManager.writeFile('$notePath.p', cover, awaitWrite: true);
    _coverSignature = signature;
  }

  late final _filenameFormKey = GlobalKey<FormState>();
  late final filenameTextEditingController = TextEditingController();
  Timer? _renameTimer;
  void renameFile([String? _]) {
    _renameTimer?.cancel();
    _renameTimer = Timer(const Duration(seconds: 5), _renameFileNow);
  }

  Future<void> _renameFileNow() async {
    _syncPathFromTabs();
    final newName = filenameTextEditingController.text.trim();
    if (newName == coreInfo.fileName) return;

    if (_filenameFormKey.currentState?.validate() ??
        _validateFilenameTextField(newName) == null) {
      final oldPath = coreInfo.filePath;
      coreInfo.filePath = await FileManager.moveFile(
        coreInfo.filePath + Editor.extension,
        newName.trim() + Editor.extension,
      );
      coreInfo.filePath = coreInfo.filePath.substring(
        0,
        coreInfo.filePath.lastIndexOf(Editor.extension),
      );
      coreInfo.assetCache.onNoteMoved(
        oldPath + Editor.extension,
        coreInfo.filePath + Editor.extension,
      );
      needsNaming = false;
      widget.tabListener?.onNotePathChanged(oldPath, coreInfo.filePath);
    }

    final actualName = coreInfo.fileName;
    if (actualName != newName) {
      // update text field if renamed differently
      filenameTextEditingController.value = filenameTextEditingController.value
          .copyWith(
            text: actualName,
            selection: TextSelection.fromPosition(
              TextPosition(offset: actualName.length),
            ),
            composing: TextRange.empty,
          );
    }
  }

  String? _validateFilenameTextField(String? newName) {
    if (newName == null) return null;
    return FileManager.validateFilename(newName);
  }

  /// Prompts the user to pick photos from their device.
  /// Returns the number of photos picked.
  ///
  /// If [photoInfos] is provided, it will be used instead of the file picker.
  Future<int> _pickPhotos([List<_PhotoInfo>? photoInfos]) async {
    if (coreInfo.readOnly) return 0;

    final currentPageIndex = this.currentPageIndex;

    photoInfos ??= await _pickPhotosWithFilePicker();
    if (photoInfos.isEmpty) return 0;

    /// Some Android platforms allow selecting a pdf here.
    /// Tell user to use the Import PDF function instead.
    var triedToPickPdf = false;

    final images = <EditorImage>[];
    for (final _PhotoInfo photoInfo in photoInfos) {
      if (photoInfo.extension.toLowerCase() == '.pdf') {
        triedToPickPdf = true;
        continue;
      } else if (photoInfo.extension.toLowerCase() == '.svg') {
        images.add(
          SvgEditorImage(
            id: coreInfo.nextImageId++,
            svgString: utf8.decode(photoInfo.bytes),
            svgFile: null,
            pageIndex: currentPageIndex,
            pageSize: coreInfo.pages[currentPageIndex].size,
            onMoveImage: onMoveImage,
            onDeleteImage: onDeleteImage,
            onMiscChange: _saveUnrecordedChange,
            onLoad: () => setState(() {}),
            assetCache: coreInfo.assetCache,
          ),
        );
      } else {
        images.add(
          PngEditorImage(
            id: coreInfo.nextImageId++,
            extension: photoInfo.extension,
            imageProvider: MemoryImage(photoInfo.bytes),
            pageIndex: currentPageIndex,
            pageSize: coreInfo.pages[currentPageIndex].size,
            onMoveImage: onMoveImage,
            onDeleteImage: onDeleteImage,
            onMiscChange: _saveUnrecordedChange,
            onLoad: () => setState(() {}),
            assetCache: coreInfo.assetCache,
          ),
        );
      }
    }

    if (images.isNotEmpty) {
      // use the Select tool so that the user can move the new image
      currentTool = Select.currentSelect;

      history.recordChange(HistoricAdd(strokes: const [], images: images));
      createPage(currentPageIndex);
      coreInfo.pages[currentPageIndex].images.addAll(images);
      autosaveAfterDelay();
    }

    if (triedToPickPdf && mounted) {
      await showDialog(
        context: context,
        builder: (context) => AdaptiveAlertDialog(
          title: Text(t.editor.photoPdfError.title),
          content: Text(t.editor.photoPdfError.message),
          actions: [
            CupertinoDialogAction(
              child: Text(t.common.done),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      );
    }

    return images.length;
  }

  Future<List<_PhotoInfo>> _pickPhotosWithFilePicker() async {
    final List<PlatformFile> files = await FilePicker.pickFiles(
      type: FileType.custom,
      // Taken from
      // https://github.com/brendan-duncan/image/blob/main/doc/formats.md
      // (plus .svg)
      allowedExtensions: [
        'jpg',
        'jpeg',
        'png',
        'gif',
        'tiff',
        'bmp',
        'tga',
        'ico',
        'pvrtc',
        'svg',
        'webp',
        'psd',
        'exr',
      ],
    );
    if (files.isEmpty) return const [];

    return Future.wait([
      for (final file in files)
        () async {
          final extension = p.extension(file.path ?? file.name);
          if (extension.isEmpty) return null;
          final bytes = await file.readAsBytes();
          return _PhotoInfo(bytes, extension);
        }(),
    ]).then((list) => list.nonNulls.toList());
  }

  /// Prompts the user to pick a PDF to import.
  /// Returns whether a PDF was picked.
  Future<bool> importPdf() async {
    if (coreInfo.readOnly) return false;
    if (!Editor.canRasterPdf) return false;

    final isWordSupported = WordConverter.instance.isSupported;
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: [
        'pdf',
        if (isWordSupported) ...['doc', 'docx'],
      ],
    );
    if (file == null) return false;

    var path = file.path!;
    if (isWordSupported && WordConverter.isWordFile(path)) {
      if (!mounted) return false;
      final pdfPath = await convertWordToPdf(
        context,
        path,
        fileName: file.name,
      );
      // the editor may have been closed or locked while converting
      if (pdfPath == null || !mounted || coreInfo.readOnly) return false;
      path = pdfPath;
    }

    return importPdfFromFilePath(path);
  }

  Future<bool> importPdfFromFilePath(String path) async {
    final pdfDocument = await coreInfo.assetCache.pdfDocumentCache.load(path);
    if (pdfDocument.pages.isEmpty) {
      return false;
    }

    textBoxes.finish();
    // insert before the empty page
    final startPageIndex = coreInfo.pages.length - 1;
    late final List<EditorPage> newPages;
    _changePages(
      (_) => newPages = insertPdfPages(
        coreInfo,
        pdfDocument,
        path,
        onMoveImage: onMoveImage,
        onDeleteImage: onDeleteImage,
        onMiscChange: _saveUnrecordedChange,
        onLoad: () => setState(() {}),
      ),
    );
    for (final page in newPages) listenToQuillChanges(page.quill);

    history.recordChange(
      HistoricMultiplePageInsert(pageIndex: startPageIndex, pages: newPages),
    );

    if (mounted) setState(() {});

    autosaveAfterDelay();

    return true;
  }

  Future paste() async {
    /// Maps image formats to their file extension.
    const Map<SimpleFileFormat, String> formats = {
      Formats.jpeg: '.jpeg',
      Formats.png: '.png',
      Formats.gif: '.gif',
      Formats.tiff: '.tiff',
      Formats.bmp: '.bmp',
      Formats.ico: '.ico',
      Formats.svg: '.svg',
      Formats.webp: '.webp',
    };

    final reader = await SystemClipboard.instance?.read();
    if (reader == null) return;

    final List<_PhotoInfo> photoInfos = [];
    final List<ReadProgress> progresses = [];

    for (final format in formats.keys) {
      if (!reader.canProvide(format)) continue;
      final progress = reader.getFile(format, (file) async {
        final builder = BytesBuilder(copy: false);
        await for (final chunk in file.getStream()) {
          builder.add(chunk);
        }

        final bytes = builder.takeBytes();
        if (bytes.isEmpty) {
          log.warning('Pasted empty file: $file (${formats[format]})');
          return;
        }

        final String extension;
        if (file.fileName != null) {
          extension = file.fileName!.substring(file.fileName!.lastIndexOf('.'));
        } else {
          extension = formats[format]!;
        }

        photoInfos.add(_PhotoInfo(bytes, extension));
      });
      if (progress != null) progresses.add(progress);
    }

    while (progresses.isNotEmpty) {
      progresses.removeWhere((progress) => progress.fraction.value == 1);
      await Future.delayed(const Duration(milliseconds: 50));
    }

    await _pickPhotos(photoInfos);
  }

  Future exportAsPdf(BuildContext context) async {
    final pdf = await EditorExporter.generatePdf(coreInfo, context);
    final bytes = await pdf.save();
    if (!context.mounted) return;
    await FileManager.exportFile(
      '${coreInfo.fileName}.pdf',
      bytes,
      context: context,
    );
  }

  /// Exports the current note as an SBA (Saber Archive) file.
  Future exportAsSba(BuildContext context) async {
    final sba = await coreInfo.saveToSba(currentPageIndex: currentPageIndex);
    if (!context.mounted) return;
    await FileManager.exportFile(
      '${coreInfo.fileName}.sba',
      Uint8List.fromList(sba),
      context: context,
    );
  }

  /// Exports the current page as a PNG image file.
  ///
  /// This captures the canvas natively via [EditorExporter.screenshotPage],
  /// which guarantees the correct background color and omits UI elements
  /// like selection bounds or the text cursor. It computes a dynamic [pixelRatio]
  /// to ensure high quality while averting Out-Of-Memory exceptions on large canvases.
  Future exportAsPng(BuildContext context) async {
    final page = coreInfo.pages[currentPageIndex];

    const maxRasterizableSize = 3000.0;
    var targetPixelRatio = maxRasterizableSize / page.size.longestSide;
    if (targetPixelRatio > 1) targetPixelRatio = 1;

    try {
      final image = await EditorExporter.screenshotPage(
        coreInfo: coreInfo,
        pageIndex: currentPageIndex,
        rasterizeAllStrokes: true,
        pixelRatio: targetPixelRatio,
      );
      final pngBytes = await image.toByteData(format: .png);
      image.dispose();

      if (!context.mounted) return;
      await FileManager.exportFile(
        '${coreInfo.fileName}_page_${currentPageIndex + 1}.png',
        pngBytes!.buffer.asUint8List(),
        isImage: true,
        context: context,
      );
    } catch (e, st) {
      log.severe('Failed to export PNG', e, st);
    }
  }

  void _setTool(Tool tool) {
    if (tool is Eraser && currentTool is Eraser) {
      // setTool(Eraser) is a special case to toggle the eraser on/off
      tool = _lastNonEraserTool;
    }

    currentTool = tool;

    if (tool is Highlighter) {
      Highlighter.currentHighlighter = tool;
    } else if (tool is Pencil) {
      Pencil.currentPencil = tool;
    } else if (tool is Pen && tool is! ShapePen) {
      // the shape pen has its own button, so keep the writing pen
      Pen.currentPen = tool;
    }

    if (mounted) setState(() {});
  }

  void _toggleFingerDrawing() {
    stows.editorFingerDrawing.value = !stows.editorFingerDrawing.value;
    lastSeenPointerCount = 0;
  }

  @override
  Widget build(BuildContext context) {
    _applyNoteColors();

    final colorScheme = ColorScheme.of(context);
    final platform = Theme.of(context).platform;
    _builtPageIndex = _visiblePageIndex;
    final isBookmarked =
        coreInfo.pages.elementAtOrNull(_builtPageIndex)?.bookmark != null;
    final isToolbarVertical =
        stows.editorToolbarAlignment.value == .left ||
        stows.editorToolbarAlignment.value == .right;

    final Widget canvasView = CanvasGestureDetector(
      key: _canvasGestureDetectorKey,
      filePath: coreInfo.filePath,
      isDrawGesture: isDrawGesture,
      onInteractionEnd: onInteractionEnd,
      onDrawStart: onDrawStart,
      onDrawUpdate: onDrawUpdate,
      onDrawEnd: onDrawEnd,
      onHovering: onHovering,
      onHoveringEnd: onHoveringEnd,
      onStylusButtonChanged: onStylusButtonChanged,
      updatePointerData: updatePointerData,
      undo: undo,
      redo: redo,
      pages: coreInfo.pages,
      initialPageIndex: coreInfo.initialPageIndex,
      pageBuilder: pageBuilder,
      isTextEditing: () => currentTool == Tool.textEditing,
      placeholderPageBuilder: (BuildContext context, int pageIndex) {
        return Canvas(
          path: coreInfo.filePath,
          page: coreInfo.pages[pageIndex],
          pageIndex: 0,
          textEditing: false,
          coreInfo: _placeholderCoreInfo,
          currentStroke: null,
          currentStrokeDetectedShape: null,
          currentSelection: null,
          placeholder: true,
          setAsBackground: null,
          currentTool: currentTool,
          currentScale: double.minPositive,
        );
      },
      transformationController: _transformationController,
    );

    final Widget canvas = TextBoxHost(
      controller: textBoxes,
      transformation: _transformationController,
      child: canvasView,
    );

    final readonlyBanner = ReadOnlyBanner(
      coreInfo.readOnlyReason,
      action: coreInfo.readOnlyReason == .versionTooNew
          ? showVersionTooNewDialog
          : null,
    );

    final Widget toolbar = Collapsible(
      axis: isToolbarVertical ? .horizontal : .vertical,
      collapsed:
          DynamicMaterialApp.isFullscreen &&
          !stows.editorToolbarShowInFullscreen.value,
      maintainState: true,
      child: SafeArea(
        bottom: stows.editorToolbarAlignment.value != .up,
        child: Toolbar(
          key: _toolbarKey,
          readOnly: coreInfo.readOnly,
          invert: _builtInverted = _isCurrentPageInverted,
          setTool: _setTool,
          currentTool: currentTool,
          clearStrokes: clearStrokes,
          duplicateSelection: () {
            final select = currentTool as Select;
            if (!select.doneSelecting) return;

            setState(() {
              final page = coreInfo.pages[select.selectResult.pageIndex];
              final strokes = select.selectResult.strokes;
              final images = select.selectResult.images;

              const duplicationFeedbackOffset = Offset(25, -25);

              final duplicatedStrokes = strokes.map((stroke) {
                return stroke.copy()..shift(duplicationFeedbackOffset);
              }).toList();

              final duplicatedImages = images.map((image) {
                return image.copy()
                  ..id = coreInfo.nextImageId++
                  ..dstRect = image.dstRect.shift(duplicationFeedbackOffset);
              }).toList();

              page.strokes.addAll(duplicatedStrokes);
              page.images.addAll(duplicatedImages);

              select.selectResult = select.selectResult.copyWith(
                strokes: duplicatedStrokes,
                images: duplicatedImages,
                path: select.selectResult.path.shift(duplicationFeedbackOffset),
              );

              history.recordChange(
                HistoricAdd(
                  strokes: duplicatedStrokes,
                  images: duplicatedImages,
                ),
              );
              autosaveAfterDelay();
            });
          },
          deleteSelection: () {
            final select = currentTool as Select;
            if (!select.doneSelecting) {
              return;
            }

            setState(() {
              final page = coreInfo.pages[select.selectResult.pageIndex];
              final strokes = select.selectResult.strokes;
              final images = select.selectResult.images;

              for (final stroke in strokes) {
                page.strokes.remove(stroke);
              }
              for (final image in images) {
                page.images.remove(image);
              }

              select.unselect();

              history.recordChange(
                HistoricDelete(strokes: strokes, images: images),
              );
              autosaveAfterDelay();
            });
          },
          recentColors: coreInfo.colors.recent,
          setColor: (color) {
            // e.g. the placeholder shared by editors that are still loading
            if (coreInfo.readOnly) return;
            setState(() {
              coreInfo.colors.recent.save(color);

              if (currentTool is Pen) {
                final pen = currentTool as Pen;
                pen.color = pen is Highlighter
                    ? color.withAlpha(Highlighter.alpha)
                    : color;
                coreInfo.colors.setColorOf(pen.toolId, pen.color);
              } else if (currentTool is Select) {
                // Changes color of selected strokes
                final select = currentTool as Select;
                if (select.doneSelecting) {
                  final strokes = select.selectResult.strokes;

                  final colorChanges = <Stroke, Change<Color>>{};
                  for (final stroke in strokes) {
                    colorChanges[stroke] = Change(
                      previous: stroke.color,
                      current: color,
                    );
                    stroke.color = color;
                  }

                  history.recordChange(
                    HistoricColorChange(
                      pageIndex: strokes.first.pageIndex,
                      colorChanges: colorChanges,
                    ),
                  );
                  autosaveAfterDelay();
                }
              }
            });
          },
          quillFocus: quillFocus,
          textEditing: currentTool == Tool.textEditing,
          toggleTextEditing: () => setState(() {
            if (currentTool == Tool.textEditing) {
              currentTool = Pen.currentPen;
              for (final page in coreInfo.pages) {
                // moving the cursor of an unused editor would focus it
                if (page.quill.controller.document.isEmpty() &&
                    !page.quill.focusNode.hasFocus) {
                  continue;
                }
                // unselect text, but maintain cursor position
                page.quill.controller.moveCursorToPosition(
                  page.quill.controller.selection.extentOffset,
                );
                page.quill.focusNode.unfocus();
              }
            } else {
              currentTool = Tool.textEditing;
              _focusQuillIfUsed(currentPageIndex);
            }
          }),
          undo: undo,
          isUndoPossible: history.canUndo,
          redo: redo,
          isRedoPossible: history.canRedo,
          toggleFingerDrawing: _toggleFingerDrawing,
          pickPhoto: _pickPhotos,
          paste: paste,
          exportAsSba: exportAsSba,
          exportAsPdf: exportAsPdf,
          exportAsPng: exportAsPng,
          tapeActions: _tapeActions,
          addFlashcard: _addFlashcard,
        ),
      ),
    );

    final Widget body;
    if (isToolbarVertical) {
      final editorToolbarAlignment = stows.editorToolbarAlignment.value;
      body = Row(
        textDirection: editorToolbarAlignment == .left ? .ltr : .rtl,
        children: [
          toolbar,
          Expanded(
            child: Column(
              children: [
                Expanded(
                  child: SafeArea(
                    left: editorToolbarAlignment != .left,
                    right: editorToolbarAlignment != .right,
                    child: canvas,
                  ),
                ),
                readonlyBanner,
              ],
            ),
          ),
        ],
      );
    } else {
      final editorToolbarAlignment = stows.editorToolbarAlignment.value;
      body = Column(
        verticalDirection: editorToolbarAlignment == .up ? .up : .down,
        children: [
          Expanded(
            child: SafeArea(
              top: editorToolbarAlignment != .up,
              bottom: editorToolbarAlignment != .down,
              child: canvas,
            ),
          ),
          toolbar,
          readonlyBanner,
        ],
      );
    }

    return ValueListenableBuilder(
      valueListenable: savingState,
      builder: (context, savingState, child) {
        // don't allow user to go back until saving is done
        return PopScope(
          canPop: savingState == .saved,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) unawaited(_saveAndLeave());
          },
          child: child!,
        );
      },
      child: Scaffold(
        appBar: DynamicMaterialApp.isFullscreen
            ? null
            : AppBar(
                toolbarHeight: kToolbarHeight,
                bottom: widget.tabBar,
                title: widget.customTitle != null
                    ? Text(widget.customTitle!)
                    : Form(
                        key: _filenameFormKey,
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        child: TextFormField(
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                          ),
                          controller: filenameTextEditingController,
                          onChanged: renameFile,
                          autofocus: needsNaming,
                          validator: _validateFilenameTextField,
                        ),
                      ),
                leading: EditorBackButton(
                  isLeaving: _isLeaving,
                  onPressed: _saveAndLeave,
                ),
                actions: [
                  // narrow screens only have it in the navigation panel
                  if (MediaQuery.sizeOf(context).width >= 500)
                    IconButton(
                      icon: AdaptiveIcon(
                        icon: isBookmarked
                            ? Icons.bookmark
                            : Icons.bookmark_border,
                        cupertinoIcon: isBookmarked
                            ? CupertinoIcons.bookmark_fill
                            : CupertinoIcons.bookmark,
                      ),
                      tooltip: isBookmarked
                          ? t.editor.navigation.removeBookmark
                          : t.editor.navigation.addBookmark,
                      onPressed: coreInfo.readOnly ? null : _toggleBookmark,
                    ),
                  IconButton(
                    icon: const AdaptiveIcon(
                      icon: Icons.toc,
                      cupertinoIcon: CupertinoIcons.list_bullet,
                    ),
                    tooltip: t.editor.navigation.title,
                    onPressed: _openNavigationPanel,
                  ),
                  IconButton(
                    icon: const AdaptiveIcon(
                      icon: Icons.insert_page_break,
                      cupertinoIcon: CupertinoIcons.add,
                    ),
                    tooltip: t.editor.menu.insertPage,
                    onPressed: () => setState(() {
                      final currentPageIndex = this.currentPageIndex;
                      insertPageAfter(currentPageIndex);
                      CanvasGestureDetector.scrollToPage(
                        pageIndex: currentPageIndex + 1,
                        pages: coreInfo.pages,
                        screenWidth: MediaQuery.sizeOf(context).width,
                        transformationController: _transformationController,
                      );
                    }),
                  ),
                  IconButton(
                    icon: const AdaptiveIcon(
                      icon: Icons.grid_view,
                      cupertinoIcon: CupertinoIcons.rectangle_grid_2x2,
                    ),
                    tooltip: t.editor.pages,
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (context) => AdaptiveAlertDialog(
                          title: Text(t.editor.pages),
                          content: pageManager(context),
                          actions: const [],
                        ),
                      );
                    },
                  ),
                  EditorMenuButton(
                    readOnly: coreInfo.readOnly,
                    currentTool: currentTool,
                    setTool: _setTool,
                    toggleFingerDrawing: _toggleFingerDrawing,
                    toggleExportBar: () =>
                        _toolbarKey.currentState?.toggleExportBar(),
                    toggleFullscreen: () =>
                        _toolbarKey.currentState?.toggleFullscreen(),
                    tapeActions: _tapeActions,
                    addFlashcard: _addFlashcard,
                    openPageOptions: () {
                      showModalBottomSheet(
                        context: context,
                        builder: (context) => bottomSheet(context),
                        isScrollControlled: true,
                        showDragHandle: true,
                        backgroundColor: colorScheme.surface,
                        constraints: const BoxConstraints(maxWidth: 500),
                      );
                    },
                  ),
                ],
              ),
        body: body,
        floatingActionButton:
            (DynamicMaterialApp.isFullscreen &&
                !stows.editorToolbarShowInFullscreen.value)
            ? FloatingActionButton(
                shape: platform.isCupertino ? const CircleBorder() : null,
                onPressed: () {
                  DynamicMaterialApp.setFullscreen(false, updateSystem: true);
                },
                child: const Icon(Icons.fullscreen_exit),
              )
            : null,
      ),
    );
  }

  final _isLeaving = ValueNotifier(false);

  /// Saves everything and then goes back. If saving fails, the note stays open.
  Future<void> _saveAndLeave() async {
    if (_isLeaving.value) return;
    _isLeaving.value = true;
    try {
      if (!await saveBeforeLeaving() || !mounted) return;
      // let [PopScope] notice that the note is saved
      setState(() {});
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;

      final navigator = Navigator.of(context);
      if (navigator.canPop()) {
        navigator.pop();
      } else {
        context.go(HomeRoutes.routes[0].path);
      }
    } finally {
      if (mounted) _isLeaving.value = false;
    }
  }

  /// Like [flushForSwitch], but tells the user if the note couldn't be saved.
  Future<bool> saveBeforeLeaving() async {
    final saved = await flushForSwitch();
    if (!mounted) return saved;
    if (saved) {
      cancelAutosaveAndMarkSaved();
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t.editor.tabs.saveFailed)));
    }
    return saved;
  }

  Widget bottomSheet(BuildContext context) {
    final invert = _isCurrentPageInverted;
    final int currentPageIndex = this.currentPageIndex;

    return EditorBottomSheet(
      invert: invert,
      coreInfo: coreInfo,
      currentPageIndex: currentPageIndex,
      setBackgroundPattern: (pattern) => setState(() {
        if (coreInfo.readOnly) return;
        final previous = coreInfo.backgroundPattern;
        coreInfo.backgroundPattern = pattern;
        stows.lastBackgroundPattern.value = pattern;
        history.recordChange(
          HistoricBackgroundPatternChange(
            pageIndex: currentPageIndex,
            change: Change(previous: previous, current: pattern),
          ),
        );
        autosaveAfterDelay();
      }),
      setLineHeight: (lineHeight) => setState(() {
        if (coreInfo.readOnly) return;
        coreInfo.lineHeight = lineHeight;
        stows.lastLineHeight.value = lineHeight;
        _saveUnrecordedChange();
      }),
      setLineThickness: (lineThickness) => setState(() {
        if (coreInfo.readOnly) return;
        coreInfo.lineThickness = lineThickness;
        stows.lastLineThickness.value = lineThickness;
        _saveUnrecordedChange();
      }),
      removeBackgroundImage: () => setState(() {
        if (coreInfo.readOnly) return;

        final page = coreInfo.pages[currentPageIndex];
        final background = page.backgroundImage;
        if (background == null) return;
        _setBackgroundImage(page, null, [...page.images, background]);
      }),
      redrawImage: () => setState(() {}),
      clearPage: () {
        clearPage(currentPageIndex);
      },
      clearAllPages: clearAllPages,
      redrawAndSave: () => setState(() {
        if (coreInfo.readOnly) return;
        _saveUnrecordedChange();
      }),
      pickPhotos: _pickPhotos,
      importPdf: importPdf,
      canRasterPdf: Editor.canRasterPdf,
      getIsWatchingServer: () => _watchServerTimer?.isActive ?? false,
      setIsWatchingServer: (bool watch) {
        if (watch) {
          textBoxes.finish();
          _watchServerTimer ??= Timer.periodic(
            const Duration(seconds: 5),
            (_) => _refreshCurrentNote(),
          );
          if (coreInfo.readOnlyReason != .watchingServer) {
            assert(coreInfo.readOnlyReason == null);
            // nothing is saved while the note is read-only
            unawaited(saveToFile());
            coreInfo.readOnlyReason = .watchingServer;
            if (mounted) setState(() {});
          }
        } else {
          _watchServerTimer?.cancel();
          _watchServerTimer = null;
          if (coreInfo.readOnlyReason == .watchingServer) {
            coreInfo.readOnlyReason = null;
            if (mounted) setState(() {});
          }
        }
      },
    );
  }

  Widget pageBuilder(BuildContext context, int pageIndex) {
    final page = coreInfo.pages[pageIndex];
    final currentStroke = Pen.currentStroke?.pageIndex == pageIndex
        ? Pen.currentStroke
        : null;
    final canvas = Canvas(
      path: coreInfo.filePath,
      page: page,
      pageIndex: pageIndex,
      textEditing: currentTool == Tool.textEditing,
      coreInfo: coreInfo,
      currentStroke: currentStroke,
      currentStrokeDetectedShape:
          currentTool is ShapePen && currentStroke != null
          ? ShapePen.detectedShape
          : null,
      currentSelection: () {
        if (currentTool is! Select) return null;
        final selectResult = (currentTool as Select).selectResult;
        if (selectResult.pageIndex != pageIndex) return null;
        return selectResult;
      }(),
      setAsBackground: (EditorImage image) {
        _setBackgroundImage(page, image, [
          for (final other in page.images)
            if (other != image) other,
          // restore previous background image as normal image
          ?page.backgroundImage,
        ]);

        CanvasImage.activeListener
            .notifyListenersPlease(); // un-select active image
      },
      currentTool: currentTool,
      currentScale: _transformationController.value.approxScale,
    );
    return _tapeTaps.wrap(child: canvas);
  }

  Widget pageManager(BuildContext context) {
    return EditorPageManager(
      coreInfo: coreInfo,
      currentPageIndex: currentPageIndex,
      insertPageAfter: insertPageAfter,
      duplicatePage: (int pageIndex) => setState(() {
        if (coreInfo.readOnly) return;
        textBoxes.finish();
        _createPages(pageIndex + 1);
        final page = coreInfo.pages[pageIndex];
        final newPage = page.copyWith(
          strokes: page.strokes.map((stroke) => stroke.copy()).toList(),
          images: page.images.map((image) => image.copy()).toList(),
          quill: QuillStruct(
            controller: flutter_quill.QuillController(
              document: flutter_quill.Document.fromDelta(
                page.quill.controller.document.toDelta(),
              ),
              selection: const TextSelection.collapsed(offset: 0),
            ),
            focusNode: FocusNode(debugLabel: 'Quill Focus Node'),
          ),
          textBoxes: List.of(page.textBoxes),
          backgroundImage: page.backgroundImage?.copy(),
        );
        _changePages((pages) => pages.insert(pageIndex + 1, newPage));
        listenToQuillChanges(newPage.quill);
        history.recordChange(
          HistoricPageInsert(pageIndex: pageIndex + 1, page: newPage),
        );
        autosaveAfterDelay();
      }),
      clearPage: clearPage,
      deletePage: (int pageIndex) => setState(() {
        if (coreInfo.readOnly) return;
        textBoxes.finish();
        _createPages(pageIndex + 1);
        final page = coreInfo.pages[pageIndex];
        _changePages((pages) => pages.removeAt(pageIndex));
        createPage(pageIndex - 1);
        history.recordChange(
          HistoricPageDelete(pageIndex: pageIndex, page: page),
        );
        autosaveAfterDelay();
      }),
      movePage: (int from, int to) => setState(() {
        if (coreInfo.readOnly) return;
        textBoxes.finish();
        _createPages(max(from, to) + 1);
        _movePage(from, to);
        history.recordChange(HistoricPageMove(from: from, to: to));
        autosaveAfterDelay();
      }),
      transformationController: _transformationController,
    );
  }

  void insertPageAfter(int pageIndex) => setState(() {
    if (coreInfo.readOnly) return;
    textBoxes.finish();
    _createPages(pageIndex + 1);
    final page = EditorPage();
    _changePages((pages) => pages.insert(pageIndex + 1, page));
    listenToQuillChanges(page.quill);
    history.recordChange(
      HistoricPageInsert(pageIndex: pageIndex + 1, page: page),
    );
    autosaveAfterDelay();
  });

  List<PlacedTextBox> _placedTextBoxes(int pageIndex) {
    final page = coreInfo.pages[pageIndex];
    return [
      for (final box in page.textBoxes)
        (page: page, pageIndex: pageIndex, box: box),
    ];
  }

  /// Erases the strokes of the current page, but not its images or text.
  void clearStrokes() {
    if (coreInfo.readOnly) return;
    textBoxes.finish();
    final page = coreInfo.pages[currentPageIndex];
    if (page.strokes.isEmpty) return;
    setState(() {
      final removedStrokes = page.strokes.toList();
      page.strokes.clear();
      page.redrawStrokes();
      removeExcessPages();
      history.recordChange(HistoricDelete(strokes: removedStrokes, images: []));
      autosaveAfterDelay();
    });
  }

  void clearPage(int pageIndex) {
    if (coreInfo.readOnly) return;
    textBoxes.finish();
    final page = coreInfo.pages[pageIndex];
    setState(() {
      final removedStrokes = page.strokes.toList();
      final removedImages = page.images.toList();
      final removedTextBoxes = _placedTextBoxes(pageIndex);
      page.strokes.clear();
      page.images.clear();
      page.textBoxes.clear();
      removeExcessPages();
      history.recordChange(
        HistoricDelete(
          strokes: removedStrokes,
          images: removedImages,
          textBoxes: removedTextBoxes,
        ),
      );
      autosaveAfterDelay();
    });
  }

  void clearAllPages() {
    if (coreInfo.readOnly) return;
    textBoxes.finish();
    setState(() {
      final removedStrokes = <Stroke>[];
      final removedImages = <EditorImage>[];
      final removedTextBoxes = <PlacedTextBox>[];
      for (var i = 0; i < coreInfo.pages.length; ++i) {
        final page = coreInfo.pages[i];
        removedStrokes.addAll(page.strokes);
        removedImages.addAll(page.images);
        removedTextBoxes.addAll(_placedTextBoxes(i));
        page.strokes.clear();
        page.images.clear();
        page.textBoxes.clear();
      }
      removeExcessPages();
      history.recordChange(
        HistoricDelete(
          strokes: removedStrokes,
          images: removedImages,
          textBoxes: removedTextBoxes,
        ),
      );
    });
    autosaveAfterDelay();
  }

  Future<void> showVersionTooNewDialog() async {
    final disableReadOnly =
        await showDialog(
          context: context,
          builder: (context) => AdaptiveAlertDialog(
            title: Text(t.editor.versionTooNew.title),
            content: Text(t.editor.versionTooNew.subtitle),
            actions: [
              CupertinoDialogAction(
                child: Text(t.common.cancel),
                onPressed: () => Navigator.pop(context, false),
              ),
              CupertinoDialogAction(
                child: Text(t.editor.versionTooNew.allowEditing),
                onPressed: () => Navigator.pop(context, true),
              ),
            ],
          ),
        ) ??
        false;

    if (!mounted) return;
    if (!disableReadOnly) return;

    if (coreInfo.readOnlyReason == .versionTooNew) {
      coreInfo.readOnlyReason = null;
      if (mounted) setState(() {});
    }
  }

  late int _lastCurrentPageIndex = coreInfo.initialPageIndex ?? 0;

  /// The index of the page that is currently centered on screen.
  int get currentPageIndex {
    if (!mounted) return _lastCurrentPageIndex;

    final screenWidth = MediaQuery.sizeOf(context).width;

    return _lastCurrentPageIndex = getPageIndexFromScrollPosition(
      // After jumping to a page, that page is the current one,
      // even though the end of the previous one is still visible
      scrollY: -scrollY + CanvasGestureDetector.scrollToPageMargin + 1,
      screenWidth: screenWidth,
      pages: coreInfo.pages,
    );
  }

  @visibleForTesting
  static int getPageIndexFromScrollPosition({
    required double scrollY,
    required double screenWidth,
    required List<EditorPage> pages,
  }) {
    // This runs on every frame while scrolling, so visit each page only once
    return CanvasGestureDetector.getPageIndex(
      scrollY: scrollY,
      pages: pages,
      screenWidth: screenWidth,
    );
  }

  @override
  void dispose() {
    NoteCompressor.instance.editorClosed();
    _syncPathFromTabs();
    widget.tabListener?.onNoteLeft(coreInfo.filePath, viewport);
    final finalSave = _cleanUpAsync();
    _finalSaves.add(finalSave);
    unawaited(finalSave.whenComplete(() => _finalSaves.remove(finalSave)));
    textBoxes.dispose();
    _holdToEraseTimer?.cancel();
    _tapeTaps.cancel();
    _lifecycleListener.dispose();
    _isLeaving.dispose();

    DynamicMaterialApp.removeFullscreenListener(_setState);
    _transformationController.removeListener(_onScroll);
    _doubleTapSubscription?.cancel();

    _delayedSaveTimer?.cancel();
    _watchServerTimer?.cancel();
    _lastSeenPointerCountTimer?.cancel();

    _removeKeybindings();

    // manually save pen properties since the listeners don't fire if a property is changed
    stows.lastFountainPenOptions.notifyListeners();
    stows.lastBallpointPenOptions.notifyListeners();
    stows.lastHighlighterOptions.notifyListeners();
    stows.lastPencilOptions.notifyListeners();
    stows.lastBrushPenOptions.notifyListeners();
    stows.lastFeltTipPenOptions.notifyListeners();
    stows.lastShapePenOptions.notifyListeners();

    super.dispose();
  }

  /// Saves what is left of this note after the editor was removed.
  /// Never throws; a failed save is logged.
  Future<void> _cleanUpAsync() async {
    try {
      await _initFuture.catchError((Object _) {});
      if (_renameTimer?.isActive ?? false) {
        _renameTimer!.cancel();
        await _renameFileNow();
        filenameTextEditingController.dispose();
      }
      // a save that was already running may hold an older state, so save
      // again until everything is written (bounded)
      for (var attempt = 0; attempt < 3; attempt++) {
        await _inFlightSave;
        if (history.isCurrentStateSaved) break;
        if (savingState.value == .saved) savingState.value = .waitingToSave;
        await saveToFile();
        if (history.isCurrentStateSaved) break;
      }
      if (!history.isCurrentStateSaved) {
        log.severe('Failed to save note when leaving the editor');
      }
    } catch (e, st) {
      log.severe('Failed to save note when leaving the editor: $e', e, st);
    } finally {
      // the cover is not part of the final save, so the next note opens at once
      unawaited(
        _updateCover().whenComplete(() {
          _coreInfoDisposed = true;
          coreInfo.dispose();
          _disposeHiddenPages();
        }),
      );
    }
  }
}
