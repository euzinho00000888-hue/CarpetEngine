package funkin.carpet.mods;

import funkin.modding.PolymodHandler;
import funkin.save.Save;
import funkin.carpet.mods.PsychConverter.ConvertReport;
#if sys
import haxe.Json;
import haxe.io.Bytes;
import haxe.io.BytesInput;
import haxe.io.BytesOutput;
import haxe.io.Path;
import haxe.zip.Entry;
import haxe.zip.Reader;
import haxe.zip.Writer;
import sys.FileSystem;
import sys.io.File;
#end

/**
 * What kind of mod a folder inside `mods/` is.
 */
enum abstract CarpetModKind(String) to String
{
  /** Has a `_polymod_meta.json`: works natively (V-Slice / Carpet format). */
  var Native = 'native';

  /** Looks like a Psych Engine mod and still has to be converted. */
  var Psych = 'psych';

  /** Not recognised. */
  var Unknown = 'unknown';
}

typedef CarpetModInfo =
{
  var dir:String;
  var path:String;
  var title:String;
  var description:String;
  var author:String;
  var version:String;
  var kind:CarpetModKind;
  var enabled:Bool;
}

/**
 * Everything the Mods menu needs: list, enable/disable, import (.zip), export (.zip), delete.
 * Mods live in the `mods/` folder next to the game (on Android: the app's external files folder).
 */
class ModManager
{
  /** Where exported mods are written. */
  public static final EXPORT_DIR:String = 'exports';

  /** Zips dropped here are imported by "Scan inbox" (this is the way to import on phones). */
  public static final INBOX_DIR:String = 'mods_inbox';

  public static var modsRoot(get, never):String;

  static inline function get_modsRoot():String
  {
    return PolymodHandler.MOD_FOLDER;
  }

  /**
   * `null` in the save means "the player never opened the Mods menu": everything is enabled.
   */
  static function enabledList():Null<Array<String>>
  {
    return Save.instance.enabledModDirs.value;
  }

  public static function isEnabled(dir:String):Bool
  {
    var list = enabledList();
    return list == null || list.contains(dir);
  }

  public static function setEnabled(dir:String, enabled:Bool):Void
  {
    var list:Array<String> = enabledList();
    if (list == null) list = [for (m in listMods()) if (m.enabled) m.dir];
    list = list.copy();
    list.remove(dir);
    if (enabled) list.push(dir);
    Save.instance.enabledModDirs.value = list;
  }

  /**
   * Moves a mod up (-1) or down (+1) in the load order. Later mods override earlier ones.
   */
  public static function move(dir:String, delta:Int):Void
  {
    var list:Array<String> = enabledList();
    if (list == null) list = [for (m in listMods()) if (m.enabled) m.dir];
    list = list.copy();
    var i:Int = list.indexOf(dir);
    var j:Int = i + delta;
    if (i < 0 || j < 0 || j >= list.length) return;
    var tmp:String = list[i];
    list[i] = list[j];
    list[j] = tmp;
    Save.instance.enabledModDirs.value = list;
  }

  #if sys
  public static function listMods():Array<CarpetModInfo>
  {
    var result:Array<CarpetModInfo> = [];
    if (!FileSystem.exists(modsRoot)) return result;

    for (name in FileSystem.readDirectory(modsRoot))
    {
      var path:String = Path.join([modsRoot, name]);
      if (!FileSystem.isDirectory(path)) continue; // zipped mods are unpacked on import
      result.push(describe(name, path));
    }
    result.sort((a, b) -> Reflect.compare(a.title.toLowerCase(), b.title.toLowerCase()));

    // Keep the saved load order for enabled mods.
    var order:Null<Array<String>> = enabledList();
    if (order != null)
    {
      result.sort(function(a, b)
      {
        var ia:Int = order.indexOf(a.dir);
        var ib:Int = order.indexOf(b.dir);
        if (ia < 0 && ib < 0) return 0;
        if (ia < 0) return 1;
        if (ib < 0) return -1;
        return ia - ib;
      });
    }
    return result;
  }

