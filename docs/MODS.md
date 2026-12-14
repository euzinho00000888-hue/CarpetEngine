# Mods in Carpet Engine

## Where mods live

| Platform | Folder |
| --- | --- |
| Windows | `mods/` next to `CarpetEngine.exe` |
| Android | `Android/data/com.carpetengine.game/files/mods/` |

Each mod is one folder. A native (V-Slice) mod has `_polymod_meta.json`:

```
mods/my-mod/
  _polymod_meta.json
  data/songs/<id>/<id>-metadata.json
  data/songs/<id>/<id>-chart.json
  data/characters/*.json     data/stages/*.json     data/levels/*.json     data/players/*.json
  songs/<id>/Inst.ogg        songs/<id>/Voices-<character>.ogg
  images/  sounds/  scripts/
```

## The MODS menu

- **ENABLE / DISABLE**, **UP / DOWN** (load order: lower mods override higher ones)
- **IMPORT ZIP...** (Windows): pick a `.zip`. A mod folder can be at the root of the zip or inside one folder.
- **SCAN INBOX** (Android has no file picker): drop `.zip` files into `mods_inbox/` (next to `mods/`) and press it.
- **EXPORT .ZIP**: writes `exports/<mod>.zip`, ready to share.
- **DELETE**: press twice to confirm.
- **RE-CONVERT PSYCH**: runs the Psych converter again on the selected mod.
- Leaving the menu reloads the game's data when something changed.

If you never open the Mods menu, every installed mod is loaded (the V-Slice behavior).

## Psych Engine mods

Importing a Psych mod (it has `data/<song>/*.json`, `weeks/`, `characters/`, `stages/`) converts it **in place**; the original Psych files are kept.

| Psych | Converted to |
| --- | --- |
| `data/<song>/<song>[-diff].json` | `data/songs/<id>/<id>-metadata.json` and `-chart.json` (notes, BPM changes, camera focus, events, scroll speed) |
| `songs/<song>/Inst.ogg`, `Voices.ogg` | `songs/<id>/Inst.ogg`, `Voices-<player>.ogg` |
| `characters/*.json` (Sparrow atlases) | `data/characters/*.json` |
| `stages/*.json` | `data/stages/*.json` (positions shifted to the V-Slice origin; **approximate, tune them in the editors**) |
| `weeks/*.json` | `data/levels/*.json` |
| Psych events | A `PsychEvent` that the Lua bridge runs; "Change Scroll Speed" and "Play Animation" become native events |
| `scripts/*.lua`, `custom_events/*.lua`, `custom_notetypes/*.lua`, `stages/<stage>.lua`, `data/<song>/*.lua` | Left in place; run only in builds made with `-DFEATURE_LUA` |

Not converted: Psych's `.hx` scripts, video cutscenes, custom note-type *sprites*.

## Editors and where they write

All editors ask for a **Target mod folder** at the top; they create it if needed.
`Chart` -> `data/songs/<id>/`, `Character` -> `data/characters/`, `Player` -> `data/players/`,
`Week` -> `data/levels/`, `Script` -> `scripts/`, `Mod Info` -> `_polymod_meta.json`.

## Auto Chart

In the Chart Editor, put the audio at `<mod>/songs/<id>/Inst.ogg`, press **LOAD**, choose a level and
**GENERATE CHART**. It finds the BPM (or uses the BPM you typed), detects hits in the bass / mids / highs, snaps them
to a 16th-note grid and maps low sounds to the left / down lanes and high sounds to up / right.
It is a first draft: expect to delete and add notes. **UNDO** brings your old chart back.
Only 16-bit `.ogg` is analyzed, and a long song can freeze the screen for a few seconds.
