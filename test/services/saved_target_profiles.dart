import 'dart:convert';

import 'package:make_it_sound_natural/models/target_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A profile that the user has made.
TargetProfile ownProfile(
  String id, {
  String? name,
  String instruction = 'Warm and short.',
}) => TargetProfile(
  id: id,
  name: name ?? 'Profile $id',
  instruction: instruction,
  source: TargetProfileSource.custom,
);

/// Puts the own [profiles] into the settings, with the one that has the id
/// [chosen] in use.
void saveTargetProfiles(List<TargetProfile> profiles, {String? chosen}) =>
    SharedPreferences.setMockInitialValues({
      'target_profile_custom_profiles': jsonEncode([
        for (final profile in profiles) profile.toJson(),
      ]),
      'target_profile_selected_id': ?chosen,
      'target_profile_selection_confirmed': chosen != null,
    });
