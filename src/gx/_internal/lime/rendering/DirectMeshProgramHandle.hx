package gx._internal.lime.rendering;

import lime.graphics.opengl.GLProgram;
import lime.graphics.opengl.GLUniformLocation;

class DirectMeshProgramHandle extends MeshProgramHandle
{
	public var alphaLocation:Null<GLUniformLocation>;
	public var modelXLocation:Null<GLUniformLocation>;
	public var modelYLocation:Null<GLUniformLocation>;
	public var samplerLocation:Null<GLUniformLocation>;
	public var texturedLocation:Null<GLUniformLocation>;

	public function new(program:GLProgram)
	{
		super(program);
	}
}
