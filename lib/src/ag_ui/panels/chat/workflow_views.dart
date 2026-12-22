import '../../../graph/graph_controls.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../client/app_client/domain/workflow_graph_models.dart';
import 'chat_controller.dart';
import 'execution_statuses_controller.dart';
import 'team_appearance.dart';
import 'team_layouts.dart';
import 'team_views.dart';
import 'workflow_graph_layout.dart';

/// Status and node colors for [AgUiWorkflowGraph]. Override to retheme — same idea as [AgUiTeamPalette].
class AgUiWorkflowPalette {
  const AgUiWorkflowPalette({
    this.working = const Color(0xFF2563EB),
    this.waiting = const Color(0xFFF5A524),
    this.done = const Color(0xFF10B981),
    this.failed = const Color(0xFFDC2626),
    this.node = const Color(0xFF64748B),
  });
  final Color working;
  final Color waiting;
  final Color done;
  final Color failed;

  /// What a step wears without a group: a type of step has no color, the ring says what it's currently DOING.
  final Color node;

  Color statusColor(WorkflowStepStatus? status) => switch (status) {
    WorkflowStepStatus.working => working,
    WorkflowStepStatus.waiting => waiting,
    WorkflowStepStatus.done => done,
    WorkflowStepStatus.failed => failed,
    null => const Color(0x00000000),
  };
}

/// Text for a node's status, shared by the widget's tooltips and screen-reader labels.
String workflowStepStatusText(WorkflowStepStatus? status) => switch (status) {
  WorkflowStepStatus.working => 'in progress',
  WorkflowStepStatus.waiting => 'waiting on you',
  WorkflowStepStatus.done => 'done',
  WorkflowStepStatus.failed => 'failed',
  null => 'not reached yet',
};

IconData _kindIcon(WorkflowNodeKind kind) => switch (kind) {
  WorkflowNodeKind.start => Icons.play_arrow,
  WorkflowNodeKind.decision => Icons.call_split,
  WorkflowNodeKind.human => Icons.chat_bubble,
  WorkflowNodeKind.ai => Icons.memory,
  WorkflowNodeKind.end => Icons.check,
  WorkflowNodeKind.action => Icons.settings,
};

const _nodeRadius = 20.0;
const _labelMax = 18;

/// How much of the diagram (in [workflow_graph_layout.dart]'s own layout units, i.e. [colGap])
/// stays in view once the camera focuses a node — about one neighbor's worth on either side, not
/// the whole diagram. The zoom level that achieves that depends on how sprawling this particular
/// workflow's layout is, so it's computed from the layout's own width, not a constant.
const _focusSpan = 360.0;
const _minScale = 0.4;
const _maxScale = 6.0;

/// How the camera of an [AgUiWorkflowGraph] behaves.
///
/// [follow] opens on the start node at a readable scale and glides to whichever node is running (right for a live run, or for a
/// Template played in a catalog). The frame is then a viewer of its own: it fills the size its parent gives it, or is 16:9 (never
/// under 240 logical pixels high) when the height is unbounded, and the drawing is clipped by that frame only. [fit] keeps the whole
/// diagram in view and never moves by itself.
enum AgUiWorkflowCamera { follow, fit }

/// A Workflow's node graph as a flow diagram — same live-status idea as [AgUiTeamGraph] (driven
/// by [ChatController], lights up as the run reaches each node) but for a Workflow's actual node
/// graph instead of a Team's member constellation: circles left-to-right, one per node, linked by
/// the workflow's real execution-flow edges (a decision node's branches carry their condition's
/// label, same as the workflow editor). The camera opens centered on the start node and glides to
/// follow whichever node is currently running — dragging or zooming by hand takes over until the
/// "Recenter" button hands control back. Mirrors the React SDK's `WorkflowGraph` exactly.
class AgUiWorkflowGraph extends StatefulWidget {
  const AgUiWorkflowGraph({
    super.key,
    this.controller,
    required this.structure,
    this.statusSource,
    this.statuses,
    this.interactive = true,
    this.camera = AgUiWorkflowCamera.follow,
    this.palette = const AgUiWorkflowPalette(),
    this.onNodeSelected,
    this.selectedNodeId,
    this.measures,
    this.controls,
  });

