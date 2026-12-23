/// The sections of Settings, in the order of the list.
enum SettingsSectionId {
  /// Providers, their keys and models.
  aiProvider,

  /// Theme and text sizes.
  appearance,

  /// Default style and what the model may see.
  writing,

  /// Target language and own profiles.
  language,

  /// Global shortcuts.
  shortcuts,

  /// Permissions of macOS.
  permissions,

  /// Update checks.
  updates,

  /// Prompt and diagnostic logs.
  advanced,

  /// Version and links.
  about,
}
