import 'package:dev_test/test.dart';
import 'package:idb_shim/utils/sdb_import_export.dart';
import 'package:tekaly_sdb_synced/sdb_scv.dart';
import 'package:tekaly_sdb_synced/synced_sdb.dart';
import 'package:tekaly_sdb_synced/synced_sdb_internals.dart';
import 'package:tekaly_synced_db_common_test/synced_db_common_test_utils.dart';
import 'package:tekartik_common_utils/common_utils_import.dart';

import 'synced_sdb_test_common.dart';

Future<SyncSdbTestsContext> setupNewInMemorySyncSdbTestsContext() async {
  //    setUp(() async {
  return SyncSdbTestsContext()
    ..syncedSdb = SyncedSdb.newInMemory(options: sdbEntityOptions)
    ..source = newInMemorySyncedSourceMemory();
}

void main() {
  //debugSyncedDbSynchronizer = devTrue;
  //syncedSdbDebug = devTrue;
  group('synced_sdb_source_sync_memory_test_internal', () {
    syncTests(setupNewInMemorySyncSdbTestsContext);
  });
}

class SyncSdbTestsContext {
  late SyncedSource source;
  late SyncedSdb syncedSdb;

  Future<void> dispose() async {
    await Future.wait([source.close(), syncedSdb.close()]);
  }
}

