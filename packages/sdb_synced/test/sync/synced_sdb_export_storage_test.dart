import 'dart:convert';

import 'package:tekaly_sdb_synced/sdb_scv.dart';
import 'package:tekaly_sdb_synced/synced_sdb_internals.dart'
    show SdbSyncMetaInfo;
import 'package:tekaly_sdb_synced/synced_sdb_storage.dart';
import 'package:tekartik_firebase_storage_fs/storage_fs.dart';
import 'package:test/test.dart';

import 'synced_source_test_common.dart';

final _itemStoreRef = SdbStoreRef<String, SdbModel>('item');

final _schema = SdbDatabaseSchema(
  stores: [_itemStoreRef.schema(), ...syncedSdbMetaSchema.stores],
);

SyncedSdbOptions _newOptions() => SyncedSdbOptions(
  openDatabaseOptions: SdbOpenDatabaseOptions(version: 1, schema: _schema),
);

void main() {
  group('exportDatabaseToStorage', () {
    late SyncedSdb server;
    late SyncedSdbSynchronizer serverSynchronizer;
    late SyncedSdbStorageExportContext exportContext;

    setUp(() {
      server = SyncedSdb.newInMemory(options: _newOptions());
      serverSynchronizer = SyncedSdbSynchronizer(
        db: server,
        source: newInMemorySyncedSourceMemory(),
      );
      exportContext = SyncedSdbStorageExportContext(
        storage: newStorageMemory(),
        rootPath: 'published/project_1',
      );
    });

    tearDown(() async {
      await server.close();
    });

    Future<List<String>> publishedFileNames() async {
      var response = await exportContext.bucket.getFiles(
        GetFilesOptions(prefix: 'published/'),
      );
      return response.files.map((file) => file.name).toList()..sort();
    }

    test('round trip', () async {
      var db = await server.database;
      await _itemStoreRef.record('a').put(db, {'name': 'A'});
      await _itemStoreRef.record('b').put(db, {'name': 'B'});
      await serverSynchronizer.sync();

      var result = await server.exportDatabaseToStorage(
        exportContext: exportContext,
      );
      expect(result.written, isTrue);
      var changeId = result.changeId;
      expect(changeId, 2);
      expect(await publishedFileNames(), [
        'published/project_1/export_2.jsonl',
        'published/project_1/export_meta.json',
      ]);
      var exportMetadata = await exportContext.exportFile(2).getMetadata();
      expect(exportMetadata.cacheControl, syncedSdbStorageExportCacheControl);
      expect(exportMetadata.contentType, syncedSdbStorageExportContentType);
      expect(exportMetadata.size, result.exportSize);
      var metaMetadata = await exportContext.metaFile.getMetadata();
      expect(metaMetadata.cacheControl, 'no-cache');
      expect(metaMetadata.contentType, 'application/json');
      expect((await exportContext.readExportMeta())!.lastChangeId.v, changeId);

      // The audience fills an empty db from the export.
      var audience = SyncedSdb.newInMemory(options: _newOptions());
      var audienceSynchronizer = SyncedSdbSynchronizerFromTekalyExport(
        audience,
        fetchExport: exportContext.fetchExport,
        fetchExportMeta: exportContext.fetchExportMeta,
      );
      await audienceSynchronizer.sync();
      var audienceDb = await audience.database;
      expect(await _itemStoreRef.record('a').getValue(audienceDb), {
        'name': 'A',
      });
      expect(await _itemStoreRef.record('b').getValue(audienceDb), {
        'name': 'B',
      });
      expect((await audience.getSyncMetaInfo())!.lastChangeId.v, 2);

      // An unchanged republish writes nothing.
      result = await server.exportDatabaseToStorage(
        exportContext: exportContext,
      );
      expect(result.written, isFalse);
      expect(result.changeId, 2);
      expect(result.exportSize, isNull);
      expect(
        (await exportContext.metaFile.getMetadata()).dateUpdated,
        metaMetadata.dateUpdated,
      );

      // One change gives a new export file, the old one stays as is.
      await _itemStoreRef.record('a').delete(db);
      await _itemStoreRef.record('c').put(db, {'name': 'C'});
      await serverSynchronizer.sync();
      result = await server.exportDatabaseToStorage(
        exportContext: exportContext,
      );
      expect(result.written, isTrue);
      expect(result.changeId, greaterThan(changeId));
      expect(
        await publishedFileNames(),
        [
          'published/project_1/export_2.jsonl',
          'published/project_1/export_${result.changeId}.jsonl',
          'published/project_1/export_meta.json',
        ]..sort(),
      );
      expect(
        (await exportContext.exportFile(2).getMetadata()).dateUpdated,
        exportMetadata.dateUpdated,
      );

      await audienceSynchronizer.sync();
      expect(await _itemStoreRef.record('a').getValue(audienceDb), isNull);
      expect(await _itemStoreRef.record('b').getValue(audienceDb), {
        'name': 'B',
      });
      expect(await _itemStoreRef.record('c').getValue(audienceDb), {
        'name': 'C',
      });
      expect(
        (await audience.getSyncMetaInfo())!.lastChangeId.v,
        result.changeId,
      );
      await audience.close();
    });

    test('never synced', () async {
      var result = await server.exportDatabaseToStorage(
        exportContext: exportContext,
      );
      expect(result.written, isTrue);
      expect(result.changeId, 0);
      expect(jsonDecode(await exportContext.metaFile.readAsString()), {
        'lastChangeId': 0,
      });
      expect(
        await exportContext.fetchExport(0),
        '{"tekaly_export":1,"version":1}\n{"lastChangeId":0}\n',
      );

      // Local changes do not move the change id: not published before a sync.
      var db = await server.database;
      await _itemStoreRef.record('a').put(db, {'name': 'A'});
      result = await server.exportDatabaseToStorage(
        exportContext: exportContext,
      );
      expect(result.written, isFalse);
      await serverSynchronizer.sync();
      result = await server.exportDatabaseToStorage(
        exportContext: exportContext,
      );
      expect(result.written, isTrue);
      expect(result.changeId, 1);
    });

    test('private export, meta suffix and bucket', () async {
      var storage = newStorageMemory();
      await storage.bucket('private_bucket').create();
      exportContext = SyncedSdbStorageExportContext(
        storage: storage,
        bucketName: 'private_bucket',
        rootPath: 'backup',
        metaBasenameSuffix: '_v2',
        exportCacheControl: null,
        metaCacheControl: null,
      );
      var db = await server.database;
      await _itemStoreRef.record('a').put(db, {'name': 'A'});
      await serverSynchronizer.sync();
      await server.exportDatabaseToStorage(exportContext: exportContext);

      var bucket = storage.bucket('private_bucket');
      var exportFile = bucket.file('backup/export_1.jsonl');
      var metaFile = bucket.file('backup/export_meta_v2.json');
      expect((await exportFile.getMetadata()).cacheControl, isNull);
      expect((await metaFile.getMetadata()).cacheControl, isNull);
      expect(jsonDecode(await metaFile.readAsString()), {
        'lastChangeId': 1,
        'lastTimestamp': isNotNull,
      });
    });

    test('source version change', () async {
      var db = await server.database;
      await _itemStoreRef.record('a').put(db, {'name': 'A'});
      await _itemStoreRef.record('b').put(db, {'name': 'B'});
      await serverSynchronizer.sync();
      var result = await server.exportDatabaseToStorage(
        exportContext: exportContext,
      );
      expect(result.changeId, 2);
      expect(result.sourceVersion, isNull);
      var oldExport = exportContext.exportFile(2);
      var oldExportContent = await oldExport.readAsString();

      var audience = SyncedSdb.newInMemory(options: _newOptions());
      var audienceDb = await audience.database;
      var audienceSynchronizer = SyncedSdbSynchronizerFromTekalyExport(
        audience,
        fetchExport: exportContext.fetchExport,
        fetchExportMeta: exportContext.fetchExportMeta,
      );
      await audienceSynchronizer.sync();
      expect(await _itemStoreRef.record('a').getValue(audienceDb), {
        'name': 'A',
      });

      /// A source migration: version 2, change ids start again (2 here too).
      Future<void> setSourceMeta(int changeId) => server.setSyncMetaInfo(
        db,
        SdbSyncMetaInfo()
          ..lastChangeId.v = changeId
          ..sourceVersion.v = 2,
      );
      await _itemStoreRef.record('a').delete(db);
      await setSourceMeta(2);
      result = await server.exportDatabaseToStorage(
        exportContext: exportContext,
      );
      expect(result.written, isTrue);
      expect(result.changeId, 2);
      expect(result.sourceVersion, 2);
      // A new name: the old file, cached as immutable, is not rewritten.
      expect(await publishedFileNames(), [
        'published/project_1/export_2.jsonl',
        'published/project_1/export_meta.json',
        'published/project_1/export_v2_2.jsonl',
      ]);
      expect(await oldExport.readAsString(), oldExportContent);

      // The audience reads the file of the new version.
      await audienceSynchronizer.sync();
      expect(await _itemStoreRef.record('a').getValue(audienceDb), isNull);
      expect((await audience.getSyncMetaInfo())!.sourceVersion.v, 2);
      await audience.close();

      // The new version is the most recent, whatever the change ids.
      await setSourceMeta(3);
      await server.exportDatabaseToStorage(exportContext: exportContext);
      expect(await exportContext.listExportFileIds(), [
        (changeId: 2, sourceVersion: null),
        (changeId: 2, sourceVersion: 2),
        (changeId: 3, sourceVersion: 2),
      ]);
      expect(await exportContext.pruneExports(), [
        (changeId: 2, sourceVersion: null),
      ]);
    });

    group('pruneExports', () {
      /// Writes a file with no meaning at [path].
      Future<void> writeFile(String path) =>
          exportContext.bucket.file(path).writeAsString('-');

      /// Points the meta to [changeId], as a publish would.
      Future<void> writeMeta(int changeId) => exportContext.metaFile
          .writeAsString(jsonEncode({'lastChangeId': changeId}));

      /// The change ids of unversioned export files.
      List<int> changeIdsOf(List<SyncedDbExportFileId> fileIds) => [
        for (var fileId in fileIds) fileId.changeId,
      ];

      /// The change ids of the export files in Storage.
      Future<List<int>> listedChangeIds() async =>
          changeIdsOf(await exportContext.listExportFileIds());

      test('after publishes', () async {
        var db = await server.database;
        var changeIds = <int>[];
        for (var i = 0; i < 4; i++) {
          await _itemStoreRef.record('r$i').put(db, {'i': i});
          await serverSynchronizer.sync();
          var result = await server.exportDatabaseToStorage(
            exportContext: exportContext,
          );
          changeIds.add(result.changeId);
        }
        expect(changeIds, [1, 2, 3, 4]);
        // Not export files of this folder: never touched.
        var others = [
          'published/project_1/notes.txt',
          'published/project_1/export_2.json',
          'published/project_1/sub/export_1.jsonl',
          'published/project_10/export_1.jsonl',
        ];
        for (var path in others) {
          await writeFile(path);
        }
        expect(await listedChangeIds(), [1, 2, 3, 4]);

        expect(changeIdsOf(await exportContext.pruneExports()), [1, 2]);
        expect(
          await publishedFileNames(),
          [
            ...others,
            'published/project_1/export_3.jsonl',
            'published/project_1/export_4.jsonl',
            'published/project_1/export_meta.json',
          ]..sort(),
        );
        expect(changeIdsOf(await exportContext.pruneExports()), isEmpty);

        // The audience still gets the current export.
        var audience = SyncedSdb.newInMemory(options: _newOptions());
        await SyncedSdbSynchronizerFromTekalyExport(
          audience,
          fetchExport: exportContext.fetchExport,
          fetchExportMeta: exportContext.fetchExportMeta,
        ).sync();
        expect(
          await _itemStoreRef.record('r3').getValue(await audience.database),
          {'i': 3},
        );
        await audience.close();
      });

      test('numeric order, meta pointing to an old export', () async {
        for (var changeId in [2, 9, 10, 11, 12]) {
          await writeFile('published/project_1/export_$changeId.jsonl');
        }
        await writeFile('published/project_1/export_07.jsonl');
        expect(await listedChangeIds(), [2, 9, 10, 11, 12]);

        // 12 and 11 are the most recent (10 > 9 > 2 as numbers, not as
        // strings); 2 is what the meta points to.
        await writeMeta(2);
        expect(changeIdsOf(await exportContext.pruneExports()), [9, 10]);
        expect(await listedChangeIds(), [2, 11, 12]);

        await writeMeta(12);
        expect(changeIdsOf(await exportContext.pruneExports(keep: 3)), isEmpty);
        expect(changeIdsOf(await exportContext.pruneExports()), [2]);
      });

      test('no meta, bucket root', () async {
        exportContext = SyncedSdbStorageExportContext(
          storage: newStorageMemory(),
          rootPath: '',
        );
        for (var changeId in [1, 2, 3]) {
          await writeFile('export_$changeId.jsonl');
        }
        await writeFile('dir/export_4.jsonl');
        expect(await listedChangeIds(), [1, 2, 3]);
        expect(changeIdsOf(await exportContext.pruneExports()), [1]);
        expect(await listedChangeIds(), [2, 3]);
      });

      test('two at once', () async {
        // Two writers publishing at the same time list the same old files:
        // the second delete of a file finds it gone.
        for (var changeId in [1, 2, 3, 4]) {
          await writeFile('published/project_1/export_$changeId.jsonl');
        }
        await writeMeta(4);
        var pruned = await Future.wait([
          exportContext.pruneExports(),
          exportContext.pruneExports(),
        ]);
        expect(pruned.map(changeIdsOf), [
          [1, 2],
          [1, 2],
        ]);
        expect(await listedChangeIds(), [3, 4]);
      });

      test('keep at least 2', () async {
        expect(
          () => exportContext.pruneExports(keep: 1),
          throwsA(isA<ArgumentError>()),
        );
      });
    });
  });
}
