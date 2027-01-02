import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/ai_provider_actions.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/ai_provider_settings.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/model_picker_row.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_group.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_listing.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_notes.dart';
import 'package:make_it_sound_natural/screens/settings/reasoning_effort_row.dart';
import 'package:make_it_sound_natural/screens/settings/request_speed_row.dart';
import 'package:make_it_sound_natural/screens/settings/settings_status.dart';
import 'package:make_it_sound_natural/services/model_discovery.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/widgets/app_animated_rows.dart';
import 'package:make_it_sound_natural/widgets/app_button_label.dart';
import 'package:make_it_sound_natural/widgets/app_fold.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_settings_row.dart';
import 'package:make_it_sound_natural/widgets/app_settings_rows.dart';
import 'package:make_it_sound_natural/widgets/hosted_account_rows.dart';
import 'package:make_it_sound_natural/widgets/hosted_route_choice.dart';

/// The page AI provider: the model that rewrites, how it works, and all
/// providers with their keys and models.
///
/// The user selects only a model. Its provider comes with it.
class AiProviderSettingsSection extends StatelessWidget {
  /// Creates the page.
  const AiProviderSettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final account = ShortcutService().account;
    if (account == null) return const _DirectProvider();
    return ListenableBuilder(
      listenable: account,
      builder: (context, _) => switch (account.mode) {
        ProcessingMode.byok => const _DirectProvider(),
        ProcessingMode.undecided => Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: HostedRouteChoice(account: account),
        ),
        ProcessingMode.misn => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HostedErrorNote(account: account),
            AppSettingsRow(
              title: l10n.misnOwnDirect,
              trailing: OutlinedButton(
                key: const Key('misn-byok'),
                onPressed: () => unawaited(account.select(ProcessingMode.byok)),
                child: Text(l10n.misnUseOwn),
              ),
            ),
          ],
        ),
      },
    );
  }
}

class _DirectProvider extends StatefulWidget {
  const _DirectProvider();

  @override
  State<_DirectProvider> createState() => _AiProviderSettingsSectionState();
}

class _AiProviderSettingsSectionState extends State<_DirectProvider> {
  late final AiProviderSettings _settings;
  late final _actions = AiProviderActions(context, _settings);

  @override
  void initState() {
    super.initState();
    _settings = AiProviderSettings(
      discovery: ModelDiscoveryScope.read(context),
      onReload: SettingsStatusScope.maybeRead(context)?.refresh,
    );
    unawaited(_settings.open());
  }

  @override
  void dispose() {
    _settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _settings,
    // What is here from the start does not move, so nothing is shown before
    // everything is known. This takes a few milliseconds.
    builder: (context, _) => _settings.isLoaded
        ? _Page(settings: _settings, actions: _actions)
        : const SizedBox.shrink(),
  );
}

/// Everything below the title.
class _Page extends StatelessWidget {
  const _Page({required this.settings, required this.actions});

  final AiProviderSettings settings;
  final AiProviderActions actions;

  @override
  Widget build(BuildContext context) {
    final (:provider, :model) = settings.selection;
    final selected = settings.selectedProvider;
    final refusal = selected?.refusal;
    final missing = settings.missing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppFold(
          child: selected == null || refusal == null
              ? null
              : Padding(
                  padding: const EdgeInsets.only(top: 14, bottom: 8),
                  child: RefusedKeyNote(
                    provider: selected,
                    reason: refusal,
                    onChangeKey: () => unawaited(actions.editKey(selected)),
                  ),
                ),
        ),
        ModelPickerRow(settings: settings, onSelected: actions.select),
        AppFold(
          child: missing == null
              ? null
              : Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: MissingSetupNote(
                    missing: missing,
                    provider: selected,
                    onAddModel: () => unawaited(actions.addModel()),
                    onSetKey: (provider) =>
                        unawaited(actions.editKey(provider)),
                  ),
                ),
        ),
        AppFold(
          child: model.isEmpty
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Divider(),
                    ReasoningEffortRow(provider: provider, model: model),
                    const Divider(),
                    RequestSpeedRow(provider: provider, model: model),
                  ],
                ),
        ),
        _ProvidersHeader(settings: settings, actions: actions),
        AppAnimatedRows<ProviderListing>(
          items: settings.providers,
          idOf: (provider) => provider.id,
          entrance: AppRowEntrance.reveal,
          itemBuilder: (context, provider) => ProviderGroup(
            provider: provider,
            settings: settings,
            actions: actions,
          ),
        ),
        const SizedBox(height: 18),
        AppParagraph(
          AppLocalizations.of(context)!.customProviderCompatibilityNote,
          style: AppTextStyles.dimOf(context),
        ),
      ],
    );
  }
}

/// Begins the list of all providers, with the buttons that make it longer.
class _ProvidersHeader extends StatelessWidget {
  const _ProvidersHeader({required this.settings, required this.actions});

  final AiProviderSettings settings;
  final AiProviderActions actions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AppSettingsGroup(
      title: l10n.providersAndModels,
      note: l10n.apiKeySecurityNote,
      actions: [
        OutlinedButton(
          key: const Key('apiProvider-addProvider'),
          onPressed: () => unawaited(actions.addProvider()),
          child: AppButtonLabel(icon: AppIcons.plus, text: l10n.addProvider),
        ),
        OutlinedButton(
          key: const Key('apiProvider-addModel'),
          onPressed: () => unawaited(actions.addModel()),
          child: AppButtonLabel(icon: AppIcons.plus, text: l10n.addModel),
        ),
        // While it is at work it looks as usual and keeps the focus.
        IgnorePointer(
          ignoring: settings.isRefreshing,
          child: OutlinedButton(
            key: const Key('apiProvider-refreshModels'),
            onPressed: settings.canRefresh
                ? () => unawaited(actions.refreshModels())
                : null,
            child: AppButtonLabel(
              icon: AppIcons.refresh,
              text: l10n.refreshModels,
              isBusy: settings.isRefreshing,
            ),
          ),
        ),
      ],
    );
  }
}
