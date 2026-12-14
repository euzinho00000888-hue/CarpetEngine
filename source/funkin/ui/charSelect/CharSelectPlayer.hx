package funkin.ui.charSelect;

import funkin.graphics.FunkinSprite;
import funkin.modding.IScriptedClass.IBPMSyncedScriptedClass;
import funkin.modding.events.ScriptEvent;

@:nullSafety
class CharSelectPlayer extends FunkinSprite implements IBPMSyncedScriptedClass
{
  static final DEFAULT_PATH = "charSelect/bfChill";

  var initialX:Float = 0;
  var initialY:Float = 0;
  var currentBFPath:Null<String>;

  public function new(x:Float, y:Float)
  {
    initialX = x;
    initialY = y;

    super(x, y);

    loadTextureAtlas(DEFAULT_PATH, {
      applyStageMatrix: true,
      swfMode: true
    });

    anim.onFinish.add(function(animLabel:String)
    {
      switch (animLabel)
      {
        case "slidein":
          if (hasAnimation("slidein idle point"))
          {
            anim.play("slidein idle point", true);
          }
          else
          {
            anim.play("idle", true);
            anim.curAnim.looped = true;
          }
        case "deselect":
          anim.play("deselect loop start", true);
        case "slidein idle point", "cannot select Label", "unlock":
          anim.play("idle", true);
        case "idle":
          // TODO: once char select data is refactored, add a `shouldBop` field or something IDK
          if (currentBFPath != null)
          {
            if (currentBFPath.endsWith("locked"))
            {
              anim.curAnim.looped = true;
            }
          }
      }
    });
  }

  public function onStepHit(event:SongTimeScriptEvent):Void
  {
  }

  public function onBeatHit(event:SongTimeScriptEvent):Void
  {
    // TODO: There's a minor visual bug where there's a little stutter.
    // This happens because the animation is getting restarted while it's already playing.
    // I tried make this not interrupt an existing idle,
    // but isAnimationFinished() and isLoopComplete() both don't work! What the hell?
    // danceEvery isn't necessary if that gets fixed.
    //
    if (getCurrentAnimation() == "idle" && isAnimationFinished())
    {
      anim.play("idle", true);
    }
  };

  /**
   * Animation names that the character select screen plays on the player sprite.
   */
  static final CARPET_REQUIRED_ANIMS:Array<String> = [
    "slidein",
    "slidein idle point",
    "idle",
    "select",
    "deselect",
    "deselect loop start",
    "cannot select Label",
    "unlock",
    "death",
    "slideout"
  ];

  /**
   * Carpet Engine: loads a Sparrow (PNG + XML) sheet as the select-screen sprite.
   * @return `true` if the sheet was loaded.
   */
  @:nullSafety(Off)
  function loadSparrowSprite(data:funkin.data.freeplay.player.PlayerData.PlayerCharSelectSpriteData, playSlideAnim:Bool):Bool
  {
    if (data.assetPath == null) return false;

    var sheet = Paths.getSparrowAtlas(data.assetPath);
    if (sheet == null)
    {
      trace('Failed to load Sparrow sheet for character select: ${data.assetPath}');
      return false;
    }
    frames = sheet;

    var idleAnim:Null<funkin.data.animation.AnimationData> = null;
    var added:Array<String> = [];
    for (a in data.animations)
    {
      var fps:Int = a.frameRate ?? 24;
      var looped:Bool = a.looped;
      if (a.frameIndices != null && a.frameIndices.length > 0) animation.addByIndices(a.name, a.prefix, a.frameIndices, '', fps, looped);
      else
        animation.addByPrefix(a.name, a.prefix, fps, looped);
      added.push(a.name);
      if (a.name == 'idle') idleAnim = a;
    }

    if (idleAnim == null)
    {
      trace('Character select sprite for Sparrow sheet ${data.assetPath} has no "idle" animation!');
      return false;
    }

    // Anything the select screen expects but the sheet does not provide falls back to idle,
    // so the screen never touches a missing animation.
    for (name in CARPET_REQUIRED_ANIMS)
    {
      if (added.contains(name)) continue;
      animation.addByPrefix(name, idleAnim.prefix, idleAnim.frameRate ?? 24, false);
    }

    scale.set(data.scale, data.scale);
    updateHitbox();
    offset.set(-(data.offsets[0] ?? 0), -(data.offsets[1] ?? 0));

    anim.play(playSlideAnim ? "slidein" : "idle", true);
    return true;
  }

  public function switchChar(str:String, playSlideAnim:Bool = true):Void
  {
    var spriteData = funkin.data.freeplay.player.PlayerRegistry.instance.fetchEntry(str)?.getCharSelectSprite();
    if (spriteData != null && spriteData.renderType == 'sparrow')
    {
      if (loadSparrowSprite(spriteData, playSlideAnim)) return;
    }

    var texture:Null<animate.FlxAnimateFrames> = CharSelectAtlasHandler.loadAtlas('charSelect/${str}Chill');

    if (texture != null)
    {
      frames = texture;
    }
    else
    {
      trace('Failed to load character atlas for ${str}');
      return;
    }

    final animName:String = playSlideAnim ? "slidein" : "idle";
    anim.play(animName, true);

    updateHitbox();
  }

  public function onScriptEvent(event:ScriptEvent):Void
  {
  };

  public function onCreate(event:ScriptEvent):Void
  {
  };

  public function onDestroy(event:ScriptEvent):Void
  {
  };

  public function onUpdate(event:UpdateScriptEvent):Void
  {
  };
}
