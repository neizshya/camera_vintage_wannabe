import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:photo_manager/photo_manager.dart';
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
}
