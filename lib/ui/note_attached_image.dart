import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../services/note_image_store.dart';

class NoteAttachedImage extends StatefulWidget {
  const NoteAttachedImage({super.key, this.path, this.data, this.previewBytes});

  final String? path;
  final String? data;
  final Uint8List? previewBytes;

  @override
  State<NoteAttachedImage> createState() => _NoteAttachedImageState();
}

class _NoteAttachedImageState extends State<NoteAttachedImage> {
  Future<Uint8List?>? _download;

  @override
  void initState() {
    super.initState();
    _loadUrl();
  }

  @override
  void didUpdateWidget(covariant NoteAttachedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _loadUrl();
  }

  void _loadUrl() {
    _download = widget.path == null ? null : NoteImageStore.read(widget.path!);
  }

  @override
  Widget build(BuildContext context) {
    final bytes =
        widget.previewBytes ??
        (widget.data == null ? null : base64Decode(widget.data!));
    if (bytes != null) return _image(Image.memory(bytes, fit: BoxFit.contain));
    if (_download == null) return const SizedBox.shrink();
    return FutureBuilder<Uint8List?>(
      future: _download,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text('This attached image could not be loaded.');
        }
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.data == null) {
          return const Text('This attached image could not be loaded.');
        }
        return _image(Image.memory(snapshot.data!, fit: BoxFit.contain));
      },
    );
  }

  Widget _image(Widget image) => ClipRRect(
    borderRadius: BorderRadius.circular(14),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 320),
      child: SizedBox(width: double.infinity, child: image),
    ),
  );
}
