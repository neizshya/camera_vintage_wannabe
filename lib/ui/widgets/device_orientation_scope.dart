import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Tracks physical device orientation while keeping the app window locked in
/// `portraitUp`, just like Apple Camera. Individual icons and controls wrap
/// themselves in [RotateWithDevice] so only small UI chrome rotates smoothly
/// without reflowing or jumping the entire screen layout.
class DeviceOrientationScope extends StatefulWidget {
  const DeviceOrientationScope({
    super.key,
    required this.child,
  });

  final Widget child;

  static String orientationOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<_DeviceOrientationInherited>()
            ?.orientation ??
        'portraitUp';
  }

  static double targetTurnsFor(String orientation) {
    return switch (orientation) {
      'landscapeLeft' => 0.25,
      'landscapeRight' => -0.25,
      'portraitDown' => 0.5,
      _ => 0.0,
    };
  }

  static int quarterTurnsFor(String orientation) {
    return switch (orientation) {
      'landscapeLeft' => 1,
      'landscapeRight' => 3,
      'portraitDown' => 2,
      _ => 0,
    };
  }

  @override
  State<DeviceOrientationScope> createState() => _DeviceOrientationScopeState();
}

class _DeviceOrientationScopeState extends State<DeviceOrientationScope> {
  static const EventChannel _orientationEvents =
      EventChannel('com.neizshya.vintagecamera/orientation');
  static const MethodChannel _metadataChannel =
      MethodChannel('com.neizshya.vintagecamera/metadata');

  StreamSubscription<dynamic>? _subscription;
  String _orientation = 'portraitUp';

  @override
  void initState() {
    super.initState();
    if (Platform.isIOS || Platform.isAndroid) {
      _loadInitialOrientation();
      _subscription = _orientationEvents.receiveBroadcastStream().listen(
        (event) {
          if (event is String && event != _orientation && mounted) {
            setState(() => _orientation = event);
          }
        },
        onError: (_) {
          // Ignore channel errors on unsupported hosts.
        },
      );
    }
  }

  Future<void> _loadInitialOrientation() async {
    try {
      final value =
          await _metadataChannel.invokeMethod<String>('getDeviceOrientation');
      if (value != null && value != _orientation && mounted) {
        setState(() => _orientation = value);
      }
    } on MissingPluginException {
      // No-op in tests.
    } on PlatformException {
      // Keep default portraitUp.
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _DeviceOrientationInherited(
      orientation: _orientation,
      child: widget.child,
    );
  }
}

class _DeviceOrientationInherited extends InheritedWidget {
  const _DeviceOrientationInherited({
    required this.orientation,
    required super.child,
  });

  final String orientation;

  @override
  bool updateShouldNotify(covariant _DeviceOrientationInherited oldWidget) {
    return oldWidget.orientation != orientation;
  }
}

/// Resets ambient device orientation to `portraitUp` for subtrees already
/// rotated via [RotatedBox] so nested [RotateWithDevice] icons never double-rotate.
class DeviceOrientationReset extends StatelessWidget {
  const DeviceOrientationReset({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return _DeviceOrientationInherited(
      orientation: 'portraitUp',
      child: child,
    );
  }
}

/// Smoothly rotates an individual icon, badge, thumbnail, or compact control
/// in place to stay upright with gravity while the parent layout stays fixed.
class RotateWithDevice extends StatefulWidget {
  const RotateWithDevice({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 220),
  });

  final Widget child;
  final Duration duration;

  @override
  State<RotateWithDevice> createState() => _RotateWithDeviceState();
}

class _RotateWithDeviceState extends State<RotateWithDevice> {
  double _accumulatedTurns = 0.0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final target = DeviceOrientationScope.targetTurnsFor(
      DeviceOrientationScope.orientationOf(context),
    );
    // Compute shortest angular delta so transitions never spin 270° the long way.
    var delta = target - (_accumulatedTurns % 1.0);
    while (delta > 0.5) {
      delta -= 1.0;
    }
    while (delta < -0.5) {
      delta += 1.0;
    }
    if (delta.abs() > 0.001) {
      _accumulatedTurns += delta;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedRotation(
      turns: _accumulatedTurns,
      duration: widget.duration,
      curve: Curves.easeOutCubic,
      child: widget.child,
    );
  }
}
