import 'package:cv/cv_json.dart';
import 'package:path/path.dart';
import 'package:sembast/utils/sembast_import_export.dart';
import 'package:tekaly_sembast_synced/src/firebase/firebase.dart';
import 'package:tekaly_sembast_synced/src/sync/synced_db.dart';
import 'package:tekaly_sembast_synced/src/sync/synced_db_export.dart';
import 'package:tekartik_firebase_storage/storage.dart';

import 'import_common.dart';

/// Export file name
String getExportFileName(int changeId) => 'export_$changeId.jsonl';

/// Export meta file name
String getExportMetaFileName({String? suffix}) =>
    'export_meta${suffix ?? ''}.json';

/// Export result (only if metaOnly is false)
class SyncedDbExportResult {
  /// Exported JSONL payload size, or `null` when only metadata was written.
  final int? exportSize;

  /// Creates the export result.
  SyncedDbExportResult({required this.exportSize});
}

/// Expor helper
extension SyncedDbExportStorageExt on SyncedDb {
  /// Export
  /// * `export_meta<suffix>.json`
  /// * `export_<changeId>.jsonl`
  ///
  /// The files are written with the cache control of [exportContext]
  /// (`exportCacheControl`, `metaCacheControl`), none when null.
  Future<SyncedDbExportResult> exportDatabaseToStorage({
    required SyncedDbStorageExportContext exportContext,
    bool? metaOnly,
    bool? noMeta,
  }) async {
    metaOnly ??= false;
    noMeta ??= false;
    var exportInfo = await exportInMemoryLegacy();
    int? exportSize;

    var exportMeta = exportInfo.metaInfo.toJson();

    var storage = exportContext.storage;
    var bucket = exportContext.bucketName;
    var rootPath = exportContext.rootPath;
    var changeId = exportInfo.metaInfo.lastChangeId.v!;
    var suffix = exportContext.metaBasenameSuffix;

    if (!metaOnly) {
      var exportContent = exportLinesToJsonlString(exportInfo.data);
      exportSize = exportContent.length;

      /// Write content
      await _writeText(
        storage
            .bucket(bucket)
            .file(url.join(rootPath, getExportFileName(changeId))),
        exportContent,
        cacheControl: exportContext.exportCacheControl,
      );
    }

    if (!noMeta) {
      /// Write meta
      await _writeText(
        storage
            .bucket(bucket)
            .file(url.join(rootPath, getExportMetaFileName(suffix: suffix))),
        exportMeta,
        cacheControl: exportContext.metaCacheControl,
      );
    }
    return SyncedDbExportResult(exportSize: exportSize);
  }
}

/// Writes [text] to [file], with [cacheControl] when not null.
Future<void> _writeText(File file, String text, {String? cacheControl}) async {
  if (cacheControl == null) {
    await file.writeAsString(text);
  } else {
    await file.upload(
      utf8.encode(text),
      options: StorageUploadFileOptions(cacheControl: cacheControl),
    );
  }
}
