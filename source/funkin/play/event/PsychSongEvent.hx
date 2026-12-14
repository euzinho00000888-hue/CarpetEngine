package funkin.play.event;

import funkin.data.song.SongData.SongEventData;
import funkin.data.event.SongEventSchema;
import funkin.data.event.SongEventSchema.SongEventFieldType;

/**
 * Carpet Engine: carries a Psych Engine event (name + two string values) from a converted chart.
 * It is handed to the mod's Lua `onEvent(name, value1, value2)` when Lua support is compiled in.
 */
class PsychSongEvent extends SongEvent
{
  public function new()
  {
    super('PsychEvent');
  }

  override public function handleEvent(data:SongEventData):Void
  {
    if (PlayState.instance == null) return;

    var name:String = data.getString('name') ?? '';
    var value1:String = data.getString('value1') ?? '';
    var value2:String = data.getString('value2') ?? '';

    funkin.carpet.lua.PsychLua.triggerEvent(name, value1, value2);
  }

  override public function getTitle():String
  {
    return 'Psych Event';
  }

  override public function getEventSchema():SongEventSchema
  {
    return new SongEventSchema([
      {
        name: 'name',
        title: 'Event name',
        type: SongEventFieldType.STRING,
        defaultValue: ''
      },
      {
        name: 'value1',
        title: 'Value 1',
        type: SongEventFieldType.STRING,
        defaultValue: ''
      },
      {
        name: 'value2',
        title: 'Value 2',
        type: SongEventFieldType.STRING,
        defaultValue: ''
      }
    ]);
  }
}
