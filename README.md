<div align="center">

# Carpet Engine

**A Friday Night Funkin' engine built on V-Slice, with a mods menu, Psych Engine mod support and a set of in-game editors that also work on phones.**

</div>

> Carpet Engine is a fan project built on the open-source V-Slice code of Friday Night Funkin' (Apache 2.0).
> The game's art and audio are **not** part of this repository: they are downloaded from
> [FunkinCrew/Funkin.assets](https://github.com/FunkinCrew/Funkin.assets) (see its license) when you build.

## What is different from V-Slice

| Area | What Carpet adds |
| --- | --- |
| Title screen | Scrolling green and black checkerboard, animated Carpet logo, no girlfriend |
| Main menu | Modes sit side by side in the middle; LEFT / RIGHT (or swipe, or tap) to pick; two black bars show the selected mode and the full list |
| Mods menu | Enable / disable, reorder, **import a .zip**, **export a mod as .zip**, delete, auto-convert Psych mods |
| Psych Engine mods | Converter for songs, characters, stages and weeks, plus a Lua bridge (optional, see `docs/LUA.md`) |
| Chart Editor | Works with mouse, touch and keyboard, hit sounds, slow-down playback, sustains, **Auto Chart** from the song audio |
| Character Editor | Animations, offsets, camera offsets, Sparrow (XML) or Adobe Animate atlas |
| Player Editor | The Character Select player (Choose Your Fighter): Adobe Animate **or Sparrow XML atlas** |
| Script Editor | Write `.hxc` / HScript with a syntax checker that jumps to the broken line (and `.lua` files) |
| Characters | Boyfriend, Girlfriend and Daddy Dearest ship built in as `carpet-bf`, `carpet-gf`, `carpet-dad` (Sparrow atlases) |
| Week / Mod Info editors | Story weeks and `_polymod_meta.json` |

Open the editors from the main menu: **EDITORS**. Open the mods menu: **MODS**.

## Building

You do not need a PC: GitHub builds it for you. See **[docs/TERMUX.md](docs/TERMUX.md)** (Portuguese, for Termux with `gh` and `git`).

The short version:

```sh
gh workflow run carpet-build.yml        # Windows + Android
gh run watch                            # follow it
gh run download -n CarpetEngine-android # the .apk
gh run download -n CarpetEngine-windows # the .zip for Windows
```

To build on your own PC, follow `docs/COMPILING.md` (V-Slice) and put the assets in `assets/`:

```sh
git clone --depth 1 https://github.com/FunkinCrew/Funkin.assets assets
git clone --depth 1 --filter=blob:none --sparse https://github.com/FunkinCrew/Funkin.art art && git -C art sparse-checkout set icons
haxelib run lime build windows -release
```

## More documentation

- [docs/MODS.md](docs/MODS.md): mod folders, importing, exporting, Psych conversion
- [docs/LUA.md](docs/LUA.md): turning Lua on and what is supported
- [docs/TERMUX.md](docs/TERMUX.md): building from the phone (Portuguese)
- [docs/COMPILAR_NO_PC.md](docs/COMPILAR_NO_PC.md): building on a Windows PC (Portuguese)
- [docs/UPSTREAM_README.md](docs/UPSTREAM_README.md): the original V-Slice readme

## Status

The code was written without access to a Haxe compiler, so **the first build may stop on a compile error or two**. Send the error text back and it is normally a one-line fix.
