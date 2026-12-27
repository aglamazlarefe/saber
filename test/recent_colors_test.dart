import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saber/components/toolbar/color_bar.dart';
import 'package:saber/data/editor/recent_colors.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();

  FlavorConfig.setup();

  setUp(() {
    stows.pinnedColors.value = [];
    stows.dontSavePresetColors.value = false;
    stows.recentColorsLength.value = 5;
  });

  String str(Color color) => color.toARGB32().toString();
  const red = Color(0xFFFF0000);
  const green = Color(0xFF00FF00);
  const blue = Color(0xFF0000FF);
  const black = Color(0xFF000000);
  const white = Color(0xFFFFFFFF);

  group('recentColors.save', () {
    test('adds to the front of positioned and end of chronological', () {
      final recentColors = _newRecentColors();

      recentColors.positioned.add('hello');
      recentColors.chronological.add('hello');

      recentColors.save(black);

      expect(recentColors.positioned, [str(black), 'hello']);
      expect(recentColors.chronological, ['hello', str(black)]);
    });

    test('does not change position of existing color', () {
      final recentColors = _newRecentColors();

      recentColors.save(black);
      recentColors.save(white);
      expect(recentColors.positioned, [str(white), str(black)]);
      expect(recentColors.chronological, [str(black), str(white)]);

      recentColors.save(black); // use black again
      expect(recentColors.positioned, [str(white), str(black)]);
      expect(recentColors.chronological, [str(white), str(black)]);
    });

    test('replaces the oldest color in-place when full', () {
      final recentColors = _newRecentColors();

      stows.recentColorsLength.value = 2;

      recentColors.save(red);
      recentColors.save(green);
      expect(recentColors.positioned, [str(green), str(red)]);
      expect(recentColors.chronological, [str(red), str(green)]);

      recentColors.save(blue);

      // red was the oldest, so its position should be replaced by blue
      expect(recentColors.positioned, [str(green), str(blue)]);
      expect(recentColors.chronological, [str(green), str(blue)]);
    });

    test('does not resave pinned colors', () {
      final recentColors = _newRecentColors();

      stows.pinnedColors.value = [str(white)];
      recentColors.save(white);

      expect(recentColors.positioned, isEmpty);
      expect(recentColors.chronological, isEmpty);
    });

    test('does not save preset colors when dontSavePresets is true', () {
      final recentColors = _newRecentColors();
      stows.dontSavePresetColors.value = true;

      final presetColor = ColorBar.colorPresets.first.color;
      recentColors.save(presetColor);

      expect(recentColors.positioned, isEmpty);
      expect(recentColors.chronological, isEmpty);
    });

    test('saves preset colors when dontSavePresets is false', () {
      final recentColors = _newRecentColors();
      stows.dontSavePresetColors.value = false;

      final presetColor = ColorBar.colorPresets.first.color;
      recentColors.save(presetColor);

      expect(recentColors.positioned, isNotEmpty);
      expect(recentColors.chronological, isNotEmpty);
    });

    test('saves custom colors even when dontSavePresets is true', () {
      final recentColors = _newRecentColors();
      stows.dontSavePresetColors.value = true;

      const color = Color(0xFF123456);
      recentColors.save(color);

      expect(recentColors.positioned, [str(color)]);
      expect(recentColors.chronological, [str(color)]);
    });
  });

  group('RecentColors.truncate', () {
    test('truncates to length, respecting chronological order', () {
      final recentColors = _newRecentColors();

      recentColors.save(red);
      recentColors.save(blue);
      recentColors.save(green);
      recentColors.save(white);
      recentColors.save(black);
      recentColors.save(red);
      expect(recentColors.positioned.length, 5);

      recentColors.truncate(2);
      expect(recentColors.positioned, [str(black), str(red)]);
      expect(recentColors.chronological, [str(black), str(red)]);
    });

    test('does nothing if already length', () {
      final recentColors = _newRecentColors();

      recentColors.save(red);
      recentColors.save(blue);
      recentColors.save(green);
      recentColors.save(white);
      recentColors.save(black);
      expect(recentColors.positioned.length, 5);

      recentColors.truncate(5);
      expect(recentColors.positioned.length, 5);

      recentColors.truncate(100);
      expect(recentColors.positioned.length, 5);
    });
  });

  group('RecentColors.remove', () {
    test('pops the first position', () {
      final recentColors = _newRecentColors();
      recentColors.save(red);
      recentColors.save(green);
      recentColors.save(blue);
      recentColors.save(white);
      recentColors.save(black);
      expect(recentColors.chronological, [
        str(red),
        str(green),
        str(blue),
        str(white),
        str(black),
      ]);
      expect(recentColors.positioned, [
        str(black),
        str(white),
        str(blue),
        str(green),
        str(red),
      ]);

      recentColors.remove(black);
      expect(recentColors.chronological, [
        str(red),
        str(green),
        str(blue),
        str(white),
        // black removed
      ]);
      expect(recentColors.positioned, [
        // black removed
        str(white),
        str(blue),
        str(green),
        str(red),
      ]);
    });

    test('swaps with the first position for other positions', () {
      final recentColors = _newRecentColors();
      recentColors.save(red);
      recentColors.save(green);
      recentColors.save(blue);
      recentColors.save(white);
      recentColors.save(black);
      expect(recentColors.chronological, [
        str(red),
        str(green),
        str(blue),
        str(white),
        str(black),
      ]);
      expect(recentColors.positioned, [
        str(black),
        str(white),
        str(blue),
        str(green),
        str(red),
      ]);

      recentColors.remove(green);
      expect(recentColors.chronological, [
        str(red),
        // green removed
        str(blue),
        str(white),
        str(black),
      ]);
      expect(recentColors.positioned, [
        str(white),
        str(blue),
        str(black), // replacing green
        str(red),
      ]);
    });

    test('does nothing for an absent color', () {
      final recentColors = _newRecentColors();

      recentColors.save(red);
      expect(recentColors.chronological, [str(red)]);
      expect(recentColors.positioned, [str(red)]);

      recentColors.remove(blue);
      expect(recentColors.chronological, [str(red)]);
      expect(recentColors.positioned, [str(red)]);
    });
  });
}

RecentColors _newRecentColors() => RecentColors();
