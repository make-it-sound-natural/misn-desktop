/// Source of a model in the picker.
enum ModelOrigin {
  /// Supplied with the app before a provider list is available.
  bundled,

  /// Returned by the provider.
  discovered,

  /// Added and editable by the user.
  custom,
}

/// One model option known by the app for an LLM provider.
class LlmModelEntry {
  /// Creates an LLM model entry.
  const LlmModelEntry({
    required this.provider,
    required this.slug,
    this.origin = ModelOrigin.custom,
    this.isHidden = false,
  });

  /// Creates an entry from persisted JSON.
  factory LlmModelEntry.fromJson(Map<String, Object?> json) {
    return LlmModelEntry(
      provider: json['provider'] as String? ?? '',
      slug: json['slug'] as String? ?? '',
      origin: switch (json['origin']) {
        'discovered' => ModelOrigin.discovered,
        _ =>
          json['isBuiltIn'] == true ? ModelOrigin.bundled : ModelOrigin.custom,
      },
      isHidden: json['isHidden'] as bool? ?? false,
    );
  }

  /// Provider id, for example `openrouter`.
  final String provider;

  /// Exact provider model slug.
  final String slug;

  /// How this entry was added.
  final ModelOrigin origin;

  /// Only manual entries can be renamed or removed.
  bool get isCustom => origin == ModelOrigin.custom;

  /// Whether the model is hidden from normal model selection.
  final bool isHidden;

  /// Converts this entry to persisted JSON.
  Map<String, Object?> toJson() {
    return {
      'provider': provider,
      'slug': slug,
      'isBuiltIn': !isCustom,
      if (origin == ModelOrigin.discovered) 'origin': origin.name,
      'isHidden': isHidden,
    };
  }

  /// Returns a copy with selected fields changed.
  LlmModelEntry copyWith({
    String? provider,
    String? slug,
    ModelOrigin? origin,
    bool? isHidden,
  }) {
    return LlmModelEntry(
      provider: provider ?? this.provider,
      slug: slug ?? this.slug,
      origin: origin ?? this.origin,
      isHidden: isHidden ?? this.isHidden,
    );
  }
}