  /// The buttons over the graph (fit, zoom in, zoom out) drawn by the app, at its bottom left, in place of the graph's own button.
  /// Only while [interactive]. Null: the graph's own.
  final AgUiGraphControls? controls;

  /// What to read on the steps, by node id. See [AgUiGraphMeasure].
  final Map<String, AgUiGraphMeasure>? measures;

  /// Called when a node is clicked or tapped. With it, nodes show a pointer and can be selected; without it the diagram
  /// is a picture. Dragging the diagram is not a selection.
  final ValueChanged<WorkflowGraphNode>? onNodeSelected;

  /// The id of the node shown as selected (a ring and its name in the accent color). The app owns the selection: it sets
  /// this from [onNodeSelected], or from its own list.
  final String? selectedNodeId;

  /// The chat the diagram follows. Optional: without it (and without a [statusSource]) the diagram shows [statuses], or a still picture.
  final ChatController? controller;

  /// Node statuses to show, by node id — for a picture driven by the app (a catalog's autoplay) rather than by a run.
  /// Wins over [statusSource] and [controller].
  final Map<String, WorkflowStepStatus>? statuses;

  /// Whether the visitor can drag and zoom. Turn it off for a picture on a page that scrolls.
  final bool interactive;

  /// [AgUiWorkflowCamera.follow] glides to the running node; [AgUiWorkflowCamera.fit] keeps the whole diagram in view.
  final AgUiWorkflowCamera camera;

  /// Where node statuses come from — an [ExecutionStatusesController] reading the execution's own
  /// status API (right on a fresh run, after a reconnect and when reopening an old execution). When
  /// omitted the graph falls back to what [controller] has seen on the stream ([ChatController.stepStatuses]),
  /// which is empty for anything that happened before this screen was open.
  final ExecutionStatusesController? statusSource;

  /// The workflow's flow structure — from `client.entities.fetchWorkflowGraph(workflowId)`.
  final WorkflowGraphStructure structure;
  final AgUiWorkflowPalette palette;

  @override
  State<AgUiWorkflowGraph> createState() => _AgUiWorkflowGraphState();
}

