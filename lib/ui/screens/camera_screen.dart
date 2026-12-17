import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';

import '../../bloc/camera_bloc.dart';
import '../../bloc/camera_event.dart';
import '../../bloc/camera_state.dart';
import '../widgets/gear_selector_bar.dart';
import '../widgets/viewfinder_overlay.dart';
import 'preview_screen.dart';

class CameraScreen extends StatelessWidget {
  const CameraScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF131210),
      body: SafeArea(
        child: BlocConsumer<CameraBloc, CameraState>(
          listenWhen: (previous, current) =>
              (current.status == CameraStatus.saved &&
                  previous.lastCapturedPhoto != current.lastCapturedPhoto) ||
              (current.status == CameraStatus.error &&
                  current.errorMessage != null &&
                  current.errorMessage != previous.errorMessage),
          listener: (context, state) {
            final messenger = ScaffoldMessenger.of(context);
            messenger.hideCurrentSnackBar();

            if (state.status == CameraStatus.saved &&
                state.lastCapturedPhoto != null) {
              HapticFeedback.mediumImpact();
              messenger.showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: const Color(0xFF1B1A17),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: const BorderSide(color: Color(0xFFE09F3E), width: 1),
                  ),
                  duration: const Duration(seconds: 3),
                  content: Text(
                    'EXP ${state.shotCount.toString().padLeft(2, '0')} • ${state.selectedFilm.name} tersimpan',
                    style: const TextStyle(
                      fontFamily: 'Courier',
                      color: Color(0xFFF3EFE6),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  action: SnackBarAction(
                    label: 'PREVIEW',
                    textColor: const Color(0xFFE09F3E),
                    onPressed: () => _openPreview(context, state),
                  ),
                ),
              );
            } else if (state.status == CameraStatus.error &&
                state.errorMessage != null) {
              messenger.showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: const Color(0xFF3A1D1D),
                  content: Text(
                    state.errorMessage!,
                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                  ),
                ),
              );
            }
          },
          builder: (context, state) {
            final bloc = context.read<CameraBloc>();

            return Column(
              children: [
                _buildRetroTopPlate(context, state),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      color: Color(0xFF11100F),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: ViewfinderOverlay(
                      controller: bloc.cameraController,
                      status: state.status,
                      filter: state.activeFilter,
                      statusMessage: state.errorMessage,
                      onFocusTap: bloc.focusAt,
                    ),
                  ),
                ),
                _buildRetroBottomDeck(context, state),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Classic 90s camera metal top-plate with monochrome backlit LCD + switches.
  Widget _buildRetroTopPlate(BuildContext context, CameraState state) {
    final bloc = context.read<CameraBloc>();
    final expCount = (state.shotCount + 1).toString().padLeft(2, '0');

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF262420), Color(0xFF1A1916)],
        ),
        border: Border(
          bottom: BorderSide(color: Color(0xFF34312C), width: 1),
        ),
      ),
      child: Row(
        children: [
          // Backlit retro monochrome camera LCD readout
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFF181F19),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: const Color(0xFF3B3933),
                  width: 1.2,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${state.selectedCamera.name} • ${state.selectedLens.focalLength} • ${state.selectedFilm.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFB5E48C),
                      fontFamily: 'Courier',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Text(
                        'EXP $expCount',
                        style: const TextStyle(
                          color: Color(0xFF84B86A),
                          fontFamily: 'Courier',
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'ISO ${state.selectedFilm.iso}',
                        style: const TextStyle(
                          color: Color(0xFF84B86A),
                          fontFamily: 'Courier',
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'HD',
                        style: TextStyle(
                          color: const Color(0xFFE09F3E).withValues(alpha: 0.9),
                          fontFamily: 'Courier',
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (state.isDateStampEnabled) ...[
                        const SizedBox(width: 8),
                        const Text(
                          'DATE ON',
                          style: TextStyle(
                            color: Color(0xFFFF8833),
                            fontFamily: 'Courier',
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          _MetallicSwitchButton(
            tooltip: 'Quartz Date Stamp',
            isActive: state.isDateStampEnabled,
            onPressed: () {
              HapticFeedback.selectionClick();
              bloc.add(const DateStampToggled());
            },
            child: Text(
              "'99",
              style: TextStyle(
                fontFamily: 'Courier',
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: state.isDateStampEnabled
                    ? const Color(0xFFFF8833)
                    : const Color(0xFF9E988E),
              ),
            ),
          ),
          const SizedBox(width: 6),
          _MetallicSwitchButton(
            tooltip: 'Flash Mode',
            isActive: state.flashMode != FlashMode.off,
            onPressed: () {
              HapticFeedback.selectionClick();
              bloc.add(const FlashToggled());
            },
            child: Icon(
              switch (state.flashMode) {
                FlashMode.auto => Icons.flash_auto,
                FlashMode.always => Icons.flash_on,
                _ => Icons.flash_off,
              },
              size: 17,
              color: state.flashMode != FlashMode.off
                  ? const Color(0xFFE09F3E)
                  : const Color(0xFF9E988E),
            ),
          ),
          const SizedBox(width: 6),
          _MetallicSwitchButton(
            tooltip: 'Ganti Kamera',
            onPressed: state.canCapture
                ? () => bloc.add(const CameraSwitched())
                : null,
            child: const Icon(
              Icons.cameraswitch_outlined,
              size: 17,
              color: Color(0xFFCCC6BC),
            ),
          ),
        ],
      ),
    );
  }

  /// Bottom brushed-metal chassis holding Body/Lens/Film deck & mechanical shutter.
  Widget _buildRetroBottomDeck(BuildContext context, CameraState state) {
    final bloc = context.read<CameraBloc>();

    return Container(
      padding: const EdgeInsets.only(top: 12, bottom: 14),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1F1E1B), Color(0xFF141311)],
        ),
        border: Border(
          top: BorderSide(color: Color(0xFF34312C), width: 1),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GearSelectorBar(
            selectedCamera: state.selectedCamera,
            selectedLens: state.selectedLens,
            selectedFilm: state.selectedFilm,
            onCameraSelected: (camera) {
              HapticFeedback.selectionClick();
              bloc.add(VintageCameraSelected(camera));
            },
            onLensSelected: (lens) {
              HapticFeedback.selectionClick();
              bloc.add(LensSelected(lens));
            },
            onFilmSelected: (film) {
              HapticFeedback.selectionClick();
              bloc.add(FilmSelected(film));
            },
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 26),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Left: Slide-mount gallery thumbnail linked to swipeable PreviewScreen
                _GalleryThumbButton(
                  key: const ValueKey('preview_thumbnail_button'),
                  latestAsset: state.galleryAssets.isNotEmpty
                      ? state.galleryAssets.first
                      : null,
                  fallbackFilePath: state.lastCapturedPhoto?.filePath,
                  photoCount: state.galleryAssets.length,
                  onTap: () {
                    if (state.hasPreviewablePhotos) {
                      _openPreview(context, state);
                    } else {
                      bloc.add(const GalleryOpened());
                    }
                  },
                ),

                // Center: Machined metallic shutter release button
                GestureDetector(
                  key: const ValueKey('shutter_button'),
                  onTap: state.canCapture
                      ? () {
                          HapticFeedback.heavyImpact();
                          SystemSound.play(SystemSoundType.click);
                          bloc.add(const PhotoCaptured());
                        }
                      : null,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 150),
                    opacity: state.canCapture ? 1.0 : 0.45,
                    child: Container(
                      width: 78,
                      height: 78,
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF7B766E), Color(0xFF2B2925)],
                        ),
                        border: Border.all(
                          color: const Color(0xFF9C968B),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.6),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFF1A1916),
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: state.status == CameraStatus.capturing
                                ? const RadialGradient(
                                    colors: [
                                      Color(0xFFE09F3E),
                                      Color(0xFF9C661A),
                                    ],
                                  )
                                : const RadialGradient(
                                    center: Alignment(-0.25, -0.25),
                                    colors: [
                                      Color(0xFFF3EFE6),
                                      Color(0xFFB5AFA4),
                                    ],
                                  ),
                          ),
                          alignment: Alignment.center,
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(0xFFC93B2B),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Right: Direct native iOS Photos shortcut button
                GestureDetector(
                  key: const ValueKey('open_gallery_button'),
                  onTap: () => bloc.add(const GalleryOpened()),
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF2E2C28), Color(0xFF191815)],
                      ),
                      border: Border.all(
                        color: const Color(0xFF47433D),
                        width: 1.2,
                      ),
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.photo_library_outlined,
                          color: Color(0xFFD5CFC4),
                          size: 19,
                        ),
                        SizedBox(height: 2),
                        Text(
                          'PHOTOS',
                          style: TextStyle(
                            fontFamily: 'Courier',
                            color: Color(0xFF9C968B),
                            fontSize: 7.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openPreview(BuildContext context, CameraState state) async {
    final bloc = context.read<CameraBloc>();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PreviewScreen(
          galleryAssets: state.galleryAssets,
          latestCapturedPhoto: state.lastCapturedPhoto,
          onOpenGallery: () => bloc.add(const GalleryOpened()),
        ),
      ),
    );
    bloc.add(const GalleryRefreshed());
  }
}

