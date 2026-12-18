import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:video_player/video_player.dart';

import '../../models/captured_photo.dart';

/// Full-screen swipeable media preview (photos & videos) connected directly
/// to the iOS Photos library with slide browsing, video playback, and deletion.
class PreviewScreen extends StatefulWidget {
  const PreviewScreen({
    super.key,
    required this.galleryAssets,
    required this.onOpenGallery,
    this.onDeleteAsset,
    this.latestCapturedPhoto,
    this.initialIndex = 0,
  });

  final List<AssetEntity> galleryAssets;
  final CapturedPhoto? latestCapturedPhoto;
  final VoidCallback onOpenGallery;
  final Future<bool> Function(String assetId)? onDeleteAsset;
  final int initialIndex;

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  late final PageController _pageController;
  late final ScrollController _stripController;
  late List<AssetEntity> _assets;
  CapturedPhoto? _fallbackMedia;
  late int _currentIndex;
  bool _isDeleting = false;

  final Map<String, Future<Uint8List?>> _fullResCache = {};
  final Map<String, Future<Uint8List?>> _thumbCache = {};

  bool get _usingGalleryAssets => _assets.isNotEmpty;

  int get _itemCount =>
      _usingGalleryAssets ? _assets.length : (_fallbackMedia != null ? 1 : 0);

  @override
  void initState() {
    super.initState();
    _assets = List<AssetEntity>.from(widget.galleryAssets);
    _fallbackMedia = widget.latestCapturedPhoto;
    _currentIndex =
        widget.initialIndex.clamp(0, _itemCount > 0 ? _itemCount - 1 : 0);
    _pageController = PageController(initialPage: _currentIndex);
    _stripController = ScrollController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _stripController.dispose();
    super.dispose();
  }

  Future<Uint8List?> _loadFullImage(AssetEntity asset) {
    return _fullResCache.putIfAbsent(
      asset.id,
      () => asset.thumbnailDataWithSize(
        const ThumbnailSize(2048, 2048),
        quality: 95,
      ),
    );
  }

  Future<Uint8List?> _loadThumb(AssetEntity asset) {
    return _thumbCache.putIfAbsent(
      asset.id,
      () => asset.thumbnailDataWithSize(
        const ThumbnailSize.square(160),
        quality: 80,
      ),
    );
  }

