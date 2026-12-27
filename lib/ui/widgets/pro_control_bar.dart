import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/camera_theme.dart';

enum _ProTab { ev, iso, shutter, focus }

/// Compact tactile rangefinder/SLR manual control bar for Photo & Video PRO mode:
/// - EV (Exposure Compensation)
/// - ISO (Manual Sensor Sensitivity)
/// - SS (Manual Shutter Speed)
/// - MF (Manual Focus Distance 0.0 MACRO -> 1.0 INF)
/// Plus quick AE / AF Lock pills.
class ProControlBar extends StatefulWidget {
  const ProControlBar({
    super.key,
    required this.exposureOffset,
    required this.minExposureOffset,
    required this.maxExposureOffset,
    required this.isAeLocked,
    required this.isAfLocked,
    required this.supportsManualFocus,
    required this.supportsManualExposure,
    required this.isManualFocus,
    required this.manualFocusPosition,
    required this.isManualExposure,
    required this.manualIso,
    required this.manualShutterSec,
    required this.minIso,
    required this.maxIso,
    required this.minShutterSec,
    required this.maxShutterSec,
    required this.onExposureChanged,
    required this.onExposureReset,
    required this.onAeLockToggled,
    required this.onAfLockToggled,
    required this.onManualFocusChanged,
    required this.onManualFocusReset,
    required this.onManualIsoChanged,
    required this.onManualShutterChanged,
    required this.onManualExposureReset,
  });

  final double exposureOffset;
  final double minExposureOffset;
  final double maxExposureOffset;
  final bool isAeLocked;
  final bool isAfLocked;
  final bool supportsManualFocus;
  final bool supportsManualExposure;
  final bool isManualFocus;
  final double manualFocusPosition;
  final bool isManualExposure;
  final double manualIso;
  final double manualShutterSec;
  final double minIso;
  final double maxIso;
  final double minShutterSec;
  final double maxShutterSec;
  final ValueChanged<double> onExposureChanged;
  final VoidCallback onExposureReset;
  final VoidCallback onAeLockToggled;
  final VoidCallback onAfLockToggled;
  final ValueChanged<double> onManualFocusChanged;
  final VoidCallback onManualFocusReset;
  final ValueChanged<double> onManualIsoChanged;
  final ValueChanged<double> onManualShutterChanged;
  final VoidCallback onManualExposureReset;

  static String formatShutter(double sec) {
    if (sec >= 0.95) return '${sec.toStringAsFixed(1)}s';
    if (sec >= 0.3) return '${sec.toStringAsFixed(1)}s';
    final denom = (1.0 / sec).round().clamp(2, 8000);
    return '1/$denom';
  }

  static String formatFocus(double pos) {
    if (pos <= 0.05) return 'MAC';
    if (pos >= 0.95) return '∞';
    return pos.toStringAsFixed(2);
  }

  @override
  State<ProControlBar> createState() => _ProControlBarState();
}

class _ProControlBarState extends State<ProControlBar> {
  static const List<double> _standardStops = <double>[
    1 / 4000,
    1 / 2000,
    1 / 1000,
    1 / 500,
    1 / 250,
    1 / 125,
    1 / 60,
    1 / 30,
    1 / 15,
    1 / 8,
    1 / 4,
    1 / 2,
    1.0,
  ];

  _ProTab _activeTab = _ProTab.ev;

  String _formatEv(double value) {
    final normalized = value.abs() < 0.05 ? 0.0 : value;
    final sign = normalized > 0 ? '+' : '';
    return '$sign${normalized.toStringAsFixed(1)}';
  }

  List<double> get _availableShutterStops {
    final minS = widget.minShutterSec;
    final maxS = widget.maxShutterSec;
    final filtered =
        _standardStops.where((s) => s >= minS * 0.9 && s <= maxS * 1.1).toList();
    if (filtered.length >= 2) return filtered;
    return <double>[minS, (minS + maxS) * 0.5, maxS];
  }

  int _closestShutterIndex(List<double> stops, double current) {
    final logCur = math.log(math.max(0.0001, current));
    var bestIdx = 0;
    var bestDist = double.infinity;
    for (var i = 0; i < stops.length; i++) {
      final d = (math.log(stops[i]) - logCur).abs();
      if (d < bestDist) {
        bestDist = d;
        bestIdx = i;
      }
    }
    return bestIdx;
  }

