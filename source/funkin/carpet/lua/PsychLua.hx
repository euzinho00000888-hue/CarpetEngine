package funkin.carpet.lua;

#if FEATURE_LUA
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import funkin.audio.FunkinSound;
import funkin.play.PlayState;
import funkin.play.character.BaseCharacter;
import funkin.carpet.mods.ModManager;
import hxluajit.Lua;
import hxluajit.LuaL;
import hxluajit.Types;
import sys.FileSystem;
import sys.io.File;
import haxe.io.Path;

/**
 * One loaded .lua file with its own Lua state.
 */
class LuaScript
{
  public var vm:cpp.RawPointer<Lua_State>;
  public var path:String;
  public var closed:Bool = false;

  public function new(path:String)
  {
    this.path = path;
    vm = LuaL.newstate();
    LuaL.openlibs(vm);
  }

  public function load():Bool
  {
    var code:String = File.getContent(path);
    if (LuaL.dostring(vm, code) != 0)
    {
      trace('[Lua] Error in $path: ' + cast(Lua.tostring(vm, -1), String));
      Lua.pop(vm, 1);
      close();
      return false;
    }
    return true;
  }

  public function setGlobal(name:String, value:Dynamic):Void
  {
    PsychLua.pushDyn(vm, value);
    Lua.setglobal(vm, name);
  }

  public function call(fn:String, args:Array<Dynamic>):Dynamic
  {
    if (closed) return null;
    Lua.getglobal(vm, fn);
    if (Lua.type(vm, -1) != Lua.TFUNCTION)
    {
      Lua.pop(vm, 1);
      return null;
    }
    for (a in args)
      PsychLua.pushDyn(vm, a);
    if (Lua.pcall(vm, args.length, 1, 0) != Lua.OK)
    {
      trace('[Lua] Error in $fn ($path): ' + cast(Lua.tostring(vm, -1), String));
      Lua.pop(vm, 1);
      return null;
    }
    var result:Dynamic = PsychLua.toDyn(vm, -1);
    Lua.pop(vm, 1);
    return result;
  }

  public function close():Void
  {
    if (closed) return;
    closed = true;
    Lua.close(vm);
    vm = null;
  }
}

/**
 * Psych Engine Lua bridge (a practical subset of the Psych API).
 *
 * Supported: lifecycle callbacks (onCreate, onCreatePost, onUpdate, onBeatHit, onStepHit, onSongStart,
 * onEndSong, onEvent, goodNoteHit, opponentNoteHit, noteMiss, onTimerCompleted, onTweenCompleted) and the functions
 * registered in `registerApi()`.
 */
class PsychLua
{
  public static final STOP:String = '##PSYCHLUA_FUNCTIONSTOP';
  public static final CONTINUE:String = '##PSYCHLUA_FUNCTIONCONTINUE';

  public static var scripts:Array<LuaScript> = [];
  public static var sprites:Map<String, FlxSprite> = new Map();
  public static var texts:Map<String, FlxText> = new Map();
  static var tweens:Map<String, FlxTween> = new Map();
  static var timers:Map<String, FlxTimer> = new Map();
  static var callbacks:Map<String, {fn:Dynamic, arity:Int}> = new Map();
  static var pendingAdds:Array<{spr:FlxSprite, front:Bool}> = [];
  static var apiReady:Bool = false;

  // ---------------------------------------------------------------- conversion

  public static function toDyn(l:cpp.RawPointer<Lua_State>, i:Int):Dynamic
  {
    if (i < 0) i = Lua.gettop(l) + i + 1;
    var t:Int = Lua.type(l, i);
    if (t == Lua.TNIL || t == Lua.TNONE) return null;
    if (t == Lua.TBOOLEAN) return Lua.toboolean(l, i) == 1;
    if (t == Lua.TNUMBER) return Lua.tonumber(l, i);
    if (t == Lua.TSTRING) return cast(Lua.tostring(l, i), String);
    if (t == Lua.TTABLE)
    {
      // Only array-like tables are converted.
      var n:Int = cast Lua.objlen(l, i);
      var out:Array<Dynamic> = [];
      for (k in 1...n + 1)
      {
        Lua.rawgeti(l, i, k);
        out.push(toDyn(l, -1));
        Lua.pop(l, 1);
      }
      return out;
    }
    return null;
  }

