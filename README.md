# Entrelares — o app de produto (Flutter/Dart)

**Este repositório É o produto, nos dois canais.** O pacote Play `com.entrelares.app` carrega
este bundle e `web.entrelares.app` é servido daqui — desde o cutover do T-53, em **23/08/2026**.
Um merge em `main` chega a usuário real.

Nasceu como spike do estágio 1 (GO do owner em 19/08/2026) e foi construído lote a lote pelo
mapa de paridade ([`docs/flutter-paridade.md`](docs/flutter-paridade.md)) atrás do plano de
cutover ([`docs/flutter-cutover.md`](docs/flutter-cutover.md)). O cliente Blazor que ele
substituiu ficou publicado em `legado.entrelares.app` como rota de rollback até **24/08/2026**,
quando o owner declarou a rota desnecessária; o cliente foi desligado e o `entrelares-app-legacy` está
**arquivado** desde 25/08/2026, somente-leitura
(T-56, [`docs/arquivamento-app.md`](docs/arquivamento-app.md)). **Não há mais volta**, que é a
consequência ordinária de um cutover que deu certo.

## Os nomes antigos, e o que eles querem dizer (T-69, 11/09/2026)

Este repositório se chamou **`entrelares-flutter`** e o app morou em **`apps/entrelares_app`** —
os dois eram nomes do cutover C#→Flutter (T-53/T-56), um momento que acabou. Hoje o repositório é
`entrelares-app` e o app é `app/`.

