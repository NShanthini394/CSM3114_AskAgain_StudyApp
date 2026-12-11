import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../data/notebook.dart';

class NoteImageReference {
  const NoteImageReference({this.path, this.data});

  final String? path;
  final String? data;
}

class NoteImageStore {
  static Future<NoteImageReference> save({
    required Notebook book,
    required String noteId,
    required String pointId,
    required Uint8List bytes,
    required String contentType,
  }) async {
    if (bytes.length > 5 * 1024 * 1024) {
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

  static Future<void> delete(String path) async {
    try {
      await FirebaseStorage.instance.ref(path).delete();
    } on FirebaseException catch (error) {
      if (error.code != 'object-not-found') rethrow;
    }
  }

  static Future<Uint8List?> read(String path) =>
      FirebaseStorage.instance.ref(path).getData(5 * 1024 * 1024);
}
