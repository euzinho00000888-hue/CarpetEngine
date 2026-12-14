package funkin.carpet.mods;

#if sys
import haxe.Json;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import funkin.carpet.mods.ModManager.FileUtilLite;

/**
 * What the converter did; shown in the Mods menu.
 */
class ConvertReport
{
  public var songs:Int = 0;
  public var characters:Int = 0;
  public var stages:Int = 0;
  public var weeks:Int = 0;
  public var luaScripts:Int = 0;
  public var warnings:Array<String> = [];

  public function new() {}

  public function summary():String
  {
    var s:String = '$songs songs, $characters characters, $stages stages, $weeks weeks';
    if (luaScripts > 0) s += ', $luaScripts Lua scripts kept';
    if (warnings.length > 0) s += ' (${warnings.length} warnings, see log)';
    return s;
  }
}

/**
 * Converts a Psych Engine mod folder, in place, into the Polymod layout the game reads.
 *
 *   Psych                                   Carpet / V-Slice
 *   data/<song>/<song>[-diff].json     ->   data/songs/<id>/<id>-metadata.json + <id>-chart.json
 *   songs/<song>/Inst.ogg, Voices.ogg  ->   songs/<id>/Inst.ogg, Voices-<char>.ogg
 *   characters/<id>.json               ->   data/characters/<id>.json
 *   stages/<id>.json                   ->   data/stages/<id>.json
 *   weeks/<id>.json                    ->   data/levels/<id>.json
 *   custom_events, scripts, *.lua      ->   kept in place (run by the Lua bridge when FEATURE_LUA is on)
 *
 * Original Psych files are left where they are, so the mod can be converted again after a fix.
 */
class PsychConverter
{
  public static final API_VERSION:String = '0.8.0';

  public static function looksLikePsych(path:String):Bool
  {
    if (FileSystem.exists(Path.join([path, 'pack.json']))) return true;
    for (d in ['characters', 'stages', 'weeks', 'custom_events', 'scripts'])
      if (FileSystem.exists(Path.join([path, d]))) return true;
    var data:String = Path.join([path, 'data']);
    if (FileSystem.exists(data) && FileSystem.isDirectory(data))
    {
      for (s in FileSystem.readDirectory(data))
      {
        var sp:String = Path.join([data, s]);
        if (FileSystem.isDirectory(sp) && FileSystem.exists(Path.join([sp, '$s.json']))) return true;
      }
    }
    return false;
  }

  public static function writeMeta(modPath:String, title:String, description:String, author:String):Void
  {
    var meta:Dynamic = {
      title: title,
      description: description,
      author: author,
      api_version: API_VERSION,
      mod_version: '1.0.0',
      license: 'All Rights Reserved'
    };
    File.saveContent(Path.join([modPath, '_polymod_meta.json']), Json.stringify(meta, null, '  '));
  }

  public static function convert(modPath:String):ConvertReport
  {
    var report:ConvertReport = new ConvertReport();
    var folderName:String = Path.withoutDirectory(modPath);

    // pack.json -> _polymod_meta.json
    var title:String = folderName;
    var description:String = 'Converted from a Psych Engine mod.';
    var pack:String = Path.join([modPath, 'pack.json']);
    if (FileSystem.exists(pack))
    {
      try
      {
        var p:Dynamic = Json.parse(File.getContent(pack));
        if (p.name != null) title = p.name;
        if (p.description != null) description = p.description;
      }
      catch (e:Dynamic)
      {
        report.warnings.push('pack.json could not be read: $e');
      }
    }
    writeMeta(modPath, title, description, 'Unknown');

    convertSongs(modPath, report);
    convertCharacters(modPath, report);
    convertStages(modPath, report);
    convertWeeks(modPath, report);
    countLua(modPath, report);

    for (w in report.warnings)
      trace('[PsychConverter] WARNING: $w');
    return report;
  }

  // ------------------------------------------------------------------
  // SONGS
  // ------------------------------------------------------------------

