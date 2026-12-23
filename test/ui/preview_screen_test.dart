import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:vintage_camera/models/captured_photo.dart';
import 'package:vintage_camera/ui/screens/preview_screen.dart';

class _MockAssetEntity extends Mock implements AssetEntity {}

void main() {
  setUpAll(() {
    registerFallbackValue(const ThumbnailSize.square(160));
  });

  AssetEntity createMockAsset({
    required String id,
    required AssetType type,
  }) {
    final asset = _MockAssetEntity();
    when(() => asset.id).thenReturn(id);
    when(() => asset.type).thenReturn(type);
    when(() => asset.width).thenReturn(1920);
    when(() => asset.height).thenReturn(1080);
    when(() => asset.duration).thenReturn(type == AssetType.video ? 8 : 0);
    when(() => asset.createDateTime).thenReturn(DateTime(2026, 12, 18, 18, 40));
    when(() => asset.file).thenAnswer((_) async => null);
    when(
      () => asset.thumbnailDataWithSize(
        any(),
        quality: any(named: 'quality'),
      ),
    ).thenAnswer((_) async => null);
    return asset;
  }

  testWidgets('deletes photo and video assets cleanly from PreviewScreen', (
    tester,
  ) async {
    final photoAsset = createMockAsset(id: 'photo_1', type: AssetType.image);
    final videoAsset = createMockAsset(id: 'video_2', type: AssetType.video);
    final deletedIds = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: PreviewScreen(
          galleryAssets: [photoAsset, videoAsset],
          onOpenGallery: () {},
          onDeleteAsset: (id) async {
            deletedIds.add(id);
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Starts on photo 1 / 2.
    expect(find.text('ROLL 1 / 2'), findsOneWidget);

    // Delete photo -> advances cleanly to video 1 / 1.
    await tester.tap(find.byKey(const ValueKey('preview_delete_button')));
    await tester.pumpAndSettle();

    expect(deletedIds, ['photo_1']);
    expect(find.text('VIDEO 1 / 1'), findsOneWidget);

    // Delete video -> shows empty gallery message & hides delete button.
    await tester.tap(find.byKey(const ValueKey('preview_delete_button')));
    await tester.pumpAndSettle();

    expect(deletedIds, ['photo_1', 'video_2']);
    expect(find.byKey(const ValueKey('preview_delete_button')), findsNothing);
    expect(
      find.text('Belum ada foto atau video di Galeri Photos.'),
      findsOneWidget,
    );
  });

  testWidgets('batch-deletes multiple selected assets in a single call', (
    tester,
  ) async {
    final photo1 = createMockAsset(id: 'photo_1', type: AssetType.image);
    final video2 = createMockAsset(id: 'video_2', type: AssetType.video);
    final photo3 = createMockAsset(id: 'photo_3', type: AssetType.image);
    final batchCalls = <List<String>>[];

    await tester.pumpWidget(
      MaterialApp(
        home: PreviewScreen(
          galleryAssets: [photo1, video2, photo3],
          onOpenGallery: () {},
          onDeleteAssets: (ids) async {
            batchCalls.add(List<String>.from(ids));
            return ids;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ROLL 1 / 3'), findsOneWidget);

    // Enter multi-select mode.
    await tester.tap(find.byKey(const ValueKey('preview_select_toggle_button')));
    await tester.pumpAndSettle();
    expect(find.text('0 DIPILIH'), findsOneWidget);

    // Select 2 items in grid.
    await tester.tap(find.byKey(const ValueKey('preview_grid_item_photo_1')));
    await tester.tap(find.byKey(const ValueKey('preview_grid_item_video_2')));
    await tester.pumpAndSettle();
    expect(find.text('2 DIPILIH'), findsOneWidget);

    // Tap batch delete -> invokes onDeleteAssets ONCE with both IDs.
    await tester.tap(find.byKey(const ValueKey('preview_batch_delete_button')));
    await tester.pumpAndSettle();

    expect(batchCalls.length, 1);
    expect(batchCalls.first, containsAll(<String>['photo_1', 'video_2']));
    expect(find.text('ROLL 1 / 1'), findsOneWidget);
  });

  testWidgets('pins freshly captured photo at index 0 ahead of older gallery items', (
    tester,
  ) async {
    final olderAsset = createMockAsset(id: 'older_1', type: AssetType.image);
    final tempDir = Directory.systemTemp.createTempSync('preview_test_');
    final tempFile = File('${tempDir.path}/fresh.jpg')
      ..writeAsBytesSync(<int>[0xFF, 0xD8, 0xFF, 0xD9]);
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    final freshPhoto = CapturedPhoto(
      filePath: tempFile.path,
      cameraName: 'Canon EOS 300',
      lensName: 'EF 28-90mm',
      filmName: 'EOS 300 Gold',
      capturedAt: DateTime(2026, 12, 23, 11, 20),
      savedToGallery: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PreviewScreen(
          galleryAssets: [olderAsset],
          latestCapturedPhoto: freshPhoto,
          onOpenGallery: () {},
        ),
      ),
    );
    await tester.pump();

    // Fresh photo pinned as slide 1 / 2 ahead of older gallery item.
    expect(find.text('ROLL 1 / 2'), findsOneWidget);
    expect(find.textContaining('Canon EOS 300'), findsOneWidget);
  });
}