  static function describe(dir:String, path:String):CarpetModInfo
  {
    var info:CarpetModInfo = {
      dir: dir,
      path: path,
      title: dir,
      description: '',
      author: '',
      version: '',
      kind: CarpetModKind.Unknown,
      enabled: isEnabled(dir)
    };

    var meta:String = Path.join([path, '_polymod_meta.json']);
    if (FileSystem.exists(meta))
    {
      info.kind = CarpetModKind.Native;
      try
      {
        var j:Dynamic = Json.parse(File.getContent(meta));
        info.title = j.title ?? dir;
        info.description = j.description ?? '';
        info.author = j.author ?? '';
        info.version = j.mod_version ?? '';
      }
      catch (e:Dynamic) {}
    }
    else if (PsychConverter.looksLikePsych(path))
    {
      info.kind = CarpetModKind.Psych;
      var pack:String = Path.join([path, 'pack.json']);
      if (FileSystem.exists(pack))
      {
        try
        {
          var j:Dynamic = Json.parse(File.getContent(pack));
          info.title = j.name ?? dir;
          info.description = j.description ?? '';
        }
        catch (e:Dynamic) {}
      }
    }
    return info;
  }

  // ------------------------------------------------------------------
  // IMPORT
  // ------------------------------------------------------------------

  /**
   * Imports a mod from the bytes of a .zip file.
   * Psych mods are converted automatically.
   * @return A human-readable result line.
   */
  public static function importZip(bytes:Bytes, fileName:String):String
  {
    FileUtilLite.mkdirs(modsRoot);

    var entries:List<Entry>;
    try
    {
      entries = Reader.readZip(new BytesInput(bytes));
    }
    catch (e:Dynamic)
    {
      return 'ERROR: "$fileName" is not a valid zip file.';
    }

    // If every file sits inside one top-level folder, strip it.
    var names:Array<String> = [for (e in entries) e.fileName];
    var prefix:String = commonRoot(names);

    var baseName:String = prefix != '' ? prefix.substr(0, prefix.length - 1) : new Path(fileName).file;
    baseName = sanitize(baseName);
    var target:String = Path.join([modsRoot, baseName]);
    var n:Int = 2;
    while (FileSystem.exists(target))
    {
      target = Path.join([modsRoot, '$baseName-$n']);
      n++;
    }
    FileUtilLite.mkdirs(target);

    var written:Int = 0;
    for (e in entries)
    {
      var rel:String = e.fileName;
      if (prefix != '' && StringTools.startsWith(rel, prefix)) rel = rel.substr(prefix.length);
      if (rel == '' || rel.indexOf('..') >= 0) continue; // never write outside the mod folder
      if (StringTools.endsWith(rel, '/'))
      {
        FileUtilLite.mkdirs(Path.join([target, rel]));
        continue;
      }
      var outPath:String = Path.join([target, rel]);
      FileUtilLite.mkdirs(Path.directory(outPath));
      File.saveBytes(outPath, Reader.unzip(e));
      written++;
    }

    var line:String = 'Imported "${Path.withoutDirectory(target)}" ($written files).';
    if (PsychConverter.looksLikePsych(target) && !FileSystem.exists(Path.join([target, '_polymod_meta.json'])))
    {
      var report:ConvertReport = PsychConverter.convert(target);
      line += ' Psych mod converted: ${report.summary()}';
    }
    else if (!FileSystem.exists(Path.join([target, '_polymod_meta.json'])))
    {
      // Plain asset folder: give it a meta file so Polymod accepts it.
      PsychConverter.writeMeta(target, Path.withoutDirectory(target), '', 'Unknown');
      line += ' (no metadata found, created one)';
    }
    var list = enabledList();
    if (list != null) setEnabled(Path.withoutDirectory(target), true);
    return line;
  }

  /**
   * Imports every .zip found in the inbox folder, then deletes the zips that worked.
   */
  public static function scanInbox():Array<String>
  {
    FileUtilLite.mkdirs(INBOX_DIR);
    var results:Array<String> = [];
    for (f in FileSystem.readDirectory(INBOX_DIR))
    {
      if (!StringTools.endsWith(f.toLowerCase(), '.zip')) continue;
      var p:String = Path.join([INBOX_DIR, f]);
      var r:String = importZip(File.getBytes(p), f);
      results.push(r);
      if (!StringTools.startsWith(r, 'ERROR')) FileSystem.deleteFile(p);
    }
    if (results.length == 0) results.push('Nothing in "$INBOX_DIR". Put .zip mods there first.');
    return results;
  }

