package funkin.carpet.editors;

import flixel.FlxSprite;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import funkin.carpet.mods.ModManager;
import funkin.carpet.mods.PsychConverter;
import funkin.carpet.ui.CarpetUI;
import funkin.ui.MusicBeatState;
#if sys
import haxe.Json;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import funkin.carpet.mods.ModManager.FileUtilLite;
#end

/**
 * A button that flips between ON and OFF (or cycles through several values).
 */
class CToggle extends CButton
{
  public var value(default, set):Int = 0;
  public var options:Array<String>;
  public var caption:String;
  public var onToggle:Int->Void;

  public function new(x:Float, y:Float, w:Int, caption:String, options:Array<String>, initial:Int = 0, ?onToggle:Int->Void)
  {
    super(x, y, w, 34, '', null);
    this.options = options;
    this.caption = caption;
    this.onToggle = onToggle;
    this.onClick = function()
    {
      value = (value + 1) % this.options.length;
      if (this.onToggle != null) this.onToggle(value);
    };
    value = initial;
  }

  function set_value(v:Int):Int
  {
    value = v;
    label = '$caption: ${options[v]}';
    return v;
  }

  /** Convenience for plain on/off toggles. */
  public static function onOff(x:Float, y:Float, w:Int, caption:String, initial:Bool, ?cb:Bool->Void):CToggle
  {
    return new CToggle(x, y, w, caption, ['OFF', 'ON'], initial ? 1 : 0, cb == null ? null : (v) -> cb(v == 1));
  }

  public var on(get, set):Bool;

  function get_on():Bool
    return value == 1;

  function set_on(b:Bool):Bool
  {
    value = b ? 1 : 0;
    return b;
  }
}

/**
 * Multi-line code/text editor with line numbers, cursor, scrolling and an error marker.
 * Typing uses the window's text-input event (so phones get their on-screen keyboard).
 */
class CTextArea extends FlxSpriteGroup
{
  public var lines:Array<String> = [''];
  public var cursorLine:Int = 0;
  public var cursorCol:Int = 0;
  public var errorLine:Int = -1;
  public var onChange:Void->Void;
  public var focused(default, null):Bool = false;

  var bg:FlxSprite;
  var gutter:FlxSprite;
  var errorBar:FlxSprite;
  var caret:FlxSprite;
  var rows:Array<FlxText> = [];
  var nums:Array<FlxText> = [];
  var boxW:Int;
  var boxH:Int;
  var charW:Float;
  var rowH:Int;
  var visibleRows:Int;
  var topLine:Int = 0;
  var blink:Float = 0;
  var holdKey:String = '';
  var holdTime:Float = 0;
  static inline var GUTTER:Int = 56;

  public function new(x:Float, y:Float, w:Int, h:Int, fontSize:Int = 18)
  {
    super(x, y);
    boxW = w;
    boxH = h;
    rowH = fontSize + 6;
    charW = fontSize * 0.6; // VCR OSD Mono is a 0.6em monospace
    visibleRows = Std.int(h / rowH);

    bg = new FlxSprite().makeGraphic(w, h, FlxColor.WHITE);
    bg.color = 0xFF0B0F0B;
    add(bg);
    gutter = new FlxSprite().makeGraphic(GUTTER, h, FlxColor.WHITE);
    gutter.color = 0xFF161C16;
    add(gutter);
    errorBar = new FlxSprite().makeGraphic(w - GUTTER, rowH, FlxColor.WHITE);
    errorBar.color = 0xFF5A1717;
    errorBar.visible = false;
    add(errorBar);
    caret = new FlxSprite().makeGraphic(2, rowH - 4, FlxColor.WHITE);
    caret.color = CarpetTheme.GREEN;
    add(caret);
    for (i in 0...visibleRows)
    {
      var n:FlxText = CarpetTheme.makeText(4, i * rowH + 2, GUTTER - 10, '', fontSize - 2, CarpetTheme.TEXT_DIM);
      n.alignment = RIGHT;
      nums.push(n);
      add(n);
      var t:FlxText = CarpetTheme.makeText(GUTTER + 6, i * rowH + 2, w - GUTTER - 12, '', fontSize);
      t.wordWrap = false;
      rows.push(t);
      add(t);
    }
    scrollFactor.set();
    FlxG.stage.window.onTextInput.add(onTextInput);
    refresh();
  }

  public var text(get, set):String;

  function get_text():String
    return lines.join('\n');

