package gx.rendering;

/**
 * Backend-neutral batch description emitted by shared planning code and consumed
 * by backend submitters.
 */
@:dox(hide)
class RenderBatchPlan
{
	public var blendMode(default, null):gx.display.BlendMode;
	public var drawCount(default, null):Int;
	public var kind(default, null):RenderBatchKind;
	public var material(default, null):Material;
	public var resource(default, null):GPUResourceDescriptor;
	public var samplerState(default, null):SamplerState;
	public var shader(default, null):ShaderDescriptor;
	public var texture(default, null):gx.textures.Texture;

	public function new(kind:RenderBatchKind, drawCount:Int, ?material:Material, ?texture:gx.textures.Texture, ?samplerState:SamplerState,
			?shader:ShaderDescriptor, ?resource:GPUResourceDescriptor, blendMode:gx.display.BlendMode = gx.display.BlendMode.NORMAL)
	{
		this.kind = kind;
		this.drawCount = drawCount;
		this.material = material;
		this.texture = texture;
		this.samplerState = samplerState;
		this.shader = shader;
		this.resource = resource;
		this.blendMode = blendMode;
	}
}
