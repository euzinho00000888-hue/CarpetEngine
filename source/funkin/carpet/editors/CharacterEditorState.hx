package funkin.carpet.editors;

import flixel.FlxSprite;
import flixel.util.FlxColor;
import funkin.carpet.editors.EditorKit;
import funkin.carpet.ui.CarpetUI;

/**
 * Character editor: builds `data/characters/<id>.json` for a Sparrow (XML) character,
 * with live preview and arrow-key offset tuning (hold SHIFT for steps of 10).
 */
class CharacterEditorState extends EditorBase
{
  var fId:CTextField;
  var fName:CTextField;
  var fAsset:CTextField;
  var fIcon:CTextField;
  var fScale:CTextField;
  var fSing:CTextField;
  var fOffX:CTextField;
  var fOffY:CTextField;
  var fCamX:CTextField;
  var fCamY:CTextField;
  var tFlip:CToggle;
  var tPixel:CToggle;
  var tRender:CToggle;
  var panel:AnimPanel;
  var preview:AnimPreview;
  var previewBg:FlxSprite;
  var loadedExtra:Dynamic = null;

  static final RENDER_TYPES:Array<String> = ['sparrow', 'packer', 'multisparrow', 'animateatlas', 'multianimateatlas'];

  public function new()
  {
    super('CHARACTER EDITOR');
  }

  override function build():Void
  {
    var x1:Float = 24;
    var x2:Float = 340;
    var y:Float = 80;
    var step:Float = 62;

    fId = new CTextField(x1, y, 300, 'Character id (file name)', 'my-character');
    fName = new CTextField(x1, y + step, 300, 'Display name', 'My Character');
    fAsset = new CTextField(x1, y + step * 2, 300, 'Image path (under images/, no extension)', 'characters/MyCharacter');
    fIcon = new CTextField(x1, y + step * 3, 300, 'Health icon id', 'bf');
    fScale = new CTextField(x1, y + step * 4, 140, 'Scale', '1');
    fSing = new CTextField(x1 + 160, y + step * 4, 140, 'Sing time (beats)', '1');
    fScale.numeric = fSing.numeric = true;

    fOffX = new CTextField(x2, y, 140, 'Position offset X', '0');
    fOffY = new CTextField(x2 + 160, y, 140, 'Position offset Y', '0');
    fCamX = new CTextField(x2, y + step, 140, 'Camera offset X', '0');
    fCamY = new CTextField(x2 + 160, y + step, 140, 'Camera offset Y', '0');
    for (f in [fOffX, fOffY, fCamX, fCamY])
      f.numeric = true;
    tFlip = CToggle.onOff(x2, y + step * 2 + 18, 300, 'Flip X', false);
    tPixel = CToggle.onOff(x2, y + step * 3 + 8, 300, 'Pixel art (no smoothing)', false);
    tRender = new CToggle(x2, y + step * 4 + 8, 300, 'Render', RENDER_TYPES, 0);

    for (w in [fId, fName, fAsset, fIcon, fScale, fSing, fOffX, fOffY, fCamX, fCamY])
      add(w);
    add(tFlip);
    add(tPixel);
    add(tRender);

    add(new CButton(x1, y + step * 5 + 16, 144, 44, 'SAVE', save));
    add(new CButton(x1 + 156, y + step * 5 + 16, 144, 44, 'LOAD', load));
    add(new CButton(x2, y + step * 5 + 16, 300, 44, 'RELOAD PREVIEW SHEET', reloadPreview));

    // Right side: animations + preview.
    var rx:Float = 660;
    panel = new AnimPanel(rx, 80, 596);
    panel.onPlay = playEntry;
    panel.setEntries([
      {
        name: 'idle',
        prefix: 'Idle',
        fps: 24,
        loop: false,
        ox: 0,
        oy: 0
      }
    ]);
    add(panel);

    previewBg = new FlxSprite(rx, 300).makeGraphic(596, 400, FlxColor.WHITE);
    previewBg.color = 0xFF000000;
    previewBg.alpha = 0.7;
    previewBg.scrollFactor.set();
    add(previewBg);
    preview = new AnimPreview(rx + 200, 340);
    preview.scrollFactor.set();
    add(preview);
    add(CarpetTheme.makeText(rx + 8, 304, 580, 'Preview — arrows move the offset, SHIFT = x10', 16, CarpetTheme.TEXT_DIM));
  }

