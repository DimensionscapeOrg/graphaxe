package gx._internal.lime.rendering;

import lime.graphics.opengl.GLProgram;
import lime.graphics.opengl.GLUniformLocation;

class DistanceFieldProgramHandle extends MeshProgramHandle
{
	public var sourceSampling:Bool = false;
	public var sampleBoundsLocation:Int = -1;
	public var sampleScaleLocation:Int = -1;
	public var dfAlphaLocation:GLUniformLocation;
	public var dfOuterAlphaEndLocation:GLUniformLocation;
	public var dfOuterAlphaStartLocation:GLUniformLocation;
	public var dfOuterColorLocation:GLUniformLocation;
	public var dfOuterThresholdLocation:GLUniformLocation;
	public var dfScaleLocation:GLUniformLocation;
	public var dfShadowOffsetLocation:GLUniformLocation;
	public var dfSoftnessLocation:GLUniformLocation;
	public var dfThresholdLocation:GLUniformLocation;
	public var samplerLocation:Null<GLUniformLocation>;

	public function new(program:GLProgram)
	{
		super(program);
	}
}
