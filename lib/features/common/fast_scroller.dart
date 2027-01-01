import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../app/theme.dart';

/// A handle on the right of a long list that can be dragged straight to any
/// point, top to bottom. It shows while scrolling and hides again after.
class FastScroller extends StatefulWidget {
  const FastScroller({
    required this.child,
    this.topInset = 8,
    this.bottomInset = 8,
    super.key,
  });

  static const handleKey = ValueKey('fast-scroll-handle');

  final Widget child;
  final double topInset;
  final double bottomInset;

  @override
  State<FastScroller> createState() => _FastScrollerState();
}

class _FastScrollerState extends State<FastScroller> {
  static const _handleHeight = 56.0;
  static const _handleWidth = 32.0;

  ScrollPosition? _position;
  Timer? _hideTimer;
  double _fraction = 0;
  double _dragFraction = 0;
  bool _long = false;
  bool _visible = false;
  bool _dragging = false;

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _update(VoidCallback change) {
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(change);
      });
    } else {
      setState(change);
    }
  }

  void _read(ScrollMetrics metrics, BuildContext? source, bool moved) {
    if (source != null && source.mounted) {
      _position = Scrollable.maybeOf(source)?.position;
    }
    final range = metrics.maxScrollExtent - metrics.minScrollExtent;
    _update(() {
      // Short lists do not need a handle.
      _long = range > metrics.viewportDimension;
      if (!_dragging && range > 0) {
        _fraction = ((metrics.pixels - metrics.minScrollExtent) / range).clamp(
          0.0,
          1.0,
        );
      }
      if (moved) _visible = true;
    });
    if (moved && !_dragging) _hideLater();
  }

  void _hideLater() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _visible = false);
    });
  }

  void _drag(double delta, double travel) {
    final position = _position;
    if (position == null || travel <= 0) return;
    _dragFraction = (_dragFraction + delta / travel).clamp(0.0, 1.0);
    setState(() => _fraction = _dragFraction);
    position.jumpTo(
      position.minScrollExtent +
          _dragFraction *
              (position.maxScrollExtent - position.minScrollExtent),
    );
  }

  void _endDrag() {
    setState(() => _dragging = false);
    _hideLater();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final travel =
          constraints.maxHeight -
          widget.topInset -
          widget.bottomInset -
          _handleHeight;
      final show = _long && travel > _handleHeight && (_visible || _dragging);
      return Stack(
        fit: StackFit.expand,
        children: [
          NotificationListener<ScrollMetricsNotification>(
            onNotification: (notification) {
              if (notification.depth == 0 &&
                  notification.metrics.axis == Axis.vertical) {
                _read(notification.metrics, notification.context, false);
              }
              return false;
            },
            child: NotificationListener<ScrollUpdateNotification>(
              onNotification: (notification) {
                if (notification.depth == 0 &&
                    notification.metrics.axis == Axis.vertical) {
                  _read(notification.metrics, notification.context, true);
                }
                return false;
              },
              child: widget.child,
            ),
          ),
          if (show)
            Positioned(
              right: 4,
              top: widget.topInset + travel * _fraction,
              width: _handleWidth,
              height: _handleHeight,
              child: Semantics(
                label: 'Drag to scroll',
                child: GestureDetector(
                  key: FastScroller.handleKey,
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: (_) {
                    _hideTimer?.cancel();
                    _dragFraction = _fraction;
                    setState(() => _dragging = true);
                  },
                  onVerticalDragUpdate: (details) =>
                      _drag(details.delta.dy, travel),
                  onVerticalDragEnd: (_) => _endDrag(),
                  onVerticalDragCancel: _endDrag,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: _dragging
                          ? Theme.of(context).colorScheme.primary
                          : SpotifinColors.controlFill,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: SpotifinColors.textMuted),
                    ),
                    child: Icon(
                      Icons.unfold_more_rounded,
                      color: _dragging
                          ? Theme.of(context).colorScheme.onPrimary
                          : SpotifinColors.text,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
