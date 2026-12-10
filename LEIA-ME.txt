PROGEST MZ V47.7.1 — PACOTE COMPLETO

CORRECCAO PRINCIPAL
- O arranque do Supabase foi separado do grande script da aplicação.
- O bootstrap independente chama a inicialização depois do carregamento completo da página.
- O formulário de configuração começa oculto e só é mostrado quando não existe configuração válida ou quando ocorre uma falha explícita.
- A configuração pública central permanece incorporada no index.html.
- O cache PWA recebeu nova identificação V47.7.1.

PUBLICAÇÃO
1. Faça uma cópia de segurança do repositório GitHub.
2. Extraia este ZIP.
3. Envie TODO o conteúdo desta pasta para a raiz do repositório progest-mz, substituindo os ficheiros existentes.
4. Não coloque a pasta externa ProGest_MZ_V47_7_1_PACOTE_COMPLETO como subpasta no repositório; os ficheiros index.html, sw.js e manifest.json devem ficar na raiz.
5. Aguarde o GitHub Pages publicar e abra https://dinochimbua.github.io/progest-mz/?v=4771

IMPORTANTE
- Não execute o SQL de referência incluído em database/. Ele é apenas uma cópia histórica da migração V43 presente no pacote V44.1.2.
- Nenhuma tabela ou registo Supabase é alterado por esta actualização.
- A chave incorporada é uma chave pública publishable. Nunca inclua service_role.
- Ainda é necessário testar no navegador real com ligação à instância Supabase.