void syncTests(Future<SyncSdbTestsContext> Function() setupContext) {
  cvAddConstructor(DbEntity.new);

  group('non_auto_synced_db_source_sync_test', () {
    late SyncedSdbSynchronizer sync;
    late SyncedSource source;
    late SyncedSdb syncedSdb;
    late SyncSdbTestsContext context;
    setUp(() async {
      context = await setupContext();
      source = context.source;
      syncedSdb = context.syncedSdb;
      //debugSyncedSync = true;
      sync = SyncedSdbSynchronizer(db: syncedSdb, source: source);
    });
    tearDown(() async {
      await sync.close();
      await context.dispose();
    });
    test('auto syncNone', () async {
      var meta = await syncedSdb.getSyncMetaInfo();
      expect(meta, isNull);
      try {
        meta = (await syncedSdb
            .onSyncMetaInfo()
            .firstWhere((meta) => meta != null)
            .timeout(const Duration(milliseconds: 1000)));
        fail('should fail');
      } on TimeoutException catch (_) {}
    });
  });

  group('auto_synced_db_source_sync_test', () {
    late SyncedSdbSynchronizer sync;
    late SyncedSource source;
    late SyncedSdb syncedSdb;
    late SyncSdbTestsContext context;
    setUp(() async {
      context = await setupContext();
      source = context.source;
      syncedSdb = context.syncedSdb;
      // debugSyncedSdbSynchronizer = true;
      sync = SyncedSdbSynchronizer(
        db: syncedSdb,
        source: source,
        autoSync: true,
      );
    });
    tearDown(() async {
      try {
        /// Close first
        await sync.close();
        await context.dispose();
      } catch (e, st) {
        // ignore: avoid_print
        print('Error during tearDown: $e, $st');
        rethrow;
      }
    });

    test('auto sync done', () async {
      var firstSync = sync.onSynced().first;
      await syncedSdb.initialSynchronizationDone();
      expect(await firstSync, SyncedSyncStat());
    });
    test('autoSyncOneFromLocal', () async {
      var meta = await syncedSdb.getSyncMetaInfo();
      expect(meta, isNull);
      var db = await syncedSdb.database;
      await (sdbEntityStoreRef.record('a1').cv()
            ..name.v = 'test1'
            ..timestamp.v = exampleTimestamp1())
          .put(db);
      meta = (await syncedSdb.onSyncMetaInfo().firstWhere(
        (meta) => meta != null,
      ))!;
      expect(meta.lastChangeId.v, 1);

      /// Workaround for failing test
      await sleep(500);
    });
  });

  group('synced_db_source_sync_test', () {
    late SyncedSdbSynchronizer sync;
    late SyncedSource source;
    late SyncedSdb syncedSdb;
    late SyncSdbTestsContext context;
    setUp(() async {
      context = await setupContext();
      source = context.source;
      syncedSdb = context.syncedSdb;
      sync = SyncedSdbSynchronizer(db: syncedSdb, source: source);
    });
    tearDown(() async {
      await context.dispose();

      await sync.close();
    });

    test('syncUp None', () async {
      var stat = await sync.syncUp();
      expect(stat, SyncedSyncStat());
    });
    test('syncDown None', () async {
      var stat = await sync.syncDown();
      expect(stat, SyncedSyncStat());
    });
    test('sync None', () async {
      var stat = await sync.sync();
      expect(stat, SyncedSyncStat());
    });

    test('syncOneAddToRemote', () async {
      expect(await syncedSdb.getSyncRecords(), isEmpty);
      var db = await syncedSdb.database;
      await (sdbEntityStoreRef.record('a1').cv()
            ..name.v = 'test1'
            ..timestamp.v = exampleTimestamp1())
          .put(db);
      var syncRecords = await syncedSdb.getSyncRecords();
      expect(syncRecords.map((r) => r.toMap()), [
        {'store': 'entity', 'key': 'a1', 'dirty': 1},
      ]);
      var stat = await sync.syncUp();
      syncRecords = await syncedSdb.getSyncRecords();
      var syncRecord = syncRecords.first;
      expect(syncRecord.syncId.v, isNotNull);
      expect(syncRecord.syncChangeId.v, isNotNull);
      expect(syncRecord.syncTimestamp.v, isNotNull);
      expect(syncRecords.map((r) => r.toMap()), [
        {
          'store': 'entity',
          'key': 'a1',
          'dirty': 0,
          'deleted': 0,
          'syncTimestamp': syncRecord.syncTimestamp.v!,
          'syncId': syncRecord.syncId.v,
          'syncChangeId': 1,
        },
      ]);
      expect(stat, SyncedSyncStat(remoteCreatedCount: 1));
      var sourceRecord = (await source.getSourceRecord(
        SyncedDataSourceRef(store: 'entity', key: 'a1'),
      ))!;
      expect(
        sourceRecord.toMap(),
        (CvSyncedSourceRecord()
              ..syncId.v = sourceRecord.syncId.v
              ..syncTimestamp.v = sourceRecord.syncTimestamp.v
              ..syncChangeId.v = 1
              ..record.v = (CvSyncedSourceRecordData()
                ..store.v = sdbEntityStoreRef.name
                ..key.v = 'a1'
                ..deleted.v = false
                ..value.v = {
                  'name': 'test1',
                  'timestamp': exampleTimestamp1(),
                }))
            .toMap(),
      );
      var sourceMeta = (await source.getMetaInfo())!;
      expect(sourceMeta.toMap(), {'lastChangeId': 1});
      // Sync again
      stat = await sync.syncUp(fullSync: true);

      sourceMeta = (await source.getMetaInfo())!;
      expect(sourceMeta.toMap(), {'lastChangeId': 1});
      expect(stat, SyncedSyncStat());
    });
    test('syncOneDeleteToRemote', () async {
      expect(await syncedSdb.getSyncRecords(), isEmpty);
      var db = await syncedSdb.database;
      var recordRef = sdbEntityStoreRef.record('a1');
      await (recordRef.cv()
            ..name.v = 'test1'
            ..timestamp.v = exampleTimestamp1())
          .put(db);
      expect(await sync.sync(), SyncedSyncStat(remoteCreatedCount: 1));
      await recordRef.delete(db);
      var syncRecords = await syncedSdb.getSyncRecords();
      expect(syncRecords.first.isDeleted, isTrue);
      expect(syncRecords.first.isDirty, isTrue);

      expect(await sync.sync(), SyncedSyncStat(remoteDeletedCount: 1));
    });

    test('syncOneUntrackedToRemote', () async {
      expect(await syncedSdb.getSyncRecords(), isEmpty);
      var db = await syncedSdb.database;
      await (sdbEntityStoreRef.record('a1').cv()..name.v = 'test1').put(db);
      var syncRecords = await syncedSdb.getSyncRecords();
      expect(syncRecords, isNotEmpty);
      await syncRecords.delete(db);
      expect(await syncedSdb.getSyncRecords(), isEmpty);

      // An untracked record (no sync record) is not synced up.
      var stat = await sync.syncUp();
      expect(stat, SyncedSyncStat());
      expect(await syncedSdb.getSyncRecords(), isEmpty);
      expect(
        await source.getSourceRecord(
          SyncedDataSourceRef(store: 'entity', key: 'a1'),
        ),
        isNull,
      );
      // Sync again
      stat = await sync.syncUp();
      expect(stat, SyncedSyncStat());
    });

    test('syncOneToRemoteBasic', () async {
      var db = await syncedSdb.database;
      expect(await syncedSdb.getSyncRecords(), isEmpty);
      var storeName = 'entity';

      await (sdbEntityStoreRef.record('a1').cv()..name.v = 'test1').put(db);
      var syncRecords = await syncedSdb.getSyncRecords();
      expect(syncRecords.map((r) => r.toMap()), [
        {'store': 'entity', 'key': 'a1', 'dirty': 1},
      ]);
      var stat = await sync.syncUp();
      syncRecords = await syncedSdb.getSyncRecords();
      var syncRecord = syncRecords.first;
      expect(syncRecord.syncId.v, isNotNull);
      expect(syncRecord.syncChangeId.v, isNotNull);
      expect(syncRecord.syncTimestamp.v, isNotNull);
      expect(syncRecords.map((r) => r.toMap()), [
        {
          'store': storeName,
          'key': 'a1',
          'dirty': 0,
          'deleted': 0,
          'syncTimestamp': syncRecord.syncTimestamp.v!,
          'syncId': syncRecord.syncId.v,
          'syncChangeId': 1,
        },
      ]);
      expect(stat, SyncedSyncStat(remoteCreatedCount: 1));
      var sourceRecord = (await source.getSourceRecord(
        SyncedDataSourceRef(store: storeName, key: 'a1'),
      ))!;
      expect(
        sourceRecord.toMap(),
        (CvSyncedSourceRecord()
              ..syncId.v = sourceRecord.syncId.v
              ..syncTimestamp.v = sourceRecord.syncTimestamp.v
              ..syncChangeId.v = 1
              ..record.v = (CvSyncedSourceRecordData()
                ..store.v = storeName
                ..key.v = 'a1'
                ..deleted.v = false
                ..value.v = {'name': 'test1'}))
            .toMap(),
      );
      var sourceMeta = (await source.getMetaInfo())!;
      expect(sourceMeta.toMap(), {'lastChangeId': 1});
      // Sync again
      stat = await sync.syncUp();

      sourceMeta = (await source.getMetaInfo())!;
      expect(sourceMeta.toMap(), {'lastChangeId': 1});
      expect(stat, SyncedSyncStat());
    });

    test('syncOneFromRemote', () async {
      var sourceRecord = (await source.putSourceRecord(
        CvSyncedSourceRecord()
          ..record.v = (CvSyncedSourceRecordData()
            ..store.v = sdbEntityStoreRef.name
            ..key.v = 'a1'
            ..value.v = {'name': 'test1', 'timestamp': exampleTimestamp1()}),
      ));
      expect(sourceRecord.syncId.v, isNotNull);
      expect(sourceRecord.syncTimestamp.v, isNotNull);

      var sourceMeta = (await source.getMetaInfo())!;
      expect(sourceMeta.toMap(), {'lastChangeId': 1});

      expect(await syncedSdb.getSyncMetaInfo(), null);

      /// Full sync
      var stat = await sync.syncDown();
      expect(stat, SyncedSyncStat(localCreatedCount: 1));

      var metaInfo = (await syncedSdb.getSyncMetaInfo())!;
      expect(metaInfo.toMap(), {
        'lastChangeId': 1,
        'lastTimestamp': metaInfo.lastTimestamp.v!,
      });

      /// again
      stat = await sync.syncDown();
      expect(stat, SyncedSyncStat());

      sourceRecord = (await source.getSourceRecord(
        SyncedDataSourceRef(store: sdbEntityStoreRef.name, key: 'a1'),
      ))!;

      var recordSyncTimestampString = sourceRecord.syncTimestamp.v!
          .toIso8601String();
      var lastTimestampString = metaInfo.lastTimestamp.v!.toIso8601String();
      var exportLines = await sdbExportDatabaseLines(await syncedSdb.database);
      // Newer idb_shim versions add 'sdb_export': 1 to the header.
      expect(exportLines.first, containsPair('sembast_export', 1));
      expect(exportLines.skip(1).toList(), [
        {'store': '_main'},
        [
          'store_entity',
          {'name': 'entity'},
        ],

        [
          'store_local_sync_meta',
          {'name': 'local_sync_meta'},
        ],
        [
          'store_local_sync_record',
          {
            'name': 'local_sync_record',
            'autoIncrement': true,
            'indecies': [
              {
                'name': 'byStoreAndKey',
                'keyPath': ['store', 'key'],
              },
              {'name': 'bySyncId', 'keyPath': 'syncId'},
              {'name': 'dirty', 'keyPath': 'dirty'},
            ],
          },
        ],
        [
          'stores',
          ['entity', 'local_sync_meta', 'local_sync_record'],
        ],
        ['version', 1],
        {'store': 'entity'},
        [
          'a1',
          {
            'name': 'test1',
            'timestamp': {r'$Timestamp': exampleTimestamp1().toIso8601String()},
          },
        ],
        {'store': 'local_sync_meta'},
        [
          'info',
          {
            'lastTimestamp': {r'$Timestamp': lastTimestampString},
            'lastChangeId': 1,
          },
        ],
        {'store': 'local_sync_record'},
        [
          1,
          {
            'store': 'entity',
            'key': 'a1',
            'deleted': 0,
            'syncId': 'entity|a1',
            'syncTimestamp': {r'$Timestamp': recordSyncTimestampString},
            'syncChangeId': 1,
          },
        ],
      ]);
    });

    test('syncOneWithDiacritic', () async {
      // debugWebServices = devWarning(true);
      var db = await syncedSdb.database;
      expect(await syncedSdb.getSyncRecords(), isEmpty);
      var ref = sdbEntityStoreRef.record('diacritic');
      await (ref.cv()..name.v = 'éà').put(db);
      await sync.sync();
      // Delete locally and global sync info
      await ref.delete(db);
      // ignore: invalid_use_of_visible_for_testing_member
      await syncedSdb.clearAllSyncInfo(db);

      expect(await ref.get(db), isNull);
      // Sync again
      await sync.sync();
      expect((await ref.get(db))!.name.v, 'éà');
    });

    test('syncOneDeleteFromRemote', () async {
      // debugSyncedSync = devWarning(true);
      var db = await syncedSdb.database;
      await source.putSourceRecord(
        CvSyncedSourceRecord()
          ..record.v = (CvSyncedSourceRecordData()
            ..store.v = sdbEntityStoreRef.name
            ..key.v = 'dummy'
            ..deleted.v = true),
      ); // no value
      var sourceRecord = (await source.putSourceRecord(
        CvSyncedSourceRecord()
          ..record.v = (CvSyncedSourceRecordData()
            ..store.v = sdbEntityStoreRef.name
            ..key.v = 'a1'
            ..deleted.v = true),
      )); //
      expect(
        (await source.getSourceRecord(sourceRecord.ref))!.record.v!.deleted.v,
        isTrue,
      );
      expect(sourceRecord.syncId.v, isNotNull);
      expect(sourceRecord.syncTimestamp.v, isNotNull);

      var sourceMeta = (await source.getMetaInfo())!;
      expect(sourceMeta.toMap(), {'lastChangeId': 2});

      /// Full sync
      var stat = await sync.syncDown();
      expect(stat, SyncedSyncStat());

      /// Create the record locally but clear the sync info
      var ref = sdbEntityStoreRef.record('a1');
      await (ref.cv()..name.v = 'test1').put(db);
      var syncRecords = await syncedSdb.getSyncRecords();
      expect(syncRecords.map((r) => r.toMap()), [
        {'store': 'entity', 'key': 'a1', 'dirty': 1},
      ]);
      //await syncedSdb.clearSyncRecords(db);
      await syncedSdb.setSyncMetaInfo(
        db,
        SdbSyncMetaInfo()..lastChangeId.v = 1,
      );
      stat = await sync.syncDown();
      expect(stat, SyncedSyncStat(localDeletedCount: 1));
      expect((await syncedSdb.getSyncMetaInfoLastChangeId()), 2);

      /// again
      stat = await sync.syncDown();
      expect(stat, SyncedSyncStat());
    });

    test('syncOneDeleteNoData', () async {
      // debugSyncedSync = devWarning(true);
      var db = await syncedSdb.database;
      var ref = sdbEntityStoreRef.record('a1');
      await (ref.cv()..name.v = 'test1').put(db);
      await sync.sync();

      // Delete locally and global sync info
      await ref.delete(db);
      await sync.sync();

      // ignore: invalid_use_of_visible_for_testing_member
      await syncedSdb.clearAllSyncInfo(db);
      expect(await syncedSdb.getSyncMetaInfoLastChangeId(), null);
      var stat = await sync.sync();
      expect(stat, SyncedSyncStat());
      expect(await syncedSdb.getSyncMetaInfoLastChangeId(), 2);
    });

    test('syncOneRawFromRemote', () async {
      var sourceRecord = (await source.putSourceRecord(
        CvSyncedSourceRecord()
          ..record.v = (CvSyncedSourceRecordData()
            ..store.v = sdbEntityStoreRef.name
            ..key.v = 'a1'
            ..value.v = {'name': 'test1'}),
      ));
      expect(sourceRecord.syncId.v, isNotNull);
      expect(sourceRecord.syncTimestamp.v, isNotNull);

      var sourceMeta = (await source.getMetaInfo())!;
      expect(sourceMeta.toMap(), {'lastChangeId': 1});

      expect(await syncedSdb.getSyncMetaInfo(), null);

      /// Full sync
      var stat = await sync.syncDown();
      expect(stat, SyncedSyncStat(localCreatedCount: 1));

      expect((await sdbEntityStoreRef.findRecords(await syncedSdb.database)), [
        sdbEntityStoreRef.record('a1').cv()..name.v = 'test1',
      ]);
      var metaInfo = (await syncedSdb.getSyncMetaInfo())!;
      expect(metaInfo.toMap(), {
        'lastChangeId': 1,
        'lastTimestamp': metaInfo.lastTimestamp.v!,
      });

      /// again
      stat = await sync.syncDown();
      expect(stat, SyncedSyncStat());
    });

    test('syncUpdateToRemote', () async {
      var db = await syncedSdb.database;
      var ref = sdbEntityStoreRef.record('a1');
      await (ref.cv()..name.v = 'test1').put(db);
      var stat = await sync.syncUp();
      expect(stat, SyncedSyncStat(remoteCreatedCount: 1));
      await (ref.cv()..name.v = 'test2').put(db);
      stat = await sync.syncUp();
      expect(stat, SyncedSyncStat(remoteUpdatedCount: 1));
      stat = await sync.syncUp();
      expect(stat, SyncedSyncStat());
    });

    test('syncMultiUpdateToRemote', () async {
      var db = await syncedSdb.database;
      var ref = sdbEntityStoreRef.record('counter');
      var futures = <Future>[];
      var count = 10;
      await ref.delete(db);
      for (var i = 0; i < count; i++) {
        var record = await ref.get(db);
        var counter = record?.counter.v ?? 0;
        await (ref.cv()..counter.v = counter + 1).put(db);
        futures.add(sync.syncUp());
      }
      await Future.wait(futures);
      var record = await ref.get(db);
      var counter = record?.counter.v ?? 0;
      expect(counter, count);
      // The remote gets the last value.
      await sync.syncUp();
      expect(await syncedSdb.txnGetDirtySyncRecords(db), isEmpty);
      var sourceRecord = (await source.getSourceRecord(
        SyncedDataSourceRef(store: sdbEntityStoreRef.name, key: 'counter'),
      ))!;
      expect(sourceRecord.record.v!.value.v, {'counter': count});
    });

    test('syncUpdateFromRemote', () async {
      await source.putSourceRecord(
        CvSyncedSourceRecord()
          ..record.v = (CvSyncedSourceRecordData()
            ..store.v = sdbEntityStoreRef.name
            ..key.v = 'a1'
            ..value.v = {'name': 'test1'}),
      );

      /// Full sync
      var stat = await sync.syncDown();
      expect(stat, SyncedSyncStat(localCreatedCount: 1));

      /// update
      await source.putSourceRecord(
        CvSyncedSourceRecord()
          ..record.v = (CvSyncedSourceRecordData()
            ..store.v = sdbEntityStoreRef.name
            ..key.v = 'a1'
            ..value.v = {'name': 'test2'}),
      );
      stat = await sync.syncDown();
      expect(stat, SyncedSyncStat(localUpdatedCount: 1));
    });

    test('putMetaInfo', () async {
      //if (source is SyncedSourceFirestore) {
      // debugSyncedSync = true;
      var meta = CvMetaInfo()
        ..version.v = 1
        ..lastChangeId.v = 2
        ..minIncrementalChangeId.v = 3;
      // ignore: invalid_use_of_visible_for_testing_member
      var updatedMeta = await source.putMetaInfo(meta);
      expect(updatedMeta, meta);
      var readMeta = await source.getMetaInfo();
      expect(readMeta, meta);
    });

    test('newVersionSyncUpdateFromRemote', () async {
      //if (source is SyncedSourceFirestore) {
      // debugSyncedSync = true;
      // ignore: invalid_use_of_visible_for_testing_member
      await source.putMetaInfo(
        CvMetaInfo()
          ..version.v = 1
          ..lastChangeId.v = 1
          ..minIncrementalChangeId.v = 0,
      );
      // ignore: invalid_use_of_visible_for_testing_member
      await source.putRawRecord(
        CvSyncedSourceRecord()
          ..syncId.v = '1'
          ..syncChangeId.v = 1
          ..syncTimestamp.v = SyncedDbTimestamp(1, 0)
          ..record.v = (CvSyncedSourceRecordData()
            ..store.v = sdbEntityStoreRef.name
            ..key.v = 'a1'
            ..value.v = {'name': 'test1'}),
      );

      var stat = await sync.syncDown();
      expect(stat, SyncedSyncStat(localCreatedCount: 1));

      // We just change the version and the data
      // ignore: invalid_use_of_visible_for_testing_member
      await source.putMetaInfo(
        CvMetaInfo()
          ..version.v = 2
          ..lastChangeId.v = 1
          ..minIncrementalChangeId.v = 0,
      );
      expect((await source.getMetaInfo())!.toMap(), {
        'minIncrementalChangeId': 0,
        'lastChangeId': 1,
        'version': 2,
      });
      // ignore: invalid_use_of_visible_for_testing_member
      await source.putRawRecord(
        CvSyncedSourceRecord()
          ..syncId.v = '1'
          ..syncChangeId.v = 1
          ..syncTimestamp.v = SyncedDbTimestamp(1, 0)
          ..record.v = (CvSyncedSourceRecordData()
            ..store.v = sdbEntityStoreRef.name
            ..key.v = 'a1'
            ..value.v = {'name': 'test2'}),
      );
      stat = await sync.syncDown();
      expect(stat, SyncedSyncStat(localUpdatedCount: 1));
    });

    test(
      'minIncrementalChangeId full sync keeps the unchanged records',
      () async {
        Future<void> putRemote(String key) async {
          await source.putSourceRecord(
            CvSyncedSourceRecord()
              ..record.v = (CvSyncedSourceRecordData()
                ..store.v = sdbEntityStoreRef.name
                ..key.v = key
                ..value.v = {'name': key}),
          );
        }

        await putRemote('a1');
        await putRemote('a2');
        var stat = await sync.syncDown();
        expect(stat, SyncedSyncStat(localCreatedCount: 2));
        expect(await syncedSdb.getSyncMetaInfoLastChangeId(), 2);

        // The source purged its history up to change 3: a client at change 2
        // cannot sync incrementally, it must read every record again.
        await putRemote('a3');
        // ignore: invalid_use_of_visible_for_testing_member
        await source.putMetaInfo(
          CvMetaInfo()
            ..copyFrom((await source.getMetaInfo())!)
            ..minIncrementalChangeId.v = 3,
        );
        stat = await sync.syncDown();
        var db = await syncedSdb.database;
        expect(
          [
            for (var key in ['a1', 'a2', 'a3'])
              (await sdbEntityStoreRef.record(key).get(db))?.name.v,
          ],
          ['a1', 'a2', 'a3'],
        );
        expect(stat, SyncedSyncStat(localCreatedCount: 1));
        expect(await syncedSdb.getSyncMetaInfoLastChangeId(), 3);
      },
    );

    test('syncOneToRemoteThenAnotherOne', () async {
      // debugSyncedSync = devWarning(true);
      var db = await syncedSdb.database;
      await (sdbEntityStoreRef.record('a2').cv()).put(db);
      var stat = await sync.sync();
      expect(stat, SyncedSyncStat(remoteCreatedCount: 1));
      await (sdbEntityStoreRef.record('a1').cv()).put(db);
      stat = await sync.sync();
      expect(stat, SyncedSyncStat(remoteCreatedCount: 1));
    });

    test('sync3Step2', () async {
      // debugSyncedSync = devWarning(true);
      var db = await syncedSdb.database;
      await (sdbEntityStoreRef.record('a1').cv()).put(db);
      await (sdbEntityStoreRef.record('a2').cv()).put(db);
      await (sdbEntityStoreRef.record('a3').cv()).put(db);
      sync.stepLimitUp = 2;
      sync.stepLimitDown = 2;
      var stat = await sync.sync();
      expect(stat, SyncedSyncStat(remoteCreatedCount: 3));
      /*
      await (dbEntityStoreRef.record('a1').cv()).put(db);
      stat = await sync.sync();
      expect(stat, SyncedSyncStat(remoteUpdatedCount: 1));

       */
    });

    test('syncTwiceOneFromLocal', () async {
      var db = await syncedSdb.database;
      await (sdbEntityStoreRef.record('r1').cv()).put(db);
      var stat = await sync.sync();
      expect(stat, SyncedSyncStat(remoteCreatedCount: 1));
      stat = await sync.sync();
      expect(stat, SyncedSyncStat());
    });
  });

  group('multi sync', () {
    late SyncedSdbSynchronizer sync;
    late SyncedSdbSynchronizer sync2;
    late SyncedSource source;
    late SyncedSdb syncedDb;
    late SyncedSdb syncedDb2;
    late SyncSdbTestsContext context;
    late SdbDatabase db1;
    late SdbDatabase db2;
    var record1 = sdbEntityStoreRef.record('r1');
    var record2 = sdbEntityStoreRef.record('r2');

    setUp(() async {
      context = await setupContext();
      source = context.source;
      syncedDb = context.syncedSdb;
      syncedDb2 = SyncedSdb.newInMemory(
        //syncedStoreNames: syncedStoreNames,
        options: SyncedSdbOptions(
          openDatabaseOptions:
              (await context.syncedSdb.database).openDatabaseOptions!,
        ),
      );
      sync = SyncedSdbSynchronizer(db: syncedDb, source: source);
      sync2 = SyncedSdbSynchronizer(db: syncedDb2, source: source);
      db1 = await syncedDb.database;
      db2 = await syncedDb2.database;
    });
    tearDown(() async {
      /// Close first
      await sync.close();
      await sync2.close();

      await syncedDb2.close();
      await context.dispose();
    });

    Future<void> checkNullStat(SyncedSdbSynchronizer sync) async {
      var stat = await sync.sync();
      expect(stat, SyncedSyncStat());
    }

    test('conflict sync up one new record', () async {
      await (record1.cv()..name.v = 'text1').put(db1);
      await (record1.cv()..name.v = 'text2').put(db2);
      var stat1 = await sync.sync();
      expect(stat1, SyncedSyncStat(remoteCreatedCount: 1));
      // The remote record (change num 1) is newer than the local never
      // synced record (change num 0): remote wins, the local change is
      // discarded.
      var stat2 = await sync2.syncUp();
      expect(stat2, SyncedSyncStat(localUpdatedCount: 1));
      await checkNullStat(sync);
      await checkNullStat(sync2);
      expect((await record1.get(db1))!.name.v, 'text1');
      expect((await record1.get(db2))!.name.v, 'text1');
    });

    test('conflict sync down one new record', () async {
      await (record1.cv()..name.v = 'text1').put(db1);
      await (record1.cv()..name.v = 'text2').put(db2);
      var stat1 = await sync.sync();
      expect(stat1, SyncedSyncStat(remoteCreatedCount: 1));
      // The remote record (change num 1) is newer than the local never
      // synced record (change num 0): remote wins, the local change is
      // discarded.
      var stat2 = await sync2.syncDown();
      expect(stat2, SyncedSyncStat(localUpdatedCount: 1));

      await checkNullStat(sync);
      await checkNullStat(sync2);
      expect((await record1.get(db1))!.name.v, 'text1');
      expect((await record1.get(db2))!.name.v, 'text1');
    });

    test('conflict sync up one existing record', () async {
      await (record1.cv()..name.v = 'text').put(db1);
      await sync.sync();
      await sync2.sync();
      expect((await record1.get(db1))!.name.v, 'text');
      expect((await record1.get(db2))!.name.v, 'text');
      await (record1.cv()..name.v = 'text1bis').put(db1);
      await (record1.cv()..name.v = 'text2bis').put(db2);
      var stat1 = await sync.sync();
      expect(stat1, SyncedSyncStat(remoteUpdatedCount: 1));
      // The remote change (change num 2) is newer than the local change (last
      // synced at change num 1): remote wins, the local change is discarded.
      var stat2 = await sync2.syncUp();
      expect(stat2, SyncedSyncStat(localUpdatedCount: 1));
      await checkNullStat(sync);
      await checkNullStat(sync2);

      expect((await record1.get(db1))!.name.v, 'text1bis');
      expect((await record1.get(db2))!.name.v, 'text1bis');
    });

    test('conflict sync down one existing record', () async {
      await (record1.cv()..name.v = 'text1').put(db1);
      await sync.sync();
      await sync2.sync();

      await (record1.cv()..name.v = 'text1bis').put(db1);
      await (record1.cv()..name.v = 'text2bis').put(db2);
      var stat1 = await sync.sync();
      expect(stat1, SyncedSyncStat(remoteUpdatedCount: 1));
      // The remote change (change num 2) is newer than the local change (last
      // synced at change num 1): remote wins, the local change is discarded.
      var stat2 = await sync2.syncDown();
      expect(stat2, SyncedSyncStat(localUpdatedCount: 1));
      await checkNullStat(sync);
      await checkNullStat(sync2);

      expect((await record1.get(db1))!.name.v, 'text1bis');
      expect((await record1.get(db2))!.name.v, 'text1bis');
    });
    test('conflict sync up one existing locally deleted record', () async {
      await (record1.cv()..name.v = 'text').put(db1);
      await sync.sync();
      await sync2.sync();
      expect((await record1.get(db1))!.name.v, 'text');
      expect((await record1.get(db2))!.name.v, 'text');
      await (record1.cv()..name.v = 'text1bis').put(db1);
      await record1.delete(db2);
      var stat1 = await sync.sync();
      expect(stat1, SyncedSyncStat(remoteUpdatedCount: 1));
      // The remote change (change num 2) is newer than the local delete (last
      // synced at change num 1): remote wins, the record is recreated locally.
      var stat2 = await sync2.syncUp();
      expect(stat2, SyncedSyncStat(localCreatedCount: 1));
      await checkNullStat(sync);
      await checkNullStat(sync2);

      expect((await record1.get(db1))!.name.v, 'text1bis');
      expect((await record1.get(db2))!.name.v, 'text1bis');
    });

    test('conflict sync down one existing locally deleted record', () async {
      await (record1.cv()..name.v = 'text').put(db1);
      await sync.sync();
      await sync2.sync();
      expect((await record1.get(db1))!.name.v, 'text');
      expect((await record1.get(db2))!.name.v, 'text');
      await (record1.cv()..name.v = 'text1bis').put(db1);
      await record1.delete(db2);
      var stat1 = await sync.sync();
      expect(stat1, SyncedSyncStat(remoteUpdatedCount: 1));
      // The remote change (change num 2) is newer than the local delete (last
      // synced at change num 1): remote wins, the record is recreated locally.
      var stat2 = await sync2.syncDown();
      expect(stat2, SyncedSyncStat(localCreatedCount: 1));
      await checkNullStat(sync);
      await checkNullStat(sync2);

      expect((await record1.get(db1))!.name.v, 'text1bis');
      expect((await record1.get(db2))!.name.v, 'text1bis');
    });
    test('conflict sync up one deleted record', () async {
      await (record1.cv()..name.v = 'text').put(db1);
      await sync.sync();
      await sync2.sync();

      await record1.delete(db1);
      await (record1.cv()..name.v = 'text2bis').put(db2);
      var stat1 = await sync.sync();
      expect(stat1, SyncedSyncStat(remoteDeletedCount: 1));
      // The remote delete (change num 2) is newer than the local change (last
      // synced at change num 1): remote wins, the record is deleted locally.
      var stat2 = await sync2.syncUp();
      expect(stat2, SyncedSyncStat(localDeletedCount: 1));
      await checkNullStat(sync);
      await checkNullStat(sync2);

      expect((await record1.get(db1)), isNull);
      expect((await record1.get(db2)), isNull);
    });

    test('conflict sync down one deleted record', () async {
      await (record1.cv()..name.v = 'text').put(db1);
      await sync.sync();
      await sync2.sync();

      await record1.delete(db1);
      await (record1.cv()..name.v = 'text2bis').put(db2);
      var stat1 = await sync.sync();
      expect(stat1, SyncedSyncStat(remoteDeletedCount: 1));
      // The remote delete (change num 2) is newer than the local change (last
      // synced at change num 1): remote wins, the record is deleted locally.
      var stat2 = await sync2.syncDown();
      expect(stat2, SyncedSyncStat(localDeletedCount: 1));
      await checkNullStat(sync);
      await checkNullStat(sync2);

      expect((await record1.get(db1)), isNull);
      expect((await record1.get(db2)), isNull);
    });

    test('a record deleted elsewhere, then put again here', () async {
      await (record1.cv()..name.v = 'text').put(db1);
      await sync.sync();
      await record1.delete(db1);
      await sync.sync();
      // db2 first sees the record deleted, then puts it again: a change made
      // on top of the deletion, pushed up (not discarded as older).
      expect(await sync2.sync(), SyncedSyncStat());
      await (record1.cv()..name.v = 'text').put(db2);
      expect(await sync2.sync(), SyncedSyncStat(remoteCreatedCount: 1));
      expect((await record1.get(db2))!.name.v, 'text');
      expect(await sync.sync(), SyncedSyncStat(localCreatedCount: 1));
      expect((await record1.get(db1))!.name.v, 'text');
      await checkNullStat(sync);
      await checkNullStat(sync2);
    });

    test('simple multi sync one record', () async {
      await (record1.cv()..name.v = 'text1').put(db1);
      var stat1 = await sync.sync();
      expect(stat1, SyncedSyncStat(remoteCreatedCount: 1));
      var stat2 = await sync2.syncUp();
      expect(stat2, SyncedSyncStat());
      stat2 = await sync2.sync();
      expect(stat2, SyncedSyncStat(localCreatedCount: 1));

      await checkNullStat(sync);
      await checkNullStat(sync2);
      var record = (await record1.get(db2))!;
      expect(record.name.v, 'text1');
      await record1.delete(db2);
      stat2 = await sync2.sync();
      expect(stat2, SyncedSyncStat(remoteDeletedCount: 1));
      stat1 = await sync.sync();
      expect(stat1, SyncedSyncStat(localDeletedCount: 1));
    });

    test('simple multi sync down one conflict record', () async {
      await (record1.cv()..name.v = 'text1').put(db1);
      await (record1.cv()..name.v = 'text2').put(db2);
      var stat1 = await sync.sync();
      var stat2 = await sync2.sync();
      expect(stat1, SyncedSyncStat(remoteCreatedCount: 1));
      // Remote wins (newer change num), the local change is discarded.
      expect(stat2, SyncedSyncStat(localUpdatedCount: 1));
      await (record1.cv()..name.v = 'text1_a').put(db1);
      await (record1.cv()..name.v = 'text2_a').put(db2);
      // db2 is in sync (change num 1), its local change is pushed up
      // (change num 2).
      stat2 = await sync2.syncUp();
      expect(stat2, SyncedSyncStat(remoteUpdatedCount: 1));
      // The remote change (change num 2) is newer than the local dirty
      // record (change num 1): remote wins during sync down.
      stat1 = await sync.syncDown();
      expect(stat1, SyncedSyncStat(localUpdatedCount: 1));
      expect((await record1.get(db1))!.name.v, 'text2_a');
    });

    test('first multi sync two record', () async {
      await (record1.cv()..name.v = 'text1').put(db1);
      await (record2.cv()..name.v = 'text2').put(db2);
      var stat1 = await sync.sync();
      expect(stat1, SyncedSyncStat(remoteCreatedCount: 1));
      var stat2 = await sync2.sync();
      expect(
        stat2,
        SyncedSyncStat(localCreatedCount: 1, remoteCreatedCount: 1),
      );
      var record = (await record1.get(db2))!;
      expect(record.name.v, 'text1');
      await record1.delete(db2);
      stat2 = await sync2.sync();
      expect(stat2, SyncedSyncStat(remoteDeletedCount: 1));
      stat1 = await sync.sync();
      expect(stat1, SyncedSyncStat(localCreatedCount: 1, localDeletedCount: 1));
    });
  });
}
