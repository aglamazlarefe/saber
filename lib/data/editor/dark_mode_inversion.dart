import 'dart:ui';

import 'package:saber/data/prefs.dart';

/// Whether a page's background, strokes and text are color inverted.
///
/// Pages with a background image (e.g. an imported PDF) keep their original
/// colors unless [invertImports] is true.
bool shouldInvertPage({
  required Brightness brightness,
  required bool autoInvert,
  required bool invertImports,
  required bool hasBackgroundImage,
}) =>
    brightness == .dark && autoInvert && (!hasBackgroundImage || invertImports);

/// Whether an imported image (including a PDF page) is color inverted.
///
/// [invertible] is [EditorImage.invertible]. Old notes store it as true,
/// so it alone is never enough to invert an image.
bool shouldInvertImage({
  required Brightness brightness,
  required bool autoInvert,
  required bool invertImports,
  required bool invertible,
}) => brightness == .dark && autoInvert && invertImports && invertible;

/// [shouldInvertPage] using the current [stows].
bool isPageInverted(
  Brightness brightness, {
  required bool hasBackgroundImage,
}) => shouldInvertPage(
  brightness: brightness,
  autoInvert: stows.editorAutoInvert.value,
  invertImports: stows.editorInvertImports.value,
  hasBackgroundImage: hasBackgroundImage,
);

/// [shouldInvertImage] using the current [stows].
bool isImageInverted(Brightness brightness, {required bool invertible}) =>
    shouldInvertImage(
      brightness: brightness,
      autoInvert: stows.editorAutoInvert.value,
      invertImports: stows.editorInvertImports.value,
      invertible: invertible,
    );
