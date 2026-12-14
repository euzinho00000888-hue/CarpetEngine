package funkin.carpet.editors;

import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.sound.FlxSound;
import flixel.util.FlxColor;
import funkin.carpet.editors.AutoChart;
import funkin.carpet.editors.EditorKit;
import funkin.carpet.ui.CarpetUI;
import haxe.Json;
import haxe.io.Path;
import openfl.geom.Rectangle;
#if sys
import sys.FileSystem;
#end

typedef ChartNote =
{
  var t:Float;
  var d:Int;
  var l:Float;
  var k:Null<String>;
}

/**
 * Carpet chart editor. Works with mouse, touch and keyboard, so it runs on phones too
 * (the full V-Slice chart editor is desktop only). Includes AUTO CHART.
 *
 * Files:  data/songs/<id>/<id>-metadata.json, data/songs/<id>/<id>-chart.json, songs/<id>/Inst.ogg
 *
 * Layout: opponent lanes (4-7) on the left, player lanes (0-3) on the right, time runs downwards.
 * Tap an empty cell to place a note, drag down from it for a sustain, tap a note to delete it.
 */
class CarpetChartEditorState extends EditorBase
{
  static inline var LANE_W:Int = 44;
  static inline var GRID_W:Int = LANE_W * 8;
  static inline var GRID_H:Int = 596;
  static inline var HIT_Y:Int = 150;
  static inline var GRID_X:Int = 410;
  static inline var GRID_Y:Int = 84;
  static inline var NOTE_H:Int = 20;

  static final LANE_COLORS:Array<Int> = [0xFFC24B99, 0xFF00FFFF, 0xFF12FA05, 0xFFF9393F];
  static final SNAPS:Array<Int> = [4, 8, 12, 16, 24, 32];

  // widgets
  var fSong:CTextField;
  var fDiff:CTextField;
  var fBpm:CTextField;
  var fSpeed:CTextField;
  var fOffset:CTextField;
  var fPlayer:CTextField;
  var fOpponent:CTextField;
  var fStage:CTextField;
  var tSnap:CToggle;
  var tRate:CToggle;
  var tTicks:CToggle;
  var tAutoDiff:CToggle;
  var tAutoSides:CToggle;
  var tAutoSustain:CToggle;
  var playBtn:CButton;
  var clearBtn:CButton;
  var canvas:FlxSprite;
  var info:FlxText;
  var seekBg:FlxSprite;
  var seekFill:FlxSprite;

  // chart state
  var notes:Array<ChartNote> = [];
  var undoNotes:Null<Array<ChartNote>> = null;
  var metaRaw:Null<Dynamic> = null;
  var chartRaw:Null<Dynamic> = null;
  var pos:Float = 0;
  var pxPerMs:Float = 0.28;
  var playing:Bool = false;
  var snd:Null<FlxSound> = null;
  var songLength:Float = 0;
  var lastTickPos:Float = 0;
  var clearArmed:Float = 0;
  var infoTimer:Float = 0;
  #if sys
  var audioBuffer:Null<lime.media.AudioBuffer> = null;
  #end

  // mouse editing
  var dragNote:Null<ChartNote> = null;
  var pendingDelete:Null<ChartNote> = null;
  var dragMoved:Bool = false;
  var autoCountdown:Int = 0;

  var bpm(get, never):Float;
  var stepMs(get, never):Float;
  var offsetMs(get, never):Float;

  public function new()
  {
    super('CHART EDITOR');
  }

  function get_bpm():Float
  {
    var v:Float = Std.parseFloat(fBpm.text);
    return (Math.isNaN(v) || v < 20) ? 100 : v;
  }

  function get_stepMs():Float
  {
    return 60000.0 / bpm / (SNAPS[tSnap.value] / 4);
  }

  function get_offsetMs():Float
  {
    var v:Float = Std.parseFloat(fOffset.text);
    return Math.isNaN(v) ? 0 : v;
  }

