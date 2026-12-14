package funkin.carpet.mods;

import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import funkin.carpet.mods.ModManager.CarpetModInfo;
import funkin.carpet.mods.ModManager.CarpetModKind;
import funkin.carpet.mods.PsychConverter.ConvertReport;
import funkin.carpet.ui.CarpetUI;
import funkin.modding.PolymodHandler;
import funkin.ui.MusicBeatState;
import funkin.ui.mainmenu.MainMenuState;
#if sys
import haxe.io.Path;
import openfl.net.FileFilter;
#end

/**
 * Mods menu: import, enable/disable, reorder, convert, export and delete mods.
 */
class ModsMenuState extends MusicBeatState
{
  var checker:FlxSprite;
  var list:CList;
  var mods:Array<CarpetModInfo> = [];
  var details:FlxText;
  var toast:CToast;
  var dirty:Bool = false;
  var busy:Bool = false;
  var deleteArmed:Float = 0;
  var btnToggle:CButton;
  var btnDelete:CButton;
  var btnConvert:CButton;

  override function create():Void
  {
    super.create();

    checker = CarpetTheme.makeTiledChecker(96, 0xFF050805, 0xFF0C1F10);
    add(checker);

    var title:FlxText = CarpetTheme.makeText(24, 14, FlxG.width - 48, 'MODS', 44, CarpetTheme.GREEN);
    add(title);
    add(CarpetTheme.makeText(24, 64, FlxG.width - 48, #if mobile 'Put .zip mods in the "mods_inbox" folder, then tap SCAN INBOX' #else 'IMPORT ZIP picks a file. Psych mods are converted automatically.' #end,
      18, CarpetTheme.TEXT_DIM));

    var listW:Int = Std.int(FlxG.width * 0.46);
    list = new CList(24, 100, listW, FlxG.height - 100 - 90, 34);
    list.onSelect = (_) -> showDetails();
    list.onAccept = (_) -> toggle();
    add(list);

    details = CarpetTheme.makeText(listW + 48, 100, FlxG.width - listW - 72, '', 20);
    add(details);

    // Action buttons (right column, bottom).
    var bx:Float = listW + 48;
    var by:Float = FlxG.height - 250;
    var bw:Int = 200;
    var bh:Int = 44;
    btnToggle = new CButton(bx, by, bw, bh, 'ENABLE / DISABLE', toggle);
    add(btnToggle);
    add(new CButton(bx + bw + 12, by, 90, bh, 'UP', () -> move(-1)));
    add(new CButton(bx + bw + 12 + 98, by, 90, bh, 'DOWN', () -> move(1)));
    btnConvert = new CButton(bx, by + 54, bw, bh, 'RE-CONVERT PSYCH', convertAgain);
    add(btnConvert);
    add(new CButton(bx + bw + 12, by + 54, 188, bh, 'EXPORT .ZIP', exportSelected));
    btnDelete = new CButton(bx, by + 108, bw, bh, 'DELETE', deleteSelected, 0xFF4A1C1C);
    add(btnDelete);
    #if sys
    #if !mobile
    add(new CButton(bx + bw + 12, by + 108, 188, bh, 'IMPORT ZIP...', importWithDialog));
    #end
    #end
    add(new CButton(bx, by + 162, bw, bh, 'SCAN INBOX', scanInbox));
    add(new CButton(bx + bw + 12, by + 162, 188, bh, 'OPEN FOLDER', () -> funkin.util.FileUtil.openFolder(ModManager.modsRoot)));

    var back:CButton = new CButton(24, FlxG.height - 70, 160, 48, 'BACK', goBack);
    add(back);
    add(CarpetTheme.makeText(200, FlxG.height - 62, 600, 'Order = load order. Later mods override earlier ones.', 18, CarpetTheme.TEXT_DIM));

    toast = new CToast();
    add(toast);

    refreshList(0);
  }

  function refreshList(select:Int):Void
  {
    #if sys
    mods = ModManager.listMods();
    #end
    list.items = [
      for (m in mods)
        (m.enabled ? '[ON]  ' : '[off] ') + m.title + (m.kind == CarpetModKind.Psych ? '  (Psych)' : '')
    ];
    list.selected = select;
    showDetails();
  }

  function current():Null<CarpetModInfo>
  {
    return mods.length == 0 ? null : mods[list.selected];
  }

