# Minitela

Controle da tela auxiliar Minitela. O esquema de ícones atual fica em `assets/icons`.

A cada push, a action em `.github/workflows/build.yml` rasteriza os SVGs, compila o `Texture.acf` com o toolchain em `ahmi/toolchain` e gera:

- `Minitela-x86_64.AppImage`
- `Minitela-Setup.exe`