class _AgUiWorkflowGraphState extends State<AgUiWorkflowGraph>
    with TickerProviderStateMixin {
  final TransformationController _view = TransformationController();
  late final AnimationController _flow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  AnimationController? _followAnim;

  late WorkflowLayout _layout;
  Size _viewportSize = Size.zero;
  bool _following = true;
  String? _lastActive;
  String? _seenActive;
  bool _didInitialFocus = false;

  @override
  void initState() {
    super.initState();
    _layout = layoutWorkflowGraph(widget.structure);
    widget.controller?.addListener(_onControllerChanged);
    widget.statusSource?.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(AgUiWorkflowGraph oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onControllerChanged);
      widget.controller?.addListener(_onControllerChanged);
    }
    if (oldWidget.statusSource != widget.statusSource) {
      oldWidget.statusSource?.removeListener(_onControllerChanged);
      widget.statusSource?.addListener(_onControllerChanged);
    }
    if (oldWidget.statuses != widget.statuses) _onControllerChanged();
    if (oldWidget.camera != widget.camera) _didInitialFocus = false;
    if (oldWidget.structure != widget.structure) {
      _layout = layoutWorkflowGraph(widget.structure);
      _didInitialFocus = false;
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onControllerChanged);
    widget.statusSource?.removeListener(_onControllerChanged);
    _view.dispose();
    _flow.dispose();
    _blink.dispose();
    _followAnim?.dispose();
    super.dispose();
  }

  Map<String, WorkflowStepStatus> get _stepStatuses => widget.statuses ?? widget.statusSource?.nodeStatuses ?? widget.controller?.stepStatuses ?? const {};

  String _truncate(String text) =>
      text.length > _labelMax ? '${text.substring(0, _labelMax - 1)}…' : text;

  /// The node the camera should be looking at: whichever is currently working (or, failing
  /// that, waiting on the user) — or, once it's done and nothing new has started yet, wherever
  /// that last one was, so the view holds steady between two steps instead of snapping back to
  /// the start. Before anything has run at all, that's the entry node.
  String? _activeNodeId() {
    final statuses = _stepStatuses;
    String? working;
    String? waiting;
    for (final n in widget.structure.nodes) {
      final s = statuses[n.id];
      if (s == WorkflowStepStatus.working) {
        working = n.id;
        break;
      }
      if (s == WorkflowStepStatus.waiting) waiting ??= n.id;
    }
    final found = working ?? waiting;
    if (found != null) _lastActive = found;
    return found ??
        _lastActive ??
        widget.structure.entryNodeId ??
        (widget.structure.nodes.isNotEmpty
            ? widget.structure.nodes.first.id
            : null);
  }

  void _onControllerChanged() {
    final working = _stepStatuses.containsValue(
      WorkflowStepStatus.working,
    );
    if (working && !_flow.isAnimating) {
      _flow.repeat();
      _blink.repeat(reverse: true);
    } else if (!working && _flow.isAnimating) {
      _flow
        ..stop()
        ..value = 0;
      _blink
        ..stop()
        ..value = 0;
    }
    final active = _activeNodeId();
    if (widget.camera == AgUiWorkflowCamera.follow && _following && active != null && active != _seenActive) {
      _seenActive = active;
      _focusOn(active, animate: true);
    }
    setState(() {});
  }

  double _focusScale() =>
      _layout.width > 0
          ? (_layout.width / _focusSpan).clamp(_minScale, _maxScale)
          : 1.0;

  Matrix4 _matrixFor(Offset point, double scale) {
    final tx = _viewportSize.width / 2 - point.dx * scale;
    final ty = _viewportSize.height / 2 - point.dy * scale;
    return Matrix4.identity()
      ..translateByDouble(tx, ty, 0, 1)
      ..scaleByDouble(scale, scale, scale, 1);
  }

  // A long workflow goes below the scale of a hand zoom: all of it is in view, whatever its length.
  double get _fitScale => math.min(_viewportSize.width / _layout.width, _viewportSize.height / _layout.height).clamp(0.05, _maxScale);

  /// Zoomed by [factor] about the middle of the view, within the scales a hand can reach.
  void _zoomBy(double factor) {
    if (_viewportSize == Size.zero) return;
    _following = false;
    final min = widget.camera == AgUiWorkflowCamera.fit ? math.min(_minScale, _fitScale) : _minScale;
    _view.value = agUiZoomedAbout(_view.value, factor, Offset(_viewportSize.width / 2, _viewportSize.height / 2), min: min, max: _maxScale);
  }

  /// The whole diagram in view, centered.
  void _fitAll() {
    if (_viewportSize == Size.zero) return;
    final k = _fitScale;
    _view.value = Matrix4.identity()
      ..translateByDouble((_viewportSize.width - _layout.width * k) / 2, (_viewportSize.height - _layout.height * k) / 2, 0, 1)
      ..scaleByDouble(k, k, k, 1);
  }

  void _focusOn(String nodeId, {required bool animate}) {
    final at = _layout.positions[nodeId];
    if (at == null || _viewportSize == Size.zero) return;
    final target = _matrixFor(at, _focusScale());
    if (!animate) {
      _view.value = target;
      return;
    }
    _followAnim?.dispose();
    final begin = _view.value.clone();
    final controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    final curved = CurvedAnimation(parent: controller, curve: Curves.easeOutCubic);
    curved.addListener(() {
      _view.value = _lerpMatrix(begin, target, curved.value);
    });
    _followAnim = controller;
    controller.forward();
  }

  static Matrix4 _lerpMatrix(Matrix4 a, Matrix4 b, double t) {
    final sa = a.getMaxScaleOnAxis();
    final sb = b.getMaxScaleOnAxis();
    final s = sa + (sb - sa) * t;
    final ta = Offset(a.storage[12], a.storage[13]);
    final tb = Offset(b.storage[12], b.storage[13]);
    final tr = Offset.lerp(ta, tb, t)!;
    return Matrix4.identity()
      ..translateByDouble(tr.dx, tr.dy, 0, 1)
      ..scaleByDouble(s, s, s, 1);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, outer) {
        final width = outer.hasBoundedWidth
            ? outer.maxWidth
            : _layout.width + 80;
        // In follow the frame is a viewer, not the shape of the diagram: the height the parent gives, else 16:9 (240 at least).
        final height = outer.hasBoundedHeight
            ? outer.maxHeight
            : widget.camera == AgUiWorkflowCamera.follow
                ? math.max(240.0, width * 9 / 16)
                : _layout.height + 80;
        _viewportSize = Size(width, height);

        if (!_didInitialFocus) {
          _didInitialFocus = true;
          final active = _activeNodeId();
          _seenActive = active;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            if (widget.camera == AgUiWorkflowCamera.fit) {
              _fitAll();
            } else if (active != null) {
              // The opening is not a glide: it is the picture seen first, and the one a still image keeps.
              _focusOn(active, animate: false);
            }
          });
        }

        return SizedBox(
          width: width,
          height: height,
          child: Stack(
            children: [
              // A picture of its own: what moves around it (a chat at work beside it) does not paint all of it again.
              Positioned.fill(
                child: RepaintBoundary(
                child: InteractiveViewer(
                  transformationController: _view,
                  minScale: widget.camera == AgUiWorkflowCamera.fit ? math.min(_minScale, _fitScale) : _minScale,
                  maxScale: _maxScale,
                  constrained: false,
                  boundaryMargin: const EdgeInsets.all(double.infinity),
                  panEnabled: widget.interactive,
                  scaleEnabled: widget.interactive,
                  onInteractionStart: (_) => _following = false,
                  child: SizedBox(
                    width: math.max(_layout.width, 1),
                    height: math.max(_layout.height, 1),
                    child: ListenableBuilder(
                      listenable: Listenable.merge([if (widget.controller != null) widget.controller!, if (widget.statusSource != null) widget.statusSource!, _flow, _blink]),
                      builder: (context, _) {
                        final statuses = _stepStatuses;
                        return Stack(
                          clipBehavior: Clip.none,
                          children: [
                            if (widget.measures == null) Positioned.fill(child: CustomPaint(painter: _GroupsPainter(structure: widget.structure, layout: _layout))),
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _EdgePainter(
                                  structure: widget.structure,
                                  layout: _layout,
                                  statuses: statuses,
                                  palette: widget.palette,
                                  flow: _flow.value,
                                  mutedColor: scheme.outline,
                                  bgColor: scheme.surface,
                                ),
                              ),
                            ),
                            for (final n in widget.structure.nodes)
                              if (_layout.positions[n.id] case final at?)
                                _node(context, scheme, n, at, statuses[n.id]),
                          ],
                        );
                      },
                    ),
                  ),
                ),
                ),
              ),
              // The app's buttons, or the graph's own way back.
              if (widget.interactive && widget.controls != null)
                Positioned(
                  left: 12,
                  bottom: 12,
                  child: widget.controls!(
                    context,
                    AgUiGraphView(
                      fit: () {
                        _following = false;
                        _fitAll();
                      },
                      zoomIn: () => _zoomBy(1.2),
                      zoomOut: () => _zoomBy(1 / 1.2),
                    ),
                  ),
                )
              else if (widget.interactive)
              Positioned(
                top: 6,
                right: 6,
                child: _RecenterButton(
                  onPressed: () {
                    if (widget.camera == AgUiWorkflowCamera.fit) {
                      _fitAll();
                      return;
                    }
                    _following = true;
                    final active = _activeNodeId();
                    if (active != null) _focusOn(active, animate: true);
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _node(
    BuildContext context,
    ColorScheme scheme,
    WorkflowGraphNode n,
    Offset at,
    WorkflowStepStatus? status,
  ) {
    final idle = status == null;
    final selected = widget.selectedNodeId != null && widget.selectedNodeId == n.id;
    final measure = widget.measures?[n.id];
    final nodeColor = measure?.color ?? (widget.measures != null ? widget.palette.node : _groupColorsOf(widget.structure)[agUiTeamGroupKey(n.group)] ?? widget.palette.node);
    // A status ring says more than a selection ring: the selected node at work keeps its status color.
    final ringColor = idle ? (selected ? scheme.primary : null) : widget.palette.statusColor(status);
    final onSelected = widget.onNodeSelected;
    const size = _nodeRadius * 2;
    Widget pickable(Widget child) => onSelected == null
        ? child
        : MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => onSelected(n), child: child),
          );
    return Positioned(
      left: at.dx - size / 2 - 10,
      top: at.dy - size / 2,
      width: size + 20,
      child: pickable(Tooltip(
        message: '${n.displayName} — ${workflowStepStatusText(status)}',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Opacity(
              opacity: idle
                  ? (selected || measure != null ? 1 : 0.62)
                  : (status == WorkflowStepStatus.working ? 1 - 0.45 * _blink.value : 1),
              child: SizedBox(
                width: size + 8,
                height: size + 8,
                child: CustomPaint(
                  painter: _NodeCirclePainter(
                    fill: scheme.surfaceContainerLow,
                    border: nodeColor,
                    ring: ringColor,
                  ),
                  child: Center(
                    child: Icon(_kindIcon(n.kind), size: size * 0.55, color: nodeColor),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _truncate(n.displayName),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 9, color: selected ? scheme.primary : null, fontWeight: selected ? FontWeight.w700 : null),
            ),
            if (measure != null) Text(measure.label, maxLines: 1, style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 9, color: measure.color, fontWeight: FontWeight.w700)),
          ],
        ),
      )),
    );
  }
}

