import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/theming/adaptive_alert_dialog.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/i18n/strings.g.dart';

/// Tells the user that a trash operation failed.
Future<void> showTrashError(BuildContext context, String message) => showDialog(
  context: context,
  builder: (context) => AdaptiveAlertDialog(
    title: Text(t.home.trash.title),
    content: Text(message),
    actions: [
      CupertinoDialogAction(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(t.common.done),
      ),
    ],
  ),
);

/// Opens [TrashPage]. Hidden while the trash is empty.
class const TrashButton({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: TrashManager.changes,
      builder: (context, _, _) {
        if (!TrashManager.hasItems) return const SizedBox.shrink();
        return IconButton(
          tooltip: t.home.trash.title,
          icon: const Icon(Icons.restore_from_trash),
          onPressed: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (context) => const TrashPage())),
        );
      },
    );
  }
}

/// Lists the deleted notes, which can be restored or deleted forever.
class const TrashPage({super.key}) extends StatefulWidget {
  @override
  State<TrashPage> createState() => _TrashPageState();
}

class _TrashPageState extends State<TrashPage> {
  static final log = Logger('TrashPage');

  List<TrashItem>? items;
  var busy = false;

  @override
  void initState() {
    super.initState();
    TrashManager.changes.addListener(loadItems);
    loadItems();
  }

  @override
  void dispose() {
    TrashManager.changes.removeListener(loadItems);
    super.dispose();
  }

  Future<void> loadItems() async {
    final newItems = await TrashManager.listItems();
    if (mounted) setState(() => items = newItems);
  }

  Future<void> run(Future<void> Function() action, String errorMessage) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (e, st) {
      log.severe(e, e, st);
      if (mounted) await showTrashError(context, errorMessage);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> confirm(String message, String action) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AdaptiveAlertDialog(
        title: Text(action),
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(t.common.cancel),
          ),
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(true),
            isDestructiveAction: true,
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> deleteForever(TrashItem item) async {
    final confirmed = await confirm(
      t.home.trash.confirmDeleteForever(name: item.name),
      t.home.trash.deleteForever,
    );
    if (!confirmed) return;
    await run(
      () => TrashManager.deleteForever([item.id]),
      t.home.trash.deleteFailed,
    );
  }

  Future<void> emptyTrash() async {
    // Only delete what the user can see
    final ids = [for (final item in items ?? const <TrashItem>[]) item.id];
    final confirmed = await confirm(
      t.home.trash.confirmEmpty,
      t.home.trash.emptyTrash,
    );
    if (!confirmed) return;
    await run(() => TrashManager.deleteForever(ids), t.home.trash.deleteFailed);
  }

  Widget buildItem(TrashItem item) {
    final preview = item.previewFile;
    final daysLeft = item.daysLeft();
    final folder = item.parentFolder == '/'
        ? t.home.trash.rootFolder
        : item.parentFolder.substring(1, item.parentFolder.length - 1);
    const fallbackIcon = Icon(Icons.description);
    return ListTile(
      leading: SizedBox.square(
        dimension: 56,
        child: preview == null
            ? fallbackIcon
            : Image.file(
                preview,
                fit: .cover,
                alignment: .topCenter,
                errorBuilder: (context, _, _) => fallbackIcon,
              ),
      ),
      title: Text(item.name),
      subtitle: Text(
        '$folder\n'
        '${daysLeft == null ? t.home.trash.keptUntilDeleted : t.home.trash.daysLeft(n: daysLeft)}',
      ),
      isThreeLine: true,
      trailing: Row(
        mainAxisSize: .min,
        children: [
          IconButton(
            tooltip: t.home.trash.restore,
            icon: const Icon(Icons.restore),
            onPressed: busy
                ? null
                : () => run(
                    () => TrashManager.restore(item.id),
                    t.home.trash.restoreFailed,
                  ),
          ),
          IconButton(
            tooltip: t.home.trash.deleteForever,
            icon: const Icon(Icons.delete_forever),
            onPressed: busy ? null : () => deleteForever(item),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = this.items;
    return Scaffold(
      appBar: AppBar(
        title: Text(t.home.trash.title),
        actions: [
          if (items != null && items.isNotEmpty)
            IconButton(
              tooltip: t.home.trash.emptyTrash,
              icon: const Icon(Icons.delete_sweep),
              onPressed: busy ? null : emptyTrash,
            ),
        ],
      ),
      body: switch (items) {
        null => const SizedBox.shrink(),
        [] => Center(child: Text(t.home.trash.empty)),
        _ => ListView.builder(
          itemCount: items.length,
          itemBuilder: (context, index) => buildItem(items[index]),
        ),
      },
    );
  }
}
