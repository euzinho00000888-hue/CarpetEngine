package funkin.carpet.ui;

import flixel.FlxObject;
import flixel.FlxSprite;
import flixel.input.FlxPointer;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;

/**
 * Colors and tiny helpers shared by every Carpet Engine screen.
 * The widgets in this package only use plain Flixel (no HaxeUI, no asset files),
 * so the editors work the same on desktop and on touch devices.
 */
class CarpetTheme
{
  public static final GREEN:FlxColor = 0xFF3DDC57;
  public static final GREEN_DARK:FlxColor = 0xFF0B2A12;
  public static final PANEL:FlxColor = 0xFF101510;
  public static inline final PANEL_LIGHT:FlxColor = 0xFF1C261C;
  public static final TEXT:FlxColor = 0xFFFFFFFF;
  public static final TEXT_DIM:FlxColor = 0xFF9DB89F;
  public static final DANGER:FlxColor = 0xFFFF5252;

  /** Font used everywhere (the same VCR font the rest of the game uses). */
  public static function font():String
  {
    return Paths.font('vcr.ttf');
  }

  public static function makeText(x:Float, y:Float, width:Float, text:String, size:Int = 20, color:FlxColor = FlxColor.WHITE):FlxText
  {
    var t:FlxText = new FlxText(x, y, width, text, size);
    t.setFormat(font(), size, color, LEFT);
    return t;
  }

  /**
   * Builds a green/black checkerboard sprite a little bigger than the screen.
   * Move it with `scrollChecker()` to get an endlessly scrolling background.
   */
  public static function makeTiledChecker(tile:Int = 96, a:FlxColor = 0xFF0A0A0A, b:FlxColor = 0xFF1F7A2E):FlxSprite
  {
    var cols:Int = Std.int(Math.ceil(FlxG.width / tile)) + 4;
    var rows:Int = Std.int(Math.ceil(FlxG.height / tile)) + 4;
    // Even counts so the pattern repeats every 2 tiles.
    if (cols % 2 == 1) cols++;
    if (rows % 2 == 1) rows++;
    var bmp:openfl.display.BitmapData = new openfl.display.BitmapData(cols * tile, rows * tile, false, a);
    var r:openfl.geom.Rectangle = new openfl.geom.Rectangle(0, 0, tile, tile);
    for (cy in 0...rows)
    {
      for (cx in 0...cols)
      {
        if ((cx + cy) % 2 == 0) continue;
        r.x = cx * tile;
        r.y = cy * tile;
        bmp.fillRect(r, b);
      }
    }
    var spr:FlxSprite = new FlxSprite();
    spr.loadGraphic(flixel.graphics.FlxGraphic.fromBitmapData(bmp, false, 'carpet_checker_${cols}x${rows}_${tile}_${a}_${b}'));
    spr.scrollFactor.set();
    spr.setPosition(-tile * 2, -tile * 2);
    return spr;
  }

  /** Scrolls a sprite from `makeTiledChecker()` diagonally and wraps it seamlessly. */
  public static function scrollChecker(spr:FlxSprite, tile:Int, elapsed:Float, speed:Float = 36):Void
  {
    spr.x += speed * elapsed;
    spr.y += speed * elapsed;
    var period:Float = tile * 2;
    if (spr.x > -tile * 2 + period) spr.x -= period;
    if (spr.y > -tile * 2 + period) spr.y -= period;
  }
}

/**
 * One pointer for every Carpet widget: a finger when there is one, the mouse otherwise.
 * Reading FlxG.touches directly means these screens do not depend on the platform
 * turning touches into mouse events, and a tap never fires twice (touch + fake mouse).
 */
class CPointer
{
  public static var justPressed(get, never):Bool;
  public static var pressed(get, never):Bool;
  public static var justReleased(get, never):Bool;
  public static var x(get, never):Float;
  public static var y(get, never):Float;
  public static var screenX(get, never):Float;
  public static var screenY(get, never):Float;

  /** The touch that is down/just pressed/just released, or the mouse if no touch is active. */
  public static function current():FlxPointer
  {
    #if FLX_TOUCH
    for (t in FlxG.touches.list)
      if (t.justPressed) return t;
    for (t in FlxG.touches.list)
      if (t.pressed) return t;
    for (t in FlxG.touches.list)
      if (t.justReleased) return t;
    #end
    return FlxG.mouse;
  }

