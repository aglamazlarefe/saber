import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/mcp/mcp_service.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/mcp/proposals_page.dart';

/// Settings for the AI connection (a local server for Claude Code).
class McpSettingsPage extends StatefulWidget {
  const new({super.key});

  @override
  State<McpSettingsPage> createState() => _McpSettingsPageState();
}

class _McpSettingsPageState extends State<McpSettingsPage> {
  late final _portController = TextEditingController(
    text: '${stows.mcpPort.value}',
  );
  String? _portError;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    // The command shows the token, so make sure there is one.
    if (stows.mcpToken.value.isEmpty) McpService.regenerateToken();
  }

  @override
  void dispose() {
    _portController.dispose();
    super.dispose();
  }

  Future<void> _toggle(bool on) async {
    setState(() => _busy = true);
    if (on) {
      await McpService.start();
    } else {
      await McpService.stop();
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _changePort(String text) async {
    final port = int.tryParse(text.trim());
    if (port == null || port < 1024 || port > 65535) {
      setState(() => _portError = t.mcp.portInvalid);
      return;
    }
    setState(() {
      _portError = null;
      _busy = true;
    });
    await McpService.setPort(port);
    if (mounted) setState(() => _busy = false);
  }

  Future<bool> _confirm(String message) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(t.common.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(t.common.continueBtn),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _setAllowAll(bool value) async {
    if (value && !await _confirm(t.mcp.allNotesWarning)) return;
    await McpService.setAccess(
      allowAll: value,
      folders: stows.mcpFolders.value,
    );
  }

  Future<void> _removeFolder(String folder) async {
    await McpService.setAccess(
      allowAll: stows.mcpAllowAll.value,
      folders: [
        for (final item in stows.mcpFolders.value)
          if (item != folder) item,
      ],
    );
  }

  Future<void> _pickFolders() async {
    final folders = {
      ...await McpService.listFolders(),
      ...stows.mcpFolders.value,
    }.toList()..sort();
    if (!mounted) return;
    if (folders.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t.mcp.noFolderAvailable)));
      return;
    }
    final chosen = {...stows.mcpFolders.value};
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(t.mcp.chooseFolders),
          content: SizedBox(
            width: double.maxFinite,
            height: 400,
            child: ListView(
              children: [
                for (final folder in folders)
                  CheckboxListTile(
                    title: Text(folder),
                    value: chosen.contains(folder),
                    onChanged: (value) => setDialogState(() {
                      if (value == true) {
                        chosen.add(folder);
                      } else {
                        chosen.remove(folder);
                      }
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(t.common.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(chosen),
              child: Text(t.common.done),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    await McpService.setAccess(
      allowAll: stows.mcpAllowAll.value,
      folders: result.toList(),
    );
  }

  Future<void> _newToken() async {
    if (!await _confirm(t.mcp.newTokenConfirm)) return;
    McpService.regenerateToken();
  }

  String get _command =>
      'claude mcp add --transport http saber '
      'http://127.0.0.1:${stows.mcpPort.value}/mcp '
      '--header "Authorization: Bearer ${stows.mcpToken.value}"';

  String get _statusText {
    if (McpService.startError.value == McpStartError.portUnavailable) {
      return t.mcp.errorPortUnavailable(port: stows.mcpPort.value);
    }
    if (McpService.startError.value == McpStartError.failed) {
      return t.mcp.errorFailed;
    }
    if (McpService.isRunning.value) {
      return t.mcp.statusOn(port: stows.mcpPort.value);
    }
    if (McpService.stoppedWhenIdle.value) {
      return t.mcp.statusIdle(n: McpService.defaultIdleLimit.inMinutes);
    }
    return t.mcp.statusOff;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t.mcp.title)),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          McpService.isRunning,
          McpService.lastRequest,
          McpService.startError,
          McpService.stoppedWhenIdle,
          McpService.pendingProposals,
          McpService.notificationsAllowed,
          stows.mcpPort,
          stows.mcpToken,
          stows.mcpAllowAll,
          stows.mcpFolders,
          stows.mcpCreateNotes,
          stows.mcpViewPages,
          stows.mcpCreateFlashcards,
        ]),
        builder: (context, _) => ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            SwitchListTile(
              title: Text(t.mcp.enable),
              subtitle: Text(t.mcp.enableSubtitle),
              value: McpService.isRunning.value,
              onChanged: _busy ? null : _toggle,
            ),
            ListTile(
              leading: const Icon(Icons.drive_file_move),
              title: Text(t.mcp.proposals),
              subtitle: Text(
                t.mcp.proposalsPending(n: McpService.pendingProposals.value),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (context) => const ProposalsPage(),
                ),
              ),
            ),
            ListTile(title: Text(t.mcp.status), subtitle: Text(_statusText)),
            ListTile(
              title: Text(t.mcp.lastRequest),
              subtitle: Text(
                McpService.lastRequest.value == null
                    ? t.mcp.noRequest
                    : TimeOfDay.fromDateTime(McpService.lastRequest.value!)
                          .format(context),
              ),
            ),
            if (McpService.isRunning.value &&
                !McpService.notificationsAllowed.value)
              ListTile(
                leading: const Icon(Icons.notifications_off),
                title: Text(t.mcp.notificationsOff),
              ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _portController,
                keyboardType: TextInputType.number,
                enabled: !_busy,
                decoration: InputDecoration(
                  labelText: t.mcp.port,
                  errorText: _portError,
                ),
                onSubmitted: _changePort,
              ),
            ),
            const Divider(),
            ListTile(
              title: Text(t.mcp.folders),
              subtitle: Text(
                stows.mcpAllowAll.value
                    ? t.mcp.allNotes
                    : stows.mcpFolders.value.isEmpty
                    ? t.mcp.noFolders
                    : '',
              ),
            ),
            SwitchListTile(
              title: Text(t.mcp.allNotes),
              subtitle: Text(t.mcp.allNotesWarning),
              value: stows.mcpAllowAll.value,
              onChanged: _setAllowAll,
            ),
            for (final folder in stows.mcpFolders.value)
              ListTile(
                leading: const Icon(Icons.folder),
                title: Text(folder),
                trailing: TextButton(
                  onPressed: () => _removeFolder(folder),
                  child: Text(t.mcp.removeFolder),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: OutlinedButton.icon(
                onPressed: _pickFolders,
                icon: const Icon(Icons.create_new_folder),
                label: Text(t.mcp.addFolder),
              ),
            ),
            SwitchListTile(
              title: Text(t.mcp.createNotes),
              subtitle: Text(t.mcp.createNotesSubtitle),
              value: stows.mcpCreateNotes.value,
              onChanged: (value) => stows.mcpCreateNotes.value = value,
            ),
            SwitchListTile(
              title: Text(t.mcp.viewPages),
              subtitle: Text(t.mcp.viewPagesSubtitle),
              value: stows.mcpViewPages.value,
              onChanged: (value) => stows.mcpViewPages.value = value,
            ),
            SwitchListTile(
              title: Text(t.mcp.createFlashcards),
              subtitle: Text(t.mcp.createFlashcardsSubtitle),
              value: stows.mcpCreateFlashcards.value,
              onChanged: (value) => stows.mcpCreateFlashcards.value = value,
            ),
            const Divider(),
            ListTile(
              title: Text(t.mcp.token),
              subtitle: Text(t.mcp.tokenSubtitle),
              trailing: OutlinedButton(
                onPressed: _newToken,
                child: Text(t.mcp.newToken),
              ),
            ),
            ListTile(
              title: Text(t.mcp.command),
              subtitle: Text(t.mcp.commandSubtitle),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          _command,
                          style: const TextStyle(fontFamily: 'monospace'),
                        ),
                      ),
                      IconButton(
                        tooltip: t.mcp.copy,
                        icon: const Icon(Icons.copy),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: _command),
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(
                            context,
                          ).showSnackBar(SnackBar(content: Text(t.mcp.copied)));
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.privacy_tip),
              title: Text(t.mcp.privacy),
            ),
            ListTile(
              leading: const Icon(Icons.battery_alert),
              title: Text(t.mcp.battery),
            ),
          ],
        ),
      ),
    );
  }
}
