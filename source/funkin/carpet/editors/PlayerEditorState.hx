package funkin.carpet.editors;

import flixel.FlxSprite;
import flixel.util.FlxColor;
import funkin.carpet.editors.EditorKit;
import funkin.carpet.ui.CarpetUI;

/**
 * Player editor: the playable character shown in "Choose your fighter".
 * Writes `data/players/<id>.json`. The character-select sprite can be an Adobe Animate atlas
 * (the vanilla way) or a plain Sparrow sheet (PNG + XML).
 */
class PlayerEditorState extends EditorBase
{
  var fId:CTextField;
  var fName:CTextField;
  var fOwned:CTextField;
  var fStyle:CTextField;
  var fSticker:CTextField;
  var fPos:CTextField;
  var fAsset:CTextField;
  var fScale:CTextField;
  var fOffX:CTextField;
  var fOffY:CTextField;
  var tUnowned:CToggle;
  var tUnlocked:CToggle;
  var tRender:CToggle;
  var panel:AnimPanel;
  var preview:AnimPreview;
  var previewBg:FlxSprite;
  var loadedBase:Dynamic = null;

  static final RENDER:Array<String> = ['animateatlas', 'sparrow'];

  public function new()
  {
    super('PLAYER EDITOR  (Choose your fighter)');
  }

  override function build():Void
  {
    var x1:Float = 24;
    var x2:Float = 340;
    var y:Float = 80;
    var step:Float = 62;

    fId = new CTextField(x1, y, 300, 'Player id (file name)', 'my-player');
    fName = new CTextField(x1, y + step, 300, 'Display name', 'My Player');
    fOwned = new CTextField(x1, y + step * 2, 300, 'Characters it owns (comma separated)', 'my-character');
    fStyle = new CTextField(x1, y + step * 3, 140, 'Freeplay style', 'bf');
    fSticker = new CTextField(x1 + 160, y + step * 3, 140, 'Sticker pack', 'standard-bf');
    fPos = new CTextField(x1, y + step * 4, 140, 'Slot on the grid (0-8)', '4');
    fPos.numeric = true;
    tUnowned = CToggle.onOff(x1 + 160, y + step * 4 + 18, 140, 'Show others', true);
    tUnlocked = CToggle.onOff(x1, y + step * 5, 300, 'Unlocked', true);

    tRender = new CToggle(x2, y, 300, 'Select sprite', RENDER, 1, (_) -> sync());
    fAsset = new CTextField(x2, y + step - 8, 300, 'Sprite path (images/ …, no extension)', 'charSelect/myPlayerChill');
    fScale = new CTextField(x2, y + step * 2 - 8, 140, 'Scale', '1');
    fScale.numeric = true;
    fOffX = new CTextField(x2, y + step * 3 - 8, 140, 'Offset X', '0');
    fOffY = new CTextField(x2 + 160, y + step * 3 - 8, 140, 'Offset Y', '0');
    fOffX.numeric = fOffY.numeric = true;

    for (w in [fId, fName, fOwned, fStyle, fSticker, fPos, fAsset, fScale, fOffX, fOffY])
      add(w);
    add(tUnowned);
    add(tUnlocked);
    add(tRender);

    add(new CButton(x2, y + step * 4 - 4, 300, 38, 'ADD STANDARD ANIMATIONS', addStandard));
    add(new CButton(x1, y + step * 6 + 6, 144, 44, 'SAVE', save));
    add(new CButton(x1 + 156, y + step * 6 + 6, 144, 44, 'LOAD', load));
    add(new CButton(x2, y + step * 5 - 4, 300, 38, 'RELOAD PREVIEW SHEET', reloadPreview));

    var rx:Float = 660;
    panel = new AnimPanel(rx, 80, 596);
    panel.onPlay = playEntry;
    panel.setEntries([]);
    add(panel);

    previewBg = new FlxSprite(rx, 300).makeGraphic(596, 400, FlxColor.WHITE);
    previewBg.color = 0xFF000000;
    previewBg.alpha = 0.7;
    previewBg.scrollFactor.set();
    add(previewBg);
    preview = new AnimPreview(rx + 200, 340);
    preview.scrollFactor.set();
    add(preview);
    add(CarpetTheme.makeText(rx + 8, 304, 580, 'Preview (Sparrow only). Only "idle" is required; the rest falls back to idle.', 16, CarpetTheme.TEXT_DIM));
    sync();
  }

  function sync():Void
  {
    var sparrow:Bool = tRender.value == 1;
    panel.visible = sparrow;
    panel.active = sparrow;
    preview.visible = sparrow;
    previewBg.visible = sparrow;
  }

  function num(f:CTextField, def:Float):Float
  {
    var v:Float = Std.parseFloat(f.text);
    return Math.isNaN(v) ? def : v;
  }

