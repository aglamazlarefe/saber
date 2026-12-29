import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/mcp/mcp_settings_page.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  setupMockFlutterSecureStorage();
  FlavorConfig.setup();

  for (final size in const [Size(1280, 800), Size(400, 800)]) {
    testWidgets('a folder can be chosen at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        await FileManager.init();
        await Directory('${FileManager.documentsDirectory}/Mcp fizik')
            .create(recursive: true);
      });
      stows.mcpFolders.value = const [];

      await tester.pumpWidget(
        TranslationProvider(child: const MaterialApp(home: McpSettingsPage())),
      );
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text(t.mcp.addFolder),
        100,
        // the port field is scrollable too
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text(t.mcp.addFolder));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }

      await tester.scrollUntilVisible(
        find.text('/Mcp fizik'),
        50,
        scrollable: find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text('/Mcp fizik'));
      await tester.pump();
      await tester.tap(find.text(t.common.done));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect(stows.mcpFolders.value, ['/Mcp fizik']);
    });
  }

  testWidgets('creating notes and flashcards can be turned off', (
    tester,
  ) async {
    await tester.pumpWidget(
      TranslationProvider(child: const MaterialApp(home: McpSettingsPage())),
    );
    for (final (label, stow) in [
      (t.mcp.createNotes, stows.mcpCreateNotes),
      (t.mcp.createFlashcards, stows.mcpCreateFlashcards),
    ]) {
      addTearDown(() => stow.value = true);
      expect(stow.value, isTrue);
      final title = find.text(label);
      await tester.scrollUntilVisible(
        title,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(title);
      await tester.pumpAndSettle();
      expect(stow.value, isFalse);
    }
  });

  testWidgets('seeing pages as images has to be turned on', (tester) async {
    addTearDown(() => stows.mcpViewPages.value = false);
    expect(stows.mcpViewPages.value, isFalse);
    await tester.pumpWidget(
      TranslationProvider(child: const MaterialApp(home: McpSettingsPage())),
    );
    final title = find.text(t.mcp.viewPages);
    await tester.scrollUntilVisible(
      title,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(title);
    await tester.pumpAndSettle();
    await tester.tap(title);
    await tester.pumpAndSettle();
    expect(stows.mcpViewPages.value, isTrue);
  });
}
