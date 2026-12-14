package funkin.carpet.editors;

import flixel.FlxSprite;
import flixel.text.FlxText;
import funkin.carpet.ui.CarpetUI;
import funkin.ui.MusicBeatState;
import funkin.ui.mainmenu.MainMenuState;

typedef EditorEntry =
{
  var label:String;
  var description:String;
  var open:Void->Void;
}

/**
 * Lists every editor: the ones built into the game (chart, stage, animation) and the Carpet ones.
 */
class EditorsMenuState extends MusicBeatState
{
  var checker:FlxSprite;
  var list:CList;
  var info:FlxText;
  var entries:Array<EditorEntry> = [];

  override function create():Void
  {
    super.create();

    entries = [
      {
        label: 'Character Editor',
        description: 'Create characters from a Sparrow XML sheet: animations, offsets, camera, health icon. Live preview.',
        open: () -> FlxG.switchState(() -> new CharacterEditorState())
      },
      {
        label: 'Player Editor',
        description: 'Playable characters for "Choose your fighter". The select sprite can be an Adobe Animate atlas OR a Sparrow XML sheet.',
        open: () -> FlxG.switchState(() -> new PlayerEditorState())
      },
      {
        label: 'Chart Editor + Auto Chart',
        description: 'Place notes and sustains with mouse, touch or keys, listen with hit sounds, and let AUTO CHART draft a chart from the song audio. Works on phones too.',
        open: () -> FlxG.switchState(() -> new CarpetChartEditorState())
      },
      {
        label: 'Script Editor (Haxe)',
        description: 'Write .hxc / HScript code for modules, songs, stages and characters, with a syntax checker that points at the bad line.',
        open: () -> FlxG.switchState(() -> new ScriptEditorState())
      },
      {
        label: 'Week Editor',
        description: 'Story mode weeks: name, title image, song list, background color.',
        open: () -> FlxG.switchState(() -> new LevelEditorState())
      },
      {
        label: 'Mod Info Editor',
        description: 'Create a mod folder and edit its title, author, description and version.',
        open: () -> FlxG.switchState(() -> new ModInfoEditorState())
      }
    ];

    #if FEATURE_CHART_EDITOR
    entries.unshift({
      label: 'Chart Editor (V-Slice, PC only)',
      description: 'The full V-Slice chart editor: notes, events, difficulties, variations.',
      open: () -> FlxG.switchState(() -> new funkin.ui.debug.charting.ChartEditorState())
    });
    #end
    #if FEATURE_STAGE_EDITOR
    entries.push({
      label: 'Stage Editor',
      description: 'Place props and characters, set camera zoom, export a stage JSON.',
      open: () -> FlxG.switchState(() -> new funkin.ui.debug.stageeditor.StageEditorState())
    });
    #end
    #if FEATURE_ANIMATION_EDITOR
    entries.push({
      label: 'Animation / Offset Editor',
      description: 'The V-Slice tool for tuning character animation offsets.',
      open: () -> FlxG.switchState(() -> new funkin.ui.debug.anim.DebugBoundingState())
    });
    #end

    checker = CarpetTheme.makeTiledChecker(96, 0xFF050805, 0xFF0C1F10);
    add(checker);
    add(CarpetTheme.makeText(24, 14, 700, 'EDITORS', 44, CarpetTheme.GREEN));

    list = new CList(24, 100, 430, FlxG.height - 100 - 90, 40);
    list.items = [for (e in entries) e.label];
    list.onSelect = (_) -> showInfo();
    list.onAccept = (i) -> entries[i].open();
    add(list);

    info = CarpetTheme.makeText(490, 110, FlxG.width - 520, '', 24);
    add(info);
    add(new CButton(490, 400, 260, 56, 'OPEN', () -> entries[list.selected].open()));
    add(new CButton(24, FlxG.height - 70, 160, 48, 'BACK', goBack));
    showInfo();
  }

  function showInfo():Void
  {
    var e = entries[list.selected];
    info.text = e.label + '\n\n' + e.description;
  }

  function goBack():Void
  {
    FlxG.switchState(() -> new MainMenuState());
  }

  override function update(elapsed:Float):Void
  {
    super.update(elapsed);
    CarpetTheme.scrollChecker(checker, 96, elapsed, 12);
    if (controls.BACK_P #if android || FlxG.android.justReleased.BACK #end) goBack();
  }
}
