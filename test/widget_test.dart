import 'package:camera/camera.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:vintage_camera/main.dart';
import 'package:vintage_camera/services/camera_service.dart';
import 'package:vintage_camera/services/gallery_service.dart';
import 'package:vintage_camera/services/image_processor.dart';
import 'package:vintage_camera/services/metadata_service.dart';

class _MockCameraService extends Mock implements CameraService {}

class _MockImageProcessor extends Mock implements ImageProcessor {}

class _MockGalleryService extends Mock implements GalleryService {}

class _MockMetadataService extends Mock implements MetadataService {}

void main() {
  late _MockCameraService cameraService;
  late _MockImageProcessor imageProcessor;
  late _MockGalleryService galleryService;
  late _MockMetadataService metadataService;

  setUpAll(() {
    registerFallbackValue(FlashMode.off);
    registerFallbackValue(ResolutionPreset.max);
  });

  setUp(() {
    cameraService = _MockCameraService();
    imageProcessor = _MockImageProcessor();
    galleryService = _MockGalleryService();
    metadataService = _MockMetadataService();

    when(() => cameraService.controller).thenReturn(null);
    when(() => cameraService.isInitialized).thenReturn(false);
    when(() => cameraService.minZoomLevel).thenReturn(1.0);
    when(() => cameraService.maxZoomLevel).thenReturn(8.0);
    when(() => cameraService.minExposureOffset).thenReturn(-2.0);
    when(() => cameraService.maxExposureOffset).thenReturn(2.0);
    when(() => cameraService.setExposureOffset(any()))
        .thenAnswer((inv) async => inv.positionalArguments.first as double);
    when(() => cameraService.setExposureLocked(any())).thenAnswer((_) async {});
    when(() => cameraService.setFocusLocked(any())).thenAnswer((_) async {});
    when(() => cameraService.getManualCapabilities())
        .thenAnswer((_) async => const ManualCameraCapabilities(
              supportsManualFocus: true,
              supportsManualExposure: true,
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
    when(() => cameraService.dispose()).thenAnswer((_) async {});
    when(() => metadataService.initializeLocation()).thenAnswer((_) async {});
    when(
      () => galleryService.loadRecentPhotos(count: any(named: 'count')),
    ).thenAnswer((_) async => const []);
    when(
      () => cameraService.initialize(
        direction: any(named: 'direction'),
        initialZoom: any(named: 'initialZoom'),
        initialFlashMode: any(named: 'initialFlashMode'),
        enableAudio: any(named: 'enableAudio'),
        resolutionPreset: any(named: 'resolutionPreset'),
        fps: any(named: 'fps'),
      ),
    ).thenThrow(const CameraUnavailableException('Preview Mode'));
  });

  testWidgets('switching camera dynamically updates available lenses and film selection', (
    tester,
  ) async {
    await tester.pumpWidget(
      VintageCameraApp(
        cameraService: cameraService,
        imageProcessor: imageProcessor,
        galleryService: galleryService,
        metadataService: metadataService,
      ),
    );
    await tester.pumpAndSettle();

    // Default gear is Canon EOS 300 + EF 28-90mm (28mm) + EOS 300 Gold.
    expect(
      find.text('Canon EOS 300 • 28mm • EOS 300 Gold'),
      findsOneWidget,
    );
    // Dial tabs show active body, lens, and film names instead of item counts.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('gear_tab_camera')),
        matching: find.text('Canon EOS 300'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('gear_tab_lens')),
        matching: find.text('EF 28-90mm (28mm)'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('gear_tab_film')),
        matching: find.text('EOS 300 Gold'),
      ),
      findsOneWidget,
    );

    // Switch camera to Contax G2.
    await tester.tap(find.byKey(const ValueKey('camera_card_contax_g2')));
    await tester.pumpAndSettle();

    // Lens resets to Contax G2's default (45mm Planar) & film auto-loads G2 Zeiss T*.
    expect(
      find.text('Contax G2 • 45mm • G2 Zeiss T*'),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('gear_tab_lens')),
        matching: find.text('45mm Planar'),
      ),
      findsOneWidget,
    );

    // Open Lens tab and verify Contax G2 lenses appear.
    await tester.tap(find.byKey(const ValueKey('gear_tab_lens')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('lens_card_zeiss_45_planar')), findsOneWidget);
    expect(find.text('28mm Biogon'), findsOneWidget);
    expect(find.text('EF 28-90mm (28mm)'), findsNothing);

    // Switch back to Camera tab and scroll to fixed-lens Olympus µ-II.
    await tester.tap(find.byKey(const ValueKey('gear_tab_camera')));
    await tester.pumpAndSettle();
    final olympusCard = find.byKey(const ValueKey('camera_card_olympus_mju_2'));
    await tester.scrollUntilVisible(
      olympusCard,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(olympusCard);
    await tester.pumpAndSettle();
    await tester.tap(olympusCard);
    await tester.pumpAndSettle();

    expect(find.text('FIXED'), findsWidgets);

    // Switch to Film tab and pick Superia X-TRA 400.
    await tester.tap(find.byKey(const ValueKey('gear_tab_film')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('film_card_fuji_superia_400')));
    await tester.pumpAndSettle();

    expect(
      find.text('Olympus µ-II • 35mm • Superia X-TRA 400'),
      findsOneWidget,
    );

    // Switch to VIDEO mode and verify camcorders, 1080p/4K, and 24/30/60 FPS controls appear.
    await tester.tap(find.byKey(const ValueKey('mode_video_button')));
    await tester.pumpAndSettle();

    expect(
      find.text('Handycam Hi8 • 36mm • Hi8 Tape 90s'),
      findsOneWidget,
    );
    expect(find.text('1080p 30FPS'), findsOneWidget);

    // Toggle resolution to 4K and FPS to 60.
    await tester.tap(find.byKey(const ValueKey('video_resolution_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video_fps_60')));
    await tester.pumpAndSettle();

    expect(find.text('4K 60FPS'), findsOneWidget);

    // PRO control bar stays hidden in Auto mode, opens on PRO toggle, and locks AE/AF cleanly.
    expect(find.byKey(const ValueKey('pro_control_bar')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('pro_mode_toggle_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pro_control_bar')), findsOneWidget);

    // Verify EV, ISO, SS, and MF tabs appear in PRO control bar.
    expect(find.byKey(const ValueKey('pro_tab_ev')), findsOneWidget);
    expect(find.byKey(const ValueKey('pro_tab_iso')), findsOneWidget);
    expect(find.byKey(const ValueKey('pro_tab_shutter')), findsOneWidget);
    expect(find.byKey(const ValueKey('pro_tab_focus')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pro_tab_focus')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pro_focus_slider')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pro_tab_iso')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pro_iso_slider')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pro_tab_shutter')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pro_shutter_slider')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pro_ae_lock_button')));
    await tester.tap(find.byKey(const ValueKey('pro_af_lock_button')));
    await tester.pumpAndSettle();
    expect(find.text('AE/AF LOCK'), findsOneWidget);

    // Toggling PRO off cleanly hides the bar and clears lock badges.
    await tester.tap(find.byKey(const ValueKey('pro_mode_toggle_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pro_control_bar')), findsNothing);
    expect(find.text('AE/AF LOCK'), findsNothing);
  });

  testWidgets('INFO guide sheet recommends setups and applies Contax G2 21mm for wide landscapes', (
    tester,
  ) async {
    await tester.pumpWidget(
      VintageCameraApp(
        cameraService: cameraService,
        imageProcessor: imageProcessor,
        galleryService: galleryService,
        metadataService: metadataService,
      ),
    );
    await tester.pumpAndSettle();

    // Open INFO guide sheet.
    await tester.tap(find.byKey(const ValueKey('camera_guide_button')));
    await tester.pumpAndSettle();

    expect(find.text('Panduan Kamera & Lensa'), findsOneWidget);
    expect(find.text('Pemandangan Luas & Arsitektur'), findsOneWidget);

    // Apply the wide landscape recommendation (Contax G2 + 21mm Biogon + G2 Zeiss T*).
    await tester.tap(find.text('PAKAI').first);
    await tester.pumpAndSettle();

    expect(find.text('Contax G2 • 21mm • G2 Zeiss T*'), findsOneWidget);

    // Reopen guide sheet and verify Active camera tab shows lens list & bokeh note.
    await tester.tap(find.byKey(const ValueKey('camera_guide_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('guide_tab_active')));
    await tester.pumpAndSettle();

    expect(find.text('LENSA TERSEDIA'), findsOneWidget);
    expect(find.text('21mm Biogon'), findsOneWidget);
  });
}