  override function build():Void
  {
    var x:Float = 24;
    // --- song section ---
    fSong = new CTextField(x, 76, 170, 'Song id', 'my-song');
    fDiff = new CTextField(x + 182, 76, 170, 'Difficulty', 'normal');
    fBpm = new CTextField(x, 132, 108, 'BPM', '100');
    fSpeed = new CTextField(x + 120, 132, 108, 'Scroll speed', '1.8');
    fOffset = new CTextField(x + 240, 132, 112, 'Grid offset (ms)', '0');
    fBpm.numeric = fSpeed.numeric = fOffset.numeric = true;
    fPlayer = new CTextField(x, 188, 108, 'Player', 'carpet-bf');
    fOpponent = new CTextField(x + 120, 188, 108, 'Opponent', 'carpet-dad');
    fStage = new CTextField(x + 240, 188, 112, 'Stage', 'mainStage');
    for (w in [fSong, fDiff, fBpm, fSpeed, fOffset, fPlayer, fOpponent, fStage])
      add(w);

    add(new CButton(x, 248, 170, 40, 'LOAD', load));
    add(new CButton(x + 182, 248, 170, 40, 'SAVE', save));
    playBtn = new CButton(x, 298, 170, 40, 'PLAY', togglePlay);
    add(playBtn);
    add(new CButton(x + 182, 298, 170, 40, 'UNDO', undo));
    tSnap = new CToggle(x, 348, 170, 'Snap', [for (s in SNAPS) '1/$s'], 3);
    tRate = new CToggle(x + 182, 348, 170, 'Speed', ['1x', '0.75x', '0.5x'], 0, (_) -> applyRate());
    tTicks = CToggle.onOff(x, 390, 352, 'Hit sounds', true);
    add(tSnap);
    add(tRate);
    add(tTicks);

    // --- auto chart ---
    add(CarpetTheme.makeText(x, 440, 352, 'AUTO CHART  (from Inst.ogg)', 18, CarpetTheme.GREEN));
    tAutoDiff = new CToggle(x, 466, 170, 'Level', ['EASY', 'NORMAL', 'HARD', 'INSANE'], 1);
    tAutoSides = new CToggle(x + 182, 466, 170, 'Sides', ['PLAYER', 'ALTERNATE', 'BOTH'], 1);
    tAutoSustain = CToggle.onOff(x, 508, 352, 'Sustains', true);
    add(tAutoDiff);
    add(tAutoSides);
    add(tAutoSustain);
    add(new CButton(x, 550, 352, 44, 'GENERATE CHART', startAuto, CarpetTheme.GREEN_DARK));
    clearBtn = new CButton(x, 604, 352, 36, 'CLEAR NOTES', clearNotes);
    add(clearBtn);
    add(CarpetTheme.makeText(x, 648, 352, 'Type a BPM first to skip tempo detection (0 or blank = detect).', 14, CarpetTheme.TEXT_DIM));

    // --- grid ---
    canvas = new FlxSprite(GRID_X, GRID_Y).makeGraphic(GRID_W, GRID_H, FlxColor.BLACK, true);
    canvas.scrollFactor.set();
    add(canvas);

    // --- right panel ---
    var rx:Float = 800;
    info = CarpetTheme.makeText(rx, 84, 456, '', 20, CarpetTheme.TEXT);
    add(info);
    add(new CButton(rx, 250, 108, 40, '-MEASURE', () -> seekBy(-4 * 60000 / bpm)));
    add(new CButton(rx + 116, 250, 108, 40, '-BEAT', () -> seekBy(-60000 / bpm)));
    add(new CButton(rx + 232, 250, 108, 40, '+BEAT', () -> seekBy(60000 / bpm)));
    add(new CButton(rx + 348, 250, 108, 40, '+MEASURE', () -> seekBy(4 * 60000 / bpm)));
    add(new CButton(rx, 298, 108, 40, 'ZOOM -', () -> pxPerMs = Math.max(0.08, pxPerMs * 0.8)));
    add(new CButton(rx + 116, 298, 108, 40, 'ZOOM +', () -> pxPerMs = Math.min(1.2, pxPerMs * 1.25)));
    add(new CButton(rx + 232, 298, 108, 40, 'START', () -> seekTo(0)));
    add(new CButton(rx + 348, 298, 108, 40, 'RELOAD AUDIO', () -> loadAudio(true)));
    add(CarpetTheme.makeText(rx, 360, 456,
      'HOW TO\n'
      + '- Tap an empty cell: place a note. Drag down: sustain.\n'
      + '- Tap a note: delete it.\n'
      + '- Mouse wheel / UP / DOWN: scroll. PAGE UP/DOWN: one measure.\n'
      + '- SPACE: play / pause. While playing, keys 1-4 (player)\n'
      + '  and 5-8 (opponent) drop notes in time with the music.\n'
      + '- CTRL+S: save.  CTRL+Z: undo.\n'
      + '- Tap the bar at the bottom to jump anywhere in the song.\n\n'
      + 'Put the audio at <mod>/songs/<song id>/Inst.ogg. The chart format is the V-Slice one, so the base game charts it too.',
      16, CarpetTheme.TEXT_DIM));

    // seek bar
    seekBg = new FlxSprite(24, 692).makeGraphic(1232, 16, 0xFF1C261C);
    seekFill = new FlxSprite(24, 692).makeGraphic(1, 16, CarpetTheme.GREEN);
    seekBg.scrollFactor.set();
    seekFill.scrollFactor.set();
    add(seekBg);
    add(seekFill);

    if (FlxG.sound.music != null) FlxG.sound.music.pause();
    redraw();
  }

