import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/model_catalog.dart';
import 'package:make_it_sound_natural/models/reasoning_effort.dart';
import 'package:make_it_sound_natural/models/request_speed.dart';

void main() {
  test('provider and slug pairs are unique', () {
    final identities = ModelCatalog.models.map(
      (model) => '${model.provider}::${model.slug}',
    );
    expect(identities.toSet().length, identities.length);
  });

  test('no replaced slug names a catalog model', () {
    for (final model in ModelCatalog.models) {
      for (final slug in model.replaces) {
        final shipped = ModelCatalog.builtInModels(model.provider);
        expect(shipped.map((entry) => entry.slug), isNot(contains(slug)));
      }
    }
  });

  test('OpenRouter requires user-added models', () {
    expect(ModelCatalog.builtInModels(AppDefaults.openRouterProvider), isEmpty);
  });

  test('built-in lists are immutable', () {
    expect(
      () => ModelCatalog.builtInModels(AppDefaults.openAiProvider).clear(),
      throwsUnsupportedError,
    );
  });

  test('returns no models for an unknown provider', () {
    expect(ModelCatalog.builtInModels('unknown'), isEmpty);
  });

  test('offers speed only for OpenAI and Anthropic', () {
    expect(ModelCatalog.offersSpeed(AppDefaults.openAiProvider), isTrue);
    expect(ModelCatalog.offersSpeed(AppDefaults.anthropicProvider), isTrue);
    expect(ModelCatalog.offersSpeed(AppDefaults.openRouterProvider), isFalse);
    expect(ModelCatalog.offersSpeed('custom'), isFalse);
  });

  test('speed is limited only by the provider before a rewrite', () {
    for (final speed in RequestSpeed.values) {
      for (final entry in {
        AppDefaults.openAiProvider: speed,
        AppDefaults.anthropicProvider: speed == RequestSpeed.ultrafast
            ? RequestSpeed.fast
            : speed,
        AppDefaults.openRouterProvider: RequestSpeed.standard,
        'custom': RequestSpeed.standard,
      }.entries) {
        expect(
          ModelCatalog.effectiveSpeed(provider: entry.key, requested: speed),
          entry.value,
        );
      }
    }
  });

  test('only Anthropic maps None to Low before a rewrite', () {
    for (final effort in ReasoningEffort.values) {
      for (final provider in [
        AppDefaults.openAiProvider,
        AppDefaults.openRouterProvider,
        AppDefaults.anthropicProvider,
        'custom',
      ]) {
        expect(
          ModelCatalog.effectiveReasoning(
            provider: provider,
            requested: effort,
          ),
          provider == AppDefaults.anthropicProvider &&
                  effort == ReasoningEffort.none
              ? ReasoningEffort.low
              : effort,
        );
      }
    }
  });
}
