package gx._internal.lime.rendering;

import lime.graphics.opengl.GLProgram;
import lime.graphics.opengl.GLUniformLocation;

class ParticleProgramHandle extends MeshProgramHandle
{
	public var instanceBasisLocation:Int = -1;
	public var instanceColorLocation:Int = -1;
	public var instanceLocalRectLocation:Int = -1;
	public var instanceTranslateSelectorLocation:Int = -1;
	public var instanceUvRectLocation:Int = -1;
	public var samplerLocation:Null<GLUniformLocation>;

	public function new(program:GLProgram)
	{
		super(program);
	}
}