  // ---------------------------------------------------------------- files

  function paths():{meta:String, chart:String, audio:String}
  {
    var id:String = StringTools.trim(fSong.text);
    return {
      meta: 'data/songs/$id/$id-metadata.json',
      chart: 'data/songs/$id/$id-chart.json',
      audio: 'songs/$id/Inst.ogg'
    };
  }

  function load():Void
  {
    #if sys
    var p = paths();
    metaRaw = readJson(p.meta);
    chartRaw = readJson(p.chart);
    notes = [];
    var diff:String = StringTools.trim(fDiff.text);
    if (metaRaw != null)
    {
      var tcs:Array<Dynamic> = metaRaw.timeChanges;
      if (tcs != null && tcs.length > 0 && tcs[0].bpm != null) fBpm.text = Std.string(tcs[0].bpm);
      var pd:Dynamic = metaRaw.playData;
      if (pd != null)
      {
        if (pd.characters != null)
        {
          fPlayer.text = pd.characters.player ?? fPlayer.text;
          fOpponent.text = pd.characters.opponent ?? fOpponent.text;
        }
        fStage.text = pd.stage ?? fStage.text;
      }
    }
    if (chartRaw != null)
    {
      var list:Array<Dynamic> = chartRaw.notes != null ? Reflect.field(chartRaw.notes, diff) : null;
      if (list != null)
      {
        for (n in list)
          notes.push({t: n.t, d: n.d, l: n.l != null ? n.l : 0, k: n.k});
      }
      var sp:Dynamic = chartRaw.scrollSpeed != null ? Reflect.field(chartRaw.scrollSpeed, diff) : null;
      if (sp != null) fSpeed.text = Std.string(sp);
    }
    sortNotes();
    loadAudio(false);
    pos = 0;
    toast.show(metaRaw == null && chartRaw == null ? 'New song: nothing on disk yet.' : 'Loaded ${notes.length} notes ($diff).');
    #end
  }

  function save():Void
  {
    #if sys
    var id:String = StringTools.trim(fSong.text);
    var diff:String = StringTools.trim(fDiff.text);
    if (id == '' || diff == '')
    {
      toast.show('Song id and difficulty are needed.', true);
      return;
    }
    var p = paths();
    sortNotes();

    // ---- metadata ----
    var meta:Dynamic = metaRaw ?? readJson(p.meta);
    if (meta == null)
    {
      meta = {
        version: '2.2.4',
        songName: id,
        artist: 'Unknown',
        timeFormat: 'ms',
        divisions: 96,
        looped: false,
        generatedBy: 'Carpet Engine chart editor',
        timeChanges: [{t: 0, bpm: bpm}],
        playData: {
          songVariations: [],
          difficulties: [diff],
          characters: {
            player: fPlayer.text,
            girlfriend: 'carpet-gf',
            opponent: fOpponent.text,
            instrumental: ''
          },
          stage: fStage.text,
          noteStyle: 'funkin',
          ratings: {},
          previewStart: 0,
          previewEnd: 15000
        }
      };
    }
    var tcs:Array<Dynamic> = meta.timeChanges;
    if (tcs == null || tcs.length == 0) meta.timeChanges = [{t: 0, bpm: bpm}];
    else
      tcs[0].bpm = bpm;
    var pd:Dynamic = meta.playData;
    var diffs:Array<String> = cast (pd.difficulties ?? []);
    if (diffs.indexOf(diff) < 0) diffs.push(diff);
    pd.difficulties = diffs;
    if (pd.ratings == null) pd.ratings = {};
    if (Reflect.field(pd.ratings, diff) == null) Reflect.setField(pd.ratings, diff, 1);
    if (pd.characters == null) pd.characters = {};
    pd.characters.player = fPlayer.text;
    pd.characters.opponent = fOpponent.text;
    pd.stage = fStage.text;

    // ---- chart ----
    var chart:Dynamic = chartRaw ?? readJson(p.chart);
    if (chart == null) chart = {version: '2.0.0', scrollSpeed: {}, events: [], notes: {}, generatedBy: 'Carpet Engine chart editor'};
    if (chart.notes == null) chart.notes = {};
    if (chart.scrollSpeed == null) chart.scrollSpeed = {};
    if (chart.events == null) chart.events = [];
    var out:Array<Dynamic> = [];
    for (n in notes)
    {
      var o:Dynamic = {t: Math.round(n.t * 100) / 100, d: n.d};
      if (n.l > 0) o.l = Math.round(n.l * 100) / 100;
      if (n.k != null && n.k != '') o.k = n.k;
      out.push(o);
    }
    Reflect.setField(chart.notes, diff, out);
    var sp:Float = Std.parseFloat(fSpeed.text);
    Reflect.setField(chart.scrollSpeed, diff, Math.isNaN(sp) ? 1.8 : sp);

    writeJson(p.meta, meta);
    writeJson(p.chart, chart);
    metaRaw = meta;
    chartRaw = chart;
    toast.show('Saved ${notes.length} notes to data/songs/$id/ ($diff)');
    #end
  }

