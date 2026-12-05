import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'file_models.dart';
import 'workflow_argument_type.dart';

/// A value that is not of the form its type says, a value missing, or of another type than the one expected: said plainly.
class TypedValueException implements Exception {
  const TypedValueException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A reference to an image: by its [id] (where the workspace keeps it), its [url] (a public address or a `data:` address), or an
/// old [localPath]. An image is never a [FileRef]: they are two types.
@immutable
class ImageRef {
  const ImageRef({
    required this.id,
    this.url,
    this.localPath,
    this.fileName,
    this.mimeType,
    this.width,
    this.height,
    this.fileSizeBytes,
    this.desiredSize,
    this.cachedAt,
  });

  final String id;
  final String? url;
  final String? localPath;
  final String? fileName;
  final String? mimeType;
  final int? width;
  final int? height;
  final int? fileSizeBytes;
  final String? desiredSize;
  final DateTime? cachedAt;

  static const keys = {'id', 'url', 'local_path', 'file_name', 'mime_type', 'width', 'height', 'file_size_bytes', 'desired_size', 'cached_at'};

  factory ImageRef.fromJson(Map<String, dynamic> json) => ImageRef(
    id: '${json['id'] ?? ''}',
    url: json['url'] as String?,
    localPath: json['local_path'] as String?,
    fileName: json['file_name'] as String?,
    mimeType: json['mime_type'] as String?,
    width: (json['width'] as num?)?.toInt(),
    height: (json['height'] as num?)?.toInt(),
    fileSizeBytes: (json['file_size_bytes'] as num?)?.toInt(),
    desiredSize: json['desired_size'] as String?,
    cachedAt: json['cached_at'] is String ? DateTime.tryParse(json['cached_at'] as String) : null,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    if (url != null) 'url': url,
    if (localPath != null) 'local_path': localPath,
    if (fileName != null) 'file_name': fileName,
    if (mimeType != null) 'mime_type': mimeType,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
    if (fileSizeBytes != null) 'file_size_bytes': fileSizeBytes,
    if (desiredSize != null) 'desired_size': desiredSize,
    if (cachedAt != null) 'cached_at': cachedAt!.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) => other is ImageRef && other.id == id && other.url == url;

  @override
  int get hashCode => Object.hash(id, url);

  @override
  String toString() => 'ImageRef($id, ${fileName ?? url ?? '-'})';
}

/// A reference to a sound: by its [id], its [url], or an old [localPath].
@immutable
class AudioRef {
  const AudioRef({required this.id, this.url, this.localPath, this.fileName, this.mimeType, this.durationSeconds, this.fileSizeBytes, this.cachedAt});

  final String id;
  final String? url;
  final String? localPath;
  final String? fileName;
  final String? mimeType;
  final double? durationSeconds;
  final int? fileSizeBytes;
  final DateTime? cachedAt;

  static const keys = {'id', 'url', 'local_path', 'file_name', 'mime_type', 'duration_seconds', 'file_size_bytes', 'cached_at'};

  factory AudioRef.fromJson(Map<String, dynamic> json) => AudioRef(
    id: '${json['id'] ?? ''}',
    url: json['url'] as String?,
    localPath: json['local_path'] as String?,
    fileName: json['file_name'] as String?,
    mimeType: json['mime_type'] as String?,
    durationSeconds: (json['duration_seconds'] as num?)?.toDouble(),
    fileSizeBytes: (json['file_size_bytes'] as num?)?.toInt(),
    cachedAt: json['cached_at'] is String ? DateTime.tryParse(json['cached_at'] as String) : null,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    if (url != null) 'url': url,
    if (localPath != null) 'local_path': localPath,
    if (fileName != null) 'file_name': fileName,
    if (mimeType != null) 'mime_type': mimeType,
    if (durationSeconds != null) 'duration_seconds': durationSeconds,
    if (fileSizeBytes != null) 'file_size_bytes': fileSizeBytes,
    if (cachedAt != null) 'cached_at': cachedAt!.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) => other is AudioRef && other.id == id && other.url == url;

  @override
  int get hashCode => Object.hash(id, url);
}

/// An asset of the workspace (a Data Table, a Knowledge Base…), by its [id]; its [kind] when it is known.
@immutable
class AssetReference {
  const AssetReference(this.id, {this.kind});

