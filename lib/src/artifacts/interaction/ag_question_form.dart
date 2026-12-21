import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../client/app_client/api/uploads_api.dart';
import '../shared/ag_calendar.dart';
import 'package:flutter/services.dart';

import '../shell/ag_artifact_card.dart';
import '../theme/ag_artifacts_theme.dart';
import '../../client/app_client/domain/typed_value.dart';
import 'ag_submit.dart';

/// Multi-question form widget.
///
/// Agent props:
/// ```json
/// {
///   "title": "A few questions",
///   "questions": [
///     {"id": "dest", "label": "Destination", "hint": "e.g. Barcelona"},
///     {"id": "start", "label": "Departure date", "type": "date"},
///     {"id": "travelers", "label": "Travelers", "type": "number"},
///     {"id": "car", "label": "Need a rental car?", "type": "boolean"},
///     {"id": "pace", "label": "Pace", "type": "choice", "options": ["Relaxed", "Busy"]},
///     {"id": "notes", "label": "Anything else?", "type": "multiline", "required": false},
///     {"id": "budget", "label": "Budget", "hint": "e.g. 1500", "required": false}
///   ],
///   "submitLabel": "Send"
/// }
/// ```
///
/// `type` is `'text'` (default), `'multiline'` (a longer free answer), `'date'` (a native date picker —
/// always use this for a question about a date, never a free-text field), `'number'`, `'boolean'`
/// (Yes/No), `'choice'` (one of `options`, as buttons), `'file'` or `'files'` (one or several files), `'image'` or
/// `'images'` (one or several photos), picked and uploaded through `props['__upload']`.
///
/// When submitted, it answers with the values, each under the `id` of its question and of the type it asks (a number, a
/// yes/no, a day, a file, an image…: see [agSubmit]), and with the text the person reads in the conversation:
/// ```
/// • Destination → Barcelona
/// • Departure date → 2027-07-01
/// • Travelers → 2
/// • Need a rental car? → No
/// ```
class AgQuestionForm extends StatefulWidget {
  const AgQuestionForm({super.key, required this.props});

  final Map<String, dynamic> props;

  @override
  State<AgQuestionForm> createState() => _AgQuestionFormState();
}

enum _QuestionType { text, multiline, date, number, boolean, choice, file, files, image, images }

_QuestionType _typeOf(Map<String, dynamic> q) => switch (q['type']) {
  'multiline' => _QuestionType.multiline,
  'date' => _QuestionType.date,
  'number' => _QuestionType.number,
  'boolean' => _QuestionType.boolean,
  'choice' => _QuestionType.choice,
  'file' => _QuestionType.file,
  'files' => _QuestionType.files,
  'image' => _QuestionType.image,
  'images' => _QuestionType.images,
  _ =>
    _QuestionType
        .text, // covers 'text' and anything an older/unknown SDK might send.
};

