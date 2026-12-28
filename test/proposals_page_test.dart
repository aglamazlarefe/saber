import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/mcp/mcp_proposals.dart';
import 'package:saber/data/mcp/mcp_service.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/mcp/proposals_page.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  setupMockFlutterSecureStorage();
  FlavorConfig.setup();

  testWidgets('proposals can be selected together', (tester) async {
    McpProposal proposal(
      String id,
      String folder, [
      McpProposalStatus status = McpProposalStatus.pending,
    ]) => McpProposal(
      id: id,
      notePath: '/note $id',
      folder: folder,
      reason: 'reason',
      created: DateTime(2026),
      status: status,
    );
    await tester.runAsync(() async {
      final store = await McpService.proposals();
      await store.mutate((items) async {
        items
          ..clear()
          ..addAll([
            proposal('1', '/A'),
            proposal('2', '/A'),
            proposal('3', '/B'),
            proposal('4', '/B', McpProposalStatus.applied),
          ]);
      });
    });
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          home: const ProposalsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    List<bool?> values() => [
      for (final box in tester.widgetList<Checkbox>(find.byType(Checkbox)))
        box.value,
    ];
    final all = find.textContaining(t.backup.restore.selectAll);

    // all, folder A, its two notes, and the pending note of folder B
    expect(values(), [false, false, false, false, false]);

    await tester.tap(find.text(t.mcp.moveTo(folder: '/A')));
    await tester.pump();
    expect(values(), [null, true, true, true, false]);

    await tester.tap(all);
    await tester.pump();
    expect(values(), [true, true, true, true, true]);
    expect(find.text(t.mcp.apply), findsOneWidget);

    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(values(), [false, false, false, false, false]);
    expect(find.text(t.mcp.apply), findsNothing);
  });
}
