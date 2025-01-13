package gx.text;

/**
 * Positioned bitmap-font glyph entry returned from `BitmapFont.arrangeChars`.
 */
class BitmapCharLocation
{
	/** Glyph metadata. */
	public var char:BitmapChar;
	/** Original character index inside the source string. */
	public var index:Int = 0;
	/** Final glyph scale. */
	public var scale:Float = 1.0;
	/** Final x-position. */
	public var x:Float = 0.0;
	/** Final y-position. */
	public var y:Float = 0.0;

	private static var sInstanceLoan:Array<BitmapCharLocation> = [];
	private static var sInstancePool:Array<BitmapCharLocation> = [];
	private static var sVectorLoan:Array<Array<BitmapCharLocation>> = [];
	private static var sVectorPool:Array<Array<BitmapCharLocation>> = [];

	/**
	 * Creates a glyph-location wrapper.
	 *
	 * @param char Glyph metadata.
	 */
	public function new(char:BitmapChar)
	{
		init(char);
	}

	/** @return Pooled glyph-location instance. */
	public static function instanceFromPool(char:BitmapChar):BitmapCharLocation
	{
		var instance = sInstancePool.length > 0 ? sInstancePool.pop() : new BitmapCharLocation(char);
		instance.init(char);
		sInstanceLoan.push(instance);
		return instance;
	}

	/** Returns all loaned glyph-location instances and vectors back to the shared pools. */
	public static function rechargePool():Void
	{
		while (sInstanceLoan.length > 0)
		{
			var instance = sInstanceLoan.pop();
			instance.char = null;
			sInstancePool.push(instance);
		}

		while (sVectorLoan.length > 0)
		{
			var vector = sVectorLoan.pop();
			vector.resize(0);
			sVectorPool.push(vector);
		}
	}

	/** @return Pooled glyph-location vector. */
	public static function vectorFromPool():Array<BitmapCharLocation>
	{
		var vector = sVectorPool.length > 0 ? sVectorPool.pop() : [];
		vector.resize(0);
		sVectorLoan.push(vector);
		return vector;
	}

	private function init(char:BitmapChar):BitmapCharLocation
	{
		this.char = char;
		scale = 1.0;
		x = 0.0;
		y = 0.0;
		index = 0;
		return this;
	}
}
