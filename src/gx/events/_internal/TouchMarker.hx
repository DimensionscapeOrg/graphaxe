package gx.events._internal;

import gx.display.Shape;
import gx.display.Sprite;
import gx.math.Point;

@:dox(hide)
class TouchMarker extends Sprite
{
	private var center:Point;
	private var markerA:Sprite;
	private var markerB:Sprite;

	public function new()
	{
		super();
		center = new Point();
		interactive = false;
		markerA = createMarker();
		markerB = createMarker();
		addChild(markerA);
		addChild(markerB);
	}

	public function moveMarker(x:Float, y:Float, withCenter:Bool = false):Void
	{
		if (withCenter)
		{
			center.x += x - markerA.x;
			center.y += y - markerA.y;
		}

		markerA.x = x;
		markerA.y = y;
		markerB.x = 2 * center.x - x;
		markerB.y = 2 * center.y - y;
	}

	public function moveCenter(x:Float, y:Float):Void
	{
		center.setTo(x, y);
		moveMarker(realX, realY);
	}

	public var realX(get, never):Float;
	public var realY(get, never):Float;
	public var mockX(get, never):Float;
	public var mockY(get, never):Float;

	private function get_realX():Float
	{
		return markerA.x;
	}

	private function get_realY():Float
	{
		return markerA.y;
	}

	private function get_mockX():Float
	{
		return markerB.x;
	}

	private function get_mockY():Float
	{
		return markerB.y;
	}

	private function createMarker():Sprite
	{
		var marker = new Sprite();
		marker.interactive = false;

		var shadow = new Shape();
		shadow.interactive = false;
		shadow.beginFill(0x000000, 0.25);
		shadow.drawCircle(0.0, 0.0, 13.5, 32);
		shadow.endFill();
		marker.addChild(shadow);

		var fill = new Shape();
		fill.interactive = false;
		fill.beginFill(0xFFFFFF, 0.22);
		fill.drawCircle(0.0, 0.0, 12.0, 32);
		fill.endFill();
		marker.addChild(fill);

		var core = new Shape();
		core.interactive = false;
		core.beginFill(0xFFFFFF, 0.92);
		core.drawCircle(0.0, 0.0, 10.0, 32);
		core.endFill();
		marker.addChild(core);

		var cutout = new Shape();
		cutout.interactive = false;
		cutout.beginFill(0x081521, 1.0);
		cutout.drawCircle(0.0, 0.0, 8.0, 32);
		cutout.endFill();
		marker.addChild(cutout);

		return marker;
	}
}