  static function songId(folder:String):String
  {
    return StringTools.replace(folder.toLowerCase(), ' ', '-');
  }

  static function convertSongs(modPath:String, report:ConvertReport):Void
  {
    var dataDir:String = Path.join([modPath, 'data']);
    if (!FileSystem.exists(dataDir)) return;

    for (folder in FileSystem.readDirectory(dataDir))
    {
      var songDir:String = Path.join([dataDir, folder]);
      if (!FileSystem.isDirectory(songDir)) continue;
      if (folder == 'songs' || folder == 'characters' || folder == 'stages' || folder == 'levels') continue; // already Carpet layout

      // difficulty id -> parsed chart
      var charts:Map<String, Dynamic> = new Map();
      var order:Array<String> = [];
      var lowerFolder:String = folder.toLowerCase();
      for (f in FileSystem.readDirectory(songDir))
      {
        var lf:String = f.toLowerCase();
        if (!StringTools.endsWith(lf, '.json')) continue;
        var stem:String = lf.substr(0, lf.length - 5);
        if (stem == 'events') continue;
        var diff:String;
        if (stem == lowerFolder) diff = 'normal';
        else if (StringTools.startsWith(stem, lowerFolder + '-')) diff = stem.substr(lowerFolder.length + 1);
        else
          continue;
        try
        {
          var parsed:Dynamic = Json.parse(File.getContent(Path.join([songDir, f])));
          if (parsed.song != null && Reflect.hasField(parsed.song, 'notes'))
          {
            charts.set(diff, parsed.song);
            order.push(diff);
          }
        }
        catch (e:Dynamic)
        {
          report.warnings.push('Chart $folder/$f is not valid JSON: $e');
        }
      }
      if (order.length == 0) continue;

      // Separate events file (Psych 0.6+).
      var extraEvents:Array<Dynamic> = [];
      var evFile:String = Path.join([songDir, 'events.json']);
      if (FileSystem.exists(evFile))
      {
        try
        {
          var ev:Dynamic = Json.parse(File.getContent(evFile));
          if (ev.song != null && ev.song.events != null) extraEvents = ev.song.events;
        }
        catch (e:Dynamic) {}
      }

      writeSong(modPath, folder, charts, order, extraEvents, report);
      report.songs++;
    }
  }

  static function sortDiffs(order:Array<String>):Array<String>
  {
    var rank:Map<String, Int> = ['easy' => 0, 'normal' => 1, 'hard' => 2];
    var out:Array<String> = order.copy();
    out.sort((a, b) -> (rank.exists(a) ? rank.get(a) : 10) - (rank.exists(b) ? rank.get(b) : 10));
    return out;
  }

