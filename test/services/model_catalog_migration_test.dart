import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/model_catalog.dart';
import 'package:make_it_sound_natural/models/llm_model_entry.dart';
import 'package:make_it_sound_natural/services/model_catalog_migration.dart';
import 'package:make_it_sound_natural/services/model_catalog_service.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const successors = {
    'gpt-5.4-nano': 'gpt-6-luna',
    'gpt-5.4-mini': 'gpt-6.1-terra',
    'gpt-5.4': 'gpt-6.1-sol',
    'gpt-5.5': 'gpt-6.1-sol',
  };

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  for (final pair in successors.entries) {
    test(
      'moves each replaced selected model to its successor: ${pair.key}',
      () async {
        SharedPreferences.setMockInitialValues({
          'api_provider': AppDefaults.openAiProvider,
          'openai_model': pair.key,
        });
        final settings = SettingsService();
        const catalog = ModelCatalogService();

        await ModelCatalogMigration(
          catalogService: catalog,
          settingsService: settings,
        ).run();

        expect(await settings.getModel(), pair.value);
        expect(await settings.getProvider(), AppDefaults.openAiProvider);
      },
    );
  }

  test('carries hidden state from a replaced model to its successor', () async {
    SharedPreferences.setMockInitialValues({
      'llm_hidden_models': ['openai::gpt-5.4-mini'],
    });

    await ModelCatalogMigration().run();

    expect(await const ModelCatalogService().hiddenSlugs('openai'), {
      'gpt-6.1-terra',
    });
    expect(
      await const ModelCatalogService().visibleModelSlugs('openai'),
      isNot(contains('gpt-6.1-terra')),
    );
  });

  test(
    'hides a shared successor only when all its replaced models were hidden',
    () async {
      for (final oldHidden in [
        ['gpt-5.4'],
        ['gpt-5.5'],
        ['gpt-5.4', 'gpt-5.5'],
      ]) {
        SharedPreferences.setMockInitialValues({
          'llm_hidden_models': [for (final slug in oldHidden) 'openai::$slug'],
        });

        await ModelCatalogMigration().run();

        expect(
          await const ModelCatalogService().hiddenSlugs('openai'),
          oldHidden.length == 2 ? {'gpt-6.1-sol'} : isEmpty,
        );
      }
    },
  );

  test(
    'keeps a provider fully hidden when replacing its last hidden model',
    () async {
      SharedPreferences.setMockInitialValues({
        'llm_hidden_models': [
          'openai::gpt-5.4-mini',
          'openai::gpt-6-luna',
          'openai::gpt-6.1-sol',
          'openai::gpt-6-astra',
        ],
      });

      await ModelCatalogMigration().run();

      expect(
        await const ModelCatalogService().visibleModelSlugs('openai'),
        isEmpty,
      );
      expect(
        await const ModelCatalogService().hiddenSlugs('openai'),
        contains('gpt-6.1-terra'),
      );
      expect(
        await const ModelCatalogService().hiddenSlugs('openai'),
        isNot(contains('gpt-5.4-mini')),
      );
    },
  );

  for (final hidden in [false, true]) {
    test(
      'removes custom entries that duplicate a built-in and keeps its '
      'hidden state: $hidden',
      () async {
        SharedPreferences.setMockInitialValues({
          'llm_custom_models': [
            jsonEncode(
              const LlmModelEntry(
                provider: 'openai',
                slug: 'gpt-6.1-sol',
              ).toJson(),
            ),
          ],
          'llm_hidden_models': [if (hidden) 'openai::gpt-6.1-sol'],
        });

        await ModelCatalogMigration().run();

        final entries = (await const ModelCatalogService().allModels(
          'openai',
        )).where((model) => model.slug == 'gpt-6.1-sol');
        expect(entries, hasLength(1));
        expect(entries.single.origin, ModelOrigin.bundled);
        expect(entries.single.isHidden, hidden);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getStringList('llm_custom_models'), isEmpty);
      },
    );
  }

  test('leaves custom models with replaced slugs alone', () async {
    final custom = jsonEncode(
      const LlmModelEntry(provider: 'openai', slug: 'gpt-5.5').toJson(),
    );
    SharedPreferences.setMockInitialValues({
      'api_provider': 'openai',
      'openai_model': 'gpt-5.5',
      'llm_custom_models': [custom],
      'llm_hidden_models': ['openai::gpt-5.5'],
    });

    await ModelCatalogMigration().run();

    final prefs = await SharedPreferences.getInstance();
    expect(await SettingsService().getModel(), 'gpt-5.5');
    expect(prefs.getStringList('llm_custom_models'), [custom]);
    expect(await const ModelCatalogService().hiddenSlugs('openai'), {
      'gpt-5.5',
    });
  });

  test('drops hidden ids of replaced models', () async {
    SharedPreferences.setMockInitialValues({
      'llm_hidden_models': [
        for (final slug in successors.keys) 'openai::$slug',
        'openai::unrelated-model',
        'openrouter::gpt-5.5',
      ],
    });

    await ModelCatalogMigration().run();

    expect(await const ModelCatalogService().hiddenSlugs('openai'), {
      'gpt-6-luna',
      'gpt-6.1-terra',
      'gpt-6.1-sol',
      'unrelated-model',
    });
    expect(await const ModelCatalogService().hiddenSlugs('openrouter'), {
      'gpt-5.5',
    });
  });

  test('second run changes nothing', () async {
    SharedPreferences.setMockInitialValues({
      'api_provider': 'openai',
      'openai_model': 'gpt-5.4-mini',
      'llm_custom_models': [
        jsonEncode(
          const LlmModelEntry(provider: 'openai', slug: 'gpt-6.1-sol').toJson(),
        ),
      ],
      'llm_hidden_models': ['openai::gpt-5.4-mini'],
    });
    final migration = ModelCatalogMigration();
    await migration.run();
    final prefs = await SharedPreferences.getInstance();
    final firstRun = {
      for (final key in prefs.getKeys()) key: prefs.get(key),
    };

    await migration.run();

    expect({for (final key in prefs.getKeys()) key: prefs.get(key)}, firstRun);
  });

  for (final provider in [
    AppDefaults.anthropicProvider,
    AppDefaults.openRouterProvider,
  ]) {
    test('leaves non-OpenAI providers untouched: $provider', () async {
      final custom = jsonEncode(
        LlmModelEntry(provider: provider, slug: 'gpt-5.5').toJson(),
      );
      SharedPreferences.setMockInitialValues({
        'api_provider': provider,
        'openai_model': 'gpt-5.5',
        'llm_custom_models': [custom],
        'llm_hidden_models': ['$provider::gpt-5.5'],
      });

      await ModelCatalogMigration().run();

      final prefs = await SharedPreferences.getInstance();
      expect(await SettingsService().getProvider(), provider);
      expect(await SettingsService().getModel(), 'gpt-5.5');
      expect(prefs.getStringList('llm_custom_models'), [custom]);
      expect(await const ModelCatalogService().hiddenSlugs(provider), {
        'gpt-5.5',
      });
    });
  }

  group('plan', () {
    final openAi = ModelCatalog.builtInModels(AppDefaults.openAiProvider);

    test('a custom successor keeps its own hidden state', () {
      final plan = ModelCatalogMigration.plan(
        builtIns: openAi,
        customSlugs: {'gpt-6.1-sol', 'gpt-6-luna'},
        hiddenSlugs: {'gpt-5.4', 'gpt-5.5', 'gpt-5.4-nano'},
        selectedModel: 'gpt-6.1-sol',
      );

      expect(plan.hiddenSuccessors, isEmpty);
      expect(plan.forgottenHiddenSlugs, {'gpt-5.4', 'gpt-5.5', 'gpt-5.4-nano'});
      expect(plan.removedDuplicates, {'gpt-6.1-sol', 'gpt-6-luna'});
      expect(plan.selectedModel, isNull);
    });

    test('hides a successor whose replaced models were all hidden', () {
      final plan = ModelCatalogMigration.plan(
        builtIns: openAi,
        customSlugs: const {},
        hiddenSlugs: {'gpt-5.4', 'gpt-5.5', 'gpt-5.4-mini', 'gpt-5.4-nano'},
      );

      expect(plan.hiddenSuccessors, {
        'gpt-6-luna',
        'gpt-6.1-terra',
        'gpt-6.1-sol',
      });
    });

    test('ignores a replaced slug the user added as a custom model', () {
      final plan = ModelCatalogMigration.plan(
        builtIns: openAi,
        customSlugs: {'gpt-5.5'},
        hiddenSlugs: {'gpt-5.5'},
        selectedModel: 'gpt-5.5',
      );

      expect(plan.hiddenSuccessors, isEmpty);
      expect(plan.forgottenHiddenSlugs, isEmpty);
      expect(plan.selectedModel, isNull);
    });

    test('selects the successor of a replaced selected model', () {
      final plan = ModelCatalogMigration.plan(
        builtIns: openAi,
        customSlugs: const {},
        hiddenSlugs: const {},
        selectedModel: 'gpt-5.4-mini',
      );

      expect(plan.selectedModel, 'gpt-6.1-terra');
    });

    test('plans nothing for up-to-date state', () {
      final plan = ModelCatalogMigration.plan(
        builtIns: openAi,
        customSlugs: {'my-model'},
        hiddenSlugs: {'gpt-6-astra'},
        selectedModel: 'gpt-6-luna',
      );

      expect(plan.removedDuplicates, isEmpty);
      expect(plan.hiddenSuccessors, isEmpty);
      expect(plan.forgottenHiddenSlugs, isEmpty);
      expect(plan.selectedModel, isNull);
    });
  });

  test('keeps a visible custom successor selected and visible', () async {
    SharedPreferences.setMockInitialValues({
      'api_provider': 'openai',
      'openai_model': 'gpt-6.1-sol',
      'llm_custom_models': [
        jsonEncode(
          const LlmModelEntry(provider: 'openai', slug: 'gpt-6.1-sol').toJson(),
        ),
      ],
      'llm_hidden_models': ['openai::gpt-5.4', 'openai::gpt-5.5'],
    });

    await ModelCatalogMigration().run();

    expect(await SettingsService().getModel(), 'gpt-6.1-sol');
    expect(
      await const ModelCatalogService().visibleModelSlugs('openai'),
      contains('gpt-6.1-sol'),
    );
    expect(await const ModelCatalogService().hiddenSlugs('openai'), isEmpty);
  });
}
