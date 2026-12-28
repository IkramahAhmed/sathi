import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';
import 'package:image_picker/image_picker.dart';

import '../../domain/repositories/photo_verifier.dart';

/// Labels the picture with Google ML Kit. Google Play services keeps the model, so it is
/// not in the APK (see the substitution in android/app/build.gradle.kts). It is downloaded
/// once; after that this runs without a network. Pictures are never sent anywhere.
class MlKitPhotoVerifier implements PhotoVerifier {
  @override
  Future<PhotoVerdict> check(String path) async =>
      judgePhotoLabels([for (final l in await _labels(InputImage.fromFilePath(path))) PhotoLabel(l.label, l.confidence)]);

  @override
  Future<bool> prepare() async {
    // The smallest picture ML Kit accepts, all black. Using the model makes Android get it.
    const side = 32;
    final blank = InputImage.fromBytes(
      bytes: Uint8List(side * side * 3 ~/ 2),
      metadata: InputImageMetadata(
        size: const Size(32, 32),
        rotation: InputImageRotation.rotation0deg,
        format: InputImageFormat.nv21,
        bytesPerRow: side,
      ),
    );
    try {
      await _labels(blank);
      return true;
    } on PhotoCheckNotReady {
      return false;
    }
  }

  Future<List<ImageLabel>> _labels(InputImage image) async {
    final labeler = ImageLabeler(options: ImageLabelerOptions(confidenceThreshold: 0.4));
    try {
      return await labeler.processImage(image);
    } on PlatformException catch (error) {
      // ML Kit has no error code for this through the plugin, only its message:
      // "Waiting for the ... module to be downloaded. Please wait."
      if ('${error.message} ${error.details}'.contains('download')) throw const PhotoCheckNotReady();
      rethrow;
    } finally {
      await labeler.close();
    }
  }
}

/// Camera only: the user cannot pick an old picture from the gallery.
class CameraPhotoSource implements PhotoSource {
  CameraPhotoSource([ImagePicker? picker]) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<String?> takePhoto() async {
    final shot = await _picker.pickImage(
      source: ImageSource.camera,
      maxWidth: 1024,
      imageQuality: 80,
    );
    return shot?.path;
  }

  @override
  Future<void> discard(String path) async {
    try {
      await File(path).delete();
    } catch (_) {}
  }
}
