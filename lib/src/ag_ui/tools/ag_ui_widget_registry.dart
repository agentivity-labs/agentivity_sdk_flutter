import 'package:flutter/widgets.dart';

/// Builds a Flutter widget from a [BuildContext] and a props map.
///
/// Follows the Flutter [WidgetBuilder] convention — [context] is the
/// [BuildContext] at the rendering site, giving access to [Theme],
/// [MediaQuery], inherited widgets, and any app-level providers.
typedef AgUiComponentBuilder = Widget Function(
  BuildContext context,
  Map<String, dynamic> props,
);

/// Maps component names to widget builders for generative UI.
///
/// The agent "renders" a component by calling a tool whose name matches a key
/// in this registry, or by emitting a CUSTOM `render` event. The registry
/// resolves the name to a Flutter widget at runtime.
///
/// The [BuildContext] passed to each builder is the context of the
/// [AgUiGenerativeView] that hosts the item, so inherited widgets
/// (Theme, Localizations, custom providers) are all accessible.
///
/// ```dart
/// final registry = AgUiWidgetRegistry({
///   'WeatherCard': (context, props) => WeatherCard(
///     city: props['city'] as String,
///     temp: (props['temp'] as num).toDouble(),
///     unit: Localizations.localeOf(context).countryCode == 'US' ? '°F' : '°C',
///   ),
///   'OrderSummary': (context, props) => OrderSummary.fromJson(props),
/// }, displayComponents: {'WeatherCard', 'OrderSummary'});
/// ```
///
/// ### Display components
///
/// A component is taken for one that asks the person something (a choice, a
/// form) unless its name is listed in [displayComponents]: it can be answered
/// while its question is open, then the chat shows it dimmed and inert.
///
/// List in [displayComponents] every component that only shows something — a
/// chart, a report card, a cover image. A display component stays fully visible
/// and usable for the whole conversation, which is what a result the person
/// came for needs: dimmed, its links and buttons stop responding.
class AgUiWidgetRegistry {
  const AgUiWidgetRegistry(Map<String, AgUiComponentBuilder> builders, {Set<String> displayComponents = const {}, Map<String, bool Function(Map<String, dynamic> props)> asksWhen = const {}})
      : _builders = builders,
        _displayComponents = displayComponents,
        _asksWhen = asksWhen;

  final Map<String, AgUiComponentBuilder> _builders;
  final Set<String> _displayComponents;

  /// Display components that ask all the same with some props (a `Table` with actions): given those props, they are not display.
  final Map<String, bool Function(Map<String, dynamic> props)> _asksWhen;

  /// Builds the widget for [component] using [context] and [props],
  /// or returns `null` if the component name is not registered.
  Widget? build(
    BuildContext context,
    String component,
    Map<String, dynamic> props,
  ) =>
      _builders[component]?.call(context, props);

  bool has(String component) => _builders.containsKey(component);

  /// Whether [component] only shows something and asks nothing — see the class doc.
  ///
  /// Given its [props], a display component that asks with them (see `asksWhen`) is not one: a `Table` with actions asks.
  bool isDisplay(String component, [Map<String, dynamic>? props]) =>
      _displayComponents.contains(component) && !(props != null && (_asksWhen[component]?.call(props) ?? false));

  Iterable<String> get components => _builders.keys;
}
