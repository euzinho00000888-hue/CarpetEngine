package funkin.carpet.editors;

import funkin.carpet.editors.EditorKit;
import funkin.carpet.ui.CarpetUI;
import funkin.carpet.mods.PsychConverter;

/**
 * Mod info editor: creates a mod folder and edits its `_polymod_meta.json`.
 */
class ModInfoEditorState extends EditorBase
{
  var fTitle:CTextField;
  var fDesc:CTextField;
  var fAuthor:CTextField;
  var fVersion:CTextField;
  var fLicense:CTextField;

  public function new()
  {
    super('MOD INFO EDITOR');
  }

  override function build():Void
  {
    var x:Float = 24;
    var y:Float = 100;
    var step:Float = 66;
    fTitle = new CTextField(x, y, 560, 'Title', 'My Mod');
    fDesc = new CTextField(x, y + step, 560, 'Description', 'What this mod adds.');
    fAuthor = new CTextField(x, y + step * 2, 560, 'Author', 'Me');
    fVersion = new CTextField(x, y + step * 3, 270, 'Mod version', '1.0.0');
    fLicense = new CTextField(x + 290, y + step * 3, 270, 'License', 'All Rights Reserved');
    for (w in [fTitle, fDesc, fAuthor, fVersion, fLicense])
      add(w);
    add(new CButton(x, y + step * 4 + 10, 270, 48, 'SAVE / CREATE MOD', save));
    add(new CButton(x + 290, y + step * 4 + 10, 270, 48, 'LOAD', load));
    add(CarpetTheme.makeText(640, 110, 600,
      'The "Target mod folder" (top right) is the folder inside mods/.\n\nSAVE creates it if it does not exist, with the folders the other editors use.\n\nEnable it in the Mods menu to play it.',
      20, CarpetTheme.TEXT_DIM));
  }

  function save():Void
  {
    #if sys
    ensureMod();
    var meta:Dynamic = {
      title: fTitle.text,
      description: fDesc.text,
      author: fAuthor.text,
      api_version: PsychConverter.API_VERSION,
      mod_version: fVersion.text,
      license: fLicense.text
    };
    writeJson('_polymod_meta.json', meta);
    toast.show('Saved _polymod_meta.json');
    #end
  }

  function load():Void
  {
    #if sys
    var d:Dynamic = readJson('_polymod_meta.json');
    if (d == null)
    {
      toast.show('This folder has no _polymod_meta.json yet.', true);
      return;
    }
    fTitle.text = d.title ?? '';
    fDesc.text = d.description ?? '';
    fAuthor.text = d.author ?? '';
    fVersion.text = d.mod_version ?? '1.0.0';
    fLicense.text = d.license ?? '';
    toast.show('Loaded');
    #end
  }
}
