import 'dart:async';

import 'package:animations/animations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/canvas/inner_canvas.dart';
import 'package:saber/components/home/sync_indicator.dart';
import 'package:saber/components/home/thumbnail_image.dart';
import 'package:saber/data/constants.dart';
import 'package:saber/data/editor/dark_mode_inversion.dart';
import 'package:saber/data/editor/first_page_background.dart';
import 'package:saber/data/extensions/color_extensions.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/is_this_a_test.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/routes.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';
import 'package:saber/pages/editor/editor_tabs.dart';

class PreviewCard extends StatefulWidget {
  new({
    required this.filePath,
    required this.toggleSelection,
    required this.selected,
    required this.isAnythingSelected,
    required this.layout,
  }) : super(key: ValueKey('PreviewCard$filePath'));

  final String filePath;
  final bool selected;
  final bool isAnythingSelected;
  final void Function(String, bool) toggleSelection;

  /// Arranges the thumbnail with the note's details.
  final Widget Function(BuildContext context, Widget thumbnail) layout;

  @override
  State<PreviewCard> createState() => _PreviewCardState();
}

class _PreviewCardState extends State<PreviewCard> {
  final expanded = ValueNotifier(false);
  final thumbnail = _ThumbnailState();

  @override
  void initState() {
    fileWriteSubscription = FileManager.fileWriteStream.stream.listen(
      fileWriteListener,
    );

    expanded.value = widget.selected;
    super.initState();
  }

  @override
  void didUpdateWidget(PreviewCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    expanded.value = widget.selected;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final imageFile = FileManager.getFile(
      '${widget.filePath}${Editor.extension}.p',
    );
    if (isThisATest) {
      // Avoid FileImages in tests
      thumbnail.image = imageFile.existsSync()
          ? MemoryImage(imageFile.readAsBytesSync())
          : null;
    } else {
      thumbnail.image = FileImage(imageFile);
    }
  }

  StreamSubscription? fileWriteSubscription;
  void fileWriteListener(FileOperation event) {
    if (event.filePath != widget.filePath) return;
    if (event.type == .delete) {
      thumbnail.image = null;
    } else if (event.type == .write) {
      thumbnail.image?.evict();
      thumbnail.markAsChanged();
    } else {
      throw Exception('Unknown file operation type: ${event.type}');
    }
  }

  void _toggleCardSelection() {
    expanded.value = !expanded.value;
    widget.toggleSelection(widget.filePath, expanded.value);
  }

  Timer? _refreshThumbnailTimer;
  void _refreshThumbnailAfterDelay() {
    _refreshThumbnailTimer?.cancel();
    _refreshThumbnailTimer = Timer(const Duration(milliseconds: 500), () {
      thumbnail.image?.evict();
      thumbnail.markAsChanged();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final transitionDuration = Duration(
      milliseconds: disableAnimations ? 0 : 300,
    );
    bool isInverted() => isPageInverted(
      theme.brightness,
      // Only read the file if it affects the result
      hasBackgroundImage:
          theme.brightness == .dark &&
          !stows.editorInvertImports.value &&
          thumbnail.hasBackgroundImage(widget.filePath),
    );

    Widget buildImage(BoxFit fit) {
      final invert = isInverted();
      return ThumbnailImage(
        image: thumbnail.image!,
        invert: invert,
        pageImages: invert ? thumbnail.pageImages(widget.filePath) : null,
        fit: fit,
      );
    }

    final selectionOverlay = Positioned.fill(
      left: -1,
      top: -1,
      right: -1,
      bottom: -1,
      child: ValueListenableBuilder(
        valueListenable: expanded,
        builder: (context, expanded, child) => AnimatedOpacity(
          opacity: expanded ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: IgnorePointer(ignoring: !expanded, child: child!),
        ),
        child: GestureDetector(
          onTap: _toggleCardSelection,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: .topCenter,
                end: .bottomCenter,
                colors: [
                  colorScheme.surface.withValues(alpha: 0.2),
                  colorScheme.surface.withValues(alpha: 0.8),
                  colorScheme.surface.withValues(alpha: 1),
                ],
              ),
            ),
            child: ColoredBox(
              color: colorScheme.primary.withValues(alpha: 0.05),
              child: Center(
                child: Icon(Icons.check_circle, color: colorScheme.primary),
              ),
            ),
          ),
        ),
      ),
    );

