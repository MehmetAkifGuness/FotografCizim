import 'package:flutter/widgets.dart';

import 'app.dart';
import 'features/photo_acquisition/data/photo_acquisition_service.dart';

void main() {
  runApp(PhotoDrawingApp(photoService: ImagePickerPhotoService()));
}
