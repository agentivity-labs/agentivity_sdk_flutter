import 'package:flutter/widgets.dart';

/// What the buttons over a graph can do to its view: fit all of it, zoom in, zoom out (about the middle of the view).
class AgUiGraphView {
  const AgUiGraphView({required this.fit, required this.zoomIn, required this.zoomOut});

  final VoidCallback fit;
  final VoidCallback zoomIn;
  final VoidCallback zoomOut;
}

/// The buttons an app puts over a graph that can be moved and zoomed, in place of the graph's own: the app draws them as its other
/// canvases' (a Studio's toolbar), the graph places them at its bottom left.
typedef AgUiGraphControls = Widget Function(BuildContext context, AgUiGraphView view);

/// [view] zoomed by [factor] about [focal] (a point of the view), its scale kept between [min] and [max].
Matrix4 agUiZoomedAbout(Matrix4 view, double factor, Offset focal, {required double min, required double max}) {
  final current = view.getMaxScaleOnAxis();
  if (current <= 0) return view;
  final k = (current * factor).clamp(min, max) / current;
  return Matrix4.identity()
    ..translateByDouble(focal.dx, focal.dy, 0, 1)
    ..scaleByDouble(k, k, k, 1)
    ..translateByDouble(-focal.dx, -focal.dy, 0, 1)
    ..multiply(view);
}
