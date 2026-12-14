# Compilar a Carpet Engine no PC (Windows)

Só precisa disso se quiser compilar no próprio computador. Pelo celular, use o `docs/TERMUX.md`.

1. Instale o **Haxe 4.3.7** (haxe.org), o **Git** e o **Visual Studio Build Tools** com *MSVC v143 x64/x86* e *Windows 10/11 SDK*.
2. Baixe o projeto e os assets:
   ```
   git clone https://github.com/SEU_USUARIO/CarpetEngine
   cd CarpetEngine
   git clone --depth 1 https://github.com/FunkinCrew/Funkin.assets assets
   git clone --depth 1 --filter=blob:none --sparse https://github.com/FunkinCrew/Funkin.art art
   git -C art sparse-checkout set icons
   ```
3. Instale as bibliotecas:
   ```
   haxelib --global git haxelib https://github.com/FunkinCrew/haxelib.git
   haxelib --global git hmm https://github.com/FunkinCrew/hmm.git
   haxelib --global run hmm install
   haxelib run lime setup -alias -y
   haxelib run lime rebuild windows
   ```
4. Compile e abra:
   ```
   lime test windows
   ```
   (`lime build windows -release` só compila; o jogo fica em `export/release/windows/bin`.)

Para o Lua dos mods da Psych: `haxelib git hxluajit https://github.com/MAJigsaw77/hxluajit.git` e adicione `-DFEATURE_LUA` ao comando.
