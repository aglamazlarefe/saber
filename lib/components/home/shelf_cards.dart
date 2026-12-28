import 'package:material_ui/material_ui.dart';
import 'package:saber/components/canvas/inner_canvas.dart';
import 'package:saber/components/home/thumbnail_image.dart';
import 'package:saber/data/editor/dark_mode_inversion.dart';
import 'package:saber/data/editor/first_page_background.dart';
import 'package:saber/data/extensions/color_extensions.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/is_this_a_test.dart';
import 'package:saber/pages/editor/editor.dart';

/// The size of a shelf's columns for a given width.
class ShelfMetrics {
  new(BuildContext context, double width)
    : columns = (width ~/ 168).clamp(2, 12),
      textHeight = MediaQuery.textScalerOf(context).scale(62) + 8 {
    coverWidth = (width / columns - 24).clamp(0, 170);
  }

  final int columns;
  final double textHeight;
  late final double coverWidth;

  static const barHeight = 10.0;

  double get coverHeight => coverWidth * 1.4;
  double get cellHeight => coverHeight + barHeight + textHeight;
}

/// A cover standing on a shelf, with its name underneath.
class const ShelfCell({
  super.key,
  required final ShelfMetrics metrics,
  required final Widget cover,
  required final String title,
  final String? date,
  final Widget? menu,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final textTheme = TextTheme.of(context);
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        SizedBox(
          height: metrics.coverHeight,
          child: Center(
            child: SizedBox(
              width: metrics.coverWidth,
              height: metrics.coverHeight,
              child: ClipRRect(
                borderRadius: const BorderRadius.horizontal(
                  left: .circular(3),
                  right: .circular(12),
                ),
                child: cover,
              ),
            ),
          ),
        ),
        Container(
          height: ShelfMetrics.barHeight,
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest,
            boxShadow: [
              BoxShadow(
                color: colorScheme.shadow.withValues(alpha: 0.25),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const .only(left: 12, right: 4, top: 6),
            child: Row(
              crossAxisAlignment: .start,
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: .min,
                    crossAxisAlignment: .start,
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 2,
                          overflow: .ellipsis,
                          style: textTheme.bodyMedium,
                        ),
                      ),
                      if (date != null)
                        Text(
                          date!,
                          maxLines: 1,
                          overflow: .ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                ?menu,
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Up to four note previews on the cover of a folder.
class const FolderCover({
  super.key,
  required final List<String> notePaths,
  required final int previewRevision,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    Widget preview(int i) => Expanded(
      child: Padding(
        padding: const .all(3),
        child: i < notePaths.length
            ? _MiniThumbnail(
                key: ValueKey('${notePaths[i]} $previewRevision'),
                notePath: notePaths[i],
              )
            : const SizedBox.expand(),
      ),
    );
    return ColoredBox(
      color: ColorScheme.of(context).surfaceContainerHigh,
      child: Padding(
        padding: const .all(5),
        child: Column(
          children: [
            for (final row in const [0, 2])
              Expanded(
                child: Row(
                  crossAxisAlignment: .stretch,
                  children: [preview(row), preview(row + 1)],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Reads its files once. A new one is made when a cover changes, see
/// [FolderCover.previewRevision].
class const _MiniThumbnail({super.key, required final String notePath})
    extends StatefulWidget {
  @override
  State<_MiniThumbnail> createState() => _MiniThumbnailState();
}

class _MiniThumbnailState extends State<_MiniThumbnail> {
  ImageProvider? image;
  var hasBackgroundImage = false;
  FirstPageImages? pageImages;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final notePath = widget.notePath;
    final sbn = FileManager.getFile('$notePath${Editor.extension}');
    final preview = FileManager.getFile('$notePath${Editor.extension}.p');
    if (Theme.brightnessOf(context) == .dark) {
      hasBackgroundImage = firstPageHasBackgroundImage(sbn);
      pageImages = readFirstPageImages(sbn);
    }

    if (!preview.existsSync()) {
      image = null;
    } else if (isThisATest) {
      image = MemoryImage(preview.readAsBytesSync());
    } else {
      image = FileImage(preview);
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = this.image;
    final invert = isPageInverted(
      Theme.brightnessOf(context),
      hasBackgroundImage: hasBackgroundImage,
    );
    return ClipRRect(
      borderRadius: const .all(.circular(4)),
      child: ColoredBox(
        color: InnerCanvas.defaultBackgroundColor.withInversion(invert),
        child: image == null
            ? const SizedBox.expand()
            : SizedBox.expand(
                child: ThumbnailImage(
                  image: image,
                  invert: invert,
                  pageImages: pageImages,
                  fit: .fitWidth,
                ),
              ),
      ),
    );
  }
}

/// The first card of a shelf, or a card to go back to the parent folder.
class const PlainCover({super.key, required final IconData icon})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    return ColoredBox(
      color: colorScheme.surfaceContainerHigh,
      child: Center(
        child: Icon(icon, size: 40, color: colorScheme.onSurfaceVariant),
      ),
    );
  }
}