  final String id;
  final String? kind;

  static const keys = {'id', 'kind'};

  Map<String, dynamic> toJson() => {'id': id, 'kind': kind};

  @override
  bool operator ==(Object other) => other is AssetReference && other.id == id && other.kind == kind;

  @override
  int get hashCode => Object.hash(id, kind);
}

/// A connection of the workspace, by its [id]: never its secrets.
@immutable
class CredentialsReference {
  const CredentialsReference(this.id);

  final String id;

  static const keys = {'id'};

  Map<String, dynamic> toJson() => {'id': id};

  @override
  bool operator ==(Object other) => other is CredentialsReference && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// A day of the calendar, without a time.
@immutable
class CalendarDay implements Comparable<CalendarDay> {
  const CalendarDay(this.year, this.month, this.day);

  final int year;
  final int month;
  final int day;

  factory CalendarDay.of(DateTime date) => CalendarDay(date.year, date.month, date.day);

  /// A day written yyyy-MM-dd; null for another text.
  static CalendarDay? tryParse(String text) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
    if (match == null) return null;
    final (y, m, d) = (int.parse(match[1]!), int.parse(match[2]!), int.parse(match[3]!));
    final date = DateTime.utc(y, m, d);
    return date.year == y && date.month == m && date.day == d ? CalendarDay(y, m, d) : null;
  }

  @override
  String toString() => '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

  @override
  int compareTo(CalendarDay other) => toString().compareTo(other.toString());

  @override
  bool operator ==(Object other) => other is CalendarDay && other.year == year && other.month == month && other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);
}

/// An instant: a day and a time with its offset, kept as it is written (2026-12-05T14:30:00+01:00).
@immutable
class Instant {
  Instant._(this.text, this.utc);

  /// The instant as it is written, with its offset.
  final String text;

  /// The same instant, in UTC.
  final DateTime utc;

  /// An instant of [dateTime], written in UTC.
  factory Instant.of(DateTime dateTime) => Instant._(dateTime.toUtc().toIso8601String(), dateTime.toUtc());

  /// An instant written in ISO 8601 with its offset (Z or ±hh:mm); null for another text.
  static Instant? tryParse(String text) {
    final time = text.indexOf('T');
    final hasOffset = time > 0 && (text.endsWith('Z') || text.endsWith('z') || text.lastIndexOf(RegExp(r'[+-]')) > time);
    final parsed = hasOffset ? DateTime.tryParse(text) : null;
    return parsed == null ? null : Instant._(text, parsed.toUtc());
  }

  @override
  String toString() => text;

  @override
  bool operator ==(Object other) => other is Instant && other.utc == utc;

  @override
  int get hashCode => utc.hashCode;
}

/// A value of the platform with its type: what every element (a step, an agent, a team, a workflow, a person, a tool) gives
/// another, written in JSON exactly as the service writes it: `{"type": "imageref", "value": {…}}`. The value is always of the
/// form its [type] says (an image an [ImageRef], a file a [FileRef], a number a [num]…); another form is refused, never turned into
/// that type: an image is not a file.
@immutable
class TypedValue {
  const TypedValue._(this.type, this.value);

  final WorkflowArgumentType type;

  /// The value, of the form its [type] says.
  final Object value;

  factory TypedValue.text(String text) => TypedValue._(WorkflowArgumentType.text, text);

  factory TypedValue.number(num number) =>
      number.isFinite ? TypedValue._(WorkflowArgumentType.number, number) : throw TypedValueException('$number is not a number a value can hold.');

  factory TypedValue.boolean(bool value) => TypedValue._(WorkflowArgumentType.boolean, value);

  factory TypedValue.date(CalendarDay day) => TypedValue._(WorkflowArgumentType.date, day);

  factory TypedValue.dateTime(Instant instant) => TypedValue._(WorkflowArgumentType.dateTime, instant);

  /// The option chosen (a choice of several is a [TypedValue.textList] of the options chosen).
  factory TypedValue.choice(String option) =>
      option.trim().isEmpty
          ? throw const TypedValueException('A choice names the option chosen: it cannot be empty.')
          : TypedValue._(WorkflowArgumentType.choice, option);