  void _jumpToPage(int index) {
    setState(() => _currentIndex = index);
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _handleDeleteCurrent() async {
    if (_isDeleting || _itemCount == 0) return;
    HapticFeedback.mediumImpact();

    if (_usingGalleryAssets) {
      final target = _assets[_currentIndex];
      final isVideo = target.type == AssetType.video;
      final deleteFn = widget.onDeleteAsset;
      if (deleteFn == null) return;

      setState(() => _isDeleting = true);
      try {
        // On iOS, PhotoManager.editor.deleteWithIds shows Apple's native confirmation sheet.
        final deleted = await deleteFn(target.id);
        if (!mounted) return;
        if (deleted) {
          _fullResCache.remove(target.id);
          _thumbCache.remove(target.id);
          setState(() {
            _assets.removeAt(_currentIndex);
            if (_currentIndex == 0) {
              _fallbackMedia = null;
            }
            if (_assets.isEmpty) {
              _currentIndex = 0;
            } else if (_currentIndex >= _assets.length) {
              _currentIndex = _assets.length - 1;
            }
          });
          if (_assets.isNotEmpty && _pageController.hasClients) {
            _pageController.jumpToPage(_currentIndex);
          }
          _showStatusToast(
            isVideo ? 'Video dihapus dari Photos' : 'Foto dihapus dari Photos',
          );
        }
      } catch (e) {
        if (mounted) {
          _showStatusToast('Gagal menghapus: $e', isError: true);
        }
      } finally {
        if (mounted) {
          setState(() => _isDeleting = false);
        }
      }
      return;
    }

    // Local fallback media deletion (when gallery permission is Add-Only).
    final localMedia = _fallbackMedia;
    if (localMedia == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1D1C1A),
        title: Text(
          localMedia.isVideo ? 'Hapus Video?' : 'Hapus Foto?',
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
        content: const Text(
          'Hapus file preview ini dari penyimpanan sementara?',
          style: TextStyle(color: Color(0xFFB5B0A6), fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'Batal',
              style: TextStyle(color: Color(0xFF9C968B)),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Hapus',
              style: TextStyle(color: Color(0xFFFF453A)),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final file = File(localMedia.filePath);
    if (file.existsSync()) {
      try {
        await file.delete();
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() => _fallbackMedia = null);
    _showStatusToast(localMedia.isVideo ? 'Video dihapus' : 'Foto dihapus');
  }

  void _showStatusToast(String message, {bool isError = false}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            isError ? const Color(0xFF3A1D1D) : const Color(0xFF1B1A17),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color:
                isError ? const Color(0xFFFF453A) : const Color(0xFFE09F3E),
            width: 1,
          ),
        ),
        duration: const Duration(seconds: 2),
        content: Text(
          message,
          style: const TextStyle(
            fontFamily: 'Courier',
            color: Color(0xFFF3EFE6),
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentAsset =
        _usingGalleryAssets && _currentIndex < _assets.length
            ? _assets[_currentIndex]
            : null;
    final showGearBadge = _currentIndex == 0 && _fallbackMedia != null;

    return Scaffold(
      backgroundColor: const Color(0xFF0E0D0C),
      appBar: AppBar(
        backgroundColor: const Color(0xFF181715),
        foregroundColor: const Color(0xFFF3EFE6),
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _itemCount > 0
                  ? '${currentAsset?.type == AssetType.video ? 'VIDEO' : 'ROLL'} ${_currentIndex + 1} / $_itemCount'
                  : 'PREVIEW',
              style: const TextStyle(
                fontFamily: 'Courier',
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0,
              ),
            ),
            if (currentAsset != null)
              Text(
                '${_formatDateTime(currentAsset.createDateTime)} • ${currentAsset.width}×${currentAsset.height}',
                style: const TextStyle(
                  fontFamily: 'Courier',
                  fontSize: 10.5,
                  color: Color(0xFF9C968B),
                ),
              ),
          ],
        ),
        actions: [
          if (_itemCount > 0)
            IconButton(
              key: const ValueKey('preview_delete_button'),
              tooltip: currentAsset?.type == AssetType.video
                  ? 'Hapus Video'
                  : 'Hapus Foto',
              onPressed: _isDeleting ? null : _handleDeleteCurrent,
              icon: _isDeleting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        color: Color(0xFFFF453A),
                        strokeWidth: 1.8,
                      ),
                    )
                  : const Icon(
                      Icons.delete_outline,
                      size: 20,
                      color: Color(0xFFFF5A4E),
                    ),
            ),
          TextButton.icon(
            onPressed: widget.onOpenGallery,
            icon: const Icon(
              Icons.photo_library_outlined,
              size: 16,
              color: Color(0xFFE09F3E),
            ),
            label: const Text(
              'Photos',
              style: TextStyle(
                color: Color(0xFFE09F3E),
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: _itemCount == 0
            ? const Center(
                child: Text(
                  'Belum ada foto atau video di Galeri Photos.',
                  style: TextStyle(color: Colors.white54),
                ),
              )
            : Column(
                children: [
                  Expanded(
                    child: PageView.builder(
                      controller: _pageController,
                      itemCount: _itemCount,
                      onPageChanged: (index) {
                        setState(() => _currentIndex = index);
                      },
                      itemBuilder: (context, index) {
                        if (_usingGalleryAssets) {
                          final asset = _assets[index];
                          if (asset.type == AssetType.video) {
                            return _VideoAssetPlayer(
                              key: ValueKey('video_asset_${asset.id}'),
                              asset: asset,
                            );
                          }
                          return _buildImageAssetPage(asset);
                        }
                        final fallback = _fallbackMedia!;
                        if (fallback.isVideo) {
                          return _VideoFilePlayer(
                            key: ValueKey('video_file_${fallback.filePath}'),
                            filePath: fallback.filePath,
                          );
                        }
                        return _buildLocalImagePage(fallback);
                      },
                    ),
                  ),
                  if (showGearBadge) _buildCapturedGearBanner(),
                  if (_usingGalleryAssets && _assets.length > 1)
                    _buildFilmstripScrubber(),
                ],
              ),
      ),
    );
  }

  Widget _buildImageAssetPage(AssetEntity asset) {
    return FutureBuilder<Uint8List?>(
      key: ValueKey('image_asset_${asset.id}'),
      future: _loadFullImage(asset),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(
              color: Color(0xFFE09F3E),
              strokeWidth: 2,
            ),
          );
        }

        final bytes = snapshot.data;
        if (bytes == null) {
          return const Center(
            child: Icon(
              Icons.broken_image_outlined,
              color: Colors.white38,
              size: 48,
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.all(12),
          child: InteractiveViewer(
            minScale: 1.0,
            maxScale: 4.0,
            child: Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLocalImagePage(CapturedPhoto photo) {
    final file = File(photo.filePath);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: InteractiveViewer(
        minScale: 1.0,
        maxScale: 4.0,
        child: Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: file.existsSync()
                ? Image.file(file, fit: BoxFit.contain)
                : const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white38,
                    size: 48,
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildCapturedGearBanner() {
    final photo = _fallbackMedia!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        color: Color(0xFF171614),
        border: Border(
          top: BorderSide(color: Color(0xFF2B2824)),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle, size: 15, color: Color(0xFF56D48D)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              photo.gearSummary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Courier',
                color: Color(0xFFE09F3E),
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilmstripScrubber() {
    return Container(
      height: 82,
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(
        color: Color(0xFF141311),
        border: Border(
          top: BorderSide(color: Color(0xFF2B2824)),
        ),
      ),
      child: ListView.separated(
        controller: _stripController,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        scrollDirection: Axis.horizontal,
        itemCount: _assets.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final asset = _assets[index];
          final isActive = index == _currentIndex;
          final isVideo = asset.type == AssetType.video;

          return GestureDetector(
            onTap: () => _jumpToPage(index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: isActive ? 58 : 50,
              decoration: BoxDecoration(
                color: const Color(0xFF21201D),
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: isActive
                      ? const Color(0xFFE09F3E)
                      : const Color(0xFF33302B),
                  width: isActive ? 2 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  FutureBuilder<Uint8List?>(
                    future: _loadThumb(asset),
                    builder: (context, snapshot) {
                      final data = snapshot.data;
                      if (data == null) {
                        return const ColoredBox(color: Color(0xFF21201D));
                      }
                      return Image.memory(
                        data,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      );
                    },
                  ),
                  if (isVideo)
                    Positioned(
                      right: 3,
                      bottom: 3,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Text(
                          _formatDuration(asset.duration),
                          style: const TextStyle(
                            fontFamily: 'Courier',
                            color: Colors.white,
                            fontSize: 8,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _formatDateTime(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
  }

  String _formatDuration(int totalSeconds) {
    final m = totalSeconds ~/ 60;
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

class _VideoAssetPlayer extends StatefulWidget {
  const _VideoAssetPlayer({super.key, required this.asset});

  final AssetEntity asset;

  @override
  State<_VideoAssetPlayer> createState() => _VideoAssetPlayerState();
}

class _VideoAssetPlayerState extends State<_VideoAssetPlayer> {
  Future<File?>? _fileFuture;

  @override
  void initState() {
    super.initState();
    _fileFuture = widget.asset.file;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File?>(
      future: _fileFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(
              color: Color(0xFFE09F3E),
              strokeWidth: 2,
            ),
          );
        }
        final file = snapshot.data;
        if (file == null || !file.existsSync()) {
          return const Center(
            child: Icon(
              Icons.videocam_off_outlined,
              color: Colors.white38,
              size: 48,
            ),
          );
        }
        return _VideoFilePlayer(filePath: file.path);
      },
    );
  }
}

class _VideoFilePlayer extends StatefulWidget {
  const _VideoFilePlayer({super.key, required this.filePath});

  final String filePath;

  @override
  State<_VideoFilePlayer> createState() => _VideoFilePlayerState();
}

class _VideoFilePlayerState extends State<_VideoFilePlayer> {
  late final VideoPlayerController _controller;
  bool _initialized = false;
  bool _muted = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.file(File(widget.filePath))
      ..setLooping(true)
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() => _initialized = true);
        _controller.play();
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _togglePlayPause() {
    if (!_initialized) return;
    setState(() {
      if (_controller.value.isPlaying) {
        _controller.pause();
      } else {
        _controller.play();
      }
    });
  }

  void _toggleMute() {
    if (!_initialized) return;
    setState(() {
      _muted = !_muted;
      _controller.setVolume(_muted ? 0.0 : 1.0);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialized) {
      return const Center(
        child: CircularProgressIndicator(
          color: Color(0xFFE09F3E),
          strokeWidth: 2,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Center(
        child: GestureDetector(
          onTap: _togglePlayPause,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: AspectRatio(
              aspectRatio: _controller.value.aspectRatio,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  VideoPlayer(_controller),
                  if (!_controller.value.isPlaying)
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFE09F3E),
                          width: 1.5,
                        ),
                      ),
                      child: const Icon(
                        Icons.play_arrow,
                        color: Colors.white,
                        size: 34,
                      ),
                    ),
                  Positioned(
                    right: 10,
                    bottom: 14,
                    child: GestureDetector(
                      onTap: _toggleMute,
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _muted ? Icons.volume_off : Icons.volume_up,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: VideoProgressIndicator(
                      _controller,
                      allowScrubbing: true,
                      colors: const VideoProgressColors(
                        playedColor: Color(0xFFE09F3E),
                        bufferedColor: Color(0x44FFFFFF),
                        backgroundColor: Color(0x33000000),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