  public static function overlaps(obj:FlxObject, ?cam:flixel.FlxCamera):Bool
  {
    return current().overlaps(obj, cam);
  }

  static function get_justPressed():Bool
  {
    #if FLX_TOUCH
    for (t in FlxG.touches.list)
      if (t.justPressed) return true;
    #end
    return FlxG.mouse.justPressed;
  }

  static function get_pressed():Bool
  {
    #if FLX_TOUCH
    for (t in FlxG.touches.list)
      if (t.pressed) return true;
    #end
    return FlxG.mouse.pressed;
  }

  static function get_justReleased():Bool
  {
    #if FLX_TOUCH
    for (t in FlxG.touches.list)
      if (t.justReleased) return true;
    #end
    return FlxG.mouse.justReleased;
  }

  static function get_x():Float return current().x;

  static function get_y():Float return current().y;

  static function get_screenX():Float return current().screenX;

  static function get_screenY():Float return current().screenY;
}

/**
 * A clickable rectangle with a label. Works with mouse and touch.
 */
class CButton extends FlxSpriteGroup
{
  public var onClick:Void->Void;
  public var label(default, set):String;
  public var enabled:Bool = true;

  var bg:FlxSprite;
  var txt:FlxText;
  var baseColor:FlxColor;
  var hoverColor:FlxColor;

  public function new(x:Float, y:Float, w:Int, h:Int, label:String, ?onClick:Void->Void, color:FlxColor = CarpetTheme.PANEL_LIGHT)
  {
    super(x, y);
    this.onClick = onClick;
    baseColor = color;
    hoverColor = FlxColor.interpolate(color, CarpetTheme.GREEN, 0.35);

    bg = new FlxSprite().makeGraphic(w, h, FlxColor.WHITE);
    bg.color = baseColor;
    add(bg);

    txt = new FlxText(0, 0, w, label, Std.int(Math.max(12, Math.min(h * 0.5, 26))));
    txt.setFormat(CarpetTheme.font(), txt.size, CarpetTheme.TEXT, CENTER);
    txt.y = y + (h - txt.height) / 2;
    add(txt);
    this.label = label;
    scrollFactor.set();
  }

  function set_label(v:String):String
  {
    label = v;
    if (txt != null)
    {
      txt.text = v;
      txt.y = bg.y + (bg.height - txt.height) / 2;
    }
    return v;
  }

  override function update(elapsed:Float):Void
  {
    super.update(elapsed);
    if (!enabled)
    {
      bg.color = FlxColor.interpolate(baseColor, FlxColor.BLACK, 0.5);
      return;
    }
    var over:Bool = CPointer.overlaps(bg, cameras != null && cameras.length > 0 ? cameras[0] : null);
    bg.color = over ? hoverColor : baseColor;
    if (over && CPointer.justPressed && onClick != null) onClick();
  }
}

/**
 * Single-line text input.
 * Uses the window's text-input event, so it also opens the on-screen keyboard on phones.
 */
class CTextField extends FlxSpriteGroup
{
  /** The field that currently has keyboard focus (only one at a time). */
  public static var current:Null<CTextField> = null;

  /** True while any field has keyboard focus. Screens should skip their own hotkeys when this is set. */
  public static var anyFocused(get, never):Bool;

  static inline function get_anyFocused():Bool
  {
    return current != null;
  }

  public var text(default, set):String = '';
  public var onChange:String->Void;
  public var onSubmit:String->Void;
  public var numeric:Bool = false;
  public var focused(default, null):Bool = false;

  var bg:FlxSprite;
  var txt:FlxText;
  var caption:FlxText;
  var backspaceHold:Float = 0;
  var blink:Float = 0;
  var fieldW:Int;

  public function new(x:Float, y:Float, w:Int, captionText:String = '', initial:String = '')
  {
    super(x, y);
    fieldW = w;
    caption = CarpetTheme.makeText(0, 0, w, captionText, 14, CarpetTheme.TEXT_DIM);
    add(caption);
    bg = new FlxSprite(0, caption.height + 2).makeGraphic(w, 34, FlxColor.WHITE);
    bg.color = CarpetTheme.PANEL;
    add(bg);
    txt = CarpetTheme.makeText(6, caption.height + 2 + 6, w - 12, '', 20);
    txt.wordWrap = false;
    add(txt);
    this.text = initial;
    scrollFactor.set();

    FlxG.stage.window.onTextInput.add(onTextInput);
  }

  public var fieldHeight(get, never):Float;

