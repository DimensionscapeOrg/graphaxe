package gx.text._internal;

/** A system font file's first face, known by its name and style, and loaded the first time it's asked for. */
@:dox(hide)
class SystemFontFace
{
	public final path:String;

	/** As `gx.text.Font.fontName` will be once it's loaded. */
	public final fontName:String;

	/** As `gx.text.Font.fontStyle` will be once it's loaded. */
	public final fontStyle:String;

	/** The face, once loaded. */
	public var font:Null<gx.text.Font>;

	/** Whether it failed to load, so that it isn't tried again. */
	public var unloadable:Bool = false;

	public function new(path:String, fontName:String, fontStyle:String)
	{
		this.path = path;
		this.fontName = fontName;
		this.fontStyle = fontStyle;
	}
}
