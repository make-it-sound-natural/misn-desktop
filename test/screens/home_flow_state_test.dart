import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/home_flow_state.dart';

void main() {
  CorrectionVariant variant(String label) => CorrectionVariant(
    kind: CorrectionVariantKind.tryParseLabel(label)!,
    text: '$label text',
  );

  group('HomeFlowState', () {
    test('starts empty', () {
      const state = HomeFlowState.empty();

      expect(state.phase, HomeFlowPhase.empty);
      expect(state.variants, isEmpty);
      expect(state.selectedIndex, isNull);
      expect(state.isProcessing, isFalse);
      expect(state.hasVariants, isFalse);
    });

    test('processing preserves variants and selection', () {
      final variants = [variant('Balanced'), variant('Formal')];
      final state = const HomeFlowState.empty()
          .withVariants(variants, selectedIndex: 1)
          .startProcessing();

      expect(state.phase, HomeFlowPhase.processing);
      expect(state.variants, variants);
      expect(state.selectedIndex, 1);
      expect(state.isProcessing, isTrue);
    });

    test('stopProcessing restores previous variant state', () {
      final variants = [variant('Balanced'), variant('Formal')];
      final state = const HomeFlowState.empty()
          .withVariants(variants, selectedIndex: 1)
          .startProcessing()
          .stopProcessing();

      expect(state.phase, HomeFlowPhase.variants);
      expect(state.variants, variants);
      expect(state.selectedIndex, 1);
      expect(state.isProcessing, isFalse);
    });

    test('withVariants stores selected index', () {
      final variants = [variant('Balanced'), variant('Formal')];
      final state = const HomeFlowState.empty().withVariants(
        variants,
        selectedIndex: 1,
      );

      expect(state.phase, HomeFlowPhase.variants);
      expect(state.variants, variants);
      expect(state.selectedIndex, 1);
      expect(state.hasVariants, isTrue);
    });

    test('clearSelection keeps variants', () {
      final variants = [variant('Balanced'), variant('Formal')];
      final state = const HomeFlowState.empty()
          .withVariants(variants, selectedIndex: 1)
          .clearSelection();

      expect(state.phase, HomeFlowPhase.variants);
      expect(state.variants, variants);
      expect(state.selectedIndex, isNull);
    });

    test('invalid select is no-op', () {
      final variants = [variant('Balanced')];
      final state = const HomeFlowState.empty().withVariants(
        variants,
        selectedIndex: 0,
      );

      expect(state.selectVariant(-1, applied: true), same(state));
      expect(state.selectVariant(1, applied: true), same(state));
    });
  });

  group('HomeFlowState applied selection', () {
    test('pre-selection after a run does not count as applied', () {
      final state = const HomeFlowState.empty().withVariants(
        [variant('Balanced'), variant('Formal')],
        selectedIndex: 1,
      );

      expect(state.selectedIndex, 1);
      expect(state.appliedIndex, isNull);
    });

    test('selectVariant records what the native side reported', () {
      final state = const HomeFlowState.empty().withVariants(
        [variant('Balanced'), variant('Formal')],
        selectedIndex: 0,
      );

      expect(state.selectVariant(1, applied: true).selectedIndex, 1);
      expect(state.selectVariant(1, applied: true).appliedIndex, 1);
      // A declined replacement leaves the text on the clipboard only, so the
      // card must not claim it was applied.
      expect(state.selectVariant(1, applied: false).appliedIndex, isNull);
      expect(state.selectVariant(1, applied: false).selectedIndex, 1);
    });

    test('a second run drops the applied flag', () {
      final state = const HomeFlowState.empty()
          .withVariants([
            variant('Balanced'),
            variant('Formal'),
          ], selectedIndex: 0)
          .selectVariant(1, applied: true)
          .withVariants([variant('Casual')], selectedIndex: 0);

      expect(
        state.appliedIndex,
        isNull,
        reason: 'fresh results must not inherit a stale Applied badge',
      );
    });

    test('clearSelection drops the applied flag', () {
      final state = const HomeFlowState.empty()
          .withVariants([variant('Balanced')], selectedIndex: 0)
          .selectVariant(0, applied: true)
          .clearSelection();

      expect(state.selectedIndex, isNull);
      expect(state.appliedIndex, isNull);
    });

    test('processing round-trip preserves the applied flag', () {
      final applied = const HomeFlowState.empty()
          .withVariants([variant('Balanced')], selectedIndex: 0)
          .selectVariant(0, applied: true);
      final state = applied.startProcessing().stopProcessing();

      expect(state.selectedIndex, 0);
      expect(state.appliedIndex, 0);
    });
  });

  group('HomeFlowState run', () {
    test('knows the text and who has started it', () {
      final state = const HomeFlowState.empty().startProcessing(
        text: 'a text',
        starter: RewriteStarter.shortcut,
      );

      expect(state.run?.text, 'a text');
      expect(state.run?.starter, RewriteStarter.shortcut);
      expect(state.stopProcessing().run, isNull);
    });

    test('keeps the text behind the variants', () {
      final first = const HomeFlowState.empty()
          .startProcessing(text: 'first')
          .withVariants([variant('Balanced')], selectedIndex: 0);
      expect(first.sourceText, 'first');
      expect(first.run, isNull);

      final second = first.startProcessing(text: 'second');
      expect(second.sourceText, 'first', reason: 'its variants still show');
      expect(second.stopProcessing().sourceText, 'first');
      expect(
        second.withVariants([variant('Balanced')]).sourceText,
        'second',
      );
    });
  });

  group('HomeFlowState corrections', () {
    final three = const HomeFlowState.empty().withVariants([
      variant('Balanced'),
      variant('Casual'),
      variant('Formal'),
    ], selectedIndex: 0);

    test('opening them highlights the variant', () {
      final state = three.openCorrections(2);

      expect(state.openedIndex, 2);
      expect(state.selectedIndex, 2);
      expect(state.openCorrections(null).openedIndex, isNull);
      expect(state.openCorrections(null).selectedIndex, 2);
      expect(three.openCorrections(3), same(three));
    });

    test('they follow the highlight while they are open', () {
      expect(three.chooseVariant(1).openedIndex, isNull);
      expect(three.openCorrections(2).chooseVariant(1).openedIndex, 1);
      expect(
        three.openCorrections(2).selectVariant(1, applied: true).openedIndex,
        1,
      );
    });

    test('a new run keeps them open for the new selection', () {
      final state = three
          .openCorrections(2)
          .startProcessing(text: 'again')
          .withVariants(three.variants, selectedIndex: 0);

      expect(state.openedIndex, 0);
    });

    test('they are not open while there is nothing to show', () {
      final state = three
          .openCorrections(2)
          .startProcessing()
          .failWithAuthFailure(providerName: 'OpenAI');

      expect(state.openedIndex, isNull);
    });
  });

  test('choosing another variant leaves the applied one in place', () {
    final state = const HomeFlowState.empty()
        .withVariants([variant('Balanced'), variant('Formal')])
        .selectVariant(0, applied: true)
        .chooseVariant(1);

    expect(state.selectedIndex, 1);
    expect(state.appliedIndex, 0);
  });

  group('markApplied', () {
    test('moves the applied mark and leaves the highlight', () {
      final state = const HomeFlowState.empty()
          .withVariants([variant('Balanced'), variant('Formal')])
          .chooseVariant(1)
          .markApplied(0);

      expect(state.selectedIndex, 1);
      expect(state.appliedIndex, 0);
    });

    test('takes the mark away', () {
      final state = const HomeFlowState.empty()
          .withVariants([variant('Balanced')])
          .selectVariant(0, applied: true)
          .markApplied(null);

      expect(state.selectedIndex, 0);
      expect(state.appliedIndex, isNull);
    });

    test('knows only the variants that are there', () {
      final state = const HomeFlowState.empty().withVariants([
        variant('Balanced'),
      ]);

      expect(state.markApplied(3), same(state));
    });
  });

  group('HomeFlowState auth-failure phase', () {
    test('keeps what the provider said until the next run', () {
      final state = const HomeFlowState.empty().failWithAuthFailure(
        providerName: 'OpenRouter',
        message: 'No such key',
      );

      expect(state.errorMessage, 'No such key');
      expect(state.stopProcessing().errorMessage, 'No such key');
      expect(state.startProcessing().errorMessage, isEmpty);
    });

    test('failWithAuthFailure enters error and clears variants', () {
      final state = const HomeFlowState.empty()
          .withVariants([variant('Balanced')], selectedIndex: 0)
          .startProcessing()
          .failWithAuthFailure(providerName: 'OpenRouter');

      expect(state.phase, HomeFlowPhase.error);
      expect(state.variants, isEmpty);
      expect(state.selectedIndex, isNull);
      expect(state.errorProviderName, 'OpenRouter');
    });

    test('startProcessing from error clears the error', () {
      final state = const HomeFlowState.empty()
          .failWithAuthFailure(providerName: 'OpenAI')
          .startProcessing();

      expect(state.phase, HomeFlowPhase.processing);
      expect(state.errorProviderName, isNull);
    });

    test('new variants replace the error state', () {
      final state = const HomeFlowState.empty()
          .failWithAuthFailure(providerName: 'OpenAI')
          .withVariants([variant('Casual')], selectedIndex: 0);

      expect(state.phase, HomeFlowPhase.variants);
      expect(state.errorProviderName, isNull);
    });

    test('a run that is cancelled brings the error back', () {
      final state = const HomeFlowState.empty()
          .startProcessing(text: 'one')
          .failWithAuthFailure(providerName: 'OpenAI', message: 'No such key')
          .startProcessing(text: 'two')
          .stopProcessing();

      expect(state.phase, HomeFlowPhase.error);
      expect(state.errorProviderName, 'OpenAI');
      expect(state.errorMessage, 'No such key');
      expect(state.sourceText, 'one');
    });

    test('a run that fails for another reason ends the error', () {
      final state = const HomeFlowState.empty()
          .startProcessing(text: 'one')
          .failWithAuthFailure(providerName: 'OpenAI', message: 'No such key')
          .startProcessing(text: 'two')
          .failProcessing();

      expect(state.phase, HomeFlowPhase.empty);
      expect(state.errorProviderName, isNull);
      expect(state.startProcessing().stopProcessing().errorMessage, isEmpty);
    });

    test('results end the error for good', () {
      final state = const HomeFlowState.empty()
          .failWithAuthFailure(providerName: 'OpenAI')
          .startProcessing()
          .withVariants([variant('Casual')])
          .startProcessing()
          .stopProcessing();

      expect(state.phase, HomeFlowPhase.variants);
      expect(state.errorProviderName, isNull);
    });

    test('stopProcessing after an error keeps the error visible', () {
      final state = const HomeFlowState.empty()
          .failWithAuthFailure(providerName: 'OpenAI')
          .stopProcessing();

      expect(state.phase, HomeFlowPhase.error);
      expect(state.errorProviderName, 'OpenAI');
    });
  });
}
