import 'package:tekaly_sembast_synced/synced_db.dart';
import 'package:tekaly_sembast_synced/synced_db_storage.dart';
import 'package:tekartik_firebase_storage_fs/storage_fs.dart';
import 'package:test/test.dart';

import 'synced_source_test_common.dart';

void main() {
  test('exportDatabaseToStorage', () async {
    var syncedDb = SyncedDb.newInMemory();
    var storage = newStorageMemory();
    var rootPath = 'my_test';
    await syncedDb.exportDatabaseToStorage(
      exportContext: SyncedDbStorageExportContext(
        storage: storage,
        rootPath: rootPath,
      ),
    );
    var meta = await storage
        .bucket()
        .file('my_test/export_meta.json')
        .readAsString();
    expect(meta, '{"lastChangeId":0}');
    var content = await storage
        .bucket()
        .file('my_test/export_0.jsonl')
        .readAsString();
    expect(content, '{"sembast_export":1,"version":1}\n');
    var db = await syncedDb.database;
    await stringMapStoreFactory.store('my_store').record('my_key').put(db, {
      'test': 123,
    });

    await syncedDb.exportDatabaseToStorage(
      exportContext: SyncedDbStorageExportContext(
        storage: storage,
        rootPath: rootPath,
      ),
    );
    meta = await storage
        .bucket()
        .file('my_test/export_meta.json')
        .readAsString();
    expect(meta, '{"lastChangeId":0}');
    content = await storage
        .bucket()
        .file('my_test/export_0.jsonl')
        .readAsString();
    expect(
      content,
      '{"sembast_export":1,"version":1}\n'
      '{"store":"my_store"}\n'
      '["my_key",{"test":123}]\n',
    );
  });

  test('exportDatabaseToStorage cache control', () async {
    var syncedDb = SyncedDb.newInMemory();
    var storage = newStorageMemory();
    var bucket = storage.bucket();
    Future<String?> cacheControl(String path) async =>
        (await bucket.file(path).getMetadata()).cacheControl;

    // None by default.
    await syncedDb.exportDatabaseToStorage(
      exportContext: SyncedDbStorageExportContext(
        storage: storage,
        rootPath: 'none',
      ),
    );
    expect(await cacheControl('none/export_0.jsonl'), isNull);
    expect(await cacheControl('none/export_meta.json'), isNull);

    await syncedDb.exportDatabaseToStorage(
      exportContext: SyncedDbStorageExportContext(
        storage: storage,
        rootPath: 'public',
        metaBasenameSuffix: '_dev',
        exportCacheControl: syncedDbStorageExportCacheControl,
        metaCacheControl: syncedDbStorageExportMetaCacheControl,
      ),
    );
    expect(
      await cacheControl('public/export_0.jsonl'),
      'public, max-age=31536000, immutable',
    );
    expect(await cacheControl('public/export_meta_dev.json'), 'no-cache');
    expect(
      await bucket.file('public/export_meta_dev.json').readAsString(),
      '{"lastChangeId":0}',
    );
    expect(
      await bucket.file('public/export_0.jsonl').readAsString(),
      '{"sembast_export":1,"version":1}\n',
    );
    await syncedDb.close();
  });

  test('synced exportDatabaseToStorage', () async {
    var syncedDb = SyncedDb.newInMemory();
    var storage = newStorageMemory();
    var rootPath = 'my_test';
    var db = await syncedDb.database;
    await stringMapStoreFactory.store('my_store').record('my_key').put(db, {
      'test': 123,
    });

    var synchronizer = SyncedDbSynchronizer(
      db: syncedDb,
      source: newInMemorySyncedSourceMemory(),
    );
    await synchronizer.sync();
    var importExportContext = SyncedDbStorageExportContext(
      storage: storage,
      rootPath: rootPath,
    );
    var result = await syncedDb.exportDatabaseToStorage(
      exportContext: importExportContext,
    );

    var dbMeta = (await syncedDb.getSyncMetaInfo())!;
    var timestamp = dbMeta.lastTimestamp.v!.toIso8601String();
    try {
      // this assumes a micro precision
      expect(result.exportSize, 195);
    } catch (_) {
      // ignore: avoid_print
      print('not 195?: $dbMeta (timestamp $timestamp)');
      // this assumes a millis
      expect(result.exportSize, 192);
    }
    var meta = await storage
        .bucket()
        .file('my_test/export_meta.json')
        .readAsString();

    expect(meta, '{"lastChangeId":1,"lastTimestamp":"$timestamp"}');
    var content = await storage
        .bucket()
        .file('my_test/export_1.jsonl')
        .readAsString();
    expect(
      content,
      '{"sembast_export":1,"version":1}\n'
      '{"store":"local_sync_meta"}\n'
      '["info",{"lastChangeId":1,"lastTimestamp":{"@Timestamp":"$timestamp"}}]\n'
      '{"store":"my_store"}\n'
      '["my_key",{"test":123}]\n',
    );

    await syncedDb.close();
    syncedDb = SyncedDb.newInMemory();
    db = await syncedDb.database;
    expect(
      await stringMapStoreFactory.store('my_store').record('my_key').get(db),
      isNull,
    );
    expect((await syncedDb.getSyncMetaInfo()), isNull);
    await syncedDb.importDatabaseFromStorage(
      importContext: importExportContext,
    );
    expect((await syncedDb.getSyncMetaInfo())!.lastChangeId.v, 1);
    expect(
      await stringMapStoreFactory.store('my_store').record('my_key').get(db),
      {'test': 123},
    );
  });
}
