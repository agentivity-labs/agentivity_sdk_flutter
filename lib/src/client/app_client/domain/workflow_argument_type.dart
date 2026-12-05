enum WorkflowArgumentType {
  text('Text'),
  textList('TextList'),
  structured('Structured'),
  number('Number'),
  boolean('Boolean'),
  credentials('Credentials'),
  imageRef('ImageRef'),
  choice('Choice'),

  /// A reference, by id, to a workspace asset (a Data Table…) — the kind of asset travels in the
  /// input's UI metadata. Set by the platform's own nodes; not offered as a type for user-defined
  /// variables (so deliberately absent from [WorkflowArgumentTypes.primary]).
  assetRef('AssetRef'),

  /// Several images (an `{"images": [...]}` of [ImageRef]).
  imagesRef('ImagesRef'),

  /// A sound ([AudioRef]).
  audioRef('AudioRef'),

  /// A file of the workspace ([FileRef]).
  fileRef('FileRef'),

  /// Several files of the workspace (a list of [FileRef]).
  filesRef('FilesRef'),

  /// A day of the calendar, without a time.
  date('Date'),

  /// An instant: a day and a time, with its offset.
  dateTime('DateTime');

  const WorkflowArgumentType(this.label);

  final String label;

  /// The name the type is written with in a typed value (`imageref`, `datetime`), as the service writes it.
  String get wireName => label.toLowerCase();

  static WorkflowArgumentType? parse(String? raw) {
    if (raw == null) {
      return null;
    }
    final normalized = raw.trim();
    if (normalized.isEmpty) {
      return null;
    }
    final lower = normalized.toLowerCase();
    for (final value in WorkflowArgumentType.values) {
      if (value.label.toLowerCase() == lower) {
        return value;
      }
    }
    return null;
  }

  @override
  String toString() => label;
}

class WorkflowArgumentTypes {
  static const text = 'Text';
  static const textList = 'TextList';
  static const structured = 'Structured';
  static const number = 'Number';
  static const boolean = 'Boolean';
  static const credentials = 'Credentials';
  static const imageRef = 'ImageRef';
  static const choice = 'Choice';
  static const assetRef = 'AssetRef';

  /// A file of the workspace (a PDF, a photo), given by its id: what a workflow starts with is then picked as a file.
  static const file = 'File';

  /// Several files of the workspace (the photos of a visit), given by their ids.
  static const files = 'Files';

  static const List<String> primary = <String>[text, textList, structured, number, boolean, credentials, imageRef, file, files, choice];
}
