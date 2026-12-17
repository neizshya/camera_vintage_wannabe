import 'package:bloc_test/bloc_test.dart';
import 'package:camera/camera.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:vintage_camera/bloc/camera_bloc.dart';
import 'package:vintage_camera/bloc/camera_event.dart';
import 'package:vintage_camera/bloc/camera_state.dart';
import 'package:vintage_camera/data/vintage_presets.dart';
import 'package:vintage_camera/models/captured_photo.dart';
import 'package:vintage_camera/models/filter_config.dart';
import 'package:vintage_camera/services/camera_service.dart';
import 'package:vintage_camera/services/gallery_service.dart';
import 'package:vintage_camera/services/image_processor.dart';

class _MockCameraService extends Mock implements CameraService {}

class _MockImageProcessor extends Mock implements ImageProcessor {}

class _MockGalleryService extends Mock implements GalleryService {}

void main() {
  late _MockCameraService cameraService;
  late _MockImageProcessor imageProcessor;
  late _MockGalleryService galleryService;

  setUpAll(() {
    registerFallbackValue(FlashMode.off);
    registerFallbackValue(
      FilterConfig.fromGear(
        camera: VintagePresets.canonEos300,
        lens: VintagePresets.canonEos300.defaultLens,
        film: VintagePresets.kodakGold200,
        showDateStamp: false,
      ),
    );
  });

  setUp(() {
    cameraService = _MockCameraService();
    imageProcessor = _MockImageProcessor();
    galleryService = _MockGalleryService();

    when(() => cameraService.isInitialized).thenReturn(true);
    when(() => cameraService.dispose()).thenAnswer((_) async {});
    when(() => cameraService.setZoomLevel(any())).thenAnswer((_) async {});
    when(() => cameraService.setFlashMode(any())).thenAnswer((_) async {});
    when(
      () => galleryService.loadRecentPhotos(count: any(named: 'count')),
    ).thenAnswer((_) async => const []);
  });

  CameraBloc buildBloc({DateTime? fixedNow}) {
    return CameraBloc(
      cameraService: cameraService,
      imageProcessor: imageProcessor,
      galleryService: galleryService,
      clock: () => fixedNow ?? DateTime(2026, 12, 17, 18, 45),
    );
  }

  group('CameraBloc', () {
    blocTest<CameraBloc, CameraState>(
      'emits [loading, ready] on CameraInitialized success',
      setUp: () {
        when(
          () => cameraService.initialize(
            initialZoom: any(named: 'initialZoom'),
            initialFlashMode: any(named: 'initialFlashMode'),
          ),
        ).thenAnswer((_) async {});
      },
      build: buildBloc,
      act: (bloc) => bloc.add(const CameraInitialized()),
      expect: () => [
        CameraState.initial().copyWith(status: CameraStatus.loading),
        CameraState.initial().copyWith(status: CameraStatus.ready),
      ],
    );

    blocTest<CameraBloc, CameraState>(
      'emits [loading, unavailable] when no hardware camera exists',
      setUp: () {
        when(
          () => cameraService.initialize(
            initialZoom: any(named: 'initialZoom'),
            initialFlashMode: any(named: 'initialFlashMode'),
          ),
        ).thenThrow(const CameraUnavailableException('Simulator'));
      },
      build: buildBloc,
      act: (bloc) => bloc.add(const CameraInitialized()),
      expect: () => [
        CameraState.initial().copyWith(status: CameraStatus.loading),
        CameraState.initial().copyWith(
          status: CameraStatus.unavailable,
          errorMessage: 'Simulator',
        ),
      ],
    );

    blocTest<CameraBloc, CameraState>(
      'selecting a different camera resets selectedLens to its defaultLens and updates zoom',
      build: buildBloc,
      act: (bloc) => bloc.add(
        const VintageCameraSelected(VintagePresets.olympusMjuII),
      ),
      expect: () => [
        CameraState.initial().copyWith(
          selectedCamera: VintagePresets.olympusMjuII,
          selectedLens: VintagePresets.olympusMjuII.defaultLens,
          isDateStampEnabled: true,
        ),
      ],
      verify: (_) {
        verify(
          () => cameraService.setZoomLevel(
            VintagePresets.olympusMjuII.defaultLens.zoomLevel,
          ),
        ).called(1);
      },
    );

    blocTest<CameraBloc, CameraState>(
      'ignores LensSelected if lens does not belong to current camera',
      build: buildBloc,
      act: (bloc) => bloc.add(
        LensSelected(VintagePresets.contaxG2.availableLenses.first),
      ),
      expect: () => <CameraState>[],
    );

    blocTest<CameraBloc, CameraState>(
      'updates lens and zoom when selecting a valid lens for current camera',
      build: buildBloc,
      act: (bloc) => bloc.add(
        LensSelected(VintagePresets.canonEos300.availableLenses[2]),
      ),
      expect: () => [
        CameraState.initial().copyWith(
          selectedLens: VintagePresets.canonEos300.availableLenses[2],
        ),
      ],
      verify: (_) {
        verify(
          () => cameraService.setZoomLevel(
            VintagePresets.canonEos300.availableLenses[2].zoomLevel,
          ),
        ).called(1);
      },
    );

    blocTest<CameraBloc, CameraState>(
      'updates film stock on FilmSelected',
      build: buildBloc,
      act: (bloc) => bloc.add(const FilmSelected(VintagePresets.fujiSuperia400)),
      expect: () => [
        CameraState.initial().copyWith(
          selectedFilm: VintagePresets.fujiSuperia400,
        ),
      ],
    );

    blocTest<CameraBloc, CameraState>(
      'captures, processes, and auto-saves photo to iOS gallery',
      setUp: () {
        when(
          () => cameraService.takePicture(),
        ).thenAnswer((_) async => '/tmp/raw.jpg');
        when(
          () => imageProcessor.processFile(
            sourcePath: any(named: 'sourcePath'),
            filter: any(named: 'filter'),
            capturedAt: any(named: 'capturedAt'),
          ),
        ).thenAnswer((_) async => '/tmp/vintage_1.jpg');
        when(
          () => galleryService.saveImage('/tmp/vintage_1.jpg'),
        ).thenAnswer((_) async {});
      },
      build: () => buildBloc(fixedNow: DateTime(2026, 12, 17, 18, 45)),
      seed: () => CameraState.initial().copyWith(status: CameraStatus.ready),
      act: (bloc) => bloc.add(const PhotoCaptured()),
      expect: () => [
        CameraState.initial().copyWith(status: CameraStatus.capturing),
        CameraState.initial().copyWith(
          status: CameraStatus.saved,
          shotCount: 1,
          lastCapturedPhoto: CapturedPhoto(
            filePath: '/tmp/vintage_1.jpg',
            cameraName: VintagePresets.canonEos300.name,
            lensName: VintagePresets.canonEos300.defaultLens.name,
            filmName: VintagePresets.kodakGold200.name,
            capturedAt: DateTime(2026, 12, 17, 18, 45),
            savedToGallery: true,
          ),
        ),
      ],
      verify: (_) {
        verify(() => galleryService.saveImage('/tmp/vintage_1.jpg')).called(1);
      },
    );
  });
}
