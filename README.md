# Minitela

Controle da tela auxiliar Minitela. O esquema de ícones atual fica em `assets/icons`.

A cada push, a action em `.github/workflows/build.yml` rasteriza os SVGs, compila o `Texture.acf` com o toolchain em `ahmi/toolchain` e gera:

- `Minitela-x86_64.AppImage`
- `Minitela-x86_64.AppImage.zsync`
- `Minitela-Setup.exe`
- o artefato `minitela-acf` com o `Texture.acf`

Quando o build da `main` termina, a action publica uma release no GitHub com esses arquivos. O texto da release lista os commits que entraram nela.

O `Texture.acf` fica em `assets/acf/` só na máquina local e não entra no git. No computador, o app copia esse arquivo para `~/.local/share/minitela/flash/` (ou `%APPDATA%\minitela\flash` no Windows). O AppImage e o instalador levam o conversor de GIF e o compilador do ACF. Como o pacote é somente leitura, o app copia essas ferramentas para `~/.local/share/minitela/runtime/` (ou `%APPDATA%\minitela\runtime`) e grava os GIFs ali.

O `Texture.acf` de fábrica não guarda os GIFs em bytes soltos: o compilador transforma cada quadro em textura. Os GIFs originais estão em `ahmi/factory/file.zip`. A build das telas usa esses GIFs de fábrica. Os slots do app começam com os mesmos arquivos, e a troca fica a cargo do usuário.

O AppImage inclui um Python próprio com Pillow. No Linux, compilar o ACF também precisa do Wine ou do Proton. Se nenhum dos dois estiver instalado, a primeira abertura oferece instalar o Wine. No Windows, o instalador usa o Python do sistema com Pillow. A minitela guarda a versão desse firmware no registrador 1157. O app pergunta essa versão ao conectar e só regrava quando ela for diferente da versão local. Quando os GIFs recompilam o ACF, a versão local sobe e a nova fica gravada na tela.

A versão do app em `pubspec.yaml` sai dos commits: `python3 tool/sync_version.py`. `feat` sobe o número menor, os demais commits sobem a correção. Se a release mais recente do GitHub for maior que a versão instalada, a configuração mostra a opção de atualizar.

O AppImage leva as informações de atualização do GitHub. O Gear Lever lê esses dados e pode atualizar o arquivo sozinho. A release publica também o `Minitela-x86_64.AppImage.zsync`. No Windows, o instalador aponta a página de atualizações para a release mais recente e substitui a instalação anterior.

A chave da API OpenWeather fica só no computador, em `~/.config/minitela/settings.json` ou no `.env` local. Esses arquivos não entram no git.

Na primeira inicialização o app sugere abrir junto com o sistema. Depois, isso fica na configuração: no Linux grava `~/.config/autostart/minitela.desktop`; no Windows, a chave `Run` do usuário.

Com 20% de bateria ou com o sistema em economia de energia, a minitela baixa o brilho para 20%. Quando o notebook reduz o brilho por inatividade, a minitela entra no mesmo modo e volta ao brilho anterior assim que o uso recomeça. Com a tampa fechada a minitela desliga; ao abrir a tampa, ela liga de novo.

Para baixar as dependências neste Fedora:

```bash
bash tool/pub_get.sh
```

O build Linux compila a `libayatana-appindicator-glib` junto com o app. Precisa do GLib de desenvolvimento:

```bash
sudo dnf install glib2-devel
```