  function set_text(v:String):String
  {
    lines = StringTools.replace(v ?? '', '\r', '').split('\n');
    if (lines.length == 0) lines = [''];
    cursorLine = 0;
    cursorCol = 0;
    topLine = 0;
    errorLine = -1;
    refresh();
    return v;
  }

  public function focus():Void
  {
    focused = true;
    FlxG.stage.window.textInputEnabled = true;
  }

  public function unfocus():Void
  {
    focused = false;
    FlxG.stage.window.textInputEnabled = false;
  }

  function changed():Void
  {
    errorLine = -1;
    if (onChange != null) onChange();
    refresh();
  }

  function onTextInput(s:String):Void
  {
    if (!focused || CTextField.anyFocused) return;
    for (i in 0...s.length)
    {
      var code:Int = s.charCodeAt(i);
      if (code < 32 && code != 9) continue;
      insertText(code == 9 ? '  ' : s.charAt(i));
    }
  }

  function insertText(s:String):Void
  {
    var l:String = lines[cursorLine];
    lines[cursorLine] = l.substr(0, cursorCol) + s + l.substr(cursorCol);
    cursorCol += s.length;
    changed();
  }

  function newline():Void
  {
    var l:String = lines[cursorLine];
    var head:String = l.substr(0, cursorCol);
    var tail:String = l.substr(cursorCol);
    // Keep the indentation of the line we are leaving.
    var indent:String = '';
    for (i in 0...head.length)
    {
      if (head.charAt(i) == ' ') indent += ' ';
      else
        break;
    }
    if (StringTools.endsWith(StringTools.rtrim(head), '{')) indent += '  ';
    lines[cursorLine] = head;
    lines.insert(cursorLine + 1, indent + tail);
    cursorLine++;
    cursorCol = indent.length;
    changed();
  }

  function backspace():Void
  {
    if (cursorCol > 0)
    {
      var l:String = lines[cursorLine];
      lines[cursorLine] = l.substr(0, cursorCol - 1) + l.substr(cursorCol);
      cursorCol--;
    }
    else if (cursorLine > 0)
    {
      var prev:String = lines[cursorLine - 1];
      lines[cursorLine - 1] = prev + lines[cursorLine];
      lines.splice(cursorLine, 1);
      cursorLine--;
      cursorCol = prev.length;
    }
    else
      return;
    changed();
  }

  function deleteForward():Void
  {
    var l:String = lines[cursorLine];
    if (cursorCol < l.length) lines[cursorLine] = l.substr(0, cursorCol) + l.substr(cursorCol + 1);
    else if (cursorLine < lines.length - 1)
    {
      lines[cursorLine] = l + lines[cursorLine + 1];
      lines.splice(cursorLine + 1, 1);
    }
    else
      return;
    changed();
  }

  function clampCursor():Void
  {
    cursorLine = Std.int(Math.max(0, Math.min(lines.length - 1, cursorLine)));
    cursorCol = Std.int(Math.max(0, Math.min(lines[cursorLine].length, cursorCol)));
    if (cursorLine < topLine) topLine = cursorLine;
    if (cursorLine >= topLine + visibleRows) topLine = cursorLine - visibleRows + 1;
    topLine = Std.int(Math.max(0, Math.min(Math.max(0, lines.length - visibleRows), topLine)));
  }

  public function goToLine(n:Int):Void
  {
    cursorLine = n;
    cursorCol = 0;
    clampCursor();
    refresh();
  }

  public function refresh():Void
  {
    clampCursor();
    for (i in 0...visibleRows)
    {
      var idx:Int = topLine + i;
      var has:Bool = idx < lines.length;
      nums[i].text = has ? Std.string(idx + 1) : '';
      nums[i].color = idx == errorLine ? CarpetTheme.DANGER : CarpetTheme.TEXT_DIM;
      rows[i].text = has ? lines[idx] : '';
    }
    var er:Int = errorLine - topLine;
    errorBar.visible = errorLine >= 0 && er >= 0 && er < visibleRows;
    errorBar.setPosition(x + GUTTER, y + er * rowH);
    caret.setPosition(x + GUTTER + 6 + cursorCol * charW, y + (cursorLine - topLine) * rowH + 2);
  }

  /** Runs a key action now and again while it is held. */
  function pressed(name:String, down:Bool, justDown:Bool, elapsed:Float):Bool
  {
    if (!down)
    {
      if (holdKey == name) holdKey = '';
      return false;
    }
    if (justDown)
    {
      holdKey = name;
      holdTime = 0;
      return true;
    }
    if (holdKey == name)
    {
      holdTime += elapsed;
      if (holdTime > 0.4)
      {
        holdTime = 0.35;
        return true;
      }
    }
    return false;
  }