  double _isoFromNormalized(double t) {
    final minIso = math.max(10.0, widget.minIso);
    final maxIso = math.max(minIso + 10.0, widget.maxIso);
    final raw = minIso * math.pow(maxIso / minIso, t.clamp(0.0, 1.0));
    final rounded = raw < 200
        ? (raw / 10.0).round() * 10.0
        : (raw / 50.0).round() * 50.0;
    return rounded.clamp(minIso, maxIso).toDouble();
  }

  double _normalizedFromIso(double iso) {
    final minIso = math.max(10.0, widget.minIso);
    final maxIso = math.max(minIso + 10.0, widget.maxIso);
    final clamped = iso.clamp(minIso, maxIso).toDouble();
    return (math.log(clamped / minIso) / math.log(maxIso / minIso))
        .clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final evVal = widget.exposureOffset;
    final evActive = !widget.isManualExposure && evVal.abs() >= 0.05;

    return Container(
      key: const ValueKey('pro_control_bar'),
      margin: const EdgeInsets.symmetric(horizontal: 14),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 5),
      decoration: BoxDecoration(
        color: const Color(0xFF141311),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: const Color(0xFF3E382E),
          width: 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top tab row: EV | ISO | SS | MF  +  AE / AF Lock pills
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    _ProTabChip(
                      key: const ValueKey('pro_tab_ev'),
                      label: 'EV',
                      value: widget.isManualExposure ? 'MAN' : _formatEv(evVal),
                      isSelected: _activeTab == _ProTab.ev,
                      isActive: evActive,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _activeTab = _ProTab.ev);
                      },
                    ),
                    const SizedBox(width: 4),
                    _ProTabChip(
                      key: const ValueKey('pro_tab_iso'),
                      label: 'ISO',
                      value: widget.isManualExposure
                          ? widget.manualIso.round().toString()
                          : 'AUTO',
                      isSelected: _activeTab == _ProTab.iso,
                      isActive: widget.isManualExposure,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _activeTab = _ProTab.iso);
                      },
                    ),
                    const SizedBox(width: 4),
                    _ProTabChip(
                      key: const ValueKey('pro_tab_shutter'),
                      label: 'SS',
                      value: widget.isManualExposure
                          ? ProControlBar.formatShutter(widget.manualShutterSec)
                          : 'AUTO',
                      isSelected: _activeTab == _ProTab.shutter,
                      isActive: widget.isManualExposure,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _activeTab = _ProTab.shutter);
                      },
                    ),
                    const SizedBox(width: 4),
                    _ProTabChip(
                      key: const ValueKey('pro_tab_focus'),
                      label: 'MF',
                      value: widget.isManualFocus
                          ? ProControlBar.formatFocus(widget.manualFocusPosition)
                          : 'AUTO',
                      isSelected: _activeTab == _ProTab.focus,
                      isActive: widget.isManualFocus,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _activeTab = _ProTab.focus);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              _ProLockPill(
                key: const ValueKey('pro_ae_lock_button'),
                label: 'AE',
                isLocked: widget.isAeLocked,
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.onAeLockToggled();
                },
              ),
              const SizedBox(width: 4),
              _ProLockPill(
                key: const ValueKey('pro_af_lock_button'),
                label: 'AF',
                isLocked: widget.isAfLocked,
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.onAfLockToggled();
                },
              ),
            ],
          ),
          const SizedBox(height: 5),
          // Active precision dial slider
          _buildActiveSlider(context),
        ],
      ),
    );
  }

  Widget _buildActiveSlider(BuildContext context) {
    final theme = SliderTheme.of(context).copyWith(
      trackHeight: 2.4,
      activeTrackColor: const Color(0xFFE09F3E),
      inactiveTrackColor: const Color(0xFF35322C),
      thumbColor: const Color(0xFFF3EFE6),
      overlayColor: const Color(0x33E09F3E),
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 13),
    );

    return switch (_activeTab) {
      _ProTab.ev => _buildEvSlider(theme),
      _ProTab.iso => _buildIsoSlider(theme),
      _ProTab.shutter => _buildShutterSlider(theme),
      _ProTab.focus => _buildFocusSlider(theme),
    };
  }

  Widget _buildEvSlider(SliderThemeData theme) {
    final safeMin = widget.minExposureOffset < widget.maxExposureOffset
        ? widget.minExposureOffset
        : -2.0;
    final safeMax = widget.maxExposureOffset > safeMin
        ? widget.maxExposureOffset
        : 2.0;
    final safeVal = widget.exposureOffset.clamp(safeMin, safeMax).toDouble();
    final canReset = safeVal.abs() >= 0.05 || widget.isManualExposure;

    return _SliderRow(
      leftLabel: safeMin.toStringAsFixed(0),
      centerLabel: '0',
      rightLabel: '+${safeMax.toStringAsFixed(0)}',
      showAutoReset: canReset,
      onAutoReset: widget.isManualExposure
          ? widget.onManualExposureReset
          : widget.onExposureReset,
      resetKey: const ValueKey('pro_ev_reset_button'),
      slider: SliderTheme(
        data: theme,
        child: Slider(
          key: const ValueKey('pro_ev_slider'),
          value: safeVal,
          min: safeMin,
          max: safeMax,
          divisions: ((safeMax - safeMin) * 10).round().clamp(4, 60),
          onChanged: (next) {
            final snapped = (next * 10).round() / 10.0;
            if (snapped == 0.0 && safeVal != 0.0) {
              HapticFeedback.selectionClick();
            }
            widget.onExposureChanged(snapped);
          },
        ),
      ),
    );
  }

  Widget _buildIsoSlider(SliderThemeData theme) {
    if (!widget.supportsManualExposure) {
      return const _UnsupportedNotice('ISO manual tidak didukung lensa ini');
    }
    final norm = _normalizedFromIso(widget.manualIso);
    return _SliderRow(
      leftLabel: '${widget.minIso.round()}',
      centerLabel: widget.isManualExposure
          ? 'ISO ${widget.manualIso.round()}'
          : 'AUTO',
      rightLabel: '${widget.maxIso.round()}',
      showAutoReset: widget.isManualExposure,
      onAutoReset: widget.onManualExposureReset,
      resetKey: const ValueKey('pro_iso_auto_button'),
      slider: SliderTheme(
        data: theme,
        child: Slider(
          key: const ValueKey('pro_iso_slider'),
          value: norm,
          min: 0.0,
          max: 1.0,
          onChanged: (t) => widget.onManualIsoChanged(_isoFromNormalized(t)),
        ),
      ),
    );
  }

  Widget _buildShutterSlider(SliderThemeData theme) {
    if (!widget.supportsManualExposure) {
      return const _UnsupportedNotice(
        'Shutter Speed manual tidak didukung lensa ini',
      );
    }
    final stops = _availableShutterStops;
    final idx = _closestShutterIndex(stops, widget.manualShutterSec);
    return _SliderRow(
      leftLabel: ProControlBar.formatShutter(stops.first),
      centerLabel: widget.isManualExposure
          ? ProControlBar.formatShutter(stops[idx])
          : 'AUTO',
      rightLabel: ProControlBar.formatShutter(stops.last),
      showAutoReset: widget.isManualExposure,
      onAutoReset: widget.onManualExposureReset,
      resetKey: const ValueKey('pro_shutter_auto_button'),
      slider: SliderTheme(
        data: theme,
        child: Slider(
          key: const ValueKey('pro_shutter_slider'),
          value: idx.toDouble(),
          min: 0.0,
          max: (stops.length - 1).toDouble(),
          divisions: math.max(1, stops.length - 1),
          onChanged: (v) {
            final nextIdx = v.round().clamp(0, stops.length - 1);
            if (nextIdx != idx) {
              HapticFeedback.selectionClick();
            }
            widget.onManualShutterChanged(stops[nextIdx]);
          },
        ),
      ),
    );
  }

  Widget _buildFocusSlider(SliderThemeData theme) {
    if (!widget.supportsManualFocus) {
      return const _UnsupportedNotice('Lensa ini fixed-focus (tanpa MF)');
    }
    final pos = widget.manualFocusPosition.clamp(0.0, 1.0).toDouble();
    return _SliderRow(
      leftLabel: 'MACRO',
      centerLabel: widget.isManualFocus
          ? ProControlBar.formatFocus(pos)
          : 'AF AUTO',
      rightLabel: '∞',
      showAutoReset: widget.isManualFocus,
      onAutoReset: widget.onManualFocusReset,
      resetKey: const ValueKey('pro_focus_auto_button'),
      slider: SliderTheme(
        data: theme,
        child: Slider(
          key: const ValueKey('pro_focus_slider'),
          value: pos,
          min: 0.0,
          max: 1.0,
          onChanged: widget.onManualFocusChanged,
        ),
      ),
    );
  }
}

