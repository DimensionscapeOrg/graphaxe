package gx.ui;

import gx.display.BitmapData;
import gx.display.Canvas;

/**
 * Named raster source contributed by a theme to its generated skin texture set.
 */
class ThemeSkinSource
{
	/** Optional bitmap factory used when a source should bypass canvas capture entirely. */
	public var bitmapFactory(default, null):Void->BitmapData;
	/** Canvas factory used to rasterize the named skin. */
	public var factory(default, null):Void->Canvas;
	/** Stable entry name used to look the skin up at runtime. */
	public var name(default, null):String;

	public function new(name:String, ?factory:Void->Canvas, ?bitmapFactory:Void->BitmapData)
	{
		this.name = name;
		this.factory = factory;
		this.bitmapFactory = bitmapFactory;
	}

	public static function fromBitmapData(name:String, bitmapFactory:Void->BitmapData):ThemeSkinSource
	{
		return new ThemeSkinSource(name, null, bitmapFactory);
	}
}
