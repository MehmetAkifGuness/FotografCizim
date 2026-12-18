import 'package:flutter/material.dart';

import 'features/photo_acquisition/data/photo_acquisition_service.dart';
import 'features/photo_acquisition/presentation/photo_acquisition_screen.dart';

class PhotoDrawingApp extends StatelessWidget {
  const PhotoDrawingApp({super.key, required this.photoService});

  final PhotoAcquisitionService photoService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Fotoğraf Çizim',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF226455)),
      ),
      home: PhotoAcquisitionScreen(photoService: photoService),
    );
  }
}