  public static function pushDyn(l:cpp.RawPointer<Lua_State>, v:Dynamic):Void
  {
    if (v == null)
    {
      Lua.pushnil(l);
      return;
    }
    if (Std.isOfType(v, Bool)) Lua.pushboolean(l, (v : Bool) ? 1 : 0);
    else if (Std.isOfType(v, Int) || Std.isOfType(v, Float)) Lua.pushnumber(l, (v : Float));
    else if (Std.isOfType(v, String)) Lua.pushstring(l, (v : String));
    else if (Std.isOfType(v, Array))
    {
      var arr:Array<Dynamic> = v;
      Lua.createtable(l, arr.length, 0);
      for (k in 0...arr.length)
      {
        pushDyn(l, arr[k]);
        Lua.rawseti(l, -2, k + 1);
      }
    }
    else
      Lua.pushnil(l);
  }

  /**
   * Every Lua-callable function goes through this single static C function.
   * The function name travels as the closure's first upvalue.
   */
  static function dispatch(l:cpp.RawPointer<Lua_State>):Int
  {
    var name:String = cast(Lua.tostring(l, Lua.upvalueindex(1)), String);
    var n:Int = Lua.gettop(l);
    var args:Array<Dynamic> = [for (i in 1...n + 1) toDyn(l, i)];

    var entry = callbacks.get(name);
    var result:Dynamic = null;
    if (entry != null)
    {
      while (args.length < entry.arity)
        args.push(null);
      try
      {
        result = Reflect.callMethod(null, entry.fn, args);
      }
      catch (e:Dynamic)
      {
        trace('[Lua] $name failed: $e');
      }
    }
    pushDyn(l, result);
    return 1;
  }

  static function reg(name:String, arity:Int, fn:Dynamic):Void
  {
    callbacks.set(name, {fn: fn, arity: arity});
  }

  static function bindApi(s:LuaScript):Void
  {
    for (name in callbacks.keys())
    {
      Lua.pushstring(s.vm, name);
      Lua.pushcclosure(s.vm, cpp.Function.fromStaticFunction(dispatch), 1);
      Lua.setglobal(s.vm, name);
    }
  }

  // ---------------------------------------------------------------- lifecycle

  public static function clear():Void
  {
    for (s in scripts)
      s.close();
    scripts = [];
    for (t in tweens)
      t.cancel();
    tweens.clear();
    for (t in timers)
      t.cancel();
    timers.clear();
    sprites.clear();
    texts.clear();
    pendingAdds = [];
  }

  public static function loadScript(path:String):Null<LuaScript>
  {
    if (!apiReady) registerApi();
    var s:LuaScript = new LuaScript(path);
    bindApi(s);
    s.setGlobal('Function_Stop', STOP);
    s.setGlobal('Function_Continue', CONTINUE);
    s.setGlobal('Function_StopLua', '##PSYCHLUA_FUNCTIONSTOPLUA');
    s.setGlobal('luaDebugMode', false);
    s.setGlobal('screenWidth', FlxG.width);
    s.setGlobal('screenHeight', FlxG.height);
    s.setGlobal('scriptName', path);
    s.setGlobal('version', '0.7.3');
    var ps:PlayState = PlayState.instance;
    if (ps != null)
    {
      s.setGlobal('songName', ps.currentSong?.songName ?? '');
      s.setGlobal('difficultyName', ps.currentDifficulty);
      s.setGlobal('isStoryMode', funkin.play.PlayStatePlaylist.isStoryMode);
    }
    if (!s.load()) return null;
    scripts.push(s);
    return s;
  }

  /**
   * Finds and loads every Lua script that applies to the current song and stage.
   */
  public static function loadForSong(songId:String, stageId:String):Void
  {
    clear();
    for (mod in ModManager.listMods())
    {
      if (!mod.enabled) continue;
      loadDir(Path.join([mod.path, 'scripts']));
      loadDir(Path.join([mod.path, 'custom_events']));
      loadDir(Path.join([mod.path, 'custom_notetypes']));
      var stageLua:String = Path.join([mod.path, 'stages', '$stageId.lua']);
      if (FileSystem.exists(stageLua)) loadScript(stageLua);

      var data:String = Path.join([mod.path, 'data']);
      if (!FileSystem.exists(data)) continue;
      for (folder in FileSystem.readDirectory(data))
      {
        if (StringTools.replace(folder.toLowerCase(), ' ', '-') == songId) loadDir(Path.join([data, folder]));
      }
    }
    trace('[Lua] ${scripts.length} script(s) loaded for $songId');
  }

