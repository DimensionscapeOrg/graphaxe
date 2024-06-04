package gx._internal.lime.rendering;

import haxe.ds.StringMap;
import lime.graphics.opengl.GLProgram;
import lime.graphics.opengl.GLUniformLocation;

class FilterProgramHandle
{
	public var cachedLocations(default, null):StringMap<GLUniformLocation>;
	public var colorLocation:Int = -1;
	public var colorUniformLocation:Null<GLUniformLocation>;
	public var localRectLocation:Null<GLUniformLocation>;
	public var modelXLocation:Null<GLUniformLocation>;
	public var modelYLocation:Null<GLUniformLocation>;
	public var positionLocation:Int = -1;
	public var program(default, null):GLProgram;
	public var samplerLocation:GLUniformLocation;
	public var texCoordLocation:Int = -1;
	public var texturePmaLocation:GLUniformLocation;
	public var usesUnitQuadVertex:Bool = false;
	public var uvRectLocation:Null<GLUniformLocation>;
	public var viewSizeLocation:GLUniformLocation;

	public function new(program:GLProgram)
	{
		this.program = program;
		cachedLocations = new StringMap();
	}
}