class _ProTabChip extends StatelessWidget {
  const _ProTabChip({
    super.key,
    required this.label,
    required this.value,
    required this.isSelected,
    required this.isActive,
    required this.onTap,
  });

  final String label;
  final String value;
  final bool isSelected;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = isSelected
        ? const Color(0xFFE09F3E)
        : (isActive ? const Color(0xFF7B5B28) : const Color(0xFF2F2C27));

    return Expanded(
      child: Semantics(
        button: true,
        selected: isSelected,
        label: '$label: $value',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            decoration: BoxDecoration(
              color: isSelected
                  ? CameraThemeTokens.accent.withValues(alpha: 0.16)
                  : CameraThemeTokens.controlBg,
              borderRadius: BorderRadius.circular(CameraThemeTokens.rSmall),
              border: Border.all(
                color: borderColor,
                width: isSelected ? 1.2 : 0.9,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: 'Courier',
                    color: isSelected || isActive
                        ? CameraThemeTokens.accent
                        : CameraThemeTokens.textMuted,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    height: 1.05,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Courier',
                    color: isActive
                        ? CameraThemeTokens.accent
                        : CameraThemeTokens.textPrimary,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.leftLabel,
    required this.centerLabel,
    required this.rightLabel,
    required this.showAutoReset,
    required this.onAutoReset,
    required this.resetKey,
    required this.slider,
  });

  final String leftLabel;
  final String centerLabel;
  final String rightLabel;
  final bool showAutoReset;
  final VoidCallback onAutoReset;
  final Key resetKey;
  final Widget slider;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: 22, child: slider),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      leftLabel,
                      style: const TextStyle(
                        fontFamily: 'Courier',
                        color: CameraThemeTokens.textMuted,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      centerLabel,
                      style: const TextStyle(
                        fontFamily: 'Courier',
                        color: CameraThemeTokens.textSecondary,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      rightLabel,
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
            ],
          ),
        ),
        const SizedBox(width: 4),
        Semantics(
          button: true,
          enabled: showAutoReset,
          label: 'Reset ke AUTO',
          child: GestureDetector(
            key: resetKey,
            behavior: HitTestBehavior.opaque,
            onTap: showAutoReset
                ? () {
                    HapticFeedback.lightImpact();
                    onAutoReset();
                  }
                : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 36),
              child: Center(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 140),
                  opacity: showAutoReset ? 1.0 : 0.45,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: showAutoReset
                          ? CameraThemeTokens.accent.withValues(alpha: 0.16)
                          : CameraThemeTokens.controlBg,
                      borderRadius:
                          BorderRadius.circular(CameraThemeTokens.rSmall),
                      border: Border.all(
                        color: showAutoReset
                            ? CameraThemeTokens.accent
                            : CameraThemeTokens.border,
                      ),
                    ),
                    child: Text(
                      'AUTO',
                      style: TextStyle(
                        fontFamily: 'Courier',
                        color: showAutoReset
                            ? CameraThemeTokens.accent
                            : CameraThemeTokens.textMuted,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _UnsupportedNotice extends StatelessWidget {
  const _UnsupportedNotice(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: Center(
        child: Text(
          message,
          style: const TextStyle(
            fontFamily: 'Courier',
            color: Color(0xFF8C867C),
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _ProLockPill extends StatelessWidget {
  const _ProLockPill({
    super.key,
    required this.label,
    required this.isLocked,
    required this.onTap,
  });

  final String label;
  final bool isLocked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: isLocked,
      label: '$label Lock',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 36),
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
              decoration: BoxDecoration(
                color: isLocked
                    ? CameraThemeTokens.accent.withValues(alpha: 0.2)
                    : CameraThemeTokens.controlBg,
                borderRadius: BorderRadius.circular(CameraThemeTokens.rSmall),
                border: Border.all(
                  color: isLocked
                      ? CameraThemeTokens.accent
                      : const Color(0xFF393630),
                  width: isLocked ? 1.2 : 1.0,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isLocked ? Icons.lock : Icons.lock_open,
                    size: 11,
                    color: isLocked
                        ? CameraThemeTokens.accent
                        : CameraThemeTokens.textMuted,
                  ),
                  const SizedBox(width: 2),
                  Text(
                    label,
                    style: TextStyle(
                      fontFamily: 'Courier',
                      color: isLocked
                          ? CameraThemeTokens.accent
                          : CameraThemeTokens.textSecondary,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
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
