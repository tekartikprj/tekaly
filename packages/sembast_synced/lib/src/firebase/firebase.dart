// ignore_for_file: provide_deprecation_message

import 'package:tekaly_synced_db_common/synced_db_common.dart'
    show
        syncedDbStorageExportCacheControl,
        syncedDbStorageExportMetaCacheControl;
import 'package:tekartik_firebase_functions/firebase_functions.dart';

import 'import_firebase.dart';

// Globals for anim app and server.
/// Whether the package is using the Firebase simulator implementation.
var isFirebaseSim = false;

//@deprecated
//late Firestore firestore;

/// Shared Firebase service factories used to build application contexts.
class FirebaseServicesContext {
  /// Firestore service factory.
  final FirestoreService firestore;

  /// Firebase app factory.
  final Firebase firebase;

  /// Creates the services context.
  FirebaseServicesContext({required this.firebase, required this.firestore});

  /// Initializes a Firebase app and returns the bound runtime context.
  FirebaseContext initServices() {
    var firebaseApp = firebase.initializeApp();
    return FirebaseContext(
      services: this,
      firestore: firestore.firestore(firebaseApp),
    );
  }
}

/// Runtime Firebase context bound to an initialized app.
class FirebaseContext {
  /// Services used to build this context.
  final FirebaseServicesContext services;

  /// Firestore instance for the initialized app.
  final Firestore firestore;

  /// Optional Cloud Functions client.
  FirebaseFunctions? functions;

  /// Creates the Firebase runtime context.
  FirebaseContext({
    required this.services,
    this.functions,
    required this.firestore,
  });
}

/// Firebase context associated with a logical application name.
class AppFirebaseContext {
  /// Backing Firebase context.
  final FirebaseContext firebaseContext;

  /// Application name.
  final String app;

  /// Creates the application Firebase context.
  AppFirebaseContext({required this.firebaseContext, required this.app});
}

/// Simulator Firebase context, when one is configured.
FirebaseContext? firebaseSimContext;

/// Active Firebase context, when one is configured.
FirebaseContext? firebaseContextOrNull;

/// Active Firebase context.
FirebaseContext get firebaseContext => firebaseContextOrNull!;

/// Marker interface for storage import contexts.
class SyncedDbStorageImportContext {}

/// Export context
typedef SyncedDbStorageExportContext = SyncedDbStorageImportExportContext;

/// Context for importing data from storage
class SyncedDbStorageImportExportContext
    implements SyncedDbStorageImportContext {
  /// Storage
  final FirebaseStorage storage;

  /// Optional bucket name
  final String? bucketName;

  /// Root path
  final String rootPath;

  /// Optional meta basename suffix
  final String? metaBasenameSuffix;

  /// Cache control of the export files written by `exportDatabaseToStorage`,
  /// none (the Storage default) when null. Not used to import.
  ///
  /// The name of an export file (`export_<changeId>.jsonl`) does not hold
  /// the source version: change ids can start again with a new source
  /// version, which rewrites the file. `no-cache`
  /// ([syncedDbStorageExportMetaCacheControl]) is always right;
  /// [syncedDbStorageExportCacheControl] (cached a year, immutable) only for
  /// a source whose version never changes.
  final String? exportCacheControl;

  /// Cache control of the meta file written by `exportDatabaseToStorage`,
  /// none (the Storage default) when null.
  ///
  /// [syncedDbStorageExportMetaCacheControl] for a public export: the meta
  /// changes at each export. Not used to import.
  final String? metaCacheControl;

  /// Creates the storage import/export context.
  ///
  /// [storage], [bucketName] (the default bucket when null) and [rootPath]
  /// locate the files, [metaBasenameSuffix] names the meta file
  /// (`export_meta<suffix>.json`), [exportCacheControl] and
  /// [metaCacheControl] (an export only) set the cache control of the
  /// files written.
  SyncedDbStorageImportExportContext({
    required this.storage,
    this.bucketName,
    required this.rootPath,
    this.metaBasenameSuffix,
    this.exportCacheControl,
    this.metaCacheControl,
  });
}
