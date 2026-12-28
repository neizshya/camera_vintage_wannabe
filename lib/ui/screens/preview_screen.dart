import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:video_player/video_player.dart';

import '../../models/captured_photo.dart';
import '../theme/camera_theme.dart';

/// Full-screen swipeable media preview (photos & videos) connected directly
/// to the iOS Photos library with slide browsing, video playback, and deletion.
class PreviewScreen extends StatefulWidget {
  const PreviewScreen({
    super.key,
    required this.galleryAssets,
    required this.onOpenGallery,
    this.onDeleteAsset,
    this.onDeleteAssets,
    this.onClearLastCaptured,
    this.latestCapturedPhoto,
    this.initialIndex = 0,
  });

  final List<AssetEntity> galleryAssets;
  final CapturedPhoto? latestCapturedPhoto;
  final VoidCallback onOpenGallery;
  final Future<bool> Function(String assetId)? onDeleteAsset;
  final Future<List<String>> Function(List<String> assetIds)? onDeleteAssets;
  final VoidCallback? onClearLastCaptured;
  final int initialIndex;

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  late final PageController _pageController;
  late final ScrollController _stripController;
  late List<AssetEntity> _assets;
  CapturedPhoto? _fallbackMedia;
  bool _fallbackFileExists = false;
  late int _currentIndex;
  bool _isDeleting = false;
  bool _isSelectionMode = false;
  final Set<String> _selectedIds = <String>{};

  final Map<String, Future<File?>> _originFileCache = {};
  final Map<String, Future<Uint8List?>> _fullResCache = {};
  final Map<String, Future<Uint8List?>> _thumbCache = {};

  bool get _usingGalleryAssets => _assets.isNotEmpty;

  /// True when a just-captured photo/video exists on disk and is newer than
  /// the first item returned by the system gallery (e.g. MediaStore index lag
  /// or Add-Only permissions), so it stays pinned as slide 1 / N.
  bool get _prependFallback {
    final fb = _fallbackMedia;
    if (fb == null || !_fallbackFileExists) return false;
    if (_assets.isEmpty) return true;
    return fb.capturedAt.isAfter(
      _assets.first.createDateTime.add(const Duration(seconds: 3)),
    );
  }

  bool get _firstAssetMatchesFallback {
    final fb = _fallbackMedia;
    if (fb == null || _assets.isEmpty) return false;
    final first = _assets.first;
    final sameType = first.type == (fb.isVideo ? AssetType.video : AssetType.image);
    if (!sameType) return false;
    return first.createDateTime.difference(fb.capturedAt).abs().inSeconds <= 10;
  }

  int get _itemCount => (_prependFallback ? 1 : 0) + _assets.length;

  AssetEntity? _assetForPage(int pageIndex) {
    if (_prependFallback) {
      if (pageIndex == 0) return null;
      final assetIdx = pageIndex - 1;
      return assetIdx >= 0 && assetIdx < _assets.length
          ? _assets[assetIdx]
          : null;
    }
    return pageIndex >= 0 && pageIndex < _assets.length
        ? _assets[pageIndex]
        : null;
  }

  @override
  void initState() {
    super.initState();
    _assets = List<AssetEntity>.from(widget.galleryAssets);
    _fallbackMedia = widget.latestCapturedPhoto;
    _fallbackFileExists = _fallbackMedia != null &&
        File(_fallbackMedia!.filePath).existsSync();
    _currentIndex = widget.initialIndex.clamp(
      0,
      _itemCount > 0 ? _itemCount - 1 : 0,
    );
    _pageController = PageController(initialPage: _currentIndex);
    _stripController = ScrollController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _stripController.dispose();
    super.dispose();
  }

  Future<File?> _loadOriginFile(AssetEntity asset) {
    return _originFileCache.putIfAbsent(asset.id, () => asset.file);
  }

  Future<Uint8List?> _loadFullImage(AssetEntity asset) {
    return _fullResCache.putIfAbsent(
      asset.id,
      () => asset.thumbnailDataWithSize(
        const ThumbnailSize(2880, 2880),
        quality: 98,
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

  void _scrollStripToIndex(int index) {
    if (!_stripController.hasClients) return;
    const itemExtent = 56.0;
    final viewport = _stripController.position.viewportDimension;
    final target = (index * itemExtent - viewport / 2 + itemExtent / 2).clamp(
      0.0,
      _stripController.position.maxScrollExtent,
    );
    _stripController.animateTo(
      target,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
    );
  }

  void _jumpToPage(int index) {
    setState(() => _currentIndex = index);
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
    _scrollStripToIndex(index);
  }

  void _enterSelectionMode({String? initialAssetId}) {
    HapticFeedback.selectionClick();
    setState(() {
      _isSelectionMode = true;
      _selectedIds.clear();
      if (initialAssetId != null) {
        _selectedIds.add(initialAssetId);
      }
    });
  }

  void _exitSelectionMode() {
    setState(() {
      _isSelectionMode = false;
      _selectedIds.clear();
    });
  }

  void _toggleAssetSelection(String assetId) {
    HapticFeedback.selectionClick();
    setState(() {
      if (!_selectedIds.add(assetId)) {
        _selectedIds.remove(assetId);
      }
    });
  }

  void _toggleSelectAll() {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedIds.length == _assets.length) {
        _selectedIds.clear();
      } else {
        _selectedIds
          ..clear()
          ..addAll(_assets.map((a) => a.id));
      }
    });
  }

