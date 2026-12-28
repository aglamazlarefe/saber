import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/components/toolbar/color_bar.dart';
import 'package:saber/components/toolbar/drag_handle.dart';
import 'package:saber/data/editor/note_colors.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/editor/recent_colors.dart';
import 'package:saber/data/extensions/color_extensions.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/tools/favourite_pen.dart';
import 'package:saber/data/tools/pen.dart';
import 'package:sbn/tool_id.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  const translucent = Color(0x80AA0000);

  setUp(() {
    stows.favouritePens.value = [];
    stows.pinnedColors.value = [];
    Pen.straightLine = false;
  });

  /// Draws a bent line with [pen] on a new page.
  Stroke draw(Pen pen) {
    final page = EditorPage();
    pen.onDragStart(const Offset(100, 100), page, 0, 0.5);
    pen.onDragUpdate(const Offset(150, 180), 0.5);
    pen.onDragUpdate(const Offset(300, 200), 0.5);
    return pen.onDragEnd()!;
  }

  Stroke reload(Stroke stroke) => Stroke.fromJson(
    stroke.toJson(),
    fileVersion: 19,
    pageIndex: 0,
    page: stroke.page,
  );

  test('new tool ids are appended, so saved indices keep their meaning', () {
    expect(ToolId.values.map((toolId) => toolId.id), [
      'Highlighter',
      'fountainPen',
      'ballpointPen',
      'Pencil',
      'ShapePen',
      'Eraser',
      'Select',
      'TextEditingTool',
      'LaserPointer',
      'brushPen',
      'feltTipPen',
      'tape',
    ]);
  });

  test('the new pens are layered next to the ballpoint', () {
    final strokes = [
      for (final pen in [
        Pen.fountainPen(),
        Pen.feltTipPen(),
        Pen.brushPen(),
        Pen.ballpointPen(),
      ])
        draw(pen),
    ]..sort(EditorPage.compareStrokes);
    expect(strokes.map((stroke) => stroke.toolId), [
      ToolId.ballpointPen,
      ToolId.brushPen,
      ToolId.feltTipPen,
      ToolId.fountainPen,
    ]);
  });

  test('a felt-tip stroke has a constant width', () {
    final stroke = reload(draw(Pen.feltTipPen()..color = translucent));
    expect(stroke.toolId, ToolId.feltTipPen);
    expect(stroke.options.thinning, 0);
    expect(stroke.pressureEnabled, isFalse);
    expect(stroke.color.toARGB32(), translucent.toARGB32());
  });

  test('a brush stroke is tapered and follows the pressure', () {
    final pen = Pen.brushPen()..color = translucent;
    final stroke = reload(draw(pen));
    expect(stroke.toolId, ToolId.brushPen);
    expect(stroke.pressureEnabled, isTrue);
    expect(stroke.options.thinning, 0.9);
    expect(stroke.options.start.taperEnabled, isTrue);
    expect(stroke.options.end.taperEnabled, isTrue);
    expect(stroke.options.end.customTaper, pen.options.size * 3);
    expect(stroke.color.toARGB32(), translucent.toARGB32());
    expect(pen.options.end.taperEnabled, isFalse);
  });

  test('a straight line has just its two ends', () {
    Pen.straightLine = true;
    final pen = Pen.ballpointPen();
    final stroke = draw(pen);
    expect(stroke.length, 3);
    final bounds = stroke.highQualityPath.getBounds();
    expect(bounds.left, closeTo(100, pen.options.size));
    expect(bounds.right, closeTo(300, pen.options.size));
    // the bend at (150, 180) is gone
    expect(stroke.highQualityPath.contains(const Offset(150, 180)), isFalse);
    expect(stroke.highQualityPath.contains(const Offset(200, 150)), isTrue);

    Pen.selectDefaultPen();
    expect(Pen.straightLine, isFalse);
  });

  test('the line being drawn stays the same stroke', () {
    Pen.straightLine = true;
    final pen = Pen.ballpointPen()
      ..onDragStart(const Offset(100, 100), EditorPage(), 0, null);
    final live = Pen.currentStroke;
    pen.onDragUpdate(const Offset(150, 180), null);
    pen.onDragUpdate(const Offset(300, 200), null);
    expect(Pen.currentStroke, same(live));
    expect(live!.length, 2);
    pen.onDragEnd();
  });

  test('opacity survives the note colors and inversion', () {
    final colors = NoteColors()
      ..setColorOf(.brushPen, translucent)
      ..recent.save(translucent);
    final loaded = NoteColors.fromJson(colors.toJson());
    expect(loaded.colorOf(.brushPen).toARGB32(), translucent.toARGB32());
    expect(loaded.colorOf(.feltTipPen), NoteColors.defaultColor);
    // recent colors are offered without the opacity
    expect(loaded.recent.positioned, ['${0xFFAA0000}']);
    expect(translucent.withInversion().a, translucent.a);
  });

  group('favourite pens', () {
    const favourite = FavouritePen(
      toolId: .brushPen,
      size: 7,
      color: translucent,
    );

    test('round trip', () {
      FavouritePen.add(favourite);
      FavouritePen.add(favourite);
      expect(FavouritePen.all, [favourite]);

      final pen = favourite.createPen();
      expect(pen.toolId, ToolId.brushPen);
      expect(pen.options.size, 7);

      FavouritePen.remove(favourite);
      expect(stows.favouritePens.value, isEmpty);
    });

    test('invalid entries are ignored', () {
      stows.favouritePens.value = [
        'not json',
        '[]',
        '{}',
        '{"t":"Eraser","s":3,"c":0}',
        '{"t":"brushPen","s":"big","c":0}',
        '{"t":"brushPen","s":-1,"c":0}',
        favourite.encode(),
      ];
      expect(FavouritePen.all, [favourite]);
    });
  });

  test('pinning and unpinning a color notifies the pref', () {
    var notifications = 0;
    void listener() => notifications++;
    stows.pinnedColors.addListener(listener);
    addTearDown(() => stows.pinnedColors.removeListener(listener));

    const color = '${0xFFAA0000}';
    ColorBar.toggleColorPinned(color, RecentColors());
    expect(stows.pinnedColors.value, [color]);
    expect(notifications, 1);

    ColorBar.toggleColorPinned(color, RecentColors());
    expect(stows.pinnedColors.value, isEmpty);
    expect(notifications, 2);
  });

  test('the toolbar docks to the nearest edge', () {
    const screen = Size(1280, 800);
    AxisDirection? edge(double x, double y) =>
        ToolbarDragHandle.edgeFor(Offset(x, y), screen);
    expect(edge(10, 400), AxisDirection.left);
    expect(edge(1270, 400), AxisDirection.right);
    expect(edge(640, 10), AxisDirection.up);
    expect(edge(640, 790), AxisDirection.down);
    expect(edge(640, 400), isNull);
  });
}