**`docs/` e `backlog/` NÃO foram reescritos**: são história congelada, e lá dentro os nomes valem
para a data que descrevem. Em particular, **`entrelares-app` naqueles documentos é o cliente
Blazor** — que hoje é [`entrelares-app-legacy`](https://github.com/irineus/entrelares-app-legacy),
arquivado. Linhas como *"`entrelares-flutter` #51 + `entrelares-app` #303"* falam de dois
repositórios diferentes, e é por isso que trocar o nome nelas as tornaria mentira.

Ponteiro vivo — workflow, script, comando, este arquivo — carrega o nome de hoje. Prosa datada
carrega o nome do dia.

## Estrutura (molde `irineus/desmalha`)

```
.fvmrc                        # pin do Flutter (3.50.1) — só o .fvmrc é versionado, .fvm/ não
tool/setup_env.sh             # bootstrap idempotente de ambiente Linux (JDK 17, FVM, Android SDK)
app/                          # o app Flutter (só orquestra e apresenta)
app/lib/theme/                # U-27: tokens.dart (a única fonte de cor) + app_theme.dart
app/tool/                     # subset_inter.py — regenera a fonte embarcada (U-27)
packages/entrelares_core/     # Dart puro: espelhos-cliente das regras do servidor, testáveis com `dart test`
packages/entrelares_core/test/mirrors/   # T-56/F-09/T-62: os seis espelhos (i18n.ts, migrations, service worker)
packages/entrelares_db_contracts/        # T-56 PR 6: as formas de linha do PostgREST, lidas pelo app E pelo gate
packages/entrelares_db_gate/  # T-56 PRs 6-16 + F-57 + F-09 + F-56 + F-62: o gate de banco (359 testes em 23/09/2026), Dart puro
supabase/                     # T-56 PR 3: migrations, Edge Functions e o runbook de deploy
backlog/                      # T-56 PR 4a: a memória escrita do produto (registros + archive/)
store/                        # T-56 PR 4c: listagens da Play, masters de marca e seus geradores
```

> Nenhum pacote sob `packages/` pode importar Flutter: o gate tem de rodar sob `dart test` puro,
> e os contratos precisam ser importáveis pelos dois lados.

## Comandos

```
fvm flutter --version                                  # 3.50.1 (pinado)
cd packages/entrelares_core && fvm dart test           # regras puras, sem emulador
cd app && fvm flutter analyze && fvm flutter test
cd app && fvm flutter build apk --debug --flavor dev --split-per-abi
# Preview do alvo web em 127.0.0.1:8080 — é o caminho mais rápido para conferir a
# camada visual (U-27), inclusive o tema escuro pelo prefers-color-scheme do
# navegador. Mesmo comando que `.claude/launch.json` roda.
cd app && fvm flutter run -d web-server --web-port 8080
# E2E (lote 3): app real em emulador contra o projeto dev — exige a service_role key
cd app && fvm flutter test integration_test/swap_workflow_test.dart \
  --flavor dev --dart-define=E2E_SUPABASE_SERVICE_ROLE_KEY=<chave dev>
# Gate de banco: 392 testes de RLS/RPC/trigger contra o projeto dev, com família
# descartável. Exige a service_role do DEV (nunca a de produção); sem ela a suíte
# aborta com instruções em vez de rodar pela metade.
cd packages/entrelares_db_gate && E2E_SUPABASE_SERVICE_ROLE_KEY=<chave dev> fvm dart test
```

**Flavors (estágio 3):** todo build Android exige `--flavor dev` ou `--flavor prod` —
ambientes são variantes de build (o singleton do Supabase inicializa uma vez por
processo), nunca um switcher de runtime. `dev` = `com.entrelares.flutter` contra o
projeto dev ("Entrelares Dev" no launcher, título com `[Dev]`); `prod` =
`com.entrelares.app` (o pacote da Play) contra produção. Builds release assinam por
flavor via `key.properties` (T-55 — ver "Assinatura (release)" abaixo). `fvm flutter
test` não tem flavor e cai em dev por construção.

**CI (T-54):** todo push/PR roda `.github/workflows/verify.yml` — analyze + `dart test`
no core e analyze + `flutter test` no app, com o Flutter lido do `.fvmrc`. O build de
APK fica FORA do gate (cota de 2000 min/mês da conta, compartilhada com os repos do
produto) — para gerar APK pela CI, use o `workflow_dispatch` com `build-apk`. O APK
da CI é **debug** (o runner não tem — e nunca terá — os keystores do T-55; release é
build local por construção).

**Lane E2E (aberta pelo lote 3 do T-53):** `integration_test/` dirige o app REAL em
emulador contra o projeto dev, no primeiro fluxo de 2 usuários (workflow de troca) —
o **banco é a asserção**, não a UI. Família descartável por execução no mesmo padrão
da suíte web (`E2E-<runId>`, e-mails `@resend.dev`, teardown sempre via
`purge_e2e_family`, cuja guarda de assinatura dupla vive no BANCO; varredura de
órfãs > 2h no início). Também fora do gate por custo de minutos: roda **agendada
(06:10 UTC diário)** e sob demanda pelo `workflow_dispatch` (`run-e2e`, com
`e2e-pack` = `p0` de fumaça ou `full`). A `service_role` do dev chega só pelo secret
`SUPABASE_SERVICE_ROLE_DEV` → `--dart-define`; nunca entra no repositório.
O job `web-e2e` (esse SIM no gate) roda os mesmos arquivos num Chrome headless, mais
`deep_link_test` — o único que é web por construção: uma entrada fria numa URL interna
só se comporta mal onde o navegador entrega o próprio endereço ao app (T-64).
**Desde o T-58 (12/09/2026) esse job tem de PROVAR que rodou:** na web o `flutter drive`
imprime "All tests passed." e sai 0 também com zero testes (um `setUpAll` que estoura — e
foi assim, sem ninguém notar, por cinco dias em agosto). Cada suíte reporta os testes que
chegaram ao fim (`integration_test/e2e_proof.dart`), o driver é nosso
(`test_driver/integration_test.dart`) e recusa run sem relatório, com zero testes ou com
contagem diferente da que o `verify.yml` fixa por alvo e pack (`alvo:p0:full`, espelhada
pelo `web_channel_test` contra as declarações `testWidgets(`). A prova fica em
`app/build/e2e_proof.json` e o sumário do run lista os testes pelo nome. Runbook §15.
**Desde o T-71 (13/09/2026) o `setUpAll` também reporta:** cada suíte o registra por
`provedSetUpAll(binding, …)` (o `web_channel_test` recusa um `setUpAll` cru), que grava no
relatório a janela (início/fim UTC, duração) em todo run e, quando estoura, a exceção e a
pilha — porque `-d web-server` não tem DWDS e o que a suíte imprime fica só no console do
navegador. O veredito passa a nomear a causa ("o setUpAll estourou … : POST … → 429") em
vez de só a forma ("não reportou NADA"), e o sumário imprime a janela por alvo, para cruzar
um vermelho com a janela do `db-gate` no mesmo projeto dev (hipótese H1 do T-71).

## Gate de banco (`packages/entrelares_db_gate/`)

**359 testes** (23/09/2026) sobre RLS, RPCs `SECURITY DEFINER`, triggers e o ledger de cobrança,
rodando contra o projeto **dev** real com família descartável. É a camada que prova o
invariante do produto — *o cliente ESPELHA, o banco IMPÕE* — e veio do `entrelares-app-legacy`,
que está sendo arquivado (ver [`docs/arquivamento-app.md`](docs/arquivamento-app.md)).

Chegou em **C#** e é **Dart puro desde 24/08/2026** (T-56, PRs 6 a 16): cada PR da travessia
traduziu um grupo e apagou, **no mesmo commit**, as classes C# que substituiu — o gate nunca
ficou descoberto, e a soma `C# + Dart` fechou 225 em todos eles. O que sobreviveu à travessia
como decisão de arquitetura são três coisas: os contratos PostgREST viraram um pacote próprio
(`packages/entrelares_db_contracts`), lido pelo app **e** pelo gate; o `supabase` puro (nunca
o `supabase_flutter`, que é singleton por processo e não sabe conviver com cinco identidades
na mesma execução); e um **entrypoint agregador** — `dart test` dá um `setUpAll` por ARQUIVO,
então as 43 suítes são bibliotecas chamadas por um único `_test.dart`, que é o que mantém
**uma** família descartável por execução em vez de 43.

No CI é o job `db-gate` do `verify.yml`, nos mesmos eventos do `verify` e **bloqueando o
`deploy-web` junto com ele**. Roda serializado no repo inteiro (`concurrency: db-gate`):
famílias são únicas por execução, mas as seeds de billing do T-39 usam ids externos FIXOS
(`sub_e2e_*`), e duas execuções sobrepostas apagariam as linhas uma da outra.

## Assinatura (release) — T-55

Builds **release** exigem `app/android/key.properties` (git-ignorado);
sem ele o build **falha com erro claro** — nunca sai APK release assinado com as chaves
de debug desta máquina (lição 2.2 do piloto: keystore de debug é por máquina, e um
aparelho que instalou um build debug-signed precisa DESINSTALAR — perdendo dados locais —
para aceitar build de outra origem). Builds debug não são afetados.

Os keystores vivem **FORA do repositório** e as senhas nunca entram no repo nem numa
sessão cloud (regra permanente 1). O `key.properties` tem entradas **por flavor**:

```properties
# dev — keystore dedicado de sideload (T-55), gerado em 19/08/2026. Para
# recriar do zero (PowerShell — a pasta primeiro, o keytool não a cria):
#   New-Item -ItemType Directory -Force "$env:USERPROFILE\keystores"
#   keytool -genkey -v -keystore "$env:USERPROFILE\keystores\entrelares-flutter.jks" -keyalg RSA -keysize 2048 -validity 10000 -alias entrelares
# O NOME DO ARQUIVO é anterior ao T-69 e NÃO acompanhou o rename do repo: a
# keystore de sideload é `entrelares-flutter.jks`. Este bloco dizia
# `entrelares-app.jks`, que nunca existiu em ~/keystores — e mandar alguém lê-lo
# para um secret do CI é um FileNotFoundException com nome plausível (T-79,
# 22/09/2026). `entrelares-app.jks` é mais um dos "entrelares-app" que não são o
# repositório (Decisões vigentes §1).
dev.storeFile=C:/Users/irineu/keystores/entrelares-flutter.jks
dev.storePassword=...
dev.keyAlias=entrelares
dev.keyPassword=...

# prod — o keystore de UPLOAD do produto (F-54). O pacote da Play
# (com.entrelares.app) só aceita essa assinatura de upload (achado do estágio 0) —
# nunca aponte prod.* para outro keystore. Ele nasceu em
# `entrelares-app-legacy/store/android.keystore` e SAIU DE LÁ em 25/08/2026: aquele
# repositório está arquivado (T-56), e uma chave de publicação não pode morar num
# clone que ninguém tem mais motivo para manter no disco. A cópia é byte a byte, e
# a impressão SHA-256 é a mesma que o assetlinks.json declara como upload.
prod.storeFile=C:/Users/irineu/keystores/entrelares-upload.keystore
prod.storePassword=...
prod.keyAlias=android
prod.keyPassword=...
```

As entradas são separadas por construção para o upload da Play nunca sair assinado com a
chave de sideload por engano. O keystore deste card (`dev.*`) é só para distribuição
direta/sideload; ele NÃO cria uma segunda identidade na Play.

**Os dois keystores existem em UM lugar só, e é fora de qualquer repositório.** Perder o
de upload não é fatal — o pacote usa **Play App Signing**, então a chave que assina o que
o usuário instala é do Google e a nossa é só a de upload, que o suporte da Play redefine
a pedido. Mas a redefinição custa dias de fila num canal que publica produção, então
`~/keystores/` merece o mesmo backup que qualquer segredo: cópia fora da máquina, senhas
no gerenciador. Para conferir que o Gradle enxerga os dois — sem abrir nenhuma senha:

```
cd app/android && ./gradlew :app:signingReport
```

O `Variant: prodRelease` tem que imprimir a impressão SHA-256 que o
`app/web/.well-known/assetlinks.json` declara para `com.entrelares.app`.
Se divergir, o build sai assinado com a chave errada e a Play recusa o upload.

**Cada flavor assina com as SUAS entradas (T-79, 22/09/2026).** O Gradle não pergunta mais
se o `key.properties` existe, e sim se as entradas `dev.*` / `prod.*` estão nele: um build
release de um flavor sem entradas falha rápido, com erro claro. O motivo é o CI. Desde o
T-79 a chave de upload tem uma **segunda cópia**, como secret do Environment `play-internal`
do GitHub (deploy só a partir de `main`). O job `play-internal` escreve um `key.properties`
**só com `prod.*`**, dura o tempo do job e é apagado no fim. A keystore dev nunca viaja com
a de publicação. `~/keystores/` segue sendo a origem; se a chave de upload for trocada, o
secret é trocado junto (o handoff do T-79 diz de onde sai cada valor).

## i18n (U-13/U-24 — lote 1)

Bilíngue por leitor (PT-BR / EN), portado do app web:

- **Catálogos nativos em Dart, mantidos à mão:** `packages/entrelares_core/lib/src/localization/`
  (`k.dart` + `strings_pt_br.dart` + `strings_en.dart`) nasceram como espelho mecânico dos
  `K.cs`/`StringsPtBr.cs`/`StringsEn.cs` do cliente Blazor (porte do T-53), mas desde o cutover
  toda string nova existe só aqui. O porter foi apagado no T-70 (12/09/2026): a única execução
  segura dele era nenhuma — re-rodá-lo sobrescreveria os catálogos vivos com um conjunto mais
  antigo e menor, lido de um repo arquivado que §6 das Decisões vigentes manda não consultar.
  Edita-se o VALOR nos dois catálogos; chave nova entra em `k_app.dart` (prefixo `app.`). A
  paridade de chaves entre os três é gate de `dart test` (`localization_test.dart`).
- **Resolução** (`LanguageResolver`): escolha local > `profiles.language` > locale do
  aparelho > PT-BR. Idioma fixo no boot; a troca (picker no login e no calendário)
  reconstrói a árvore da raiz — o análogo do `forceLoad` do web. Adoção cross-device e
  gravação de `language_detected` seguem as mesmas regras puras do web
  (`Localization.shouldAdopt` / `shouldRecordDetected`).
- **Display por idioma, wire congelado** (U-24): EN = `05 Aug 2026` + relógio 12h; PT =
  `dd/MM/yyyy` + 24h. Transporte continua ISO `yyyy-MM-dd` (`CareSchedule.isoDate`) e
  nunca passa pelos formatadores de display. Tabelas de nomes hardcoded (sem `intl`/ICU),
  espelhando a decisão anti-drift do `_shared/i18n.ts`.
- **Renderer de notificações** (`NotificationRenderer`): `type` + `params` viram a frase
  no idioma do leitor; linhas legadas/payloads desconhecidos caem para o texto armazenado.
  PT-BR é byte-idêntico ao que os triggers gravam (tabela de ~35 casos em
  `notification_renderer_test.dart`).
- **Push renderiza no SERVIDOR** (F-09): um push não tem dispositivo onde renderizar, e no
  iOS uma mensagem data-only não tem entrega garantida — então `_shared/push.ts` monta o
  texto por destinatário, em Deno, a partir de `language_effective`. É duplicação
  deliberada do catálogo, e `push_notification_mirror_test.dart` compara os dois lados
  string por string nas duas línguas.
- **E na WEB o toque também sai do Dart** (T-62): um clique em notificação exibida por
  service worker é tratado contra o WORKER — `onMessageOpenedApp` não tem implementação
  web nenhuma —, então `web/firebase-messaging-sw.js` reespelha `PushRouting` e abre
  `/notifications?tab=…&n=…`, a mesma URL que o `main.dart` monta no Android.
  `push_routing_worker_mirror_test.dart` é o sexto espelho, e o primeiro que não é
  Dart↔Deno. O canal web sobe DARK: sem a config do §11-bis do runbook o controle diz
  `unsupported` por escrito, em vez de oferecer um botão que não funciona.
- **Gate cobrado no fechamento do lote 6:** `catalog_call_sites_test.dart` prova que toda
  chave declarada ou tem call site, ou está classificada (web-only · o app tem frase própria
  em `k_app` · dívida anotada). As listas falham nos DOIS sentidos — uma chave órfã nova
  quebra o teste, e uma entrada que ganhou call site também. **O lote 5 fez a lista de
  billing zerar**: as 82 chaves ganharam call site e a lista foi REMOVIDA, que era
  exatamente o que o gate existia para forçar.

## Casco e deep links (lote 1 — PR2)

- **Navegação:** `go_router` com `StatefulShellRoute` — os mesmos 4 destinos do NavMenu
  web (Calendário, Família, Notificações, Relatórios); cada lote trocou um placeholder pelo
  miolo real, e com Relatórios (lote 6) não sobrou nenhum. Guard estilo S-02 no `redirect`: tudo é
  protegido exceto `/login`, `/reset-password` e `/update-password`. Desde o F-57 há uma
  quarta fase de auth: sessão validada SEM perfil (cadastro Google diferido) fica confinada
  em `/onboarding` até fundar a família ou reivindicar o convite.
- **URL como interface (T-64, 08/09/2026):** **o app não constrói roteador nenhum enquanto o
  portão da sessão não responde** — o `builder:` do `MaterialApp.router` recebe o próprio
  `Router` como `child`, então não devolvê-lo é passar a fase `gate` sem rotear, mostrando o
  splash. É a correção inteira, e ela apagou uma máquina: não existe mais destino lembrado
  (`pendingLocation`, `isRestorable*`). Antes, um roteador que monta sem saber quem está
  perguntando tinha de INVENTAR uma resposta — estacionar em `/splash`, guardar o destino,
  devolvê-lo depois —, e na web isso não fecha: o go_router roda o redirect de topo no máximo
  uma vez por navegação e reporta aquele `/splash` tarde demais, então o destino era gasto por
  uma avaliação que não chegava ao leitor e a barra de endereço passava a mentir. Medido num
  navegador: `/family` → `/splash` → calendário. Agora a URL do navegador continua sendo a URL
  quando o roteamento começa, e a primeira decisão sobre ela já é a certa. Bônus: nenhuma tela
  monta durante o portão, então nenhuma requisição anônima é disparada. `RouteRules` (core)
  segue sendo o espelho puro do S-02; `AppRouteGate` (`lib/routing/`) é ele mais os dois
  portões que precisam de estado (S-11 saída, S-15 consentimento). Uma URL que o app não serve
  responde 404 (`NotFoundScreen`) em vez de ser engolida.
- **Deep links (App Links):** host `web.entrelares.app` (a origem do PWA — o apex é a
  landing), path `/update-password`, `autoVerify`. O `assetlinks.json` de produção já
  listava o prod (`com.entrelares.app`, F-54); o statement do dev
  (`com.entrelares.flutter`, certificado de sideload T-55) entra por PR pareado no
  `entrelares-app-legacy`. Build DEBUG nunca verifica (certificado por máquina) — QA de deep
  link usa o release dev. Hoje são TRÊS paths, presos no `web_channel_test`:
  `/update-password`, `/register` (lote 4, convite) e **`/pendentes` (F-116, 05/12/2026)** —
  o link que o resumo do WhatsApp (F-117) leva aos pedidos que esperam resposta. Ele nunca
  desenha nada: logado vai a Notificações → Para você; deslogado vai a `/login?next=pendentes`,
  e o login devolve a esse destino porque o token mora na URL que o navegador mostra
  (`PendingLinkRules`, core — conjunto FECHADO, nunca um caminho livre; o T-64 continua: nada
  é lembrado em memória). Não é o que o T-65 recusou: aquele era App Link para rota que JÁ
  existia (`/family` colado passaria a abrir o app); este é um endereço NOVO, que só existe
  para abrir as respostas. Limites: um build dev monta o link em `qa.entrelares.app`, que não
  é host de App Link — no QA o link abre o navegador; e o App Link só abre o app nos builds
  que carregam o F-116 (Internal → Production segue a promoção de sempre). Como o manifest é
  o mesmo nos dois flavors e o `assetlinks.json` lista o pacote dev, o APK dev do PR também
  reivindica `https://web.entrelares.app/pendentes`.
- **Entrega entre canais (T-65, 11/09/2026):** quem lê `web.entrelares.app` no Chrome do
  Android e TAMBÉM tem o app instalado ganha um convite para atravessar — e ele existe
  justamente porque **nenhum endereço `https` muda de dono**. Cobrir `/` com App Link não
  conserta o canal web, acaba com ele; App Link por rota interna tem o mesmo defeito em
  miniatura (a MESMA URL, colada ou mandada por e-mail, passaria a abrir o app para todo
  mundo que o tenha). Então o convite usa o scheme que o app já possui, num segundo host ao
  lado do `login-callback`: `<applicationId>://open/<rota>`. A rota viaja no PATH porque o
  embedding do Android monta a rota inicial com `getPath()` + query + fragment — o go_router
  recebe a localização inteira, sem listener nosso, e `…://open/` cai no `initialLocation`
  em vez de num erro. Nada de sessão viaja junto. O banner só aparece quando o NAVEGADOR
  confirma o app no aparelho (`navigator.getInstalledRelatedApps()`), o que exige as quatro
  fontes que falham caladas — `asset_statements` (app→site, em `res/values/strings.xml`),
  `assetlinks.json` (site→app), `related_applications` (em `web/manifest.json`) e o
  `<link rel="manifest">` do `index.html`, sem o qual o navegador nem lê o manifest: faltando
  qualquer uma a API devolve lista VAZIA, igualzinho a "não instalado". Fora do Chrome
  Android não aparece nada (fail-closed, forma do T-38). **O convite para INSTALAR (F-72,
  27/09/2026)** é a outra resposta da mesma pergunta: Chrome Android que RESPONDEU sem listar o
  app ganha uma faixa `info` que abre a ficha pública da Play (`PlayInstallRules.listingUri`, com
  `referrer=utm_*` que o relatório de aquisição da Play Console lê). Como lista vazia também é o
  que uma fonte quebrada devolve, o convite nunca aparece num navegador que JÁ confirmou o app
  uma vez (`app.storeApp.confirmed`), nem num build dev, nem na web instalada na Tela de Início;
  dispensar adia 14 dias, até três vezes (o ritmo do U-54). Regras puras em
  `ChannelHandoffRules` e `PlayInstallRules`; as quatro fontes e a ausência de App Link em `/` são presas no
  `web_channel_test`. **A resposta do navegador chega DEPOIS do shell montar, e o shell é
  construído por um `builder` de rota do go_router, que guarda as páginas em cache e só roda
  de novo numa navegação** — medido no aparelho em 13/09/2026: a API confirmava o app, o
  estado tinha o banner, e a tela só o mostrava na primeira troca de aba. Por isso os dois
  banners do shell (este e o de exclusão da família, S-11) chegam como `ValueListenable` e
  o `HomeShell` os escuta, como já faz com `adminMode` e `badge`.
- **Recovery:** "Esqueci minha senha" → `resetPasswordForEmail` com `redirectTo` para o
  deep link; o `supabase_flutter` consome os tokens do link e emite `passwordRecovery`,
  que roteia para a tela de nova senha (validação espelhada em `UpdatePasswordRules`).
  ⚠️ Config de ambiente: o projeto Supabase DEV precisa de
  `https://web.entrelares.app/update-password` no allowlist de redirect de auth.
- **S-01 throttling:** espelho `LoginThrottle` (≥3 falhas → falhas×5 s; ≥5 → 60 s),
  estado em prefs locais (o análogo do sessionStorage web) — sobrevive a restart.
- **Login com Google (F-57, 27/08/2026):** botão fail-closed nas telas de auth — só
  aparece quando o `/auth/v1/settings` do projeto diz que o provider existe, então a
  config do console É o interruptor. Cadastro novo tem o perfil DIFERIDO pelo trigger e
  completa em `/onboarding` (papel + família + consentimento S-13, ou claim do convite
  via Edge Function `claim-invitation`, com a migração S-11 preservando a sessão). No
  Android o retorno é por scheme próprio por flavor (`<applicationId>://login-callback`);
  runbook do owner em `supabase/README.md` §9-ter. Sessão sem senha não vê cartão de
  senha — e, **desde o S-21 (10/09/2026), passa pelo gate
  de sudo com um código enviado por e-mail**, que é o que lhe devolveu sair da família,
  promover admin e apagar a própria conta. **Desde a U-45 (10/09/2026) o botão segue as
  diretrizes de marca do *Sign in with Google*:** o "G" oficial como imagem em
  `assets/brand/google-g.png` (1×/2×/3×), superfície/borda/tinta da spec em `GoogleBrand`
  (dentro do `tokens.dart`, o único lugar onde uma cor se escreve), 40 dp de altura, e a
  frase continua sendo nossa — em PT-BR ou inglês, conforme o leitor. Provenência e
  licença do asset em `store/README.md` §2. Coberto por `google_sign_in_button_test`.
  **Desde o U-30 (14/09/2026) o perfil lista TODAS as portas da conta** no cartão "Como
  você entra", antes do E-mail: senha e/ou Google, cada uma com o endereço pelo qual abre
  — entrar com Google usando o e-mail de uma conta com senha liga as duas identidades
  (`SignInMethodRules`, lido de `app_metadata.providers` + `identities`, sem servidor), e
  antes o cartão de senha sozinho deixava ler "troquei a senha, tranquei a conta" e
  "troquei o e-mail, entro pelo novo" como verdades; a identidade Google segue abrindo
  pelo endereço antigo, e agora a linha dela diz isso. O formulário de senha só aparece
  quando há senha. Coberto por `oauth_onboarding_test` (grupo U-30) e `sign_in_methods_test`.
- **S-04 inatividade:** espelho `InactivityPolicy` (30 min, poll de 30 s) — pointer-down
  em qualquer lugar reseta; o resume do lifecycle reavalia na hora (tempo em background
  conta, como a aba escondida no web). Expirou → signOut local + banner no login.
  **Desde o F-92 (05/10/2026), só no canal web** (`InactivityPolicy.appliesTo`): no
  Android a trava do aparelho protege a sessão, e o logout no resume apagava a cópia
  offline do T-18 e o push tocado.

## Espelhos e Today at a Glance (lote 1 — PR3)

- **Card Today at a Glance:** port do `TodayCard.razor` no topo do calendário — responsável
  de hoje (efetivo `actual ?? scheduled`), badges 🔄/⏰, próxima troca (janela de 90 dias,
  primeiro dia com responsável efetivo diferente — mesmo scan do web), nudge de convite
  F-31 (admin sozinho na família e, desde o T-76, sem convite aberto) e "voltar para hoje"
  quando navegando outro mês. A
  projeção que no web vivia inline (sem teste) virou regra pura em `today_rules.dart`.
- **Espelho T-41 (settings):** seam `parseIntSetting`/`parseBoolSetting` (semântica .NET
  `TryParse`) + `PublicSettings` com os 10 acessores e fallbacks dos seeds; o fetch
  (`app_settings` público via RLS) está no data source — o primeiro consumidor é o clamp
  de horizonte (lote 2).
- **Espelho F-32 (entitlement):** `computeIsPremium` (premium OR comp F-58 OR trial
  estritamente futuro) + `describePlan` (countdown com piso de 1 dia), fail-closed por
  construção (`Family` null → free); consumo de UI chega com os gates (lotes 2/5).
- **UX feedback:** `showAppSnack` (sucesso/erro/info, um por vez, toque dispensa, duração
  espelhada `3 s + 35 ms/char > 40, teto 8 s`) — primeiro uso: "Salvo com sucesso" no save
  do sheet; banner âmbar de dia passado no sheet (`K.editorPastReadonly`). O gate "toast
  nunca com literal" (port do `NoToast_CarriesALiteralString`) entrou junto, como o
  registro do PR1 prometia.

## Relatórios, analytics e plataforma (lote 6)

- **Hub de Relatórios** com 3 abas (`ReportsScreen`): Resumo · Histórico · PDF. Melhoria
  nativa sobre o web, que navega entre três rotas — cada aba guarda o próprio filtro.
- **Resumo do Período:** cards por membro com Programado/Realizado/Previsto (U-20) e o
  split U-07 (`cedeu · recebeu`). A contagem é UMA função em core (`caregiverStats`),
  chamada também pelo documento F-33 — no web isso era um comentário pedindo que dois
  trechos não divergissem.
- **Histórico de Ajustes:** quatro abas sobre dois registros (`activity_logs` e os
  `account_logs` do S-10), diff campo-a-campo, "carregar mais" incremental e a entrada
  sintética de fim de trial (F-58 QA 2). **F-45** entra aqui: a alteração vinda de um
  workflow nomeia a origem e carrega as duas mensagens F-44; a busca é enriquecimento e
  nunca derruba a timeline. **F-61** (09/09/2026): cada linha diz também, em bloco neutro,
  se o responsável atribuído **ainda não tinha conta** naquele instante e se foi
  **alteração direta pela pessoa administradora** — fatos carimbados pelo trigger em
  `activity_logs.context` (`authorshipLines` em core); linha anterior ao F-61 não diz nada.
  **F-51** (15/09/2026): as linhas de uma operação de faixa ("Limpar mês" e o "substituir"
  do assistente) carregam o mesmo `context.batch_id`, e a timeline as dobra numa entrada só
  (`groupAuditBatches` em core: quem, quais dias, quantos apagados/planejados), com os
  registros por dia um toque abaixo — o registro continua uma linha por dia, só a leitura
  dobra; o PDF segue imprimindo linha a linha, porque é evidência.
- **Relatório em PDF (F-33) — o redesign:** o `print()` do navegador não existe, então o
  documento é montado no aparelho (`pdf`) e entregue pelo sistema (`printing`: share sheet
  ou impressão nativa). Gate F-32 com falha fechada e **upsell neutro** (T-38).
  **Roboto embarcado**: a Helvetica embutida do dart_pdf não tem Unicode e derruba os
  acentos. **F-61**: as mesmas frases de autoria em cada linha do histórico, e a seção
  **2 · Responsáveis e acesso ao aplicativo** antes do histórico — por responsável, uma
  linha datada por fato (`caregiverTimelines`: adicionado ao calendário por quem, convite
  enviado, criou a conta, sem conta até a geração, saiu). Nenhuma frase qualifica conduta;
  o teste de neutralidade dos catálogos garante.
- **Analytics T-37:** POST direto na Events API do Umami (`text/plain`, sem preflight),
  desligado enquanto não houver website id — o flavor **dev vem vazio de propósito**. O
  contrato no-PII é espelho puro (`sanitizeAnalyticsPath`): query e fragmento caem sempre,
  GUID e id numérico viram `:id`. Eventos portados: `signup_started`, `family_created`,
  `invitee_joined`, `invite_sent`, `wizard_completed` (desde o F-51 com a prop
  `replaced: yes|no` — o assistente substituiu o plano ou só acrescentou; desde o U-55 com
  `handoff: yes|none` — o plano nasceu com horário de troca ou com "não temos horário fixo"),
  `swap_requested`. Os
  `premium-gate-click` chegaram no lote 5, junto das CTAs que eles medem.
- **Alvo web:** habilitado (tensão 1 — Flutter Web substitui o PWA). `flutter build web`
  entra no `verify.yml` e o run imprime o peso gzip do first-load; a medição de aceite do
  canal (Android mediano/4G) é do owner.

## Premium e billing (lote 5)

- **A página Plano e pagamento (`/family/plan`, U-35 — até então uma seção da Família)**
  roda a máquina de estados do `BillingService` da web (`computeBillingUi`): waitlist,
  oferta, ativa, em atraso, agendada (F-42) e premium sem assinatura. A Família guarda só a
  linha *Plano e pagamento*, com o estado do plano no subtítulo (`describePlanRow`, core),
  e todo CTA de gate (F-37, F-40, F-41) navega para ela. O `premium-paywall-view` (F-48)
  dispara quando ESSA página carrega com a oferta — o denominador do funil é a visita à
  página, não mais a visita à aba. O cancelamento pede confirmação e a frase **promete o tempo já pago**; o
  caminho de volta F-42 só aparece para método faturável com cliente no gateway — cartão
  nunca, porque retomar débito automático exige um token que o fluxo hospedado não guarda e
  o servidor recusaria o clique.
- **Dois trilhos, decididos pelo BUILD.** O alvo web usa o rail Asaas (checkout T-39 e Pix
  avulso F-48, abertos no navegador, com `/premium/retorno` fazendo poll até o webhook virar
  o plano). O Android é o canal loja: a política de pagamentos da Play proíbe direcionar
  para compra externa, então ali a oferta é **Play Billing** ou a **nota neutra T-38** —
  nunca um link de checkout.
- **O preço do canal loja é o da Play**, formatado pela loja para o país do comprador. O
  `app_settings` (`billing.price_*`) rege só o rail web. Não existe aritmética de preço no
  trilho da loja de propósito.
- **A nota neutra é o padrão de FALHA, não só o estado desligado**: com
  `billing.store_enabled=false`, sem loja no aparelho, com a consulta de produtos estourando
  ou sem produto publicado, o ramo de loja cai nela. Oferta que a loja não honra é pior que
  oferta nenhuma.
- **O cliente não concede nada.** A compra é alegação: o token vai ao
  `billing-store-verify`, que pergunta à Play Developer API se ela é real e até quando paga.
  O acknowledge à Play só acontece **depois** que o servidor aceita — a Play estorna compra
  não reconhecida em três dias, e reconhecer uma que o servidor recusou deixaria a família
  paga e sem direito.
- **Histórico F-43** preguiçoso na primeira abertura e cacheado depois; some para quem não é
  admin (o RPC recusaria) e para família sem assinatura.
- **Funil T-37 completo** com a dimensão `channel` derivada do mesmo fato de build que
  escolhe o trilho — é ela que separa a coorte da loja da coorte web no Umami.
- **Falta configuração de console (do owner)** para o trilho da loja vender:
  `entrelares-app-legacy/supabase/README.md` §9-bis.

## Fundação visual (U-27)

Antes do cutover, o item **U-27** trocou a camada visual do porte — que trazia 100% das
regras e ~0% do visual — por um sistema de tokens. O que ela estabelece:

- **`lib/theme/tokens.dart` é o ÚNICO lugar onde uma cor pode ser escrita.** Os 79 literais
  `Color(0x…)` que estavam espalhados por 13 arquivos viraram tokens semânticos
  (`accent`/`neutral`/`success`/`warning`/`danger`/`info`, cada um com solid, container,
  onContainer e border). O gate `no_color_literal_test` quebra o build se um literal
  aparecer fora desse arquivo — sem ele, os literais voltam a crescer.
  Os e-mails (Deno, fora do `lib/`) têm o equivalente desde o **U-26**:
  `supabase/functions/_shared/email_layout.ts` é o único lugar onde um e-mail escreve cor, os
  três remetentes só compõem a partir dele, e `email_layout_guard_test` (lane core) exige
  `color` e `background-color` explícitos, contraste AA e nenhuma superfície escura — a faixa
  e o botão `#212529` do convite sumiam em cliente de e-mail no tema escuro.
- **Modo escuro entrou JUNTO com os tokens**, seguindo o sistema
  (`themeMode: ThemeMode.system`). A chave visível para o usuário era a U-12 e **saiu em
  18/09/2026**: o card *Aparência* no perfil (Claro/Escuro/Sistema), guardado em
  `shared_preferences` por aparelho e lido antes do primeiro frame — `themeMode` passou a
  vir do `Appearance` (`lib/services/appearance.dart`), e "Sistema" é uma das três
  respostas, não a ausência de uma. O único desvio da tabela de tokens do registro: no escuro o indigo da marca clareia
  para `#818CF8` — `#4F46E5` sobre `#111827` mede 2,3:1 e deixaria todo rótulo acentuado
  ilegível. Mesma matiz, tom legível.
- **`ColorScheme` escrito à mão**, nunca `fromSeed`: semear a partir do indigo tinge todos
  os cinzas e destrói a neutralidade que a identidade compra.
- **Cor nunca é o único vetor.** Cada slot do calendário carrega uma textura
  (`SlotPattern`) além da matiz — os quatro slots ativos do web continuam coloridos
  (paridade), e com a textura o grid é legível sem visão de cores nenhuma. O dia
  **trocado** fica na cor de quem TEM o dia (o responsável real) e diz a troca com uma
  MARCA — borda tracejada grossa no tom forte dessa cor (`AppTokens.swapInk`) e o ícone ⇄
  no canto superior esquerdo do avatar; a chave *Trocado* da legenda, do card Hoje e da folha do dia é neutra
  e tracejada (U-72, 05/12/2026). Até ali o dia trocado era âmbar inteiro e só a inicial
  dizia de quem era; o âmbar ficou só na marca (`AppTokens.brandAmber`, splash e ícone).
- **Doze componentes compartilhados** em `lib/widgets/ui/` (barril `ui.dart`): cabeçalho de
  seção, cartão, badge, estado vazio, linha rótulo/valor, cabeçalho de folha, par de ações,
  banner, campo de texto, campo de horário (U-37: um campo que abre o seletor nativo, no
  lugar do par de dropdowns hora + minuto), segmentado e avatar. Cada um substituiu de três
  a seis cópias que já tinham divergido entre telas. Duas convenções ficam gravadas neles: **o par de ações
  põe a confirmação PRIMEIRO** (ordem do Blazor — quem chega no cutover tem essa memória
  muscular) e **todo campo tem rótulo permanente**, que é como a WCAG 1.4.11 é satisfeita
  sem engrossar a borda.
- **Uma lista se lê, uma folha se age (U-42, 13/09/2026).** "Para você" e "Enviadas" são
  LINHAS compactas (data · badges · solicitante/para · proposto · chevron) e o toque abre
  `showFrozenDaySheet` — a mesma folha que o calendário abre num dia congelado. Aprovar,
  recusar e cancelar existem em UM lugar (`frozen_day_sheet.dart`); a lista não renderiza
  botão de ação nenhum, e uma linha de "Enviadas" já resolvida é só leitura (as mensagens
  F-44 ficam nela, porque a folha não abre mais para um pedido fechado). Antes eram duas
  cópias da mesma ação — o cartão com campo de texto e dois botões POR pedido, e a folha —
  que já divergiam; as duas formatavam o horário à mão, ignorando `formatTimeString`.
  **U-60 (owner, 05/10/2026) trouxe a resposta de volta à linha de "Para você"**: uma frase
  (`swapRequestSentence`, core — "Ana pede que você fique com a criança na qui, 08/10"), a
  mensagem de quem pediu e *Aprovar* / *Recusar* na própria linha, chamando as MESMAS RPCs do
  S-25 que a folha chama (sem nota nem motivo); *Detalhes* abre a folha para isso. O cartão
  dessa linha não tem toque próprio (U-47). "Enviadas" segue como o U-42 deixou.
- **Família solo edita direto (F-137, 16/12/2026).** Solo = um único responsável com conta
  (`isSoloFamily`, core; `active_member_count() = 1` no banco): os outros são só um nome, foram
  convidados, saíram ou são Visualizadores. Nela não há pedido de troca, modo administrador nem
  a pergunta do S-09: a folha do dia e a de vários dias fazem UMA pergunta ("Quem fica com este
  dia"), cuja resposta reescreve o plano, e "Marcar como dia trocado" guarda o plano e marca o
  dia. Só o que apaga pergunta antes (limpar dia, limpar mês, substituir), e a marca não poupa o
  dia. Os limites do passado (F-40) continuam. É estado derivado, nunca configuração: quando o
  segundo cria a conta, as regras de dois voltam sozinhas.
- **A folha do dia abre pronta para agir, com um toque (U-56, 23/09/2026; substitui o
  padrão do U-25).** Um dia que o leitor pode mudar, hoje ou adiante, abre direto no
  formulário (`daySheetOpening`, core); no topo, as pills do U-25 (`SlotPill`, o mesmo
  desenho da legenda do mês) dizem o estado do dia — responsável real, "Trocado" tracejado,
  "Troca às HH:MM", e "Planejado: X" só no dia trocado. O campo "Responsável planejado" só
  aparece para quem pode respondê-lo (dia vazio, modo administrador, ou admin a quem o toque
  oferece o modo) — para os demais era uma fileira de chips travados (S-09). "Salvar" só
  acende quando o rascunho difere do dia gravado (`dayDraftChanged`, core): o trigger de
  auditoria grava um UPDATE mesmo sem diferença. O RESUMO do U-25 ficou para os dias em que
  nada se salva (passado sem o modo, congelado, offline) e para o dia passado, cujo botão
  principal é o relato (F-67) — ali o ✏️ leva à correção sob o modo administrador. O ✕ do
  cabeçalho (`AppSheetFrame.onClose`, também na folha de dia congelado) fecha em todo modo;
  `day-sheet-closed` (modo × desfecho) mede quantas folhas terminam sem escrita. Origem: o
  U-25 respondeu ao closed alpha ("muito poluída", sem "botão voltar") escondendo o
  formulário atrás do ✏️, e o owner viu quase todo leitor tocar o ✏️ — dois toques onde
  antes era um.
- **Skeletons no lugar dos spinners** onde a forma do que vem é conhecida: o grid do mês, as
  listas de Notificações e de auditoria, os cartões do resumo, Família, Perfil, papéis
  personalizados e o histórico premium. Ficam spinner de propósito: botão em ação (o giro é
  sobre AQUELE toque), barra determinada (o lote e o assistente sabem o progresso — trocar
  por shimmer jogaria informação fora; a substituição do F-51 é UMA ida ao servidor, então
  ali a barra corre indeterminada) e espera sem forma conhecida (splash, retorno do
  pagamento). O shimmer é translação horizontal pura, 1500 ms `easeInOutSine`.
- **Tipografia Inter** (SIL OFL, de `google/fonts`), instanciada nos quatro pesos estáticos
  da escala e subsetada para o range `latin` — 438 glifos, ~57 KB cada, ~96 KB gzip no
  conjunto. Regenerável por `tool/subset_inter.py`. O PDF continua com Roboto: relatório é
  peça quase probatória e uma fonte completa não imprime tofu para um nome incomum.

## Versionamento

| Componente | Versão atual |
|---|---|
| `app` | `0.2.31+33` (U-27 PR3 — skeletons e movimento; **U-27 fechado**) |

Trilha do estágio 3: `0.2.0+2` abertura de flavors → `0.2.1+3` T-55 → `0.2.2+4`…`0.2.4+6`
lote 1 → `0.2.5+7`…`0.2.8+10` lote 2 → `0.2.9+11`…`0.2.13+15` lote 3 →
`0.2.14+16`…`0.2.19+21` lote 4 → `0.2.20+22`…`0.2.24+26` lote 6 →
`0.2.25+27`…`0.2.28+30` lote 5. **Os seis lotes estão entregues** — o app está
funcionalmente completo. Depois deles, a fundação visual do cutover: `0.2.29+31`…`0.2.31+33` U-27, **fechado em
20/08/2026**.

Regra herdada do produto: bump em toda mudança funcional entregue ao owner.

## Decisões herdadas (não reabrir aqui)

- Flutter **3.50.1** via FVM; JDK **17**; `minSdk` **26**.
- `applicationId` por flavor (estágio 3): **dev = `com.entrelares.flutter`** — DIFERENTE
  do pacote da Play de propósito, para o APK dev coexistir com o app instalado da loja no
  aparelho do owner — e **prod = `com.entrelares.app`** (mesma assinatura de upload —
  validado no estágio 0; assinatura release por flavor entregue no T-55).
- O cliente ESPELHA, o banco IMPÕE — RLS, RPCs, sudo S-10 e revision/revision_token são a
  segurança; este app é só mais um caller.
- Paridade é piso, não teto: onde o Flutter der melhoria natural (Realtime no lugar do
  poll, swipe entre meses, bottom sheet nativo), a fatia usa — sem mudar regra de servidor.
