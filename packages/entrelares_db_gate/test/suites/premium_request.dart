import 'package:entrelares_db_gate/entrelares_db_gate.dart';
import 'package:test/test.dart';

import '_helpers.dart';

/// F-102 — `request_premium_from_admin(p_gate)`: a non-admin member tells the
/// family's admins they want Premium. ONE notification per live admin (type
/// `premium_request`, params kind/name/gate, the catalog's PT-BR sentence), at
/// most once per requester per São Paulo day; an admin, a Premium family and a
/// second ask on the same day are refused. Who may pay does not change.
void premiumRequestTests(GateFixture fx) {
  Future<void> plan(ThrowawayFamily fam, String plan) =>
      fx.service.rpc<dynamic>('set_family_plan',
          params: {'p_family_id': fam.familyId, 'p_plan': plan});

  Future<List<Map<String, dynamic>>> asks(int profileId) async =>
      (await fx.service
              .from('notifications')
              .select()
              .eq('recipient_profile_id', profileId)
              .eq('type', 'premium_request')
              .order('id', ascending: true))
          .cast<Map<String, dynamic>>();

  group('F-102 · premium request to the admins', () {
    test('the member asks, every live admin is told once, in the catalog\'s '
        'words — and not the member', () async {
      final fam = await fx.createFamily('f102ask');
      await plan(fam, 'free');

      final told = await fam.member.rpc<dynamic>('request_premium_from_admin',
          params: {'p_gate': 'agenda'}) as int;
      expect(told, 1);

      final n = await asks(fam.adminProfile.id);
      expect(n, hasLength(1));
      expect(n.single['title'], 'Pedido de Premium');
      expect(n.single['message'],
          '${fam.memberProfile.fullName} quer o Premium para a agenda da criança.');
      expect(n.single['params'], {
        'kind': 'ask',
        'name': fam.memberProfile.fullName,
        'gate': 'agenda',
      });
      expect(await asks(fam.memberProfile.id), isEmpty);

      final ledger = await fx.service
          .from('premium_requests')
          .select()
          .eq('family_id', fam.familyId);
      expect(ledger, hasLength(1));
      expect(ledger.single['gate'], 'agenda');
    });

    test('a second ask on the same day is refused; nothing is written',
        () async {
      final fam = await fx.createFamily('f102twice');
      await plan(fam, 'free');
      await fam.member.rpc<dynamic>('request_premium_from_admin',
          params: {'p_gate': 'chat'});

      await expectRejected(
          () => fam.member.rpc<dynamic>('request_premium_from_admin',
              params: {'p_gate': 'pdf'}),
          contains: 'já pediu o Premium hoje');
      expect(await asks(fam.adminProfile.id), hasLength(1));
    });

    test('an unknown gate is the generic ask', () async {
      final fam = await fx.createFamily('f102gen');
      await plan(fam, 'free');
      await fam.member.rpc<dynamic>('request_premium_from_admin',
          params: {'p_gate': 'something-else'});
      final n = await asks(fam.adminProfile.id);
      expect(n.single['params']['gate'], 'premium');
      expect(n.single['message'], endsWith('quer o Premium para a família.'));
    });

    // F-08: the export to another calendar is a gate of its own — stored with
    // its own words, never as the generic ask.
    test('the calendar-export gate is stored and told in its own words',
        () async {
      final fam = await fx.createFamily('f08gate');
      await plan(fam, 'free');
      await fam.member.rpc<dynamic>('request_premium_from_admin',
          params: {'p_gate': 'calendar-export'});
      final n = await asks(fam.adminProfile.id);
      expect(n.single['params']['gate'], 'calendar-export');
      expect(n.single['message'],
          endsWith('quer o Premium para exportar para outro calendário.'));
    });

    // F-119: the three swap conveniences are gates of their own, each told
    // in its own words.
    test('the three swap-tool gates are stored and told in their own words',
        () async {
      // One family per gate: a member asks at most once a day.
      const words = {
        'swap-preview': 'ver a prévia dos pedidos de troca',
        'swap-summary': 'enviar o resumo dos pedidos de troca',
        'swap-approve-all': 'aprovar vários pedidos de uma vez',
      };
      for (final (i, MapEntry(key: gate, value: label))
          in words.entries.indexed) {
        final fam = await fx.createFamily('f119g$i');
        await plan(fam, 'free');
        await fam.member.rpc<dynamic>('request_premium_from_admin',
            params: {'p_gate': gate});
        final n = await asks(fam.adminProfile.id);
        expect(n.single['params']['gate'], gate);
        expect(n.single['message'], endsWith('quer o Premium para $label.'),
            reason: gate);
      }
    });

    test('the calendar_export.premium_only key is public and on by default',
        () async {
      final row = await fx.service
          .from('app_settings')
          .select('value, value_type, is_public')
          .eq('key', 'calendar_export.premium_only')
          .single();
      expect(row, {'value': 'true', 'value_type': 'bool', 'is_public': true});
    });

    test('an admin, a Premium family and a stranger are refused', () async {
      final fam = await fx.createFamily('f102ref');
      await plan(fam, 'free');
      await expectRejected(
          () => fam.admin.rpc<dynamic>('request_premium_from_admin',
              params: {'p_gate': 'chat'}),
          contains: 'administrador');

      await plan(fam, 'premium');
      await expectRejected(
          () => fam.member.rpc<dynamic>('request_premium_from_admin',
              params: {'p_gate': 'chat'}),
          contains: 'já tem o Premium');
      expect(await asks(fam.adminProfile.id), isEmpty);

      // No client reads or writes the ledger.
      await expectRejected(
          () => fam.member.from('premium_requests').select(),
          contains: 'permission denied');
    });
  });
}
