import 'package:material_ui/material_ui.dart';

import '../../models/camera_lens.dart';
import '../../models/film_stock.dart';
import '../../models/vintage_camera.dart';
import '../theme/camera_theme.dart';

enum GearTab { camera, lens, film }

/// Tactile 90s analog selector deck for Body/Camcorder, Mount Lens, and Film/Tape.
class GearSelectorBar extends StatefulWidget {
  const GearSelectorBar({
    super.key,
    required this.availableCameras,
    required this.availableFilms,
    required this.selectedCamera,
    required this.selectedLens,
    required this.selectedFilm,
    required this.onCameraSelected,
    required this.onLensSelected,
    required this.onFilmSelected,
    this.onTabChanged,
    this.isVideoMode = false,
    this.isRecording = false,
  });

  final List<VintageCamera> availableCameras;
  final List<FilmStock> availableFilms;
  final VintageCamera selectedCamera;
  final CameraLens selectedLens;
  final FilmStock selectedFilm;
  final ValueChanged<VintageCamera> onCameraSelected;
  final ValueChanged<CameraLens> onLensSelected;
  final ValueChanged<FilmStock> onFilmSelected;
  final ValueChanged<GearTab>? onTabChanged;
  final bool isVideoMode;
  final bool isRecording;

  @override
  State<GearSelectorBar> createState() => _GearSelectorBarState();
}