  function num(f:CTextField, def:Float):Float
  {
    var v:Float = Std.parseFloat(f.text);
    return Math.isNaN(v) ? def : v;
  }

  function reloadPreview():Void
  {
    #if sys
    var ok:Bool = preview.loadSheet(modPath(), fAsset.text);
    toast.show(ok ? 'Sheet loaded' : 'Could not find ${fAsset.text}.png/.xml in the mod folder or game assets', !ok);
    if (ok && panel.entries.length > 0) playEntry(panel.entries[0]);
    #end
  }

  function playEntry(e:AnimEntry):Void
  {
    if (!preview.loaded)
    {
      #if sys
      preview.loadSheet(modPath(), fAsset.text);
      #end
    }
    var sc:Float = num(fScale, 1);
    preview.scale.set(sc, sc);
    preview.flipX = tFlip.on;
    preview.playEntry(e);
    preview.setPosition(previewBg.x + 200, previewBg.y + 40);
  }

  function save():Void
  {
    #if sys
    var id:String = StringTools.trim(fId.text);
    if (id == '')
    {
      toast.show('Give the character an id first.', true);
      return;
    }
    var data:Dynamic = {
      version: '1.0.2',
      name: fName.text,
      renderType: RENDER_TYPES[tRender.value],
      assetPath: fAsset.text,
      scale: num(fScale, 1),
      singTime: num(fSing, 1),
      flipX: tFlip.on,
      isPixel: tPixel.on,
      offsets: [num(fOffX, 0), num(fOffY, 0)],
      cameraOffsets: [num(fCamX, 0), num(fCamY, 0)],
      startingAnimation: 'idle',
      animations: AnimPanel.toData(panel.entries),
      healthIcon: {id: fIcon.text, isPixel: false}
    };
    // Keep fields we have no widget for (death data, etc.) from a previously loaded file.
    if (loadedExtra != null)
    {
      for (k in Reflect.fields(loadedExtra))
        if (!Reflect.hasField(data, k)) Reflect.setField(data, k, Reflect.field(loadedExtra, k));
    }
    writeJson('data/characters/$id.json', data);
    toast.show('Saved mods/${StringTools.trim(modField.text)}/data/characters/$id.json');
    #end
  }

  function load():Void
  {
    #if sys
    var id:String = StringTools.trim(fId.text);
    var d:Dynamic = readJson('data/characters/$id.json');
    if (d == null)
    {
      toast.show('No data/characters/$id.json in this mod.', true);
      return;
    }
    loadedExtra = d;
    fName.text = d.name ?? id;
    fAsset.text = d.assetPath ?? '';
    fScale.text = Std.string(d.scale ?? 1);
    fSing.text = Std.string(d.singTime ?? 1);
    var o:Array<Float> = cast (d.offsets ?? [0, 0]);
    var c:Array<Float> = cast (d.cameraOffsets ?? [0, 0]);
    fOffX.text = Std.string(o[0]);
    fOffY.text = Std.string(o[1]);
    fCamX.text = Std.string(c[0]);
    fCamY.text = Std.string(c[1]);
    tFlip.on = d.flipX == true;
    tPixel.on = d.isPixel == true;
    var rt:Int = RENDER_TYPES.indexOf(d.renderType ?? 'sparrow');
    tRender.value = rt < 0 ? 0 : rt;
    fIcon.text = d.healthIcon != null ? (d.healthIcon.id ?? id) : id;
    panel.setEntries(AnimPanel.fromData(d.animations));
    reloadPreview();
    toast.show('Loaded $id');
    #end
  }

  override function update(elapsed:Float):Void
  {
    super.update(elapsed);
    if (CTextField.anyFocused) return;
    var amount:Float = FlxG.keys.pressed.SHIFT ? 10 : 1;
    // Offsets use the FlxSprite.offset convention: positive moves the sprite left/up.
    if (FlxG.keys.justPressed.LEFT) panel.nudge(amount, 0);
    if (FlxG.keys.justPressed.RIGHT) panel.nudge(-amount, 0);
    if (FlxG.keys.justPressed.UP) panel.nudge(0, amount);
    if (FlxG.keys.justPressed.DOWN) panel.nudge(0, -amount);
  }
}