  function loadAudio(announce:Bool):Void
  {
    #if sys
    stopAudio();
    var path:String = Path.join([modPath(), paths().audio]);
    if (!FileSystem.exists(path))
    {
      songLength = 0;
      if (announce) toast.show('No audio at songs/${StringTools.trim(fSong.text)}/Inst.ogg in this mod.', true);
      return;
    }
    try
    {
      audioBuffer = lime.media.AudioBuffer.fromFile(path);
      var sound = openfl.media.Sound.fromAudioBuffer(audioBuffer);
      snd = FlxG.sound.load(sound);
      songLength = snd.length;
      applyRate();
      if (announce) toast.show('Audio loaded (${Math.round(songLength / 1000)} s).');
    }
    catch (e:Dynamic)
    {
      audioBuffer = null;
      snd = null;
      toast.show('Could not read the audio: $e', true);
    }
    #end
  }

  function stopAudio():Void
  {
    playing = false;
    if (playBtn != null) playBtn.label = 'PLAY';
    if (snd != null)
    {
      snd.stop();
      snd.destroy();
      snd = null;
    }
  }

  // ---------------------------------------------------------------- auto chart

  function startAuto():Void
  {
    #if sys
    if (audioBuffer == null) loadAudio(true);
    if (audioBuffer == null) return;
    toast.show('Analyzing the audio... the screen may freeze for a few seconds.');
    autoCountdown = 3;
    #else
    toast.show('Auto chart needs a desktop or Android build.', true);
    #end
  }

  function runAuto():Void
  {
    #if sys
    var dec = AutoChart.decodeMono(audioBuffer);
    if (dec == null)
    {
      toast.show('Only 16-bit audio can be analyzed.', true);
      return;
    }
    var typed:Float = Std.parseFloat(fBpm.text);
    var t0:Float = haxe.Timer.stamp();
    var res:AutoChartResult = AutoChart.generate(dec.samples, dec.rate, {
      difficulty: tAutoDiff.value,
      bpm: (Math.isNaN(typed) || typed <= 0) ? 0 : typed,
      sides: tAutoSides.value,
      sustains: tAutoSustain.on,
      seed: Std.int(songLength) + 7
    });
    undoNotes = notes.copy();
    notes = [
      for (n in res.notes)
        {t: (n.t : Float), d: (n.d : Int), l: n.l != null ? (n.l : Float) : 0.0, k: null}
    ];
    sortNotes();
    fBpm.text = Std.string(Math.round(res.bpm * 100) / 100);
    var beat:Float = 60000 / res.bpm;
    fOffset.text = Std.string(Math.round((res.offsetMs % beat) * 10) / 10);
    pos = 0;
    var secs:Float = haxe.Timer.stamp() - t0;
    toast.show('Auto chart: ${notes.length} notes, ${Math.round(res.bpm * 10) / 10} BPM, ${Math.round(secs * 10) / 10}s. UNDO brings the old chart back.');
    #end
  }

