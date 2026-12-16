/// U-13 (T-53 lote 1 port) — the renderer that makes notifications
/// localizable. Ported from `entrelares-app`
/// `Entrelares.Tests/NotificationRendererTests.cs`.
///
/// These tests pin the three properties that make it safe: the reader's
/// language wins, a row that cannot be rebuilt still says something true, and
/// user data is never translated. The PT-BR table asserts BYTE-FOR-BYTE the
/// sentence the SQL trigger stores — wiring the renderer in must not make a
/// Portuguese reader's history appear to change retroactively.
library;

import 'package:entrelares_core/entrelares_core.dart';
import 'package:test/test.dart';

void main() {
  final ptBr = Localization(AppLanguage.ptBr);
  final en = Localization(AppLanguage.en);

  const storedMessage =
      'A solicitação do dia 04/08 foi aprovada automaticamente por falta de resposta.';
  const storedTitle = '[DEV] ✅ Solicitação aprovada automaticamente';
  const sentinel = '«stored»';

  group('the reader language wins', () {
    test('auto_approved renders in the reader language', () {
      const json = '{"date":"04/08","role":"requester"}';
      expect(
          NotificationRenderer.message(
              'auto_approved', json, storedMessage, ptBr),
          'A solicitação do dia 04/08 foi aprovada automaticamente por falta de resposta.');
      expect(
          NotificationRenderer.message(
              'auto_approved', json, storedMessage, en),
          'The request for 04/08 was approved automatically for lack of a reply.');
    });

    // Same type, two different sentences — without the role discriminator
    // each reader would get the other's copy, which is simply false.
    test('auto_approved tells requester and approver apart', () {
      final requester = NotificationRenderer.message('auto_approved',
          '{"date":"04/08","role":"requester"}', storedMessage, en);
      final approver = NotificationRenderer.message('auto_approved',
          '{"date":"04/08","role":"approver"}', storedMessage, en);
      expect(requester, isNot(approver));
      expect(approver, contains('You did not reply'));
      expect(requester, isNot(contains('You did not reply')));
    });

    test('auto_approved without role uses the neutral copy', () {
      final text = NotificationRenderer.message(
          'auto_approved', '{"date":"04/08"}', storedMessage, en);
      expect(text, isNot(contains('You did not reply')));
    });

    test('auto_reminder renders in both languages', () {
      const json = '{"date":"12/09"}';
      expect(NotificationRenderer.message('auto_reminder', json, 'x', ptBr),
          contains('12/09'));
      expect(NotificationRenderer.message('auto_reminder', json, 'x', en),
          contains('will be approved automatically'));
    });

    // ── F-60 ──
    //
    // The nudge used to promise "24h", a window measured from the request that
    // no request ever had: the clock is anchored on the DAY. The instant comes
    // in `params.deadline`, and each language positions its own preposition
    // around the two halves.
    test('auto_reminder states the instant when params carry the deadline', () {
      const json = '{"date":"2026-08-31","deadline":"2026-09-02T00:00"}';
      expect(
          NotificationRenderer.message('auto_reminder', json, 'x', ptBr),
          'A solicitação do dia 31/08/2026 será aprovada automaticamente se '
              'não houver resposta até quarta-feira, 02/09, à 0h.');
      expect(
          NotificationRenderer.message('auto_reminder', json, 'x', en),
          'The request for 31 Aug 2026 will be approved automatically if '
              'nobody replies by Wednesday, 02 Sep, at 12 AM.');
    });

    test('no deadline: the window-free sentence, still in the reader language',
        () {
      // A row written before F-60. Falling back to the STORED sentence here
      // would hand an English reader Portuguese — and the stored sentence is
      // exactly the one whose number was wrong.
      const json = '{"date":"2026-08-31"}';
      final ptText =
          NotificationRenderer.message('auto_reminder', json, 'stored', ptBr);
      final enText =
          NotificationRenderer.message('auto_reminder', json, 'stored', en);
      expect(ptText, 'A solicitação do dia 31/08/2026 será aprovada '
          'automaticamente se não houver resposta.');
      expect(enText,
          'The request for 31 Aug 2026 will be approved automatically if '
              'nobody replies.');
      for (final text in [ptText, enText]) {
        expect(text, isNot(contains('24')));
        expect(text, isNot(contains('48')));
      }
    });

    test('a deadline that is not an instant falls back instead of rendering '
        'a hole', () {
      for (final bad in ['2026-09-02', 'amanhã', '2026-09-02T24:99', '']) {
        final text = NotificationRenderer.message('auto_reminder',
            '{"date":"2026-08-31","deadline":"$bad"}', 'stored', ptBr);
        expect(text, 'A solicitação do dia 31/08/2026 será aprovada '
            'automaticamente se não houver resposta.',
            reason: 'deadline `$bad` must not reach the sentence');
      }
    });

    test('no sentence about the automatic resolution quotes a window', () {
      // The number is the defect: it was wrong in both directions. Any of
      // these keys regaining a "24h"/"48h" puts it back.
      for (final l in [ptBr, en]) {
        for (final key in [
          K.notifRenderTitleAutoReminder,
          K.notifRenderAutoReminder,
          K.notifRenderAutoReminderDeadline,
          K.notifRenderAutoApprovedRequester,
          K.notifRenderAutoApprovedApprover,
          K.notifRenderFamilyAutoSwap,
          K.auditOriginSwapAuto,
          K.auditOriginRevertAuto,
          K.notifAutoBadgeTitle,
        ]) {
          expect(l[key], isNot(contains('24h')), reason: key);
          expect(l[key], isNot(contains('48h')), reason: key);
          expect(l[key], isNot(contains('48 h')), reason: key);
          expect(l[key], isNot(contains('24 h')), reason: key);
          expect(l[key], isNot(contains('48-hour')), reason: key);
        }
      }
    });

    // The family fan-out puts the SAME two values in a different order per
    // language — the reason placeholders are numbered.
    test('family info substitutes name and date in each language own order',
        () {
      const json = '{"date":"04/08","kind":"auto_revert","name":"Ana"}';
      final pt =
          NotificationRenderer.message('swap_family_info', json, 'x', ptBr);
      final enText =
          NotificationRenderer.message('swap_family_info', json, 'x', en);
      expect(pt, allOf(contains('Ana'), contains('04/08')));
      expect(enText, allOf(contains('Ana'), contains('04/08')));
      expect(pt, isNot(enText));
    });

    test('family info tells swap from revert', () {
      final swap = NotificationRenderer.message('swap_family_info',
          '{"date":"04/08","kind":"auto_swap","name":"Ana"}', 'x', en);
      final revert = NotificationRenderer.message('swap_family_info',
          '{"date":"04/08","kind":"auto_revert","name":"Ana"}', 'x', en);
      expect(swap, isNot(revert));
      expect(revert, contains('reverted'));
    });

    // THE BOUNDARY: a caregiver's name is user data, substituted as plain
    // text in every language — same rule as the F-41 custom roles.
    test('family info never translates the name', () {
      for (final l in [ptBr, en]) {
        final text = NotificationRenderer.message('swap_family_info',
            '{"date":"04/08","kind":"auto_swap","name":"Vovó Zezé"}', 'x', l);
        expect(text, contains('Vovó Zezé'));
      }
    });
  });

  group('falling back must always say something TRUE', () {
    for (final json in [null, '', '   ']) {
      test('legacy row without params ("$json") keeps the stored sentence',
          () {
        expect(
            NotificationRenderer.message(
                'auto_approved', json, storedMessage, en),
            storedMessage);
        // U-31: the stored sentence, minus the emoji the writer used to put
        // in front of it — the environment prefix stays byte for byte.
        expect(
            NotificationRenderer.title('auto_approved', json, storedTitle, en),
            '[DEV] Solicitação aprovada automaticamente');
      });
    }

    group('U-31 · a legacy title drops its mark and nothing else', () {
      for (final (stored, shown) in [
        ('✅ Solicitação aprovada automaticamente',
            'Solicitação aprovada automaticamente'),
        ('[Dev] ⏰ ATRASADO: Solicitação de troca enviada',
            '[Dev] ATRASADO: Solicitação de troca enviada'),
        ('Troca aprovada! ✅', 'Troca aprovada!'),
        ('Reversão recusada ❌', 'Reversão recusada'),
        ('↩️ Pedido de reversão', 'Pedido de reversão'),
        ('Você foi convidado(a)! 👨‍👩‍👧', 'Você foi convidado(a)!'),
        ('📅 Calendário atualizado', 'Calendário atualizado'),
        // Already clean, and a title with no mark at an edge: untouched.
        ('Calendário atualizado', 'Calendário atualizado'),
        ('Troca de 05/09 → 06/09', 'Troca de 05/09 → 06/09'),
        ('[DEV] Nova solicitação', '[DEV] Nova solicitação'),
      ]) {
        test('"$stored"', () {
          expect(NotificationRenderer.legacyTitle(stored), shown);
        });
      }
    });

    test('unknown type keeps the stored sentence', () {
      expect(
          NotificationRenderer.message(
              'some_future_type', '{"date":"04/08"}', storedMessage, en),
          storedMessage);
    });

    for (final json in ['{not json', '[1,2,3]', '"just a string"']) {
      test('malformed params ($json) keep the stored sentence', () {
        expect(
            NotificationRenderer.message(
                'auto_approved', json, storedMessage, en),
            storedMessage);
      });
    }

    test('params without the required field keep the stored sentence', () {
      expect(
          NotificationRenderer.message(
              'auto_approved', '{"role":"requester"}', storedMessage, en),
          storedMessage);
    });

    // A JSON null is treated as absent, so the caller's own default applies
    // instead of the word "null".
    test('null name in params falls back to the generic caregiver', () {
      final text = NotificationRenderer.message('swap_family_info',
          '{"date":"04/08","kind":"auto_swap","name":null}', 'x', en);
      expect(text.toLowerCase(), isNot(contains('null')));
      expect(text, contains('Another caregiver'));
    });

    // A missing name must never produce a capital mid-sentence or a
    // lowercase at the start — one key per surface form.
    test('name fallbacks match the surface form of each sentence', () {
      expect(
          NotificationRenderer.message('swap_family_info',
              '{"date":"04/08","kind":"auto_swap"}', 'x', ptBr),
          startsWith('Outro responsável'));
      expect(
          NotificationRenderer.message(
              'swap_rejected', '{"date":"04/08/2026"}', 'x', ptBr),
          startsWith('O outro responsável'));
      expect(
          NotificationRenderer.message('swap_approved_self',
              '{"date":"04/08/2026","proposed":"requester"}', 'x', ptBr),
          contains('que o outro responsável ficará'));
      expect(
          NotificationRenderer.message('swap_family_info',
              '{"date":"04/08/2026","kind":"revert"}', 'x', ptBr),
          contains('o responsável planejado volta'));
    });
  });

  group('titles', () {
    // The stored title carries the deploy prefix ("[DEV] "), a deploy-time
    // marker the rendered title deliberately drops.
    test('rendered title drops the environment prefix', () {
      final title = NotificationRenderer.title(
          'auto_approved', '{"date":"04/08"}', storedTitle, ptBr);
      expect(title, isNot(contains('[DEV]')));
      expect(title, 'Solicitação aprovada automaticamente');
    });

    test('rendered title follows the reader language', () {
      expect(
          NotificationRenderer.title(
              'auto_approved', '{"date":"04/08"}', storedTitle, en),
          'Request approved automatically');
    });

    // The urgency tag is content, travels in params, and is translated —
    // dropping it would leave the English reader with less information.
    for (final (tag, pt, enTitle) in [
      ('urgent', 'URGENTE: Nova solicitação de troca',
          'URGENT: New swap request'),
      ('overdue', 'ATRASADO: Nova solicitação de troca',
          'OVERDUE: New swap request'),
    ]) {
      test('urgency tag "$tag" is rendered and translated', () {
        final json = '{"date":"04/08/2026","name":"Ana","tag":"$tag"}';
        expect(NotificationRenderer.title('swap_requested', json, 'stored', ptBr),
            pt);
        expect(NotificationRenderer.title('swap_requested', json, 'stored', en),
            enTitle);
      });
    }

    test('title without tag has no prefix', () {
      expect(
          NotificationRenderer.title('swap_requested',
              '{"date":"04/08/2026","name":"Ana"}', 'stored', ptBr),
          'Nova solicitação de troca');
    });
  });

  // ── PT-BR renders EXACTLY what the writer stored ──
  //
  // Wiring the renderer in changes what a PORTUGUESE reader sees too: rows
  // with params stop showing the stored sentence and start showing the
  // catalog's. If the two differ by so much as a comma, a notification the
  // user already read appears to have changed retroactively. Each case
  // carries the payload the writer emits and the sentence that same writer
  // stored, verbatim. It doubles as the COVERAGE gate: a forgotten branch
  // falls back to the sentinel and fails loudly.
  const ptTable = <(String, String, String)>[
    // written by SwapRequestService
    ('swap_sent', '{"date":"04/08/2026","name":"Ana"}',
        'Você solicitou uma troca de guarda para o dia 04/08/2026. Aguardando resposta de Ana.'),
    ('swap_requested',
        '{"date":"04/08/2026","name":"Bruno","proposed":"target"}',
        'Bruno solicitou que você fique responsável pela criança no dia 04/08/2026.'),
    ('swap_requested',
        '{"date":"04/08/2026","name":"Bruno","proposed":"requester","msg":"Preciso viajar"}',
        'Bruno solicitou ficar responsável pela criança no dia 04/08/2026 no seu lugar. Mensagem: Preciso viajar'),
    ('swap_approved',
        '{"date":"04/08/2026","name":"Ana","proposed":"target"}',
        'Ana aceitou ficar com a criança no dia 04/08/2026.'),
    ('swap_approved',
        '{"date":"04/08/2026","name":"Ana","proposed":"requester","msg":"Combinado"}',
        'Ana aceitou que você fique com a criança no dia 04/08/2026. Mensagem: Combinado'),
    ('swap_approved_self',
        '{"date":"04/08/2026","name":"Ana","proposed":"target"}',
        'Você confirmou que ficará com a criança no dia 04/08/2026.'),
    ('swap_approved_self',
        '{"date":"04/08/2026","name":"Ana","proposed":"requester"}',
        'Você confirmou que Ana ficará com a criança no dia 04/08/2026.'),
    ('swap_rejected',
        '{"date":"04/08/2026","name":"Ana","msg":"Não vai dar"}',
        'Ana recusou a troca de guarda para o dia 04/08/2026. Mensagem: Não vai dar'),
    ('swap_cancelled', '{"kind":"by_requester","date":"04/08/2026"}',
        'A solicitação de troca para o dia 04/08/2026 foi cancelada pelo solicitante.'),
    ('revert_sent', '{"date":"04/08/2026","name":"Ana"}',
        'Você solicitou reverter a troca de guarda do dia 04/08/2026. Aguardando confirmação de Ana.'),
    ('revert_requested', '{"date":"04/08/2026","name":"Ana"}',
        'Ana quer reverter a troca de guarda do dia 04/08/2026. Você precisa confirmar.'),
    ('revert_approved', '{"date":"04/08/2026","name":"Ana"}',
        'Ana confirmou a reversão da troca do dia 04/08/2026. O calendário voltou ao normal.'),
    ('revert_approved_self', '{"date":"04/08/2026"}',
        'Você confirmou a reversão da troca do dia 04/08/2026.'),
    // The one text where the free message lands MID-sentence — the reason the
    // suffix is a catalog placeholder instead of something the code appends.
    ('revert_rejected',
        '{"date":"04/08/2026","name":"Ana","msg":"Prefiro manter"}',
        'Ana recusou reverter a troca do dia 04/08/2026. Mensagem: Prefiro manter A troca permanece ativa.'),
    ('revert_cancelled', '{"date":"04/08/2026"}',
        'O pedido de reversão da troca do dia 04/08/2026 foi cancelado.'),
    ('swap_family_info',
        '{"kind":"swap","date":"04/08/2026","name":"Ana","requester":"Bruno","approver":"Carla"}',
        'Ana ficará com a criança no dia 04/08/2026 (troca solicitada por Bruno e aprovada por Carla).'),
    ('swap_family_info',
        '{"kind":"revert","date":"04/08/2026","name":"Ana"}',
        'A troca do dia 04/08/2026 foi revertida — Ana volta a ficar com a criança.'),
    // written by the DB triggers
    // F-60: the reminder's stored sentence names the instant, and the
    // catalog rebuilds it character for character from `params`.
    ('auto_reminder', '{"date":"04/08","deadline":"2026-08-06T00:00"}',
        'A solicitação do dia 04/08 será aprovada automaticamente se não '
            'houver resposta até quinta-feira, 06/08, à 0h.'),
    ('swap_family_info',
        '{"date":"04/08","kind":"auto_swap","name":"Ana"}',
        'Ana ficará com a criança no dia 04/08 (troca aprovada automaticamente por falta de resposta).'),
    ('swap_family_info',
        '{"date":"04/08","kind":"auto_revert","name":"Ana"}',
        'A troca do dia 04/08 foi revertida automaticamente — Ana volta a ficar com a criança.'),
    ('member_joined', '{"name":"Ana"}',
        'Ana juntou-se à família. Confira o calendário para incluí-lo no planejamento.'),
    ('premium_request', '{"kind":"ask","name":"Bruno","gate":"agenda"}',
        'Bruno quer o Premium para a agenda da criança.'),
    ('premium_request', '{"kind":"ask","name":"Bruno","gate":"something"}',
        'Bruno quer o Premium para a família.'),
    ('invitation_expired', '{"kind":"expired","name":"Bruno Lima"}',
        'Bruno Lima não respondeu ao convite e o link expirou. Compartilhe de novo — um link pelo WhatsApp costuma funcionar melhor.'),
    // F-112: what the two nudge crons store, word for word.
    ('invitation_nudge',
        '{"kind":"not_opened","name":"Bruno Lima","family":"Souza","invitation_id":7}',
        'Bruno Lima ainda não abriu o convite para se juntar à família Souza. Para ajudar a entender o objetivo de se juntar a você no Entrelares, preparamos mensagens prontas para você mandar pelo WhatsApp.'),
    ('invitation_nudge',
        '{"kind":"opened","name":"Bruno Lima","family":"Souza","invitation_id":7}',
        'Bruno Lima abriu o convite, mas ainda não se juntou a você na família Souza. Para ajudar a outra pessoa a entender a ideia do Entrelares, no que ele pode ajudar e como entrar, preparamos mensagens prontas, com o passo a passo, para você mandar pelo WhatsApp.'),
    ('invitation_nudge',
        '{"kind":"no_invite","name":"Bruno Lima","profile_id":9}',
        'Bruno Lima já está na família, mas ainda não recebeu o convite. Quando se sentir à vontade, mande o convite — o calendário fica pronto para quando Bruno Lima chegar.'),
    // F-113: what decline_invitation() stores, word for word.
    ('invitation_nudge',
        '{"kind":"declined","name":"Bruno Lima","invitation_id":7}',
        'Bruno Lima preferiu não entrar por agora. O calendário segue funcionando com você, e você pode convidar de novo quando fizer sentido.'),
    // F-103: what set_member_admin() stores, word for word.
    ('admin_changed', '{"kind":"granted","name":"Ana Souza"}',
        'Ana Souza tornou você administrador(a) da família.'),
    ('admin_changed', '{"kind":"revoked","name":"Ana Souza"}',
        'Ana Souza removeu a sua permissão de administrador(a) da família.'),
    ('member_returned', '{"name":"Ana"}',
        'Ana cancelou a saída e voltou à família.'),
    ('swap_cancelled',
        '{"kind":"member_left","name":"Ana","date":"04/08/2026"}',
        'Ana saiu da família e a solicitação de troca de 04/08/2026 foi cancelada.'),
    ('account_deletion', '{"kind":"self"}',
        'Sua saída da família foi solicitada. Você tem 30 dias para cancelar; após esse prazo a conta será apagada.'),
    ('account_deletion', '{"kind":"self_last"}',
        'Como você é o único responsável, sua saída removerá a família e todos os dados após 30 dias. Você pode cancelar nesse período.'),
    ('account_deletion', '{"kind":"other_left","name":"Ana"}',
        'Ana saiu da família. Os dias futuros dessa pessoa foram liberados — verifique o calendário e reatribua o que for necessário.'),
    ('family_deletion', '{"kind":"requested_self","date":"05/09/2026"}',
        'Você solicitou a exclusão da família. Se ninguém recusar até 05/09/2026, todos os dados (calendário, histórico e contas) serão apagados definitivamente. Você pode retirar a solicitação a qualquer momento.'),
    ('family_deletion',
        '{"kind":"requested_other","name":"Ana","date":"05/09/2026"}',
        'Ana solicitou a exclusão da família. Se ninguém recusar até 05/09/2026, TODOS os dados (calendário, histórico e contas de todos) serão apagados definitivamente. Você pode recusar em Perfil > Exclusão da família — qualquer recusa cancela a exclusão.'),
    ('family_deletion', '{"kind":"agreed","name":"Ana"}',
        'Ana concordou com a exclusão da família.'),
    ('family_deletion', '{"kind":"agreement_undone","name":"Ana"}',
        'Ana desfez a concordância com a exclusão da família (voltou a aguardar).'),
    ('family_deletion', '{"kind":"refused","name":"Ana"}',
        'Ana recusou a exclusão da família. A solicitação foi encerrada e a família continua.'),
    ('family_deletion', '{"kind":"withdrawn","name":"Ana"}',
        'Ana retirou a solicitação de exclusão da família. A família continua normalmente.'),
    ('family_deletion', '{"kind":"reminder","date":"05/09/2026"}',
        'A família será excluída definitivamente em 05/09/2026. Você ainda pode recusar em Perfil > Exclusão da família, ou exportar seus dados antes.'),
    ('email_cap_reached', '{"tier":"premium"}',
        'Sua família atingiu o limite de e-mails deste mês. As notificações aqui no app seguem normais.'),
    ('email_cap_reached', '{"tier":"free"}',
        'Sua família atingiu o limite de e-mails deste mês no plano gratuito. As notificações aqui no app seguem normais — ative o Premium para um limite bem maior.'),
    ('email_cap_last', '{"tier":"free"}',
        'Este é o último e-mail do mês no plano gratuito. As notificações aqui no app seguem normais — ative o Premium para um limite bem maior.'),
    ('email_cap_80', '{"tier":"free"}',
        'Sua família já usou 80% dos e-mails deste mês (plano gratuito). As notificações aqui no app seguem sem limite — ative o Premium para um limite bem maior.'),
    // T-82: the stored `percent` is `email_quota.warn_percent` at write time.
    ('email_cap_80', '{"tier":"free","percent":"70"}',
        'Sua família já usou 70% dos e-mails deste mês (plano gratuito). As notificações aqui no app seguem sem limite — ative o Premium para um limite bem maior.'),
    ('billing', '{"kind":"grace_warning","date":"12/08/2026"}',
        'Não conseguimos confirmar o pagamento da assinatura. Se a cobrança não for regularizada até 12/08/2026, a família voltará ao Plano Gratuito. Nenhum dado é apagado — os recursos Premium apenas ficam indisponíveis.'),
    // F-70: the ISO date the RPC stores, rendered in the reader's format.
    ('plan_ending', '{"kind":"ending","date":"2026-11-12"}',
        'O planejamento da família vai até 12/11/2026. Planeje os próximos meses.'),
    ('plan_ending', '{"kind":"ended","date":"2026-09-22"}',
        'O último dia planejado foi 22/09/2026. Planeje os próximos meses no calendário.'),
    // F-78: what unplanned_family_nudges_due() stores, word for word.
    ('plan_ending', '{"kind":"unplanned","date":"2026-10-04"}',
        'O calendário da família ainda não tem nenhum dia planejado. Comece pelo primeiro mês.'),
    // F-80 PR 3: what referral_reward_notify() stores, word for word.
    ('referral_reward', '{"kind":"granted"}',
        'Uma família que vocês indicaram assinou o Premium: a sua família ganhou um mês de Premium.'),
    // F-81: what flush_admin_change_notices() stores, word for word.
    ('day_admin_change', '{"kind":"single","date":"2026-10-12","name":"Ana"}',
        'Ana alterou o dia 12/10/2026 no calendário.'),
    ('day_admin_change',
        '{"kind":"batch","date":"2026-10-12","to":"2026-11-30","count":"14","name":"Ana"}',
        'Ana alterou 14 dias entre 12/10/2026 e 30/11/2026 no calendário.'),
    // F-77: what trial_end_reminders_due() stores, word for word.
    ('premium_trial', '{"kind":"ending","date":"2026-10-09"}',
        'A avaliação Premium da família vai até 09/10/2026. Para continuar com o Premium depois dessa data, veja o plano.'),
    ('premium_trial', '{"kind":"ended","date":"2026-10-09"}',
        'A avaliação Premium da família terminou em 09/10/2026. A família segue no plano gratuito, e o Premium pode ser assinado a qualquer momento.'),
    // F-125: what premium_ended_notice() stores, word for word.
    ('premium_trial', '{"kind":"subscription_ended","date":"2026-12-09"}',
        'O Premium da família terminou em 09/12/2026. Nada foi apagado: a família segue no plano gratuito, e o Premium pode ser assinado de novo a qualquer momento.'),
    // F-55 PR 4: what agenda_notify() stores, word for word.
    ('agenda_notice',
        '{"date":"2026-09-25","kind":"medicine","time":"14:00","child":"Bia","name":"Ana","msg":"5 ml"}',
        'Ana adicionou à agenda de 25/09/2026: 14:00 · Remédio · Bia. 5 ml'),
    ('agenda_notice', '{"date":"2026-09-25","kind":"note","name":"Ana","msg":"casaco"}',
        'Ana adicionou à agenda de 25/09/2026: Nota. casaco'),
    ('agenda_notice',
        '{"date":"2026-10-04","kind":"activity","time":"17:00","child":"Bia","name":"Ana","routine":"1"}',
        'Ana criou uma rotina na agenda a partir de 04/10/2026: 17:00 · Atividade · Bia.'),
    ('agenda_reminder',
        '{"date":"2026-09-25","kind":"medicine","time":"14:00","child":"Bia"}',
        '14:00 · Remédio · Bia (25/09/2026).'),
    // F-122: what handoff_reminders_due() stores, word for word.
    ('handoff_reminder',
        '{"kind":"receive","when":"today","date":"2026-12-18","time":"18:00","name":"Bruno","child_name":"Lia"}',
        'Hoje às 18:00, Lia fica com você.'),
    ('handoff_reminder',
        '{"kind":"give","when":"today","date":"2026-12-18","time":"18:00","name":"Bruno","child_name":"Lia"}',
        'Hoje às 18:00, Lia vai para Bruno.'),
    ('handoff_reminder',
        '{"kind":"receive","when":"tomorrow","date":"2026-12-18","name":"Bruno"}',
        'Amanhã, você recebe de Bruno.'),
    ('handoff_reminder',
        '{"kind":"give","when":"tomorrow","date":"2026-12-18","time":"07:30","name":"Bruno"}',
        'Amanhã às 07:30, você entrega para Bruno.'),
    // F-34: what expense_notify() / settlement_notify() store, word for word.
    ('expense_changed',
        '{"kind":"added","date":"2026-09-24","amount":"123456","category":"school","name":"Ana","msg":"mensalidade"}',
        'Ana lançou uma despesa de R\$ 1.234,56 em 24/09/2026: mensalidade (Escola).'),
    ('expense_changed',
        '{"kind":"deleted","date":"2026-09-24","amount":"5","category":"food","name":"Ana","msg":"lanche"}',
        'Ana apagou uma despesa de R\$ 0,05 em 24/09/2026: lanche (Alimentação).'),
    ('settlement_requested', '{"date":"2026-09-24","amount":"5000","name":"Bruno"}',
        'Bruno registrou em 24/09/2026 que pagou R\$ 50,00 a você. Confirme em Despesas se recebeu.'),
    ('settlement_answered',
        '{"kind":"rejected","date":"2026-09-24","amount":"5000","name":"Ana"}',
        'Ana não confirmou que recebeu R\$ 50,00 (24/09/2026).'),
    // remind_settlement(), word for word — no amount, on purpose.
    ('settlement_reminder', '{"date":"2026-09-25","name":"Ana"}',
        'Ana lembrou do acerto pendente entre vocês. Veja o saldo em Despesas.'),
  ];

  group('PT-BR renders EXACTLY what the writer stored', () {
    for (final (type, json, stored) in ptTable) {
      test('$type $json', () {
        expect(NotificationRenderer.message(type, json, sentinel, ptBr),
            stored);
      });
    }
  });

  group('English rendering is neither the fallback nor Portuguese', () {
    // The English side of the same table: every payload must produce a real
    // English sentence, never the stored Portuguese. Asserting "not the
    // sentinel and not Portuguese" is the honest check — pinning the English
    // wording word-for-word would just duplicate the catalog.
    const enTable = <(String, String)>[
      ('swap_sent', '{"date":"04/08/2026","name":"Ana"}'),
      ('swap_requested',
          '{"date":"04/08/2026","name":"Bruno","proposed":"target"}'),
      ('swap_approved',
          '{"date":"04/08/2026","name":"Ana","proposed":"requester"}'),
      ('swap_approved_self', '{"date":"04/08/2026","proposed":"target"}'),
      ('swap_rejected', '{"date":"04/08/2026","name":"Ana"}'),
      ('swap_cancelled', '{"kind":"by_requester","date":"04/08/2026"}'),
      ('swap_cancelled',
          '{"kind":"member_left","name":"Ana","date":"04/08/2026"}'),
      ('revert_sent', '{"date":"04/08/2026","name":"Ana"}'),
      ('revert_requested', '{"date":"04/08/2026","name":"Ana"}'),
      ('revert_approved', '{"date":"04/08/2026","name":"Ana"}'),
      ('revert_approved_self', '{"date":"04/08/2026"}'),
      ('revert_rejected', '{"date":"04/08/2026","name":"Ana"}'),
      ('revert_cancelled', '{"date":"04/08/2026"}'),
      ('swap_family_info',
          '{"kind":"swap","date":"04/08/2026","name":"Ana","requester":"Bruno","approver":"Carla"}'),
      ('swap_family_info', '{"kind":"revert","date":"04/08/2026","name":"Ana"}'),
      ('member_joined', '{"name":"Ana"}'),
      ('invitation_expired', '{"kind":"expired","name":"Ana"}'),
      ('invitation_nudge', '{"kind":"not_opened","name":"Ana","family":"Souza"}'),
      ('invitation_nudge', '{"kind":"opened","name":"Ana","family":"Souza"}'),
      ('invitation_nudge', '{"kind":"no_invite","name":"Ana"}'),
      ('invitation_nudge', '{"kind":"declined","name":"Ana"}'),
      ('admin_changed', '{"kind":"granted","name":"Ana"}'),
      ('admin_changed', '{"kind":"revoked","name":"Ana"}'),
      ('premium_request', '{"kind":"ask","name":"Ana","gate":"chat"}'),
      ('member_returned', '{"name":"Ana"}'),
      ('account_deletion', '{"kind":"self"}'),
      ('account_deletion', '{"kind":"self_last"}'),
      ('account_deletion', '{"kind":"other_left","name":"Ana"}'),
      ('family_deletion', '{"kind":"requested_self","date":"05/09/2026"}'),
      ('family_deletion',
          '{"kind":"requested_other","name":"Ana","date":"05/09/2026"}'),
      ('family_deletion', '{"kind":"agreed","name":"Ana"}'),
      ('family_deletion', '{"kind":"agreement_undone","name":"Ana"}'),
      ('family_deletion', '{"kind":"refused","name":"Ana"}'),
      ('family_deletion', '{"kind":"withdrawn","name":"Ana"}'),
      ('family_deletion', '{"kind":"reminder","date":"05/09/2026"}'),
      ('email_cap_reached', '{"tier":"premium"}'),
      ('email_cap_reached', '{"tier":"free"}'),
      ('email_cap_last', '{}'),
      ('email_cap_80', '{}'),
      ('billing', '{"kind":"grace_warning","date":"12/08/2026"}'),
      ('plan_ending', '{"kind":"ending","date":"2026-11-12"}'),
      ('plan_ending', '{"kind":"ended","date":"2026-09-22"}'),
      ('premium_trial', '{"kind":"ending","date":"2026-10-09"}'),
      ('premium_trial', '{"kind":"ended","date":"2026-10-09"}'),
      ('premium_trial', '{"kind":"subscription_ended","date":"2026-12-09"}'),
      ('referral_reward', '{"kind":"granted"}'),
      ('day_admin_change', '{"kind":"single","date":"2026-10-12","name":"Ana"}'),
      ('day_admin_change',
          '{"kind":"batch","date":"2026-10-12","to":"2026-11-30","count":"14","name":"Ana"}'),
      ('plan_ending', '{"kind":"unplanned","date":"2026-10-04"}'),
      ('agenda_notice',
          '{"date":"2026-09-25","kind":"medicine","time":"14:00","child":"Bia","name":"Ana"}'),
      ('agenda_notice',
          '{"date":"2026-10-04","kind":"activity","name":"Ana","routine":"1"}'),
      ('agenda_reminder', '{"date":"2026-09-25","kind":"school","time":"07:30"}'),
      ('handoff_reminder',
          '{"kind":"receive","when":"today","date":"2026-12-18","time":"18:00","name":"Bruno"}'),
      ('handoff_reminder',
          '{"kind":"give","when":"tomorrow","date":"2026-12-18","name":"Bruno","child_name":"Lia"}'),
      ('expense_changed',
          '{"kind":"updated","date":"2026-09-24","amount":"123456","category":"health","name":"Ana","msg":"x"}'),
      ('settlement_answered',
          '{"kind":"confirmed","date":"2026-09-24","amount":"5000","name":"Ana"}'),
      ('settlement_reminder', '{"date":"2026-09-25","name":"Ana"}'),
    ];
    for (final (type, json) in enTable) {
      test('$type $json', () {
        final message = NotificationRenderer.message(type, json, sentinel, en);
        final title = NotificationRenderer.title(type, json, sentinel, en);
        expect(message, isNot(sentinel));
        expect(title, isNot(sentinel));
        // Portuguese leaves fingerprints an English sentence never carries.
        for (final giveaway in [
          'você', 'Você', 'família', 'criança', 'solicitação', 'não '
        ]) {
          expect(message, isNot(contains(giveaway)));
        }
      });
    }
  });

  test('F-122: the heading carries the day, in the reader\'s format', () {
    const json = '{"kind":"give","when":"today","date":"2026-12-18",'
        '"time":"18:00","name":"Bruno","child_name":"Lia"}';
    expect(NotificationRenderer.title('handoff_reminder', json, sentinel, ptBr),
        'Entrega de 18/12/2026');
    expect(NotificationRenderer.title('handoff_reminder', json, sentinel, en),
        'Handover on ${en.formatIsoDate('2026-12-18')}');
    expect(NotificationRenderer.message('handoff_reminder', json, sentinel, en),
        'Today at 6:00 PM, Lia goes to Bruno.');
  });

  group('discriminators: one type, several readers, several truths', () {
    const pairs = <(String, String, String)>[
      ('swap_cancelled', '{"kind":"by_requester","date":"04/08/2026"}',
          '{"kind":"member_left","name":"Ana","date":"04/08/2026"}'),
      ('swap_requested',
          '{"date":"04/08/2026","name":"Ana","proposed":"target"}',
          '{"date":"04/08/2026","name":"Ana","proposed":"requester"}'),
      ('swap_approved',
          '{"date":"04/08/2026","name":"Ana","proposed":"target"}',
          '{"date":"04/08/2026","name":"Ana","proposed":"requester"}'),
      ('swap_approved_self',
          '{"date":"04/08/2026","name":"Ana","proposed":"target"}',
          '{"date":"04/08/2026","name":"Ana","proposed":"requester"}'),
      ('account_deletion', '{"kind":"self"}', '{"kind":"self_last"}'),
      ('family_deletion', '{"kind":"agreed","name":"Ana"}',
          '{"kind":"agreement_undone","name":"Ana"}'),
      ('family_deletion', '{"kind":"refused","name":"Ana"}',
          '{"kind":"withdrawn","name":"Ana"}'),
      ('email_cap_reached', '{"tier":"premium"}', '{"tier":"free"}'),
      ('plan_ending', '{"kind":"ending","date":"2026-11-12"}',
          '{"kind":"ended","date":"2026-11-12"}'),
      ('swap_family_info',
          '{"kind":"swap","date":"04/08","name":"Ana","requester":"B","approver":"C"}',
          '{"kind":"revert","date":"04/08","name":"Ana"}'),
    ];
    for (final (type, a, b) in pairs) {
      test('$type gives each reader their own sentence', () {
        for (final l in [ptBr, en]) {
          expect(NotificationRenderer.message(type, a, sentinel, l),
              isNot(NotificationRenderer.message(type, b, sentinel, l)));
        }
      });
    }

    // An unknown discriminator is a FUTURE writer's shape: picking one of
    // today's wordings for it would state something false.
    const unknown = <(String, String)>[
      ('swap_cancelled', '{"kind":"something_new","date":"04/08/2026"}'),
      ('account_deletion', '{"kind":"something_new"}'),
      ('family_deletion', '{"kind":"something_new","name":"Ana"}'),
      ('email_cap_reached', '{"tier":"enterprise"}'),
      ('billing', '{"kind":"something_new","date":"12/08/2026"}'),
      ('plan_ending', '{"kind":"something_new","date":"2026-11-12"}'),
      ('plan_ending', '{"kind":"ending"}'),
      ('handoff_reminder',
          '{"kind":"something_new","when":"today","date":"2026-12-18","name":"Ana"}'),
      ('handoff_reminder',
          '{"kind":"give","when":"something_new","date":"2026-12-18","name":"Ana"}'),
    ];
    for (final (type, json) in unknown) {
      test('$type with unknown discriminator keeps the stored sentence', () {
        expect(NotificationRenderer.message(type, json, sentinel, en), sentinel);
        expect(NotificationRenderer.title(type, json, sentinel, en), sentinel);
      });
    }
  });

  group('free text', () {
    // A blank message must not render a dangling "Mensagem:" label.
    for (final json in [
      '{"date":"04/08/2026","name":"Ana","proposed":"target"}',
      '{"date":"04/08/2026","name":"Ana","proposed":"target","msg":""}',
      '{"date":"04/08/2026","name":"Ana","proposed":"target","msg":"   "}',
    ]) {
      test('blank free text renders no message label ($json)', () {
        expect(
            NotificationRenderer.message('swap_requested', json, sentinel, ptBr),
            isNot(contains('Mensagem')));
        expect(
            NotificationRenderer.message('swap_requested', json, sentinel, en),
            isNot(contains('Message')));
      });
    }
  });

  group('U-24: the date is data too', () {
    // Every non-ISO date in the tables above is the legacy regression — a
    // non-ISO string returns verbatim. These pin the ISO half.
    test('ISO date in params renders in the reader language', () {
      const json = '{"date":"2026-08-05","name":"Ana","proposed":"target"}';
      expect(
          NotificationRenderer.message('swap_requested', json, sentinel, ptBr),
          contains('05/08/2026'));
      expect(NotificationRenderer.message('swap_requested', json, sentinel, en),
          contains('05 Aug 2026'));
    });

    // An English reader must never be shown `05/08` — the exact string they
    // would read as May 8th, and the reason U-24 exists at all.
    test('English reader never sees the Brazilian numeric date', () {
      const json = '{"date":"2026-08-05"}';
      expect(NotificationRenderer.message('auto_reminder', json, sentinel, en),
          isNot(contains('05/08')));
    });

    test('legacy PT-BR date in params is not reinterpreted', () {
      const json = '{"date":"04/08"}';
      expect(NotificationRenderer.message('auto_reminder', json, sentinel, ptBr),
          contains('04/08'));
      expect(NotificationRenderer.message('auto_reminder', json, sentinel, en),
          contains('04/08'));
    });
  });

  // F-07 (PR 5b): a per-child plan's swap names its child after the heading.
  group('the child of a per-child plan', () {
    test('params.child follows the heading, in either language', () {
      const json = '{"date":"2026-10-12","name":"Ana","child":"Lia"}';
      expect(
          NotificationRenderer.title('swap_requested', json, 'x', ptBr),
          '${ptBr[K.notifRenderTitleSwapRequested]} · Lia');
      expect(NotificationRenderer.title('swap_requested', json, 'x', en),
          '${en[K.notifRenderTitleSwapRequested]} · Lia');
    });

    test('no child, or a blank one, leaves the heading alone', () {
      expect(NotificationRenderer.withChild('Título', null), 'Título');
      expect(NotificationRenderer.withChild('Título', '  '), 'Título');
      expect(NotificationRenderer.withChild('Título', ' Theo '), 'Título · Theo');
    });
  });

  // F-80 PR 3: the referral reward names no family and states no day; a kind
  // a future writer invents falls back to the stored sentence, never a guess.
  group('the referral reward', () {
    test('an unknown kind keeps the stored sentence and heading', () {
      const json = '{"kind":"revoked"}';
      expect(NotificationRenderer.message('referral_reward', json, sentinel, en),
          sentinel);
      expect(NotificationRenderer.title('referral_reward', json, sentinel, en),
          sentinel);
    });

    test('the English sentence carries no number and no family', () {
      final text = NotificationRenderer.message(
          'referral_reward', '{"kind":"granted"}', sentinel, en);
      expect(text, en[K.notifRenderReferralReward]);
      expect(RegExp(r'\d').hasMatch(text), isFalse);
    });
  });

  // F-81: an admin's direct change. The heading follows the body: a batch
  // with no count or no last day keeps the stored sentence AND heading, and a
  // future kind is never guessed.
  group("an admin's direct change of the reader's days", () {
    test('one day: the heading, the day in the reader format, the name', () {
      const json = '{"kind":"single","date":"2026-10-12","name":"Ana"}';
      expect(NotificationRenderer.title('day_admin_change', json, sentinel, ptBr),
          'Dia alterado no calendário');
      expect(NotificationRenderer.title('day_admin_change', json, sentinel, en),
          en[K.notifRenderTitleDayAdminChangeSingle]);
      final text =
          NotificationRenderer.message('day_admin_change', json, sentinel, en);
      expect(text, startsWith('Ana changed '));
      expect(text, contains(en.formatIsoDate('2026-10-12')));
    });

    test('several days: count, first and last day', () {
      const json =
          '{"kind":"batch","date":"2026-10-12","to":"2026-11-30","count":"14","name":"Ana"}';
      expect(NotificationRenderer.title('day_admin_change', json, sentinel, ptBr),
          'Dias alterados no calendário');
      final text =
          NotificationRenderer.message('day_admin_change', json, sentinel, en);
      expect(text, contains('14 days'));
      expect(text, contains(en.formatIsoDate('2026-10-12')));
      expect(text, contains(en.formatIsoDate('2026-11-30')));
    });

    test('no name falls back to "another caregiver", never a blank', () {
      final text = NotificationRenderer.message('day_admin_change',
          '{"kind":"single","date":"2026-10-12"}', sentinel, ptBr);
      expect(text, startsWith(ptBr[K.notifRenderFbOtherCap]));
    });

    test('the child of a per-child plan follows the heading', () {
      expect(
          NotificationRenderer.title('day_admin_change',
              '{"kind":"single","date":"2026-10-12","name":"Ana","child":"Lia"}',
              sentinel, ptBr),
          'Dia alterado no calendário · Lia');
    });

    test('a malformed batch or an unknown kind keeps the stored row', () {
      for (final json in [
        '{"kind":"batch","date":"2026-10-12","to":"2026-11-30","name":"Ana"}',
        '{"kind":"batch","date":"2026-10-12","count":"x","to":"2026-11-30"}',
        '{"kind":"batch","date":"2026-10-12","count":"3"}',
        '{"kind":"undone","date":"2026-10-12","name":"Ana"}',
        '{"kind":"single","name":"Ana"}',
      ]) {
        expect(
            NotificationRenderer.message('day_admin_change', json, sentinel, en),
            sentinel,
            reason: json);
        expect(
            NotificationRenderer.title('day_admin_change', json, sentinel, en),
            sentinel,
            reason: json);
      }
    });
  });
  // F-118: several requests approved in one action. The row carries `from`,
  // never `date` — a build older than F-118 reads `swap_approved` from `date`
  // and must fall back to the stored sentence instead of naming one day.
  group('several requests approved at once', () {
    const requester =
        '{"kind":"batch","from":"2026-12-12","to":"2026-12-20","count":"3","name":"Fernanda","msg":"combinado"}';
    test('the requester: who, how many, first and last day, the note', () {
      expect(NotificationRenderer.title('swap_approved', requester, sentinel, ptBr),
          'Pedidos aprovados');
      expect(
          NotificationRenderer.message('swap_approved', requester, sentinel, ptBr),
          'Fernanda aprovou 3 pedidos seus entre 12/12/2026 e 20/12/2026. '
          'Mensagem: combinado');
      final text =
          NotificationRenderer.message('swap_approved', requester, sentinel, en);
      expect(text, startsWith('Fernanda approved 3 of your requests between '));
      expect(text, contains(en.formatIsoDate('2026-12-12')));
      expect(text, contains(en.formatIsoDate('2026-12-20')));
    });

    test('the approver: a receipt with no name', () {
      const json =
          '{"kind":"batch","from":"2026-12-12","to":"2026-12-20","count":"3"}';
      expect(
          NotificationRenderer.title(
              'swap_approved_self', json, sentinel, ptBr),
          'Pedidos confirmados');
      expect(
          NotificationRenderer.message(
              'swap_approved_self', json, sentinel, ptBr),
          'Você aprovou 3 pedidos entre 12/12/2026 e 20/12/2026.');
    });

    test('the rest of the family: the calendar changed', () {
      const json =
          '{"kind":"batch","from":"2026-12-12","to":"2026-12-20","count":"2","name":"Fernanda","child":"Lia"}';
      expect(
          NotificationRenderer.title('swap_family_info', json, sentinel, ptBr),
          'Calendário atualizado · Lia');
      expect(
          NotificationRenderer.message('swap_family_info', json, sentinel, ptBr),
          'Fernanda aprovou 2 pedidos de troca entre 12/12/2026 e 20/12/2026.');
    });

    test('no name falls back to "another caregiver"', () {
      final text = NotificationRenderer.message('swap_approved',
          '{"kind":"batch","from":"2026-12-12","to":"2026-12-20","count":"2"}',
          sentinel, ptBr);
      expect(text, startsWith(ptBr[K.notifRenderFbOtherCap]));
    });

    test('a malformed batch keeps the stored sentence and heading', () {
      for (final type in ['swap_approved', 'swap_approved_self', 'swap_family_info']) {
        for (final json in [
          '{"kind":"batch","from":"2026-12-12","to":"2026-12-20"}',
          '{"kind":"batch","from":"2026-12-12","count":"x","to":"2026-12-20"}',
          '{"kind":"batch","count":"3","to":"2026-12-20"}',
          '{"kind":"batch","from":"2026-12-12","count":"3"}',
        ]) {
          expect(NotificationRenderer.message(type, json, sentinel, en),
              sentinel, reason: '$type $json');
          expect(NotificationRenderer.title(type, json, sentinel, en), sentinel,
              reason: '$type $json');
        }
      }
    });

    test('a single approval still reads its own day', () {
      expect(
          NotificationRenderer.title('swap_approved',
              '{"date":"2026-12-12","name":"Fernanda","proposed":"target"}',
              sentinel, ptBr),
          ptBr[K.notifRenderTitleSwapApproved]);
    });
  });
}