  override function update(elapsed:Float):Void
  {
    super.update(elapsed);
    var cam = cameras != null && cameras.length > 0 ? cameras[0] : null;
    var over:Bool = FlxG.mouse.overlaps(bg, cam);

    if (FlxG.mouse.justPressed)
    {
      if (over)
      {
        focus();
        var row:Int = Std.int((FlxG.mouse.screenY - bg.y) / rowH);
        cursorLine = topLine + row;
        clampCursor();
        cursorCol = Std.int(Math.max(0, Math.round((FlxG.mouse.screenX - bg.x - GUTTER - 6) / charW)));
        clampCursor();
        refresh();
      }
      else
        unfocus();
    }
    if (over && FlxG.mouse.wheel != 0)
    {
      topLine -= FlxG.mouse.wheel * 3;
      topLine = Std.int(Math.max(0, Math.min(Math.max(0, lines.length - visibleRows), topLine)));
      refresh();
    }
    if (!focused || CTextField.anyFocused) return;

    blink += elapsed;
    caret.visible = (blink % 1) < 0.6;
    var k = FlxG.keys;
    var moved:Bool = false;
    if (k.justPressed.ENTER) newline();
    if (pressed('bs', k.pressed.BACKSPACE, k.justPressed.BACKSPACE, elapsed)) backspace();
    if (pressed('del', k.pressed.DELETE, k.justPressed.DELETE, elapsed)) deleteForward();
    if (pressed('left', k.pressed.LEFT, k.justPressed.LEFT, elapsed))
    {
      if (cursorCol > 0) cursorCol--;
      else if (cursorLine > 0)
      {
        cursorLine--;
        cursorCol = lines[cursorLine].length;
      }
      moved = true;
    }
    if (pressed('right', k.pressed.RIGHT, k.justPressed.RIGHT, elapsed))
    {
      if (cursorCol < lines[cursorLine].length) cursorCol++;
      else if (cursorLine < lines.length - 1)
      {
        cursorLine++;
        cursorCol = 0;
      }
      moved = true;
    }
    if (pressed('up', k.pressed.UP, k.justPressed.UP, elapsed))
    {
      cursorLine--;
      moved = true;
    }
    if (pressed('down', k.pressed.DOWN, k.justPressed.DOWN, elapsed))
    {
      cursorLine++;
      moved = true;
    }
    if (k.justPressed.HOME)
    {
      cursorCol = 0;
      moved = true;
    }
    if (k.justPressed.END)
    {
      cursorCol = lines[cursorLine].length;
      moved = true;
    }
    if (k.justPressed.PAGEUP)
    {
      cursorLine -= visibleRows;
      moved = true;
    }
    if (k.justPressed.PAGEDOWN)
    {
      cursorLine += visibleRows;
      moved = true;
    }
    if (moved)
    {
      clampCursor();
      refresh();
    }
  }

  override function destroy():Void
  {
    FlxG.stage.window.onTextInput.remove(onTextInput);
    super.destroy();
  }
}

typedef AnimEntry =
{
  var name:String;
  var prefix:String;
  var fps:Int;
  var loop:Bool;
  var ox:Float;
  var oy:Float;
  var ?indices:Array<Int>;
}

/**
 * Sprite that plays animations from a Sparrow sheet. It reads the PNG/XML straight from the mod folder
 * (so brand-new, not-yet-loaded mods work) and falls back to the game's asset system.
 */
class AnimPreview extends FlxSprite
{
  public var loaded(default, null):Bool = false;

  public function new(x:Float, y:Float)
  {
    super(x, y);
    makeGraphic(8, 8, 0x00000000);
  }

  public function loadSheet(modPath:String, assetPath:String):Bool
  {
    loaded = false;
    if (assetPath == null || assetPath == '') return false;
    #if sys
    var png:String = Path.join([modPath, 'images', assetPath + '.png']);
    var xml:String = Path.join([modPath, 'images', assetPath + '.xml']);
    if (FileSystem.exists(png) && FileSystem.exists(xml))
    {
      try
      {
        var bmp = openfl.display.BitmapData.fromFile(png);
        var graphic = flixel.graphics.FlxGraphic.fromBitmapData(bmp, false, 'carpet_preview_' + png + '_' + FileSystem.stat(png).mtime.getTime());
        frames = FlxAtlasFrames.fromSparrow(graphic, File.getContent(xml));
        loaded = frames != null;
        return loaded;
      }
      catch (e:Dynamic) {}
    }
    #end
    try
    {
      var f = Paths.getSparrowAtlas(assetPath);
      if (f != null)
      {
        frames = f;
        loaded = true;
      }
    }
    catch (e:Dynamic) {}
    return loaded;
  }

