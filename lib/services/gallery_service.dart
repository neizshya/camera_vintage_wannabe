import 'dart:io';

import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:photo_manager/photo_manager.dart';

/// Handles saving rendered vintage photos & videos to iOS Photos / Android MediaStore,
/// loading recent gallery items (photos + videos) for swipeable preview, and opening Photos.
class GalleryService {
  const GalleryService();

  static const MethodChannel _nativeChannel = MethodChannel(
    'com.neizshya.vintagecamera/metadata',
  );

  Future<void> _ensureWritePermission() async {
    final hasPermission = await Gal.hasPermission(toAlbum: false);
    if (!hasPermission) {
      final granted = await Gal.requestPermission(toAlbum: false);
      if (!granted) {
        throw Exception(
          'Izin Galeri ditolak. Aktifkan izin Photos/Media di Pengaturan perangkat.',
        );
      }
    }
  }

  Future<void> saveImage(String filePath) async {
    if (Platform.isAndroid) {
      await _saveAndroidMedia(filePath, isVideo: false);
      return;
    }
    await _ensureWritePermission();
    await Gal.putImage(filePath);
  }

  Future<void> saveVideo(String filePath) async {
    if (Platform.isAndroid) {
      await _saveAndroidMedia(filePath, isVideo: true);
      return;
    }
    await _ensureWritePermission();
    await Gal.putVideo(filePath);
  }

  Future<void> _saveAndroidMedia(
    String filePath, {
    required bool isVideo,
  }) async {
    try {
      await _nativeChannel.invokeMethod<bool>(
        'saveMediaToGallery',
        <String, Object>{
          'filePath': filePath,
          'isVideo': isVideo,
        },
      );
    } on MissingPluginException {
      await _ensureWritePermission();
      if (isVideo) {
        await Gal.putVideo(filePath);
      } else {
        await Gal.putImage(filePath);
      }
    }
  }

  /// Loads recent photos and videos from iOS Photos / Android MediaStore (newest first).
  Future<List<AssetEntity>> loadRecentPhotos({int count = 60}) async {
    final permission = await PhotoManager.requestPermissionExtend();
    if (!permission.hasAccess) {
      return const <AssetEntity>[];
    }

    final albums = await PhotoManager.getAssetPathList(
      type: RequestType.common,
      onlyAll: true,
      filterOption: FilterOptionGroup(
        orders: const [
          OrderOption(type: OrderOptionType.createDate, asc: false),
          OrderOption(type: OrderOptionType.updateDate, asc: false),
        ],
      ),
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