class _GearSelectorBarState extends State<GearSelectorBar> {
  GearTab _activeTab = GearTab.camera;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildDialTabs(),
        const SizedBox(height: 8),
        SizedBox(
          height: 78,
          child: switch (_activeTab) {
            GearTab.camera => _buildCameraList(),
            GearTab.lens => _buildLensList(),
            GearTab.film => _buildFilmList(),
          },
        ),
      ],
    );
  }

  Widget _buildDialTabs() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: const Color(0xFF10100E),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFF2D2B27)),
        ),
        child: Row(
          children: [
            _buildTabButton(
              tab: GearTab.camera,
              label: widget.isVideoMode ? 'CAM' : 'BODY',
              activeValue: widget.selectedCamera.name,
            ),
            const SizedBox(width: 4),
            _buildTabButton(
              tab: GearTab.lens,
              label: 'LENS',
              activeValue: widget.selectedLens.name,
            ),
            const SizedBox(width: 4),
            _buildTabButton(
              tab: GearTab.film,
              label: widget.isVideoMode ? 'TAPE' : 'FILM',
              activeValue: widget.selectedFilm.name,
              dotColor: Color(widget.selectedFilm.accentColorValue),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabButton({
    required GearTab tab,
    required String label,
    required String activeValue,
    Color? dotColor,
  }) {
    final isSelected = _activeTab == tab;
    return Expanded(
      child: Semantics(
        button: true,
        selected: isSelected,
        label: '$label: $activeValue',
        child: GestureDetector(
          key: ValueKey('gear_tab_${tab.name}'),
          behavior: HitTestBehavior.opaque,
          onTap: () {
            setState(() => _activeTab = tab);
            widget.onTabChanged?.call(tab);
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 6),
              decoration: BoxDecoration(
                gradient: isSelected
                    ? const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF34312C), Color(0xFF23211E)],
                      )
                    : null,
                borderRadius: BorderRadius.circular(CameraThemeTokens.rControl),
                border: Border.all(
                  color: isSelected
                      ? CameraThemeTokens.accent.withValues(alpha: 0.7)
                      : Colors.transparent,
                  width: 1,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (dotColor != null) ...[
                        Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            color: dotColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        label,
                        style: TextStyle(
                          fontFamily: 'Courier',
                          color: isSelected
                              ? CameraThemeTokens.accent
                              : CameraThemeTokens.textMuted,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    activeValue,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: isSelected
                          ? CameraThemeTokens.textPrimary
                          : CameraThemeTokens.textSecondary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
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

  Widget _buildCameraList() {
    return ListView.separated(
      key: PageStorageKey<String>(
        widget.isVideoMode ? 'camcorder_list' : 'camera_list',
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      scrollDirection: Axis.horizontal,
      itemCount: widget.availableCameras.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (context, index) {
        final camera = widget.availableCameras[index];
        final isSelected = camera == widget.selectedCamera;
        return Opacity(
          opacity: widget.isRecording && !isSelected ? 0.45 : 1.0,
          child: _CameraBodyCard(
            key: ValueKey('camera_card_${camera.id}'),
            camera: camera,
            isSelected: isSelected,
            onTap: () => widget.onCameraSelected(camera),
          ),
        );
      },
    );
  }

  Widget _buildLensList() {
    final lenses = widget.selectedCamera.availableLenses;
    return ListView.separated(
      key: const PageStorageKey<String>('lens_list'),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      scrollDirection: Axis.horizontal,
      itemCount: lenses.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (context, index) {
        final lens = lenses[index];
        final isSelected = lens == widget.selectedLens;
        return _LensBarrelCard(
          key: ValueKey('lens_card_${lens.id}'),
          lens: lens,
          cameraName: widget.selectedCamera.name,
          isFixed: widget.selectedCamera.hasFixedLens,
          isSelected: isSelected,
          onTap: () => widget.onLensSelected(lens),
        );
      },
    );
  }

  Widget _buildFilmList() {
    return ListView.separated(
      key: PageStorageKey<String>(
        widget.isVideoMode ? 'tape_list' : 'film_list',
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      scrollDirection: Axis.horizontal,
      itemCount: widget.availableFilms.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (context, index) {
        final film = widget.availableFilms[index];
        final isSelected = film == widget.selectedFilm;
        return Opacity(
          opacity: widget.isRecording && !isSelected ? 0.45 : 1.0,
          child: _FilmCanisterCard(
            key: ValueKey('film_card_${film.id}'),
            film: film,
            isSelected: isSelected,
            onTap: () => widget.onFilmSelected(film),
          ),
        );
      },
    );
  }
}

class _CameraBodyCard extends StatelessWidget {
  const _CameraBodyCard({
    super.key,
    required this.camera,
    required this.isSelected,
    required this.onTap,
  });

  final VintageCamera camera;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ratioLabel = camera.hasPolaroidFrame || camera.frameRatio == 1.0
        ? '1:1'
        : ((camera.frameRatio - 16 / 9).abs() < 0.05
            ? '16:9'
            : ((camera.frameRatio - 4 / 3).abs() < 0.05 ? '4:3' : '3:2'));

    return Semantics(
      button: true,
      selected: isSelected,
      label: '${camera.name}, ${camera.typeLabel} ${camera.era}',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 152,
          padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isSelected
                  ? const [Color(0xFF2E2B26), Color(0xFF1D1B18)]
                  : const [Color(0xFF1D1C1A), Color(0xFF141312)],
            ),
            borderRadius: BorderRadius.circular(CameraThemeTokens.rPanel),
            border: Border.all(
              color: isSelected
                  ? CameraThemeTokens.accent
                  : const Color(0xFF312E29),
              width: isSelected ? 1.4 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSelected
                          ? const Color(0xFFD94A38)
                          : const Color(0xFF4A4741),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      camera.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isSelected
                            ? CameraThemeTokens.textPrimary
                            : CameraThemeTokens.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                '${camera.typeLabel} • ${camera.era}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: CameraThemeTokens.textMuted,
                  fontSize: 10,
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      camera.hasFixedLens
                          ? 'FIXED'
                          : '${camera.availableLenses.length} LENSES',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Courier',
                        color: isSelected
                            ? CameraThemeTokens.accent
                            : CameraThemeTokens.textMuted,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    ratioLabel,
                    style: const TextStyle(
                      fontFamily: 'Courier',
                      color: CameraThemeTokens.textMuted,
                      fontSize: 9.5,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LensBarrelCard extends StatelessWidget {
  const _LensBarrelCard({
    super.key,
    required this.lens,
    required this.cameraName,
    required this.isFixed,
    required this.isSelected,
    required this.onTap,
  });

  final CameraLens lens;
  final String cameraName;
  final bool isFixed;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isSelected,
      label: '${lens.name}, ${lens.focalLength}',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 148,
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: isSelected
                ? CameraThemeTokens.cardSelected
                : CameraThemeTokens.card,
            borderRadius: BorderRadius.circular(CameraThemeTokens.rPanel),
            border: Border.all(
              color: isSelected
                  ? CameraThemeTokens.accent
                  : const Color(0xFF312E29),
              width: isSelected ? 1.4 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(
                    lens.focalLength,
                    style: TextStyle(
                      fontFamily: 'Courier',
                      color: isSelected
                          ? CameraThemeTokens.accent
                          : CameraThemeTokens.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${lens.zoomLevel.toStringAsFixed(1)}x',
                    style: const TextStyle(
                      fontFamily: 'Courier',
                      color: CameraThemeTokens.textMuted,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
              Text(
                lens.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isSelected
                      ? CameraThemeTokens.textPrimary
                      : CameraThemeTokens.textSecondary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                isFixed ? 'FIXED • $cameraName' : 'MOUNT • $cameraName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Courier',
                  color: CameraThemeTokens.textMuted,
                  fontSize: 9.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilmCanisterCard extends StatelessWidget {
  const _FilmCanisterCard({
    super.key,
    required this.film,
    required this.isSelected,
    required this.onTap,
  });

  final FilmStock film;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final canisterColor = Color(film.accentColorValue);

    return Semantics(
      button: true,
      selected: isSelected,
      label: '${film.name}, ISO ${film.iso}',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 146,
          decoration: BoxDecoration(
            color: isSelected
                ? CameraThemeTokens.cardSelected
                : CameraThemeTokens.card,
            borderRadius: BorderRadius.circular(CameraThemeTokens.rPanel),
            border: Border.all(
              color: isSelected ? canisterColor : const Color(0xFF312E29),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              Container(width: 10, color: canisterColor),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(9, 7, 9, 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        film.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isSelected
                              ? CameraThemeTokens.textPrimary
                              : CameraThemeTokens.textSecondary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        film.era,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: CameraThemeTokens.textMuted,
                          fontSize: 10,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: canisterColor.withValues(alpha: 0.24),
                          borderRadius:
                              BorderRadius.circular(CameraThemeTokens.rSmall),
                          border: Border.all(
                            color: canisterColor.withValues(alpha: 0.72),
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          'ISO ${film.iso}',
                          style: const TextStyle(
                            fontFamily: 'Courier',
                            color: CameraThemeTokens.textPrimary,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