class _RecenterButton extends StatelessWidget {
  const _RecenterButton({required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: 'Recenter on the active step',
      child: Material(
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onPressed,
          child: SizedBox(
            width: 28,
            height: 28,
            child: Icon(Icons.center_focus_strong, size: 18, color: scheme.onSurfaceVariant),
          ),
        ),
      ),
    );
  }
}

/// The color of each group of a workflow, by group key: the one chosen, or the default.
Map<String, Color> _groupColorsOf(WorkflowGraphStructure structure) => agUiTeamGroupColors(
      structure.nodes.map((n) => n.group),
      custom: {
        for (final e in structure.groupColors.entries)
          if (agUiParseHexColor(e.value) case final color?) e.key: color,
      },
    );

/// The groups of a workflow, drawn as in a team: a soft zone behind the steps of each, in its color, that never passes over the
/// other steps, and its name.
class _GroupsPainter extends CustomPainter {
  const _GroupsPainter({required this.structure, required this.layout});

  final WorkflowGraphStructure structure;
  final WorkflowLayout layout;

  @override
  void paint(Canvas canvas, Size size) {
    for (final MapEntry(:key, value: color) in _groupColorsOf(structure).entries) {
      final own = [for (final n in structure.nodes) if (agUiTeamGroupKey(n.group) == key && layout.positions[n.id] != null) n];
      if (own.isEmpty) continue;
      final points = [for (final n in own) layout.positions[n.id]!];
      final obstacles = [
        for (final n in structure.nodes)
          if (agUiTeamGroupKey(n.group) != key && layout.positions[n.id] != null) ZoneObstacle(Rect.fromCircle(center: layout.positions[n.id]!, radius: _nodeRadius)),
      ];
      agUiDrawGroupZone(canvas, zoneShape(points, obstacles), color, 1, organic: false);
      // The name sits just above the first step of the group, however far the others go.
      final first = points.reduce((a, b) => b.dx < a.dx ? b : a);
      final left = first.dx - _nodeRadius;
      final top = first.dy - _nodeRadius - 16;
      final name = TextPainter(
        text: TextSpan(text: own.first.group!.toUpperCase(), style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.7)),
        textDirection: TextDirection.ltr,
      )
        ..layout()
        ..paint(canvas, Offset(left, math.max(top, 2)));
      name.dispose();
    }
  }

  @override
  bool shouldRepaint(_GroupsPainter old) => !identical(old.structure, structure) || !identical(old.layout, layout);
}

