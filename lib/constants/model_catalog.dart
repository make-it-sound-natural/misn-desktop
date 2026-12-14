import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/models/reasoning_effort.dart';
import 'package:make_it_sound_natural/models/request_speed.dart';

/// Identifier and replacement history of a shipped model.
class BuiltInModel {
  /// Creates an immutable built-in model record.
  const BuiltInModel({
    required this.provider,
    required this.slug,
    this.replaces = const [],
  });

  /// Provider that owns this model.
  final String provider;

  /// Model identifier sent to the provider.
  final String slug;

  /// Previously shipped model identifiers superseded by this model.
  final List<String> replaces;
}

/// Built-in model facts and effective request settings.
abstract final class ModelCatalog {
  /// Shipped models in display order within each provider.
  static const List<BuiltInModel> models = [
    BuiltInModel(
      provider: AppDefaults.openAiProvider,
      slug: 'gpt-6-luna',
      replaces: ['gpt-5.4-nano'],
    ),
    BuiltInModel(
      provider: AppDefaults.openAiProvider,
      slug: 'gpt-6.1-terra',
      replaces: ['gpt-5.4-mini'],
    ),
    BuiltInModel(
      provider: AppDefaults.openAiProvider,
      slug: 'gpt-6.1-sol',
      replaces: ['gpt-5.4', 'gpt-5.5'],
    ),
    BuiltInModel(
      provider: AppDefaults.openAiProvider,
      slug: 'gpt-6-astra',
    ),
    BuiltInModel(
      provider: AppDefaults.openRouterProvider,
      slug: 'google/gemini-3-flash-preview',
    ),
    BuiltInModel(
      provider: AppDefaults.anthropicProvider,
      slug: 'claude-haiku-5-5',
    ),
    BuiltInModel(
      provider: AppDefaults.anthropicProvider,
      slug: 'claude-sonnet-5-5',
    ),
    BuiltInModel(
      provider: AppDefaults.anthropicProvider,
      slug: 'claude-opus-5-5',
    ),
  ];

  /// Returns a provider's shipped models in display order.
  static List<BuiltInModel> builtInModels(String provider) =>
      List.unmodifiable(models.where((model) => model.provider == provider));

  /// Fastest tier each provider accepts. Providers missing here only run at
  /// standard.
  static const Map<String, RequestSpeed> _speedCeilings = {
    AppDefaults.openAiProvider: RequestSpeed.ultrafast,
    AppDefaults.anthropicProvider: RequestSpeed.fast,
  };

  /// Whether the provider supports choosing a processing tier.
  static bool offersSpeed(String provider) =>
      _speedCeilings.containsKey(provider);

  /// Caps requests at the provider's fastest tier before sending to native.
  static RequestSpeed effectiveSpeed({
    required String provider,
    required RequestSpeed requested,
  }) {
    final ceiling = _speedCeilings[provider] ?? RequestSpeed.standard;
    return requested.index > ceiling.index ? ceiling : requested;
  }

  /// Anthropic has no None level. Model-specific limits are learned on retry.
  static ReasoningEffort effectiveReasoning({
    required String provider,
    required ReasoningEffort requested,
  }) =>
      provider == AppDefaults.anthropicProvider &&
          requested == ReasoningEffort.none
      ? ReasoningEffort.low
      : requested;
}
