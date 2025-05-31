package gx.text.extensions.format;

/** Convenience key for integer `RichTextFormat` extension values. */
class IntTextFormatExtensionKey extends TextFormatExtensionKey {
	/** Creates an integer extension key. */
	public function new(id:String, affectsLayout:Bool = false, affectsShape:Bool = false, affectsVisual:Bool = true) {
		super(id, affectsLayout, affectsShape, affectsVisual);
	}

	override public function valuesEqual(left:Dynamic, right:Dynamic):Bool {
		return cast(left, Int) == cast(right, Int);
	}

	override public function valueToCacheKey(value:Dynamic):String {
		return value == null ? "" : Std.string(cast(value, Int));
	}
}