  factory TypedValue.textList(Iterable<String> texts) => TypedValue._(WorkflowArgumentType.textList, List<String>.unmodifiable(texts));

  factory TypedValue.image(ImageRef image) => TypedValue._(WorkflowArgumentType.imageRef, image);

  factory TypedValue.images(Iterable<ImageRef> images) => TypedValue._(WorkflowArgumentType.imagesRef, List<ImageRef>.unmodifiable(images));

  factory TypedValue.audio(AudioRef audio) => TypedValue._(WorkflowArgumentType.audioRef, audio);

  factory TypedValue.file(FileRef file) => TypedValue._(WorkflowArgumentType.fileRef, file);

  factory TypedValue.files(Iterable<FileRef> files) => TypedValue._(WorkflowArgumentType.filesRef, List<FileRef>.unmodifiable(files));

  /// A structured value: a JSON object or a JSON array (a lone text, number or yes/no is a value of its own type).
  factory TypedValue.structured(Object json) =>
      json is Map<String, dynamic> || json is List
          ? TypedValue._(WorkflowArgumentType.structured, jsonDecode(jsonEncode(json)) as Object)
          : throw const TypedValueException('A structured value is a JSON object or a JSON array; a text, a number or a yes/no is a value of its own type.');

  factory TypedValue.asset(AssetReference asset) => TypedValue._(WorkflowArgumentType.assetRef, asset);

  factory TypedValue.credentials(CredentialsReference credentials) => TypedValue._(WorkflowArgumentType.credentials, credentials);

  /// What a value of [type] is, said plainly.
  static String formOf(WorkflowArgumentType type) => switch (type) {
    WorkflowArgumentType.text => 'a text',
    WorkflowArgumentType.number => 'a number',
    WorkflowArgumentType.boolean => 'a yes/no',
    WorkflowArgumentType.date => 'a day (yyyy-MM-dd)',
    WorkflowArgumentType.dateTime => 'an instant (ISO 8601 with its offset)',
    WorkflowArgumentType.choice => 'the option chosen (a text)',
    WorkflowArgumentType.textList => 'a list of texts',
    WorkflowArgumentType.imageRef => 'an image (ImageRef)',
    WorkflowArgumentType.imagesRef => 'several images (ImagesRef)',
    WorkflowArgumentType.audioRef => 'a sound (AudioRef)',
    WorkflowArgumentType.fileRef => 'a file (FileRef)',
    WorkflowArgumentType.filesRef => 'a list of files (FileRef)',
    WorkflowArgumentType.structured => 'a JSON object or array',
    WorkflowArgumentType.assetRef => 'an asset of the workspace',
    WorkflowArgumentType.credentials => 'a connection',
  };

  /// The value written as [json]: `{"type": …, "value": …}`. A value whose form is not its type's is refused.
  factory TypedValue.fromJson(Object? json) {
    if (json is! Map<String, dynamic>) throw const TypedValueException('A value is written as an object {"type": …, "value": …}.');
    for (final key in json.keys) {
      if (key != 'type' && key != 'value') throw TypedValueException('A value is written {"type": …, "value": …}; \'$key\' is not part of it.');
    }
    final name = json['type'];
    final type = name is String && int.tryParse(name) == null ? WorkflowArgumentType.parse(name) : null;
    if (type == null) {
      throw TypedValueException("'$name' is not a type of the platform; the types are ${WorkflowArgumentType.values.map((t) => t.wireName).join(', ')}.");
    }
    final value = json['value'];
    if (value == null) throw const TypedValueException('A value carries its value: {"type": …, "value": …}; a value that is not given is left out.');
    return _read(type, value);
  }