  // ---------------------------------------------------------------- editing helpers

  function sortNotes():Void
  {
    notes.sort((a, b) -> a.t < b.t ? -1 : (a.t > b.t ? 1 : (a.d - b.d)));
  }

  function undo():Void
  {
    if (undoNotes == null)
    {
      toast.show('Nothing to undo.', true);
      return;
    }
    var cur:Array<ChartNote> = notes;
    notes = undoNotes;
    undoNotes = cur;
    toast.show('Swapped with the previous chart (press UNDO again to redo).');
  }

  function clearNotes():Void
  {
    if (clearArmed > 0)
    {
      undoNotes = notes.copy();
      notes = [];
      clearArmed = 0;
      clearBtn.label = 'CLEAR NOTES';
      toast.show('Cleared. UNDO restores them.');
    }
    else
    {
      clearArmed = 3;
      clearBtn.label = 'TAP AGAIN TO CONFIRM';
    }
  }

  function snapTime(t:Float):Float
  {
    return Math.round((t - offsetMs) / stepMs) * stepMs + offsetMs;
  }

  function findNote(d:Int, t:Float):Null<ChartNote>
  {
    var tol:Float = Math.max(8, stepMs * 0.45);
    for (n in notes)
      if (n.d == d && Math.abs(n.t - t) <= tol) return n;
    return null;
  }

  function toggleNoteAt(d:Int, t:Float):Void
  {
    var ex:Null<ChartNote> = findNote(d, t);
    if (ex != null) notes.remove(ex);
    else if (t >= 0)
    {
      notes.push({t: t, d: d, l: 0, k: null});
      sortNotes();
    }
  }

  function colToLane(col:Int):Int
    return col < 4 ? col + 4 : col - 4;

  function laneToCol(d:Int):Int
    return d >= 4 ? d - 4 : d + 4;

  function seekBy(ms:Float):Void
  {
    seekTo(pos + ms);
  }

  function seekTo(t:Float):Void
  {
    pos = Math.max(0, songLength > 0 ? Math.min(songLength, t) : t);
    if (playing && snd != null) snd.time = pos;
    lastTickPos = pos;
  }

  function togglePlay():Void
  {
    if (snd == null)
    {
      loadAudio(true);
      if (snd == null) return;
    }
    if (playing)
    {
      pos = snd.time;
      snd.pause();
      playing = false;
      playBtn.label = 'PLAY';
    }
    else
    {
      snd.play(true, pos);
      applyRate();
      playing = true;
      lastTickPos = pos;
      playBtn.label = 'PAUSE';
    }
  }

  function applyRate():Void
  {
    if (snd == null) return;
    snd.pitch = [1.0, 0.75, 0.5][tRate.value];
  }

  // ---------------------------------------------------------------- update / draw

  override function update(elapsed:Float):Void
  {
    super.update(elapsed);

    if (autoCountdown > 0 && --autoCountdown == 0) runAuto();
    if (clearArmed > 0)
    {
      clearArmed -= elapsed;
      if (clearArmed <= 0) clearBtn.label = 'CLEAR NOTES';
    }

    if (playing && snd != null)
    {
      pos = snd.time;
      if (tTicks.on) playTicks();
      lastTickPos = pos;
      if (songLength > 0 && pos >= songLength - 20) togglePlay();
    }

    if (!CTextField.anyFocused) handleKeys();
    handleMouse();

    infoTimer -= elapsed;
    if (infoTimer <= 0)
    {
      infoTimer = 0.1;
      var beatMs:Float = 60000 / bpm;
      var beat:Float = (pos - offsetMs) / beatMs;
      var secs:Float = pos / 1000;
      info.text = 'TIME  ${Math.floor(secs / 60)}:${StringTools.lpad(Std.string(Math.floor(secs % 60)), '0', 2)}.${StringTools.lpad(Std.string(Math.floor((secs % 1) * 1000)), '0', 3)}'
        + '\nBEAT  ${Math.floor(beat)}   MEASURE  ${Math.floor(beat / 4)}'
        + '\nNOTES  ${notes.length}   (player ${[for (n in notes) if (n.d < 4) n].length} / opponent ${[for (n in notes) if (n.d >= 4) n].length})'
        + '\nBPM  $bpm   SNAP  1/${SNAPS[tSnap.value]}'
        + (snd == null ? '\nNO AUDIO LOADED' : '');
    }

    var frac:Float = songLength > 0 ? Math.max(0, Math.min(1, pos / songLength)) : 0;
    seekFill.setGraphicSize(Std.int(Math.max(1, 1232 * frac)), 16);
    seekFill.updateHitbox();

    redraw();
  }