class _NodeCirclePainter extends CustomPainter {
  const _NodeCirclePainter({required this.fill, required this.border, this.ring});
  final Color fill;
  final Color border;
  final Color? ring;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 5;
    canvas.drawCircle(center, radius, Paint()..color = fill);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = border,
    );
    if (ring != null) {
      canvas.drawCircle(
        center,
        radius + 3.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = ring!,
      );
    }
  }

  @override
  bool shouldRepaint(_NodeCirclePainter old) =>
      old.fill != fill || old.border != border || old.ring != ring;
}

/// Draws the diagram's connectors: faint and dotted until the run reaches their source node,
/// solid once done, animated (a moving dash) while their source node is actively running — same
/// idea as `_BranchPainter` in `team_views.dart`. A branch condition's label (e.g. "Yes"/"No")
/// is drawn at the curve's midpoint, clear of the link itself.
class _EdgePainter extends CustomPainter {
  _EdgePainter({
    required this.structure,
    required this.layout,
    required this.statuses,
    required this.palette,
    required this.flow,
    required this.mutedColor,
    required this.bgColor,
  });

  final WorkflowGraphStructure structure;
  final WorkflowLayout layout;
  final Map<String, WorkflowStepStatus> statuses;
  final AgUiWorkflowPalette palette;
  final double flow;
  final Color mutedColor;
  final Color bgColor;