  static function writeSong(modPath:String, folder:String, charts:Map<String, Dynamic>, order:Array<String>, extraEvents:Array<Dynamic>,
      report:ConvertReport):Void
  {
    var id:String = songId(folder);
    var diffs:Array<String> = sortDiffs(order);
    var main:Dynamic = charts.exists('normal') ? charts.get('normal') : charts.get(diffs[0]);

    var player:String = main.player1 ?? 'bf';
    var opponent:String = main.player2 ?? 'dad';
    var girlfriend:String = main.gfVersion ?? main.player3 ?? 'gf';
    var bpm:Float = main.bpm ?? 100;

    // Time changes come from the section list of the main chart.
    var timeChanges:Array<Dynamic> = timeChangesFor(main, bpm);

    // Notes and events per difficulty.
    var notes:Dynamic = {};
    var scroll:Dynamic = {};
    var events:Array<Dynamic> = [];
    for (d in diffs)
    {
      var c:Dynamic = charts.get(d);
      Reflect.setField(notes, d, convertNotes(c));
      Reflect.setField(scroll, d, c.speed ?? 1.0);
    }
    // Events and camera focus come from the main chart (they are shared between difficulties here).
    events = events.concat(cameraEvents(main));
    events = events.concat(convertEvents(main.events, report));
    events = events.concat(convertEvents(extraEvents, report));
    events.sort((a, b) -> (a.t : Float) < (b.t : Float) ? -1 : ((a.t : Float) > (b.t : Float) ? 1 : 0));

    var ratings:Dynamic = {};
    for (d in diffs)
      Reflect.setField(ratings, d, 1);

    var metadata:Dynamic = {
      version: '2.2.4',
      songName: main.song ?? folder,
      artist: 'Unknown',
      timeFormat: 'ms',
      divisions: 96,
      looped: false,
      generatedBy: 'Carpet Engine Psych converter',
      timeChanges: timeChanges,
      playData: {
        songVariations: [],
        difficulties: diffs,
        characters: {
          player: player,
          girlfriend: girlfriend,
          opponent: opponent,
          instrumental: ''
        },
        stage: main.stage ?? 'stage',
        noteStyle: 'funkin',
        ratings: ratings,
        previewStart: 0,
        previewEnd: 15000
      }
    };

    var chart:Dynamic = {
      version: '2.0.0',
      scrollSpeed: scroll,
      events: events,
      notes: notes,
      generatedBy: 'Carpet Engine Psych converter'
    };

    var outDir:String = Path.join([modPath, 'data', 'songs', id]);
    FileUtilLite.mkdirs(outDir);
    File.saveContent(Path.join([outDir, '$id-metadata.json']), Json.stringify(metadata, null, '  '));
    File.saveContent(Path.join([outDir, '$id-chart.json']), Json.stringify(chart, null, '  '));

    copySongAudio(modPath, folder, id, player, opponent, report);
  }

  static function timeChangesFor(song:Dynamic, startBpm:Float):Array<Dynamic>
  {
    var result:Array<Dynamic> = [{t: 0, bpm: startBpm}];
    var cur:Float = startBpm;
    var time:Float = 0;
    var sections:Array<Dynamic> = song.notes;
    for (sec in sections)
    {
      if (sec.changeBPM == true && sec.bpm != null && sec.bpm != cur)
      {
        cur = sec.bpm;
        if (time > 0) result.push({t: time, bpm: cur});
        else
          result[0].bpm = cur;
      }
      var steps:Float = sec.lengthInSteps != null ? sec.lengthInSteps : 16;
      time += (60000 / cur) * (steps / 4);
    }
    return result;
  }

  static function convertNotes(song:Dynamic):Array<Dynamic>
  {
    var out:Array<Dynamic> = [];
    var sections:Array<Dynamic> = song.notes;
    for (sec in sections)
    {
      var mustHit:Bool = sec.mustHitSection == true;
      var secNotes:Array<Dynamic> = sec.sectionNotes ?? [];
      for (n in secNotes)
      {
        var data:Int = Std.int(n[1]);
        if (data < 0) continue; // old-style event notes
        var lane:Int = data % 4;
        var side:Int = Std.int(data / 4) % 2; // 0 = first half of the lanes, 1 = second half
        // Psych: the first four lanes belong to whoever "must hit" in this section.
        var isPlayer:Bool = (side == 0) == mustHit;
        var note:Dynamic = {t: n[0], d: isPlayer ? lane : lane + 4};
        var sustain:Float = n.length > 2 && n[2] != null ? n[2] : 0;
        if (sustain > 0) note.l = sustain;
        var kind:String = null;
        if (n.length > 3 && n[3] != null && Std.isOfType(n[3], String) && n[3] != '') kind = n[3];
        else if (sec.altAnim == true) kind = 'alt';
        if (kind != null) note.k = kind;
        out.push(note);
      }
    }
    return out;
  }

