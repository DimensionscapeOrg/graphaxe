package gx.text;

/**
 * Minimal selector-to-style map used by `RichTextField.htmlText`.
 */
class StyleSheet
{
	private var _styles:Map<String, Dynamic>;

	/** Sorted selector names currently stored in the style sheet. */
	public var styleNames(get, never):Array<String>;

	/** Creates an empty style sheet. */
	public function new()
	{
		_styles = new Map();
	}

	/** Removes all selector styles. */
	public function clear():Void
	{
		_styles = new Map();
	}

	/**
	 * Returns the stored style for a selector.
	 *
	 * @param selector CSS-like selector name.
	 * @return Stored style object, or `null`.
	 */
	public function getStyle(selector:String):Dynamic
	{
		return selector == null ? null : _styles.get(selector);
	}

	/**
	 * Adds, replaces, or removes a selector style.
	 *
	 * @param selector CSS-like selector name.
	 * @param style Style object, or `null` to remove the selector.
	 */
	public function setStyle(selector:String, style:Dynamic):Void
	{
		if (selector == null || selector == "") return;
		if (style == null) _styles.remove(selector);
		else _styles.set(selector, style);
	}

	private function get_styleNames():Array<String>
	{
		var names:Array<String> = [];
		for (name in _styles.keys()) names.push(name);
		names.sort(Reflect.compare);
		return names;
	}
}
