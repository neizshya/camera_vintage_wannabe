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
import 'package:vintage_camera/models/video_settings.dart';
import 'package:vintage_camera/services/camera_service.dart';
import 'package:vintage_camera/services/gallery_service.dart';
import 'package:vintage_camera/services/image_processor.dart';
import 'package:vintage_camera/services/metadata_service.dart';
import 'package:vintage_camera/services/video_processor.dart';

class _MockCameraService extends Mock implements CameraService {}

class _MockImageProcessor extends Mock implements ImageProcessor {}

class _MockGalleryService extends Mock implements GalleryService {}

class _MockMetadataService extends Mock implements MetadataService {}

class _MockVideoProcessor extends Mock implements VideoProcessor {}

void main() {
  late _MockCameraService cameraService;
  late _MockImageProcessor imageProcessor;
  late _MockGalleryService galleryService;
  late _MockMetadataService metadataService;
  late _MockVideoProcessor videoProcessor;

  setUpAll(() {
    registerFallbackValue(FlashMode.off);
    registerFallbackValue(ResolutionPreset.max);
    registerFallbackValue(VideoResolution.hd1080);
    registerFallbackValue(VideoFps.fps30);
    registerFallbackValue(VintagePresets.canonEos300);
    registerFallbackValue(VintagePresets.canonEos300.defaultLens);
    registerFallbackValue(VintagePresets.kodakGold200);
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
    metadataService = _MockMetadataService();
    videoProcessor = _MockVideoProcessor();

    when(() => cameraService.isInitialized).thenReturn(true);
    when(() => cameraService.minZoomLevel).thenReturn(1.0);
    when(() => cameraService.maxZoomLevel).thenReturn(8.0);
    when(() => cameraService.minExposureOffset).thenReturn(-2.0);
    when(() => cameraService.maxExposureOffset).thenReturn(2.0);
    when(() => cameraService.dispose()).thenAnswer((_) async {});
    when(() => cameraService.setZoomLevel(any())).thenAnswer((_) async {});
    when(() => cameraService.setFlashMode(any())).thenAnswer((_) async {});
    when(() => cameraService.setExposureOffset(any()))
        .thenAnswer((inv) async => inv.positionalArguments.first as double);
    when(() => cameraService.setExposureLocked(any())).thenAnswer((_) async {});
    when(() => cameraService.setFocusLocked(any())).thenAnswer((_) async {});
    when(() => cameraService.getManualCapabilities())
        .thenAnswer((_) async => const ManualCameraCapabilities(
              supportsManualFocus: true,
              supportsManualExposure: true,
              minIso: 50,
              maxIso: 3200,
              minShutterSec: 1 / 4000,
              maxShutterSec: 1.0,
              currentIso: 200,
              currentShutterSec: 1 / 125,
              currentLensPosition: 0.5,
            ));
    when(() => cameraService.setManualFocus(any())).thenAnswer((_) async => true);
    when(() => cameraService.resetAutoFocus()).thenAnswer((_) async {});
    when(
      () => cameraService.setManualExposure(
        iso: any(named: 'iso'),
        durationSec: any(named: 'durationSec'),
      ),
    ).thenAnswer((_) async => true);
    when(() => cameraService.resetAutoExposure()).thenAnswer((_) async {});
    when(
      () => cameraService.initialize(
        direction: any(named: 'direction'),
        initialZoom: any(named: 'initialZoom'),
        initialFlashMode: any(named: 'initialFlashMode'),
        enableAudio: any(named: 'enableAudio'),
        resolutionPreset: any(named: 'resolutionPreset'),
        fps: any(named: 'fps'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => galleryService.loadRecentPhotos(count: any(named: 'count')),
    ).thenAnswer((_) async => const []);
    when(() => metadataService.initializeLocation()).thenAnswer((_) async {});
    when(
      () => metadataService.writePhotoMetadata(
        filePath: any(named: 'filePath'),
        rawSourcePath: any(named: 'rawSourcePath'),
        camera: any(named: 'camera'),
        lens: any(named: 'lens'),
        film: any(named: 'film'),
        capturedAt: any(named: 'capturedAt'),
        exposureBias: any(named: 'exposureBias'),
        manualIso: any(named: 'manualIso'),
        manualShutterSec: any(named: 'manualShutterSec'),
      ),
    ).thenAnswer((_) async {});
  });

  CameraBloc buildBloc({DateTime? fixedNow}) {
    return CameraBloc(
      cameraService: cameraService,
      imageProcessor: imageProcessor,
      galleryService: galleryService,
      metadataService: metadataService,
      videoProcessor: videoProcessor,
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
            direction: any(named: 'direction'),
            initialZoom: any(named: 'initialZoom'),
            initialFlashMode: any(named: 'initialFlashMode'),
            enableAudio: any(named: 'enableAudio'),
            resolutionPreset: any(named: 'resolutionPreset'),
            fps: any(named: 'fps'),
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
        const VintageCameraSelected(VintagePresets.holga120n),
      ),
      expect: () => [
        CameraState.initial().copyWith(
          selectedCamera: VintagePresets.holga120n,
          selectedLens: VintagePresets.holga120n.defaultLens,
          selectedFilm: VintagePresets.holga120Color,
          isDateStampEnabled: false,
        ),
      ],
      verify: (_) {
        verify(
          () => cameraService.setZoomLevel(
            VintagePresets.holga120n.defaultLens.zoomLevel,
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
            disableApertureBokeh: any(named: 'disableApertureBokeh'),
            depthPath: any(named: 'depthPath'),
            focusPointX: any(named: 'focusPointX'),
            focusPointY: any(named: 'focusPointY'),
            applyPhysicalOrientation: any(named: 'applyPhysicalOrientation'),
            captureOrientation: any(named: 'captureOrientation'),
          ),
        ).thenAnswer((_) async => '/tmp/vintage_1.jpg');
        when(
          () => galleryService.saveImage('/tmp/vintage_1.jpg'),
        ).thenAnswer((_) async {});
      },
      build: () => buildBloc(fixedNow: DateTime(2026, 12, 17, 18, 45)),
      seed: () => CameraState.initial().copyWith(status: CameraStatus.ready),
      act: (bloc) => bloc.add(const PhotoCaptured()),
      wait: const Duration(milliseconds: 50),
      expect: () => [
        CameraState.initial().copyWith(status: CameraStatus.capturing),
        CameraState.initial().copyWith(status: CameraStatus.ready),
        CameraState.initial().copyWith(
          status: CameraStatus.saved,
          shotCount: 1,
          lastCapturedPhoto: CapturedPhoto(
            filePath: '/tmp/vintage_1.jpg',
            cameraName: VintagePresets.canonEos300.name,
            lensName: VintagePresets.canonEos300.defaultLens.name,
            filmName: VintagePresets.eos300Gold.name,
            capturedAt: DateTime(2026, 12, 17, 18, 45),
            savedToGallery: true,
          ),
        ),
      ],
      verify: (_) {
        verify(
          () => metadataService.writePhotoMetadata(
            filePath: '/tmp/vintage_1.jpg',
            rawSourcePath: '/tmp/raw.jpg',
            camera: VintagePresets.canonEos300,
            lens: VintagePresets.canonEos300.defaultLens,
            film: VintagePresets.eos300Gold,
            capturedAt: DateTime(2026, 12, 17, 18, 45),
            exposureBias: 0.0,
            manualIso: null,
            manualShutterSec: null,
          ),
        ).called(1);
        verify(() => galleryService.saveImage('/tmp/vintage_1.jpg')).called(1);
      },
    );

    blocTest<CameraBloc, CameraState>(
      'PhotoCaptured overrides synthetic aperture bokeh when Manual Focus (MF) is active',
      setUp: () {
        when(
          () => cameraService.takePicture(),
        ).thenAnswer((_) async => '/tmp/raw_mf.jpg');
        when(
          () => imageProcessor.processFile(
            sourcePath: any(named: 'sourcePath'),
            filter: any(named: 'filter'),
            capturedAt: any(named: 'capturedAt'),
            disableApertureBokeh: any(named: 'disableApertureBokeh'),
            depthPath: any(named: 'depthPath'),
            focusPointX: any(named: 'focusPointX'),
            focusPointY: any(named: 'focusPointY'),
            applyPhysicalOrientation: any(named: 'applyPhysicalOrientation'),
            captureOrientation: any(named: 'captureOrientation'),
          ),
        ).thenAnswer((_) async => '/tmp/vintage_mf.jpg');
        when(
          () => galleryService.saveImage('/tmp/vintage_mf.jpg'),
        ).thenAnswer((_) async {});
      },
      build: () => buildBloc(fixedNow: DateTime(2026, 12, 29, 15, 0)),
      seed: () => CameraState.initial().copyWith(
        status: CameraStatus.ready,
        isProMode: true,
        isManualFocus: true,
        manualFocusPosition: 0.35,
      ),
      act: (bloc) => bloc.add(const PhotoCaptured()),
      wait: const Duration(milliseconds: 50),
      verify: (_) {
        verify(
          () => imageProcessor.processFile(
            sourcePath: '/tmp/raw_mf.jpg',
            filter: any(named: 'filter'),
            capturedAt: DateTime(2026, 12, 29, 15, 0),
            disableApertureBokeh: true,
            depthPath: any(named: 'depthPath'),
            focusPointX: any(named: 'focusPointX'),
            focusPointY: any(named: 'focusPointY'),
            applyPhysicalOrientation: any(named: 'applyPhysicalOrientation'),
            captureOrientation: any(named: 'captureOrientation'),
          ),
        ).called(1);
      },
    );
    blocTest<CameraBloc, CameraState>(
      'switching to video mode selects Handycam Hi8 camcorder, Hi8 tape, and reinitializes with audio/FPS',
      build: buildBloc,
      seed: () => CameraState.initial().copyWith(status: CameraStatus.ready),
      act: (bloc) => bloc.add(const CaptureModeChanged(CaptureMode.video)),
      wait: const Duration(milliseconds: 60),
      expect: () => [
        CameraState.initial().copyWith(
          status: CameraStatus.loading,
          captureMode: CaptureMode.video,
          selectedCamera: VintagePresets.sonyHandycamHi8,
          selectedLens: VintagePresets.sonyHandycamHi8.defaultLens,
          selectedFilm: VintagePresets.hi8Tape,
          isDateStampEnabled: true,
        ),
        CameraState.initial().copyWith(
          status: CameraStatus.ready,
          captureMode: CaptureMode.video,
          selectedCamera: VintagePresets.sonyHandycamHi8,
          selectedLens: VintagePresets.sonyHandycamHi8.defaultLens,
          selectedFilm: VintagePresets.hi8Tape,
          isDateStampEnabled: true,
        ),
      ],
      verify: (_) {
        verify(
          () => cameraService.initialize(
            initialZoom: VintagePresets.sonyHandycamHi8.defaultLens.zoomLevel,
            initialFlashMode: FlashMode.off,
            enableAudio: true,
            resolutionPreset: ResolutionPreset.veryHigh,
            fps: 30,
          ),
        ).called(1);
      },
    );

    blocTest<CameraBloc, CameraState>(
      'records, renders GPU vintage video, and saves to iOS Photos',
      setUp: () {
        when(() => cameraService.startVideoRecording()).thenAnswer((_) async {});
        when(() => cameraService.stopVideoRecording())
            .thenAnswer((_) async => '/tmp/raw_clip.mov');
        when(
          () => videoProcessor.processVideo(
            sourcePath: any(named: 'sourcePath'),
            filter: any(named: 'filter'),
            camera: any(named: 'camera'),
            lens: any(named: 'lens'),
            film: any(named: 'film'),
            resolution: any(named: 'resolution'),
            fps: any(named: 'fps'),
            recordedAt: any(named: 'recordedAt'),
            captureOrientation: any(named: 'captureOrientation'),
          ),
        ).thenAnswer((_) async => '/tmp/vintage_clip.mov');
        when(() => galleryService.saveVideo('/tmp/vintage_clip.mov'))
            .thenAnswer((_) async {});
      },
      build: () => buildBloc(fixedNow: DateTime(2026, 12, 18, 7, 0)),
      seed: () => CameraState.initial().copyWith(
        status: CameraStatus.ready,
        captureMode: CaptureMode.video,
        videoResolution: VideoResolution.uhd4k,
        videoFps: VideoFps.fps60,
        selectedCamera: VintagePresets.sonyHandycamHi8,
        selectedLens: VintagePresets.sonyHandycamHi8.defaultLens,
        selectedFilm: VintagePresets.hi8Tape,
      ),
      act: (bloc) async {
        bloc.add(const VideoRecordingToggled());
        await Future<void>.delayed(Duration.zero);
        bloc.add(const VideoRecordingToggled());
      },
      expect: () => [
        CameraState.initial().copyWith(
          status: CameraStatus.recording,
          captureMode: CaptureMode.video,
          videoResolution: VideoResolution.uhd4k,
          videoFps: VideoFps.fps60,
          selectedCamera: VintagePresets.sonyHandycamHi8,
          selectedLens: VintagePresets.sonyHandycamHi8.defaultLens,
          selectedFilm: VintagePresets.hi8Tape,
          recordingStartedAt: DateTime(2026, 12, 18, 7, 0),
        ),
        CameraState.initial().copyWith(
          status: CameraStatus.processingVideo,
          captureMode: CaptureMode.video,
          videoResolution: VideoResolution.uhd4k,
          videoFps: VideoFps.fps60,
          selectedCamera: VintagePresets.sonyHandycamHi8,
          selectedLens: VintagePresets.sonyHandycamHi8.defaultLens,
          selectedFilm: VintagePresets.hi8Tape,
        ),
        CameraState.initial().copyWith(
          status: CameraStatus.saved,
          captureMode: CaptureMode.video,
          videoResolution: VideoResolution.uhd4k,
          videoFps: VideoFps.fps60,
          selectedCamera: VintagePresets.sonyHandycamHi8,
          selectedLens: VintagePresets.sonyHandycamHi8.defaultLens,
          selectedFilm: VintagePresets.hi8Tape,
          shotCount: 1,
          lastCapturedPhoto: CapturedPhoto(
            filePath: '/tmp/vintage_clip.mov',
            cameraName: VintagePresets.sonyHandycamHi8.name,
            lensName: VintagePresets.sonyHandycamHi8.defaultLens.name,
            filmName: VintagePresets.hi8Tape.name,
            capturedAt: DateTime(2026, 12, 18, 7, 0),
            savedToGallery: true,
            isVideo: true,
          ),
        ),
      ],
      verify: (_) {
        verify(() => galleryService.saveVideo('/tmp/vintage_clip.mov')).called(1);
      },
    );
    blocTest<CameraBloc, CameraState>(
      'selecting Leica M6 auto-loads M6 Classic and exposes 3 M6 variants at front of film list',
      build: buildBloc,
      act: (bloc) => bloc.add(const VintageCameraSelected(VintagePresets.leicaM6)),
      expect: () => [
        CameraState.initial().copyWith(
          selectedCamera: VintagePresets.leicaM6,
          selectedLens: VintagePresets.leicaM6.defaultLens,
          selectedFilm: VintagePresets.m6Classic,
        ),
      ],
      verify: (bloc) {
        expect(
          bloc.state.availableFilms.take(3).toList(),
          VintagePresets.leicaM6Films,
        );
      },
    );

    blocTest<CameraBloc, CameraState>(
      'selecting Nikon FM2n auto-loads FM2n Color and exposes FM2n Color & B&W Y48 at front',
      build: buildBloc,
      act: (bloc) => bloc.add(const VintageCameraSelected(VintagePresets.nikonFm2n)),
      expect: () => [
        CameraState.initial().copyWith(
          selectedCamera: VintagePresets.nikonFm2n,
          selectedLens: VintagePresets.nikonFm2n.defaultLens,
          selectedFilm: VintagePresets.fm2nColor,
          isDateStampEnabled: false,
        ),
      ],
      verify: (bloc) {
        expect(
          bloc.state.availableFilms.take(2).toList(),
          VintagePresets.nikonFm2nFilms,
        );
      },
    );

    blocTest<CameraBloc, CameraState>(
      'selecting Contax G2 auto-loads G2 Zeiss T* and exposes G2 Zeiss T* & G2 TLA 200 at front',
      build: buildBloc,
      act: (bloc) => bloc.add(const VintageCameraSelected(VintagePresets.contaxG2)),
      expect: () => [
        CameraState.initial().copyWith(
          selectedCamera: VintagePresets.contaxG2,
          selectedLens: VintagePresets.contaxG2.defaultLens,
          selectedFilm: VintagePresets.g2ZeissPop,
          isDateStampEnabled: false,
        ),
      ],
      verify: (bloc) {
        expect(
          bloc.state.availableFilms.take(2).toList(),
          VintagePresets.contaxG2Films,
        );
      },
    );

    blocTest<CameraBloc, CameraState>(
      'selecting Contax T2 auto-loads T2 Sonnar 400, enables Data Back Quartz, and exposes T2 presets at front',
      build: buildBloc,
      act: (bloc) => bloc.add(const VintageCameraSelected(VintagePresets.contaxT2)),
      expect: () => [
        CameraState.initial().copyWith(
          selectedCamera: VintagePresets.contaxT2,
          selectedLens: VintagePresets.contaxT2.defaultLens,
          selectedFilm: VintagePresets.t2Sonnar400,
          isDateStampEnabled: true,
        ),
      ],
      verify: (bloc) {
        expect(
          bloc.state.availableFilms.take(2).toList(),
          VintagePresets.contaxT2Films,
        );
      },
    );

    blocTest<CameraBloc, CameraState>(
      'selecting Olympus mju-II auto-loads Mju-II Superia, enables Quartz Date, and exposes 3 mju-II presets at front',
      build: buildBloc,
      act: (bloc) => bloc.add(const VintageCameraSelected(VintagePresets.olympusMjuII)),
      expect: () => [
        CameraState.initial().copyWith(
          selectedCamera: VintagePresets.olympusMjuII,
          selectedLens: VintagePresets.olympusMjuII.defaultLens,
          selectedFilm: VintagePresets.mjuSuperia400,
          isDateStampEnabled: true,
        ),
      ],
      verify: (bloc) {
        expect(
          bloc.state.availableFilms.take(3).toList(),
          VintagePresets.olympusMjuIIFilms,
        );
      },
    );

    blocTest<CameraBloc, CameraState>(
      'selecting Lomo LC-A auto-loads Lomo X-Pro 400, disables date stamp, and exposes 3 Lomo presets at front',
      build: buildBloc,
      act: (bloc) => bloc.add(const VintageCameraSelected(VintagePresets.lomoLca)),
      expect: () => [
        CameraState.initial().copyWith(
          selectedCamera: VintagePresets.lomoLca,
          selectedLens: VintagePresets.lomoLca.defaultLens,
          selectedFilm: VintagePresets.lomoXPro400,
          isDateStampEnabled: false,
        ),
      ],
      verify: (bloc) {
        expect(
          bloc.state.availableFilms.take(3).toList(),
          VintagePresets.lomoLcaFilms,
        );
      },
    );

    blocTest<CameraBloc, CameraState>(
      'selecting Fujifilm QuickSnap auto-loads QuickSnap 400, disables date stamp, and exposes 2 QuickSnap presets at front',
      build: buildBloc,
      act: (bloc) => bloc.add(const VintageCameraSelected(VintagePresets.fujiQuickSnap)),
      expect: () => [
        CameraState.initial().copyWith(
          selectedCamera: VintagePresets.fujiQuickSnap,
          selectedLens: VintagePresets.fujiQuickSnap.defaultLens,
          selectedFilm: VintagePresets.quickSnap400,
          isDateStampEnabled: false,
        ),
      ],
      verify: (bloc) {
        expect(
          bloc.state.availableFilms.take(2).toList(),
          VintagePresets.fujiQuickSnapFilms,
        );
      },
    );

    blocTest<CameraBloc, CameraState>(
      'selecting Polaroid 600 auto-loads 600 Warm Flash, disables date stamp, and exposes 3 Polaroid 600 presets at front',
      build: buildBloc,
      act: (bloc) => bloc.add(const VintageCameraSelected(VintagePresets.polaroid600)),
      expect: () => [
        CameraState.initial().copyWith(
          selectedCamera: VintagePresets.polaroid600,
          selectedLens: VintagePresets.polaroid600.defaultLens,
          selectedFilm: VintagePresets.polaroid600Warm,
          isDateStampEnabled: false,
        ),
      ],
      verify: (bloc) {
        expect(
          bloc.state.availableFilms.take(3).toList(),
          VintagePresets.polaroid600Films,
        );
      },
    );

    blocTest<CameraBloc, CameraState>(
      'selecting Holga 120N auto-loads Holga 120 Color, disables date stamp, and exposes 3 Holga 120 presets at front',
      build: buildBloc,
      act: (bloc) => bloc.add(const VintageCameraSelected(VintagePresets.holga120n)),
      expect: () => [
        CameraState.initial().copyWith(
          selectedCamera: VintagePresets.holga120n,
          selectedLens: VintagePresets.holga120n.defaultLens,
          selectedFilm: VintagePresets.holga120Color,
          isDateStampEnabled: false,
        ),
      ],
      verify: (bloc) {
        expect(
          bloc.state.availableFilms.take(3).toList(),
          VintagePresets.holga120nFilms,
        );
      },
    );

    blocTest<CameraBloc, CameraState>(
      'selecting Panasonic VHS-C in video mode auto-loads VHS SP Tape and exposes SP/SLP at front',
      build: buildBloc,
      seed: () => CameraState.initial().copyWith(
        status: CameraStatus.ready,
        captureMode: CaptureMode.video,
        selectedCamera: VintagePresets.sonyHandycamHi8,
        selectedLens: VintagePresets.sonyHandycamHi8.defaultLens,
        selectedFilm: VintagePresets.hi8Tape,
      ),
      act: (bloc) =>
          bloc.add(const VintageCameraSelected(VintagePresets.panasonicVhsC)),
      expect: () => [
        CameraState.initial().copyWith(
          status: CameraStatus.ready,
          captureMode: CaptureMode.video,
          selectedCamera: VintagePresets.panasonicVhsC,
          selectedLens: VintagePresets.panasonicVhsC.defaultLens,
          selectedFilm: VintagePresets.vhsSpTape,
          isDateStampEnabled: true,
        ),
      ],
      verify: (bloc) {
        expect(
          bloc.state.availableFilms.take(2).toList(),
          VintagePresets.panasonicVhsCFilms,
        );
      },
    );

    blocTest<CameraBloc, CameraState>(
      'selecting Sony DCR-VX1000 in video mode auto-loads MiniDV 3CCD and exposes VX1000 presets at front',
      build: buildBloc,
      seed: () => CameraState.initial().copyWith(
        status: CameraStatus.ready,
        captureMode: CaptureMode.video,
        selectedCamera: VintagePresets.sonyHandycamHi8,
        selectedLens: VintagePresets.sonyHandycamHi8.defaultLens,
        selectedFilm: VintagePresets.hi8Tape,
      ),
      act: (bloc) =>
          bloc.add(const VintageCameraSelected(VintagePresets.sonyVx1000)),
      expect: () => [
        CameraState.initial().copyWith(
          status: CameraStatus.ready,
          captureMode: CaptureMode.video,
          selectedCamera: VintagePresets.sonyVx1000,
          selectedLens: VintagePresets.sonyVx1000.defaultLens,
          selectedFilm: VintagePresets.miniDv3Ccd,
          isDateStampEnabled: false,
        ),
      ],
      verify: (bloc) {
        expect(
          bloc.state.availableFilms.take(2).toList(),
          VintagePresets.sonyVx1000Films,
        );
      },
    );

    blocTest<CameraBloc, CameraState>(
      'selecting Canon XL1 in video mode auto-loads XL1 Frame 30p and exposes XL1 Frame/Matte presets at front',
      build: buildBloc,
      seed: () => CameraState.initial().copyWith(
        status: CameraStatus.ready,
        captureMode: CaptureMode.video,
        selectedCamera: VintagePresets.sonyHandycamHi8,
        selectedLens: VintagePresets.sonyHandycamHi8.defaultLens,
        selectedFilm: VintagePresets.hi8Tape,
      ),
      act: (bloc) =>
          bloc.add(const VintageCameraSelected(VintagePresets.canonXl1)),
      expect: () => [
        CameraState.initial().copyWith(
          status: CameraStatus.ready,
          captureMode: CaptureMode.video,
          selectedCamera: VintagePresets.canonXl1,
          selectedLens: VintagePresets.canonXl1.defaultLens,
          selectedFilm: VintagePresets.xl1FrameMode,
          isDateStampEnabled: false,
        ),
      ],
      verify: (bloc) {
        expect(
          bloc.state.availableFilms.take(2).toList(),
          VintagePresets.canonXl1Films,
        );
      },
    );

    blocTest<CameraBloc, CameraState>(
      'selecting Super 8mm Cine in video mode auto-loads Kodachrome 40 and exposes Super 8 stocks at front',
      build: buildBloc,
      seed: () => CameraState.initial().copyWith(
        status: CameraStatus.ready,
        captureMode: CaptureMode.video,
        selectedCamera: VintagePresets.sonyHandycamHi8,
        selectedLens: VintagePresets.sonyHandycamHi8.defaultLens,
        selectedFilm: VintagePresets.hi8Tape,
      ),
      act: (bloc) =>
          bloc.add(const VintageCameraSelected(VintagePresets.super8Cine)),
      expect: () => [
        CameraState.initial().copyWith(
          status: CameraStatus.ready,
          captureMode: CaptureMode.video,
          selectedCamera: VintagePresets.super8Cine,
          selectedLens: VintagePresets.super8Cine.defaultLens,
          selectedFilm: VintagePresets.super8Kodachrome40,
          isDateStampEnabled: false,
        ),
      ],
      verify: (bloc) {
        expect(
          bloc.state.availableFilms.take(2).toList(),
          VintagePresets.super8CineFilms,
        );
      },
    );

    blocTest<CameraBloc, CameraState>(
      'PRO mode controls hardware EV and AE/AF lock for photo & video and resets cleanly on exit',
      build: buildBloc,
      seed: () => CameraState.initial().copyWith(status: CameraStatus.ready),
      act: (bloc) {
        bloc
          ..add(const ProModeToggled())
          ..add(const ExposureOffsetChanged(1.2))
          ..add(const AeLockToggled())
          ..add(const AfLockToggled())
          ..add(const ProModeToggled());
      },
      expect: () => [
        CameraState.initial().copyWith(
          status: CameraStatus.ready,
          isProMode: true,
        ),
        CameraState.initial().copyWith(
          status: CameraStatus.ready,
          isProMode: true,
          exposureOffset: 1.2,
        ),
        CameraState.initial().copyWith(
          status: CameraStatus.ready,
          isProMode: true,
          exposureOffset: 1.2,
          isAeLocked: true,
        ),
        CameraState.initial().copyWith(
          status: CameraStatus.ready,
          isProMode: true,
          exposureOffset: 1.2,
          isAeLocked: true,
          isAfLocked: true,
        ),
        CameraState.initial().copyWith(
          status: CameraStatus.ready,
          isProMode: false,
          exposureOffset: 0.0,
          isAeLocked: false,
          isAfLocked: false,
        ),
      ],
      verify: (_) {
        verify(() => cameraService.setExposureOffset(1.2)).called(1);
        verify(() => cameraService.setExposureLocked(true)).called(1);
        verify(() => cameraService.setFocusLocked(true)).called(1);
        verify(() => cameraService.setExposureLocked(false)).called(1);
        verify(() => cameraService.setFocusLocked(false)).called(1);
        verify(() => cameraService.setExposureOffset(0.0)).called(1);
      },
    );

    blocTest<CameraBloc, CameraState>(
      'PRO mode controls manual focus (MF), ISO, and shutter speed and resets cleanly',
      build: buildBloc,
      seed: () => CameraState.initial().copyWith(
        status: CameraStatus.ready,
        isProMode: true,
      ),
      act: (bloc) {
        bloc
          ..add(const ManualFocusChanged(0.96))
          ..add(const ManualIsoChanged(400))
          ..add(const ManualShutterChanged(1 / 60))
          ..add(const ManualFocusReset())
          ..add(const ManualExposureReset());
      },
      expect: () => [
        CameraState.initial().copyWith(
          status: CameraStatus.ready,
          isProMode: true,
          isManualFocus: true,
          isAfLocked: true,
          manualFocusPosition: 0.96,
        ),
        CameraState.initial().copyWith(
          status: CameraStatus.ready,
          isProMode: true,
          isManualFocus: true,
          isAfLocked: true,
          manualFocusPosition: 0.96,
          isManualExposure: true,
          isAeLocked: true,
          manualIso: 400,
        ),
        CameraState.initial().copyWith(
          status: CameraStatus.ready,
          isProMode: true,
          isManualFocus: true,
          isAfLocked: true,
          manualFocusPosition: 0.96,
          isManualExposure: true,
          isAeLocked: true,
          manualIso: 400,
          manualShutterSec: 1 / 60,
        ),
        CameraState.initial().copyWith(
          status: CameraStatus.ready,
          isProMode: true,
          isManualFocus: false,
          isAfLocked: false,
          manualFocusPosition: 0.96,
          isManualExposure: true,
          isAeLocked: true,
          manualIso: 400,
          manualShutterSec: 1 / 60,
        ),
        CameraState.initial().copyWith(
          status: CameraStatus.ready,
          isProMode: true,
          isManualFocus: false,
          isAfLocked: false,
          manualFocusPosition: 0.96,
          isManualExposure: false,
          isAeLocked: false,
          exposureOffset: 0.0,
          manualIso: 400,
          manualShutterSec: 1 / 60,
        ),
      ],
      verify: (_) {
        verify(() => cameraService.setManualFocus(0.96)).called(1);
        verify(
          () => cameraService.setManualExposure(
            iso: 400,
            durationSec: 1 / 125,
          ),
        ).called(1);
        verify(
          () => cameraService.setManualExposure(
            iso: 400,
            durationSec: 1 / 60,
          ),
        ).called(1);
        verify(() => cameraService.resetAutoFocus()).called(1);
        verify(() => cameraService.resetAutoExposure()).called(1);
      },
    );
  });
}
