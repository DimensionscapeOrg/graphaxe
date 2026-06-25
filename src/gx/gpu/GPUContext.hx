package gx.gpu;

import gx.display.GPUView;
import gx.display.RenderView;
import gx.display.RenderViewMode;
import gx.rendering.TextureHandle;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.Window;
import gx.textures.Texture;

@:allow(gx.display.RenderView)
@:allow(gx.display.GPUView)
/**
 * Lightweight rendering context exposed to {@link RenderView} draw callbacks.
 */
class GPUContext
{
	/** Rendering backend currently driving the context. */
	public var backend(default, null):GPUBackend = GPUBackend.UNKNOWN;
	/** Logical view height in stage units. */
	public var height(default, null):Float = 0.0;
	/** Back-buffer height in physical pixels. */
	public var pixelHeight(default, null):Int = 0;
	/** Ratio between logical units and physical pixels. */
	public var pixelScale(default, null):Float = 1.0;
	/** Back-buffer width in physical pixels. */
	public var pixelWidth(default, null):Int = 0;
	/** Resolved rendering mode currently driving the callback. */
	public var renderViewMode(default, null):RenderViewMode = RenderViewMode.OFFSCREEN;
	/** Runtime that owns the current draw callback. */
	public var runtime(default, null):GraphaxeRuntime;
	/** View currently being rendered. */
	public var view(default, null):RenderView;
	/** Logical view width in stage units. */
	public var width(default, null):Float = 0.0;
	/** Window that owns the runtime, or `null` when detached. */
	public var window(get, never):Window;

	/** Creates an empty GPU context. */
	public function new() {}

	/**
	 * Clears the current render target.
	 *
	 * @param clearColor RGB clear color.
	 * @param clearAlpha Alpha clear value.
	 * @param includeDepthStencil Set to `true` to also clear depth and stencil state.
	 * @param premultiplyColor Set to `true` to premultiply the clear color by alpha.
	 */
	public function clear(clearColor:Int = 0x000000, clearAlpha:Float = 0.0, includeDepthStencil:Bool = true, premultiplyColor:Bool = true):Void
	{
		if (runtime != null) runtime.clearCurrentRenderTarget(clearColor, clearAlpha, includeDepthStencil, premultiplyColor);
	}

	/** Requests another draw callback on the owning {@link RenderView}. */
	public function requestRedraw():Void
	{
		if (view != null) view.invalidate();
	}

	/**
	 * Ensures a Graphaxe texture is resident for external GPU rendering and returns its handle.
	 *
	 * @param texture Texture to prepare.
	 * @return Renderer-native texture handle, or `null` when unavailable.
	 */
	public function prepareTexture(texture:Texture):TextureHandle
	{
		return runtime != null ? runtime.prepareTexture(texture) : null;
	}
	/** Resolve a current external-draw texture binding, opting into explicit UV/array support.
	 * UVs must remain root-source-relative. Packed regions need transform plus source-edge
	 * clamp uniforms. Repeat or unsupported transport retains original texture sampling.
	 * The result is draw-local and must not be cached across frames or context resets.
	 */
	public function prepareTextureBinding(texture:Texture,?binding:gx.rendering.TextureBinding,allowArrays:Bool=false,allowRegions:Bool=false,repeat:Bool=false):gx.rendering.TextureBinding {
		if(binding==null)binding=new gx.rendering.TextureBinding();
		return runtime!=null ? runtime.prepareTextureBinding(texture,binding,allowArrays,allowRegions,repeat) : binding.resolve(null);
	}
	/** Optional external indexed-instancing transport. No renderer or grouping policy. */
	public function getGLInstancingContext():gx.rendering.IGLInstancingContext {
		if(runtime==null || (backend!=GPUBackend.OPENGL && backend!=GPUBackend.WEBGL))return null;
		return runtime.getGLInstancingContext();
	}

	private function get_window():Window
	{
		return runtime != null ? runtime.window : null;
	}

	private function __configure(view:RenderView, runtime:GraphaxeRuntime, width:Float, height:Float, pixelWidth:Int, pixelHeight:Int, pixelScale:Float,
			renderViewMode:RenderViewMode):Void
	{
		this.view = view;
		this.runtime = runtime;
		this.width = width;
		this.height = height;
		this.pixelWidth = pixelWidth;
		this.pixelHeight = pixelHeight;
		this.pixelScale = pixelScale;
		this.renderViewMode = renderViewMode;
		this.backend = runtime != null ? runtime.getGPUBackend() : GPUBackend.UNKNOWN;
	}
}