  public function playEntry(e:AnimEntry):Void
  {
    if (!loaded || e == null || e.prefix == '') return;
    if (e.indices != null && e.indices.length > 0) animation.addByIndices(e.name, e.prefix, e.indices, '', e.fps, e.loop);
    else
      animation.addByPrefix(e.name, e.prefix, e.fps, e.loop);
    animation.play(e.name, true);
    updateHitbox();
    offset.set(e.ox, e.oy);
  }
}

/**
 * Editable list of animations: name, XML prefix, fps, loop and offsets.
 * Shared by the character and player editors.
 */
class AnimPanel extends FlxSpriteGroup
{
  public var entries:Array<AnimEntry> = [];
  public var onPlay:AnimEntry->Void;
  public var onChange:Void->Void;

  var list:CList;
  var fName:CTextField;
  var fPrefix:CTextField;
  var fFps:CTextField;
  var fOx:CTextField;
  var fOy:CTextField;
  var tLoop:CToggle;
  var updating:Bool = false;

  public function new(x:Float, y:Float, w:Int)
  {
    super(x, y);
    list = new CList(0, 0, 250, 200, 28);
    list.onSelect = (_) -> loadFields();
    list.onAccept = (_) -> play();
    add(list);

    var fx:Float = 262;
    fName = new CTextField(fx, 0, 150, 'Name');
    fPrefix = new CTextField(fx + 160, 0, w - 262 - 160, 'XML prefix');
    fFps = new CTextField(fx, 62, 64, 'FPS', '24');
    fOx = new CTextField(fx + 74, 62, 80, 'Offset X', '0');
    fOy = new CTextField(fx + 164, 62, 80, 'Offset Y', '0');
    fFps.numeric = fOx.numeric = fOy.numeric = true;
    tLoop = CToggle.onOff(fx + 254, 80, 110, 'Loop', false, (_) -> applyFields());
    for (f in [fName, fPrefix, fFps, fOx, fOy])
    {
      f.onChange = (_) -> applyFields();
      add(f);
    }
    add(tLoop);
    add(new CButton(fx, 132, 100, 36, 'ADD', addEntry));
    add(new CButton(fx + 110, 132, 100, 36, 'DELETE', removeEntry, 0xFF4A1C1C));
    add(new CButton(fx + 220, 132, 100, 36, 'PLAY', play));
    refreshList();
  }

  public function setEntries(e:Array<AnimEntry>):Void
  {
    entries = e;
    refreshList();
  }

  function refreshList():Void
  {
    list.items = [for (e in entries) e.name + '  [' + e.prefix + ']'];
    loadFields();
  }

  function current():Null<AnimEntry>
    return entries.length == 0 ? null : entries[list.selected];

  function loadFields():Void
  {
    updating = true;
    var e = current();
    fName.text = e?.name ?? '';
    fPrefix.text = e?.prefix ?? '';
    fFps.text = e == null ? '24' : Std.string(e.fps);
    fOx.text = e == null ? '0' : Std.string(e.ox);
    fOy.text = e == null ? '0' : Std.string(e.oy);
    tLoop.on = e?.loop ?? false;
    updating = false;
  }

  function applyFields():Void
  {
    if (updating) return;
    var e = current();
    if (e == null) return;
    e.name = fName.text;
    e.prefix = fPrefix.text;
    var fps:Float = Std.parseFloat(fFps.text);
    e.fps = (Math.isNaN(fps) || fps < 1) ? 24 : Std.int(fps);
    var ox:Float = Std.parseFloat(fOx.text);
    var oy:Float = Std.parseFloat(fOy.text);
    e.ox = Math.isNaN(ox) ? 0 : ox;
    e.oy = Math.isNaN(oy) ? 0 : oy;
    e.loop = tLoop.on;
    list.items = [for (x in entries) x.name + '  [' + x.prefix + ']'];
    if (onChange != null) onChange();
  }

  function addEntry():Void
  {
    entries.push({
      name: 'anim' + entries.length,
      prefix: '',
      fps: 24,
      loop: false,
      ox: 0,
      oy: 0
    });
    refreshList();
    list.selected = entries.length - 1;
    loadFields();
    if (onChange != null) onChange();
  }

