import 'dart:async';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/settings/settings_button.dart';
import 'package:saber/components/settings/settings_group.dart';
import 'package:saber/components/settings/settings_selection.dart';
import 'package:saber/components/settings/settings_switch.dart';
import 'package:saber/components/theming/adaptive_alert_dialog.dart';
import 'package:saber/components/theming/adaptive_toggle_buttons.dart';
import 'package:saber/data/backup/backup_manager.dart';
import 'package:saber/data/backup/backup_policy.dart';
import 'package:saber/data/backup/backup_state.dart';
import 'package:saber/data/backup/remote_backup.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/backup/backup_messages.dart';
import 'package:saber/pages/backup/restore_page.dart';

enum _BackupAction { restore, saveCopy, delete }

/// Makes, lists and restores backups.
class BackupPage extends StatefulWidget {
  new({super.key, BackupManager? manager})
    : manager = manager ?? BackupManager.instance;

  final BackupManager manager;

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  static final log = Logger('BackupPage');

  static final schedulePref = TransformedStow(
    stows.backupSchedule,
    (BackupSchedule value) => value.index,
    (int value) => BackupSchedule.values[value],
  );

  BackupManager get manager => widget.manager;
  RemoteBackupStore get remote => manager.remote;

  late final AppLifecycleListener lifecycleListener;
  late final changes = Listenable.merge([
    manager.state,
    manager.progress,
    manager.localBackups,
    remote.account,
  ]);

  var isSigningIn = false;

  /// Null while loading.
  List<RemoteBackup>? remoteBackups;
  Object? remoteError;
  DateTime? shownUpload;

  bool get isBusy => manager.progress.value != null;

  @override
  void initState() {
    super.initState();
    lifecycleListener = AppLifecycleListener(onResume: refresh);
    remote.account.addListener(loadRemoteBackups);
    manager.state.addListener(onStateChanged);
    refresh();
    loadRemoteBackups();
  }

  @override
  void dispose() {
    lifecycleListener.dispose();
    remote.account.removeListener(loadRemoteBackups);
    manager.state.removeListener(onStateChanged);
    if (isSigningIn) remote.cancelSignIn();
    super.dispose();
  }

  Future<void> refresh() async {
    try {
      await manager.refresh();
    } catch (e, st) {
      log.warning('Failed to list the backups: $e', e, st);
    }
  }

  void onStateChanged() {
    final lastUpload = manager.state.value?.lastUpload;
    if (lastUpload == shownUpload) return;
    shownUpload = lastUpload;
    loadRemoteBackups();
  }

  Future<void> loadRemoteBackups() async {
    final account = remote.account.value;
    setState(() {
      remoteBackups = null;
      remoteError = null;
    });
    if (!remote.isConfigured || account == null) return;
    List<RemoteBackup>? backups;
    Object? error;
    try {
      backups = await remote.list();
    } catch (e, st) {
      log.warning('Failed to list the remote backups: $e', e, st);
      error = e;
    }
    if (!mounted || remote.account.value != account) return;
    setState(() {
      remoteBackups = backups;
      remoteError = error;
    });
  }

  Future<void> showMessage(String message) async {
    if (mounted) await showBackupMessage(context, message);
  }

  /// Runs [action], showing a message if it fails.
  Future<void> run(Future<void> Function() action) async {
    try {
      await action();
    } catch (e, st) {
      log.severe('$e', e, st);
      await showMessage(errorMessageOf(e));
    }
  }

  Future<void> backUp() => run(() async {
    final result = await manager.backUp(.fromStows());
    switch (result) {
      case .busy:
        await showMessage(t.backup.errors.busy);
      case .unchanged:
        await showMessage(t.backup.unchanged);
      case .failed:
        final error = manager.state.value?.lastError ?? BackupErrorKind.other;
        await showMessage(
          '${t.backup.status.failed}\n${backupErrorMessage(error)}',
        );
      case .created || .createdIncomplete:
        // Shown at the top of the page
        break;
    }
  });

