import '../../../graph/graph_controls.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../client/app_client/domain/team_definition_models.dart';
import '../../../icons/icon_ref.dart';
import 'chat_controller.dart';
import 'execution_statuses_controller.dart';
import 'member_avatar.dart';
import 'pixel_picture.dart';
import 'team_appearance.dart';
import 'team_layouts.dart';
import 'team_topology.dart';

export 'team_layouts.dart' show AgUiTeamZoneLook;

/// A member of the Team being shown by [AgUiTeamRoster] / [AgUiTeamGraph]. [memberEntityId] must match
/// the id the backend reports on `STEP_STARTED`/`STEP_FINISHED`.
class AgUiTeamMember {
  const AgUiTeamMember({
    required this.memberEntityId,
    required this.displayName,
    this.label,
    this.icon,
    this.imageUrl,
    this.group,
    this.groupColor,
    this.topology,
  });
  final String memberEntityId;
  final String displayName;

  /// The portrait of the member's agent, team or workflow, a whole address; drawn before its icon.
  final String? imageUrl;

  /// The icon of the member's agent, team or workflow (an [IconRef] into the platform's icon catalog). Drawn when the app's own
  /// avatar resolver has nothing for this member and it has no portrait; without either, a picture drawn from its id.
  final IconRef? icon;

  /// The group the team editor put this member in; members of a group are drawn together and share a color.
  final String? group;

  /// The color the team editor chose for this member's group; null = the default color.
  final Color? groupColor;

  /// The shape of the whole team, set by [AgUiTeamStructureMembers.toTeamMembers] on every member so [AgUiTeamGraph] can draw the
  /// right layout from the members alone. An app that builds its members by hand can pass `topology` to [AgUiTeamGraph] instead.
  final AgUiTeamTopology? topology;

  /// Short caption under the member in [AgUiTeamGraph]; defaults to [displayName] without its trailing role word
  /// ("Flight Specialist" → "Flight"), truncated to fit.
  final String? label;

  AgUiChatMember get asChatMember =>
      AgUiChatMember(memberEntityId: memberEntityId, displayName: displayName);
}

Map<String, Color> _colorOverrides(List<AgUiTeamMember> members) =>
    agUiGroupColorOverrides(
      members.map((m) => (group: m.group, groupColor: m.groupColor)),
    );

/// A team's saved definition, ready for [AgUiTeamRoster] / [AgUiTeamGraph]: one [AgUiTeamMember] per member, with the
/// icon and group the team editor set.
extension AgUiTeamStructureMembers on TeamStructure {
  List<AgUiTeamMember> toTeamMembers() {
    final topology = agUiTeamTopology(this);
    return [
      for (final m in members)
        AgUiTeamMember(
          memberEntityId: m.memberEntityId,
          displayName: m.displayName ?? m.memberEntityId,
          icon: m.icon,
          imageUrl: m.portraitUrl,
          group: m.group,
          groupColor: agUiParseHexColor(groupColors[agUiTeamGroupKey(m.group)]),
          topology: topology,
        ),
    ];
  }

  /// The id to pass as `hubMemberId` — the manager of a manager-led team, otherwise null.
  String? get hubMemberEntityId => manager?.memberEntityId;
}

/// An avatar resolver for chat speaker labels and the active-member indicator, drawing each member with the icon and
/// group color the team editor gave it — so a chat, a roster and a graph show the same member the same way. Pass it
/// as `resolveMemberAvatar`; [fallback] answers first for a member the app wants to draw differently (an image).
AgUiMemberAvatar? Function(AgUiChatMember) agUiTeamAvatarResolver(
  List<AgUiTeamMember> members, {
  AgUiMemberAvatar? Function(AgUiChatMember member)? fallback,
}) {
  final groupColors = agUiTeamGroupColors(
    members.map((m) => m.group),
    custom: _colorOverrides(members),
  );
  final byId = {for (final m in members) m.memberEntityId: m};
  return (chatMember) {
    final resolved = fallback?.call(chatMember);
    final member = byId[chatMember.memberEntityId];
    if (member == null) return resolved;
    return AgUiMemberAvatar(
      imageUrl: resolved?.imageUrl ?? (resolved?.emoji == null && resolved?.icon == null ? member.imageUrl : null),
      emoji: resolved?.emoji,
      icon: resolved?.icon ?? member.icon,
      color: resolved?.color ?? groupColors[agUiTeamGroupKey(member.group)],
      initials: resolved?.initials,
      seed: resolved?.seed ?? member.memberEntityId,
    );
  };
}

/// The avatar resolver for one team member: the app's own answer first (an image or emoji it chose), then the icon and
/// group color the team editor gave the member, so a team drawn from its saved definition needs no app-side mapping.
AgUiMemberAvatar? Function(AgUiChatMember) agUiMemberAvatarFor(
  AgUiTeamMember member,
  Color? groupColor,
  AgUiMemberAvatar? Function(AgUiChatMember member)? resolver,
) {
  return (chatMember) {
    final resolved = resolver?.call(chatMember);
    return AgUiMemberAvatar(
      imageUrl: resolved?.imageUrl ?? (resolved?.emoji == null && resolved?.icon == null ? member.imageUrl : null),
      emoji: resolved?.emoji,
      icon: resolved?.icon ?? member.icon,
      color: resolved?.color ?? groupColor,
      initials: resolved?.initials,
      seed: resolved?.seed ?? member.memberEntityId,
    );
  };
}

/// Colors for each [TeamMemberStatus] (and for a member that has not been needed yet).
class AgUiTeamPalette {
  const AgUiTeamPalette({
    this.working = const Color(0xFF2563EB),
    this.waiting = const Color(0xFFF5A524),
    this.done = const Color(0xFF10B981),
    this.failed = const Color(0xFFDC2626),
    this.idle = const Color(0xFFCBD5E1),
  });
  final Color working;
  final Color waiting;
  final Color done;
  final Color failed;
  final Color idle;

  Color of(TeamMemberStatus? status) => switch (status) {
    TeamMemberStatus.working => working,
    TeamMemberStatus.waiting => waiting,
    TeamMemberStatus.done => done,
    TeamMemberStatus.failed => failed,
    null => idle,
  };
}

const _roleWords = {'specialist', 'agent', 'advisor', 'assistant'};

/// A member's name without the generic role word it usually ends with — "Flight Specialist" → "Flight",
/// "On-Trip Assistant" → "On-Trip".
String agUiTeamMemberShortName(String displayName) {
  final words = displayName.trim().split(RegExp(r'\s+'));
  return words.length > 1 && _roleWords.contains(words.last.toLowerCase())
      ? words.sublist(0, words.length - 1).join(' ')
      : displayName.trim();
}

/// Text for a member's status, shared by both widgets' tooltips and screen-reader labels.
String teamMemberStatusText(TeamMemberStatus? status) => switch (status) {
  TeamMemberStatus.working => 'working now',
  TeamMemberStatus.waiting => 'waiting for your answer',
  TeamMemberStatus.done => 'done',
  TeamMemberStatus.failed => 'failed',
  null => 'not needed yet',
};

/// A compact strip of the whole Team — one avatar per member, showing who is working now, who is waiting
/// on the user, who is done and who has not been needed yet. Driven by [ChatController.memberStatuses];
/// optional and independent of [AgUiChatDiscussion], so it can sit anywhere. Small enough for a phone width.
class AgUiTeamRoster extends StatelessWidget {
  const AgUiTeamRoster({
    super.key,
    required this.controller,
    required this.members,
    this.resolveMemberAvatar,
    this.palette = const AgUiTeamPalette(),
    this.avatarSize = 28,
    this.statusSource,
  });

