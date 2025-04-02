package gx.text.engine;

#if (haxe_ver >= 4.0)
/**
 * Paragraph shaping direction requested by a semantic extension or caller.
 */
enum abstract TextDirectionMode(Int) from Int to Int {
	/** Let the shaper choose direction from the text content. */
	var AUTO = 0;
	/** Force left-to-right shaping for the affected content. */
	var LTR = 1;
	/** Force right-to-left shaping for the affected content. */
	var RTL = 2;
}
#else
/**
 * Paragraph shaping direction requested by a semantic extension or caller.
 */
@:enum abstract TextDirectionMode(Int) from Int to Int {
	/** Let the shaper choose direction from the text content. */
	var AUTO = 0;
	/** Force left-to-right shaping for the affected content. */
	var LTR = 1;
	/** Force right-to-left shaping for the affected content. */
	var RTL = 2;
}
#end