  function removeEntry():Void
  {
    if (entries.length == 0) return;
    entries.splice(list.selected, 1);
    refreshList();
    if (onChange != null) onChange();
  }

  function play():Void
  {
    var e = current();
    if (e != null && onPlay != null) onPlay(e);
  }

  /** Nudge the selected animation's offset (used by the arrow keys in the editors). */
  public function nudge(dx:Float, dy:Float):Void
  {
    var e = current();
    if (e == null) return;
    e.ox += dx;
    e.oy += dy;
    loadFields();
    if (onPlay != null) onPlay(e);
    if (onChange != null) onChange();
  }

  public static function fromData(arr:Array<Dynamic>):Array<AnimEntry>
  {
    var out:Array<AnimEntry> = [];
    if (arr == null) return out;
    for (a in arr)
    {
      var o:Array<Float> = cast (a.offsets ?? [0, 0]);
      out.push({
        name: a.name,
        prefix: a.prefix ?? '',
        fps: Std.int(a.frameRate ?? 24),
        loop: a.looped == true,
        ox: o[0],
        oy: o[1],
        indices: a.frameIndices
      });
    }
    return out;
  }

  public static function toData(entries:Array<AnimEntry>):Array<Dynamic>
  {
    return [
      for (e in entries)
        {
          var d:Dynamic = {
            name: e.name,
            prefix: e.prefix,
            frameRate: e.fps,
            looped: e.loop,
            offsets: [e.ox, e.oy]
          };
          if (e.indices != null && e.indices.length > 0) d.frameIndices = e.indices;
          d;
        }
    ];
  }
}

/**
 * Base screen for the Carpet editors: background, title, target mod, toast and file helpers.
 */
class EditorBase extends MusicBeatState
{
  /** Remembered between editors during a session. */
  public static var lastMod:String = 'my-mod';

  var checker:FlxSprite;
  var toast:CToast;
  var modField:CTextField;
  var heading:String;

  public function new(heading:String)
  {
    super();
    this.heading = heading;
  }

  override function create():Void
  {
    super.create();
    checker = CarpetTheme.makeTiledChecker(96, 0xFF050805, 0xFF0C1F10);
    add(checker);
    add(CarpetTheme.makeText(24, 8, 700, heading, 36, CarpetTheme.GREEN));
    modField = new CTextField(FlxG.width - 340, 8, 220, 'Target mod folder', lastMod);
    modField.onChange = (t) -> lastMod = t;
    add(modField);
    add(new CButton(FlxG.width - 104, 22, 88, 40, 'BACK', goBack));
    toast = new CToast();
    build();
    add(toast);
  }

  /** Subclasses add their widgets here. */
  function build():Void {}

  function goBack():Void
  {
    FlxG.switchState(() -> new EditorsMenuState());
  }

  override function update(elapsed:Float):Void
  {
    super.update(elapsed);
    CarpetTheme.scrollChecker(checker, 96, elapsed, 8);
    if (!CTextField.anyFocused && FlxG.keys.justPressed.ESCAPE) goBack();
  }

  #if sys
  function modPath():String
  {
    var name:String = StringTools.trim(modField.text);
    if (name == '') name = 'my-mod';
    return Path.join([ModManager.modsRoot, name]);
  }

  /** Creates the mod folder (and its metadata) if needed. */
  function ensureMod():Void
  {
    var p:String = modPath();
    FileUtilLite.mkdirs(p);
    if (!FileSystem.exists(Path.join([p, '_polymod_meta.json']))) PsychConverter.writeMeta(p, Path.withoutDirectory(p), 'Made with the Carpet Engine editors.', 'Unknown');
  }

  function writeFile(rel:String, content:String):Void
  {
    ensureMod();
    var full:String = Path.join([modPath(), rel]);
    FileUtilLite.mkdirs(Path.directory(full));
    File.saveContent(full, content);
  }

  function writeJson(rel:String, obj:Dynamic):Void
  {
    writeFile(rel, Json.stringify(obj, null, '  '));
  }

  function readFile(rel:String):Null<String>
  {
    var full:String = Path.join([modPath(), rel]);
    return FileSystem.exists(full) ? File.getContent(full) : null;
  }

  function readJson(rel:String):Null<Dynamic>
  {
    var s:Null<String> = readFile(rel);
    if (s == null) return null;
    try
    {
      return Json.parse(s);
    }
    catch (e:Dynamic)
    {
      toast.show('Invalid JSON in $rel', true);
      return null;
    }
  }
  #end
}
