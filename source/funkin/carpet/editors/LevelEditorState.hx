package funkin.carpet.editors;

import funkin.carpet.editors.EditorKit;
import funkin.carpet.ui.CarpetUI;

/**
 * Week (story level) editor: `data/levels/<id>.json`.
 */
class LevelEditorState extends EditorBase
{
  var fId:CTextField;
  var fName:CTextField;
  var fTitle:CTextField;
  var fSongs:CTextField;
  var fBg:CTextField;
  var tVisible:CToggle;
  var loaded:Dynamic = null;

  public function new()
  {
    super('WEEK EDITOR');
  }

  override function build():Void
  {
    var x:Float = 24;
    var y:Float = 100;
    var step:Float = 66;
    fId = new CTextField(x, y, 560, 'Week id (file name)', 'myweek');
    fName = new CTextField(x, y + step, 560, 'Name shown in the story menu', 'MY WEEK');
    fTitle = new CTextField(x, y + step * 2, 560, 'Title image (under images/)', 'storymenu/titles/myweek');
    fSongs = new CTextField(x, y + step * 3, 560, 'Song ids in order (comma separated)', 'my-song');
    fBg = new CTextField(x, y + step * 4, 270, 'Background color (#RRGGBB)', '#F9CF51');
    tVisible = CToggle.onOff(x + 290, y + step * 4 + 18, 270, 'Visible in story mode', true);
    for (w in [fId, fName, fTitle, fSongs, fBg])
      add(w);
    add(tVisible);
    add(new CButton(x, y + step * 5 + 10, 270, 48, 'SAVE', save));
    add(new CButton(x + 290, y + step * 5 + 10, 270, 48, 'LOAD', load));
    add(CarpetTheme.makeText(640, 110, 600,
      'Tip: song ids are the folder names under data/songs/.\n\nWeeks made here appear in Story Mode after you enable the mod and apply changes in the Mods menu.\n\nThe prop characters of the story screen (bf, gf, opponent) are optional; add them later by editing the JSON.',
      20, CarpetTheme.TEXT_DIM));
  }

  function save():Void
  {
    #if sys
    var id:String = StringTools.trim(fId.text);
    if (id == '')
    {
      toast.show('Give the week an id first.', true);
      return;
    }
    var songs:Array<String> = [for (s in fSongs.text.split(',')) if (StringTools.trim(s) != '') StringTools.trim(s)];
    if (songs.length == 0)
    {
      toast.show('A week needs at least one song.', true);
      return;
    }
    var d:Dynamic = loaded != null ? loaded : {props: []};
    d.version = '1.0.2';
    d.name = fName.text;
    d.titleAsset = fTitle.text;
    d.songs = songs;
    d.visible = tVisible.on;
    d.background = fBg.text;
    writeJson('data/levels/$id.json', d);
    toast.show('Saved data/levels/$id.json');
    #end
  }

  function load():Void
  {
    #if sys
    var id:String = StringTools.trim(fId.text);
    var d:Dynamic = readJson('data/levels/$id.json');
    if (d == null)
    {
      toast.show('No data/levels/$id.json in this mod.', true);
      return;
    }
    loaded = d;
    fName.text = d.name ?? '';
    fTitle.text = d.titleAsset ?? '';
    fSongs.text = (d.songs ?? []).join(',');
    fBg.text = d.background ?? '#F9CF51';
    tVisible.on = d.visible != false;
    toast.show('Loaded $id');
    #end
  }
}
