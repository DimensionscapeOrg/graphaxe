package gx.text.layout;

/**
 * The `LineBox` class represents a single line of laid-out gx.text.
 * It contains references to the `GlyphRun` objects that make up the line
 * and stores information about the line's dimensions and position.
 */
@:forward
abstract LineBox(LineBoxStruct) {    

    public var align(get, never):TextAlign;
    public var isEmpty(get, never):Bool;

    private inline function get_isEmpty():Bool{
        return this.runs.length == 0;
    }
   
    private inline function get_align():TextAlign {
        return if (this.runs.length > 0) this.runs[0].format.__resolvedAlign else LEFT;
    }
    /**
     * Constructor for creating a LineBox instance.
     *
     * @param runs The glyph runs that make up this line.
     * @param width The total width of the line.
     */
    public function new(runs:Array<LayoutRun>, width:Float, fullWidth:Float, startIndex:Int, length:Int, visibleLength:Int, text:String, height:Float, ascent:Float, descent:Float, leading:Float,
        glyphStartIndex:Int, glyphCount:Int, hasExplicitBreak:Bool = false, leftInset:Float = 0.0, rightInset:Float = 0.0, showsBullet:Bool = false) {
        this = new LineBoxStruct(runs, width, fullWidth, startIndex, length, visibleLength, text, height, ascent, descent, leading, glyphStartIndex, glyphCount, hasExplicitBreak,
            leftInset, rightInset, showsBullet);
    }

    /**
     * Sets the position of the line.
     *
     * @param x The x-coordinate of the line.
     * @param y The y-coordinate of the line.
     */
    public inline function setPosition(x:Float, y:Float, baselineY:Float):Void {
        this.x = x;
        this.y = y;
        this.baselineY = baselineY;
    }
}

final class LineBoxStruct {
    public var runs:Array<LayoutRun>;
    public var x:Float;
    public var y:Float;
    public var width:Float;
    public var fullWidth:Float;
    public var startIndex:Int;
    public var length:Int;
    public var visibleLength:Int;
    public var text:String;
    public var height:Float;
    public var ascent:Float;
    public var descent:Float;
    public var leading:Float;
    public var baselineY:Float;
    public var glyphStartIndex:Int;
    public var glyphCount:Int;
    public var hasExplicitBreak:Bool;
    public var leftInset:Float;
    public var rightInset:Float;
    public var showsBullet:Bool;

    public inline function new(runs:Array<LayoutRun>, width:Float, fullWidth:Float, startIndex:Int, length:Int, visibleLength:Int, text:String, height:Float, ascent:Float, descent:Float, leading:Float,
        glyphStartIndex:Int, glyphCount:Int, hasExplicitBreak:Bool, leftInset:Float, rightInset:Float, showsBullet:Bool) {
        this.runs = runs;
        this.x = 0;
        this.y = 0;
        this.width = width;
        this.fullWidth = fullWidth;
        this.startIndex = startIndex;
        this.length = length;
        this.visibleLength = visibleLength;
        this.text = text;
        this.height = height;
        this.ascent = ascent;
        this.descent = descent;
        this.leading = leading;
        this.baselineY = ascent;
        this.glyphStartIndex = glyphStartIndex;
        this.glyphCount = glyphCount;
        this.hasExplicitBreak = hasExplicitBreak;
        this.leftInset = leftInset;
        this.rightInset = rightInset;
        this.showsBullet = showsBullet;
    }
}
