package funkin.carpet.lua;

#if FEATURE_LUA
import funkin.modding.module.Module;
import funkin.modding.events.ScriptEvent;
import funkin.play.PlayState;

/**
 * Module that forwards the game's script events to the loaded Psych Lua scripts.
 */
class PsychLuaModule extends Module
{
  var createdPost:Bool = false;

  public function new()
  {
    super('carpet.psychlua', 500);
  }

  override public function onCreate(event:ScriptEvent):Void
  {
    // Only PlayState runs Lua.
    if (PlayState.instance == null) return;
    createdPost = false;
    var ps:PlayState = PlayState.instance;
    PsychLua.loadForSong(ps.currentSong?.id ?? '', ps.currentStageId);
    PsychLua.callAll('onCreate', []);
  }

  override public function onCountdownStart(event:CountdownScriptEvent):Void
  {
    PsychLua.flushPending();
    if (!createdPost)
    {
      createdPost = true;
      PsychLua.callAll('onCreatePost', []);
    }
    PsychLua.callAll('onCountdownStarted', []);
  }

  override public function onSongStart(event:ScriptEvent):Void
  {
    PsychLua.callAll('onSongStart', []);
  }

  override public function onSongEnd(event:ScriptEvent):Void
  {
    PsychLua.callAll('onEndSong', []);
    PsychLua.clear();
  }

  override public function onUpdate(event:UpdateScriptEvent):Void
  {
    PsychLua.callAll('onUpdate', [event.elapsed]);
  }

  override public function onBeatHit(event:SongTimeScriptEvent):Void
  {
    for (s in PsychLua.scripts)
      s.setGlobal('curBeat', event.beat);
    PsychLua.callAll('onBeatHit', []);
  }

  override public function onStepHit(event:SongTimeScriptEvent):Void
  {
    for (s in PsychLua.scripts)
      s.setGlobal('curStep', event.step);
    PsychLua.callAll('onStepHit', []);
  }

  override public function onNoteHit(event:HitNoteScriptEvent):Void
  {
    var note = event.note;
    var data = note.noteData;
    var fn:String = data.getStrumlineIndex() == 0 ? 'goodNoteHit' : 'opponentNoteHit';
    PsychLua.callAll(fn, [0, data.getDirection(), data.kind ?? '', note.isHoldNote]);
  }

  override public function onNoteMiss(event:NoteScriptEvent):Void
  {
    var data = event.note.noteData;
    PsychLua.callAll('noteMiss', [0, data.getDirection(), data.kind ?? '', event.note.isHoldNote]);
  }
}
#end
