package;

import StringTools;
import gx.display.Quad;
import gx.display.Sprite;
import gx.events.EnterFrameEvent;
import gx.events.Event;
import gx.text.TextField;
import gx.text.TextFieldType;
import gx.text.TextFormat;
import gx.ui.Button;
import gx.ui.CheckBox;
import gx.utils.Align;

class Main extends Sprite
{
	private static inline final STAGE_WIDTH:Float = 1280.0;
	private static inline final STAGE_HEIGHT:Float = 720.0;

	private var accent:Quad;
	private var pulseCheck:CheckBox;
	private var statusField:TextField;
	private var nameField:TextField;
	private var launchCount:Int = 0;
	private var time:Float = 0.0;

	public function new()
	{
		super();
		addEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
	}

	private function onAddedToStage(_):Void
	{
		removeEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		build();
		addEventListener(Event.ENTER_FRAME, onEnterFrame);
	}

	private function build():Void
	{
		var background = new Quad(STAGE_WIDTH, STAGE_HEIGHT, 0x0A1119);
		addChild(background);

		var cardShadow = new Quad(492.0, 458.0, 0x05080C);
		cardShadow.x = 402.0;
		cardShadow.y = 136.0;
		cardShadow.alpha = 0.5;
		addChild(cardShadow);

		var card = new Quad(484.0, 450.0, 0x11202C);
		card.x = 398.0;
		card.y = 132.0;
		addChild(card);

		var accentRail = new Quad(12.0, 450.0, 0x61D39C);
		accentRail.x = card.x;
		accentRail.y = card.y;
		addChild(accentRail);

		accent = new Quad(112.0, 112.0, 0x7FD0FF);
		accent.pivotX = accent.width * 0.5;
		accent.pivotY = accent.height * 0.5;
		accent.x = 742.0;
		accent.y = 278.0;
		addChild(accent);

		var title = new TextField(420.0, 34.0, "Graphaxe Minimal", new TextFormat("", 28, 0xF4FBFF, Align.LEFT, Align.CENTER));
		title.x = 440.0;
		title.y = 168.0;
		addChild(title);

		var subtitle = new TextField(360.0, 46.0,
			"A tiny starter sample with display objects, text, input, events, and themed UI controls.",
			new TextFormat("", 15, 0xA8C4D7, Align.LEFT, Align.TOP));
		subtitle.x = 440.0;
		subtitle.y = 208.0;
		subtitle.wordWrap = true;
		addChild(subtitle);

		var nameLabel = new TextField(300.0, 20.0, "Pilot name", new TextFormat("", 13, 0xD9ECF8, Align.LEFT, Align.CENTER));
		nameLabel.x = 440.0;
		nameLabel.y = 284.0;
		addChild(nameLabel);

		var inputBacking = new Quad(300.0, 48.0, 0x0D1821);
		inputBacking.x = 440.0;
		inputBacking.y = 308.0;
		addChild(inputBacking);

		nameField = new TextField(300.0, 48.0, "Graphaxe pilot", new TextFormat("", 18, 0xF4FBFF, Align.LEFT, Align.CENTER));
		nameField.x = 440.0;
		nameField.y = 308.0;
		nameField.type = TextFieldType.INPUT;
		nameField.selectable = true;
		nameField.border = true;
		nameField.padding = 12.0;
		addChild(nameField);

		pulseCheck = new CheckBox();
		pulseCheck.text = "Pulse accent block";
		pulseCheck.selected = true;
		pulseCheck.x = 440.0;
		pulseCheck.y = 372.0;
		addChild(pulseCheck);

		// The default theme styles labels for light surfaces. Restyle after addChild,
		// which applies the theme, so the label stays readable on this dark panel.
		var checkFormat = pulseCheck.textFormat.clone();
		checkFormat.color = 0xD9ECF8;
		pulseCheck.textFormat = checkFormat;

		var launchButton = new Button("Launch");
		launchButton.setSize(142.0, 38.0);
		launchButton.x = 440.0;
		launchButton.y = 422.0;
		launchButton.addEventListener(Event.TRIGGERED, onLaunchTriggered);
		addChild(launchButton);

		var resetButton = new Button("Reset");
		resetButton.setSize(142.0, 38.0);
		resetButton.x = 598.0;
		resetButton.y = 422.0;
		resetButton.addEventListener(Event.TRIGGERED, onResetTriggered);
		addChild(resetButton);

		statusField = new TextField(324.0, 86.0,
			"Click Launch to prove the event loop, UI controls, and live scene updates are all working together.",
			new TextFormat("", 16, 0xE6F5FF, Align.LEFT, Align.TOP));
		statusField.x = 440.0;
		statusField.y = 480.0;
		statusField.wordWrap = true;
		addChild(statusField);
	}

	private function onLaunchTriggered(_):Void
	{
		launchCount++;
		accent.color = switch (launchCount % 4)
		{
			case 1: 0x7FD0FF;
			case 2: 0x6FE6B0;
			case 3: 0xFFD47A;
			default: 0xFF8F8F;
		};
		statusField.text = "Hello, " + resolvePilotName() + ". Launch count: " + launchCount + ". Draw calls: " + runtime.getDrawCallCount() + ".";
	}

	private function onResetTriggered(_):Void
	{
		launchCount = 0;
		time = 0.0;
		accent.color = 0x7FD0FF;
		accent.scaleX = 1.0;
		accent.scaleY = 1.0;
		statusField.text = "Reset. Update the pilot name, then click Launch again.";
	}

	private function onEnterFrame(event:Event):Void
	{
		var enterFrame:EnterFrameEvent = cast event;
		time += enterFrame.passedTime;
		if (pulseCheck != null && pulseCheck.selected)
		{
			var scale = 1.0 + Math.sin(time * 2.2) * 0.08;
			accent.scaleX = scale;
			accent.scaleY = scale;
			accent.rotation = Math.sin(time * 1.6) * 0.08;
		}
		else
		{
			accent.scaleX += (1.0 - accent.scaleX) * Math.min(1.0, enterFrame.passedTime * 8.0);
			accent.scaleY += (1.0 - accent.scaleY) * Math.min(1.0, enterFrame.passedTime * 8.0);
			accent.rotation += (0.0 - accent.rotation) * Math.min(1.0, enterFrame.passedTime * 8.0);
		}
	}

	private function resolvePilotName():String
	{
		var value = nameField != null ? StringTools.trim(nameField.text) : "";
		return value != "" ? value : "pilot";
	}
}
