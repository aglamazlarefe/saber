import 'package:saber/data/backup/drive/drive_backup_store.dart';
import 'package:saber/data/backup/remote_backup.dart';

/// The only place that decides where remote backups go.
RemoteBackupStore get remoteBackupStore => DriveBackupStore.instance;
