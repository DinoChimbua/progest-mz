# ProGest MZ V47.10.0 — PWA

Pacote de publicação GitHub Pages com a aplicação HTML recebida, manifest, Service Worker e ícones PWA.

## Estrutura

- `index.html` — aplicação principal (mantém as funcionalidades do HTML fornecido).
- `manifest.json` — configuração de instalação `standalone`.
- `sw.js` — cache do app shell, sem armazenar dados privados ou respostas Supabase.
- `icons/` — ícones 192/512, incluindo versões maskable.

## Publicação

Faça backup do site actual e publique o conteúdo desta pasta na mesma raiz/subpasta do GitHub Pages que contém o ProGest MZ. Preserve a estrutura relativa. Abra o URL HTTPS e instale por **Instalar aplicação**, não por **Adicionar ao ecrã principal**.

## Limitações

O HTML foi preservado, com actualização do título da versão. Não houve teste de integração no Supabase nem teste físico de instalação Android. O backend continua dependente de Internet; o Service Worker não armazena dados privados.
