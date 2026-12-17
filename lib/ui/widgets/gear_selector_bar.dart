import 'package:material_ui/material_ui.dart';

import '../../data/vintage_presets.dart';
import '../../models/camera_lens.dart';
import '../../models/film_stock.dart';
import '../../models/vintage_camera.dart';

enum GearTab { camera, lens, film }

/// Tactile 90s analog camera selector deck for Body, Mount Lens, and Film Roll.
class GearSelectorBar extends StatefulWidget {
  const GearSelectorBar({
    super.key,
    required this.selectedCamera,
    required this.selectedLens,
    required this.selectedFilm,
    required this.onCameraSelected,
    required this.onLensSelected,
    required this.onFilmSelected,
  });

  final VintageCamera selectedCamera;
  final CameraLens selectedLens;
  final FilmStock selectedFilm;
  final ValueChanged<VintageCamera> onCameraSelected;
  final ValueChanged<CameraLens> onLensSelected;
  final ValueChanged<FilmStock> onFilmSelected;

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
        const SizedBox(height: 10),
        SizedBox(
          height: 82,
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
              label: 'BODY',
              badge: '${VintagePresets.cameras.length}',
            ),
            const SizedBox(width: 4),
            _buildTabButton(
              tab: GearTab.lens,
              label: 'LENS',
              badge: widget.selectedCamera.hasFixedLens
                  ? 'FIXED'
                  : '${widget.selectedCamera.availableLenses.length}x',
            ),
            const SizedBox(width: 4),
            _buildTabButton(
              tab: GearTab.film,
              label: 'FILM',
              badge: 'ISO ${widget.selectedFilm.iso}',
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
    required String badge,
    Color? dotColor,
  }) {
    final isSelected = _activeTab == tab;
    return Expanded(
      child: GestureDetector(
        key: ValueKey('gear_tab_${tab.name}'),
        onTap: () => setState(() => _activeTab = tab),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
          decoration: BoxDecoration(
            gradient: isSelected
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF34312C), Color(0xFF23211E)],
                  )
                : null,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFFE09F3E).withValues(alpha: 0.7)
                  : Colors.transparent,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (dotColor != null) ...[
                Container(
                  width: 6,
                  height: 6,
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
                      ? const Color(0xFFF3C677)
                      : const Color(0xFF8B867D),
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFFE09F3E).withValues(alpha: 0.2)
                      : Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    fontFamily: 'Courier',
                    color: isSelected
                        ? const Color(0xFFF3C677)
                        : const Color(0xFF7B766E),
                    fontSize: 8.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCameraList() {
    return ListView.separated(
      key: const PageStorageKey<String>('camera_list'),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      scrollDirection: Axis.horizontal,
      itemCount: VintagePresets.cameras.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (context, index) {
        final camera = VintagePresets.cameras[index];
        final isSelected = camera == widget.selectedCamera;
        return _CameraBodyCard(
          key: ValueKey('camera_card_${camera.id}'),
          camera: camera,
          isSelected: isSelected,
          onTap: () => widget.onCameraSelected(camera),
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
      key: const PageStorageKey<String>('film_list'),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      scrollDirection: Axis.horizontal,
      itemCount: VintagePresets.films.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (context, index) {
        final film = VintagePresets.films[index];
        final isSelected = film == widget.selectedFilm;
        return _FilmCanisterCard(
          key: ValueKey('film_card_${film.id}'),
          film: film,
          isSelected: isSelected,
          onTap: () => widget.onFilmSelected(film),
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
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 152,
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isSelected
                ? const [Color(0xFF2E2B26), Color(0xFF1D1B18)]
                : const [Color(0xFF1D1C1A), Color(0xFF141312)],
          ),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? const Color(0xFFE09F3E)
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
                          ? const Color(0xFFF6F2EA)
                          : const Color(0xFFB5B0A6),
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
                color: Color(0xFF8B867D),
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
                          ? const Color(0xFFE09F3E)
                          : const Color(0xFF6E6A63),
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  camera.hasPolaroidFrame
                      ? '1:1'
                      : (camera.frameRatio == 4 / 3 ? '4:3' : '3:2'),
                  style: const TextStyle(
                    fontFamily: 'Courier',
                    color: Color(0xFF7B766E),
                    fontSize: 9.5,
                  ),
                ),
              ],
            ),
          ],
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
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 148,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF262420) : const Color(0xFF161513),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? const Color(0xFFE09F3E)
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
                        ? const Color(0xFFE09F3E)
                        : const Color(0xFFD1CCC2),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Text(
                  '${lens.zoomLevel.toStringAsFixed(1)}x',
                  style: const TextStyle(
                    fontFamily: 'Courier',
                    color: Color(0xFF8B867D),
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
                color: isSelected ? Colors.white : const Color(0xFFB5B0A6),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            // Mini focus-ring tick marks
            Text(
              isFixed ? 'FIXED • $cameraName' : 'MOUNT • $cameraName',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Courier',
                color: Color(0xFF757068),
                fontSize: 8.5,
              ),
            ),
          ],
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

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 146,
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF262420) : const Color(0xFF161513),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? canisterColor : const Color(0xFF312E29),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            // 35mm film canister color stripe
            Container(
              width: 10,
              color: canisterColor,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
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
                            ? Colors.white
                            : const Color(0xFFBDB8AE),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      film.era,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF8B867D),
                        fontSize: 10,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: canisterColor.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(
                        'ISO ${film.iso}',
                        style: TextStyle(
                          fontFamily: 'Courier',
                          color: canisterColor,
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
    );
  }
}