  final ChatController controller;
  /// Where member statuses come from — an [ExecutionStatusesController] reading the execution's own inspector (right on a
  /// fresh run, after a reconnect and when reopening an old execution). When omitted it falls back to what [controller]
  /// has seen on the stream ([ChatController.memberStatuses]), which is empty for anything that happened before this
  /// screen was open.
  final ExecutionStatusesController? statusSource;


  /// Every member of the Team, in the order to show them.
  final List<AgUiTeamMember> members;
  final AgUiMemberAvatar? Function(AgUiChatMember member)? resolveMemberAvatar;
  final AgUiTeamPalette palette;
  final double avatarSize;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, if (statusSource != null) statusSource!]),
      builder: (context, _) {
        final statuses = statusSource?.memberStatuses ?? controller.memberStatuses;
        final groupColors = agUiTeamGroupColors(
          members.map((m) => m.group),
          custom: _colorOverrides(members),
        );
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          child: Row(
            children: [
              for (final member in members)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _RosterMember(
                    member: member,
                    status: statuses[member.memberEntityId],
                    resolver: agUiMemberAvatarFor(
                      member,
                      groupColors[agUiTeamGroupKey(member.group)],
                      resolveMemberAvatar,
                    ),
                    palette: palette,
                    size: avatarSize,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _RosterMember extends StatelessWidget {
  const _RosterMember({
    required this.member,
    required this.status,
    required this.resolver,
    required this.palette,
    required this.size,
  });

  final AgUiTeamMember member;
  final TeamMemberStatus? status;
  final AgUiMemberAvatar? Function(AgUiChatMember member)? resolver;
  final AgUiTeamPalette palette;
  final double size;

  @override
  Widget build(BuildContext context) {
    final text = teamMemberStatusText(status);
    final ring =
        status == TeamMemberStatus.working
            ? palette.working
            : Colors.transparent;
    return Semantics(
      label: '${member.displayName}, $text',
      excludeSemantics: true,
      child: Tooltip(
        message: '${member.displayName} — $text',
        child: Opacity(
          opacity: status == null ? 0.4 : 1.0,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: ring, width: 2),
                ),
                child: MemberAvatarWidget(
                  member: member.asChatMember,
                  resolver: resolver,
                  size: size - 4,
                ),
              ),
              if (status != null)
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: palette.of(status),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Theme.of(context).colorScheme.surface,
                        width: 2,
                      ),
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

/// What a measure says of a member or a step: a short text under its name and its color on one scale. With measures, a graph
/// is read for them: the groups step back, and what has no measure stays neutral.
class AgUiGraphMeasure {
  const AgUiGraphMeasure({required this.label, required this.color});

  final String label;
  final Color color;
}

/// The whole Team as a constellation: an optional hub in the middle, one branch per group (named, in its color) and every
/// member a small hexagon with its icon and its name underneath. Each member is lit by its live status — working now
/// (animated link), waiting on the user, done (the path already taken is drawn in full), or not needed yet (a faint dotted link).
/// Driven by [ChatController.memberStatuses]; optional and independent of [AgUiChatDiscussion].
class AgUiTeamGraph extends StatefulWidget {
  const AgUiTeamGraph({
    super.key,
    this.controller,
    required this.members,
    this.hubMemberId,
    this.resolveMemberAvatar,
    this.palette = const AgUiTeamPalette(),
    this.restingColors = false,
    this.statusSource,
    this.topology,
    this.statuses,
    this.interactive = true,
    this.onMemberSelected,
    this.selectedMemberId,
    this.zoneLook = AgUiTeamZoneLook.organic,
    this.measures,
    this.controls,
  });

  /// The buttons over the graph (fit, zoom in, zoom out) drawn by the app, at its bottom left, in place of the graph's own button.
  /// Only while [interactive]. Null: the graph's own.
  final AgUiGraphControls? controls;

  /// What to read on the members, by `memberEntityId`. See [AgUiGraphMeasure].
  final Map<String, AgUiGraphMeasure>? measures;

  /// How the zone behind a group is drawn: soft melted shapes ([AgUiTeamZoneLook.organic], the default) or plain discs and
  /// bands ([AgUiTeamZoneLook.bands], cheaper to draw). Either way a zone never passes over what is not its own.
  final AgUiTeamZoneLook zoneLook;

  /// Called when a member is clicked or tapped. With it, members show a pointer and can be selected; without it the graph
  /// is a picture. Dragging the graph is not a selection.
  final ValueChanged<AgUiTeamMember>? onMemberSelected;

  /// The `memberEntityId` of the member shown as selected (a ring and its name in the accent color). The app owns the
  /// selection: it sets this from [onMemberSelected], or from its own list.
  final String? selectedMemberId;

  /// The chat the graph follows. Optional: without it (and without a [statusSource]) the graph shows [statuses], or a still picture.
  final ChatController? controller;

  /// Member statuses to show, by `memberEntityId` — for a picture driven by the app (a catalog's autoplay) rather than by a run.
  /// Wins over [statusSource] and [controller].
  final Map<String, TeamMemberStatus>? statuses;

  /// Whether the visitor can drag and zoom. Turn it off for a picture on a page that scrolls.
  final bool interactive;

  /// Where member statuses come from — an [ExecutionStatusesController] reading the execution's own inspector (right on a
  /// fresh run, after a reconnect and when reopening an old execution). When omitted it falls back to what [controller]
  /// has seen on the stream ([ChatController.memberStatuses]), which is empty for anything that happened before this
  /// screen was open.
  final ExecutionStatusesController? statusSource;

  final List<AgUiTeamMember> members;

  /// The shape of the team. Defaults to the one carried by [members] ([AgUiTeamStructureMembers.toTeamMembers]); a manager-led
  /// team, or one of unknown shape, is drawn as a constellation around its hub.
  final AgUiTeamTopology? topology;

  /// Show the members in their group colors while nothing is running (a still picture of the team). By default they are
  /// switched off and light up as the run needs them.
  final bool restingColors;

  /// The coordinating member (a manager), drawn in the middle and linked to every group. Omit to draw the groups around a neutral center.
  final String? hubMemberId;
  final AgUiMemberAvatar? Function(AgUiChatMember member)? resolveMemberAvatar;
  final AgUiTeamPalette palette;

  @override
  State<AgUiTeamGraph> createState() => _AgUiTeamGraphState();
}

class _AgUiTeamGraphState extends State<AgUiTeamGraph>
    with TickerProviderStateMixin {
  // Same design space as the React graph, so both SDKs lay a Team out identically.
  static const _width = 400.0;
  static const _height = 380.0;
  /// How far past the ring a group's badge stands, in design units: beyond its members and their names.
  static const _badgeBeyond = 50.0;
  /// How wide a name may be, in design units: two closer side by side would touch.
  static const _nameRoom = 80.0;
  static const _nodeRadius = 13.0;
  static const _hubRadius = 21.0;
  static const _labelMax = 16;

  /// A box taller than this many times its width is a side panel.
  static const _tallBox = 1.4;

  /// The width, in design units, a tall narrow box is laid out in — three captions side by side, one design unit per pixel.
  static const _narrowWidth = 280.0;

  final TransformationController _view = TransformationController();

  // The member at work breathes: a ring around it grows and fades, and comes back (as in Team Studio).
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  late final AnimationController _flow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_syncAnimation);
    widget.statusSource?.addListener(_syncAnimation);
    _syncAnimation();
  }

  @override
  void didUpdateWidget(AgUiTeamGraph oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_syncAnimation);
      widget.controller?.addListener(_syncAnimation);
    }
    if (oldWidget.statusSource != widget.statusSource) {
      oldWidget.statusSource?.removeListener(_syncAnimation);
      widget.statusSource?.addListener(_syncAnimation);
    }
    if (oldWidget.statuses != widget.statuses) _syncAnimation();
    _syncAnimation();
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_syncAnimation);
    widget.statusSource?.removeListener(_syncAnimation);
    _view.dispose();
    _blink.dispose();
    _flow.dispose();
    super.dispose();
  }

  Map<String, TeamMemberStatus> get _memberStatuses => widget.statuses ?? widget.statusSource?.memberStatuses ?? widget.controller?.memberStatuses ?? const {};

  // The link animation only runs while someone is actually working.
  void _syncAnimation() {
    final working = _memberStatuses.containsValue(
      TeamMemberStatus.working,
    );
    if (working && !_flow.isAnimating) {
      _flow.repeat();
      _blink.repeat(reverse: true);
    } else if (!working && _flow.isAnimating) {
      _flow.stop();
      _blink
        ..stop()
        ..value = 0;
    }
  }

  String _truncate(String text) =>
      text.length > _labelMax ? '${text.substring(0, _labelMax - 1)}…' : text;

  /// The drawing space for a box of [width] × [height] pixels: elements keep the size they have at the design size, scaled by
  /// the tighter of the two dimensions, and the ring is a true circle as large as the tighter side allows, centered in the box
  /// (never an oval stretched to the wider side). Mirrors the React graph.
  static _Frame _frameFor(double width, double height) {
    final fitted = math.min(width / _width, height / _height);
    // A tall, narrow box (a side panel) would make everything tiny that way, so there the scale follows the width — down to
    // [_narrowWidth] units across — and the extra height is left to the layout.
    final scale = height > width * _tallBox ? math.max(fitted, math.min(1.0, width / _narrowWidth)) : fitted;
    final w = math.min(width / scale, 1200.0);
    final h = math.min(height / scale, 1200.0);
    // A circle: as wide as it is high, whatever the shape of the box.
    final ring = math.min(math.max(w / 2 - 48, 100.0), math.max(h / 2 - 58, 85.0));
    final ringX = ring;
    final ringY = ring;
    return _Frame(
      scale: scale,
      width: w,
      height: h,
      center: Offset(w / 2, h / 2),
      ringX: ringX,
      ringY: ringY,
    );
  }

  static Offset _onRing(_Frame frame, double angle, [double scale = 1]) =>
      frame.center +
      Offset(
        frame.ringX * scale * math.cos(angle),
        frame.ringY * scale * math.sin(angle),
      );

  /// Lays the members out as a constellation: each group gets an angular sector of the ring in proportion to its size and its
  /// members spread across the sector, each linked to the hub itself (never to an empty point on the way). Its badge stands
  /// outside the ring, past its members. Mirrors the React graph.
  static List<_Branch> _layout(List<AgUiTeamMember> others, _Frame frame) {
    final units = <List<AgUiTeamMember>>[];
    for (final member in others) {
      final key = agUiTeamGroupKey(member.group);
      if (key != null &&
          units.isNotEmpty &&
          agUiTeamGroupKey(units.last.first.group) == key) {
        units.last.add(member);
      } else {
        units.add([member]);
      }
    }
    final total = math.max(others.length, 1);
    var cursor = -math.pi / 2;
    final branches = <_Branch>[];
    for (final unit in units) {
      final key = agUiTeamGroupKey(unit.first.group);
      final sector = 2 * math.pi * unit.length / total;
      final middle = cursor + sector / 2;
      final badge = key == null ? null : _onRing(frame, middle) + Offset.fromDirection(middle, _badgeBeyond);
      final placed = <_Placed>[];
      for (var i = 0; i < unit.length; i++) {
        final angle = cursor + sector * (i + 0.5) / unit.length;
        placed.add(_Placed(unit[i], _onRing(frame, angle), angle));
      }
      branches.add(
        _Branch(
          key: key,
          name: key == null ? null : unit.first.group!.trim(),
          badge: badge,
          angle: middle,
          members: placed,
        ),
      );
      cursor += sector;
    }
    return _namesApart(branches);
  }

  /// Every member stays on the ring; its name moves instead. A name goes outside the ring (above a member of the upper half,
  /// below one of the lower half), and goes to the other side of its member when it would touch its neighbour's name.
  static List<_Branch> _namesApart(List<_Branch> branches) {
    final all = [for (final b in branches) ...b.members];
    final above = [for (final p in all) math.sin(p.angle) < 0];
    for (var i = 1; i < all.length; i++) {
      final gap = all[i].at - all[i - 1].at;
      if (above[i] == above[i - 1] && gap.dx.abs() < _nameRoom && gap.dy.abs() < _nodeRadius * 2) above[i] = !above[i];
    }
    var i = 0;
    return [
      for (final b in branches)
        _Branch(key: b.key, name: b.name, badge: b.badge, angle: b.angle, members: [for (final p in b.members) _Placed(p.member, p.at, p.angle, labelAbove: above[i++])]),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final members = widget.members;
    final groupColors = agUiTeamGroupColors(
      members.map((m) => m.group),
      custom: _colorOverrides(members),
    );
    final hub =
        widget.hubMemberId == null
            ? null
            : members
                .where((m) => m.memberEntityId == widget.hubMemberId)
                .firstOrNull;
    final others = agUiOrderByGroup(
      members.where((m) => m != hub),
      (m) => m.group,
    );

    return LayoutBuilder(
      builder: (context, outer) {
        // The graph fills a box whose height is fixed (a SizedBox, an Expanded); otherwise the width decides, at the design
        // aspect ratio.
        final fills = outer.hasTightHeight && outer.maxHeight > 40;
        final width = outer.maxWidth;
        final height = fills ? outer.maxHeight : width * _height / _width;
        final frame = _frameFor(width, height);
        final scale = frame.scale;
        final branches = _layout(others, frame);

        // Every topology but the manager-led one has its own layout; the manager-led one (and a team of unknown shape) keeps
        // the constellation.
        final topology =
            widget.topology ??
            members.map((m) => m.topology).whereType<AgUiTeamTopology>().firstOrNull;
        final byId = {for (final m in members) m.memberEntityId: m};
        TeamScene? scene;
        var sceneGroups = const <SceneGroup>[];
        if (topology != null && topology.kind != AgUiTeamTopologyKind.managerLed) {
          final sceneFrame = SceneFrame(
            width: frame.width,
            height: frame.height,
            center: frame.center,
            ringX: frame.ringX,
            ringY: frame.ringY,
          );
          // A chain keeps the order of the team; every other layout draws a group as one arc / one block.
          final ordered =
              topology.kind == AgUiTeamTopologyKind.sequential
                  ? members
                  : agUiOrderByGroup(members, (m) => m.group);
          scene = sceneFor(
            topology.kind,
            [for (final m in ordered) m.memberEntityId],
            topology.links,
            sceneFrame,
            (id) => agUiTeamGroupKey(byId[id]?.group),
          );
          // In a chain the order is the team's, so a group split by another is drawn once per run of consecutive members.
          final runs = <String, String>{};
          if (topology.kind == AgUiTeamTopologyKind.sequential) {
            String? previous;
            var run = 0;
            for (final m in members) {
              final key = agUiTeamGroupKey(m.group);
              if (key != previous) run++;
              previous = key;
              if (key != null) runs[m.memberEntityId] = '$key#$run';
            }
          }
          sceneGroups = groupsFor(scene!, (id) {
            final member = byId[id];
            final key = agUiTeamGroupKey(member?.group);
            return key == null ? null : (key: runs[id] ?? key, name: member!.group!.trim());
          }, sceneFrame);
        }

        Widget node(
          AgUiTeamMember member,
          Offset at,
          double radius,
          TeamMemberStatus? status,
          bool resting, {
          int? order,
          bool labelAbove = false,
        }) {
          final hexSize = radius * 2 * scale * 1.18;
          final boxSize = hexSize + 10;
          final label = _truncate(
            member.label ?? agUiTeamMemberShortName(member.displayName),
          );
          final selected = widget.selectedMemberId != null && widget.selectedMemberId == member.memberEntityId;
          final accentColor = Theme.of(context).colorScheme.primary;
          final measure = widget.measures?[member.memberEntityId];
          final hex = _TeamHexNode(
            avatar: resolveMemberAvatar(
              member.asChatMember,
              agUiMemberAvatarFor(
                member,
                groupColors[agUiTeamGroupKey(member.group)],
                widget.resolveMemberAvatar,
              ),
            ),
            size: hexSize,
            off: widget.measures != null || (status == null && !resting),
            breath: status == TeamMemberStatus.working ? Curves.easeInOut.transform(_blink.value) : null,
            // A status says more than the selection: the selected member at work keeps its status color.
            ringColor: measure?.color ?? (status == null ? (selected ? accentColor : null) : widget.palette.of(status)),
            order: order,
            scale: scale,
          );
          final caption = Opacity(
            opacity: status == null && !resting ? 0.5 : 1.0,
            child: Text(
              label,
              maxLines: 1,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontSize: 8.5 * scale,
                color: selected ? accentColor : null,
                fontWeight: selected ? FontWeight.w700 : null,
              ),
            ),
          );
          final figure = measure == null ? null : Text(measure.label, maxLines: 1, textAlign: TextAlign.center, style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 9 * scale, color: measure.color, fontWeight: FontWeight.w700));
          final onSelected = widget.onMemberSelected;
          final picture = Semantics(
            label: '${member.displayName}, ${teamMemberStatusText(status)}',
            excludeSemantics: true,
            child: Tooltip(
              message:
                  '${member.displayName} — ${teamMemberStatusText(status)}',
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children:
                    labelAbove
                        ? [if (figure != null) figure, caption, const SizedBox(height: 1), hex]
                        : [hex, const SizedBox(height: 1), caption, if (figure != null) figure],
              ),
            ),
          );
          final body =
              onSelected == null
                  ? picture
                  : MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelected(member),
                      child: picture,
                    ),
                  );
          // The name grows with the graph: at a fixed width it would be cut once the graph is large.
          final double nameWidth = 80.0 * math.max(1.0, scale);
          // A name above the member is anchored by its bottom edge, so the hexagon stays centered on `at` whatever the name's height.
          return labelAbove
              ? Positioned(
                left: at.dx * scale - nameWidth / 2,
                bottom: height - (at.dy * scale + boxSize / 2),
                width: nameWidth,
                child: body,
              )
              : Positioned(
                left: at.dx * scale - nameWidth / 2,
                top: at.dy * scale - boxSize / 2,
                width: nameWidth,
                child: body,
              );
        }

        // The zones follow the team and the frame, never the run: computed here, once per layout.
        final List<_Zone> zones;
        if (scene != null) {
          zones = [
            for (final group in sceneGroups)
              // A group split by another in a chain is drawn once per run (key `group#run`); the color is the group's.
              if (groupColors[group.key.replaceAll(RegExp(r'#\d+$'), '')] case final color?) (shape: group.zone, color: color),
          ];
        } else {
          zones = _branchZones(branches, hasHub: hub != null, hubGroupKey: agUiTeamGroupKey(hub?.group), center: frame.center, colors: groupColors);
        }

        return SizedBox(
          width: width,
          height: height,
          child: Stack(
            children: [
              // Drag (mouse or one finger) to move, wheel or pinch to zoom. A picture of its own: what moves around it does not
              // paint all of it again.
              Positioned.fill(
                child: RepaintBoundary(
                child: InteractiveViewer(
                  transformationController: _view,
                  panEnabled: widget.interactive,
                  scaleEnabled: widget.interactive,
                  minScale: 0.5,
                  maxScale: 6,
                  boundaryMargin: const EdgeInsets.all(double.infinity),
                  child: SizedBox(
                    width: width,
                    height: height,
                    child: ListenableBuilder(
                      listenable: Listenable.merge([
                        if (widget.controller != null) widget.controller!,
                        if (widget.statusSource != null) widget.statusSource!,
                        _flow,
                        _blink,
                      ]),
                      builder: (context, _) {
                        final statuses = _memberStatuses;
                        final running = statuses.isNotEmpty;
                        // Nothing runs and the graph was asked for a still, colored picture of the team.
                        final resting = widget.restingColors && !running;
                        return Stack(
                          children: [
                            Positioned.fill(
                              child: RepaintBoundary(child: CustomPaint(painter: _ZonesPainter(zones: widget.measures == null ? zones : const [], scale: scale, look: widget.zoneLook))),
                            ),
                            Positioned.fill(
                              child: CustomPaint(
                                painter:
                                    scene != null
                                        ? _ScenePainter(
                                          scene: scene,
                                          groups: sceneGroups,
                                          members: byId,
                                          statuses: statuses,
                                          colors: groupColors,
                                          palette: widget.palette,
                                          running: !resting,
                                          flow: _flow.value,
                                          scale: scale,
                                          labelColor:
                                              Theme.of(
                                                context,
                                              ).colorScheme.onSurface,
                                          haloColor:
                                              Theme.of(
                                                context,
                                              ).colorScheme.surface,
                                        )
                                        : _BranchPainter(
                                          branches: branches,
                                          hasHub: hub != null,
                                          hubGroupKey: agUiTeamGroupKey(hub?.group),
                                          hubGroupName: hub?.group?.trim(),
                                          statuses: statuses,
                                          colors: groupColors,
                                          running: !resting,
                                          flow: _flow.value,
                                          scale: scale,
                                          center: frame.center,
                                          labelColor:
                                              Theme.of(
                                                context,
                                              ).colorScheme.onSurface,
                                          haloColor:
                                              Theme.of(
                                                context,
                                              ).colorScheme.surface,
                                        ),
                              ),
                            ),
                            ...(scene != null
                                ? [
                                  for (final placed in scene.members)
                                    if (byId[placed.id] case final member?)
                                      node(
                                        member,
                                        placed.at,
                                        _nodeRadius,
                                        statuses[placed.id],
                                        resting,
                                        order: placed.order,
                                        labelAbove: placed.labelAbove,
                                      ),
                                ]
                                : [
                                  for (final branch in branches)
                                    for (final placed in branch.members)
                                      node(
                                        placed.member,
                                        placed.at,
                                        _nodeRadius,
                                        statuses[placed.member.memberEntityId],
                                        resting,
                                        labelAbove: placed.labelAbove,
                                      ),
                                  if (hub != null)
                                    node(
                                      hub,
                                      frame.center,
                                      _hubRadius,
                                      statuses[hub.memberEntityId],
                                      resting,
                                    ),
                                ]),
                          ],
                        );
                      },
                    ),
                  ),
                ),
                ),
              ),
              // The way back to the fitted view: the app's buttons, or the graph's own.
              if (widget.interactive && widget.controls != null)
                Positioned(
                  left: 12,
                  bottom: 12,
                  child: widget.controls!(
                    context,
                    AgUiGraphView(
                      fit: () => _view.value = Matrix4.identity(),
                      zoomIn: () => _view.value = agUiZoomedAbout(_view.value, 1.2, Offset(width / 2, height / 2), min: 0.5, max: 6),
                      zoomOut: () => _view.value = agUiZoomedAbout(_view.value, 1 / 1.2, Offset(width / 2, height / 2), min: 0.5, max: 6),
                    ),
                  ),
                )
              else if (widget.interactive)
                Positioned(
                  top: 6,
                  right: 6,
                  child: _FitButton(
                    onPressed: () => _view.value = Matrix4.identity(),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// A small button that puts the graph back to the fitted view.
class _FitButton extends StatelessWidget {
  const _FitButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: 'Fit to view',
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
            child: Icon(
              Icons.fit_screen,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

/// The drawing space of an [AgUiTeamGraph]: the scale from design units to pixels, the center, and the ring's radii.
class _Frame {
  const _Frame({
    required this.scale,
    required this.width,
    required this.height,
    required this.center,
    required this.ringX,
    required this.ringY,
  });

  final double scale;

  /// The drawing space in design units.
  final double width;
  final double height;
  final Offset center;
  final double ringX;
  final double ringY;
}

class _Placed {
  const _Placed(this.member, this.at, this.angle, {this.labelAbove = false});

  final AgUiTeamMember member;
  final Offset at;

  /// Its name above it rather than below.
  final bool labelAbove;

  /// Its direction from the center, in radians: its link comes to it that way.
  final double angle;
}

class _Branch {
  const _Branch({
    required this.key,
    required this.name,
    required this.badge,
    required this.angle,
    required this.members,
  });

  final String? key;

  /// The group's name as written by the team editor.
  final String? name;
  /// Where the group's badge is set: outside the ring, past its members.
  final Offset? badge;

  /// Direction of the group's middle from the center, in radians: its links leave the hub that way.
  final double angle;
  final List<_Placed> members;
}

// ── Drawing helpers shared by the constellation and the other topologies ─────────────────────────────────────────────────

/// A curve from [a] to [b], bent sideways by [bend] × its length — every link of the graph is one.
Path _curvePath(Offset a, Offset b, double bend) {
  final control = _controlPoint(a, b, bend);
  return Path()
    ..moveTo(a.dx, a.dy)
    ..quadraticBezierTo(control.dx, control.dy, b.dx, b.dy);
}

/// The links of a group from the hub at [center] to its members ([at], [angle] their direction from the center), around the
/// group's way [groupAngle]: one trunk from the hub, one arc around the hub inside the members, joined to the trunk by a rounded
/// corner on each side that has members, then from the arc a branch with a rounded corner to each member. The trunk and the arc
/// ([shared], null when there is none) are drawn once; [branches] has one path per member, in their order. A member alone is
/// linked straight.
({Path? shared, List<Path> branches}) _groupLinks(Offset center, List<({Offset at, double angle})> members, double groupAngle) {
  if (members.length == 1) {
    final at = members.single.at;
    return (shared: null, branches: [Path()..moveTo(center.dx, center.dy)..lineTo(at.dx, at.dy)]);
  }
  final ring = members.fold<double>(0, (sum, m) => sum + (m.at - center).distance) / members.length;
  final arc = ring * 0.58;
  final onTrunk = ring * 0.09 / arc * 0.5;
  final turns = [for (final m in members) _turnOf(m.angle - groupAngle)];
  final lowest = turns.reduce(math.min);
  final highest = turns.reduce(math.max);
  final mid = groupAngle + (lowest + highest) / 2;
  // A corner takes at most half the way to the nearest member off the trunk, so the trunk's corner and the member's meet.
  final offTrunk = [for (final t in turns) if ((t - (lowest + highest) / 2).abs() >= onTrunk) (t - (lowest + highest) / 2).abs()];
  final cornerTurn = math.min(onTrunk * 2, offTrunk.isEmpty ? onTrunk * 2 : offTrunk.reduce(math.min) / 2);
  final corner = cornerTurn * arc;
  Offset on(double radius, double angle) => center + Offset.fromDirection(angle, radius);
  final trunkEnd = on(arc - corner, mid);
  final rect = Rect.fromCircle(center: center, radius: arc);
  final shared = Path()
    ..moveTo(center.dx, center.dy)
    ..lineTo(trunkEnd.dx, trunkEnd.dy);
  for (final side in const [-1.0, 1.0]) {
    final far = (side < 0 ? lowest : highest) - (lowest + highest) / 2;
    if (side * far < onTrunk) continue;
    final turnIn = on(arc, mid), leaves = on(arc, mid + side * cornerTurn);
    var sweep = far - 2 * side * cornerTurn;
    if (side * sweep < 0) sweep = 0;
    shared
      ..moveTo(trunkEnd.dx, trunkEnd.dy)
      ..quadraticBezierTo(turnIn.dx, turnIn.dy, leaves.dx, leaves.dy)
      ..arcTo(rect, mid + side * cornerTurn, sweep, false);
  }
  final branches = <Path>[];
  for (var i = 0; i < members.length; i++) {
    final at = members[i].at;
    final angle = groupAngle + turns[i];
    final offMid = angle - mid;
    if (offMid.abs() < onTrunk) {
      branches.add(Path()..moveTo(trunkEnd.dx, trunkEnd.dy)..lineTo(at.dx, at.dy));
      continue;
    }
    final side = offMid.sign;
    final from = on(arc, angle - side * cornerTurn), bend = on(arc, angle), out = on(arc + corner, angle);
    branches.add(Path()
      ..moveTo(from.dx, from.dy)
      ..quadraticBezierTo(bend.dx, bend.dy, out.dx, out.dy)
      ..lineTo(at.dx, at.dy));
  }
  return (shared: shared, branches: branches);
}

/// [angle] brought between -pi and pi.
double _turnOf(double angle) => math.atan2(math.sin(angle), math.cos(angle));

/// How the trunk and the arc of a group are drawn: as its liveliest member (working, then waiting, then finished).
TeamMemberStatus? _sharedStatus(Iterable<TeamMemberStatus?> statuses) {
  for (final status in const [TeamMemberStatus.working, TeamMemberStatus.waiting, TeamMemberStatus.done, TeamMemberStatus.failed]) {
    if (statuses.contains(status)) return status;
  }
  return null;
}

Offset _controlPoint(Offset a, Offset b, double bend) {
  final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
  return Offset(mid.dx - (b.dy - a.dy) * bend, mid.dy + (b.dx - a.dx) * bend);
}

/// A small triangle at [tip], pointing the way the curve arrives there (from its control point).
Path _arrowHead(Offset tip, Offset control, double size) {
  final d = tip - control;
  final length = d.distance == 0 ? 1.0 : d.distance;
  final ux = d.dx / length;
  final uy = d.dy / length;
  final base = Offset(tip.dx - ux * size, tip.dy - uy * size);
  final wing = Offset(-uy * size * 0.55, ux * size * 0.55);
  return Path()
    ..moveTo(tip.dx, tip.dy)
    ..lineTo(base.dx + wing.dx, base.dy + wing.dy)
    ..lineTo(base.dx - wing.dx, base.dy - wing.dy)
    ..close();
}

// Dashes march along the curve toward the working member.
void _dashedPath(Canvas canvas, Path path, Paint paint, double dash, double gap, double flow) {
  for (final metric in path.computeMetrics()) {
    var travelled = -flow * (dash + gap) * 2;
    while (travelled < metric.length) {
      final start = math.max(travelled, 0.0);
      final end = math.min(travelled + dash, metric.length);
      if (end > start) canvas.drawPath(metric.extractPath(start, end), paint);
      travelled += dash + gap;
    }
  }
}

/// A link in its branch's color: faint and dotted once a run has started and its member is not in it, solid when done,
/// animated while working; before any run ([running] false) every link is solid, as a plain picture of the team.
void _drawLink(
  Canvas canvas,
  Path path,
  Color color,
  TeamMemberStatus? status, {
  required bool running,
  required double scale,
  required double flow,
  required Color background,
}) {
  // A link is solid: its shade is mixed with the background once, so links that cross or join do not darken each other.
  Color shade(double alpha) => Color.alphaBlend(color.withValues(alpha: color.a * alpha), background);
  final paint =
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
  if (!running) {
    paint
      ..color = shade(0.6)
      ..strokeWidth = 1.5 * scale;
    canvas.drawPath(path, paint);
    return;
  }
  switch (status) {
    case TeamMemberStatus.working:
      paint
        ..color = shade(1)
        ..strokeWidth = 2.4 * scale;
      _dashedPath(canvas, path, paint, 6 * scale, 4 * scale, flow);
    case TeamMemberStatus.done:
    case TeamMemberStatus.failed:
      paint
        ..color = shade(1)
        ..strokeWidth = 1.8 * scale;
      canvas.drawPath(path, paint);
    case TeamMemberStatus.waiting:
      paint
        ..color = shade(0.75)
        ..strokeWidth = 1.8 * scale;
      canvas.drawPath(path, paint);
    case null:
      paint
        ..color = shade(0.35)
        ..strokeWidth = 1.0 * scale;
      _dashedPath(canvas, path, paint, 1.5 * scale, 4 * scale, 0);
  }
}

/// A zone to draw: its shape (in design units) and the color of its group.
typedef _Zone = ({ZoneShape shape, Color color});

/// The zones of a constellation: one per group of the branches, the hub being a member of its group like anyone else
/// (alone in it, it gets a zone of its own).
List<_Zone> _branchZones(List<_Branch> branches, {required bool hasHub, required String? hubGroupKey, required Offset center, required Map<String, Color> colors}) {
  final zones = <_Zone>[];
  final hubAlone = hasHub && hubGroupKey != null && !branches.any((b) => b.key == hubGroupKey);
  if (hubAlone) {
    final color = colors[hubGroupKey];
    if (color != null) zones.add((shape: zoneShape([center], const []).withRadius(21 + 13), color: color));
  }
  for (final branch in branches) {
    final color = colors[branch.key];
    if (color == null) continue;
    final withHub = hasHub && hubGroupKey != null && branch.key == hubGroupKey;
    // Everything that is not this group: the members of the other branches, and the hub with its name.
    final obstacles = [
      for (final other in branches)
        if (!identical(other, branch))
          for (final p in other.members) ...memberObstacles(p.at),
      if (hasHub && !withHub) ...memberObstacles(center, radius: 21),
    ];
    // A hub of this group is one of its points.
    zones.add((shape: zoneShape([if (withHub) center, for (final p in branch.members) p.at], obstacles), color: color));
  }
  return zones;
}

/// Draws the soft zones behind the groups, under everything else. It is a painter of its own, behind a repaint boundary:
/// the zones change with the team and the frame, not with the run, so the links can animate over them without the zones
/// (and their melt) being drawn again.
class _ZonesPainter extends CustomPainter {
  const _ZonesPainter({required this.zones, required this.scale, required this.look});

  final List<_Zone> zones;
  final double scale;
  final AgUiTeamZoneLook look;

  @override
  void paint(Canvas canvas, Size size) {
    for (final zone in zones) {
      agUiDrawGroupZone(canvas, zone.shape, zone.color, scale, organic: look == AgUiTeamZoneLook.organic);
    }
  }

  @override
  bool shouldRepaint(_ZonesPainter old) => !identical(old.zones, zones) || old.scale != scale || old.look != look;
}

/// The soft zone behind a group (in design units), drawn as one flat shape however its parts overlap.
///
/// As bands: a disc on each member and a band along each link, or the whole area between the members when it is free.
/// Organic: the free areas between neighbours, a disc on each member and the shortest bands that tie them, melted into one
/// soft shape — blurred, then cut back to a clean edge, so corners round off and the hollow between two bands fills in like
/// a drop.
void agUiDrawGroupZone(Canvas canvas, ZoneShape zone, Color color, double scale, {required bool organic}) {
  final px = [for (final p in zone.points) p * scale];
  if (px.isEmpty) return;
  final width = zoneHalfWidth * 2 * scale;
  final solid = Paint()..color = color.withValues(alpha: 1);
  final band =
      Paint()
        ..color = color.withValues(alpha: 1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

  Path closed(List<Offset> points) {
    final path = Path()..moveTo(points.first.dx * scale, points.first.dy * scale);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx * scale, point.dy * scale);
    }
    return path..close();
  }

  void discs() {
    for (final point in px) {
      canvas.drawCircle(point, zone.radius != null ? zone.radius! * scale : width / 2, solid);
    }
  }

  // One layer, faded as a whole: parts that cross do not darken each other.
  canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, color.a * 0.11));
  if (organic) {
    // The melt: a blur, then alpha pushed back to all-or-nothing (alpha x 22 - 10, as the React SDK's filter does). Two
    // layers, one per effect, each with a plain paint: composing a color filter into an image filter is not accepted by
    // every renderer (the web one refuses it, and the zones were then not painted at all).
    final sigma = 9 * scale;
    canvas.saveLayer(null, Paint()..colorFilter = const ColorFilter.matrix(<double>[1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 22, -2550]));
    canvas.saveLayer(null, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.decal));
    for (final area in zone.areas) {
      final path = closed(area);
      canvas.drawPath(path, solid);
      canvas.drawPath(path, band);
    }
    discs();
    for (final (a, b) in zone.ties) {
      canvas.drawLine(a * scale, b * scale, band);
    }
    canvas.restore();
    canvas.restore();
  } else if (zone.filled) {
    final path = closed(zone.points);
    canvas.drawPath(path, solid);
    canvas.drawPath(path, band);
  } else {
    discs();
    for (final (a, b) in zone.links) {
      canvas.drawLine(a * scale, b * scale, band);
    }
  }
  canvas.restore();
}

/// A group's badge — a pill with its color, its name in capitals and its size. [centerFor] gives the pill's center (in pixels)
/// from its width; [width] forces that width (in pixels) instead of measuring the text.
void _drawPill(
  Canvas canvas, {
  required String name,
  required int count,
  required Color color,
  required double scale,
  required Color labelColor,
  required Color haloColor,
  required Offset Function(double width) centerFor,
  double? width,
}) {
  TextPainter text(String value, Color textColor, FontWeight weight) =>
      TextPainter(
        text: TextSpan(
          text: value,
          style: TextStyle(
            fontSize: 8.5 * scale,
            fontWeight: weight,
            letterSpacing: 8.5 * scale * 0.14,
            color: textColor,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

  final label = text(name.toUpperCase(), color, FontWeight.w700);
  final countText = text('$count', labelColor.withValues(alpha: 0.5), FontWeight.w500);
  final height = 15.0 * scale;
  final pillWidth =
      width ??
      9 * scale + 7 * scale + label.width + 8 * scale + countText.width + 8 * scale;
  final centerPoint = centerFor(pillWidth);
  final rect = RRect.fromRectAndRadius(
    Rect.fromCenter(center: centerPoint, width: pillWidth, height: height),
    Radius.circular(height / 2),
  );
  canvas.drawRRect(rect, Paint()..color = haloColor);
  canvas.drawRRect(
    rect,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = scale
      ..color = color.withValues(alpha: 0.55),
  );
  final left = rect.left;
  canvas.drawCircle(Offset(left + 9 * scale, centerPoint.dy), 2.4 * scale, Paint()..color = color);
  label.paint(canvas, Offset(left + 16 * scale, centerPoint.dy - label.height / 2));
  countText.paint(canvas, Offset(rect.right - 8 * scale - countText.width, centerPoint.dy - countText.height / 2));
  label.dispose();
  countText.dispose();
}

/// Draws the constellation's links and group names. A link is drawn in its branch's color: faint and dotted
/// once a run has started and its member is not in it, solid when done, animated while working; before any run every link is
/// solid, as a plain picture of the team.
class _BranchPainter extends CustomPainter {
  _BranchPainter({
    required this.branches,
    required this.hasHub,
    required this.statuses,
    required this.colors,
    required this.running,
    required this.flow,
    required this.scale,
    required this.center,
    required this.labelColor,
    required this.haloColor,
    this.hubGroupKey,
    this.hubGroupName,
  });

  final List<_Branch> branches;
  final bool hasHub;

  /// The group of the hub, when it has one: its key (as in [colors]) and its name as written.
  final String? hubGroupKey;
  final String? hubGroupName;
  final Map<String, TeamMemberStatus> statuses;
  final Map<String, Color> colors;
  final bool running;
  final double flow;
  final double scale;
  final Offset center;
  final Color labelColor;
  final Color haloColor;

  void _link(Canvas canvas, Path path, Color color, TeamMemberStatus? status) =>
      _drawLink(canvas, path, color, status, running: running, scale: scale, flow: flow, background: haloColor);

  @override
  void paint(Canvas canvas, Size size) {
    // The zones are drawn underneath by [_ZonesPainter]. The hub alone in its group still gets its badge here.
    final hubAlone = hasHub && hubGroupKey != null && !branches.any((b) => b.key == hubGroupKey);
    for (final branch in branches) {
      final color = colors[branch.key] ?? labelColor.withValues(alpha: 0.5);
      // A group's links leave the hub as one trunk, open into one arc, then branch to each member; a member alone is linked
      // straight.
      if (hasHub) {
        final links = _groupLinks(center * scale, [for (final p in branch.members) (at: p.at * scale, angle: p.angle)], branch.angle);
        if (links.shared case final shared?) _link(canvas, shared, color, _sharedStatus([for (final p in branch.members) statuses[p.member.memberEntityId]]));
        for (var i = 0; i < branch.members.length; i++) {
          _link(canvas, links.branches[i], color, statuses[branch.members[i].member.memberEntityId]);
        }
      }
      if (branch.name != null && branch.badge != null) _label(canvas, branch, color, size);
    }
    if (hubAlone && hubGroupName != null) {
      final color = colors[hubGroupKey] ?? labelColor.withValues(alpha: 0.5);
      _drawPill(
        canvas,
        name: hubGroupName!,
        count: 1,
        color: color,
        scale: scale,
        labelColor: labelColor,
        haloColor: haloColor,
        centerFor: (width) => hubBadgeCenter(center, 21, width / scale, [for (final b in branches) b.angle]) * scale,
      );
    }
  }

  // The group's badge, outside the ring past its members, kept inside the drawing.
  void _label(Canvas canvas, _Branch branch, Color color, Size size) {
    final at = branch.badge! * scale;
    _drawPill(
      canvas,
      name: branch.name!,
      // A hub of this group counts in it.
      count: branch.members.length + (hasHub && hubGroupKey != null && branch.key == hubGroupKey ? 1 : 0),
      color: color,
      scale: scale,
      labelColor: labelColor,
      haloColor: haloColor,
      centerFor: (width) => Offset(
        at.dx.clamp(width / 2 + 2, math.max(width / 2 + 2, size.width - width / 2 - 2)),
        at.dy.clamp(10 * scale, math.max(10 * scale, size.height - 10 * scale)),
      ),
    );
  }

  @override
  bool shouldRepaint(_BranchPainter old) =>
      old.flow != flow ||
      old.running != running ||
      old.statuses != statuses ||
      old.branches != branches ||
      old.hubGroupKey != hubGroupKey ||
      old.scale != scale ||
      old.colors != colors;
}

/// Draws every topology but the manager-led one: the soft zone and the name badge of each group, the band that holds many
/// parallel members, the links between members (directed ones end in a head) and the start / join / shared-conversation dots.
/// Links are lit by the status of the member they lead to, in that member's group color.
class _ScenePainter extends CustomPainter {
  _ScenePainter({
    required this.scene,
    required this.groups,
    required this.members,
    required this.statuses,
    required this.colors,
    required this.palette,
    required this.running,
    required this.flow,
    required this.scale,
    required this.labelColor,
    required this.haloColor,
  });

  final TeamScene scene;
  final List<SceneGroup> groups;
  final Map<String, AgUiTeamMember> members;
  final Map<String, TeamMemberStatus> statuses;
  final Map<String, Color> colors;
  final AgUiTeamPalette palette;
  final bool running;
  final double flow;
  final double scale;
  final Color labelColor;
  final Color haloColor;

  static const _muted = Color(0xFF94A3B8);

  // A group split by another in a chain is drawn once per run (key `group#run`); the color is the group's.
  Color? _groupColor(String key) => colors[key.replaceAll(RegExp(r'#\d+$'), '')];

  TeamMemberStatus? _anyStatus() {
    final all = [for (final id in members.keys) statuses[id]];
    if (all.contains(TeamMemberStatus.working)) return TeamMemberStatus.working;
    if (all.contains(TeamMemberStatus.waiting)) return TeamMemberStatus.waiting;
    if (all.contains(TeamMemberStatus.done)) return TeamMemberStatus.done;
    return null;
  }

  bool get _everyoneDone => members.isNotEmpty && members.keys.every((id) => statuses[id] == TeamMemberStatus.done);

  @override
  void paint(Canvas canvas, Size size) {
    final band = scene.band;
    if (band != null) {
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(band.left * scale, band.top * scale, band.width * scale, band.height * scale),
        Radius.circular(18 * scale),
      );
      canvas.drawRRect(rect, Paint()..color = _muted.withValues(alpha: 0.08));
      _dashedPath(
        canvas,
        Path()..addRRect(rect),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = scale
          ..color = _muted.withValues(alpha: 0.45),
        3 * scale,
        4 * scale,
        0,
      );
    }

    for (final edge in scene.edges) {
      _paintEdge(canvas, edge);
    }

    for (final group in groups) {
      _drawPill(
        canvas,
        name: group.name,
        count: group.ids.length,
        color: _groupColor(group.key) ?? labelColor.withValues(alpha: 0.5),
        scale: scale,
        labelColor: labelColor,
        haloColor: haloColor,
        width: scenePillWidth(group.name) * scale,
        centerFor: (_) => group.label * scale,
      );
    }

    for (final dot in scene.dots) {
      _paintDot(canvas, dot);
    }
  }

  void _paintEdge(Canvas canvas, SceneEdge edge) {
    final a = shortenLink(edge.from, edge.to, edge.fromInset) * scale;
    final b = shortenLink(edge.to, edge.from, edge.toInset) * scale;
    final status = switch (edge.lit) {
      sceneLitAny => statuses.isEmpty ? null : (_anyStatus() == null ? null : TeamMemberStatus.done),
      sceneLitAll => _everyoneDone ? TeamMemberStatus.done : null,
      final id => statuses[id],
    };
    final color =
        members.containsKey(edge.lit)
            ? (_groupColor(agUiTeamGroupKey(members[edge.lit]!.group) ?? '') ?? labelColor.withValues(alpha: 0.5))
            : (edge.lit == sceneLitAny || edge.lit == sceneLitAll ? palette.done : labelColor.withValues(alpha: 0.5));
    _drawLink(canvas, _curvePath(a, b, edge.bend), color, status, running: running, scale: scale, flow: flow, background: haloColor);
    if (edge.arrow) {
      final alpha = !running
          ? 0.6
          : switch (status) {
            TeamMemberStatus.done || TeamMemberStatus.working || TeamMemberStatus.failed => 1.0,
            TeamMemberStatus.waiting => 0.75,
            null => 0.4,
          };
      canvas.drawPath(
        _arrowHead(b, _controlPoint(a, b, edge.bend), 6.5 * scale),
        Paint()..color = color.withValues(alpha: alpha),
      );
    }
  }

  void _paintDot(Canvas canvas, SceneDot dot) {
    final at = dot.at * scale;
    switch (dot.kind) {
      case SceneDotKind.center:
        final status = _anyStatus();
        final stroke = switch (status) {
          TeamMemberStatus.working => palette.working,
          TeamMemberStatus.waiting => palette.waiting,
          TeamMemberStatus.done => palette.done,
          _ => const Color(0xFFC8CCD4),
        };
        canvas.drawCircle(at, 11 * scale, Paint()..color = haloColor);
        canvas.drawCircle(
          at,
          11 * scale,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 * scale
            ..color = stroke,
        );
        for (final dx in const [-4.5, 0.0, 4.5]) {
          canvas.drawCircle(at + Offset(dx * scale, 0), 1.5 * scale, Paint()..color = _muted);
        }
      case SceneDotKind.start:
      case SceneDotKind.join:
        final done = dot.kind == SceneDotKind.start ? statuses.isNotEmpty : _everyoneDone;
        canvas.drawCircle(
          at,
          (dot.kind == SceneDotKind.start ? 4.5 : 5.5) * scale,
          Paint()..color = done ? palette.done : _muted.withValues(alpha: 0.55),
        );
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.flow != flow ||
      old.running != running ||
      old.statuses != statuses ||
      old.scene != scene ||
      old.groups != groups ||
      old.scale != scale ||
      old.colors != colors;
}

/// One member of [AgUiTeamGraph]: a hexagon (the shape Team Studio draws) whose border and icon wear the member's color —
/// its group's, or the app's own — on a neutral fill. While the member is in the run its status colors that border; the member
/// at work also breathes, a ring growing and fading around it.
/// A member as the team graph draws it: its hexagon, its icon and its color. For an app that places members itself.
class AgUiMemberHexagon extends StatelessWidget {
  const AgUiMemberHexagon({super.key, required this.avatar, required this.size, this.ringColor});

  final AgUiMemberAvatar avatar;
  final double size;
  final Color? ringColor;

  @override
  Widget build(BuildContext context) => _TeamHexNode(avatar: avatar, size: size, ringColor: ringColor);
}

class _TeamHexNode extends StatelessWidget {
  const _TeamHexNode({
    required this.avatar,
    required this.size,
    this.ringColor,
    this.off = false,
    this.breath,
    this.order,
    this.scale = 1,
  });

  /// The member's step number in a chain, drawn as a small badge on its hexagon.
  final int? order;

  /// Pixels per design unit, for the badge.
  final double scale;

  final AgUiMemberAvatar avatar;
  final double size;
  final Color? ringColor;

  /// A run has started and has not needed this member yet: the hexagon is switched off — grey and dim. Its fill stays solid,
  /// so the links running under it never show through.
  final bool off;

  /// 0 to 1: how far the member at work is into its breath — the ring around it grows and fades. Null when not at work.
  final double? breath;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final base =
        off
            ? scheme.outline.withValues(alpha: 0.6)
            : (avatar.color ?? scheme.outline);
    final accent = base;
    final glyph = avatar.emoji == null ? agUiIcon(avatar.icon) : null;
    final content =
        avatar.imageUrl == null && avatar.emoji == null && glyph == null && avatar.seed != null
            ? AgUiPixelPicture(seed: avatar.seed!, size: size * 0.5, shape: AgUiPixelShape.bare)
            : avatar.imageUrl != null
            ? ClipPath(
              clipper: const _HexClipper(),
              child: Image.network(
                avatar.imageUrl!,
                width: size * 0.9,
                height: size * 0.9,
                fit: BoxFit.cover,
              ),
            )
            : glyph != null
            ? Icon(glyph, size: size * 0.5, color: accent)
            : Text(
              avatar.emoji ?? avatar.initials ?? '?',
              style: TextStyle(
                fontSize: size * 0.34,
                color: accent,
                fontWeight: FontWeight.w600,
              ),
            );

    final hex = SizedBox(
      width: size + 10,
      height: size + 10,
      child: CustomPaint(
        painter: _HexPainter(
          fill: scheme.surface,
          border: ringColor ?? accent,
          breath: breath,
        ),
        child: Center(child: content),
      ),
    );
    if (order == null) return hex;
    final r = 6.2 * scale;
    final middle = (size + 10) / 2;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        hex,
        Positioned(
          left: middle - size / 2 * 0.9 - r,
          top: middle - size / 2 * 0.95 - r,
          width: r * 2,
          height: r * 2,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.surface,
              border: Border.all(color: accent, width: 1.4 * scale),
            ),
            child: Center(
              child: Text(
                '$order',
                style: TextStyle(
                  fontSize: 7.5 * scale,
                  height: 1,
                  color: accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

Path _hexPath(Offset center, double radius) {
  final path = Path();
  for (var i = 0; i < 6; i++) {
    final angle = math.pi / 180 * (60 * i - 90);
    final point =
        center + Offset(radius * math.cos(angle), radius * math.sin(angle));
    if (i == 0) {
      path.moveTo(point.dx, point.dy);
    } else {
      path.lineTo(point.dx, point.dy);
    }
  }
  return path..close();
}

class _HexClipper extends CustomClipper<Path> {
  const _HexClipper();

  @override
  Path getClip(Size size) =>
      _hexPath(size.center(Offset.zero), size.shortestSide / 2);

  @override
  bool shouldReclip(_HexClipper old) => false;
}

class _HexPainter extends CustomPainter {
  const _HexPainter({required this.fill, required this.border, this.breath});

  final Color fill;
  final Color border;
  final double? breath;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 5;
    final hex = _hexPath(center, radius);
    Paint line(Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    if (breath != null) {
      canvas.drawPath(_hexPath(center, radius + 5 + 4 * breath!), line(border.withValues(alpha: 0.9 - 0.6 * breath!)));
    }
    canvas.drawPath(hex, Paint()..color = fill);
    canvas.drawPath(hex, line(border));
  }

  @override
  bool shouldRepaint(_HexPainter old) =>
      old.fill != fill || old.border != border || old.breath != breath;
}
