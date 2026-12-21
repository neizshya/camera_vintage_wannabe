import 'package:gal/gal.dart';
import 'package:photo_manager/photo_manager.dart';

/// Handles saving rendered vintage photos & videos to iOS Photos, loading recent
/// gallery items (photos + videos) for swipeable preview, and opening Photos.
class GalleryService {
  const GalleryService();

  Future<void> _ensureWritePermission() async {
    final hasPermission = await Gal.hasPermission(toAlbum: false);
    if (!hasPermission) {
      final granted = await Gal.requestPermission(toAlbum: false);
      if (!granted) {
        throw Exception(
          'Izin Galeri Photos ditolak. Aktifkan izin Photos di Pengaturan iOS.',
        );
      }
    }
  }

  Future<void> saveImage(String filePath) async {
    await _ensureWritePermission();
    await Gal.putImage(filePath);
  }

  Future<void> saveVideo(String filePath) async {
    await _ensureWritePermission();
    await Gal.putVideo(filePath);
  }

  /// Loads recent photos and videos from iOS Photos (newest first).
  Future<List<AssetEntity>> loadRecentPhotos({int count = 60}) async {
    final permission = await PhotoManager.requestPermissionExtend();
    if (!permission.hasAccess) {
      return const <AssetEntity>[];
    }

    final albums = await PhotoManager.getAssetPathList(
      type: RequestType.common,
      onlyAll: true,
    );
    if (albums.isEmpty) {
      return const <AssetEntity>[];
    }

    return albums.first.getAssetListRange(start: 0, end: count);
  }

  /// Deletes a photo or video asset from iOS Photos (moves to Recently Deleted
  /// after iOS native confirmation). Returns true if actually deleted.
  Future<bool> deleteAsset(String assetId) async {
    final deletedIds = await deleteAssets(<String>[assetId]);
    return deletedIds.contains(assetId);
  }

  /// Batch-deletes multiple photos/videos from iOS Photos in a single PhotoKit
  /// request so iOS only prompts for confirmation ONCE for the entire batch.
  Future<List<String>> deleteAssets(List<String> assetIds) async {
    if (assetIds.isEmpty) return const <String>[];
    final permission = await PhotoManager.requestPermissionExtend();
    if (!permission.hasAccess) {
      return const <String>[];
    }
    return PhotoManager.editor.deleteWithIds(assetIds);
  }

  Future<void> openGallery() async {
    await Gal.open();
  }
}
