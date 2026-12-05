import '../../client/app_client/domain/typed_value.dart';

/// Hands the answer of a widget to whoever shows it: the words it says, and its values with their types (a photo as an image,
/// a number as a number), which the platform gives the step that asked as they are. A host that takes the words only gets them.
void agSubmit(Map<String, dynamic> props, String text, [TypedValues? values]) {
  final onSubmit = props['__onSubmit'];
  if (onSubmit is void Function(String, TypedValues?)) {
    onSubmit(text, values);
  } else if (onSubmit is Function) {
    onSubmit(text);
  }
}
