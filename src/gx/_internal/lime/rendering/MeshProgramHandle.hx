package gx._internal.lime.rendering;

import lime.graphics.opengl.GLProgram;
import lime.graphics.opengl.GLUniformLocation;

class MeshProgramHandle
{
	public var arraySamplerLocation:Null<GLUniformLocation>;
	public var colorLocation:Int = -1;
	public var maskModeLocation:GLUniformLocation;
	public var positionLocation:Int = -1;
	public var program(default, null):GLProgram;
	public var samplerLocations(default, null):Array<GLUniformLocation>;
	/** Built-in sampler uniform cache; external state invalidation changes its revision. */
	public var samplerStateRevision:Int = -1;
	public var activeSamplerCount:Int = 0;
	public var selectorLocation:Int = -1;
	public var secondarySelectorLocation:Int = -1;
	public var texCoordLocation:Int = -1;
	public var texturePmaLocation:Null<GLUniformLocation>;
	public var texturePmaLocations(default, null):Array<GLUniformLocation>;
	public var viewSizeLocation:GLUniformLocation;

	public function new(program:GLProgram)
	{
		this.program = program;
		samplerLocations = [];
		texturePmaLocations = [];
	}
}
