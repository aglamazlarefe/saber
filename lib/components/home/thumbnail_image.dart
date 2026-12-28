import 'package:material_ui/material_ui.dart';
import 'package:saber/components/canvas/invert_widget.dart';
import 'package:saber/data/editor/first_page_background.dart';
import 'package:saber/data/editor/note_cover.dart';
import 'package:saber/data/prefs.dart';

/// A note's preview image, inverted like its page is in the editor.
///
/// Images that the editor doesn't invert keep their colors.
class const ThumbnailImage({
  super.key,
  required final ImageProvider image,
  required final bool invert,
  final FirstPageImages? pageImages,
  final BoxFit fit = .cover,
}) extends StatelessWidget {
  /// The widths that covers are decoded at, below their full width.
  ///
  /// There are only a few so that a cover shown at similar sizes is decoded
  /// once. None is below half of the full width, since a larger reduction
  /// while decoding can skip pixels of thin lines.
  static const decodeWidths = [NoteCover.width ~/ 2, NoteCover.width * 3 ~/ 4];

  /// [image] decoded for a width of [displayWidth] physical pixels.
  static ImageProvider resized(ImageProvider image, double displayWidth) {
    for (final width in decodeWidths) {
      if (displayWidth <= width) return ResizeImage(image, width: width);
    }
    return image;
  }

  /// Forgets [image] at all sizes, because its file has changed.
  static void evict(ImageProvider image) {
    image.evict();
    for (final width in decodeWidths) ResizeImage(image, width: width).evict();
  }

  /// The areas of the page that stay in their original colors.
  static List<Rect> uninvertedAreas(FirstPageImages? pageImages) => [
    for (final image in pageImages?.images ?? const [])
      if (!(stows.editorInvertImports.value && image.invertible)) image.rect,
  ];

  @override
  Widget build(BuildContext context) {
    // Other fits may show the image larger than the available width
    if (fit != .fitWidth) return _build(context, image);
    return LayoutBuilder(
      builder: (context, constraints) => _build(
        context,
        resized(
          image,
          constraints.maxWidth * MediaQuery.devicePixelRatioOf(context),
        ),
      ),
    );
  }

  Widget _build(BuildContext context, ImageProvider image) {
    final areas = invert ? uninvertedAreas(pageImages) : const <Rect>[];
    Widget original([BoxFit? fit]) => Image(
      image: image,
      alignment: .topCenter,
      fit: fit,
      errorBuilder: (context, _, _) => const SizedBox.shrink(),
    );

    if (areas.isEmpty) {
      return InvertWidget(invert: invert, child: original(fit));
    }
    // Lay out at the image's own size, so page coordinates are easy to map
    return FittedBox(
      fit: fit,
      alignment: .topCenter,
      clipBehavior: .hardEdge,
      child: Stack(
        children: [
          InvertWidget(child: original()),
          Positioned.fill(
            child: ClipPath(
              clipper: _AreasClipper(areas, pageImages!.pageWidth),
              child: original(.fill),
            ),
          ),
        ],
      ),
    );
  }
}

class _AreasClipper extends CustomClipper<Path> {
  const new(this.areas, this.pageWidth);

  final List<Rect> areas;
  final double pageWidth;

  @override
  Path getClip(Size size) {
    final scale = size.width / pageWidth;
    final path = Path();
    for (final area in areas) {
      path.addRect(
        Rect.fromLTRB(
          area.left * scale,
          area.top * scale,
          area.right * scale,
          area.bottom * scale,
        ),
      );
    }
    return path;
  }

  @override
  bool shouldReclip(_AreasClipper oldClipper) =>
      oldClipper.areas != areas || oldClipper.pageWidth != pageWidth;
}