class _AgQuestionFormState extends State<AgQuestionForm> {
  late final List<Map<String, dynamic>> _questions;
  late final List<_QuestionType> _types;
  late final List<TextEditingController> _controllers;
  // Canonical answer per question — what is actually submitted. For text/number it mirrors the
  // controller; for date it is the ISO date the controller only displays formatted; for boolean
  // there is no controller at all.
  late final List<String?> _answers;
  // The files picked for a file question, once uploaded (their names and ids), and the question uploading now.
  final Map<int, List<UploadedFile>> _files = {};
  int? _uploading;
  String? _uploadProblem;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    final raw = widget.props['questions'];
    _questions =
        raw is List
            ? raw
                .map(
                  (e) =>
                      e is Map
                          ? Map<String, dynamic>.from(e)
                          : <String, dynamic>{},
                )
                .toList()
            : <Map<String, dynamic>>[];
    _types = _questions.map(_typeOf).toList();
    _controllers = List.generate(
      _questions.length,
      (_) => TextEditingController(),
    );
    _answers = List.generate(_questions.length, (_) => null);
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate(int i) async {
    if (_submitted) return;
    // Any day: a question may ask a date of birth or when a passport expires, not only a day near today.
    final picked = await showAgDatePicker(context, initialDate: DateTime.tryParse(_answers[i] ?? ''));
    if (picked == null) return;
    final iso =
        '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    setState(() {
      _answers[i] = iso;
      _controllers[i].text =
          '${picked.day.toString().padLeft(2, '0')}/${picked.month.toString().padLeft(2, '0')}/${picked.year}';
    });
  }

  // Picks files for the question [i] and uploads them, one after the other: the answer names them with their ids.
  Future<void> _pickFiles(int i) async {
    if (_submitted || _uploading != null) return;
    final upload = widget.props['__upload'] as Future<UploadedFile> Function(String, Uint8List)?;
    if (upload == null) {
      setState(() => _uploadProblem = 'Files cannot be sent from here.');
      return;
    }
    // One file or one photo replaces the one given; several are added to.
    final several = _types[i] == _QuestionType.files || _types[i] == _QuestionType.images;
    final photos = _types[i] == _QuestionType.image || _types[i] == _QuestionType.images;
    final picked = await FilePicker.pickFiles(allowMultiple: several, withData: true, type: photos ? FileType.image : FileType.any);
    if (picked == null || !mounted) return;
    setState(() {
      _uploading = i;
      _uploadProblem = null;
    });
    try {
      for (final file in picked.files) {
        final bytes = file.bytes;
        if (bytes == null) continue;
        final kept = await upload(file.name, bytes);
        if (!mounted) return;
        setState(() => several ? (_files[i] ??= []).add(kept) : _files[i] = [kept]);
      }
    } on Object catch (error) {
      if (mounted) setState(() => _uploadProblem = 'A file could not be sent: $error');
    } finally {
      if (mounted) {
        setState(() {
          _uploading = null;
          _answers[i] = _answerOf(i);
        });
      }
    }
  }

  void _removeFile(int i, UploadedFile file) {
    if (_submitted) return;
    setState(() {
      _files[i]?.remove(file);
      _answers[i] = _answerOf(i);
    });
  }

  // What a file question says it was answered with: the names of its files (the files themselves go as values).
  String? _answerOf(int i) {
    final files = _files[i] ?? const <UploadedFile>[];
    return files.isEmpty ? null : files.map((f) => f.name).join(', ');
  }

  void _submit() {
    if (widget.props['__onSubmit'] == null || _submitted) return;

    // What the person reads in the conversation, and the values the step that asked is given, each of the type its question asks.
    final lines = <String>[];
    final values = <String, TypedValue>{};
    for (var i = 0; i < _questions.length; i++) {
      final label = _questions[i]['label'] as String? ?? 'Q${i + 1}';
      final id = (_questions[i]['id'] as String?)?.trim();
      final name = id == null || id.isEmpty ? 'q${i + 1}' : id;
      final answer = (_answers[i] ?? _controllers[i].text).trim();
      if (answer.isEmpty) continue;
      final files = _files[i] ?? const <UploadedFile>[];
      final TypedValue? value;
      switch (_types[i]) {
        case _QuestionType.number:
          final number = num.tryParse(answer.replaceAll(',', '.'));
          if (number == null) {
            setState(() => _uploadProblem = '"$label" asks for a number.');
            return;
          }
          value = TypedValue.number(number);
        case _QuestionType.boolean:
          value = TypedValue.boolean(answer.toLowerCase() == 'yes');
        case _QuestionType.date:
          final day = CalendarDay.tryParse(answer);
          value = day == null ? null : TypedValue.date(day);
        case _QuestionType.choice:
          value = TypedValue.choice(answer);
        case _QuestionType.file:
          value = files.isEmpty ? null : TypedValue.file(files.first.toFileRef());
        case _QuestionType.files:
          value = TypedValue.files(files.map((f) => f.toFileRef()));
        case _QuestionType.image:
          value = files.isEmpty ? null : TypedValue.image(files.first.toImageRef());
        case _QuestionType.images:
          value = TypedValue.images(files.map((f) => f.toImageRef()));
        case _QuestionType.text || _QuestionType.multiline:
          value = TypedValue.text(answer);
      }
      final shown = files.isNotEmpty ? files.map((f) => f.name).join(', ') : answer;
      lines.add('• $label → $shown');
      if (value != null) values[name] = value;
    }

    if (lines.isEmpty) return;

    setState(() {
      _submitted = true;
      _uploadProblem = null;
    });
    agSubmit(widget.props, lines.join('\n'), TypedValues.of(values));
  }

  InputDecoration _decoration(
    ColorScheme cs, {
    String? hint,
    Widget? suffixIcon,
  }) => InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(
      fontSize: 12,
      color: cs.onSurface.withValues(alpha: 0.4),
    ),
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    suffixIcon: suffixIcon,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: BorderSide(color: cs.outlineVariant),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: BorderSide(color: cs.outlineVariant),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: BorderSide(color: cs.primary, width: 1.5),
    ),
  );

  // TextField resolves its own rendered style straight from Theme.of(context) — unlike a plain
  // Text, it does NOT merge with an ancestor DefaultTextStyle, so AgArtifactCard's
  // DefaultTextStyle.merge(fontFamily: ...) never reaches it (confirmed: a themed fontFamily
  // rendered every Text in this form correctly but left every TextField at the Material default,
  // Roboto, regardless of theme). Every TextField below must set fontFamily explicitly.
  Widget _field(
    ColorScheme cs,
    String? fontFamily,
    int i,
    String? hint,
    bool isLast,
  ) {
    // One answer among several, as a row of buttons that wraps: Yes/No, or the options of a choice.
    Widget options(List<String> labels) {
      Widget option(String label) {
        final selected = _answers[i] == label;
        return OutlinedButton(
          onPressed: _submitted ? null : () => setState(() => _answers[i] = label),
          style: OutlinedButton.styleFrom(
            backgroundColor: selected ? cs.primary : null,
            foregroundColor: selected ? cs.onPrimary : cs.onSurface,
            side: BorderSide(color: selected ? cs.primary : cs.outlineVariant),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            minimumSize: const Size(0, 34),
          ),
          child: Text(label, style: TextStyle(fontFamily: fontFamily, fontSize: 13)),
        );
      }

      return Wrap(spacing: 8, runSpacing: 8, children: labels.map(option).toList());
    }

    switch (_types[i]) {
      case _QuestionType.file || _QuestionType.files || _QuestionType.image || _QuestionType.images:
        final files = _files[i] ?? const <UploadedFile>[];
        final busy = _uploading == i;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (files.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final file in files)
                      InputChip(
                        avatar: Icon(file.mimeType.startsWith('image/') ? Icons.image_outlined : Icons.description_outlined, size: 16),
                        label: Text(file.name, style: TextStyle(fontFamily: fontFamily, fontSize: 12)),
                        onDeleted: _submitted ? null : () => _removeFile(i, file),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ),
            OutlinedButton.icon(
              onPressed: _submitted || _uploading != null ? null : () => _pickFiles(i),
              icon: busy ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.attach_file_rounded, size: 16),
              label: Text(busy ? 'Sending…' : (files.isEmpty ? (hint ?? 'Choose files') : 'Add files'), style: TextStyle(fontFamily: fontFamily, fontSize: 13)),
              style: OutlinedButton.styleFrom(
                foregroundColor: cs.onSurface,
                side: BorderSide(color: cs.outlineVariant),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                minimumSize: const Size(0, 34),
              ),
            ),
            if (_uploadProblem != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(_uploadProblem!, style: TextStyle(fontSize: 12, color: cs.error)),
              ),
          ],
        );

      case _QuestionType.choice:
        final raw = _questions[i]['options'];
        return options(raw is List ? raw.map((o) => o.toString()).toList() : const <String>[]);

      case _QuestionType.multiline:
        return TextField(
          controller: _controllers[i],
          enabled: !_submitted,
          minLines: 3,
          maxLines: 8,
          decoration: _decoration(cs, hint: hint),
          style: TextStyle(fontFamily: fontFamily, fontSize: 13),
          onChanged: (v) => _answers[i] = v,
        );

      case _QuestionType.boolean:
        Widget option(String label) {
          final selected = _answers[i] == label;
          return Expanded(
            child: OutlinedButton(
              onPressed:
                  _submitted ? null : () => setState(() => _answers[i] = label),
              style: OutlinedButton.styleFrom(
                backgroundColor: selected ? cs.primary : null,
                foregroundColor: selected ? cs.onPrimary : cs.onSurface,
                side: BorderSide(
                  color: selected ? cs.primary : cs.outlineVariant,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
                minimumSize: const Size.fromHeight(34),
              ),
              child: Text(
                label,
                style: TextStyle(fontFamily: fontFamily, fontSize: 13),
              ),
            ),
          );
        }

        return Row(
          children: [option('Yes'), const SizedBox(width: 8), option('No')],
        );

      case _QuestionType.date:
        return TextField(
          controller: _controllers[i],
          enabled: !_submitted,
          readOnly: true,
          onTap: () => _pickDate(i),
          decoration: _decoration(
            cs,
            hint: hint ?? 'Select a date',
            suffixIcon: const Icon(Icons.calendar_today_outlined, size: 16),
          ),
          style: TextStyle(fontFamily: fontFamily, fontSize: 13),
        );

      case _QuestionType.number:
        return TextField(
          controller: _controllers[i],
          enabled: !_submitted,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
          ],
          decoration: _decoration(cs, hint: hint),
          style: TextStyle(fontFamily: fontFamily, fontSize: 13),
          onChanged: (v) => _answers[i] = v,
          onSubmitted: (_) {
            if (isLast) _submit();
          },
        );

      case _QuestionType.text:
        return TextField(
          controller: _controllers[i],
          enabled: !_submitted,
          decoration: _decoration(cs, hint: hint),
          style: TextStyle(fontFamily: fontFamily, fontSize: 13),
          onChanged: (v) => _answers[i] = v,
          onSubmitted: (_) {
            if (isLast) _submit();
          },
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fontFamily = AgArtifactsThemeData.of(context).fontFamily;
    final title = widget.props['title'] as String? ?? 'Questions';
    final submitLabel = widget.props['submitLabel'] as String? ?? 'Send';

    // Disabled/answered visual state is owned by the chat panel's message
    // bubble (_MessageBubble._dimIfDisabled), not here — this widget only
    // guards against a second submit while the parent's rebuild is in
    // flight (TextField.enabled / button onPressed below), with no opacity
    // or IgnorePointer of its own. Two independent dimming layers used to
    // stack (this one plus the panel's), rendering the submitted answer at
    // ~10% effective opacity — close enough to invisible to look like the
    // typed text had been erased.
    return AgArtifactCard(
      title: title,
      icon: Icons.help_outline_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ..._questions.asMap().entries.map((entry) {
            final i = entry.key;
            final q = entry.value;
            final label = q['label'] as String? ?? 'Question ${i + 1}';
            final hint = q['hint'] as String?;
            final required = q['required'] as bool? ?? true;

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: cs.onSurface,
                          ),
                        ),
                      ),
                      if (!required)
                        Text(
                          'Optional',
                          style: TextStyle(
                            fontSize: 10,
                            color: cs.onSurface.withValues(alpha: 0.45),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  _field(cs, fontFamily, i, hint, i == _questions.length - 1),
                ],
              ),
            );
          }),
          const SizedBox(height: 4),
          FilledButton(
            onPressed: _submitted ? null : _submit,
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 36),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: Text(
              submitLabel,
              style: TextStyle(fontFamily: fontFamily, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
