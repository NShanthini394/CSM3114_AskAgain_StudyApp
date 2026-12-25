import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../data/notebook.dart';

/// Pointer to a stored note image, backed either by a Firebase Storage [path]
/// (cloud notebooks) or inline base64 [data] (local-only notebooks).
class NoteImageReference {
  const NoteImageReference({this.path, this.data});

  final String? path;
  final String? data;
}

/// Persists, reads, and cleans up images attached to study-note points.
class NoteImageStore {
  static const _maxImageBytes = 5 * 1024 * 1024;

  /// Stores [bytes] in Firebase Storage for cloud notebooks or encodes them as
  /// inline base64 for local notebooks.
  static Future<NoteImageReference> save({
    required Notebook book,
    required String noteId,
    required String pointId,
    required Uint8List bytes,
    required String contentType,
  }) async {
    if (bytes.length > _maxImageBytes) {
      throw StateError('Choose an image smaller than 5 MB.');
    }
    if (book.cloud) {
      final uid = FirebaseAuth.instance.currentUser!.uid;
      final ref = FirebaseStorage.instance.ref(
        'users/$uid/note-images/$noteId/$pointId',
      );
      await ref.putData(bytes, SettableMetadata(contentType: contentType));
      return NoteImageReference(path: ref.fullPath);
    }
    return NoteImageReference(data: base64Encode(bytes));
  }

  /// Deletes a single stored image at [path], ignoring missing objects.
  static Future<void> delete(String path) async {
    try {
      await FirebaseStorage.instance.ref(path).delete();
    } on FirebaseException catch (error) {
      if (error.code != 'object-not-found') rethrow;
    }
  }

  /// Recursively deletes all stored note images belonging to [uid].
  static Future<void> deleteAllForUser(String uid) async {
    try {
      await _deleteFolder(
        FirebaseStorage.instance.ref('users/$uid/note-images'),
      );
    } on FirebaseException catch (error) {
      if (error.code != 'object-not-found') rethrow;
    }
  }

  /// Downloads the raw image bytes stored at [path] up to the 5 MB size cap.
  static Future<Uint8List?> read(String path) =>
      FirebaseStorage.instance.ref(path).getData(_maxImageBytes);

  static Future<void> _deleteFolder(Reference folder) async {
    final result = await folder.listAll();
    for (final item in result.items) {
      try {
        await item.delete();
      } on FirebaseException catch (error) {
        if (error.code != 'object-not-found') rethrow;
      }
    }
    for (final prefix in result.prefixes) {
      await _deleteFolder(prefix);
    }
  }
}
