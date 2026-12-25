import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../services/note_image_store.dart';

/// Displays an image attached to a study note from in-memory bytes, base64 [data],
/// or a remote/cached storage [path].
class NoteAttachedImage extends StatefulWidget {
  const NoteAttachedImage({super.key, this.path, this.data, this.previewBytes});

  final String? path;
  final String? data;
  final Uint8List? previewBytes;

  @override
  State<NoteAttachedImage> createState() => _NoteAttachedImageState();
}

class _NoteAttachedImageState extends State<NoteAttachedImage> {
  // --- Static Constants ---

  static const _loadErrorMessage = 'This attached image could not be loaded.';

  // --- Fields ---

  Future<Uint8List?>? _downloadFuture;
  Uint8List? _decodedData;
  bool _decodeFailed = false;

  // --- Lifecycle ---

  @override
  void initState() {
    super.initState();
    _syncSource();
  }

  @override
  void didUpdateWidget(covariant NoteAttachedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path ||
        oldWidget.data != widget.data ||
        oldWidget.previewBytes != widget.previewBytes) {
      _syncSource();
    }
  }

  // --- Helpers ---

  void _syncSource() {
    _decodeFailed = false;
    _decodedData = null;

    if (widget.previewBytes != null) {
      _downloadFuture = null;
      return;
    }

    if (widget.data != null) {
      try {
        _decodedData = base64Decode(widget.data!);
      } on FormatException {
        _decodeFailed = true;
      }
      _downloadFuture = null;
      return;
    }

    _downloadFuture = widget.path == null
        ? null
        : NoteImageStore.read(widget.path!);
  }

  // --- UI Builders ---

  Widget _buildImage(Uint8List bytes) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320),
        child: SizedBox(
          width: double.infinity,
          child: Image.memory(
            bytes,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Text(_loadErrorMessage),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_decodeFailed) return const Text(_loadErrorMessage);

    final immediateBytes = widget.previewBytes ?? _decodedData;
    if (immediateBytes != null) return _buildImage(immediateBytes);
    if (_downloadFuture == null) return const SizedBox.shrink();

    return FutureBuilder<Uint8List?>(
      future: _downloadFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) return const Text(_loadErrorMessage);
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.data == null) return const Text(_loadErrorMessage);
        return _buildImage(snapshot.data!);
      },
    );
  }
}
