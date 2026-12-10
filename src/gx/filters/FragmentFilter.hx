package gx.filters;

import haxe.ds.ObjectMap;
import haxe.ds.StringMap;
import gx.display.BlendMode;
import gx.errors.NotSupportedError;
import gx.events.Event;
import gx.events.EventDispatcher;
import gx.filters._internal.FilterScratchEntry;
import gx.math.Matrix;
import gx.rendering.RenderContext;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;

/**
 * Base class for GPU fragment filters.
 *
 * Subclasses provide shader sources, uniforms, texture inputs, and optional padding.
 *
 * Filter shaders see a top-left texture origin, as OpenFL's do: `v_texCoord` is `(0, 0)` at the top-left of the
 * filtered content and `(1, 1)` at its bottom-right, and `texture2D(u_texture, v_texCoord)` reads the pixel under the
 * fragment. So a coordinate worked out from `v_texCoord` (a position in the world, an offset "down" by a positive y)
 * points the way it does on screen, with no flip in the shader. This holds for a display object's filter, each pass of
 * a chain and each texture input that is an image or another filter's output. A display object's content is drawn
 * upside down into its capture so the texture holds it top row first (`TextureData.topRowFirst`); a pass writes its
 * output in the row order of its input. A pass whose input is stored bottom row first, such as the runtime's own
 * antialiasing over the scene, keeps that order throughout, so its passes stay consistent with each other.
 *
 * @event Event.CHANGE Dispatched when the filter is marked dirty and cached output should be redrawn.
 */
@:autoBuild(gx.rendering.macros.VulkanFilterMacro.build())
class FragmentFilter extends EventDispatcher
{
	private static inline var MAX_IDLE_SCRATCH_TICKS:Int = 180;
	private static inline var MAX_SCRATCH_ENTRIES_PER_BUCKET:Int = 3;
	private static var scratchPools:ObjectMap<GraphaxeRuntime, StringMap<Array<FilterScratchEntry>>> = new ObjectMap();
	private static var scratchTick:Int = 0;
	private static var sharedIdentityMatrix:Matrix = new Matrix();

	private var activeScratchEntries:Array<FilterScratchEntry> = [];
	private var cachedWidth:Int = -1;
	private var cachedHeight:Int = -1;
	private var passViewport:Viewport = new Viewport();
	private var programKeyBase:String;

	/** Creates a new fragment filter. */
	public function new()
	{
		super();
		var filterClass = Type.getClass(this);
		programKeyBase = filterClass != null ? Type.getClassName(filterClass) : "gx.filters.FragmentFilter";
	}

	/** Releases any scratch textures owned by this filter instance. */
	public function dispose():Void
	{
		releaseCacheTexture();
	}

	/** Trims idle scratch render textures globally or for a single runtime. */
	public static function trimScratchPools(?runtime:GraphaxeRuntime, force:Bool = false):Void
	{
		if (runtime != null)
		{
			trimRuntimeScratchPool(runtime, force);
			return;
		}

		var runtimes:Array<GraphaxeRuntime> = [];
		for (currentRuntime in scratchPools.keys())
		{
			runtimes.push(currentRuntime);
		}

		for (currentRuntime in runtimes)
		{
			trimRuntimeScratchPool(currentRuntime, force);
		}
	}

	/**
	 * Returns a scratch render texture sized for the current pass.
	 *
	 * @throws NotSupportedError If no runtime is available.
	 */
	public function getCacheTexture(runtime:GraphaxeRuntime, width:Int, height:Int):RenderTexture
	{
		if (runtime == null)
		{
			throw new NotSupportedError("FragmentFilter requires an active Graphaxe runtime.");
		}

		if (width <= 0) width = 1;
		if (height <= 0) height = 1;
		scratchTick++;

		var runtimePool = scratchPools.get(runtime);
		if (runtimePool == null)
		{
			runtimePool = new StringMap();
			scratchPools.set(runtime, runtimePool);
		}

		var key = width + "x" + height;
		var bucket = runtimePool.get(key);
		if (bucket == null)
		{
			// A new pass size means the pool is about to grow. Opportunistically drop idle
			// scratch textures from existing buckets so steady-state rendering trims itself
			// instead of leaking until the next resize/teardown. Idle (!inUse) entries only,
			// so the texture allocated for the current frame is never freed.
			pruneScratchPool(runtimePool, false);
			bucket = [];
			runtimePool.set(key, bucket);
		}

		var scratch:FilterScratchEntry = null;
		for (entry in bucket)
		{
			if (!entry.inUse)
			{
				scratch = entry;
				break;
			}
		}

		if (scratch == null)
		{
			scratch = new FilterScratchEntry(runtime.createRenderTexture(width, height, true, false, 1.0), width, height, scratchTick);
			bucket.push(scratch);
		}

		scratch.inUse = true;
		scratch.lastUsedTick = scratchTick;
		activeScratchEntries.push(scratch);
		cachedWidth = width;
		cachedHeight = height;
		return scratch.texture;
	}

