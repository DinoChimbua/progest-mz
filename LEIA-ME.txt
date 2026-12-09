# ProGest MZ V47.6.4 — Fecho de Caixa e Relatórios

## Conteúdo do pacote
- `index.html` — aplicação ProGest MZ V47.6.4.
- `manifest.json`, `sw.js`, `favicon.ico`, `favicon.png` — suporte PWA.
- `icons/` — ícones 192/512 px e variantes maskable.
- `database/migration.sql` — migração V47.5.0 necessária para sessões de caixa e reconciliação.

## Novidades V47.6.4
- Corrigido o erro `Cannot access 'payableRows' before initialization` no módulo Contas a pagar. O estado da lista é agora inicializado junto das variáveis globais, antes dos callbacks de autenticação e carregamento.
- O registo de uma dívida continua a ser feito no Supabase; após guardar, a lista é recarregada para apresentar a operação.
- Corrigido o erro `Cannot access 'PORTABILITY_TABLES' before initialization`: a lista de tabelas de portabilidade agora é inicializada no estado global, antes dos callbacks de autenticação e carregamento da empresa.
- Correcção do erro `companies is not defined` na geração do ZIP de recibos salariais; agora usa os dados da empresa autenticada.
- Validação de cada PDF antes de o adicionar ao ZIP, para evitar criar um arquivo com recibos inválidos.
- Resumo de sessões abertas/fechadas e diferenças positivas/negativas.
- Histórico com abertura, entradas, saídas, saldo esperado, dinheiro contado e diferença.
- Detalhes por sessão com movimentos incluídos no intervalo entre abertura e fecho.
- Identificação dos utilizadores por ID nos dados da sessão.
- Exportação CSV, Excel (.xlsx) e relatório imprimível/guardar como PDF.
- Não cria movimentos de ajuste e não altera os movimentos financeiros existentes.

## Instalação / actualização
1. Faça backup da base de dados e guarde uma cópia do `index.html` actualmente publicado.
2. Se a migração V47.5.0 já foi executada e a tabela/funções foram confirmadas, **não execute novamente**; caso contrário, execute `database/migration.sql` no SQL Editor do Supabase.
3. Publique o conteúdo deste pacote na raiz do repositório GitHub Pages, mantendo as pastas `icons/` e `database/`.
4. Aguarde a publicação e actualize a aplicação. Se estiver instalada como PWA, feche e reabra após a actualização.

## Atenção ao primeiro dia
O saldo de abertura deve ser o valor contado fisicamente no caixa naquele momento. Os 58.390 MT anteriormente calculados eram apenas o saldo líquido dos movimentos registados, não um saldo físico confirmado. Não use esse valor como abertura sem contagem física.

## Segurança e limites
- O relatório usa movimentos disponíveis no histórico carregado da empresa e o período da sessão.
- O fecho definitivo e o saldo esperado são calculados no Supabase pela função já existente.
- A migração incluída é a V47.5.0, sem alterações de esquema específicas nesta V47.6.4.
- O service worker não armazena respostas de APIs externas/Supabase nem dados privados.
