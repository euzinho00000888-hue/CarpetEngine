package funkin.ui.mainmenu;

import flixel.FlxSprite;
import flixel.addons.transition.FlxTransitionableState;
import flixel.math.FlxMath;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import funkin.audio.FunkinSound;
import funkin.carpet.ui.CarpetUI.CarpetTheme;
import funkin.carpet.ui.CarpetUI.CButton;
import funkin.ui.freeplay.FreeplayState;
import funkin.ui.story.StoryMenuState;
import funkin.ui.title.TitleState;
import funkin.ui.Prompt;

/**
 * One entry of the Carpet Engine main menu.
 */
typedef CarpetMode =
{
  var id:String;
  var label:String;
  var description:String;
  var color:FlxColor;
  var action:Void->Void;
}

/**
 * Carpet Engine main menu.
 *
 * The game modes sit side by side in the vertical middle of the screen.
 * LEFT / RIGHT (or the arrow buttons / a swipe) move between them, ENTER (or a tap) picks one.
 * Two black bars frame the screen: the top one names the selected mode,
 * the bottom one lists every option so you always see where you are.
 */
class MainMenuState extends MusicBeatState
{
  static final BAR_HEIGHT:Int = 96;
  static final CARD_W:Int = 300;
  static final CARD_H:Int = 330;
  static final CARD_GAP:Int = 40;

  static var rememberedIndex:Int = 0;

  var overrideMusic:Bool = false;
  var modes:Array<CarpetMode> = [];
  var selected:Int = 0;
  var locked:Bool = false;

  var checker:FlxSprite;
  var cardBorders:Array<FlxSprite> = [];
  var cardFills:Array<FlxSprite> = [];
  var cardLabels:Array<FlxText> = [];
  var cardNumbers:Array<FlxText> = [];
  var cardX:Array<Float> = [];
  var tabLabels:Array<FlxText> = [];
  var tabMarker:FlxSprite;
  var topTitle:FlxText;
  var topDesc:FlxText;
  var hint:FlxText;

  var swipeStartX:Float = 0;
  var swiping:Bool = false;
  var time:Float = 0;

  public function new(_overrideMusic:Bool = false)
  {
    super();
    overrideMusic = _overrideMusic;
    FlxG.keys.enabled = true;
  }

  function buildModes():Void
  {
    modes = [
      {
        id: 'story',
        label: 'STORY MODE',
        description: 'Play the weeks one after another',
        color: 0xFFE2A400,
        action: openStory
      },
      {
        id: 'freeplay',
        label: 'FREEPLAY',
        description: 'Pick any song, including mod songs',
        color: 0xFF2C9CE0,
        action: openFreeplay
      },
      {
        id: 'mods',
        label: 'MODS',
        description: 'Import, enable, disable and export mods',
        color: 0xFF3DDC57,
        action: () -> startExit(() -> new funkin.carpet.mods.ModsMenuState())
      },
      {
        id: 'editors',
        label: 'EDITORS',
        description: 'Chart, character, player, script and more',
        color: 0xFFB04CE0,
        action: () -> startExit(() -> new funkin.carpet.editors.EditorsMenuState())
      },
      {
        id: 'options',
        label: 'OPTIONS',
        description: 'Controls, preferences and offsets',
        color: 0xFFE0584C,
        action: () -> startExit(() -> new funkin.ui.options.OptionsState())
      },
      {
        id: 'credits',
        label: 'CREDITS',
        description: 'Who made this engine possible',
        color: 0xFF8C8C8C,
        action: () -> startExit(() -> new funkin.ui.credits.CreditsState())
      }
    ];
  }