	/** Releases a specific scratch texture or all active scratch textures for this filter. */
	public function releaseCacheTexture(?texture:Texture):Void
	{
		scratchTick++;
		if (texture == null)
		{
			for (entry in activeScratchEntries)
			{
				entry.inUse = false;
				entry.lastUsedTick = scratchTick;
			}
			activeScratchEntries.resize(0);
			return;
		}

		var renderTexture:RenderTexture = Std.downcast(texture, RenderTexture);
		if (renderTexture == null) return;

		for (index in 0...activeScratchEntries.length)
		{
			var entry = activeScratchEntries[index];
			if (entry.texture == renderTexture)
			{
				entry.inUse = false;
				entry.lastUsedTick = scratchTick;
				removeActiveScratchEntryAt(index);
				return;
			}
		}
	}

	/** Returns the most recently requested pass width. */
	public function getCacheWidth():Int
	{
		return cachedWidth > 0 ? cachedWidth : 1;
	}

	/** Returns the most recently requested pass height. */
	public function getCacheHeight():Int
	{
		return cachedHeight > 0 ? cachedHeight : 1;
	}

	/** Updates the cached pass size used by shader generation and uniforms. */
	public function setPassSize(width:Int, height:Int):Void
	{
		cachedWidth = width > 0 ? width : 1;
		cachedHeight = height > 0 ? height : 1;
	}

	/** CPU-only snapshots of the passes used by the current configuration. Compound
	 * filters override this; no scratch targets, input textures or GPU work are created.
	 * Request again if shader-affecting configuration or FilterSettings changes.
	 */
	public function getShaderVariants():Array<gx.rendering.UiShaderVariant>
	{
		return [gx.rendering.UiShaderVariant.filterPass(this)];
	}

	/** Returns the shader program cache key for this filter configuration. */
	public function getProgramKey():String
	{
		return programKeyBase;
	}

	/** Marks the filter as changed so cached output can be redrawn. */
	public function setRequiresRedraw():Void
	{
		dispatchEventWith(Event.CHANGE);
	}

	/** Returns custom uniform bindings for the current pass. */
	public function getUniforms():Array<FilterUniform>
	{
		return [];
	}

	/** Returns additional texture inputs for the current pass. */
	public function getTextureInputs():Array<FilterTextureInput>
	{
		return [];
	}

	/** Returns left padding in local pixels. */
	public function getPaddingLeft():Float
	{
		return 0.0;
	}

	/** Returns left padding for a specific content scale factor. */
	public function getPaddingLeftForScale(scaleFactor:Float):Float
	{
		return getPaddingLeft();
	}

	/** Returns right padding in local pixels. */
	public function getPaddingRight():Float
	{
		return 0.0;
	}

	/** Returns right padding for a specific content scale factor. */
	public function getPaddingRightForScale(scaleFactor:Float):Float
	{
		return getPaddingRight();
	}

	/** Returns top padding in local pixels. */
	public function getPaddingTop():Float
	{
		return 0.0;
	}

	/** Returns top padding for a specific content scale factor. */
	public function getPaddingTopForScale(scaleFactor:Float):Float
	{
		return getPaddingTop();
	}

	/** Returns bottom padding in local pixels. */
	public function getPaddingBottom():Float
	{
		return 0.0;
	}

	/** Returns bottom padding for a specific content scale factor. */
	public function getPaddingBottomForScale(scaleFactor:Float):Float
	{
		return getPaddingBottom();
	}

	/** Processes an input texture and returns the filtered result. */
	public function process(context:RenderContext, runtime:GraphaxeRuntime, input:Texture, width:Int, height:Int):Texture
	{
		var output = getCacheTexture(runtime, width, height);
		runPass(context, output, input, width, height, this);
		return output;
	}

	/** Returns a direct shader pass when the filter can render without intermediate textures. */
	public function getDirectPass(runtime:GraphaxeRuntime, width:Int, height:Int):FragmentFilter
	{
		if (getTextureInputs().length != 0)
		{
			return null;
		}

		setPassSize(width, height);
		return this;
	}