class _MetallicSwitchButton extends StatelessWidget {
  const _MetallicSwitchButton({
    required this.tooltip,
    required this.child,
    this.onPressed,
    this.isActive = false,
  });

  final String tooltip;
  final Widget child;
  final VoidCallback? onPressed;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF33302B), Color(0xFF1A1916)],
            ),
            border: Border.all(
              color: isActive
                  ? const Color(0xFFE09F3E)
                  : const Color(0xFF433F39),
              width: 1.1,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _GalleryThumbButton extends StatefulWidget {
  const _GalleryThumbButton({
    super.key,
    required this.latestAsset,
    required this.fallbackFilePath,
    required this.photoCount,
    required this.onTap,
  });

  final AssetEntity? latestAsset;
  final String? fallbackFilePath;
  final int photoCount;
  final VoidCallback onTap;

  @override
  State<_GalleryThumbButton> createState() => _GalleryThumbButtonState();
}

class _GalleryThumbButtonState extends State<_GalleryThumbButton> {
  Future<Uint8List?>? _thumbFuture;
  String? _loadedAssetId;

  @override
  void initState() {
    super.initState();
    _syncThumbFuture();
  }

  @override
  void didUpdateWidget(covariant _GalleryThumbButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.latestAsset?.id != widget.latestAsset?.id) {
      _syncThumbFuture();
    }
  }

  void _syncThumbFuture() {
    final asset = widget.latestAsset;
    if (asset != null && asset.id != _loadedAssetId) {
      _loadedAssetId = asset.id;
      _thumbFuture = asset.thumbnailDataWithSize(
        const ThumbnailSize.square(180),
        quality: 85,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 54,
            height: 54,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFF2B2824),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: const Color(0xFF6B655C),
                width: 1.2,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: _buildPreviewContent(),
            ),
          ),
          if (widget.photoCount > 0)
            Positioned(
              right: -5,
              top: -5,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFFE09F3E),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${widget.photoCount}',
                  style: const TextStyle(
                    fontFamily: 'Courier',
                    color: Color(0xFF141311),
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPreviewContent() {
    if (widget.latestAsset != null && _thumbFuture != null) {
      return FutureBuilder<Uint8List?>(
        future: _thumbFuture,
        builder: (context, snapshot) {
          final bytes = snapshot.data;
          if (bytes != null) {
            return Image.memory(
              bytes,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            );
          }
          return _buildFallbackContent();
        },
      );
    }
    return _buildFallbackContent();
  }

  Widget _buildFallbackContent() {
    final path = widget.fallbackFilePath;
    if (path != null && File(path).existsSync()) {
      return Image.file(File(path), fit: BoxFit.cover);
    }
    return const ColoredBox(
      color: Color(0xFF1A1916),
      child: Icon(
        Icons.photo_outlined,
        color: Color(0xFF7B766E),
        size: 22,
      ),
    );
  }
}