  static TypedValue _read(WorkflowArgumentType type, Object value) {
    TypedValueException expected() => TypedValueException('A value of type ${type.wireName} is ${formOf(type)}; ${_describe(value)} was given.');
    switch (type) {
      case WorkflowArgumentType.text when value is String:
        return TypedValue.text(value);
      case WorkflowArgumentType.number when value is num:
        return TypedValue.number(value);
      case WorkflowArgumentType.boolean when value is bool:
        return TypedValue.boolean(value);
      case WorkflowArgumentType.date when value is String:
        final day = CalendarDay.tryParse(value);
        return day != null ? TypedValue.date(day) : throw TypedValueException("A day is written yyyy-MM-dd (2026-12-05); '$value' was given.");
      case WorkflowArgumentType.dateTime when value is String:
        final instant = Instant.tryParse(value);
        return instant != null
            ? TypedValue.dateTime(instant)
            : throw TypedValueException("An instant is written in ISO 8601 with its offset (2026-12-05T14:30:00+01:00 or …Z); '$value' was given.");
      case WorkflowArgumentType.choice when value is String:
        return TypedValue.choice(value);
      case WorkflowArgumentType.textList when value is List:
        return value.every((t) => t is String)
            ? TypedValue.textList(value.cast<String>())
            : throw const TypedValueException('A list of texts holds texts only.');
      case WorkflowArgumentType.imageRef when value is Map<String, dynamic>:
        return TypedValue.image(ImageRef.fromJson(_reference(value, type, ImageRef.keys, const ['id', 'url', 'local_path'])));
      case WorkflowArgumentType.imagesRef when value is Map<String, dynamic>:
        if (value.keys.any((k) => k != 'images') || value['images'] is! List) throw const TypedValueException('Several images are written {"images": [ … ]}.');
        return TypedValue.images(
          (value['images'] as List).map(
            (i) =>
                i is Map<String, dynamic>
                    ? ImageRef.fromJson(_reference(i, WorkflowArgumentType.imageRef, ImageRef.keys, const ['id', 'url', 'local_path']))
                    : throw TypedValueException('Several images hold images (ImageRef) only; ${_describe(i)} was given.'),
          ),
        );
      case WorkflowArgumentType.audioRef when value is Map<String, dynamic>:
        return TypedValue.audio(AudioRef.fromJson(_reference(value, type, AudioRef.keys, const ['id', 'url', 'local_path'])));
      case WorkflowArgumentType.fileRef when value is Map<String, dynamic>:
        return TypedValue.file(FileRef.fromJson(_reference(value, type, _fileKeys, const ['id', 'url'])));
      case WorkflowArgumentType.filesRef when value is List:
        return TypedValue.files(
          value.map(
            (f) =>
                f is Map<String, dynamic>
                    ? FileRef.fromJson(_reference(f, WorkflowArgumentType.fileRef, _fileKeys, const ['id', 'url']))
                    : throw TypedValueException('A list of files holds files (FileRef) only; ${_describe(f)} was given.'),
          ),
        );
      case WorkflowArgumentType.structured when value is Map<String, dynamic> || value is List:
        return TypedValue.structured(value);
      case WorkflowArgumentType.assetRef when value is Map<String, dynamic>:
        final asset = _reference(value, type, AssetReference.keys, const ['id']);
        return TypedValue.asset(AssetReference(asset['id'] as String, kind: asset['kind'] as String?));
      case WorkflowArgumentType.credentials when value is Map<String, dynamic>:
        return TypedValue.credentials(CredentialsReference(_reference(value, type, CredentialsReference.keys, const ['id'])['id'] as String));
      default:
        throw expected();
    }
  }

  static const _fileKeys = {'id', 'area', 'name', 'mime_type', 'size_bytes', 'width', 'height', 'url', 'execution_id'};

  // A reference, read strictly: a key it does not have says it is another reference (a file read as an image), and it names what
  // it refers to by one of its keys.
  static Map<String, dynamic> _reference(Map<String, dynamic> value, WorkflowArgumentType type, Set<String> keys, List<String> names) {
    for (final key in value.keys) {
      if (!keys.contains(key)) throw TypedValueException("A value of type ${type.wireName} is ${formOf(type)}; '$key' is not part of one.");
    }
    if (!names.any((n) => value[n] is String && (value[n] as String).trim().isNotEmpty)) {
      throw TypedValueException('A value of type ${type.wireName} names what it refers to by its ${names.join(' or its ')}.');
    }
    return value;
  }

  static String _describe(Object? value) => switch (value) {
    String() => 'a text',
    num() => 'a number',
    bool() => 'a yes/no',
    List() => 'a list',
    Map() => 'an object',
    _ => 'nothing',
  };

