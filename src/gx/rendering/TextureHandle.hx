package gx.rendering;

@:dox(hide)
class TextureHandle
{
	public var glTarget(default, null):Int;
	public var hasMipMaps(default, null):Bool;
	public var isRenderTarget(default, null):Bool;
	public var layerCount(default, null):Int;
	public var lastSamplerBits:Int;
	public var native:Dynamic;
	public var sourceRevision:Int;
	public var width:Int;
	public var height:Int;
	/** Per-layer CPU revisions for incremental array updates; membership changes still reallocate. */
	public var layerSources:Array<gx.textures.TextureData> = [];
	public var layerRevisions:Array<Int> = [];
	public var regionalUploadCount:Int = 0;
	public var regionalUploadBytes:Float = 0;
	/** Non-null only while explicit row preparation has not completed. */
	public var preparation:gx.textures._internal.TextureArrayPreparation;
	/** Explicit array preparation owns a texture name but has not allocated/verified storage yet. */
	public var preparationStoragePending:Bool = false;
	/** Single-page explicit preparation; ordinary sampling must not implicitly finish it. */
	public var pixelPreparation:gx.textures._internal.TexturePixelPreparation;
	/** Source-backed upload is incomplete; sampling must never implicitly complete it. */
	public var uploadPending:Bool = false;
	/** Lazily allocated only for explicit in-place layer preparation. Pending layers are not sampled. */
	public var layerPreparations:haxe.ds.ObjectMap<gx.textures.TextureData, gx.textures._internal.TextureLayerPreparation>;

	public function new(native:Dynamic, width:Int, height:Int, hasMipMaps:Bool = false, isRenderTarget:Bool = false, glTarget:Int = 0, layerCount:Int = 1)
	{
		this.hasMipMaps = hasMipMaps;
		this.isRenderTarget = isRenderTarget;
		this.native = native;
		this.width = width;
		this.height = height;
		this.glTarget = glTarget;
		this.layerCount = layerCount;
		this.lastSamplerBits = -1;
		this.sourceRevision = -1;
	}

	@:allow(gx._internal.lime.rendering.GLRenderContext)
	@:dox(hide)
	private function __syncUploadState(width:Int, height:Int, hasMipMaps:Bool, sourceRevision:Int):Void
	{
		this.width = width;
		this.height = height;
		this.hasMipMaps = hasMipMaps;
		this.sourceRevision = sourceRevision;
	}
}
