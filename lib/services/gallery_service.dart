import 'package:gal/gal.dart';
import 'package:photo_manager/photo_manager.dart';

/// Handles saving rendered vintage photos to iOS Photos, loading recent
/// gallery items for swipeable preview, and opening the native Photos app.
class GalleryService {
  const GalleryService();

  Future<void> saveImage(String filePath) async {
    final hasPermission = await Gal.hasPermission(toAlbum: false);
    if (!hasPermission) {
      final granted = await Gal.requestPermission(toAlbum: false);
      if (!granted) {
        throw Exception(
          'Izin Galeri Photos ditolak. Aktifkan izin Photos di Pengaturan iOS.',
        );
      }
    }
    await Gal.putImage(filePath);
  }

  /// Loads recent photos from iOS Photos (newest first) for swipeable preview.
  Future<List<AssetEntity>> loadRecentPhotos({int count = 60}) async {
    final permission = await PhotoManager.requestPermissionExtend();
    if (!permission.hasAccess) {
      return const <AssetEntity>[];
    }

    final albums = await PhotoManager.getAssetPathList(
      type: RequestType.image,
      onlyAll: true,
    );
    if (albums.isEmpty) {
      return const <AssetEntity>[];
    }

    return albums.first.getAssetListRange(start: 0, end: count);
  }

  Future<void> openGallery() async {
    await Gal.open();
  }
}