  static function commonRoot(names:Array<String>):String
  {
    var root:Null<String> = null;
    for (n in names)
    {
      var i:Int = n.indexOf('/');
      if (i < 0) return ''; // a file at the top level
      var r:String = n.substr(0, i + 1);
      if (root == null) root = r;
      else if (root != r)
        return '';
    }
    return root ?? '';
  }

  static function sanitize(s:String):String
  {
    var out:String = '';
    for (i in 0...s.length)
    {
      var c:String = s.charAt(i);
      out += (~/^[A-Za-z0-9_\-. ]$/.match(c)) ? c : '_';
    }
    return StringTools.trim(out) == '' ? 'mod' : StringTools.trim(out);
  }

  // ------------------------------------------------------------------
  // EXPORT
  // ------------------------------------------------------------------

  /**
   * Zips `mods/<dir>` into `exports/<dir>.zip`.
   * @return The path of the zip, or an `ERROR:` line.
   */
  public static function exportMod(dir:String):String
  {
    var src:String = Path.join([modsRoot, dir]);
    if (!FileSystem.exists(src)) return 'ERROR: mod "$dir" not found.';

    var entries:List<Entry> = new List<Entry>();
    collect(src, '', entries);

    var out:BytesOutput = new BytesOutput();
    new Writer(out).write(entries);

    FileUtilLite.mkdirs(EXPORT_DIR);
    var zipPath:String = Path.join([EXPORT_DIR, '$dir.zip']);
    File.saveBytes(zipPath, out.getBytes());
    return zipPath;
  }

  static function collect(root:String, rel:String, into:List<Entry>):Void
  {
    var here:String = rel == '' ? root : Path.join([root, rel]);
    for (name in FileSystem.readDirectory(here))
    {
      var relPath:String = rel == '' ? name : '$rel/$name';
      var full:String = Path.join([root, relPath]);
      if (FileSystem.isDirectory(full)) collect(root, relPath, into);
      else
      {
        var data:Bytes = File.getBytes(full);
        var e:Entry = {
          fileName: relPath,
          fileSize: data.length,
          fileTime: FileSystem.stat(full).mtime,
          compressed: false,
          dataSize: data.length,
          data: data,
          crc32: haxe.crypto.Crc32.make(data),
          extraFields: null
        };
        haxe.zip.Tools.compress(e, 6);
        into.add(e);
      }
    }
  }

  // ------------------------------------------------------------------
  // DELETE / RELOAD
  // ------------------------------------------------------------------

  public static function deleteMod(dir:String):Void
  {
    FileUtilLite.deleteRecursive(Path.join([modsRoot, dir]));
    var list = enabledList();
    if (list != null)
    {
      list = list.copy();
      list.remove(dir);
      Save.instance.enabledModDirs.value = list;
    }
  }
  #end

  /**
   * Re-reads everything (songs, characters, stages, scripts...) with the current set of enabled mods.
   */
  public static function reload():Void
  {
    PolymodHandler.forceReloadAssets();
  }
}

/**
 * Tiny file helpers (the game's own `FileUtil` is heavier and sandboxed in places).
 */
#if sys
class FileUtilLite
{
  public static function mkdirs(path:String):Void
  {
    if (path == '' || FileSystem.exists(path)) return;
    var parent:String = Path.directory(path);
    if (parent != '' && parent != path) mkdirs(parent);
    FileSystem.createDirectory(path);
  }

  public static function deleteRecursive(path:String):Void
  {
    if (!FileSystem.exists(path)) return;
    if (!FileSystem.isDirectory(path))
    {
      FileSystem.deleteFile(path);
      return;
    }
    for (n in FileSystem.readDirectory(path))
      deleteRecursive(Path.join([path, n]));
    FileSystem.deleteDirectory(path);
  }

  public static function copyFile(from:String, to:String):Void
  {
    mkdirs(Path.directory(to));
    File.copy(from, to);
  }

  public static function copyDir(from:String, to:String):Void
  {
    if (!FileSystem.exists(from)) return;
    mkdirs(to);
    for (n in FileSystem.readDirectory(from))
    {
      var a:String = Path.join([from, n]);
      var b:String = Path.join([to, n]);
      if (FileSystem.isDirectory(a)) copyDir(a, b);
      else
        File.copy(a, b);
    }
  }
}
#end