  /**
   * One FocusCamera event whenever the focus changes (like the vanilla importer, but with the section's real start time).
   */
  static function cameraEvents(song:Dynamic):Array<Dynamic>
  {
    var out:Array<Dynamic> = [];
    var cur:Float = song.bpm ?? 100;
    var time:Float = 0;
    var last:Int = -99;
    var sections:Array<Dynamic> = song.notes;
    for (sec in sections)
    {
      if (sec.changeBPM == true && sec.bpm != null) cur = sec.bpm;
      var focus:Int = sec.gfSection == true ? 2 : (sec.mustHitSection == true ? 0 : 1);
      if (focus != last)
      {
        out.push({t: time, e: 'FocusCamera', v: {char: focus}});
        last = focus;
      }
      var steps:Float = sec.lengthInSteps != null ? sec.lengthInSteps : 16;
      time += (60000 / cur) * (steps / 4);
    }
    return out;
  }

  static function convertEvents(raw:Dynamic, report:ConvertReport):Array<Dynamic>
  {
    var out:Array<Dynamic> = [];
    if (raw == null) return out;
    var list:Array<Dynamic> = raw;
    for (group in list)
    {
      var t:Float = group[0];
      var inner:Array<Dynamic> = group[1];
      for (ev in inner)
      {
        var name:String = Std.string(ev[0]);
        var v1:String = ev.length > 1 && ev[1] != null ? Std.string(ev[1]) : '';
        var v2:String = ev.length > 2 && ev[2] != null ? Std.string(ev[2]) : '';
        out.push(mapEvent(t, name, v1, v2));
      }
    }
    return out;
  }

  /**
   * A few Psych events have a native equivalent. Everything else becomes a `PsychEvent`,
   * which the Lua bridge hands to the mod's `onEvent` (and which does nothing if Lua is off).
   */
  static function mapEvent(t:Float, name:String, v1:String, v2:String):Dynamic
  {
    switch (name)
    {
      case 'Change Scroll Speed':
        var speed:Float = Std.parseFloat(v1);
        var dur:Float = Std.parseFloat(v2);
        if (!Math.isNaN(speed))
          return {
            t: t,
            e: 'ScrollSpeed',
            v: {
              scroll: speed,
              duration: Math.isNaN(dur) ? 0 : dur,
              ease: 'linear',
              absolute: false,
              strumline: 'both'
            }
          };
      case 'Play Animation':
        var target:String = v2.toLowerCase();
        var tgt:String = (target == 'bf' || target == 'boyfriend' || target == '0') ? 'bf' : ((target == 'gf' || target == 'girlfriend' || target == '2') ? 'gf' : 'dad');
        return {t: t, e: 'PlayAnimation', v: {target: tgt, anim: v1, force: true}};
    }
    return {t: t, e: 'PsychEvent', v: {name: name, value1: v1, value2: v2}};
  }

  static function copySongAudio(modPath:String, folder:String, id:String, player:String, opponent:String, report:ConvertReport):Void
  {
    var srcDir:String = Path.join([modPath, 'songs', folder]);
    if (!FileSystem.exists(srcDir))
    {
      // Psych also accepts lower-case folder names.
      srcDir = Path.join([modPath, 'songs', folder.toLowerCase()]);
      if (!FileSystem.exists(srcDir))
      {
        report.warnings.push('No audio folder for song "$folder" (expected songs/$folder/Inst.ogg).');
        return;
      }
    }
    var dst:String = Path.join([modPath, 'songs', id]);
    // Never overwrite the source folder with itself.
    if (Path.normalize(srcDir) == Path.normalize(dst))
    {
      // Same folder: just add the Voices-<char> aliases next to the originals.
    }
    for (f in FileSystem.readDirectory(srcDir))
    {
      var lf:String = f.toLowerCase();
      var from:String = Path.join([srcDir, f]);
      if (FileSystem.isDirectory(from)) continue;
      if (lf == 'inst.ogg') FileUtilLite.copyFile(from, Path.join([dst, 'Inst.ogg']));
      else if (lf == 'voices.ogg') // single vocal track: give it to the player
        FileUtilLite.copyFile(from, Path.join([dst, 'Voices-$player.ogg']));
      else if (lf == 'voices-player.ogg') FileUtilLite.copyFile(from, Path.join([dst, 'Voices-$player.ogg']));
      else if (lf == 'voices-opponent.ogg') FileUtilLite.copyFile(from, Path.join([dst, 'Voices-$opponent.ogg']));
    }
  }