  static function loadDir(dir:String):Void
  {
    if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) return;
    for (f in FileSystem.readDirectory(dir))
      if (StringTools.endsWith(f.toLowerCase(), '.lua')) loadScript(Path.join([dir, f]));
  }

  /**
   * Calls `fn` in every script. Returns true if any script returned Function_Stop.
   */
  public static function callAll(fn:String, args:Array<Dynamic>):Bool
  {
    var stopped:Bool = false;
    for (s in scripts.copy())
    {
      var r:Dynamic = s.call(fn, args);
      if (r == STOP) stopped = true;
    }
    return stopped;
  }

  public static function flushPending():Void
  {
    var stage = PlayState.instance?.currentStage;
    if (stage == null) return;
    for (p in pendingAdds)
    {
      if (p.front) stage.add(p.spr);
      else
        stage.insert(0, p.spr);
    }
    pendingAdds = [];
  }

  public static function triggerEvent(name:String, v1:String, v2:String):Void
  {
    callAll('onEvent', [name, v1, v2]);
  }

  // ---------------------------------------------------------------- properties

  static function rootObject(name:String):Dynamic
  {
    var ps:PlayState = PlayState.instance;
    if (sprites.exists(name)) return sprites.get(name);
    if (texts.exists(name)) return texts.get(name);
    if (ps == null) return null;
    switch (name)
    {
      case 'camGame':
        return ps.camGame;
      case 'camHUD':
        return ps.camHUD;
      case 'boyfriend' | 'bf':
        return ps.currentStage?.getBoyfriend();
      case 'dad':
        return ps.currentStage?.getDad();
      case 'gf' | 'girlfriend':
        return ps.currentStage?.getGirlfriend();
      case 'game':
        return ps;
    }
    return null;
  }

  static function alias(field:String):String
  {
    return field;
  }

  /** Walks "a.b.c" and returns the object that owns the last field. */
  static function walk(path:String):{obj:Dynamic, field:String}
  {
    var parts:Array<String> = path.split('.');
    var obj:Dynamic = rootObject(parts[0]);
    var start:Int = 1;
    if (obj == null)
    {
      obj = PlayState.instance;
      start = 0;
    }
    for (i in start...parts.length - 1)
    {
      if (obj == null) break;
      obj = Reflect.getProperty(obj, alias(parts[i]));
    }
    if (start >= parts.length) return {obj: obj, field: null};
    return {obj: obj, field: alias(parts[parts.length - 1])};
  }

  static function getProp(path:String):Dynamic
  {
    var w = walk(path);
    if (w.obj == null) return null;
    if (w.field == null) return null;
    return Reflect.getProperty(w.obj, w.field);
  }

  static function setProp(path:String, value:Dynamic):Void
  {
    var w = walk(path);
    if (w.obj == null || w.field == null) return;
    Reflect.setProperty(w.obj, w.field, value);
  }

  static function parseColor(hex:String):Int
  {
    var h:String = StringTools.replace(StringTools.replace(hex, '0x', ''), '#', '');
    if (h.length == 6) h = 'FF' + h;
    return Std.parseInt('0x' + h);
  }

  static function easeOf(name:String):Float->Float
  {
    var f:Dynamic = Reflect.field(FlxEase, name == null ? 'linear' : name);
    return f != null ? f : FlxEase.linear;
  }

  static function camOf(name:String):flixel.FlxCamera
  {
    var ps:PlayState = PlayState.instance;
    return name == 'camHUD' || name == 'hud' ? ps.camHUD : ps.camGame;
  }

  static function tween(tag:String, objName:String, field:String, value:Float, duration:Float, ease:String):Void
  {
    var target:Dynamic = rootObject(objName);
    if (target == null) return;
    cancelTween(tag);
    var props:Dynamic = {};
    Reflect.setField(props, field, value);
    tweens.set(tag, FlxTween.tween(target, props, duration, {
      ease: easeOf(ease),
      onComplete: function(_)
      {
        tweens.remove(tag);
        callAll('onTweenCompleted', [tag]);
      }
    }));
  }

  static function cancelTween(tag:String):Void
  {
    var t:FlxTween = tweens.get(tag);
    if (t != null) t.cancel();
    tweens.remove(tag);
  }

  // ---------------------------------------------------------------- the Lua API

  static function registerApi():Void
  {
    apiReady = true;

    reg('debugPrint', 1, function(t:Dynamic) trace('[Lua] ' + Std.string(t)));
    reg('getProperty', 1, function(p:String) return getProp(p));
    reg('setProperty', 2, function(p:String, v:Dynamic) setProp(p, v));
    reg('getRandomInt', 2, function(a:Dynamic, b:Dynamic) return FlxG.random.int(Std.int(a ?? 0), Std.int(b ?? 1)));
    reg('getRandomFloat', 2, function(a:Dynamic, b:Dynamic) return FlxG.random.float(a ?? 0, b ?? 1));
    reg('getSongPosition', 0, function() return funkin.Conductor.instance.songPosition);
    reg('getHealth', 0, function() return PlayState.instance.health);
    reg('setHealth', 1, function(v:Float) PlayState.instance.health = v);
    reg('addHealth', 1, function(v:Float) PlayState.instance.health += v);
    reg('addScore', 1, function(v:Dynamic) PlayState.instance.songScore += (v ?? 0));
    reg('getColorFromHex', 1, function(h:String) return parseColor(h));
    reg('stringStartsWith', 2, function(s:String, p:String) return StringTools.startsWith(s, p));
    reg('stringEndsWith', 2, function(s:String, p:String) return StringTools.endsWith(s, p));
    reg('stringSplit', 2, function(s:String, d:String) return s.split(d));
    reg('triggerEvent', 3, function(n:String, a:Dynamic, b:Dynamic) triggerEvent(n, Std.string(a ?? ''), Std.string(b ?? '')));
    reg('precacheImage', 1, function(_:String) {});
    reg('precacheSound', 1, function(_:String) {});
    reg('close', 0, function() {});

    // ---- sprites
    reg('makeLuaSprite', 4, function(tag:String, image:String, x:Dynamic, y:Dynamic)
    {
      var s:FlxSprite = new FlxSprite(x ?? 0, y ?? 0);
      if (image != null && image != '') s.loadGraphic(Paths.image(image));
      s.scrollFactor.set(1, 1);
      sprites.set(tag, s);
    });
    reg('makeAnimatedLuaSprite', 4, function(tag:String, image:String, x:Dynamic, y:Dynamic)
    {
      var s:FlxSprite = new FlxSprite(x ?? 0, y ?? 0);
      s.frames = Paths.getSparrowAtlas(image);
      sprites.set(tag, s);
    });
    reg('addAnimationByPrefix', 5, function(tag:String, name:String, prefix:String, fps:Dynamic, loop:Dynamic)
    {
      var s = sprites.get(tag);
      if (s != null) s.animation.addByPrefix(name, prefix, Std.int(fps ?? 24), loop ?? true);
    });
    reg('objectPlayAnimation', 3, function(tag:String, name:String, force:Dynamic)
    {
      var s = sprites.get(tag);
      if (s != null) s.animation.play(name, force ?? false);
    });
    reg('addLuaSprite', 2, function(tag:String, front:Dynamic)
    {
      var s = sprites.get(tag);
      if (s == null) return;
      var stage = PlayState.instance?.currentStage;
      if (stage == null) pendingAdds.push({spr: s, front: front == true});
      else if (front == true) stage.add(s);
      else
        stage.insert(0, s);
    });
    reg('removeLuaSprite', 2, function(tag:String, destroy:Dynamic)
    {
      var s = sprites.get(tag);
      if (s == null) return;
      PlayState.instance?.currentStage?.remove(s);
      s.kill();
      sprites.remove(tag);
    });
    reg('setObjectCamera', 2, function(tag:String, cam:String)
    {
      var o:Dynamic = rootObject(tag);
      if (o != null) o.cameras = [camOf(cam)];
    });
    reg('scaleObject', 3, function(tag:String, x:Dynamic, y:Dynamic)
    {
      var s = sprites.get(tag);
      if (s == null) return;
      s.scale.set(x ?? 1, y ?? 1);
      s.updateHitbox();
    });
    reg('setScrollFactor', 3, function(tag:String, x:Dynamic, y:Dynamic)
    {
      var o:Dynamic = rootObject(tag);
      if (o != null) o.scrollFactor.set(x ?? 1, y ?? 1);
    });
    reg('screenCenter', 2, function(tag:String, axis:String)
    {
      var o:FlxSprite = cast rootObject(tag);
      if (o == null) return;
      switch (axis)
      {
        case 'x': o.screenCenter(X);
        case 'y': o.screenCenter(Y);
        default: o.screenCenter();
      }
    });
    reg('setGraphicSize', 3, function(tag:String, w:Dynamic, h:Dynamic)
    {
      var s = sprites.get(tag);
      if (s == null) return;
      s.setGraphicSize(Std.int(w ?? 0), Std.int(h ?? 0));
      s.updateHitbox();
    });
    reg('updateHitbox', 1, function(tag:String)
    {
      var s = sprites.get(tag);
      if (s != null) s.updateHitbox();
    });

    // ---- text
    reg('makeLuaText', 5, function(tag:String, text:String, width:Dynamic, x:Dynamic, y:Dynamic)
    {
      var t:FlxText = new FlxText(x ?? 0, y ?? 0, width ?? 0, text ?? '', 16);
      t.setFormat(Paths.font('vcr.ttf'), 16, FlxColor.WHITE, CENTER);
      texts.set(tag, t);
    });
    reg('addLuaText', 1, function(tag:String)
    {
      var t = texts.get(tag);
      var ps = PlayState.instance;
      if (t != null && ps != null)
      {
        t.cameras = [ps.camHUD];
        ps.add(t);
      }
    });
    reg('setTextString', 2, function(tag:String, text:String)
    {
      var t = texts.get(tag);
      if (t != null) t.text = text;
    });
    reg('setTextSize', 2, function(tag:String, size:Dynamic)
    {
      var t = texts.get(tag);
      if (t != null) t.size = Std.int(size ?? 16);
    });
    reg('setTextColor', 2, function(tag:String, color:String)
    {
      var t = texts.get(tag);
      if (t != null) t.color = parseColor(color);
    });

    // ---- tweens / timers
    reg('doTweenX', 5, function(tag:String, o:String, v:Float, d:Float, e:String) tween(tag, o, 'x', v, d, e));
    reg('doTweenY', 5, function(tag:String, o:String, v:Float, d:Float, e:String) tween(tag, o, 'y', v, d, e));
    reg('doTweenAlpha', 5, function(tag:String, o:String, v:Float, d:Float, e:String) tween(tag, o, 'alpha', v, d, e));
    reg('doTweenAngle', 5, function(tag:String, o:String, v:Float, d:Float, e:String) tween(tag, o, 'angle', v, d, e));
    reg('doTweenZoom', 5, function(tag:String, o:String, v:Float, d:Float, e:String) tween(tag, o, 'zoom', v, d, e));
    reg('cancelTween', 1, function(tag:String) cancelTween(tag));
    reg('runTimer', 3, function(tag:String, time:Dynamic, loops:Dynamic)
    {
      var old = timers.get(tag);
      if (old != null) old.cancel();
      var total:Int = Std.int(loops ?? 1);
      timers.set(tag, new FlxTimer().start(time ?? 1, function(t:FlxTimer)
      {
        callAll('onTimerCompleted', [tag, t.loops, t.loopsLeft]);
        if (t.finished) timers.remove(tag);
      }, total));
    });
    reg('cancelTimer', 1, function(tag:String)
    {
      var t = timers.get(tag);
      if (t != null) t.cancel();
      timers.remove(tag);
    });

    // ---- sound, characters, cameras
    reg('playSound', 3, function(name:String, vol:Dynamic, tag:Dynamic) FunkinSound.playOnce(Paths.sound(name), vol ?? 1.0));
    reg('characterPlayAnim', 3, function(who:String, anim:String, forced:Dynamic)
    {
      var c:BaseCharacter = cast rootObject(who);
      if (c != null) c.playAnimation(anim, forced == true, forced == true);
    });
    reg('cameraShake', 3, function(cam:String, intensity:Dynamic, duration:Dynamic) camOf(cam).shake(intensity ?? 0.01, duration ?? 0.5));
    reg('cameraFlash', 3, function(cam:String, color:String, duration:Dynamic) camOf(cam).flash(parseColor(color ?? 'FFFFFF'), duration ?? 0.5));
    reg('cameraFade', 3, function(cam:String, color:String, duration:Dynamic) camOf(cam).fade(parseColor(color ?? '000000'), duration ?? 0.5));
    reg('endSong', 0, function() PlayState.instance.endSong(true));
  }
}
#else
/**
 * Lua support is not compiled in (build with `-DFEATURE_LUA`, see docs/LUA.md).
 * Psych events still load; they just do nothing.
 */
class PsychLua
{
  static var warned:Bool = false;

  public static function triggerEvent(name:String, v1:String, v2:String):Void
  {
    if (!warned)
    {
      warned = true;
      trace('[Carpet] Psych event "$name" ignored: this build has no Lua support (FEATURE_LUA is off).');
    }
  }
}
#end
