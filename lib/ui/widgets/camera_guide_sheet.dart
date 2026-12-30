import 'package:material_ui/material_ui.dart';

import '../../data/camera_guide_data.dart';
import '../../models/camera_lens.dart';
import '../../models/vintage_camera.dart';
import '../theme/camera_theme.dart';

/// Practical in-app field guide showing which camera/lens fits each scene
/// and explaining the currently mounted body and lenses.
class CameraGuideSheet extends StatefulWidget {
  const CameraGuideSheet({
    super.key,
    required this.selectedCamera,
    required this.selectedLens,
    required this.isVideoMode,
    required this.isRecording,
    required this.onApplyRecommendation,
    required this.onSelectLens,
  });

  final VintageCamera selectedCamera;
  final CameraLens selectedLens;
  final bool isVideoMode;
  final bool isRecording;
  final ValueChanged<SceneGuideRecommendation> onApplyRecommendation;
  final ValueChanged<CameraLens> onSelectLens;

  @override
  State<CameraGuideSheet> createState() => _CameraGuideSheetState();
}

class _CameraGuideSheetState extends State<CameraGuideSheet> {
  int _tabIndex = 0; // 0 = Skenario, 1 = Aktif

  @override
  Widget build(BuildContext context) {
    final recommendations = widget.isVideoMode
        ? CameraGuideData.videoRecommendations
        : CameraGuideData.photoRecommendations;
    final cameraNote = CameraGuideData.noteForCamera(widget.selectedCamera.id);
    final fallbackMaxH = MediaQuery.sizeOf(context).height * 0.78;

    return SafeArea(
      top: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxHeight = constraints.hasBoundedHeight
              ? constraints.maxHeight.clamp(220.0, fallbackMaxH)
              : fallbackMaxH;
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFF47433D),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.isVideoMode
                              ? 'Panduan Camcorder'
                              : 'Panduan Kamera & Lensa',
                          style: const TextStyle(
                            color: CameraThemeTokens.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.isVideoMode
                              ? 'Pilih skenario untuk memasang camcorder dan pita.'
                              : 'Pilih skenario untuk memasang body, lensa, dan film.',
                          style: const TextStyle(
                            color: CameraThemeTokens.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup panduan',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close,
                      color: CameraThemeTokens.textSecondary,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: CameraThemeTokens.bgVoid,
                  borderRadius: BorderRadius.circular(CameraThemeTokens.rControl),
                  border: Border.all(color: CameraThemeTokens.borderSubtle),
                ),
                child: Row(
                  children: [
                    _buildSegmentTab(
                      index: 0,
                      label: 'SKENARIO',
                      key: const ValueKey('guide_tab_scenes'),
                    ),
                    const SizedBox(width: 4),
                    _buildSegmentTab(
                      index: 1,
                      label: 'AKTIF: ${widget.selectedCamera.name.toUpperCase()}',
                      key: const ValueKey('guide_tab_active'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: _tabIndex == 0
                  ? ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: recommendations.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final rec = recommendations[index];
                        final isCurrent =
                            rec.camera.id == widget.selectedCamera.id &&
                                rec.lens.id == widget.selectedLens.id;
                        return _RecommendationCard(
                          rec: rec,
                          isCurrent: isCurrent,
                          enabled: !widget.isRecording,
                          onTap: () {
                            widget.onApplyRecommendation(rec);
                            Navigator.of(context).pop();
                          },
                        );
                      },
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      children: [
                        _ActiveCameraSummary(
                          camera: widget.selectedCamera,
                          note: cameraNote,
                          isVideoMode: widget.isVideoMode,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'LENSA TERSEDIA',
                          style: TextStyle(
                            fontFamily: 'Courier',
                            color: CameraThemeTokens.textMuted,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final lens
                            in widget.selectedCamera.availableLenses) ...[
                          _LensGuideRow(
                            lens: lens,
                            isSelected: lens.id == widget.selectedLens.id,
                            isVideoMode: widget.isVideoMode,
                            enabled: !widget.isRecording,
                            onTap: () {
                              widget.onSelectLens(lens);
                              Navigator.of(context).pop();
                            },
                          ),
                          const SizedBox(height: 8),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      );
        },
      ),
    );
  }

  Widget _buildSegmentTab({
    required int index,
    required String label,
    required Key key,
  }) {
    final isSelected = _tabIndex == index;
    return Expanded(
      child: Semantics(
        button: true,
        selected: isSelected,
        label: label,
        child: GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _tabIndex = index),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected
                    ? CameraThemeTokens.cardSelected
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(CameraThemeTokens.rSmall),
                border: Border.all(
                  color: isSelected
                      ? CameraThemeTokens.accent.withValues(alpha: 0.75)
                      : Colors.transparent,
                ),
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Courier',
                  color: isSelected
                      ? CameraThemeTokens.accent
                      : CameraThemeTokens.textSecondary,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({
    required this.rec,
    required this.isCurrent,
    required this.enabled,
    required this.onTap,
  });

  final SceneGuideRecommendation rec;
  final bool isCurrent;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final lens = rec.lens;
    final bokehLabel =
        CameraGuideData.bokehLabelFor(lens, isVideoMode: rec.isVideo);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isCurrent
            ? CameraThemeTokens.cardSelected
            : CameraThemeTokens.card,
        borderRadius: BorderRadius.circular(CameraThemeTokens.rPanel),
        border: Border.all(
          color: isCurrent
              ? CameraThemeTokens.accent
              : CameraThemeTokens.border,
          width: isCurrent ? 1.3 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rec.title,
                      style: const TextStyle(
                        color: CameraThemeTokens.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      rec.subtitle,
                      style: const TextStyle(
                        color: CameraThemeTokens.textSecondary,
                        fontSize: 11.5,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Semantics(
                button: true,
                enabled: enabled,
                label: 'Pakai setup ${rec.title}',
                child: GestureDetector(
                  onTap: enabled ? onTap : null,
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(minWidth: 64, minHeight: 44),
                    child: Container(
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: enabled
                            ? (isCurrent
                                ? const Color(0xFF2D271B)
                                : CameraThemeTokens.accent)
                            : const Color(0xFF2A2824),
                        borderRadius:
                            BorderRadius.circular(CameraThemeTokens.rSmall),
                        border: isCurrent
                            ? Border.all(color: CameraThemeTokens.accent)
                            : null,
                      ),
                      child: Text(
                        isCurrent ? 'AKTIF' : 'PAKAI',
                        style: TextStyle(
                          fontFamily: 'Courier',
                          color: !enabled
                              ? CameraThemeTokens.textMuted
                              : (isCurrent
                                  ? CameraThemeTokens.accent
                                  : CameraThemeTokens.bgVoid),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: CameraThemeTokens.lcdBg,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: CameraThemeTokens.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${rec.camera.name} • ${lens.name} • ${rec.film.name}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Courier',
                    color: CameraThemeTokens.lcdPrimary,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  rec.isVideo ? 'Tips: ${rec.tip}' : 'Bokeh: $bokehLabel',
                  style: const TextStyle(
                    fontFamily: 'Courier',
                    color: CameraThemeTokens.lcdSecondary,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (!rec.isVideo) ...[
            const SizedBox(height: 6),
            Text(
              'Tips: ${rec.tip}',
              style: const TextStyle(
                color: CameraThemeTokens.textMuted,
                fontSize: 11,
                height: 1.3,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ActiveCameraSummary extends StatelessWidget {
  const _ActiveCameraSummary({
    required this.camera,
    required this.note,
    required this.isVideoMode,
  });

  final VintageCamera camera;
  final CameraUsageNote note;
  final bool isVideoMode;

  @override
  Widget build(BuildContext context) {
    final ratioLabel = camera.hasPolaroidFrame || camera.frameRatio == 1.0
        ? '1:1'
        : ((camera.frameRatio - 4 / 3).abs() < 0.05 ? '4:3' : '3:2');

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CameraThemeTokens.lcdBg,
        borderRadius: BorderRadius.circular(CameraThemeTokens.rPanel),
        border: Border.all(color: CameraThemeTokens.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  camera.name,
                  style: const TextStyle(
                    color: CameraThemeTokens.lcdPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${camera.typeLabel} • $ratioLabel',
                style: const TextStyle(
                  fontFamily: 'Courier',
                  color: CameraThemeTokens.lcdSecondary,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Cocok untuk: ${note.bestFor}',
            style: const TextStyle(
              color: CameraThemeTokens.textPrimary,
              fontSize: 11.5,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Tips: ${note.tip}',
            style: const TextStyle(
              color: CameraThemeTokens.textSecondary,
              fontSize: 11.5,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isVideoMode ? note.bokehNote : 'Bokeh: ${note.bokehNote}',
            style: const TextStyle(
              fontFamily: 'Courier',
              color: CameraThemeTokens.accent,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

class _LensGuideRow extends StatelessWidget {
  const _LensGuideRow({
    required this.lens,
    required this.isSelected,
    required this.isVideoMode,
    required this.enabled,
    required this.onTap,
  });

  final CameraLens lens;
  final bool isSelected;
  final bool isVideoMode;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bokehLabel =
        CameraGuideData.bokehLabelFor(lens, isVideoMode: isVideoMode);

    return Semantics(
      button: true,
      selected: isSelected,
      enabled: enabled,
      label: 'Pilih lensa ${lens.name}',
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: isSelected
                ? CameraThemeTokens.cardSelected
                : CameraThemeTokens.card,
            borderRadius: BorderRadius.circular(CameraThemeTokens.rPanel),
            border: Border.all(
              color: isSelected
                  ? CameraThemeTokens.accent
                  : CameraThemeTokens.borderSubtle,
              width: isSelected ? 1.3 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 58,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lens.focalLength,
                      style: TextStyle(
                        fontFamily: 'Courier',
                        color: isSelected
                            ? CameraThemeTokens.accent
                            : CameraThemeTokens.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'f/${lens.aperture == lens.aperture.roundToDouble() ? lens.aperture.toInt() : lens.aperture.toStringAsFixed(1)}',
                      style: const TextStyle(
                        fontFamily: 'Courier',
                        color: CameraThemeTokens.textMuted,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lens.name,
                      style: const TextStyle(
                        color: CameraThemeTokens.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      CameraGuideData.bestUseForLens(lens),
                      style: const TextStyle(
                        color: CameraThemeTokens.textSecondary,
                        fontSize: 11.5,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      bokehLabel,
                      style: const TextStyle(
                        fontFamily: 'Courier',
                        color: CameraThemeTokens.textMuted,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                const Padding(
                  padding: EdgeInsets.only(left: 6, top: 2),
                  child: Icon(
                    Icons.check_circle,
                    size: 16,
                    color: CameraThemeTokens.accent,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
