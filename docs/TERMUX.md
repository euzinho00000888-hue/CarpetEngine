# Compilar a Carpet Engine pelo Termux (Windows + Android)

Os comandos abaixo assumem que o `git` e o `gh` já estão instalados e logados (`gh auth status` mostra "Logged in").
Quem compila é o **GitHub Actions**, não o celular: o Termux só dispara a compilação e baixa os arquivos prontos.

## 1. Criar o repositório e enviar o projeto (uma vez só)

Extraia o `CarpetEngine.zip` numa pasta e, dentro dela:

```sh
cd CarpetEngine
git init -b main
git add -A
git commit -m "Carpet Engine"
gh repo create CarpetEngine --private --source=. --push
```

Os assets do jogo (imagens e músicas, mais de 1 GB) **não ficam no repositório**: o workflow baixa do `FunkinCrew/Funkin.assets` durante a compilação. Você não precisa ter isso no celular.

## 2. Compilar (Windows e Android juntos)

```sh
gh workflow run carpet-build.yml -f platforms=both -f lua=false
```

| Opção | Valores |
| --- | --- |
| `platforms` | `both`, `windows`, `android` |
| `lua` | `true` liga o suporte a Lua dos mods da Psych Engine |

## 3. Acompanhar

```sh
gh run list --workflow=carpet-build.yml -L 3
gh run watch "$(gh run list --workflow=carpet-build.yml -L1 --json databaseId -q '.[0].databaseId')"
```

O Windows leva em torno de 40 a 90 minutos na primeira vez (as próximas são mais rápidas por causa do cache). O Android costuma levar mais. Se falhar:

```sh
gh run view --log-failed
```

Me mande as últimas linhas do erro que eu corrijo.

## 4. Baixar os arquivos prontos

```sh
ID="$(gh run list --workflow=carpet-build.yml -L1 --json databaseId -q '.[0].databaseId')"
gh run download "$ID" -n CarpetEngine-android -D ~/storage/downloads/CarpetEngine
gh run download "$ID" -n CarpetEngine-windows -D ~/storage/downloads/CarpetEngine
```

(`~/storage/downloads` existe depois do `termux-setup-storage`.)

## 5. Instalar

- **Celular:** `termux-open ~/storage/downloads/CarpetEngine/CarpetEngine-*.apk` e permita "instalar apps desconhecidos". O APK é assinado com uma chave gerada na hora; ao instalar uma versão nova, desinstale a anterior se der conflito de assinatura.
- **Windows:** pegue `CarpetEngine-windows.zip` (no PC com o mesmo comando `gh run download`, ou pelo site em *Actions > a execução > Artifacts*), extraia e abra `CarpetEngine.exe`.

## 6. Mexer no código e compilar de novo

```sh
git add -A
git commit -m "minha mudança"
git push
gh workflow run carpet-build.yml
```

## Dicas

- Repositório privado gasta os minutos grátis do GitHub (o Windows conta em dobro). Para builds ilimitados deixe público: `gh repo edit --visibility public --accept-visibility-change-consequences`. Os assets continuam fora do repositório.
- Mods no celular: pasta `Android/data/com.carpetengine.game/files/mods/`. Zips para importar vão em `mods_inbox/` ao lado dela, e dentro do jogo você usa MODS > SCAN INBOX.