  function showDetails():Void
  {
    var m = current();
    if (m == null)
    {
      details.text = 'No mods installed.\n\nImport a .zip or drop a mod folder into "${ModManager.modsRoot}".';
      return;
    }
    var kind:String = switch (m.kind)
    {
      case CarpetModKind.Native: 'Carpet / V-Slice (works as is)';
      case CarpetModKind.Psych: 'Psych Engine (needs conversion: use RE-CONVERT)';
      default: 'Unknown folder (no metadata)';
    };
    details.text = m.title
      + '\n\nFolder: ${m.dir}'
      + '\nType: $kind'
      + (m.author != '' ? '\nAuthor: ${m.author}' : '')
      + (m.version != '' ? '\nVersion: ${m.version}' : '')
      + (m.description != '' ? '\n\n${m.description}' : '')
      + '\n\nStatus: ${m.enabled ? "ENABLED" : "disabled"}';
    #if sys
    btnConvert.enabled = PsychConverter.looksLikePsych(m.path);
    #end
  }

  function toggle():Void
  {
    var m = current();
    if (m == null) return;
    #if sys
    ModManager.setEnabled(m.dir, !m.enabled);
    #end
    dirty = true;
    refreshList(list.selected);
    toast.show(m.enabled ? '${m.title} disabled' : '${m.title} enabled');
  }

  function move(delta:Int):Void
  {
    var m = current();
    if (m == null || !m.enabled) return;
    #if sys
    ModManager.move(m.dir, delta);
    #end
    dirty = true;
    // Selection follows the mod: find it again after sorting.
    #if sys
    mods = ModManager.listMods();
    for (i in 0...mods.length)
      if (mods[i].dir == m.dir) refreshList(i);
    #end
  }

  function convertAgain():Void
  {
    var m = current();
    #if sys
    if (m == null) return;
    if (!PsychConverter.looksLikePsych(m.path))
    {
      toast.show('This mod does not look like a Psych mod.', true);
      return;
    }
    var report:ConvertReport = PsychConverter.convert(m.path);
    dirty = true;
    refreshList(list.selected);
    toast.show('Converted: ${report.summary()}');
    #end
  }

  function exportSelected():Void
  {
    var m = current();
    #if sys
    if (m == null) return;
    var r:String = ModManager.exportMod(m.dir);
    if (StringTools.startsWith(r, 'ERROR')) toast.show(r, true);
    else
      toast.show('Exported to $r');
    #end
  }

  function deleteSelected():Void
  {
    var m = current();
    #if sys
    if (m == null) return;
    // Two taps: first arms the button, second deletes.
    if (deleteArmed <= 0)
    {
      deleteArmed = 3;
      btnDelete.label = 'TAP AGAIN TO DELETE';
      return;
    }
    deleteArmed = 0;
    btnDelete.label = 'DELETE';
    ModManager.deleteMod(m.dir);
    dirty = true;
    refreshList(0);
    toast.show('Deleted ${m.title}');
    #end
  }

  function scanInbox():Void
  {
    #if sys
    var results:Array<String> = ModManager.scanInbox();
    dirty = true;
    refreshList(0);
    toast.show(results.join('  |  '), results.exists(r -> StringTools.startsWith(r, 'ERROR')));
    #end
  }

  function importWithDialog():Void
  {
    #if (sys && !mobile)
    funkin.util.FileUtil.browseForFile('Import mod (.zip)', [new FileFilter('Zip mod', '*.zip')], function(file)
    {
      var r:String = ModManager.importZip(file.bytes, Path.withoutDirectory(file.fullPath));
      dirty = true;
      refreshList(0);
      toast.show(r, StringTools.startsWith(r, 'ERROR'));
    });
    #end
  }

  function goBack():Void
  {
    if (busy) return;
    busy = true;
    if (!dirty)
    {
      FlxG.switchState(() -> new MainMenuState());
      return;
    }
    toast.show('Applying changes...');
    // Give the toast a frame to show before the (blocking) reload.
    new FlxTimer().start(0.15, function(_)
    {
      PolymodHandler.forceReloadAssets();
      FlxG.switchState(() -> new MainMenuState());
    });
  }

  override function update(elapsed:Float):Void
  {
    super.update(elapsed);
    CarpetTheme.scrollChecker(checker, 96, elapsed, 12);
    if (deleteArmed > 0)
    {
      deleteArmed -= elapsed;
      if (deleteArmed <= 0) btnDelete.label = 'DELETE';
    }
    if (!CTextField.anyFocused && (controls.BACK_P #if android || FlxG.android.justReleased.BACK #end)) goBack();
  }
}