  function get_fieldHeight():Float
  {
    return caption.height + 2 + 34;
  }

  function set_text(v:String):String
  {
    text = v == null ? '' : v;
    refresh();
    return text;
  }

  function refresh():Void
  {
    if (txt == null) return;
    var shown:String = text;
    // Keep the tail visible when the text is wider than the box.
    var maxChars:Int = Std.int((fieldW - 12) / 11);
    if (shown.length > maxChars) shown = '…' + shown.substr(shown.length - maxChars + 1);
    txt.text = shown + (focused && blink < 0.5 ? '|' : ' ');
  }

  public function focus():Void
  {
    if (current != null && current != this) current.unfocus();
    focused = true;
    current = this;
    bg.color = CarpetTheme.GREEN_DARK;
    FlxG.stage.window.textInputEnabled = true;
    refresh();
  }

  public function unfocus():Void
  {
    if (!focused) return;
    focused = false;
    if (current == this) current = null;
    bg.color = CarpetTheme.PANEL;
    FlxG.stage.window.textInputEnabled = false;
    refresh();
  }

  function onTextInput(s:String):Void
  {
    if (!focused) return;
    if (numeric)
    {
      var clean:String = '';
      for (i in 0...s.length)
      {
        var c:String = s.charAt(i);
        if ((c >= '0' && c <= '9') || c == '.' || c == '-') clean += c;
      }
      s = clean;
    }
    // Ignore control characters (enter/tab arrive here on some platforms).
    var out:String = '';
    for (i in 0...s.length)
      if (s.charCodeAt(i) >= 32) out += s.charAt(i);
    if (out.length == 0) return;
    text = text + out;
    if (onChange != null) onChange(text);
  }

  override function update(elapsed:Float):Void
  {
    super.update(elapsed);

    if (CPointer.justPressed)
    {
      if (CPointer.overlaps(bg, cameras != null && cameras.length > 0 ? cameras[0] : null)) focus();
      else if (focused)
        unfocus();
    }
    if (!focused) return;

    blink += elapsed;
    if (blink > 1) blink = 0;
    refresh();

    if (FlxG.keys.justPressed.ENTER)
    {
      unfocus();
      if (onSubmit != null) onSubmit(text);
      return;
    }
    if (FlxG.keys.justPressed.ESCAPE)
    {
      unfocus();
      return;
    }
    if (FlxG.keys.pressed.BACKSPACE)
    {
      // Delete once, then repeat while held.
      if (FlxG.keys.justPressed.BACKSPACE || backspaceHold > 0.4)
      {
        if (text.length > 0)
        {
          text = text.substr(0, text.length - 1);
          if (onChange != null) onChange(text);
        }
        if (backspaceHold > 0.4) backspaceHold = 0.35;
      }
      backspaceHold += elapsed;
    }
    else
      backspaceHold = 0;
  }

  override function destroy():Void
  {
    FlxG.stage.window.onTextInput.remove(onTextInput);
    if (current == this)
    {
      current = null;
      FlxG.stage.window.textInputEnabled = false;
    }
    super.destroy();
  }
}

/**
 * Scrollable list of text rows. Click/tap a row to select it, click it again (or press ENTER) to accept.
 * UP/DOWN and the mouse wheel scroll it. Dragging with a finger also scrolls.
 */
class CList extends FlxSpriteGroup
{
  public var items(default, set):Array<String> = [];
  public var selected(default, set):Int = 0;
  public var onSelect:Int->Void;
  public var onAccept:Int->Void;
  public var keyboardEnabled:Bool = true;

  var rowH:Int;
  var visibleRows:Int;
  var scroll:Int = 0;
  var bg:FlxSprite;
  var hilite:FlxSprite;
  var rows:Array<FlxText> = [];
  var boxW:Int;
  var dragStartY:Float = 0;
  var dragStartScroll:Int = 0;
  var dragging:Bool = false;
  var dragMoved:Bool = false;

  public function new(x:Float, y:Float, w:Int, h:Int, rowHeight:Int = 30)
  {
    super(x, y);
    boxW = w;
    rowH = rowHeight;
    visibleRows = Std.int(h / rowH);
    bg = new FlxSprite().makeGraphic(w, h, FlxColor.WHITE);
    bg.color = CarpetTheme.PANEL;
    add(bg);
    hilite = new FlxSprite().makeGraphic(w, rowH, FlxColor.WHITE);
    hilite.color = CarpetTheme.GREEN_DARK;
    add(hilite);
    for (i in 0...visibleRows)
    {
      var t:FlxText = CarpetTheme.makeText(8, i * rowH + 3, w - 16, '', Std.int(rowH * 0.62));
      t.wordWrap = false;
      rows.push(t);
      add(t);
    }
    scrollFactor.set();
    refresh();
  }