  /// The value as the service writes it: `{"type": …, "value": …}`.
  Map<String, dynamic> toJson() => {'type': type.wireName, 'value': _written()};

  Object _written() => switch (value) {
    final ImageRef image => image.toJson(),
    final AudioRef audio => audio.toJson(),
    final FileRef file => file.toJson(),
    final AssetReference asset => asset.toJson(),
    final CredentialsReference credentials => credentials.toJson(),
    final CalendarDay day => day.toString(),
    final Instant instant => instant.text,
    final List<ImageRef> images => {'images': images.map((i) => i.toJson()).toList()},
    final List<FileRef> files => files.map((f) => f.toJson()).toList(),
    _ => value,
  };

  @override
  String toString() => '${type.wireName}: $value';
}

/// Named values, in their order, each name once (whatever its case): what one element gives another in one go, written as an
/// object of values by name. The typed reads ([image], [number]…) say which value is missing, or which type it has when it is not
/// the one expected; they never turn one type into another.
@immutable
class TypedValues extends IterableBase<MapEntry<String, TypedValue>> {
  TypedValues(Iterable<MapEntry<String, TypedValue>> values) : _values = List.unmodifiable(values) {
    final names = <String>{};
    for (final entry in _values) {
      if (entry.key.trim().isEmpty) throw const TypedValueException('Every value has a name.');
      if (!names.add(entry.key.toLowerCase())) throw TypedValueException("The value '${entry.key}' is given twice.");
    }
  }

  TypedValues.of(Map<String, TypedValue> values) : this(values.entries);

  static final empty = TypedValues(const []);

  final List<MapEntry<String, TypedValue>> _values;

  @override
  Iterator<MapEntry<String, TypedValue>> get iterator => _values.iterator;

  Iterable<String> get names => _values.map((e) => e.key);

  TypedValue? find(String name) {
    final lower = name.toLowerCase();
    for (final entry in _values) {
      if (entry.key.toLowerCase() == lower) return entry.value;
    }
    return null;
  }

  TypedValue get(String name) => find(name) ?? (throw TypedValueException("No value '$name' was given."));

  T _as<T>(String name, WorkflowArgumentType expected) {
    final value = get(name);
    return value.type == expected
        ? value.value as T
        : throw TypedValueException("The value '$name' is ${TypedValue.formOf(value.type)}, not ${TypedValue.formOf(expected)}.");
  }

  String text(String name) => _as(name, WorkflowArgumentType.text);
  num number(String name) => _as(name, WorkflowArgumentType.number);
  bool boolean(String name) => _as(name, WorkflowArgumentType.boolean);
  CalendarDay date(String name) => _as(name, WorkflowArgumentType.date);
  Instant dateTime(String name) => _as(name, WorkflowArgumentType.dateTime);
  String choice(String name) => _as(name, WorkflowArgumentType.choice);
  List<String> textList(String name) => _as(name, WorkflowArgumentType.textList);
  ImageRef image(String name) => _as(name, WorkflowArgumentType.imageRef);
  List<ImageRef> images(String name) => _as(name, WorkflowArgumentType.imagesRef);
  AudioRef audio(String name) => _as(name, WorkflowArgumentType.audioRef);
  FileRef file(String name) => _as(name, WorkflowArgumentType.fileRef);
  List<FileRef> files(String name) => _as(name, WorkflowArgumentType.filesRef);
  Object structured(String name) => _as(name, WorkflowArgumentType.structured);
  AssetReference asset(String name) => _as(name, WorkflowArgumentType.assetRef);
  CredentialsReference credentials(String name) => _as(name, WorkflowArgumentType.credentials);

  /// Named values written as an object of values by name; a refused value is named.
  factory TypedValues.fromJson(Object? json) {
    if (json is! Map<String, dynamic>)
      throw const TypedValueException('Named values are written as an object: {"photo": {"type": "imageref", "value": …}, …}.');
    return TypedValues(
      json.entries.map((e) {
        try {
          return MapEntry(e.key, TypedValue.fromJson(e.value));
        } on TypedValueException catch (error) {
          throw TypedValueException("The value '${e.key}': ${error.message}");
        }
      }).toList(),
    );
  }

  Map<String, dynamic> toJson() => {for (final entry in _values) entry.key: entry.value.toJson()};
}
