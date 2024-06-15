package gx._internal.lime.rendering;

import haxe.ds.StringMap;
import lime.graphics.opengl.GLProgram;
import lime.graphics.opengl.GLUniformLocation;

class ShaderMaterialProgramHandle extends MeshProgramHandle
{
	public var cachedAttributeLocations(default, null):StringMap<Int>;
	public var cachedLocations(default, null):StringMap<GLUniformLocation>;
	public var samplerLocation:Null<GLUniformLocation>;

	public function new(program:GLProgram)
	{
		super(program);
		cachedAttributeLocations = new StringMap();
		cachedLocations = new StringMap();
	}
}