  override function create():Void
  {
    FlxG.cameras.reset(new funkin.graphics.FunkinCamera('mainMenu'));

    transIn = FlxTransitionableState.defaultTransIn;
    transOut = FlxTransitionableState.defaultTransOut;

    persistentUpdate = true;
    persistentDraw = true;

    if (!overrideMusic) playMenuMusic();

    buildModes();
    selected = Std.int(Math.max(0, Math.min(modes.length - 1, rememberedIndex)));

    // Background: very dim checkerboard so it matches the title screen.
    checker = CarpetTheme.makeTiledChecker(96, 0xFF050805, 0xFF0C1F10);
    add(checker);

    // Cards.
    for (i in 0...modes.length)
    {
      var border:FlxSprite = new FlxSprite().makeGraphic(CARD_W + 12, CARD_H + 12, FlxColor.WHITE);
      border.scrollFactor.set();
      var fill:FlxSprite = new FlxSprite().makeGraphic(CARD_W, CARD_H, FlxColor.WHITE);
      fill.color = modes[i].color;
      fill.scrollFactor.set();

      var num:FlxText = new FlxText(0, 0, CARD_W, '0${i + 1}', 28);
      num.setFormat(CarpetTheme.font(), 28, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
      num.borderSize = 2;
      num.scrollFactor.set();

      var label:FlxText = new FlxText(0, 0, CARD_W - 24, modes[i].label, 44);
      label.setFormat(CarpetTheme.font(), 44, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
      label.borderSize = 3;
      label.scrollFactor.set();

      cardBorders.push(border);
      cardFills.push(fill);
      cardNumbers.push(num);
      cardLabels.push(label);
      cardX.push(FlxG.width / 2);
      add(border);
      add(fill);
      add(num);
      add(label);
    }

    // Black bars.
    var topBar:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, BAR_HEIGHT, FlxColor.BLACK);
    topBar.scrollFactor.set();
    add(topBar);
    var bottomBar:FlxSprite = new FlxSprite(0, FlxG.height - BAR_HEIGHT).makeGraphic(FlxG.width, BAR_HEIGHT, FlxColor.BLACK);
    bottomBar.scrollFactor.set();
    add(bottomBar);

    // Thin green lines on the inner edge of each bar.
    var topLine:FlxSprite = new FlxSprite(0, BAR_HEIGHT - 3).makeGraphic(FlxG.width, 3, FlxColor.WHITE);
    topLine.color = CarpetTheme.GREEN;
    topLine.scrollFactor.set();
    add(topLine);
    var bottomLine:FlxSprite = new FlxSprite(0, FlxG.height - BAR_HEIGHT).makeGraphic(FlxG.width, 3, FlxColor.WHITE);
    bottomLine.color = CarpetTheme.GREEN;
    bottomLine.scrollFactor.set();
    add(bottomLine);

    topTitle = new FlxText(24, 10, FlxG.width - 48, '', 42);
    topTitle.setFormat(CarpetTheme.font(), 42, CarpetTheme.GREEN, LEFT);
    topTitle.scrollFactor.set();
    add(topTitle);
    topDesc = new FlxText(24, 58, FlxG.width - 48, '', 22);
    topDesc.setFormat(CarpetTheme.font(), 22, CarpetTheme.TEXT_DIM, LEFT);
    topDesc.scrollFactor.set();
    add(topDesc);

    // Bottom bar: every option as a "tab".
    tabMarker = new FlxSprite().makeGraphic(10, 4, FlxColor.WHITE);
    tabMarker.color = CarpetTheme.GREEN;
    tabMarker.scrollFactor.set();
    add(tabMarker);
    var totalW:Float = 0;
    for (m in modes)
      totalW += m.label.length * 17 + 36;
    var tx:Float = (FlxG.width - totalW) / 2;
    for (m in modes)
    {
      var w:Float = m.label.length * 17;
      var t:FlxText = new FlxText(tx, FlxG.height - BAR_HEIGHT + 22, w + 4, m.label, 26);
      t.setFormat(CarpetTheme.font(), 26, CarpetTheme.TEXT_DIM, CENTER);
      t.scrollFactor.set();
      tabLabels.push(t);
      add(t);
      tx += w + 36;
    }
    hint = new FlxText(0, FlxG.height - 34, FlxG.width, #if mobile 'TAP / SWIPE' #else '<  >  MOVE      ENTER  SELECT      ESC  BACK' #end, 18);
    hint.setFormat(CarpetTheme.font(), 18, CarpetTheme.TEXT_DIM, CENTER);
    hint.scrollFactor.set();
    add(hint);

    // On-screen arrows for touch and mouse.
    var left:CButton = new CButton(16, FlxG.height / 2 - 40, 64, 80, '<', () -> move(-1), 0xFF1C261C);
    var right:CButton = new CButton(FlxG.width - 80, FlxG.height / 2 - 40, 64, 80, '>', () -> move(1), 0xFF1C261C);
    add(left);
    add(right);

    // Put every card where it belongs before the first frame.
    layout(true, 0);
    refreshTexts();

    FlxG.camera.fade(FlxColor.BLACK, 0.3, true);
    super.create();
  }

  function playMenuMusic():Void
  {
    FunkinSound.playMusic('freakyMenu', {
      overrideExisting: true,
      restartTrack: false,
      persist: true
    });
  }

  function refreshTexts():Void
  {
    topTitle.text = modes[selected].label;
    topDesc.text = modes[selected].description;
    for (i in 0...tabLabels.length)
      tabLabels[i].color = i == selected ? CarpetTheme.GREEN : CarpetTheme.TEXT_DIM;
  }

  /**
   * Places every card horizontally. The selected card sits in the exact center.
   */
  function layout(snap:Bool, elapsed:Float):Void
  {
    var cy:Float = BAR_HEIGHT + (FlxG.height - BAR_HEIGHT * 2 - CARD_H) / 2;
    for (i in 0...modes.length)
    {
      var target:Float = FlxG.width / 2 + (i - selected) * (CARD_W + CARD_GAP) - CARD_W / 2;
      cardX[i] = snap ? target : FlxMath.lerp(cardX[i], target, FlxMath.bound(elapsed * 12, 0, 1));
      var isSel:Bool = i == selected;
      var bob:Float = isSel ? Math.sin(time * 3) * 5 : 0;
      cardFills[i].setPosition(cardX[i], cy + bob);
      cardBorders[i].setPosition(cardX[i] - 6, cy - 6 + bob);
      cardBorders[i].color = isSel ? CarpetTheme.GREEN : 0xFF202020;
      cardFills[i].alpha = isSel ? 1.0 : 0.45;
      cardBorders[i].alpha = isSel ? 1.0 : 0.6;
      cardNumbers[i].setPosition(cardX[i] + 12, cy + 8 + bob);
      cardNumbers[i].alpha = cardFills[i].alpha;
      cardLabels[i].setPosition(cardX[i] + 12, cy + (CARD_H - cardLabels[i].height) / 2 + bob);
      cardLabels[i].alpha = cardFills[i].alpha;
    }
    // Bar marker under the selected tab.
    var t:FlxText = tabLabels[selected];
    tabMarker.setGraphicSize(Std.int(t.fieldWidth), 4);
    tabMarker.updateHitbox();
    tabMarker.setPosition(t.x, FlxG.height - BAR_HEIGHT + 56);
  }

  function move(dir:Int):Void
  {
    if (locked) return;
    selected = (selected + dir + modes.length) % modes.length;
    FunkinSound.playOnce(Paths.sound('scrollMenu'));
    refreshTexts();
  }

  function accept():Void
  {
    if (locked) return;
    locked = true;
    rememberedIndex = selected;
    FunkinSound.playOnce(Paths.sound('confirmMenu'));
    FlxG.camera.flash(0x66FFFFFF, 0.3);
    new FlxTimer().start(0.55, function(_) modes[selected].action());
  }

  override function update(elapsed:Float):Void
  {
    super.update(elapsed);
    time += elapsed;
    CarpetTheme.scrollChecker(checker, 96, elapsed, 12);
    layout(false, elapsed);

    if (FlxG.sound.music != null && FlxG.sound.music.volume < 0.8) FlxG.sound.music.volume += 0.5 * elapsed;

    if (locked) return;

    if (controls.UI_LEFT_P || FlxG.keys.justPressed.LEFT || FlxG.keys.justPressed.A) move(-1);
    if (controls.UI_RIGHT_P || FlxG.keys.justPressed.RIGHT || FlxG.keys.justPressed.D) move(1);
    if (controls.ACCEPT) accept();
    if (controls.BACK_P #if android || FlxG.android.justReleased.BACK #end) goBack();

    // Pointer: tap a card, or swipe sideways. Uses game coordinates (not window pixels),
    // and reads touches directly so it also works on phones.
    var pressed:Bool = FlxG.mouse.justPressed;
    var released:Bool = FlxG.mouse.justReleased;
    var px:Float = FlxG.mouse.x;
    var py:Float = FlxG.mouse.y;
    #if FLX_TOUCH
    for (t in FlxG.touches.list)
    {
      if (t.justPressed)
      {
        pressed = true;
        px = t.x;
        py = t.y;
      }
      else if (t.justReleased)
      {
        released = true;
        px = t.x;
        py = t.y;
      }
    }
    #end

    if (pressed)
    {
      swiping = true;
      swipeStartX = px;
    }
    if (swiping && released)
    {
      swiping = false;
      var dx:Float = px - swipeStartX;
      if (Math.abs(dx) > 80) move(dx < 0 ? 1 : -1);
      else if (py > BAR_HEIGHT && py < FlxG.height - BAR_HEIGHT)
      {
        for (i in 0...modes.length)
        {
          if (px >= cardX[i] && px <= cardX[i] + CARD_W)
          {
            if (i == selected) accept();
            else
            {
              selected = i;
              FunkinSound.playOnce(Paths.sound('scrollMenu'));
              refreshTexts();
            }
            break;
          }
        }
      }
    }
  }

  function startExit(state:flixel.util.typeLimit.NextState):Void
  {
    FlxG.camera.fade(FlxColor.BLACK, 0.25, false, () -> FlxG.switchState(state));
  }

  function openStory():Void
  {
    FlxG.signals.preStateSwitch.addOnce(() ->
    {
      funkin.FunkinMemory.clearFreeplay();
      funkin.FunkinMemory.purgeCache();
    });
    startExit(() -> new StoryMenuState());
  }

  function openFreeplay():Void
  {
    persistentDraw = true;
    persistentUpdate = false;
    FlxTransitionableState.skipNextTransIn = true;
    FlxTransitionableState.skipNextTransOut = true;
    FreeplayState.CUTOUT_WIDTH = funkin.ui.FullScreenScaleMode.gameCutoutSize.x / 1.5;
    openSubState(new FreeplayState({
      character: FreeplayState.rememberedCharacterId
    }));
  }

  /**
   * Kept for compatibility with code that opens prompts over the main menu.
   */
  public function openPrompt(prompt:Prompt, onClose:Void->Void):Void
  {
    locked = true;
    persistentUpdate = false;
    prompt.closeCallback = function()
    {
      if (onClose != null) onClose();
    }
    openSubState(prompt);
  }

  override function closeSubState():Void
  {
    // Freeplay (or a prompt) closed: take control back.
    locked = false;
    super.closeSubState();
  }

  function goBack():Void
  {
    locked = true;
    FunkinSound.playOnce(Paths.sound('cancelMenu'));
    FlxG.switchState(() -> new TitleState());
  }
}