  function playTicks():Void
  {
    for (n in notes)
    {
      if (n.t > pos) break;
      if (n.t > lastTickPos) FlxG.sound.play(Paths.sound(n.d >= 4 ? 'chartingSounds/hitNoteOpponent' : 'chartingSounds/hitNotePlayer'), 0.6);
    }
  }

  function handleKeys():Void
  {
    var ctrl:Bool = FlxG.keys.pressed.CONTROL;
    if (FlxG.keys.justPressed.SPACE) togglePlay();
    if (ctrl && FlxG.keys.justPressed.S) save();
    if (ctrl && FlxG.keys.justPressed.Z) undo();
    if (FlxG.keys.justPressed.HOME) seekTo(0);

    if (!playing)
    {
      if (FlxG.keys.justPressed.UP || FlxG.keys.justPressed.W) seekBy(-stepMs);
      if (FlxG.keys.justPressed.DOWN || FlxG.keys.justPressed.S && !ctrl) seekBy(stepMs);
      if (FlxG.keys.justPressed.PAGEUP) seekBy(-4 * 60000 / bpm);
      if (FlxG.keys.justPressed.PAGEDOWN) seekBy(4 * 60000 / bpm);
      if (FlxG.mouse.wheel != 0 && FlxG.mouse.x >= GRID_X && FlxG.mouse.x <= GRID_X + GRID_W) seekBy(-FlxG.mouse.wheel * stepMs);
    }

    // Number keys: toggle a note at the playhead (or at the live position while playing).
    var keys:Array<flixel.input.keyboard.FlxKey> = [ONE, TWO, THREE, FOUR, FIVE, SIX, SEVEN, EIGHT];
    for (i in 0...8)
    {
      if (FlxG.keys.checkStatus(keys[i], JUST_PRESSED))
      {
        var d:Int = i; // 0-3 player, 4-7 opponent
        var t:Float = snapTime(pos);
        if (playing) // live recording: add only, never delete
        {
          if (findNote(d, t) == null && t >= 0)
          {
            notes.push({t: t, d: d, l: 0, k: null});
            sortNotes();
          }
        }
        else
          toggleNoteAt(d, t);
      }
    }
  }

  function handleMouse():Void
  {
    var mx:Float = FlxG.mouse.x;
    var my:Float = FlxG.mouse.y;

    // seek bar
    if (FlxG.mouse.justPressed && my >= 688 && my <= 712 && mx >= 24 && mx <= 1256 && songLength > 0)
    {
      seekTo((mx - 24) / 1232 * songLength);
      return;
    }

    var inGrid:Bool = mx >= GRID_X && mx < GRID_X + GRID_W && my >= GRID_Y && my < GRID_Y + GRID_H;
    var timeAt:Float = pos + (my - GRID_Y - HIT_Y) / pxPerMs;

    if (FlxG.mouse.justPressed && inGrid && !CTextField.anyFocused)
    {
      var col:Int = Std.int((mx - GRID_X) / LANE_W);
      var d:Int = colToLane(col);
      var t:Float = snapTime(timeAt);
      var ex:Null<ChartNote> = findNote(d, t);
      dragMoved = false;
      if (ex != null)
      {
        pendingDelete = ex;
        dragNote = ex;
      }
      else if (t >= 0)
      {
        var n:ChartNote = {t: t, d: d, l: 0, k: null};
        notes.push(n);
        sortNotes();
        dragNote = n;
        pendingDelete = null;
        FlxG.sound.play(Paths.sound('chartingSounds/noteLay'), 0.5);
      }
    }

    if (FlxG.mouse.pressed && dragNote != null)
    {
      var len:Float = snapTime(timeAt) - dragNote.t;
      if (len >= stepMs * 0.99)
      {
        dragNote.l = len;
        dragMoved = true;
      }
      else if (dragNote.l > 0 && len < stepMs * 0.5)
      {
        dragNote.l = 0;
      }
    }

    if (FlxG.mouse.justReleased)
    {
      if (pendingDelete != null && !dragMoved)
      {
        notes.remove(pendingDelete);
        FlxG.sound.play(Paths.sound('chartingSounds/noteErase'), 0.5);
      }
      dragNote = null;
      pendingDelete = null;
    }
  }