	/**
	 * Renders a filter pass into a render texture. The output is stored in the row order of `input` (top row first for
	 * an image or a filter capture), so the next pass sees the same texture origin as this one.
	 */
	public function runPass(context:RenderContext, output:RenderTexture, input:Texture, width:Int, height:Int, shaderFilter:FragmentFilter, alpha:Float = 1.0,
			blendMode:BlendMode = BlendMode.NORMAL, clear:Bool = true, clearColor:Int = 0x000000, clearAlpha:Float = 0.0):Void
	{
		shaderFilter.setPassSize(width, height);
		var topRowFirst = input == null || input.data == null || !input.data.isStoredBottomUp();
		output.data.topRowFirst = topRowFirst;
		// Upside down, so the target holds the output top row first
		if (topRowFirst) sharedIdentityMatrix.setTo(1.0, 0.0, 0.0, -1.0, 0.0, height);
		else sharedIdentityMatrix.identity();
		var viewport = passViewport.setTo(0, 0, width, height, 1.0);
		if (context.isFrameActive())
		{
			context.pushRenderTarget(output.renderTarget, viewport, clearColor, clearAlpha, clear);
			try
			{
				context.drawFilteredQuad(sharedIdentityMatrix, width, height, alpha, blendMode, input, shaderFilter);
			}
			catch (error:Dynamic)
			{
				context.popRenderTarget();
				throw error;
			}
			context.popRenderTarget();
			return;
		}

		context.beginFrame(viewport, sharedIdentityMatrix, clearColor, clearAlpha, clear, output.renderTarget);
		try
		{
			context.drawFilteredQuad(sharedIdentityMatrix, width, height, alpha, blendMode, input, shaderFilter);
		}
		catch (error:Dynamic)
		{
			context.endFrame();
			throw error;
		}
		context.endFrame();
	}

	private inline function removeActiveScratchEntryAt(index:Int):Void
	{
		var lastIndex = activeScratchEntries.length - 1;
		while (index < lastIndex)
		{
			activeScratchEntries[index] = activeScratchEntries[index + 1];
			index++;
		}
		activeScratchEntries.resize(lastIndex);
	}

	private static function trimRuntimeScratchPool(runtime:GraphaxeRuntime, force:Bool):Void
	{
		var runtimePool = scratchPools.get(runtime);
		if (runtimePool == null) return;

		pruneScratchPool(runtimePool, force);

		for (_ in runtimePool.keys())
		{
			return;
		}

		scratchPools.remove(runtime);
	}

	private static function pruneScratchPool(runtimePool:StringMap<Array<FilterScratchEntry>>, force:Bool = false):Void
	{
		for (key in runtimePool.keys())
		{
			var bucket = runtimePool.get(key);
			if (bucket == null || bucket.length == 0)
			{
				runtimePool.remove(key);
				continue;
			}

			var writeIndex = 0;
			var idleCount = 0;
			for (readIndex in 0...bucket.length)
			{
				var entry = bucket[readIndex];
				var keep = true;
				if (!entry.inUse)
				{
					idleCount++;
					if (force || (scratchTick - entry.lastUsedTick) > MAX_IDLE_SCRATCH_TICKS || idleCount > MAX_SCRATCH_ENTRIES_PER_BUCKET)
					{
						entry.texture.dispose();
						keep = false;
					}
				}

				if (keep)
				{
					bucket[writeIndex] = entry;
					writeIndex++;
				}
			}

			bucket.resize(writeIndex);
			if (bucket.length == 0)
			{
				runtimePool.remove(key);
			}
		}
	}

	/** Returns the vertex shader source for this filter. */
	public function getVertexShaderSource():String
	{
		return DEFAULT_VERTEX_SHADER;
	}

	/** Returns `true` when the filter uses the stock fullscreen-quad vertex shader. */
	public function usesDefaultVertexShaderSource():Bool
	{
		return getVertexShaderSource() == DEFAULT_VERTEX_SHADER;
	}

	/**
	 * The filter's program for Vulkan. It is made as the application is built, from the fragment shader, if that is
	 * returned as one string and there is something to compile it with; for others it is what is registered with
	 * `VulkanShaderRegistry` for the program key. Without one the filter does nothing on Vulkan.
	 */
	public function getVulkanShaderArtifact():gx.rendering.VulkanShaderArtifact
	{
		return gx.rendering.VulkanShaderRegistry.get(getProgramKey());
	}

	/** Returns the fragment shader source for this filter. */
	public function getFragmentShaderSource():String
	{
		return DEFAULT_FRAGMENT_SHADER;
	}

	private static inline var DEFAULT_VERTEX_SHADER:String = "
attribute vec2 a_position;
attribute vec2 a_texCoord;
attribute vec4 a_color;
uniform vec2 u_viewSize;
varying vec2 v_texCoord;
varying vec4 v_color;
void main() {
	vec2 clip = vec2((a_position.x / u_viewSize.x) * 2.0 - 1.0, 1.0 - (a_position.y / u_viewSize.y) * 2.0);
	gl_Position = vec4(clip, 0.0, 1.0);
	v_texCoord = a_texCoord;
	v_color = a_color;
}";

	private static inline var DEFAULT_FRAGMENT_SHADER:String = "
#ifdef GL_ES
precision mediump float;
#endif
varying vec2 v_texCoord;
varying vec4 v_color;
uniform sampler2D u_texture;
uniform float u_texturePma;
void main() {
	vec4 texColor = texture2D(u_texture, v_texCoord);
	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);
gl_FragColor = texColor * v_color;
}";
}