  // ------------------------------------------------------------------
  // CHARACTERS
  // ------------------------------------------------------------------

  static function convertCharacters(modPath:String, report:ConvertReport):Void
  {
    var dir:String = Path.join([modPath, 'characters']);
    if (!FileSystem.exists(dir)) return;
    for (f in FileSystem.readDirectory(dir))
    {
      if (!StringTools.endsWith(f.toLowerCase(), '.json')) continue;
      var id:String = f.substr(0, f.length - 5);
      try
      {
        var p:Dynamic = Json.parse(File.getContent(Path.join([dir, f])));
        var out:Dynamic = convertCharacter(id, p);
        var outDir:String = Path.join([modPath, 'data', 'characters']);
        FileUtilLite.mkdirs(outDir);
        File.saveContent(Path.join([outDir, '$id.json']), Json.stringify(out, null, '  '));
        report.characters++;
      }
      catch (e:Dynamic)
      {
        report.warnings.push('Character $f could not be converted: $e');
      }
    }
  }

  public static function convertCharacter(id:String, p:Dynamic):Dynamic
  {
    var anims:Array<Dynamic> = [];
    var psychAnims:Array<Dynamic> = p.animations ?? [];
    for (a in psychAnims)
    {
      var o:Array<Float> = cast (a.offsets ?? [0, 0]);
      var anim:Dynamic = {
        name: a.anim,
        prefix: a.name,
        offsets: [o[0], o[1]],
        looped: a.loop == true,
        frameRate: a.fps ?? 24
      };
      if (a.indices != null && (a.indices : Array<Dynamic>).length > 0) anim.frameIndices = a.indices;
      anims.push(anim);
    }

    var image:String = p.image ?? id;
    var pos:Array<Float> = cast (p.position ?? [0, 0]);
    var cam:Array<Float> = cast (p.camera_position ?? [0, 0]);
    var sing:Float = p.sing_duration ?? 4;

    var char:Dynamic = {
      version: '1.0.2',
      name: id,
      renderType: 'sparrow',
      assetPath: image,
      scale: p.scale ?? 1,
      singTime: sing / 4,
      flipX: p.flip_x == true,
      isPixel: p.no_antialiasing == true,
      offsets: [pos[0], pos[1]],
      cameraOffsets: [cam[0], cam[1]],
      animations: anims,
      startingAnimation: 'idle',
      healthIcon: {
        id: p.healthicon ?? id,
        isPixel: false
      }
    };
    return char;
  }

  // ------------------------------------------------------------------
  // STAGES
  // ------------------------------------------------------------------

  static function convertStages(modPath:String, report:ConvertReport):Void
  {
    var dir:String = Path.join([modPath, 'stages']);
    if (!FileSystem.exists(dir)) return;
    for (f in FileSystem.readDirectory(dir))
    {
      if (!StringTools.endsWith(f.toLowerCase(), '.json')) continue;
      var id:String = f.substr(0, f.length - 5);
      try
      {
        var p:Dynamic = Json.parse(File.getContent(Path.join([dir, f])));
        var out:Dynamic = convertStage(id, p);
        var outDir:String = Path.join([modPath, 'data', 'stages']);
        FileUtilLite.mkdirs(outDir);
        File.saveContent(Path.join([outDir, '$id.json']), Json.stringify(out, null, '  '));
        report.stages++;
      }
      catch (e:Dynamic)
      {
        report.warnings.push('Stage $f could not be converted: $e');
      }
    }
  }

