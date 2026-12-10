PROGEST MZ V47.7.0 — PACOTE COMPLETO

CONTEUDO
- index.html: aplicacao completa (modulos da base V47.6.7 recebida) com configuracao Supabase central incorporada.
- sw.js: cache PWA versionada, actualizacao segura e sem cache de chamadas Supabase.
- manifest.json, favicon e icons/: instalacao PWA.
- database/migration.sql: nota SQL informativa; nao altera o esquema.

PUBLICACAO NO GITHUB PAGES
1. Faça uma copia de seguranca do repositorio actual.
2. Extraia este ZIP.
3. Carregue TODO o conteudo desta pasta para a raiz do repositorio progest-mz, mantendo a pasta icons/ e database/.
4. Substitua os ficheiros com o mesmo nome. Pode remover config.js antigo: esta versao ja incorpora a configuracao no index.html.
5. Aguarde o GitHub Pages publicar.
6. Abra https://dinochimbua.github.io/progest-mz/ numa janela privada ou limpe apenas a cache do navegador. Nao limpe dados do Supabase.

CONFIGURACAO
A URL e a chave publica publishable estao incorporadas no index.html para todos os dispositivos. A chave publica e visivel no navegador por desenho do Supabase. Nunca inserir service_role.

IMPORTANTE
- Esta actualizacao nao executa SQL nem altera dados existentes.
- O pacote inclui os ficheiros locais referenciados pelo HTML/PWA. Bibliotecas externas (Supabase JS, XLSX, JSZip, JsBarcode, jsPDF) continuam a ser carregadas por CDN e requerem internet na primeira carga.
- O modo offline nao consegue autenticar utilizadores novos nem sincronizar dados sem internet.
- Teste primeiro numa janela privada; nao apague tabelas nem dados.
