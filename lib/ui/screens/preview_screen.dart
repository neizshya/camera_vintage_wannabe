import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';

import '../../models/captured_photo.dart';

/// Full-screen swipeable photo preview connected directly to the iOS Photos
/// library so users can slide seamlessly to previous gallery photos.
class PreviewScreen extends StatefulWidget {
  const PreviewScreen({
    super.key,
    required this.galleryAssets,
    required this.onOpenGallery,
    this.latestCapturedPhoto,
    this.initialIndex = 0,
  });

  final List<AssetEntity> galleryAssets;
  final CapturedPhoto? latestCapturedPhoto;
  final VoidCallback onOpenGallery;
  final int initialIndex;

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  late final PageController _pageController;
  late final ScrollController _stripController;
  late int _currentIndex;

  final Map<String, Future<Uint8List?>> _fullResCache = {};
  final Map<String, Future<Uint8List?>> _thumbCache = {};

  bool get _usingGalleryAssets => widget.galleryAssets.isNotEmpty;

  int get _itemCount => _usingGalleryAssets
      ? widget.galleryAssets.length
      : (widget.latestCapturedPhoto != null ? 1 : 0);

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, _itemCount > 0 ? _itemCount - 1 : 0);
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

  @override
  Widget build(BuildContext context) {
    final currentAsset =
        _usingGalleryAssets && _currentIndex < widget.galleryAssets.length
            ? widget.galleryAssets[_currentIndex]
            : null;
    final showGearBadge =
        _currentIndex == 0 && widget.latestCapturedPhoto != null;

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
              _itemCount > 0 ? 'ROLL ${_currentIndex + 1} / $_itemCount' : 'PREVIEW',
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
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        child: _itemCount == 0
            ? const Center(
                child: Text(
                  'Belum ada foto di Galeri Photos.',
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
                          return _buildAssetPage(widget.galleryAssets[index]);
                        }
                        return _buildLocalFilePage(widget.latestCapturedPhoto!);
                      },
                    ),
                  ),
                  if (showGearBadge) _buildCapturedGearBanner(),
                  if (_usingGalleryAssets && widget.galleryAssets.length > 1)
                    _buildFilmstripScrubber(),
                ],
              ),
      ),
    );
  }

  Widget _buildAssetPage(AssetEntity asset) {
    return FutureBuilder<Uint8List?>(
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

  Widget _buildLocalFilePage(CapturedPhoto photo) {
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
    final photo = widget.latestCapturedPhoto!;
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
        itemCount: widget.galleryAssets.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final asset = widget.galleryAssets[index];
          final isActive = index == _currentIndex;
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
              child: FutureBuilder<Uint8List?>(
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
}