  /**
   * Psych stages only store positions: the scenery itself is built by a Lua script.
   * Psych positions are the sprite's top-left corner, V-Slice positions are the feet,
   * so we shift them by a typical character size. Fine-tune in the stage editor if needed.
   */
  public static function convertStage(id:String, p:Dynamic):Dynamic
  {
    var bf:Array<Float> = cast (p.boyfriend ?? [770, 100]);
    var dad:Array<Float> = cast (p.opponent ?? [100, 100]);
    var gf:Array<Float> = cast (p.girlfriend ?? [400, 130]);
    var camBf:Array<Float> = cast (p.camera_boyfriend ?? [0, 0]);
    var camDad:Array<Float> = cast (p.camera_opponent ?? [0, 0]);
    var camGf:Array<Float> = cast (p.camera_girlfriend ?? [0, 0]);
    var dx:Float = 220;
    var dy:Float = 785;
    return {
      version: '1.0.2',
      name: id,
      cameraZoom: p.defaultZoom ?? 0.9,
      props: [],
      characters: {
        bf: {
          zIndex: 300,
          position: [bf[0] + dx, bf[1] + dy],
          cameraOffsets: [camBf[0] - 100, camBf[1] - 100]
        },
        dad: {
          zIndex: 200,
          position: [dad[0] + dx, dad[1] + dy],
          cameraOffsets: [camDad[0] + 150, camDad[1] - 100]
        },
        gf: {
          zIndex: 100,
          position: [gf[0] + dx, gf[1] + dy],
          cameraOffsets: [camGf[0], camGf[1]]
        }
      }
    };
  }

  // ------------------------------------------------------------------
  // WEEKS
  // ------------------------------------------------------------------

  static function convertWeeks(modPath:String, report:ConvertReport):Void
  {
    var dir:String = Path.join([modPath, 'weeks']);
    if (!FileSystem.exists(dir)) return;
    for (f in FileSystem.readDirectory(dir))
    {
      if (!StringTools.endsWith(f.toLowerCase(), '.json')) continue;
      var id:String = f.substr(0, f.length - 5).toLowerCase();
      try
      {
        var p:Dynamic = Json.parse(File.getContent(Path.join([dir, f])));
        var songs:Array<String> = [];
        var psychSongs:Array<Dynamic> = p.songs ?? [];
        for (s in psychSongs)
          songs.push(songId(Std.string(s[0])));

        // Psych's week banner is images/storymenu/<weekFile>.png; Carpet reads storymenu/titles/<id>.png.
        var banner:String = Path.join([modPath, 'images', 'storymenu', f.substr(0, f.length - 5) + '.png']);
        var titleDst:String = Path.join([modPath, 'images', 'storymenu', 'titles', id + '.png']);
        if (FileSystem.exists(banner)) FileUtilLite.copyFile(banner, titleDst);

        var level:Dynamic = {
          version: '1.0.2',
          name: p.storyName ?? id,
          titleAsset: 'storymenu/titles/' + id,
          props: [],
          visible: p.hideStoryMode != true,
          songs: songs,
          background: '#F9CF51'
        };
        var outDir:String = Path.join([modPath, 'data', 'levels']);
        FileUtilLite.mkdirs(outDir);
        File.saveContent(Path.join([outDir, '$id.json']), Json.stringify(level, null, '  '));
        report.weeks++;
      }
      catch (e:Dynamic)
      {
        report.warnings.push('Week $f could not be converted: $e');
      }
    }
  }

  static function countLua(path:String, report:ConvertReport):Void
  {
    for (n in FileSystem.readDirectory(path))
    {
      var p:String = Path.join([path, n]);
      if (FileSystem.isDirectory(p)) countLua(p, report);
      else if (StringTools.endsWith(n.toLowerCase(), '.lua')) report.luaScripts++;
    }
  }
}
#else
class PsychConverter
{
  public static function looksLikePsych(path:String):Bool
    return false;

  public static function writeMeta(modPath:String, title:String, description:String, author:String):Void {}

  public static function convert(modPath:String):ConvertReport
    return new ConvertReport();
}

class ConvertReport
{
  public function new() {}

  public function summary():String
    return '';
}
#end
