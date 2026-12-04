import 'dart:typed_data';

import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart' hide PickedFile;

import 'file_pick.dart';

/// PKG-APP-ESSENTIALS-01 — «📷 صوّر دلوقتي» / «🖼️ اختار من الصور» next to every photo the app uploads
/// (product add/edit, used-item and defect photos, report/dispute/return photos).
///
/// Privacy pipeline, client side: EVERY chosen or captured photo is decoded, baked to its displayed
/// orientation, bounded to 1600px on the longest side and re-encoded as JPEG ~q80 — the re-encode drops
/// ALL EXIF, the shooting location (GPS) above all. The server re-encodes a second time (same rules) as
/// the spec's حماية تانية. Only JPEG/PNG/WEBP bytes can come out of [preparePhoto].

/// The longest side the client ships. The server caps larger images again (2000).
const int photoMaxSide = 1600;
const int photoJpegQuality = 80;

/// Decode → bake orientation → bound to [photoMaxSide] → JPEG q80 (EXIF-free). Throws on non-image bytes.
Uint8List preparePhoto(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('الملف مش صورة');
  var image = img.bakeOrientation(decoded);
  // encodeJpg writes the image's EXIF back out — drop it ALL (GPS above all) before encoding.
  image.exif = img.ExifData();
  if (image.width > photoMaxSide || image.height > photoMaxSide) {
    image = img.copyResize(image, width: image.width >= image.height ? photoMaxSide : null, height: image.height > image.width ? photoMaxSide : null);
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: photoJpegQuality));
}

abstract class PhotoPickerService {
  /// 📷 صوّر دلوقتي — camera capture, already through [preparePhoto]; null when cancelled.
  Future<PickedFile?> capture();

  /// 🖼️ اختار من الصور — gallery pick, already through [preparePhoto]; null when cancelled.
  Future<PickedFile?> gallery();
}

class ImagePickerPhotoService implements PhotoPickerService {
  ImagePickerPhotoService([ImagePicker? picker]) : _picker = picker ?? ImagePicker();
  final ImagePicker _picker;

  Future<PickedFile?> _from(ImageSource source, String fallbackName) async {
    final x = await _picker.pickImage(source: source);
    if (x == null) return null;
    final bytes = await x.readAsBytes();
    return PickedFile(name: fallbackName, bytes: preparePhoto(bytes));
  }

  @override
  Future<PickedFile?> capture() => _from(ImageSource.camera, 'camera.jpg');

  @override
  Future<PickedFile?> gallery() => _from(ImageSource.gallery, 'gallery.jpg');
}

/// Test/previews double: scripted bytes per source, recorded calls.
class FakePhotoPickerService implements PhotoPickerService {
  FakePhotoPickerService({this.captureBytes, this.galleryBytes});
  Uint8List? captureBytes;
  Uint8List? galleryBytes;
  int captures = 0;
  int galleryPicks = 0;

  @override
  Future<PickedFile?> capture() async {
    captures++;
    final b = captureBytes;
    return b == null ? null : PickedFile(name: 'camera.jpg', bytes: preparePhoto(b));
  }

  @override
  Future<PickedFile?> gallery() async {
    galleryPicks++;
    final b = galleryBytes;
    return b == null ? null : PickedFile(name: 'gallery.jpg', bytes: preparePhoto(b));
  }
}

final photoPickerProvider = Provider<PhotoPickerService>((ref) => ImagePickerPhotoService());

/// The source sheet («📷 صوّر دلوقتي» / «🖼️ اختار من الصور», plus «📄 اختار ملف» where a document
/// may replace a photo — evidence fields). Photos go through [preparePhoto]; documents go to the
/// classic picker untouched (the server handles them). Returns the file or null.
Future<PickedFile?> pickPhoto(BuildContext context, WidgetRef ref, {bool allowPdf = false}) async {
  final t = EdmnLocalizations.of(context);
  final service = ref.read(photoPickerProvider);
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          key: const Key('photo-capture'),
          leading: const Icon(Icons.photo_camera_outlined),
          title: Text(t.photoCaptureNow),
          onTap: () => Navigator.of(c).pop('camera'),
        ),
        ListTile(
          key: const Key('photo-gallery'),
          leading: const Icon(Icons.photo_library_outlined),
          title: Text(t.photoPickFromGallery),
          onTap: () => Navigator.of(c).pop('gallery'),
        ),
        if (allowPdf)
          ListTile(
            key: const Key('photo-file'),
            leading: const Icon(Icons.insert_drive_file_outlined),
            title: Text(t.photoPickFile),
            onTap: () => Navigator.of(c).pop('file'),
          ),
        const SizedBox(height: EdmnSpacing.xs),
      ]),
    ),
  );
  if (choice == null) return null;
  if (choice == 'file') return ref.read(filePickerProvider).pick();
  return choice == 'camera' ? service.capture() : service.gallery();
}
