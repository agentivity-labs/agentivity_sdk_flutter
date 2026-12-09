import 'package:flutter/material.dart';

import 'ag_submit.dart';

/// What stands in for a custom widget this app does not have when an agent asks with it and nothing else would show (no list of
/// options for [AgUnknownChoices]): what it says, in words, and a field to answer. Found on a real run: a team asked with a card
/// of the app it was built for ("TripCover"), the Studio drew nothing, and the run waited for an answer to a question nobody saw.
///
/// Shown only on the question waiting for an answer; elsewhere an unknown widget that only shows something stays out of the way.
class AgUnknownAsk extends StatefulWidget {
  const AgUnknownAsk({super.key, required this.type, required this.props});

  final String type;
  final Map<String, dynamic> props;

  static const _hiddenKeys = {'id', 'image', 'imageUrl', 'url', 'coverImageQuery', 'imageQuery'};

  /// "TripCover" → "Trip cover".
  static String titleOf(String type) {
    final words = type.replaceAllMapped(RegExp(r'(?<=[a-z0-9])(?=[A-Z])'), (_) => ' ').replaceAll(RegExp(r'[_-]+'), ' ').trim();
    if (words.isEmpty) return type;
    return words[0].toUpperCase() + words.substring(1).toLowerCase();
  }

  /// What the widget says, a line per value it holds: its texts, numbers and yes/no, and lists of them.
  static List<(String, String)> linesOf(Map<String, dynamic> props) => [
    for (final entry in props.entries)
      if (!entry.key.startsWith('__') && !_hiddenKeys.contains(entry.key))
        if (_said(entry.value) case final value? when value.isNotEmpty) (titleOf(entry.key), value),
  ];

  static String? _said(Object? value) => switch (value) {
    String text => text.trim(),
    num number => '$number',
    bool yes => yes ? 'yes' : 'no',
    List list when list.every((item) => item is String || item is num) => list.join(', '),
    _ => null,
  };

  @override
  State<AgUnknownAsk> createState() => _AgUnknownAskState();
}

class _AgUnknownAskState extends State<AgUnknownAsk> {
  final _answer = TextEditingController();
  bool _sent = false;

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  void _send() {
    final text = _answer.text.trim();
    if (text.isEmpty || _sent || widget.props['__onSubmit'] == null) return;
    setState(() => _sent = true);
    agSubmit(widget.props, text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lines = AgUnknownAsk.linesOf(widget.props);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: scheme.surfaceContainerLow, borderRadius: BorderRadius.circular(10), border: Border.all(color: scheme.outlineVariant)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(AgUnknownAsk.titleOf(widget.type), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          for (final (label, value) in lines)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text.rich(
                TextSpan(children: [TextSpan(text: '$label: ', style: TextStyle(color: scheme.onSurfaceVariant)), TextSpan(text: value)]),
                style: theme.textTheme.bodySmall,
              ),
            ),
          const SizedBox(height: 10),
          Text('Waiting for your answer', style: theme.textTheme.labelMedium?.copyWith(color: scheme.primary, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('unknown-ask-answer'),
                  controller: _answer,
                  enabled: !_sent,
                  minLines: 1,
                  maxLines: 4,
                  decoration: const InputDecoration(hintText: 'Your answer', isDense: true, border: OutlineInputBorder()),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                key: const ValueKey('unknown-ask-send'),
                onPressed: _sent ? null : _send,
                icon: const Icon(Icons.send, size: 18),
                tooltip: 'Send',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
