package funkin.ui.title;

import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import funkin.audio.FunkinSound;
import funkin.carpet.ui.CarpetUI.CarpetTheme;
import funkin.ui.mainmenu.MainMenuState;
#if mobile
import funkin.util.TouchUtil;
import funkin.util.SwipeUtil;
#end

/**
 * Carpet Engine title screen:
 * a scrolling green-and-black checkerboard, with the logo in the middle (no girlfriend).
 * Press ENTER / tap to continue.
 */
class TitleState extends MusicBeatState
{
  /**
   * Kept from the original game so other code that reads it still compiles.
   */
  public static var initialized:Bool = false;

  var checker:FlxSprite;
  var logo:FlxSprite;
  var prompt:FlxText;
  var versionText:FlxText;
  var transitioning:Bool = false;
  var tileSize:Int = 96;
  var promptTime:Float = 0;
  var logoBase:Float = 1;
  var bumpTimer:Float = 0;

  override public function create():Void
  {
    super.create();

    if (!initialized || FlxG.sound.music == null)
    {
      FunkinSound.playMusic('freakyMenu', {
        overrideExisting: true,
        restartTrack: false,
        persist: true
      });
    }
    initialized = true;

    persistentUpdate = true;

    // Checkerboard: a bitmap slightly bigger than the screen, scrolled and wrapped every 2 tiles.
    checker = CarpetTheme.makeTiledChecker(tileSize);
    add(checker);

    // The user's logo: a 13-frame Sparrow atlas (logo0000..logo0012), 1280x720 canvas.
    logo = new FlxSprite();
    logo.frames = Paths.getSparrowAtlas('carpet/logo');
    logo.animation.addByPrefix('bump', 'logo', 24, false);
    logo.animation.play('bump', true);
    logo.antialiasing = true;
    logoBase = Math.min(1.0, FlxG.height / logo.frameHeight);
    logo.scale.set(logoBase, logoBase);
    logo.updateHitbox();
    logo.screenCenter();
    logo.scrollFactor.set();
    add(logo);

    prompt = new FlxText(0, FlxG.height * 0.86, FlxG.width, #if mobile 'TAP TO START' #else 'PRESS ENTER' #end, 34);
    prompt.setFormat(CarpetTheme.font(), 34, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
    prompt.borderSize = 3;
    prompt.scrollFactor.set();
    add(prompt);

    versionText = new FlxText(8, FlxG.height - 28, 400, 'Carpet Engine v${Constants.VERSION}', 18);
    versionText.setFormat(CarpetTheme.font(), 18, CarpetTheme.TEXT_DIM, LEFT, OUTLINE, FlxColor.BLACK);
    versionText.scrollFactor.set();
    add(versionText);

    FlxG.camera.fade(FlxColor.BLACK, 0.4, true);
  }

  override function update(elapsed:Float):Void
  {
    super.update(elapsed);

    // Diagonal scroll, wrapping every two tiles so it loops forever.
    CarpetTheme.scrollChecker(checker, tileSize, elapsed);

    promptTime += elapsed;
    // Bump the logo on a fixed 100 BPM pulse (does not depend on the Conductor).
    bumpTimer += elapsed;
    if (bumpTimer >= 0.6)
    {
      bumpTimer -= 0.6;
      logo.animation.play('bump', true);
    }
    prompt.alpha = 0.55 + 0.45 * (0.5 + 0.5 * Math.sin(promptTime * 4));

    #if (desktop || android)
    if (#if android FlxG.android.justReleased.BACK || #end controls.BACK_P)
    {
      openfl.Lib.application.window.close();
    }
    #end

    var pressed:Bool = FlxG.keys.justPressed.ENTER || FlxG.keys.justPressed.SPACE || controls.ACCEPT;
    #if mobile
    pressed = pressed || (TouchUtil.justReleased && !SwipeUtil.justSwipedAny);
    #end
    var gamepad = FlxG.gamepads.lastActive;
    if (gamepad != null && (gamepad.justPressed.START || gamepad.justPressed.ACCEPT)) pressed = true;

    if (pressed && !transitioning)
    {
      transitioning = true;
      FunkinSound.playOnce(Paths.sound('confirmMenu'), 0.7);
      FlxG.camera.flash(FlxColor.WHITE, 0.6);
      FlxTween.tween(logo, {y: logo.y - 40, alpha: 0}, 0.6, {ease: FlxEase.quadIn});
      new FlxTimer().start(0.7, function(_) FlxG.switchState(() -> new MainMenuState()));
    }
  }
}
