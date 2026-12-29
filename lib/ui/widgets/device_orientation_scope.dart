import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Ensures all screens, sheets, dialogs, and snackbars follow upside-down
/// (`portraitDown`) orientation even on Face ID iPhones where UIKit suppresses
/// native window rotation for `UIInterfaceOrientationPortraitUpsideDown`.
///
/// On Android and non-Face-ID iOS devices that rotate natively, this is a no-op.
class UpsideDownOrientationAdapter extends StatefulWidget {
  const UpsideDownOrientationAdapter({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  State<UpsideDownOrientationAdapter> createState() =>
      _UpsideDownOrientationAdapterState();
}

class _UpsideDownOrientationAdapterState
    extends State<UpsideDownOrientationAdapter> {
  static const EventChannel _orientationEvents =
      EventChannel('com.neizshya.vintagecamera/orientation');
  static const MethodChannel _metadataChannel =
      MethodChannel('com.neizshya.vintagecamera/metadata');

  StreamSubscription<dynamic>? _subscription;
  String _physicalOrientation = 'portraitUp';

  @override
  void initState() {
    super.initState();
    if (Platform.isIOS) {
      _loadInitialOrientation();
      _subscription = _orientationEvents.receiveBroadcastStream().listen(
        (event) {
          if (event is String && event != _physicalOrientation && mounted) {
            setState(() => _physicalOrientation = event);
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
      if (value != null && value != _physicalOrientation && mounted) {
        setState(() => _physicalOrientation = value);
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
    final shouldFlip = Platform.isIOS &&
        _physicalOrientation == 'portraitDown' &&
        MediaQuery.orientationOf(context) == Orientation.portrait;

    if (!shouldFlip) {
      return widget.child;
    }

    final mq = MediaQuery.of(context);
    EdgeInsets swapEdges(EdgeInsets e) => EdgeInsets.fromLTRB(
          e.right,
          e.bottom,
          e.left,
          e.top,
        );

    return RotatedBox(
      quarterTurns: 2,
      child: MediaQuery(
        data: mq.copyWith(
          padding: swapEdges(mq.padding),
          viewPadding: swapEdges(mq.viewPadding),
          viewInsets: swapEdges(mq.viewInsets),
        ),
        child: widget.child,
      ),
    );
  }
}
