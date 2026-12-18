import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

abstract interface class PhotoAcquisitionService {
  Future<File?> takePhoto();
  Future<File?> pickPhoto();
  Future<File?> recoverLostPhoto();
}

enum PhotoAcquisitionFailure implements Exception {
  accessDenied,
  cameraUnavailable,
  unreadablePhoto,
  unexpected,
}

class ImagePickerPhotoService implements PhotoAcquisitionService {
  final ImagePicker _picker = ImagePicker();

  @override
  Future<File?> takePhoto() => _pick(ImageSource.camera);

  @override
  Future<File?> pickPhoto() => _pick(ImageSource.gallery);

  @override
  Future<File?> recoverLostPhoto() async {
    if (defaultTargetPlatform != TargetPlatform.android) return null;

    try {
      final response = await _picker.retrieveLostData();
      if (response.isEmpty) return null;
      if (response.exception case final error?) throw error;

      final photo = response.files?.firstOrNull;
      if (photo == null || response.type == RetrieveType.video) {
        throw PhotoAcquisitionFailure.unreadablePhoto;
      }
      return File(photo.path);
    } on PlatformException catch (error) {
      throw _failureFor(error.code);
    }
  }

  Future<File?> _pick(ImageSource source) async {
    try {
      final photo = await _picker.pickImage(
        source: source,
        requestFullMetadata: false,
      );
      return photo == null ? null : File(photo.path);
    } on PlatformException catch (error) {
      throw _failureFor(error.code);
    }
  }

  PhotoAcquisitionFailure _failureFor(String code) => switch (code) {
    'camera_access_denied' ||
    'camera_access_restricted' ||
    'photo_access_denied' ||
    'photo_access_restricted' => PhotoAcquisitionFailure.accessDenied,
    'no_available_camera' => PhotoAcquisitionFailure.cameraUnavailable,
    'invalid_image' ||
    'no_valid_image_uri' => PhotoAcquisitionFailure.unreadablePhoto,
    _ => PhotoAcquisitionFailure.unexpected,
  };
}