  Future<void> uploadNow() => run(() async {
    final settings = BackupSettings.fromStows();
    if (settings.onlyOnWifi && !await BackupManager.isOnWifi()) {
      return showMessage(t.backup.drive.noWifi);
    }
    if (!await manager.uploadPending(settings)) {
      await showMessage(t.backup.errors.busy);
    }
  });

  Future<void> signIn() async {
    setState(() => isSigningIn = true);
    try {
      await remote.signIn();
      unawaited(run(() => manager.uploadPending(.fromStows(), again: true)));
    } catch (e, st) {
      log.warning('Failed to sign in: $e', e, st);
      if (e case RemoteBackupException(kind: .cancelled)) return;
      await showMessage(errorMessageOf(e));
    } finally {
      isSigningIn = false;
      if (mounted) setState(() {});
    }
  }

  Future<bool> confirmDelete(DateTime date) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AdaptiveAlertDialog(
        title: Text(t.backup.list.delete),
        content: Text(
          t.backup.list.confirmDelete(date: formatBackupDate(context, date)),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(t.common.cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(t.backup.list.delete),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> openBackup(File zip) async {
    final contents = await BackupManager.readContents(zip);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) =>
            RestorePage(manager: manager, zip: zip, contents: contents),
      ),
    );
  }

  void onLocalAction(LocalBackup backup, _BackupAction action) => run(() async {
    switch (action) {
      case .restore:
        await openBackup(backup.file);
      case .saveCopy:
        await FileManager.exportLargeFile(backup.file, context: context);
      case .delete:
        if (await confirmDelete(backup.createdAt)) {
          await manager.deleteLocal(backup);
        }
    }
  });

  void onRemoteAction(RemoteBackup backup, _BackupAction action) =>
      run(() async {
        switch (action) {
          case .restore:
            final zip = await manager.download(backup);
            if (zip == null) return showMessage(t.backup.errors.busy);
            try {
              await openBackup(zip);
            } finally {
              await BackupManager.clearImportFolder();
            }
          case .delete:
            if (!await confirmDelete(backup.createdAt)) return;
            await remote.delete(backup);
            await loadRemoteBackups();
          case .saveCopy:
            break;
        }
      });

