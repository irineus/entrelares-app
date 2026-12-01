// U-69 (owner, 01/12/2026) — "ofereça para o primeiro responsável colocar o
// nome da criança para personalizar melhor o convite". While the family has no
// child, the invite form offers the child's first name, OPTIONAL; when typed,
// the child is ADDED to the family (the Crianças page's own `add_child`) before
// the invitation leaves, so the e-mail and the preview can name them.
import 'package:entrelares_core/entrelares_core.dart';
import 'package:entrelares_db_contracts/models/child.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'family_page_test.dart' as fam;

const _agendaOn = {'feature.child_agenda': 'true'};
const _field = ValueKey('invite-child-name');

void main() {
  final l = Localization(AppLanguage.ptBr);

  Future<void> fillInvite(WidgetTester tester) async {
    await fam.enterInviteName(tester, l);
    await tester.enterText(
        find.widgetWithText(TextField, l[K.commonEmail]), 'pai@example.com');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Pai'));
    await tester.pumpAndSettle();
  }

  testWidgets('a family with no child is offered the name, and it becomes a '
      'child of the family before the invitation is mailed', (tester) async {
    final ds = fam.source(plan: 'premium', settings: _agendaOn);
    await fam.pumpFamily(tester, ds, onOpenChildren: () {});

    expect(find.byKey(_field), findsOne);
    await fillInvite(tester);
    await tester.enterText(find.byKey(_field), '  Lia ');
    await tester.tap(find.text(l[K.famSendInvite]));
    await tester.pumpAndSettle();

    expect(ds.childWrites, ['add:Lia']);
    expect(ds.children.single.firstName, 'Lia');
    expect(ds.addedPending, hasLength(1));
    expect(ds.mailedInvitations, hasLength(1));
  });

  testWidgets('blank is fine: the invitation goes without a child',
      (tester) async {
    final ds = fam.source(plan: 'premium', settings: _agendaOn);
    await fam.pumpFamily(tester, ds, onOpenChildren: () {});

    await fillInvite(tester);
    await tester.tap(find.text(l[K.famSendInvite]));
    await tester.pumpAndSettle();

    expect(ds.childWrites, isEmpty);
    expect(ds.mailedInvitations, hasLength(1));
  });

  testWidgets('a refused name stops before any member or invitation exists',
      (tester) async {
    final ds = fam.source(plan: 'premium', settings: _agendaOn)
      ..throwOnChildWrite = Exception('Já existe uma criança com esse nome');
    await fam.pumpFamily(tester, ds, onOpenChildren: () {});

    await fillInvite(tester);
    await tester.enterText(find.byKey(_field), 'Lia');
    await tester.tap(find.text(l[K.famSendInvite]));
    await tester.pumpAndSettle();

    expect(ds.addedPending, isEmpty);
    expect(ds.mailedInvitations, isEmpty);
  });

  testWidgets('a family that already has a child is not asked again',
      (tester) async {
    final ds = fam.source(plan: 'premium', settings: _agendaOn)
      ..children = [Child(id: 1, familyId: 7, firstName: 'Lia', sortOrder: 0)];
    await fam.pumpFamily(tester, ds, onOpenChildren: () {});
    expect(find.byKey(_field), findsNothing);
  });
}
