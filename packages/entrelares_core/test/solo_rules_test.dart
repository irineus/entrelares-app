import 'package:entrelares_core/entrelares_core.dart';
import 'package:test/test.dart';

void main() {
  const ana = MemberView(id: 1, fullName: 'Ana');
  const bruno = MemberView(id: 2, fullName: 'Bruno');
  const pending = MemberView(
      id: 3, fullName: 'Eva', isActiveMember: false, isPendingMember: true);
  const departed = MemberView(id: 4, fullName: 'Caio', isActiveMember: false);
  const viewer = MemberView(id: 5, fullName: 'Vó', isViewer: true);

  group('isSoloFamily (F-137)', () {
    test('one live account is solo, whoever else is only a name', () {
      expect(isSoloFamily([ana]), isTrue);
      expect(isSoloFamily([ana, pending]), isTrue);
      expect(isSoloFamily([ana, departed]), isTrue);
      expect(isSoloFamily([ana, viewer]), isTrue);
      expect(isSoloFamily([ana, pending, departed, viewer]), isTrue);
    });

    test('two live accounts are not, and neither is an unloaded roster', () {
      expect(isSoloFamily([ana, bruno]), isFalse);
      expect(isSoloFamily([ana, bruno, pending]), isFalse);
      expect(isSoloFamily(const []), isFalse);
    });
  });

  group('soloDayAssignment (F-137)', () {
    test('rewrites the plan by default', () {
      expect(
          soloDayAssignment(
              storedScheduledParentId: 1, carerId: 3, markSwapped: false),
          (scheduledParentId: 3, actualParentId: null));
    });

    test('keeps the plan and marks the day when asked', () {
      expect(
          soloDayAssignment(
              storedScheduledParentId: 1, carerId: 3, markSwapped: true),
          (scheduledParentId: 1, actualParentId: 3));
    });

    test('going back to the planned carer clears the mark', () {
      expect(
          soloDayAssignment(
              storedScheduledParentId: 1, carerId: 1, markSwapped: true),
          (scheduledParentId: 1, actualParentId: null));
    });

    test('an unplanned day has no plan to keep', () {
      for (final stored in [null, 0]) {
        expect(
            soloDayAssignment(
                storedScheduledParentId: stored, carerId: 3, markSwapped: true),
            (scheduledParentId: 3, actualParentId: null));
      }
    });
  });

  test('canMarkSoloSwap needs a plan for somebody else', () {
    expect(canMarkSoloSwap(storedScheduledParentId: 1, carerId: 3), isTrue);
    expect(canMarkSoloSwap(storedScheduledParentId: 1, carerId: 1), isFalse);
    expect(canMarkSoloSwap(storedScheduledParentId: 0, carerId: 3), isFalse);
    expect(canMarkSoloSwap(storedScheduledParentId: null, carerId: 3), isFalse);
    expect(canMarkSoloSwap(storedScheduledParentId: 1, carerId: null), isFalse);
    expect(canMarkSoloSwap(storedScheduledParentId: 1, carerId: 0), isFalse);
  });
}
