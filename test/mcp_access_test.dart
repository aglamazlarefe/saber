import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/mcp/mcp_access.dart';

void main() {
  group('McpAccess.normalisePath', () {
    test('cleans separators and rejects dot segments', () {
      expect(McpAccess.normalisePath('Physics/Week 3'), '/Physics/Week 3');
      expect(McpAccess.normalisePath('/Physics//Week 3/'), '/Physics/Week 3');
      expect(McpAccess.normalisePath(r'\Physics\x'), '/Physics/x');
      expect(McpAccess.normalisePath('/'), '/');
      expect(McpAccess.normalisePath('/a/../b'), isNull);
      expect(McpAccess.normalisePath('/a/./b'), isNull);
      expect(McpAccess.normalisePath('/a/..'), isNull);
      expect(McpAccess.normalisePath('/a/\u0000b'), isNull);
    });
  });

  group('McpAccess.allows', () {
    test('an allowed folder covers its subfolders and nothing else', () {
      const access = McpAccess(folders: ['/Physics']);
      expect(access.allows('/Physics'), isTrue);
      expect(access.allows('/Physics/Week 3'), isTrue);
      expect(access.allows('/Physics/Labs/Lab 1'), isTrue);
      expect(access.allows('/Physicsx/a'), isFalse);
      expect(access.allows('/Chemistry/a'), isFalse);
      expect(access.allows('/a'), isFalse);
    });

    test('no folders means nothing is visible', () {
      expect(const McpAccess().isEmpty, isTrue);
      expect(const McpAccess().allows('/Physics/a'), isFalse);
    });

    test('allowAll covers every note except the trash', () {
      const access = McpAccess(allowAll: true);
      expect(access.isEmpty, isFalse);
      expect(access.allows('/Chemistry/a'), isTrue);
      expect(access.allows('${TrashManager.rootPath}/item/a'), isFalse);
      expect(access.allows(TrashManager.rootPath), isFalse);
    });

    test('folderOf and stripNoteExtension', () {
      expect(McpAccess.folderOf('/Physics/Week 3'), '/Physics');
      expect(McpAccess.folderOf('/Week 3'), '/');
      expect(McpAccess.stripNoteExtension('/a/b.sbn2'), '/a/b');
      expect(McpAccess.stripNoteExtension('/a/b.sbn'), '/a/b');
      expect(McpAccess.stripNoteExtension('/a/b'), '/a/b');
    });
  });
}
