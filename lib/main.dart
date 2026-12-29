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
import 'ui/theme/camera_theme.dart';
import 'ui/widgets/device_orientation_scope.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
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
        scaffoldBackgroundColor: CameraThemeTokens.bgDeep,
        colorScheme: ColorScheme.fromSeed(
          seedColor: CameraThemeTokens.accent,
          brightness: Brightness.dark,
        ).copyWith(
          surface: CameraThemeTokens.surface,
          primary: CameraThemeTokens.accent,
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
      builder: (context, child) {
        if (child == null) return const SizedBox.shrink();
        return UpsideDownOrientationAdapter(child: child);
      },
    );
  }
}