  function addStandard():Void
  {
    var names:Array<String> = [
      'slidein', 'slidein idle point', 'idle', 'select', 'deselect', 'deselect loop start', 'cannot select Label', 'unlock', 'death', 'slideout'
    ];
    for (n in names)
    {
      var has:Bool = false;
      for (e in panel.entries)
        if (e.name == n) has = true;
      if (!has)
        panel.entries.push({
          name: n,
          prefix: '',
          fps: 24,
          loop: n == 'idle',
          ox: 0,
          oy: 0
        });
    }
    panel.setEntries(panel.entries);
    toast.show('Added. Fill in the XML prefix of each one you have.');
  }

  function reloadPreview():Void
  {
    #if sys
    var ok:Bool = preview.loadSheet(modPath(), fAsset.text);
    toast.show(ok ? 'Sheet loaded' : 'Could not find ${fAsset.text}.png/.xml', !ok);
    #end
  }

  function playEntry(e:AnimEntry):Void
  {
    #if sys
    if (!preview.loaded) preview.loadSheet(modPath(), fAsset.text);
    #end
    var sc:Float = num(fScale, 1);
    preview.scale.set(sc, sc);
    preview.playEntry(e);
    preview.setPosition(previewBg.x + 200, previewBg.y + 40);
  }

  function save():Void
  {
    #if sys
    var id:String = StringTools.trim(fId.text);
    if (id == '')
    {
      toast.show('Give the player an id first.', true);
      return;
    }
    var owned:Array<String> = [for (s in fOwned.text.split(',')) if (StringTools.trim(s) != '') StringTools.trim(s)];
    var base:Dynamic = loadedBase;
    if (base == null) base = starterFromBf();
    if (base == null) base = {version: '1.0.0'};

    base.name = fName.text;
    base.ownedChars = owned;
    base.showUnownedChars = tUnowned.on;
    base.unlocked = tUnlocked.on;
    base.freeplayStyle = fStyle.text;
    base.stickerPack = fSticker.text;
    if (base.charSelect == null) base.charSelect = {};
    base.charSelect.position = Std.int(num(fPos, 4));

    var sprite:Dynamic = {
      renderType: RENDER[tRender.value],
      assetPath: fAsset.text,
      scale: num(fScale, 1),
      offsets: [num(fOffX, 0), num(fOffY, 0)],
      animations: tRender.value == 1 ? AnimPanel.toData(panel.entries) : []
    };
    // For the vanilla Animate atlas the game already reads charSelect/<id>Chill, so only store ours when it differs.
    base.charSelect.sprite = sprite;

    writeJson('data/players/$id.json', base);
    toast.show('Saved data/players/$id.json');
    #end
  }

  /**
   * A new player needs Freeplay DJ and results data too; start from the boyfriend's.
   */
  function starterFromBf():Null<Dynamic>
  {
    try
    {
      var txt:String = openfl.utils.Assets.getText(Paths.file('data/players/bf.json'));
      var d:Dynamic = haxe.Json.parse(txt);
      Reflect.deleteField(d, 'charSelect');
      return d;
    }
    catch (e:Dynamic)
    {
      return null;
    }
  }

  function load():Void
  {
    #if sys
    var id:String = StringTools.trim(fId.text);
    var d:Dynamic = readJson('data/players/$id.json');
    if (d == null)
    {
      toast.show('No data/players/$id.json in this mod.', true);
      return;
    }
    loadedBase = d;
    fName.text = d.name ?? id;
    fOwned.text = (d.ownedChars ?? []).join(',');
    tUnowned.on = d.showUnownedChars == true;
    tUnlocked.on = d.unlocked != false;
    fStyle.text = d.freeplayStyle ?? 'bf';
    fSticker.text = d.stickerPack ?? 'standard-bf';
    if (d.charSelect != null)
    {
      fPos.text = Std.string(d.charSelect.position ?? 4);
      var s:Dynamic = d.charSelect.sprite;
      if (s != null)
      {
        var r:Int = RENDER.indexOf(s.renderType ?? 'animateatlas');
        tRender.value = r < 0 ? 0 : r;
        fAsset.text = s.assetPath ?? '';
        fScale.text = Std.string(s.scale ?? 1);
        var o:Array<Float> = cast (s.offsets ?? [0, 0]);
        fOffX.text = Std.string(o[0]);
        fOffY.text = Std.string(o[1]);
        panel.setEntries(AnimPanel.fromData(s.animations));
      }
    }
    sync();
    reloadPreview();
    toast.show('Loaded $id');
    #end
  }

  override function update(elapsed:Float):Void
  {
    super.update(elapsed);
    if (CTextField.anyFocused || tRender.value != 1) return;
    var amount:Float = FlxG.keys.pressed.SHIFT ? 10 : 1;
    if (FlxG.keys.justPressed.LEFT) panel.nudge(amount, 0);
    if (FlxG.keys.justPressed.RIGHT) panel.nudge(-amount, 0);
    if (FlxG.keys.justPressed.UP) panel.nudge(0, amount);
    if (FlxG.keys.justPressed.DOWN) panel.nudge(0, -amount);
  }
}