  // What a link is made of, kept with the layout it belongs to. On the web a Path lives in the memory of the renderer until the
  // garbage collector of the page runs, which nothing there hurries: one Path per dot of every link at every paint filled those
  // 2 GB in minutes, and the page died with them (`Aborted()`). So each shape is made once.
  static final _shapes = Expando<Map<String, Path>>();

  static Path _shape(WorkflowLayout layout, String key, Path Function() make) => (_shapes[layout] ??= {}).putIfAbsent(key, make);

  /// How many positions a moving dash goes through: few enough to keep them all, enough to look smooth.
  static const _phases = 16;

  static Path _dashes(Path path, double dash, double gap, double flow) {
    final out = Path();
    for (final metric in path.computeMetrics()) {
      var travelled = -flow * (dash + gap) * 2;
      while (travelled < metric.length) {
        final start = math.max(travelled, 0.0);
        final end = math.min(travelled + dash, metric.length);
        if (end > start) out.addPath(metric.extractPath(start, end), Offset.zero);
        travelled += dash + gap;
      }
    }
    return out;
  }

  void _dashed(Canvas canvas, String key, Path path, Paint paint, double dash, double gap, double flow) {
    final phase = (flow * _phases).floor() % _phases;
    canvas.drawPath(_shape(layout, '$key|$dash|$phase', () => _dashes(path, dash, gap, phase / _phases)), paint);
  }

  void _label(Canvas canvas, Offset a, Offset b, String text, bool loop) {
    final mx = (a.dx + b.dx) / 2;
    final my = loop ? math.max(a.dy, b.dy) + 54 : (a.dy + b.dy) / 2;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: mutedColor),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final w = painter.width + 14;
    const h = 18.0;
    final rect = Rect.fromCenter(center: Offset(mx, my), width: w, height: h);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(9));
    canvas.drawRRect(rrect, Paint()..color = bgColor);
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = mutedColor,
    );
    painter.paint(canvas, Offset(mx - painter.width / 2, my - painter.height / 2));
    painter.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final e in structure.edges) {
      final a = layout.positions[e.from];
      final b = layout.positions[e.to];
      if (a == null || b == null) continue;
      final isBack = layout.backEdges.contains(edgeKey(e.from, e.to));
      final from = Offset(a.dx + _nodeRadius, a.dy);
      final to = Offset(b.dx - _nodeRadius, b.dy);
      final key = edgeKey(e.from, e.to);
      final path = _shape(layout, key, () => isBack ? loopCurve(a, b) : flowCurve(from, to));

      final sFrom = statuses[e.from];
      final sTo = statuses[e.to];
      final status =
          (sFrom == WorkflowStepStatus.done || sFrom == WorkflowStepStatus.waiting)
              ? sTo
              : (sFrom == WorkflowStepStatus.working ? WorkflowStepStatus.working : null);

      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      switch (status) {
        case WorkflowStepStatus.working:
          paint
            ..color = palette.working
            ..strokeWidth = 2.4;
          _dashed(canvas, key, path, paint, 6, 4, flow);
        case WorkflowStepStatus.failed:
          paint
            ..color = palette.failed
            ..strokeWidth = 2;
          canvas.drawPath(path, paint);
        case WorkflowStepStatus.done:
        case WorkflowStepStatus.waiting:
          paint
            ..color = palette.done
            ..strokeWidth = 2;
          canvas.drawPath(path, paint);
        case null:
          paint
            ..color = mutedColor.withValues(alpha: 0.8)
            ..strokeWidth = 1.5;
          _dashed(canvas, key, path, paint, 1.5, 4, 0);
      }

      if (e.label != null) _label(canvas, from, to, e.label!, isBack);
    }
  }

  @override
  bool shouldRepaint(_EdgePainter old) =>
      old.statuses != statuses || old.flow != flow || old.layout != layout;
}
