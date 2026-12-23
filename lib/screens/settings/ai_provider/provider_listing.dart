import 'package:flutter/foundation.dart';
import 'package:make_it_sound_natural/models/llm_model_entry.dart';
import 'package:make_it_sound_natural/models/llm_provider_entry.dart';

/// A provider together with one of its models. Both are empty when the user
/// has not chosen a model.
typedef ModelSelection = ({String provider, String model});

/// Whether the API key of a provider is there.
enum ApiKeyStatus {
  /// The Keychain has a key.
  saved,

  /// The user has not set a key yet.
  missing,

  /// macOS does not hand out the keys at the moment.
  locked,
}

/// What is missing before a text can be rewritten.
enum MissingSetup {
  /// No provider has a model.
  models,

  /// Every model is hidden.
  visibleModels,

  /// The provider of the selected model has no API key.
  key,

  /// macOS does not hand out the key of the selected provider.
  keychain,
}

/// A provider with everything that the settings show about it.
@immutable
class ProviderListing {
  /// Creates a listing.
  const ProviderListing({
    required this.entry,
    required this.keyStatus,
    required this.refusal,
    required this.models,
  });

  /// Its name, its address, and who has added it.
  final LlmProviderEntry entry;

  /// Whether its API key is there.
  final ApiKeyStatus keyStatus;

  /// Why the provider has refused the saved key, in its own words. Null when
  /// it has not refused it.
  final String? refusal;

  /// All of its models, also the hidden ones.
  final List<LlmModelEntry> models;

  /// The models that the user can select.
  Iterable<LlmModelEntry> get visibleModels =>
      models.where((model) => !model.isHidden);

  /// The id under which everything of this provider is saved.
  String get id => entry.id;

  /// The name that the user knows.
  String get name => entry.displayName;
}