    final Widget card = MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: .opaque,
        onTap: widget.isAnythingSelected ? _toggleCardSelection : null,
        onSecondaryTap: _toggleCardSelection,
        onLongPress: _toggleCardSelection,
        child: widget.layout(
          context,
          Stack(
            fit: .expand,
            children: [
              ListenableBuilder(
                listenable: thumbnail,
                builder: (context, _) => ColoredBox(
                  color: InnerCanvas.defaultBackgroundColor.withInversion(
                    isInverted(),
                  ),
                  // fitWidth shows short previews at the top of the page
                  child: thumbnail.doesImageExist
                      ? KeyedSubtree(
                          key: ValueKey(thumbnail.updateCount),
                          child: buildImage(.fitWidth),
                        )
                      : const _CoverThumbnail(),
                ),
              ),
              selectionOverlay,
              SyncIndicator(filePath: widget.filePath),
            ],
          ),
        ),
      ),
    );

    return ValueListenableBuilder(
      valueListenable: expanded,
      builder: (context, expanded, _) {
        return OpenContainer(
          clipBehavior: Clip.none,
          closedColor: colorScheme.surface,
          closedShape: const RoundedRectangleBorder(
            borderRadius: .all(.circular(kSaberCardRadius)),
          ),
          closedElevation: 0,
          closedBuilder: (context, action) => card,
          openColor: colorScheme.surface,
          openBuilder: (context, action) =>
              EditorTabsHost(path: widget.filePath),
          transitionDuration: transitionDuration,
          routeSettings: RouteSettings(
            name: RoutePaths.editFilePath(widget.filePath),
          ),
          onClosed: (_) => _refreshThumbnailAfterDelay(),
        );
      },
    );
  }

  @override
  void dispose() {
    _refreshThumbnailTimer?.cancel();
    fileWriteSubscription?.cancel();
    super.dispose();
  }
}

class const _CoverThumbnail() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: .topLeft,
          end: .bottomRight,
          colors: [colorScheme.primaryContainer, colorScheme.tertiaryContainer],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.edit_note,
          size: 32,
          color: colorScheme.onPrimaryContainer,
          semanticLabel: t.home.noPreviewAvailable,
        ),
      ),
    );
  }
}

class _ThumbnailState extends ChangeNotifier {
  var updateCount = 0;
  ImageProvider? _image;

  bool? _hasBackgroundImage;

  /// Whether the previewed page has a background image,
  /// cached until the next [markAsChanged].
  bool hasBackgroundImage(String filePath) =>
      _hasBackgroundImage ??= firstPageHasBackgroundImage(
        FileManager.getFile('$filePath${Editor.extension}'),
      );

  FirstPageImages? _pageImages;
  var _readPageImages = false;

  /// The images on the previewed page, cached like [hasBackgroundImage].
  FirstPageImages? pageImages(String filePath) {
    if (!_readPageImages) {
      _readPageImages = true;
      _pageImages = readFirstPageImages(
        FileManager.getFile('$filePath${Editor.extension}'),
      );
    }
    return _pageImages;
  }

  void markAsChanged() {
    _hasBackgroundImage = null;
    _readPageImages = false;
    ++updateCount;
    notifyListeners();
  }

  ImageProvider? get image => _image;
  set image(ImageProvider? image) {
    _image = image;
    markAsChanged();
  }

  bool get doesImageExist => switch (image) {
    (final FileImage fileImage) => fileImage.file.existsSync(),
    null => false,
    _ => true,
  };
}
