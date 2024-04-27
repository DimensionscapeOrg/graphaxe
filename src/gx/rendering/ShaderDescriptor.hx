package gx.rendering;

/**
 * Backend-neutral shader/material description used by renderer backends to derive
 * concrete pipeline state without runtime reflection.
 */
@:dox(hide)
class ShaderDescriptor
{
	public var fragmentSource(default, null):String;
	public var key(default, null):String;
	public var usesTexture(default, null):Bool;
	public var usesVertexColor(default, null):Bool;
	public var vertexSource(default, null):String;
	public var vertexFormat(default, null):VertexDataFormat;

	public function new(key:String, vertexSource:String, fragmentSource:String, vertexFormat:VertexDataFormat, usesTexture:Bool = true, usesVertexColor:Bool = true)
	{
		this.key = key;
		this.vertexSource = vertexSource;
		this.fragmentSource = fragmentSource;
		this.vertexFormat = vertexFormat;
		this.usesTexture = usesTexture;
		this.usesVertexColor = usesVertexColor;
	}
}
