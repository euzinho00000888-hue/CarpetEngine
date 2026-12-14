# Psych Lua bridge

Lua is **off by default** because it needs one extra native library (LuaJIT, through `hxluajit`).

## Turning it on

- GitHub build: `gh workflow run carpet-build.yml -f lua=true`
- Local build: `haxelib git hxluajit https://github.com/MAJigsaw77/hxluajit.git` and add `-DFEATURE_LUA` to the `lime build` command.

## What runs

Scripts of **enabled** mods: `scripts/*.lua`, `custom_events/*.lua`, `custom_notetypes/*.lua`, `stages/<stage>.lua`, `data/<song>/*.lua`.
Callbacks: `onCreate`, `onCreatePost`, `onCountdownStarted`, `onSongStart`, `onUpdate(elapsed)`, `onBeatHit`, `onStepHit`,
`goodNoteHit`, `opponentNoteHit`, `noteMiss`, `onEvent(name, value1, value2)`, `onEndSong`.

## Functions

`debugPrint`, `getProperty`, `setProperty`, `getRandomInt`, `getRandomFloat`, `getSongPosition`, `getHealth`, `setHealth`, `addHealth`, `addScore`,
`getColorFromHex`, `stringStartsWith`, `stringEndsWith`, `stringSplit`, `triggerEvent`, `precacheImage`, `precacheSound`, `close`,
`makeLuaSprite`, `makeAnimatedLuaSprite`, `addAnimationByPrefix`, `objectPlayAnimation`, `addLuaSprite`, `removeLuaSprite`, `setObjectCamera`,
`scaleObject`, `setScrollFactor`, `screenCenter`, `setGraphicSize`, `updateHitbox`,
`makeLuaText`, `addLuaText`, `setTextString`, `setTextSize`, `setTextColor`,
`doTweenX`, `doTweenY`, `doTweenAlpha`, `doTweenAngle`, `doTweenZoom`, `cancelTween`, `runTimer`, `cancelTimer`,
`playSound`, `characterPlayAnim`, `cameraShake`, `cameraFlash`, `cameraFade`, `endSong`.

Also the usual constants: `Function_Continue`, `Function_Stop`, `screenWidth`, `screenHeight`.

## Known gaps

- Property paths with array indexes (`strumLineNotes.members[0].x`) are not supported.
- Psych's built-in HScript (`runHaxeCode`), shaders and video functions are not there.
- A missing function is skipped, not an error, so partially supported mods still load; look for `[Lua]` lines in the log.

For new scripts prefer **HScript** modules (Script Editor): they use the engine directly and have no gaps.