  function set_items(v:Array<String>):Array<String>
  {
    items = v == null ? [] : v;
    if (selected >= items.length) selected = items.length - 1;
    if (selected < 0) selected = 0;
    scroll = 0;
    clampScroll();
    refresh();
    return items;
  }

  function set_selected(v:Int):Int
  {
    if (items.length == 0) v = 0;
    else
      v = Std.int(Math.max(0, Math.min(items.length - 1, v)));
    selected = v;
    if (selected < scroll) scroll = selected;
    if (selected >= scroll + visibleRows) scroll = selected - visibleRows + 1;
    refresh();
    return v;
  }

  function clampScroll():Void
  {
    scroll = Std.int(Math.max(0, Math.min(Math.max(0, items.length - visibleRows), scroll)));
  }

  public function refresh():Void
  {
    if (rows == null || hilite == null) return;
    for (i in 0...visibleRows)
    {
      var idx:Int = scroll + i;
      rows[i].text = idx < items.length ? items[idx] : '';
      rows[i].color = idx == selected ? CarpetTheme.GREEN : CarpetTheme.TEXT;
    }
    var hy:Int = selected - scroll;
    hilite.visible = items.length > 0 && hy >= 0 && hy < visibleRows;
    hilite.y = y + hy * rowH;
  }

  override function update(elapsed:Float):Void
  {
    super.update(elapsed);
    var cam = cameras != null && cameras.length > 0 ? cameras[0] : null;
    var over:Bool = CPointer.overlaps(bg, cam);

    if (over && FlxG.mouse.wheel != 0)
    {
      scroll -= FlxG.mouse.wheel;
      clampScroll();
      refresh();
    }

    if (over && CPointer.justPressed)
    {
      dragging = true;
      dragMoved = false;
      dragStartY = CPointer.screenY;
      dragStartScroll = scroll;
    }
    if (dragging && CPointer.pressed)
    {
      var dy:Float = CPointer.screenY - dragStartY;
      if (Math.abs(dy) > rowH * 0.6) dragMoved = true;
      if (dragMoved)
      {
        scroll = dragStartScroll - Std.int(dy / rowH);
        clampScroll();
        refresh();
      }
    }
    if (dragging && CPointer.justReleased)
    {
      dragging = false;
      if (!dragMoved && over)
      {
        var idx:Int = scroll + Std.int((CPointer.screenY - bg.y) / rowH);
        if (idx >= 0 && idx < items.length)
        {
          if (idx == selected && onAccept != null) onAccept(idx);
          else
          {
            selected = idx;
            if (onSelect != null) onSelect(idx);
          }
        }
      }
    }

    if (keyboardEnabled && !CTextField.anyFocused)
    {
      if (FlxG.keys.justPressed.DOWN && selected < items.length - 1)
      {
        selected++;
        if (onSelect != null) onSelect(selected);
      }
      if (FlxG.keys.justPressed.UP && selected > 0)
      {
        selected--;
        if (onSelect != null) onSelect(selected);
      }
      if (FlxG.keys.justPressed.ENTER && items.length > 0 && onAccept != null) onAccept(selected);
    }
  }
}

/**
 * Small toast shown at the bottom of the screen ("Saved!", "Error: ..." ...).
 */
class CToast extends FlxText
{
  var life:Float = 0;

  public function new()
  {
    super(0, FlxG.height - 70, FlxG.width, '', 22);
    setFormat(CarpetTheme.font(), 22, CarpetTheme.TEXT, CENTER, OUTLINE, FlxColor.BLACK);
    borderSize = 2;
    scrollFactor.set();
    alpha = 0;
  }

  public function show(msg:String, error:Bool = false):Void
  {
    text = msg;
    color = error ? CarpetTheme.DANGER : CarpetTheme.GREEN;
    alpha = 1;
    life = 3;
  }

  override function update(elapsed:Float):Void
  {
    super.update(elapsed);
    if (life > 0)
    {
      life -= elapsed;
      if (life < 0.5) alpha = Math.max(0, life / 0.5);
    }
  }
}
