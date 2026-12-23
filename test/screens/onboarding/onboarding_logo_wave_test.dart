import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_logo_wave.dart';

void main() {
  const frame = 1 / 60;

  /// Lets the wave run for some [seconds]. Returns whether it still moves.
  bool run(
    OnboardingLogoWave wave,
    double seconds, {
    bool isShown = true,
    bool isFlowing = true,
  }) {
    var moves = true;
    for (var time = 0.0; time < seconds && moves; time += frame) {
      moves = wave.advance(frame, isShown: isShown, isFlowing: isFlowing);
    }
    return moves;
  }

  test('flows as long as it is told to, between two fixed ends', () {
    final wave = OnboardingLogoWave(isShown: true);
    final heights = <int>{};

    for (var i = 0; i < 20; i++) {
      expect(run(wave, 0.5), isTrue);
      final bounds = wave.path.getBounds();
      heights.add(bounds.height.round());
      expect(bounds.width, moreOrLessEquals(42, epsilon: 0.01));
      expect(bounds.height, lessThan(56), reason: 'it stays in the ring');
    }

    expect(heights.length, greaterThan(3));
  });

  test('has no corner that is seen in its size', () {
    final wave = OnboardingLogoWave(isShown: true);

    for (var i = 0; i < 6; i++) {
      final line = wave.path.computeMetrics().single;
      var before = line.getTangentForOffset(0)!.angle;
      for (var place = 0.05; place < line.length; place += 0.05) {
        final now = line.getTangentForOffset(place)!.angle;
        expect((now - before).abs(), lessThan(6 * math.pi / 180));
        before = now;
      }
      run(wave, 0.4);
    }
  });

  test('comes to rest without haste', () {
    final wave = OnboardingLogoWave(isShown: true);

    double middle() {
      final line = wave.path.computeMetrics().single;
      return line.getTangentForOffset(line.length / 2)!.position.dy;
    }

    /// The longest way that its middle goes in one frame of [seconds].
    double fastest(double seconds, {required bool isFlowing}) {
      var longest = 0.0;
      for (var time = 0.0; time < seconds; time += frame) {
        final before = middle();
        wave.advance(frame, isShown: true, isFlowing: isFlowing);
        longest = math.max(longest, (middle() - before).abs());
      }
      return longest;
    }

    final flowing = fastest(8, isFlowing: true);
    for (var i = 0; i < 10; i++) {
      run(wave, 1.13);
      expect(fastest(2, isFlowing: false), lessThan(2 * flowing));
    }

    expect(wave.isSettled(isShown: true, isFlowing: false), isTrue);
    expect(wave.isSettled(isShown: true, isFlowing: true), isFalse);
    expect(run(wave, 0.1), isTrue, reason: 'it flows on when somebody comes');
  });

  test('sinks back into the wave of the logo', () {
    final wave = OnboardingLogoWave(isShown: true);
    run(wave, 0.7);

    expect(run(wave, 5, isShown: false, isFlowing: false), isFalse);

    final bounds = wave.path.getBounds();
    expect(bounds.height, moreOrLessEquals(2 * 12.9, epsilon: 0.1));
    expect(bounds.center.dy, moreOrLessEquals(0, epsilon: 0.01));
  });

  test('stands still at once when it has to', () {
    final wave = OnboardingLogoWave(isShown: true);
    run(wave, 0.7);

    wave.settle(isShown: true);

    expect(wave.isSettled(isShown: true, isFlowing: false), isTrue);
    expect(
      wave.path.getBounds(),
      (OnboardingLogoWave(
        isShown: true,
      )..settle(isShown: true)).path.getBounds(),
    );
  });
}
