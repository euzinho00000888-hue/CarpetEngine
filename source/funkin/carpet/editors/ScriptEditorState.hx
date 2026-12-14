package funkin.carpet.editors;

import funkin.carpet.editors.EditorKit;
import funkin.carpet.ui.CarpetUI;
#if sys
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
#end

/**
 * Haxe script editor for the mod's `scripts/` folder (.hxc scripted classes, .hscript, plus .lua).
 * CHECK parses the code with the same HScript parser the game uses and jumps to the first error.
 */
class ScriptEditorState extends EditorBase
{
  var files:CList;
  var area:CTextArea;
  var fNew:CTextField;
  var tTemplate:CToggle;
  var status:flixel.text.FlxText;
  var paths:Array<String> = [];
  var currentRel:Null<String> = null;
  var dirty:Bool = false;

  static final TEMPLATES:Array<String> = ['Module', 'Song', 'Stage', 'Character', 'Empty'];

  public function new()
  {
    super('SCRIPT EDITOR  (Haxe / HScript)');
  }

  override function build():Void
  {
    files = new CList(24, 80, 250, 300, 28);
    files.onSelect = (i) -> openIndex(i);
    add(files);

    fNew = new CTextField(24, 392, 250, 'New script name', 'MyScript');
    tTemplate = new CToggle(24, 454, 250, 'Template', TEMPLATES, 0);
    add(fNew);
    add(tTemplate);
    add(new CButton(24, 498, 250, 40, 'CREATE', createFile));
    add(new CButton(24, 548, 120, 40, 'REFRESH', refreshFiles));
    add(new CButton(154, 548, 120, 40, 'SAVE', save));
    add(new CButton(24, 598, 250, 40, 'CHECK SYNTAX', check));

    area = new CTextArea(290, 80, FlxG.width - 290 - 24, FlxG.height - 80 - 60, 18);
    area.onChange = () -> dirty = true;
    add(area);

    status = CarpetTheme.makeText(290, FlxG.height - 50, FlxG.width - 320, 'Pick a script on the left, or create one.', 18, CarpetTheme.TEXT_DIM);
    add(status);
    refreshFiles();
  }

  function refreshFiles():Void
  {
    #if sys
    paths = [];
    var root:String = Path.join([modPath(), 'scripts']);
    scan(root, '');
    files.items = paths.copy();
    #end
  }

  #if sys
  function scan(root:String, rel:String):Void
  {
    var here:String = rel == '' ? root : Path.join([root, rel]);
    if (!FileSystem.exists(here)) return;
    for (n in FileSystem.readDirectory(here))
    {
      var r:String = rel == '' ? n : '$rel/$n';
      if (FileSystem.isDirectory(Path.join([root, r]))) scan(root, r);
      else
      {
        var l:String = n.toLowerCase();
        if (StringTools.endsWith(l, '.hxc') || StringTools.endsWith(l, '.hx') || StringTools.endsWith(l, '.hscript') || StringTools.endsWith(l, '.lua')) paths.push(r);
      }
    }
  }
  #end

  function openIndex(i:Int):Void
  {
    #if sys
    if (i < 0 || i >= paths.length) return;
    if (dirty && currentRel != null) save();
    currentRel = paths[i];
    var s:Null<String> = readFile('scripts/' + currentRel);
    area.text = s ?? '';
    dirty = false;
    status.text = 'Editing scripts/$currentRel';
    status.color = CarpetTheme.TEXT_DIM;
    #end
  }

  function save():Void
  {
    #if sys
    if (currentRel == null)
    {
      toast.show('Nothing open.', true);
      return;
    }
    writeFile('scripts/' + currentRel, area.text);
    dirty = false;
    toast.show('Saved scripts/$currentRel');
    #end
  }