  function yFor(t:Float):Float
  {
    return HIT_Y + (t - pos) * pxPerMs;
  }

  function redraw():Void
  {
    var bd = canvas.pixels;
    bd.lock();
    bd.fillRect(bd.rect, 0xFF0A0F0A);
    for (c in 0...8)
      bd.fillRect(new Rectangle(c * LANE_W, 0, LANE_W, GRID_H), c % 2 == 0 ? 0xFF101810 : 0xFF0C130C);

    // beat / step lines
    var beatMs:Float = 60000 / bpm;
    var tTop:Float = pos - HIT_Y / pxPerMs;
    var tBot:Float = pos + (GRID_H - HIT_Y) / pxPerMs;
    var first:Int = Math.floor((tTop - offsetMs) / stepMs);
    var last:Int = Math.ceil((tBot - offsetMs) / stepMs);
    var perBeat:Float = beatMs / stepMs;
    var showSteps:Bool = stepMs * pxPerMs >= 9;
    if (last - first < 4000)
    {
      for (s in first...last + 1)
      {
        var t:Float = offsetMs + s * stepMs;
        if (t < 0) continue;
        var y:Int = Std.int(yFor(t));
        if (y < 0 || y >= GRID_H) continue;
        var beatIdx:Float = s / perBeat;
        var onBeat:Bool = Math.abs(beatIdx - Math.round(beatIdx)) < 0.001;
        if (onBeat)
        {
          var measure:Bool = Std.int(Math.round(beatIdx)) % 4 == 0;
          bd.fillRect(new Rectangle(0, y, GRID_W, measure ? 2 : 1), measure ? 0xFF4C7A4F : 0xFF2A402B);
        }
        else if (showSteps)
          bd.fillRect(new Rectangle(0, y, GRID_W, 1), 0xFF152015);
      }
    }
    // divider between the two sides
    bd.fillRect(new Rectangle(4 * LANE_W - 1, 0, 3, GRID_H), 0xFF3DDC57);

    // notes
    for (n in notes)
    {
      var y:Float = yFor(n.t);
      var yEnd:Float = n.l > 0 ? yFor(n.t + n.l) : y;
      if (yEnd < -NOTE_H || y > GRID_H + NOTE_H) continue;
      var col:Int = laneToCol(n.d);
      var color:Int = LANE_COLORS[n.d % 4];
      var x:Int = col * LANE_W + 4;
      if (n.l > 0)
      {
        var dim:Int = FlxColor.fromRGB(Std.int(((color >> 16) & 0xFF) * 0.55), Std.int(((color >> 8) & 0xFF) * 0.55), Std.int((color & 0xFF) * 0.55));
        bd.fillRect(new Rectangle(col * LANE_W + LANE_W / 2 - 6, y, 12, Math.max(1, yEnd - y)), dim);
      }
      bd.fillRect(new Rectangle(x, y - NOTE_H / 2, LANE_W - 8, NOTE_H), 0xFFFFFFFF);
      bd.fillRect(new Rectangle(x + 2, y - NOTE_H / 2 + 2, LANE_W - 12, NOTE_H - 4), color);
    }

    // playhead
    bd.fillRect(new Rectangle(0, HIT_Y - 1, GRID_W, 3), 0xFFFFFFFF);

    // snap preview under the cursor
    var mx:Float = FlxG.mouse.x;
    var my:Float = FlxG.mouse.y;
    if (mx >= GRID_X && mx < GRID_X + GRID_W && my >= GRID_Y && my < GRID_Y + GRID_H)
    {
      var col:Int = Std.int((mx - GRID_X) / LANE_W);
      var t:Float = snapTime(pos + (my - GRID_Y - HIT_Y) / pxPerMs);
      var y:Float = yFor(t);
      bd.fillRect(new Rectangle(col * LANE_W + 2, y - NOTE_H / 2, LANE_W - 4, NOTE_H), 0x553DDC57);
    }
    bd.unlock();
    canvas.dirty = true;
  }

  override function goBack():Void
  {
    stopAudio();
    if (FlxG.sound.music != null) FlxG.sound.music.resume();
    super.goBack();
  }

  override function destroy():Void
  {
    stopAudio();
    super.destroy();
  }
}
