import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/backup/backup_lock.dart';

void main() {
  late Directory dir;
  late File file;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('saber_backup_lock_test');
    file = File('${dir.path}/folder/lock');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('only one can hold it', () async {
    final lock = await BackupLock.tryAcquire(file);
    expect(lock, isNotNull);
    expect(await BackupLock.tryAcquire(file), isNull);

    lock!.release();
    final next = await BackupLock.tryAcquire(file);
    expect(next, isNotNull);
    next!.release();
  });

  test('works across isolates', () async {
    final lock = await BackupLock.tryAcquire(file);
    expect(await _canAcquireInIsolate(file.path), isFalse);
    lock!.release();
    expect(await _canAcquireInIsolate(file.path), isTrue);
  });

  test('is taken over if its holder was killed', () async {
    file
      ..createSync(recursive: true)
      ..writeAsStringSync('killed')
      ..setLastModifiedSync(
        DateTime.now().subtract(const Duration(minutes: 5)),
      );
    final lock = await BackupLock.tryAcquire(
      file,
      heartbeat: const Duration(milliseconds: 50),
    );
    expect(lock, isNotNull);
    expect(lock!.isHeld, isTrue);
    lock.release();
  });

  test('is not taken over if its holder was only asleep', () async {
    final holder = await BackupLock.tryAcquire(
      file,
      heartbeat: const Duration(milliseconds: 50),
    );
    file.setLastModifiedSync(
      DateTime.now().subtract(const Duration(minutes: 5)),
    );
    final other = await BackupLock.tryAcquire(
      file,
      heartbeat: const Duration(milliseconds: 500),
    );
    expect(other, isNull);
    expect(holder!.isHeld, isTrue);
    holder.release();
  });

  test('a holder notices that it lost the lock', () async {
    final lock = await BackupLock.tryAcquire(file);
    file.writeAsStringSync('someone else');
    expect(lock!.isHeld, isFalse);
    lock.release();
    expect(file.existsSync(), isTrue);
  });
}

Future<bool> _canAcquireInIsolate(String path) => Isolate.run(() async {
  final lock = await BackupLock.tryAcquire(File(path));
  lock?.release();
  return lock != null;
});