  function createFile():Void
  {
    #if sys
    var name:String = StringTools.trim(fNew.text);
    if (name == '')
    {
      toast.show('Type a name first.', true);
      return;
    }
    var isLua:Bool = false;
    var clean:String = ~/[^A-Za-z0-9_]/g.replace(name, '_');
    var rel:String = clean + '.hxc';
    if (readFile('scripts/' + rel) != null)
    {
      toast.show('scripts/$rel already exists.', true);
      return;
    }
    writeFile('scripts/' + rel, template(TEMPLATES[tTemplate.value], clean));
    refreshFiles();
    var idx:Int = paths.indexOf(rel);
    if (idx >= 0)
    {
      files.selected = idx;
      openIndex(idx);
    }
    toast.show('Created scripts/$rel');
    #end
  }

  function template(kind:String, cls:String):String
  {
    var id:String = cls.toLowerCase();
    switch (kind)
    {
      case 'Module':
        return 'import funkin.modding.module.Module;\nimport funkin.modding.events.ScriptEvent;\n\n'
          + 'class $cls extends Module\n{\n  public function new()\n  {\n    super(\'$id\', 1000);\n  }\n\n'
          + '  public override function onCreate(event:ScriptEvent):Void\n  {\n    super.onCreate(event);\n    trace(\'$cls ready\');\n  }\n\n'
          + '  public override function onUpdate(event:UpdateScriptEvent):Void\n  {\n    super.onUpdate(event);\n  }\n}\n';
      case 'Song':
        return 'import funkin.play.song.Song;\nimport funkin.modding.events.ScriptEvent;\n\n'
          + 'class $cls extends Song\n{\n  public function new()\n  {\n    super(\'$id\');\n  }\n\n'
          + '  public override function onCreate(event:ScriptEvent):Void\n  {\n    super.onCreate(event);\n  }\n\n'
          + '  public override function onBeatHit(event:SongTimeScriptEvent):Void\n  {\n    super.onBeatHit(event);\n  }\n}\n';
      case 'Stage':
        return 'import funkin.play.stage.Stage;\nimport funkin.modding.events.ScriptEvent;\n\n'
          + 'class $cls extends Stage\n{\n  public function new()\n  {\n    super(\'$id\');\n  }\n\n'
          + '  public override function onCreate(event:ScriptEvent):Void\n  {\n    super.onCreate(event);\n  }\n}\n';
      case 'Character':
        return 'import funkin.play.character.SparrowCharacter;\nimport funkin.modding.events.ScriptEvent;\n\n'
          + 'class $cls extends SparrowCharacter\n{\n  public function new()\n  {\n    super(\'$id\');\n  }\n\n'
          + '  public override function onCreate(event:ScriptEvent):Void\n  {\n    super.onCreate(event);\n  }\n}\n';
      default:
        return '// $cls\n';
    }
  }

  function check():Void
  {
    #if sys
    if (currentRel == null)
    {
      toast.show('Nothing open.', true);
      return;
    }
    if (StringTools.endsWith(currentRel.toLowerCase(), '.lua'))
    {
      toast.show('Syntax check is only available for Haxe scripts.', true);
      return;
    }
    var parser = new polymod.hscript._internal.Parser();
    parser.allowTypes = true;
    parser.allowMetadata = true;
    parser.allowJSON = true;
    try
    {
      parser.parseModule(area.text, currentRel);
      area.errorLine = -1;
      area.refresh();
      status.text = 'Syntax OK';
      status.color = CarpetTheme.GREEN;
      toast.show('No syntax errors found.');
    }
    catch (e:Dynamic)
    {
      var msg:String = Std.string(e);
      // hscript errors look like "file:LINE: message".
      var re = ~/:(\d+):/;
      if (re.match(msg))
      {
        var line:Int = Std.parseInt(re.matched(1)) ?? 1;
        area.errorLine = line - 1;
        area.goToLine(line - 1);
      }
      status.text = msg;
      status.color = CarpetTheme.DANGER;
      toast.show('Syntax error — see the red line.', true);
    }
    #end
  }

  override function goBack():Void
  {
    #if sys
    if (dirty && currentRel != null) save();
    #end
    super.goBack();
  }

  override function update(elapsed:Float):Void
  {
    super.update(elapsed);
    if (!CTextField.anyFocused && FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.S) save();
  }
}
