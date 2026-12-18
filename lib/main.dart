import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'bloc/camera_bloc.dart';
import 'bloc/camera_event.dart';
import 'services/camera_service.dart';
import 'services/gallery_service.dart';
import 'services/image_processor.dart';
import 'services/metadata_service.dart';
import 'services/video_processor.dart';
import 'ui/screens/camera_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  runApp(const VintageCameraApp());
}

class VintageCameraApp extends StatelessWidget {
  const VintageCameraApp({
    super.key,
    this.cameraService,
    this.imageProcessor,
    this.galleryService,
    this.metadataService,
    this.videoProcessor,
  });

  final CameraService? cameraService;
  final ImageProcessor? imageProcessor;
  final GalleryService? galleryService;
  final MetadataService? metadataService;
  final VideoProcessor? videoProcessor;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Vintage Camera 90s',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0E0E10),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFF5A623),
          brightness: Brightness.dark,
        ),
      ),
      home: BlocProvider<CameraBloc>(
        create: (_) => CameraBloc(
          cameraService: cameraService ?? CameraService(),
          imageProcessor: imageProcessor ?? const ImageProcessor(),
          galleryService: galleryService ?? const GalleryService(),
          metadataService: metadataService ?? const MetadataService(),
          videoProcessor: videoProcessor ?? const VideoProcessor(),
        )..add(const CameraInitialized()),
        child: const CameraScreen(),
      ),
    );
  }
}