  Future<void> _handleBatchDeleteSelected() async {
    if (_isDeleting || _selectedIds.isEmpty) return;
    HapticFeedback.mediumImpact();

    final idsToDelete = _selectedIds.toList(growable: false);
    setState(() => _isDeleting = true);
    try {
      List<String> deletedIds;
      if (widget.onDeleteAssets != null) {
        deletedIds = await widget.onDeleteAssets!(idsToDelete);
      } else if (widget.onDeleteAsset != null) {
        deletedIds = <String>[];
        for (final id in idsToDelete) {
          if (await widget.onDeleteAsset!(id)) {
            deletedIds.add(id);
          }
        }
      } else {
        return;
      }

      if (!mounted) return;
      if (deletedIds.isNotEmpty) {
        final deletedSet = deletedIds.toSet();
        for (final id in deletedIds) {
          _originFileCache.remove(id);
          _fullResCache.remove(id);
          _thumbCache.remove(id);
        }
        final hadPinnedFallback = _prependFallback;
        final firstAssetDeleted =
            _assets.isNotEmpty && deletedSet.contains(_assets.first.id);
        final firstAssetMatchedFallback = _firstAssetMatchesFallback;
        var clearedFallback = false;
        setState(() {
          _assets.removeWhere((a) => deletedSet.contains(a.id));
          if (!hadPinnedFallback &&
              firstAssetDeleted &&
              firstAssetMatchedFallback) {
            _fallbackMedia = null;
            _fallbackFileExists = false;
            clearedFallback = true;
          }
          _selectedIds.removeAll(deletedSet);
          _isSelectionMode = false;
          final nextCount = _itemCount;
          if (nextCount == 0) {
            _currentIndex = 0;
          } else if (_currentIndex >= nextCount) {
            _currentIndex = nextCount - 1;
          }
        });
        if (clearedFallback) {
          widget.onClearLastCaptured?.call();
        }
        if (_itemCount > 0 && _pageController.hasClients) {
          _pageController.jumpToPage(_currentIndex);
          _scrollStripToIndex(_currentIndex);
        }
        _showStatusToast('${deletedIds.length} item dihapus dari Photos');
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
  }

  Future<void> _handleDeleteCurrent() async {
    if (_isDeleting || _itemCount == 0) return;
    HapticFeedback.mediumImpact();

    final target = _assetForPage(_currentIndex);
    if (target != null) {
      final isVideo = target.type == AssetType.video;
      final deleteFn = widget.onDeleteAsset;
      if (deleteFn == null) return;

      setState(() => _isDeleting = true);
      try {
        // On iOS/Android, PhotoManager.editor.deleteWithIds removes from gallery.
        final deleted = await deleteFn(target.id);
        if (!mounted) return;
        if (deleted) {
          _originFileCache.remove(target.id);
          _fullResCache.remove(target.id);
          _thumbCache.remove(target.id);
          final assetIdx = _prependFallback ? _currentIndex - 1 : _currentIndex;
          final shouldClearFallback = !_prependFallback &&
              _currentIndex == 0 &&
              _firstAssetMatchesFallback;
          setState(() {
            if (assetIdx >= 0 && assetIdx < _assets.length) {
              _assets.removeAt(assetIdx);
            }
            if (shouldClearFallback) {
              _fallbackMedia = null;
              _fallbackFileExists = false;
            }
            final nextCount = _itemCount;
            if (nextCount == 0) {
              _currentIndex = 0;
            } else if (_currentIndex >= nextCount) {
              _currentIndex = nextCount - 1;
            }
          });
          if (shouldClearFallback) {
            widget.onClearLastCaptured?.call();
          }
          if (_itemCount > 0 && _pageController.hasClients) {
            _pageController.jumpToPage(_currentIndex);
            _scrollStripToIndex(_currentIndex);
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
    setState(() {
      _fallbackMedia = null;
      _fallbackFileExists = false;
    });
    widget.onClearLastCaptured?.call();
    _showStatusToast(localMedia.isVideo ? 'Video dihapus' : 'Foto dihapus');
  }

  void _showStatusToast(String message, {bool isError = false}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError
            ? const Color(0xFF3A1D1D)
            : const Color(0xFF1B1A17),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: isError ? const Color(0xFFFF453A) : const Color(0xFFE09F3E),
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
    final currentAsset = _assetForPage(_currentIndex);
    final isCurrentVideo = currentAsset != null
        ? currentAsset.type == AssetType.video
        : (_fallbackMedia?.isVideo ?? false);
    final showGearBadge = _currentIndex == 0 &&
        _fallbackMedia != null &&
        (_prependFallback || _firstAssetMatchesFallback);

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
              _isSelectionMode
                  ? '${_selectedIds.length} DIPILIH'
                  : (_itemCount > 0
                        ? '${isCurrentVideo ? 'VIDEO' : 'ROLL'} ${_currentIndex + 1} / $_itemCount'
                        : 'PREVIEW'),
              style: const TextStyle(
                fontFamily: 'Courier',
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0,
              ),
            ),
            if (_isSelectionMode)
              const Text(
                'Hapus sekaligus (1× konfirmasi)',
                style: TextStyle(
                  fontFamily: 'Courier',
                  fontSize: 10,
                  color: Color(0xFF9C968B),
                ),
              )
            else if (currentAsset != null)
              Text(
                '${_formatDateTime(currentAsset.createDateTime)} • ${currentAsset.width}×${currentAsset.height}',
                style: const TextStyle(
                  fontFamily: 'Courier',
                  fontSize: 10.5,
                  color: Color(0xFF9C968B),
                ),
              )
            else if (_fallbackMedia != null)
              Text(
                _formatDateTime(_fallbackMedia!.capturedAt),
                style: const TextStyle(
                  fontFamily: 'Courier',
                  fontSize: 10.5,
                  color: Color(0xFF9C968B),
                ),
              ),
          ],
        ),
        actions: _isSelectionMode
            ? [
                TextButton(
                  key: const ValueKey('preview_select_all_button'),
                  onPressed: _isDeleting ? null : _toggleSelectAll,
                  child: Text(
                    _selectedIds.length == _assets.length ? 'Reset' : 'Semua',
                    style: const TextStyle(
                      color: Color(0xFFE09F3E),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  key: const ValueKey('preview_select_cancel_button'),
                  onPressed: _isDeleting ? null : _exitSelectionMode,
                  child: const Text(
                    'Batal',
                    style: TextStyle(
                      color: Color(0xFFB5B0A6),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
              ]
            : [
                if (_usingGalleryAssets && _assets.length > 1)
                  TextButton(
                    key: const ValueKey('preview_select_toggle_button'),
                    onPressed: _isDeleting ? null : () => _enterSelectionMode(),
                    child: const Text(
                      'Pilih',
                      style: TextStyle(
                        color: Color(0xFFE09F3E),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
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
            : _isSelectionMode
            ? _buildBatchSelectionBody()
            : Column(
                children: [
                  Expanded(
                    child: PageView.builder(
                      controller: _pageController,
                      itemCount: _itemCount,
                      onPageChanged: (index) {
                        setState(() => _currentIndex = index);
                        _scrollStripToIndex(index);
                      },
                      itemBuilder: (context, index) {
                        final asset = _assetForPage(index);
                        if (asset != null) {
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
                  if (_itemCount > 1) _buildFilmstripScrubber(),
                ],
              ),
      ),
    );
  }

  Widget _buildBatchSelectionBody() {
    final selectedCount = _selectedIds.length;
    return Column(
      children: [
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(10),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 6,
              mainAxisSpacing: 6,
            ),
            itemCount: _assets.length,
            itemBuilder: (context, index) {
              final asset = _assets[index];
              final isSelected = _selectedIds.contains(asset.id);
              final isVideo = asset.type == AssetType.video;

              return Semantics(
                button: true,
                selected: isSelected,
                label: isVideo ? 'Pilih video ${index + 1}' : 'Pilih foto ${index + 1}',
                child: GestureDetector(
                  key: ValueKey('preview_grid_item_${asset.id}'),
                  onTap: () => _toggleAssetSelection(asset.id),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  decoration: BoxDecoration(
                    color: const Color(0xFF21201D),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isSelected
                          ? const Color(0xFFFF5A4E)
                          : const Color(0xFF2E2C28),
                      width: isSelected ? 2.2 : 1,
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
                      if (isSelected)
                        ColoredBox(color: Colors.black.withValues(alpha: 0.28)),
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Icon(
                          isSelected
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          size: 22,
                          color: isSelected
                              ? const Color(0xFFFF5A4E)
                              : Colors.white.withValues(alpha: 0.8),
                        ),
                      ),
                      if (isVideo)
                        Positioned(
                          right: 5,
                          bottom: 5,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(
                              _formatDuration(asset.duration),
                              style: const TextStyle(
                                fontFamily: 'Courier',
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              );
            },
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          decoration: const BoxDecoration(
            color: Color(0xFF181715),
            border: Border(top: BorderSide(color: Color(0xFF2D2B27))),
          ),
          child: SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              key: const ValueKey('preview_batch_delete_button'),
              onPressed: (selectedCount > 0 && !_isDeleting)
                  ? _handleBatchDeleteSelected
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: CameraThemeTokens.recordRed,
                disabledBackgroundColor: const Color(0xFF2C2926),
                foregroundColor: Colors.white,
                disabledForegroundColor: CameraThemeTokens.textMuted,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: _isDeleting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.delete_outline, size: 19),
              label: Text(
                selectedCount > 0
                    ? 'HAPUS $selectedCount ITEM'
                    : 'PILIH FOTO / VIDEO UNTUK DIHAPUS',
                style: const TextStyle(
                  fontFamily: 'Courier',
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildImageAssetPage(AssetEntity asset) {
    return FutureBuilder<File?>(
      key: ValueKey('image_asset_${asset.id}'),
      future: _loadOriginFile(asset),
      builder: (context, fileSnap) {
        final file = fileSnap.data;
        if (file != null && file.existsSync()) {
          return Padding(
            padding: const EdgeInsets.all(12),
            child: InteractiveViewer(
              minScale: 1.0,
              maxScale: 4.0,
              child: Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.file(
                    file,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.high,
                    gaplessPlayback: true,
                  ),
                ),
              ),
            ),
          );
        }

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
                      filterQuality: FilterQuality.high,
                      gaplessPlayback: true,
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildLocalImagePage(CapturedPhoto photo) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: InteractiveViewer(
        minScale: 1.0,
        maxScale: 4.0,
        child: Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: _fallbackFileExists
                ? Image.file(
                    File(photo.filePath),
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.high,
                  )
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
        border: Border(top: BorderSide(color: Color(0xFF2B2824))),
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
        border: Border(top: BorderSide(color: Color(0xFF2B2824))),
      ),
      child: ListView.separated(
        controller: _stripController,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        scrollDirection: Axis.horizontal,
        itemCount: _itemCount,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final asset = _assetForPage(index);
          final isActive = index == _currentIndex;
          final isVideo = asset != null
              ? asset.type == AssetType.video
              : (_fallbackMedia?.isVideo ?? false);

          return GestureDetector(
            onTap: () => _jumpToPage(index),
            onLongPress: asset != null
                ? () => _enterSelectionMode(initialAssetId: asset.id)
                : null,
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
                  if (asset != null)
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
                    )
                  else if (_fallbackMedia != null && !_fallbackMedia!.isVideo)
                    Image.file(
                      File(_fallbackMedia!.filePath),
                      fit: BoxFit.cover,
                    )
                  else
                    const ColoredBox(
                      color: Color(0xFF21201D),
                      child: Icon(
                        Icons.videocam_outlined,
                        color: Colors.white54,
                        size: 20,
                      ),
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
                          asset != null ? _formatDuration(asset.duration) : 'VID',
                          style: const TextStyle(
                            fontFamily: 'Courier',
                            color: Colors.white,
                            fontSize: 9.5,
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
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.file(File(widget.filePath))
      ..setLooping(true)
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() => _initialized = true);
        _controller.play();
      }).catchError((Object error) {
        if (!mounted) return;
        setState(() {
          _errorMessage = 'Video tidak dapat diputar. Coba buka langsung di Photos.';
        });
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
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.videocam_off_outlined,
                color: CameraThemeTokens.textMuted,
                size: 48,
              ),
              const SizedBox(height: 10),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: CameraThemeTokens.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (!_initialized) {
      return const Center(
        child: CircularProgressIndicator(
          color: CameraThemeTokens.accent,
          strokeWidth: 2,
        ),
      );
    }

    final rawRatio = _controller.value.aspectRatio;
    final safeRatio = (rawRatio.isFinite && rawRatio > 0.05)
        ? rawRatio
        : (9 / 16);

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Center(
        child: GestureDetector(
          onTap: _togglePlayPause,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: AspectRatio(
              aspectRatio: safeRatio,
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
                    right: 4,
                    bottom: 10,
                    child: Semantics(
                      button: true,
                      toggled: _muted,
                      label: _muted ? 'Nyalakan suara video' : 'Bisukan suara video',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _toggleMute,
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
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