  Future<void> restoreFromFile() => run(() async {
    final picked = await FilePicker.pickFile();
    if (picked == null) return;
    try {
      var zip = switch (picked.path) {
        final path? => File(path),
        null => null,
      };
      if (zip == null) {
        final folder = await BackupManager.prepareImportFolder();
        zip = File('${folder.path}/backup.zip');
        await picked.readAsByteStream().cast<List<int>>().pipe(zip.openWrite());
      }
      await openBackup(zip);
    } finally {
      await BackupManager.clearImportFolder();
      // The picker makes a copy of the file on Android and iOS
      if (Platform.isAndroid || Platform.isIOS) {
        await FilePicker.clearTemporaryFiles();
      }
    }
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t.backup.title)),
    body: ListenableBuilder(
      listenable: changes,
      builder: (context, _) => ListView(
        padding: const .only(bottom: 32),
        children: [
          buildStatus(context),
          buildSchedule(),
          buildDrive(context),
          buildLocalBackups(context),
          if (remote.account.value != null) buildRemoteBackups(context),
        ],
      ),
    ),
  );

  Widget buildStatus(BuildContext context) {
    final state = manager.state.value;
    final colorScheme = ColorScheme.of(context);
    final outcome = state?.lastOutcome;
    final lastComplete = state?.lastComplete;
    return SettingsGroup(
      title: t.backup.status.title,
      children: [
        ListTile(
          leading: switch (outcome) {
            null => const Icon(Icons.cloud_off),
            .complete => Icon(Icons.check_circle, color: colorScheme.primary),
            .incomplete ||
            .failed => Icon(Icons.warning_amber, color: colorScheme.error),
          },
          title: Text(
            outcome == null
                ? t.backup.status.never
                : formatBackupDate(context, state!.lastAttempt!),
          ),
          subtitle: outcome == null
              ? null
              : Text(
                  [
                    ...switch (outcome) {
                      .complete => [
                        t.backup.status.complete(n: state!.noteCount),
                      ],
                      .incomplete => [
                        t.backup.status.incomplete,
                        summariseNames(state!.failedNotes),
                      ],
                      .failed => [
                        t.backup.status.failed,
                        backupErrorMessage(state!.lastError ?? .other),
                      ],
                    },
                    if (outcome != .complete && lastComplete != null)
                      t.backup.status.lastComplete(
                        date: formatBackupDate(context, lastComplete),
                      ),
                  ].join('\n'),
                ),
        ),
        BackupProgressView(manager: manager),
        SettingsButton(
          title: t.backup.backUpNow,
          subtitle: t.backup.backUpNowDescription,
          icon: Icons.backup,
          onPressed: isBusy ? null : backUp,
        ),
      ],
    );
  }

  Widget buildSchedule() => SettingsGroup(
    title: t.backup.schedule.title,
    children: [
      SettingsSelection(
        title: t.backup.schedule.label,
        subtitle: t.backup.schedule.description,
        icon: Icons.schedule,
        pref: schedulePref,
        optionsWidth: 88,
        options: [
          for (final (schedule, label) in [
            (BackupSchedule.off, t.backup.schedule.disabled),
            (BackupSchedule.daily, t.backup.schedule.daily),
            (BackupSchedule.weekly, t.backup.schedule.weekly),
          ])
            ToggleButtonsOption(schedule.index, Text(label)),
        ],
      ),
      SettingsSelection(
        title: t.backup.schedule.keep,
        subtitle: t.backup.schedule.keepDescription,
        icon: Icons.layers,
        pref: stows.backupsToKeep,
        options: const [
          ToggleButtonsOption(3, Text('3')),
          ToggleButtonsOption(5, Text('5')),
          ToggleButtonsOption(10, Text('10')),
        ],
      ),
      if (remote.isConfigured)
        SettingsSwitch(
          title: t.backup.schedule.onlyOnWifi,
          subtitle: t.backup.schedule.onlyOnWifiDescription,
          icon: Icons.wifi,
          pref: stows.backupOnlyOnWifi,
        ),
    ],
  );

  Widget buildDrive(BuildContext context) {
    if (!remote.isConfigured) {
      return SettingsGroup(
        title: t.backup.drive.title,
        children: [
          ListTile(
            leading: const Icon(Icons.cloud_off),
            title: Text(t.backup.drive.notConfigured),
            subtitle: Text(t.backup.drive.notConfiguredDescription),
          ),
        ],
      );
    }

    final account = remote.account.value;
    return SettingsGroup(
      title: t.backup.drive.title,
      children: [
        if (isSigningIn)
          ListTile(
            leading: const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(),
            ),
            title: Text(t.backup.drive.signingIn),
            trailing: TextButton(
              onPressed: remote.cancelSignIn,
              child: Text(t.common.cancel),
            ),
          )
        else if (account == null)
          SettingsButton(
            title: t.backup.drive.signIn,
            subtitle: t.backup.drive.signInDescription,
            icon: Icons.login,
            onPressed: signIn,
          )
        else ...[
          ListTile(
            leading: const Icon(Icons.account_circle),
            title: Text(t.backup.drive.signedInAs),
            subtitle: Text(account),
          ),
          buildUploadStatus(context, manager.state.value),
          SettingsButton(
            title: t.backup.drive.signOut,
            subtitle: t.backup.drive.signOutDescription,
            icon: Icons.logout,
            onPressed: isBusy ? null : () => run(remote.signOut),
          ),
        ],
        ListTile(
          leading: const Icon(Icons.lock_open),
          title: Text(
            t.backup.drive.notEncrypted,
            style: const TextStyle(fontSize: 14),
          ),
        ),
      ],
    );
  }

  Widget buildUploadStatus(BuildContext context, BackupState? state) {
    final lastUpload = state?.lastUpload;
    final error = state?.uploadError;
    final isPending = state?.pendingUpload != null;
    return ListTile(
      leading: Icon(
        error != null
            ? Icons.warning_amber
            : isPending
            ? Icons.cloud_upload
            : Icons.cloud_done,
        color: error != null ? ColorScheme.of(context).error : null,
      ),
      title: Text(
        lastUpload == null
            ? t.backup.drive.neverUploaded
            : t.backup.drive.lastUpload(
                date: formatBackupDate(context, lastUpload),
              ),
      ),
      subtitle: error != null
          ? Text(t.backup.drive.uploadFailed(reason: remoteErrorMessage(error)))
          : isPending
          ? Text(t.backup.drive.waiting)
          : null,
      trailing: isPending
          ? IconButton(
              tooltip: t.backup.drive.uploadNow,
              icon: const Icon(Icons.upload),
              onPressed: isBusy ? null : uploadNow,
            )
          : null,
    );
  }

  Widget buildLocalBackups(BuildContext context) {
    final backups = manager.localBackups.value;
    return SettingsGroup(
      title: t.backup.list.local,
      children: [
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: Text(
            t.backup.list.localDescription,
            style: const TextStyle(fontSize: 14),
          ),
        ),
        if (backups == null)
          ListTile(title: Text(t.backup.list.loading))
        else if (backups.isEmpty)
          ListTile(title: Text(t.backup.list.noLocal))
        else
          for (final backup in backups)
            buildBackup(
              context,
              date: backup.createdAt,
              details: [
                t.backup.list.notes(n: backup.manifest.noteCount),
                formatBackupSize(backup.size),
                if (!backup.manifest.isComplete) t.backup.list.incomplete,
              ],
              actions: _BackupAction.values,
              onAction: (action) => onLocalAction(backup, action),
            ),
        SettingsButton(
          title: t.backup.list.fromFile,
          subtitle: t.backup.list.fromFileDescription,
          icon: Icons.folder_open,
          onPressed: isBusy ? null : restoreFromFile,
        ),
      ],
    );
  }

  Widget buildRemoteBackups(BuildContext context) {
    final backups = remoteBackups;
    final error = remoteError;
    return SettingsGroup(
      title: t.backup.list.remote,
      children: [
        if (error != null)
          ListTile(
            leading: Icon(
              Icons.warning_amber,
              color: ColorScheme.of(context).error,
            ),
            title: Text(errorMessageOf(error)),
            trailing: IconButton(
              tooltip: t.backup.list.retry,
              icon: const Icon(Icons.refresh),
              onPressed: loadRemoteBackups,
            ),
          )
        else if (backups == null)
          ListTile(title: Text(t.backup.list.loading))
        else if (backups.isEmpty)
          ListTile(title: Text(t.backup.list.noRemote))
        else
          for (final backup in backups)
            buildBackup(
              context,
              date: backup.createdAt,
              details: [
                formatBackupSize(backup.size),
                if (BackupFileName.tryParse(backup.name)?.isComplete == false)
                  t.backup.list.incomplete,
              ],
              actions: const [.restore, .delete],
              onAction: (action) => onRemoteAction(backup, action),
            ),
      ],
    );
  }

  Widget buildBackup(
    BuildContext context, {
    required DateTime date,
    required List<String> details,
    required List<_BackupAction> actions,
    required void Function(_BackupAction action) onAction,
  }) => ListTile(
    leading: const Icon(Icons.inventory_2),
    title: Text(formatBackupDate(context, date)),
    subtitle: Text(details.join(' · ')),
    enabled: !isBusy,
    onTap: () => onAction(.restore),
    trailing: PopupMenuButton(
      tooltip: t.backup.list.options,
      enabled: !isBusy,
      onSelected: onAction,
      itemBuilder: (context) => [
        for (final action in actions)
          PopupMenuItem(
            value: action,
            child: Text(switch (action) {
              .restore => t.backup.list.restore,
              .saveCopy => t.backup.list.saveCopy,
              .delete => t.backup.list.delete,
            }),
          ),
      ],
    ),
  );
}
