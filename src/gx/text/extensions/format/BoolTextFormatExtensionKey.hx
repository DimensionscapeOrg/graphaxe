package gx.text.extensions.format;

/** Convenience key for boolean `RichTextFormat` extension values. */
class BoolTextFormatExtensionKey extends TextFormatExtensionKey {
	/** Creates a boolean extension key. */
	public function new(id:String, affectsLayout:Bool = false, affectsShape:Bool = false, affectsVisual:Bool = true) {
		super(id, affectsLayout, affectsShape, affectsVisual);
	}

	override public function valueToCacheKey(value:Dynamic):String {
		if (value == null) {
			return "";
		}

		return value == true ? "1" : "0";
	}
}
