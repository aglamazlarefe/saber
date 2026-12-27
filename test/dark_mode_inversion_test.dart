import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:bson/bson.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saber/components/canvas/_asset_cache.dart';
import 'package:saber/components/canvas/image/editor_image.dart';
import 'package:saber/data/editor/dark_mode_inversion.dart';
import 'package:saber/data/editor/first_page_background.dart';
import 'package:saber/data/editor/note_colors.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:sbn/tool_id.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  group('shouldInvertPage', () {
    bool invert({
      Brightness brightness = .dark,
      bool autoInvert = true,
      bool invertImports = false,
      bool hasBackgroundImage = false,
    }) => shouldInvertPage(
      brightness: brightness,
      autoInvert: autoInvert,
      invertImports: invertImports,
      hasBackgroundImage: hasBackgroundImage,
    );

    test('blank pages are inverted in dark mode', () {
      expect(invert(), isTrue);
      expect(invert(brightness: .light), isFalse);
      expect(invert(autoInvert: false), isFalse);
    });

    test('imported pages keep their colors by default', () {
      expect(invert(hasBackgroundImage: true), isFalse);
      expect(invert(hasBackgroundImage: true, invertImports: true), isTrue);
      expect(
        invert(
          hasBackgroundImage: true,
          invertImports: true,
          autoInvert: false,
        ),
        isFalse,
      );
    });
  });

  test('dark theme keeps a white page and black ink by default', () {
    expect(stows.editorAutoInvert.defaultValue, isFalse);
    expect(isPageInverted(.dark, hasBackgroundImage: false), isFalse);
    expect(isImageInverted(.dark, invertible: true), isFalse);

    for (final toolId in <ToolId>[
      .fountainPen,
      .ballpointPen,
      .pencil,
      .shapePen,
    ]) {
      expect(NoteColors.defaultFor(toolId).toARGB32(), 0xFF000000);
    }
  });

  test('old PDF page with `v: true` is not inverted by default', () {
    final image = EditorImage.fromJson(
      {
        'id': 0,
        'e': '.pdf',
        'a': 0,
        'pdfi': 0,
        'v': true,
        'nw': 595.0,
        'nh': 842.0,
      },
      inlineAssets: [Uint8List(0)],
      sbnPath: '/test',
      assetCache: AssetCache(),
    );
    expect(image.invertible, isTrue);
    expect(stows.editorInvertImports.defaultValue, isFalse);
    stows.editorAutoInvert.value = true;
    addTearDown(
      () => stows.editorAutoInvert.value = stows.editorAutoInvert.defaultValue,
    );
    expect(isImageInverted(.dark, invertible: image.invertible), isFalse);
    expect(isPageInverted(.dark, hasBackgroundImage: true), isFalse);

    stows.editorInvertImports.value = true;
    addTearDown(() => stows.editorInvertImports.value = false);
    expect(isImageInverted(.dark, invertible: image.invertible), isTrue);
    expect(isImageInverted(.dark, invertible: false), isFalse);
    expect(isImageInverted(.light, invertible: true), isFalse);
  });

  test('firstPageHasBackgroundImage', () {
    final file = File('$tmpDir/first_page_background_test.sbn2');
    addTearDown(file.deleteSync);

    bool check(List<Map<String, dynamic>> pages) {
      final bson = BsonCodec.serialize({
        'v': 19,
        'ni': 1,
        'b': null,
        'p': 'lined',
        'z': pages,
        'c': 0,
      });
      file.writeAsBytesSync(bson.byteList);
      return firstPageHasBackgroundImage(file);
    }

    final blank = <String, dynamic>{
      'w': 1000.0,
      'h': 1400.0,
      's': [
        {
          'p': BsonBinary.from([1, 2, 3]),
        },
      ],
    };
    final withBackground = <String, dynamic>{
      ...blank,
      'b': {'e': '.pdf'},
    };

    expect(check([blank]), isFalse);
    expect(check([withBackground]), isTrue);
    expect(check([blank, withBackground]), isFalse);
    expect(check([]), isFalse);

    file.writeAsBytesSync([1, 2]);
    expect(firstPageHasBackgroundImage(file), isFalse);
    expect(firstPageHasBackgroundImage(File('${file.path}.missing')), isFalse);
  });
}
