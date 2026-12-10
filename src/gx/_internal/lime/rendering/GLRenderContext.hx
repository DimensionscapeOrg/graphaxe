package gx._internal.lime.rendering;

import haxe.io.Bytes;
import haxe.ds.IntMap;
import haxe.ds.StringMap;
import haxe.ds.ObjectMap;
import lime.ui.Window as LimeWindow;
import lime.graphics.WebGLRenderContext;
import lime.graphics.opengl.GL;
import lime.graphics.opengl.GLBuffer;
import lime.graphics.opengl.GLFramebuffer;
import lime.graphics.opengl.GLProgram;
import lime.graphics.opengl.GLRenderbuffer;
import lime.graphics.opengl.GLShader;
import lime.graphics.opengl.GLTexture;
import lime.graphics.opengl.GLUniformLocation;
import lime.graphics.opengl.GLVertexArrayObject;
import lime.utils.ArrayBufferView;
import lime.utils.BytePointer;
import lime.utils.DataPointer;
import lime.utils.Float32Array;
import lime.utils.UInt16Array;
import lime.utils.UInt8Array;
import gx.assets.PackedTextureVariantFamily;
import gx.display.BlendMode;
import gx.display.BitmapData;
import gx.display.Mesh;
import gx.display.MeshBatch;
import gx.errors.ArgumentError;
import gx.errors.NotSupportedError;
import gx.errors.RenderError;
import gx.errors.StateError;
import gx.particles.ParticleBatch;
import gx.filters.FilterUniform;
import gx.filters.FilterTextureInput;
import gx.filters.FilterUniformType;
import gx.filters.FragmentFilter;
import gx.gpu.GPUBackend;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.GraphicsProfile;
import gx.rendering.GLResourceOwner;
import gx.rendering.Projection3D;
import gx.rendering.RenderContext;
import gx.rendering.RenderProgramKeyTools;
import gx.rendering._internal.SamplerProgramCapacity;
import gx.rendering.RenderPhaseMetrics;
import gx.rendering.RenderTarget;
import gx.rendering.SamplerState;
import gx.rendering.BatchTextureInfo;
import gx.rendering.ShaderEffect;
import gx.rendering.ShaderMaterial;
import gx.rendering.ShaderTextureInput;
import gx.rendering.ShaderUniform;
import gx.rendering.ShaderUniformType;
import gx.rendering.TextureBatchMode;
import gx.rendering.TextureHandle;
import gx.rendering.VertexData;
import gx.rendering.VertexDataFormat;
import gx.runtime.Viewport;
import gx.rendering.ClipPixels;
import gx.rendering.Material;
import gx.rendering.SDFMaterial;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureData;
import gx.textures.TextureSmoothing;
import gx.utils.Color;
import gx.utils.TimeTools;
import gx.telemetry.Profile;
import gx.video.NativeVideo;
import gx.video.Video;
import gx.video._internal.NativeVideoFrameMode;
import gx.video._internal.NativeVideoRenderPath;
import gx.video._internal.NativeVideoRenderSelector;

class GLRenderContext implements gx.rendering.IContextLossContext implements RenderContext implements gx.rendering.ITextureArrayPreparationContext implements gx.rendering.ITextureArraySourcePreparationContext implements gx.rendering.ITextureArrayRefreshContext implements gx.rendering.ITexturePreparationContext implements gx.rendering.ITextureSamplingContext implements gx.rendering.ITextureMemoryContext implements gx.rendering.ITextureGenerationContext implements gx.rendering.ITextureArrayBindingContext implements gx.rendering.IGLInstancingContext implements gx.rendering.IGLManagedDrawContext implements gx.rendering.IBatchShaderPreparationContext implements gx.rendering.IUiShaderPreparationContext implements gx.rendering.ITextureUploadContext implements gx.rendering.ITextureRegionWriteContext #if telemetry implements gx.rendering._internal.IGpuTimedContext implements gx.rendering._internal.ITextureInventoryContext #end
{
	private static final ZONE_ARRAY_ALLOCATION=Profile.zone("texture.array.allocate");
	private static final ZONE_ARRAY_VALIDATE=Profile.zone("texture.array.validate");
	private static final ZONE_ARRAY_CREATE=Profile.zone("texture.array.create");
	private static final ZONE_ARRAY_PRECHECK=Profile.zone("texture.array.precheck");
	private static final ZONE_ARRAY_SETUP=Profile.zone("texture.array.setup");
	private static final ZONE_ARRAY_STORAGE=Profile.zone("texture.array.storage");
	private static final ZONE_ARRAY_VERIFY=Profile.zone("texture.array.verify");
	private static final ZONE_ARRAY_ERRORS=Profile.zone("texture.array.errors");
	private static final ZONE_ARRAY_REGISTER=Profile.zone("texture.array.register");
	public var batchShaderObserver:gx.rendering.IBatchShaderObserver;
	/** Successful standard-batch lazy/prepared creations; not all backend shaders. */
	public var batchShaderCompilations(default,null):Int=0;
	/** Successful programs built by this context, including capability probes; cumulative. */
	public var shaderProgramCompilations(default,null):Int=0;
	public function isBatchShaderPreparationAvailable():Bool return program!=null;
	public function supportsBatchShader(variant:gx.rendering.BatchShaderVariant):Bool {
		if(variant==null || program==null)return false;
		if(variant.fastQuad)return true;
		return switch(variant.mode) {
			case SINGLE: true;
			case MULTI_SAMPLER: variant.samplers<=maxBatchTextureSlots;
			case TEXTURE_ARRAY: textureArraysSupported;
			case MULTI_ARRAY_SAMPLER: textureArraysSupported && variant.samplers<=maxBatchTextureSlots;
		};
	}
	public function isBatchShaderReady(variant:gx.rendering.BatchShaderVariant):Bool {
		if(!supportsBatchShader(variant))return false;
		if(variant.fastQuad)return simpleQuadProgram!=null;
		return switch(variant.mode) {
			case SINGLE: program!=null;
			case MULTI_SAMPLER: multiSamplerPrograms.exists(SamplerProgramCapacity.resolve(variant.samplers, maxBatchTextureSlots));
			case TEXTURE_ARRAY: arrayProgram!=null;
			case MULTI_ARRAY_SAMPLER: multiArraySamplerPrograms.exists(SamplerProgramCapacity.resolve(variant.samplers, maxBatchTextureSlots));
		};
	}
	public function prepareBatchShader(variant:gx.rendering.BatchShaderVariant):Bool {
		if(variant==null)throw new gx.errors.ArgumentError("Shader preparation needs a variant.");
		if(isFrameActive())throw new StateError("Prepare batch shaders outside rendering.");
		ensureInitialized();
		if(!supportsBatchShader(variant))return false;
		if(variant.fastQuad){ensureSimpleQuadProgramInitialized();return true;}
		switch(variant.mode) {
			case SINGLE:
			case MULTI_SAMPLER: getMultiSamplerProgram(variant.samplers);
			case TEXTURE_ARRAY: getArrayProgram();
			case MULTI_ARRAY_SAMPLER: getMultiArraySamplerProgram(variant.samplers);
		}
		return true;
	}
	public function isUiShaderPreparationAvailable():Bool return program != null;
	public function supportsUiShader(variant:gx.rendering.UiShaderVariant):Bool
	{
		if (variant == null || program == null) return false;
		// Filters bind pass inputs directly; a narrower batch width does not limit them.
		if (variant.samplers > (variant.isDistanceField ? maxBatchTextureSlots : reportedTextureSlots)) return false;
		return !variant.isDistanceField || variant.mode != TEXTURE_ARRAY || textureArraysSupported;
	}
	public function isUiShaderReady(variant:gx.rendering.UiShaderVariant):Bool
	{
		if (!supportsUiShader(variant)) return false;
		return variant.isDistanceField
			? distanceFieldPrograms.exists(getDistanceFieldCacheKey(variant.mode, variant.distanceMode,
				variant.multiChannel, variant.samplers, variant.sourceSampling))
			: filterPrograms.exists(variant.filterKey);
	}
	public function prepareUiShader(variant:gx.rendering.UiShaderVariant):Bool
	{
		if (variant == null) throw new ArgumentError("UI shader preparation needs a variant.");
		if (isFrameActive()) throw new StateError("Prepare UI shaders outside rendering.");
		ensureInitialized();
		if (!supportsUiShader(variant)) return false;
		if (variant.isDistanceField)
			getDistanceFieldProgram(variant.mode, variant.distanceMode, variant.multiChannel, variant.samplers, variant.sourceSampling);
		else if (!filterPrograms.exists(variant.filterKey))
			createFilterProgram(variant.filterKey, variant.usesDefaultVertex, variant.vertexSource, variant.fragmentSource);
		return true;
	}
	private static inline var FLOATS_PER_VERTEX:Int = VertexData.ELEMENTS_PER_VERTEX;
	/** Batches of a frame that keep a buffer of their own, which takes only what changed. **/
	private static inline var MAX_GEOMETRY_STREAMS:Int = 64;
	/** Floats those may have room for together, whether in many small batches or a few full ones: 16 MB, and as much on the card. **/
	private static inline var MAX_STREAMED_FLOATS:Int = 4194304;
	private static inline var ARRAY_SHADER_FLAVOR_LEGACY:Int = 0;
	private static inline var ARRAY_SHADER_FLAVOR_GL3:Int = 1;
	private static inline var ARRAY_SHADER_FLAVOR_GLES3:Int = 2;
	private static inline var INVALID_SAMPLER_BITS:Int = -1;
	private static inline var SAMPLER_BITS_REPEAT:Int = 1;
	private static inline var SAMPLER_BITS_MIPMAP:Int = 1 << 1;
	private static inline var SAMPLER_BITS_SMOOTHING_SHIFT:Int = 2;
	private static inline var DEFAULT_SAMPLER_BITS:Int = SamplerState.MODE_BILINEAR << SAMPLER_BITS_SMOOTHING_SHIFT;
	private static var DEFAULT_SAMPLER_STATE:SamplerState = new SamplerState();
	private static var nextContextToken:Int = 1;

	private static inline function getDefaultSamplerState():SamplerState
	{
		if (DEFAULT_SAMPLER_STATE.smoothing != TextureSmoothing.defaultTextureSmoothing)
		{
			DEFAULT_SAMPLER_STATE.smoothing = TextureSmoothing.defaultTextureSmoothing;
		}

		return DEFAULT_SAMPLER_STATE;
	}

	private var activeIndexBuffer:GLBuffer;
	private var activeCustomVertexAttributeLocations:Array<Int> = [];
	private var activeVertexBuffer:GLBuffer;
	private var captureRetainedFrame:Bool = false;
	private var captureRetainedSupported:Bool = true;
	private var captureDrawCallStart:Int = 0;
	private var captureSceneRevision:Int = -1;
	private var clipStateStack:Array<ClipState> = [];
	private var colorMaskDirty:Bool = true;
	private var currentActiveTextureUnit:Int = -1;
	private var currentArrayBufferBinding:GLBuffer;
	private var currentVertexArrayBinding:GLVertexArrayObject;
	private var currentColorMaskA:Bool = true;
	private var currentColorMaskB:Bool = true;
	private var currentColorMaskG:Bool = true;
	private var currentColorMaskR:Bool = true;
	private var currentScissorEnabled:Bool = false;
	private var currentScissorHeight:Int = 0;
	private var currentScissorWidth:Int = 0;
	private var currentScissorX:Int = 0;
	private var currentScissorY:Int = 0;
	private var currentViewportHeight:Int = 0;
	private var currentViewportWidth:Int = 0;
	private var currentViewportX:Int = 0;
	private var currentViewportY:Int = 0;
	private var currentIndexCapacity:Int = 0;
	private var currentFramebuffer:GLFramebuffer;
	/**
	 * The default framebuffer of the window this context presents, read once when the
	 * context initializes. It is null (0) on desktop and fixed for the context's lifetime
	 * elsewhere, so unlike other borrowed bindings it is safe to keep.
	 */
	private var windowFramebuffer:GLFramebuffer;
	private var windowFramebufferKnown:Bool = false;
	private var currentMaskDrawMode:Bool = false;
	/** While a mask's shape is drawn, what becomes of the stencil where it is: `GL.INCR`, `GL.DECR`, or `GL.REPLACE` for a mask by itself. */
	private var maskShapeOp:Int = GL.INCR;
	/** What the main program's `u_maskMode` is, which a program keeps while others are in use. */
	private var mainMaskMode:Bool = false;
	private var currentRenderTargetHandle:RenderTargetHandle;
	private var currentVertexCapacity:Int = 0;
	private var currentBlendMode:Null<BlendMode>;
	private var blendMinMaxSupported:Bool = false;
	private var blendMinEquation:Int = GL.MIN;
	private var blendMaxEquation:Int = GL.MAX;
	private var currentBoundTextureTargets:Array<Int> = [];
	private var currentBoundTextures:Array<GLTexture> = [];
	private var dynamicIndexBufferOrphaned:Bool = false;
	private var dynamicSelectorBufferOrphaned:Bool = false;
	private var dynamicSecondarySelectorBufferOrphaned:Bool = false;
	private var dynamicVertexBufferOrphaned:Bool = false;
	private var drawCallCount:Int = 0;
	private var frameActive:Bool = false;
	/** Whether the frame is the window's own, over a background that nothing shows through. */
	private var frameIsOpaqueWindow:Bool = false;
	private var frameStateStack:Array<FrameState> = [];
	private var managedDrawStates:Array<ManagedDrawState> = [];
	private var managedDrawDepth:Int = 0;
	private var directMeshProgram:DirectMeshProgramHandle;
	private var distanceFieldPrograms:StringMap<DistanceFieldProgramHandle> = new StringMap();
	private var filterPrograms:StringMap<FilterProgramHandle> = new StringMap();
	private var shaderMaterialPrograms:StringMap<ShaderMaterialProgramHandle> = new StringMap();
	private var filteredQuadIndices:UInt16Array;
	private var filteredQuadVertices:Float32Array;
	private var filterMatrixScratch:Float32Array;
	private var nativeFloatUploadScratch:Float32Array;
	// arrayLayerInfoForSingle's reused descriptor and layer selectors
	private var singleArrayInfo:BatchTextureInfo;
	private var singleArraySelectors:Float32Array;
	private var nativeUInt16UploadScratch:UInt16Array;
	private var indexBuffer:GLBuffer;
	private var canonicalQuadIndexBuffer:GLBuffer;
	private var canonicalQuadIndexCapacity:Int = 0;
	private var maskModeLocation:Null<GLUniformLocation>;
	private var positionLocation:Int = -1;
	private var program:GLProgram;
	private var arrayProgram:MeshProgramHandle;
	private var arrayShaderFlavor:Int = ARRAY_SHADER_FLAVOR_LEGACY;
	private var contextGeneration:Int = 1;
	private var abandoningContext:Bool = false;
	private var resources = new GLResourceOwner();
	private var contextProfileSummary:String = "uninitialized";
	private var contextRendererSummary:String = "";
	private var contextVersionSummary:String = "";
	private var contextShaderVersionSummary:String = "";
	private var contextToken:Int;
	private var profilingEnabled:Bool = false;
	private var renderedQuadCount:Int = 0;
	private var renderTargetHandles:ObjectMap<RenderTarget, RenderTargetHandle> = new ObjectMap();
	private var retiredRenderTargetHandles:Array<RenderTargetHandle> = [];
	private var retainedBatches:Array<RetainedBatch> = [];
	private var retainedSceneRevision:Int = -1;
	private var currentProgramBinding:GLProgram;
	private var samplerLocation:Null<GLUniformLocation>;
	private var simpleQuadColorLocation:Null<GLUniformLocation>;
	private var simpleQuadLocalRectLocation:Null<GLUniformLocation>;
	private var simpleQuadModelXLocation:Null<GLUniformLocation>;
	private var simpleQuadModelYLocation:Null<GLUniformLocation>;
	private var simpleQuadPositionLocation:Int = -1;
	private var simpleQuadProgram:GLProgram;
	private var simpleQuadMaskModeLocation:Null<GLUniformLocation>;
	private var simpleQuadSamplerLocation:Null<GLUniformLocation>;
	private var simpleQuadTexturePmaLocation:Null<GLUniformLocation>;
	private var simpleQuadTexturedLocation:Null<GLUniformLocation>;
	private var simpleQuadTexCoordLocation:Int = -1;
	private var simpleQuadUvRectLocation:Null<GLUniformLocation>;
	private var simpleQuadVertexBuffer:GLBuffer;
	private var simpleQuadViewSizeLocation:Null<GLUniformLocation>;
	private var videoYuvColorLocation:Null<GLUniformLocation>;
	private var videoYuvRedLocation:Null<GLUniformLocation>;
	private var videoYuvGreenLocation:Null<GLUniformLocation>;
	private var videoYuvBlueLocation:Null<GLUniformLocation>;
	private var videoYuvLocalRectLocation:Null<GLUniformLocation>;
	private var videoYuvMaskModeLocation:Null<GLUniformLocation>;
	private var videoYuvModelXLocation:Null<GLUniformLocation>;
	private var videoYuvModelYLocation:Null<GLUniformLocation>;
	private var videoYuvPositionLocation:Int = -1;
	private var videoYuvProgram:GLProgram;
	private var videoYuvSamplerUvLocation:Null<GLUniformLocation>;
	private var videoYuvSamplerYLocation:Null<GLUniformLocation>;
	private var videoYuvTexCoordLocation:Int = -1;
	private var videoYuvUvRectLocation:Null<GLUniformLocation>;
	private var videoYuvViewSizeLocation:Null<GLUniformLocation>;
	private var texturedLocation:Null<GLUniformLocation>;
	private var texCoordLocation:Int = -1;
	private var selectorBuffer:GLBuffer;
	private var samplingBuffer:GLBuffer;
	private var samplingCapacity:Int = 0;
	private var dynamicSamplingBufferOrphaned:Bool = false;
	private var secondarySelectorBuffer:GLBuffer;
	private var sharedTextureHandles:Array<TextureHandle> = [];
	private var textureWriteFramebuffer:GLFramebuffer;
	private var activeSelectorBuffer:GLBuffer;
	private var activeSecondarySelectorBuffer:GLBuffer;
	private var currentSelectorCapacity:Int = 0;
	private var currentSecondarySelectorCapacity:Int = 0;
	private var currentTexture0:GLTexture;
	private var maxBatchTextureSlots:Int = 1;
	private var maxTextureSize:Int = 1;
	private var nativeVideoDirectYuvTargetSupported:Bool = false;
	private var nativeVideoGpuCompositionSupported:Bool = false;
	private var nativeWindow:LimeWindow;
	private var msaaRenderTargetsSupported:Bool = false;
	private var maxMsaaSamples:Int = 1;
	private var multiSamplerPrograms:IntMap<MeshProgramHandle> = new IntMap();
	private var batchSamplerStateRevision:Int = 0;
	private var multiArraySamplerPrograms:IntMap<MeshProgramHandle> = new IntMap();
	private var particleMultiSamplerPrograms:IntMap<ParticleProgramHandle> = new IntMap();
	private var particleArrayProgram:ParticleProgramHandle;
	private var particleInstanceBuffer:GLBuffer;
	private var particleInstancingExtension:Dynamic = null;
	private var particleProgram:ParticleProgramHandle;
	private var activeParticleInstanceBuffer:GLBuffer;
	private var currentParticleInstanceCapacity:Int = 0;
	private var dynamicParticleInstanceBufferOrphaned:Bool = false;
	private var particlesInstancingSupported:Bool = false;
	private var requestedGraphicsProfile:GraphicsProfile = GraphicsProfile.AUTO;
	private var allowGraphicsProfileFallback:Bool = true;
	private var detectedGraphicsProfile:GraphicsProfile = GraphicsProfile.BASELINE_CONSTRAINED;
	private var resolvedGraphicsProfile:GraphicsProfile = GraphicsProfile.BASELINE_CONSTRAINED;
	private var detectedGLProfile:GLProfile = GLProfile.UNKNOWN;
	private var profileTextureSlotCap:Int = GraphicsProfile.BASELINE_CONSTRAINED.getTextureSlotCap();
	private var reportedTextureSlots:Int = 1;
	private var textureHandles:ObjectMap<TextureData, TextureHandle> = new ObjectMap();
	private var textureArrayHandles:ObjectMap<TextureArrayFamily, TextureHandle> = new ObjectMap();
	private var texturePmaLocation:Null<GLUniformLocation>;
	private var textureUploadCount:Int = 0;
	private var textureArraySupportReason:String = "not evaluated";
	private var validatedTextureArraySupportReason:String = "not evaluated";
	private var validatedTextureArraysSupported:Bool = false;
	private var textureArraysSupported:Bool = false;
	/** The sizes of array that the card has taken without an error. */
	private var provenArraySizes:Map<String, Bool> = [];
	private var immutableTextureStorageSupported:Bool = false;
	private var blockUploadBC7Supported:Bool = false;
	/** One bounded CPU reload strip shared by all staged arrays, never a complete payload. */
	private var arrayReloadBuffer:haxe.io.Bytes;
	private var blockUploadASTCSupported:Bool = false;
	private var graphicsProfileDecision:String = "not evaluated";
	private var frameMetrics:RenderPhaseMetrics;
	private var textureMemory=new gx.rendering._internal.TextureMemoryLedger();
	#if telemetry
	private final gpuTimer = new GpuTimer();
	#end
	private var stencilRestoreStateDirty:Bool = true;
	private var currentStencilRestoreEnabled:Bool = false;
	private var currentStencilRestoreReference:Int = -1;
	private var stencilReference:Int = 0;
	private var vertexBuffer:GLBuffer;
	// Bounded persistent submission slots, including ordinary merged 2D batches.
	// Large/unbounded workloads retain the streaming fallback; no scene or font policy.
	private var geometryStreams:Array<GeometryStreamHandle> = [];
	private var geometryStreamIndex:Int = 0;
	/** The stream the batch being drawn has its vertices in, where its selectors go too. Null while it has none. **/
	private var geometryStream:GeometryStreamHandle;
	/** How many floats all streams have room for. **/
	private var streamedFloats:Int = 0;
	private var uploadedSelectorBuffer:GLBuffer;
	private var uploadedSecondarySelectorBuffer:GLBuffer;
	private var uploadedVertexBuffer:GLBuffer;
	private var lastVertexUploadBytes:Int = 0;
	private var viewSizeLocation:Null<GLUniformLocation>;
	private var whiteTexture:Texture;
	private var colorLocation:Int = -1;

	public function new(?nativeWindow:LimeWindow)
	{
		this.nativeWindow = nativeWindow;
		contextToken = nextContextToken++;
		frameMetrics = new RenderPhaseMetrics();
		filteredQuadVertices = new Float32Array(4 * FLOATS_PER_VERTEX);
		filteredQuadIndices = new UInt16Array(6);
		filteredQuadIndices[0] = 0;
		filteredQuadIndices[1] = 1;
		filteredQuadIndices[2] = 2;
		filteredQuadIndices[3] = 0;
		filteredQuadIndices[4] = 2;
		filteredQuadIndices[5] = 3;
		filterMatrixScratch = new Float32Array(16);
		currentBoundTextures.resize(0);
		currentBoundTextureTargets.resize(0);
		whiteTexture = Texture.sharedWhitePixel();
	}

	public function abandonContext():Bool {
		#if (js && html5)
		if (GL.context == null || !GL.context.isContextLost()) return false;
		abandoningContext = true;
		try invalidate() catch (error:Dynamic) {abandoningContext = false;throw error;}
		abandoningContext = false;
		return true;
		#else
		// Native name registries and external producers require a distinct loss-time protocol.
		return false;
		#end
	}

	#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
	/** GX and Canvas names. Hosts must also abandon external producers before
	 * enabling this native path; native video coverage is still required.
	 */
	private function abandonNativeResources():Void {
		resources.abandon();
		abandoningContext = true;
		try invalidate() catch (error:Dynamic) {abandoningContext = false;throw error;}
		abandoningContext = false;
	}
	#end

	public function invalidate():Void
	{
		if (!abandoningContext) {
			detachVertexBufferAttributes(ownedVertexBuffers());
			detachOwnedProgram();
			detachOwnedTextures();
		}
		for (state in managedDrawStates) state.release();
		managedDrawDepth = 0;
		#if (cpp && windows)
		if (abandoningContext) gx.display._internal.NanoVGCanvasRenderer.abandonSharedResources(this);
		else gx.display._internal.NanoVGCanvasRenderer.invalidateSharedResources(this);
		#end
		contextGeneration++;
		forgetGeometryStreams();
		clearRetainedBatches();
		clearRenderTargetHandles();
		clearDistanceFieldPrograms();
		clearFilterPrograms();
		clearShaderMaterialPrograms();
		clearTextureArrayHandles();
		clearTextureHandles();
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		if (!abandoningContext) resources.dispose();
		#end
		indexBuffer = null;
		canonicalQuadIndexBuffer = null;
		canonicalQuadIndexCapacity = 0;
		vertexBuffer = null;
		selectorBuffer = null;
		samplingBuffer = null;
		samplingCapacity = 0;
		secondarySelectorBuffer = null;
		particleInstanceBuffer = null;
		program = null;
		arrayProgram = null;
		particleProgram = null;
		particleArrayProgram = null;
		directMeshProgram = null;
		viewSizeLocation = null;
		samplerLocation = null;
		texturedLocation = null;
		texturePmaLocation = null;
		simpleQuadProgram = null;
		simpleQuadVertexBuffer = null;
		simpleQuadViewSizeLocation = null;
		simpleQuadMaskModeLocation = null;
		simpleQuadSamplerLocation = null;
		simpleQuadTexturedLocation = null;
		simpleQuadTexturePmaLocation = null;
		simpleQuadLocalRectLocation = null;
		simpleQuadUvRectLocation = null;
		simpleQuadColorLocation = null;
		simpleQuadModelXLocation = null;
		simpleQuadModelYLocation = null;
		simpleQuadPositionLocation = -1;
		simpleQuadTexCoordLocation = -1;
		videoYuvProgram = null;
		videoYuvViewSizeLocation = null;
		videoYuvMaskModeLocation = null;
		videoYuvSamplerYLocation = null;
		videoYuvSamplerUvLocation = null;
		videoYuvLocalRectLocation = null;
		videoYuvUvRectLocation = null;
		videoYuvColorLocation = null;
		videoYuvRedLocation = videoYuvGreenLocation = videoYuvBlueLocation = null;
		videoYuvModelXLocation = null;
		videoYuvModelYLocation = null;
		videoYuvPositionLocation = -1;
		videoYuvTexCoordLocation = -1;
		maskModeLocation = null;
		mainMaskMode = false;
		positionLocation = -1;
		texCoordLocation = -1;
		colorLocation = -1;
		activeVertexBuffer = null;
		activeCustomVertexAttributeLocations.resize(0);
		activeSelectorBuffer = null;
		activeSecondarySelectorBuffer = null;
		activeParticleInstanceBuffer = null;
		activeIndexBuffer = null;
		frameActive = false;
		captureRetainedFrame = false;
		captureRetainedSupported = true;
		captureDrawCallStart = 0;
		captureSceneRevision = -1;
		currentVertexCapacity = 0;
		currentIndexCapacity = 0;
		currentSelectorCapacity = 0;
		currentSecondarySelectorCapacity = 0;
		currentParticleInstanceCapacity = 0;
		currentFramebuffer = null;
		currentMaskDrawMode = false;
		currentRenderTargetHandle = null;
		currentBlendMode = null;
		blendMinMaxSupported = false;
		blendMinEquation = GL.MIN;
		blendMaxEquation = GL.MAX;
		drawCallCount = 0;
		frameMetrics.reset();
		renderedQuadCount = 0;
		retainedBatches.resize(0);
		retainedSceneRevision = -1;
		currentProgramBinding = null;
		currentTexture0 = null;
		textureWriteFramebuffer = null;
		currentBoundTextures.resize(0);
		currentBoundTextureTargets.resize(0);
		currentActiveTextureUnit = -1;
		currentArrayBufferBinding = null;
		currentVertexArrayBinding = null;
		textureUploadCount = 0;
		maxBatchTextureSlots = 1;
		maxTextureSize = 1;
		nativeVideoDirectYuvTargetSupported = false;
		nativeVideoGpuCompositionSupported = false;
		msaaRenderTargetsSupported = false;
		maxMsaaSamples = 1;
		particlesInstancingSupported = false;
		particleInstancingExtension = null;
		arrayShaderFlavor = ARRAY_SHADER_FLAVOR_LEGACY;
		requestedGraphicsProfile = GraphicsProfile.AUTO;
		allowGraphicsProfileFallback = true;
		detectedGraphicsProfile = GraphicsProfile.BASELINE_CONSTRAINED;
		resolvedGraphicsProfile = GraphicsProfile.BASELINE_CONSTRAINED;
		detectedGLProfile = GLProfile.UNKNOWN;
		profileTextureSlotCap = GraphicsProfile.BASELINE_CONSTRAINED.getTextureSlotCap();
		reportedTextureSlots = 1;
		contextProfileSummary = "uninitialized";
		contextRendererSummary = "";
		contextVersionSummary = "";
		contextShaderVersionSummary = "";
		graphicsProfileDecision = "not evaluated";
		textureArraySupportReason = "not evaluated";
		validatedTextureArraySupportReason = "not evaluated";
		validatedTextureArraysSupported = false;
		textureArraysSupported = false;
		provenArraySizes = [];
		immutableTextureStorageSupported = false;
		blockUploadBC7Supported = blockUploadASTCSupported = false;
		sharedTextureHandles.resize(0);
		textureMemory.invalidate();
		#if telemetry
		gpuTimer.forget();
		#end
		dynamicVertexBufferOrphaned = false;
		dynamicIndexBufferOrphaned = false;
		dynamicSelectorBufferOrphaned = false;
		dynamicSamplingBufferOrphaned = false;
		dynamicSecondarySelectorBufferOrphaned = false;
		dynamicParticleInstanceBufferOrphaned = false;
		stencilReference = 0;
		currentStencilRestoreEnabled = false;
		currentStencilRestoreReference = -1;
		stencilRestoreStateDirty = true;
		currentColorMaskR = true;
		currentColorMaskG = true;
		currentColorMaskB = true;
		currentColorMaskA = true;
		colorMaskDirty = true;
		frameStateStack.resize(0);
		clipStateStack.resize(0);
		distanceFieldPrograms = new StringMap();
		filterPrograms = new StringMap();
		shaderMaterialPrograms = new StringMap();
		multiSamplerPrograms = new IntMap();
		multiArraySamplerPrograms = new IntMap();
		particleMultiSamplerPrograms = new IntMap();
		currentScissorEnabled = false;
		currentScissorX = 0;
		currentScissorY = 0;
		currentScissorWidth = 0;
		currentScissorHeight = 0;
		currentViewportX = 0;
		currentViewportY = 0;
		currentViewportWidth = 0;
		currentViewportHeight = 0;
		nativeFloatUploadScratch = null;
		nativeUInt16UploadScratch = null;
	}

	public function invalidateRenderStateCache():Void
	{
		batchSamplerStateRevision++;
		activeVertexBuffer = null;
		activeCustomVertexAttributeLocations.resize(0);
		activeSelectorBuffer = null;
		activeSecondarySelectorBuffer = null;
		activeParticleInstanceBuffer = null;
		activeIndexBuffer = null;
		currentArrayBufferBinding = null;
		currentVertexArrayBinding = null;
		currentProgramBinding = null;
		currentTexture0 = null;
		currentFramebuffer = null;
		currentBlendMode = null;
		currentActiveTextureUnit = -1;
		currentBoundTextures.resize(0);
		currentBoundTextureTargets.resize(0);
		currentScissorEnabled = false;
		currentScissorX = -1;
		currentScissorY = -1;
		currentScissorWidth = -1;
		currentScissorHeight = -1;
		currentViewportX = -1;
		currentViewportY = -1;
		currentViewportWidth = -1;
		currentViewportHeight = -1;
		currentColorMaskR = false;
		currentColorMaskG = false;
		currentColorMaskB = false;
		currentColorMaskA = false;
		colorMaskDirty = true;
		stencilRestoreStateDirty = true;
		currentStencilRestoreEnabled = false;
		currentStencilRestoreReference = -1;
	}

	public function dispose():Void
	{
		detachVertexBufferAttributes(ownedVertexBuffers());
		detachOwnedProgram();
		detachOwnedTextures();
		for (state in managedDrawStates) state.release();
		managedDrawStates.resize(0); managedDrawDepth = 0;
		for (handle in geometryStreams) handle.eachBuffer(buffer -> resources.deleteBuffer(buffer));
		forgetGeometryStreams();
		#if (cpp && windows)
		gx.display._internal.NanoVGCanvasRenderer.invalidateSharedResources(this);
		#end
		clearRetainedBatches();
		clearRenderTargetHandles();
		clearDistanceFieldPrograms();
		clearFilterPrograms();
		clearShaderMaterialPrograms();
		clearTextureArrayHandles();
		clearTextureHandles();

		if (program != null)
		{
			resources.deleteProgram(program);
		}
		if (simpleQuadProgram != null)
		{
			resources.deleteProgram(simpleQuadProgram);
		}
		if (videoYuvProgram != null)
		{
			resources.deleteProgram(videoYuvProgram);
		}
		if (directMeshProgram != null && directMeshProgram.program != null)
		{
			resources.deleteProgram(directMeshProgram.program);
		}
		if (arrayProgram != null && arrayProgram.program != null)
		{
			resources.deleteProgram(arrayProgram.program);
		}
		if (particleProgram != null && particleProgram.program != null)
		{
			resources.deleteProgram(particleProgram.program);
		}
		if (particleArrayProgram != null && particleArrayProgram.program != null)
		{
			resources.deleteProgram(particleArrayProgram.program);
		}
		for (programHandle in particleMultiSamplerPrograms)
		{
			if (programHandle != null && programHandle.program != null)
			{
				resources.deleteProgram(programHandle.program);
			}
		}
		for (programHandle in multiSamplerPrograms)
		{
			if (programHandle != null && programHandle.program != null)
			{
				resources.deleteProgram(programHandle.program);
			}
		}
		for (programHandle in multiArraySamplerPrograms)
		{
			if (programHandle != null && programHandle.program != null)
			{
				resources.deleteProgram(programHandle.program);
			}
		}

		if (vertexBuffer != null)
		{
			resources.deleteBuffer(vertexBuffer);
		}
		if (samplingBuffer != null) resources.deleteBuffer(samplingBuffer);
		if (selectorBuffer != null)
		{
			resources.deleteBuffer(selectorBuffer);
		}
		if (secondarySelectorBuffer != null)
		{
			resources.deleteBuffer(secondarySelectorBuffer);
		}
		if (particleInstanceBuffer != null)
		{
			resources.deleteBuffer(particleInstanceBuffer);
		}
		if (simpleQuadVertexBuffer != null)
		{
			resources.deleteBuffer(simpleQuadVertexBuffer);
		}
		if (textureWriteFramebuffer != null)
		{
			resources.deleteFramebuffer(textureWriteFramebuffer);
		}

		if (indexBuffer != null)
		{
			resources.deleteBuffer(indexBuffer);
		}
		if (canonicalQuadIndexBuffer != null)
		{
			resources.deleteBuffer(canonicalQuadIndexBuffer);
		}

		invalidate();
	}

	public function releaseTextureData(data:TextureData):Void
	{
		if (data == null) return;
		if (data.arrayFamily != null) releaseTextureArrayLayer(data);

		if (data.isRenderTarget())
		{
			releaseRenderTargetHandle(data.renderTarget);
			return;
		}

		var handle = textureHandles.get(data);

		if (handle == null)
		{
			data.__unregisterContext(this);
			return;
		}

		releaseTextureHandle(data, handle);
	}

	public function prepareTexture(texture:Texture):TextureHandle
	{
		if (texture == null || texture.data == null) return null;
		ensureInitialized();
		return uploadTexture(texture.data);
	}

	public function prepareTextureUploads():Void
	{
		if (isFrameActive()) throw new StateError("Prepare texture uploads outside rendering.");
		ensureInitialized();
	}

	public function supportsTextureUpload(spec:gx.rendering.TextureUploadSpec):Bool
	{
		if (spec == null) return false;
		#if (js && html5)
		// WebGL's BPTC extension requires the published level-zero dimensions to be multiples of four.
		if (spec.family == PackedTextureVariantFamily.BC7 && ((spec.width & 3) != 0 || (spec.height & 3) != 0)) return false;
		#end
		return switch (spec.family)
		{
			case PackedTextureVariantFamily.RAW: true;
			case PackedTextureVariantFamily.BC7: immutableTextureStorageSupported && blockUploadBC7Supported;
			case PackedTextureVariantFamily.ASTC: immutableTextureStorageSupported && blockUploadASTCSupported;
			case _: false;
		};
	}

	public function beginTextureUpload(spec:gx.rendering.TextureUploadSpec):gx.rendering.ITextureUploadSession
	{
		if (isFrameActive()) throw new StateError("Begin strip uploads outside rendering.");
		if (spec == null) throw new ArgumentError("An upload specification is required.");
		ensureInitialized();
		if (!supportsTextureUpload(spec)) throw new RenderError("The active GL context cannot allocate bounded uploads for " + spec.family + ".");
		if (spec.width > getMaxTextureSize() || spec.height > getMaxTextureSize()) throw new ArgumentError("Upload exceeds texture size limits.");
		var options = spec.options();
		var data = new TextureData(spec.width, spec.height, null, options.premultipliedAlpha, null, options);
		data.uploadOnly = true;
		data.uploadSpec = spec;
		var texture = new Texture(data);
		var native = resources.createTexture();
		try
		{
			drainGlErrors(); bindTexture0(native); GL.pixelStorei(GL.UNPACK_ALIGNMENT, 1);
			GL.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_MIN_FILTER, GL.LINEAR);
			GL.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_MAG_FILTER, GL.LINEAR);
			GL.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_WRAP_S, GL.CLAMP_TO_EDGE);
			GL.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_WRAP_T, GL.CLAMP_TO_EDGE);
			if (spec.isCompressed)
			{
				GL.texStorage2D(GL.TEXTURE_2D, 1, spec.internalFormat, spec.width, spec.height);
				// Lime's optional native entry point can be absent without setting a GL error.
				var immutable:Dynamic = GL.getTexParameter(GL.TEXTURE_2D, 0x912F);
				if (immutable != true && immutable != 1) throw new RenderError("Compressed immutable storage was not allocated.");
			}
			else glTexImage2DCompat(GL.TEXTURE_2D, 0, GL.RGBA, spec.width, spec.height, 0, GL.RGBA, GL.UNSIGNED_BYTE, null);
			var error = GL.getError();
			if (error != GL.NO_ERROR) throw new RenderError("Strip upload allocation failed: " + error);
		}
		catch (error:Dynamic)
		{
			resources.deleteTexture(native); texture.dispose(); invalidateRenderStateCache();
			throw error;
		}
		var handle = createTextureHandle(native, spec.width, spec.height, false, false, false, GL.TEXTURE_2D);
		handle.uploadPending = true;
		textureHandles.set(data, handle); data.__registerContext(this, handle);
		textureMemory.set(handle, 0, spec.byteLength);
		return new GLTextureUploadSession(this, texture, handle, contextGeneration, spec);
	}
	public function allocateRegionTexture(spec:gx.rendering.TextureUploadSpec):Texture
	{
		// The same storage as a strip upload, published at once: its owner writes regions and samples only those
		var session:GLTextureUploadSession = cast beginTextureUpload(spec);
		var texture = @:privateAccess session.texture;
		var handle = textureHandles.get(texture.data);
		handle.uploadPending = false;
		handle.sourceRevision = texture.data.contentRevision;
		@:privateAccess session.texture = null;
		return texture;
	}
	public function writeTextureRegion(texture:Texture, x:Int, y:Int, width:Int, height:Int, bytes:haxe.io.Bytes, offset:Int, length:Int):Void
	{
		if (isFrameActive()) throw new StateError("Write texture regions outside rendering.");
		var data = texture != null ? texture.data : null;
		var handle = data != null ? textureHandles.get(data) : null;
		var spec = data != null ? data.uploadSpec : null;
		if (handle == null || spec == null || !data.uploadOnly || data.disposed) throw new StateError("Not a live region texture of this context.");
		if (x < 0 || y < 0 || width <= 0 || height <= 0 || x + width > handle.width || y + height > handle.height)
			throw new ArgumentError("Texture region out of bounds.");
		if (spec.isCompressed && ((x % spec.blockWidth) != 0 || (y % spec.blockHeight) != 0
			|| ((width % spec.blockWidth) != 0 && x + width != handle.width) || ((height % spec.blockHeight) != 0 && y + height != handle.height)))
			throw new ArgumentError("Compressed texture regions must be block-aligned.");
		var expected = spec.isCompressed
			? Math.ceil(width / spec.blockWidth) * Math.ceil(height / spec.blockHeight) * spec.blockBytes
			: width * height * 4;
		if (bytes == null || offset < 0 || length != expected || offset > bytes.length - length) throw new ArgumentError("Invalid texture region bytes.");
		bindTexture0(cast handle.native); GL.pixelStorei(GL.UNPACK_ALIGNMENT, 1); drainGlErrors();
		var view = UInt8Array.fromBytes(bytes, offset, length);
		if (spec.isCompressed)
		{
			#if (js && html5)
			GL.compressedTexSubImage2DWEBGL(GL.TEXTURE_2D, 0, x, y, width, height, spec.internalFormat, view);
			#else
			GL.compressedTexSubImage2D(GL.TEXTURE_2D, 0, x, y, width, height, spec.internalFormat, length, DataPointer.fromArrayBufferView(view));
			#end
		}
		else glTexSubImage2DCompat(GL.TEXTURE_2D, 0, x, y, width, height, GL.RGBA, GL.UNSIGNED_BYTE, view);
		var error = GL.getError();
		if (error != GL.NO_ERROR) throw new RenderError("Texture region write failed: " + error);
		textureUploadCount++;
	}
	public function prepareTextureArrayBinding(family:TextureArrayFamily,layer:Int):TextureHandle {
		if(family==null || layer<0 || layer>=family.layerCount || family.getTextureDataAt(layer)==null || family.getTextureDataAt(layer).disposed)
			throw new ArgumentError("External array binding requires a live family layer.");
		ensureInitialized();
		var handle=textureArrayHandles.get(family);
		if(handle!=null && handle.layerPreparations!=null && handle.layerPreparations.exists(family.getTextureDataAt(layer)))
			throw new StateError("Complete explicit layer preparation before binding its layer.");
		return uploadTextureArrayFamily(family);
	}
	public function cancelTexturePreparation(data:TextureData):Void {
		if(isFrameActive())throw new StateError("Texture preparation cancellation must occur outside rendering.");
		var handle=textureHandles.get(data);
		if(handle!=null)releaseTextureHandle(data,handle);
	}
	public function prepareTextureData(data:TextureData,maxUploadBytes:Int):gx.textures.TextureArrayPreparationStep {
		if(isFrameActive())throw new StateError("Texture preparation must occur outside rendering.");
		if(maxUploadBytes<0)throw new ArgumentError("Texture preparation budget must be non-negative.");
		ensureInitialized();
		var handle=textureHandles.get(data);
		if(handle!=null && handle.pixelPreparation==null) {
			if(handle.sourceRevision==data.contentRevision && handle.width==data.width && handle.height==data.height)
				return new gx.textures.TextureArrayPreparationStep(true);
			releaseTextureHandle(data,handle);handle=null;
		}
		if(handle==null) {
			var plan=new gx.textures._internal.TexturePixelPreparation(data);
			if(maxUploadBytes<data.width*4)return new gx.textures.TextureArrayPreparationStep(false);
			var nativeTexture=resources.createTexture();drainGlErrors();bindTexture0(nativeTexture);
			GL.pixelStorei(GL.UNPACK_ALIGNMENT,1);
			GL.texParameteri(GL.TEXTURE_2D,GL.TEXTURE_MIN_FILTER,GL.LINEAR);GL.texParameteri(GL.TEXTURE_2D,GL.TEXTURE_MAG_FILTER,GL.LINEAR);
			GL.texParameteri(GL.TEXTURE_2D,GL.TEXTURE_WRAP_S,GL.CLAMP_TO_EDGE);GL.texParameteri(GL.TEXTURE_2D,GL.TEXTURE_WRAP_T,GL.CLAMP_TO_EDGE);
			glTexImage2DCompat(GL.TEXTURE_2D,0,GL.RGBA,data.width,data.height,0,GL.RGBA,GL.UNSIGNED_BYTE,null);
			var error=GL.getError();
			if(error!=GL.NO_ERROR){resources.deleteTexture(nativeTexture);invalidateRenderStateCache();throw new RenderError("Texture preparation allocation failed: "+error);}
			handle=createTextureHandle(nativeTexture,data.width,data.height,false,false,false,GL.TEXTURE_2D);
			handle.pixelPreparation=plan;textureHandles.set(data,handle);data.__registerContext(this,handle);
			var allocated=data.width*1.0*data.height*4;
			textureMemory.set(handle,0,allocated);
			return new gx.textures.TextureArrayPreparationStep(false,0,allocated);
		}
		var plan=handle.pixelPreparation;
		if(!plan.matches()){releaseTextureHandle(data,handle);throw new StateError("Texture preparation pixels changed.");}
		bindTexture0(cast handle.native);GL.pixelStorei(GL.UNPACK_ALIGNMENT,1);drainGlErrors();
		var uploaded=0,part=plan.next(maxUploadBytes);
		while(part!=null) {
			var bytes=UInt8Array.fromBytes(data.__pixelRegionBytes(part));
			glTexSubImage2DCompat(GL.TEXTURE_2D,0,0,Std.int(part.y),Std.int(part.width),Std.int(part.height),GL.RGBA,GL.UNSIGNED_BYTE,bytes);
			var error=GL.getError();
			if(error!=GL.NO_ERROR){releaseTextureHandle(data,handle);throw new RenderError("Texture preparation upload failed: "+error);}
			plan.acknowledge(part);uploaded+=bytes.length;textureUploadCount++;
			part=plan.next(maxUploadBytes-uploaded);
		}
		if(plan.complete){handle.sourceRevision=plan.revision;handle.pixelPreparation=null;}
		return new gx.textures.TextureArrayPreparationStep(plan.complete,uploaded);
	}
	public function cancelTextureArrayPreparation(family:TextureArrayFamily):Void {
		if(isFrameActive())throw new StateError("Array preparation cancellation must occur outside rendering.");
		releaseTextureArrayHandle(family);
	}
	public function supportsTextureArraySource(data:TextureData):Bool {
		if (!textureArraysSupported || !gx.textures.TexturePayloadSnapshot.canBorrow(data)) return false;
		if(data.uploadOnly)return data.uploadSpec.rowBytes<=gx.textures._internal.TextureArrayPreparation.RELOAD_STAGING_BYTES && supportsTextureUpload(data.uploadSpec);
		if(!data.isCompressed())return true;
		if(!immutableTextureStorageSupported)return false;
		#if (js && html5)
		if (data.compressed.family==PackedTextureVariantFamily.BC7 && ((data.width & 3)!=0 || (data.height & 3)!=0)) return false;
		#end
		return data.compressed.family==PackedTextureVariantFamily.BC7 ? blockUploadBC7Supported : blockUploadASTCSupported;
	}
	/** Optional optimization for compatible resident compressed originals. Reload recipes remain
	 * required; disable to profile the bounded source path. Requires the matching Lime binding.
	 */
	public var compressedTextureCopiesEnabled:Bool = true;
	private var copyImageSupported:Bool = false;
	private var textureCopyCount:Int = 0;
	private var textureCopiedBytes:Float = 0;
	public function getTextureCopyCount():Int return textureCopyCount;
	public function getTextureCopiedBytes():Float return textureCopiedBytes;
	public function supportsCompressedTextureCopy():Bool return copyImageSupported;
	private function residentCompressedCopyHandle(data:TextureData,level:Int):TextureHandle {
		if(!compressedTextureCopiesEnabled || !copyImageSupported || data==null || !data.isCompressed())return null;
		if(data.borrowedPayload!=null) {
			if(!data.borrowedPayload.matches())return null;
			data=data.borrowedPayload.data;
		}
		var source=textureHandles.get(data);
		return source!=null && source.native!=null && !source.uploadPending && source.pixelPreparation==null
			&& source.sourceRevision==data.contentRevision && source.glTarget==GL.TEXTURE_2D
			&& source.width==data.width && source.height==data.height && (level==0 || source.hasMipMaps) ? source : null;
	}
	private function residentCompressedCopy(data:TextureData,level:Int):Bool return residentCompressedCopyHandle(data,level)!=null;
	private function copyCompressedArrayRegion(region:gx.textures._internal.TextureArrayPreparation.TextureArrayPreparationRegion,target:TextureHandle):Bool {
		#if (lime_cffi && !macro && (cpp || neko || hl) && !html5)
		var sourceHandle=residentCompressedCopyHandle(region.data,region.level);if(sourceHandle==null)return false;
		var source:GLTexture=cast sourceHandle.native,destination:GLTexture=cast target.native,rect=region.rect;
		GL.copyImageSubData(source,GL.TEXTURE_2D,region.level,0,Std.int(rect.y),0,
			destination,GL.TEXTURE_2D_ARRAY,region.level,0,Std.int(rect.y),region.layer,Std.int(rect.width),Std.int(rect.height),1);
		var error=GL.getError();
		if(error!=GL.NO_ERROR) { copyImageSupported=false; return false; }
		textureCopyCount++;textureCopiedBytes+=region.byteLength;return true;
		#else
		return false;
		#end
	}
	public function prepareTextureArray(family:TextureArrayFamily,maxUploadBytes:Int,?deadline:Float):gx.textures.TextureArrayPreparationStep {
		if(isFrameActive())throw new StateError("Array preparation must occur outside rendering.");
		if(maxUploadBytes<0)throw new ArgumentError("Array preparation budget must be non-negative.");
		if(deadline!=null && !Math.isFinite(deadline))throw new ArgumentError("Array preparation deadline must be finite or omitted.");
		ensureInitialized();
		if(!supportsTextureArrays())throw new RenderError("Texture arrays are not supported.");
		if(deadline!=null && TimeTools.nowSeconds()>=deadline)return new gx.textures.TextureArrayPreparationStep(false);
		var handle=textureArrayHandles.get(family),allocated:Float=0,uploaded=0,copied=0;
		if(handle!=null && handle.preparation==null) {
			var current=handle.layerSources.length==family.layerCount;
			if(current)for(i in 0...family.layerCount) {
				var data=family.getTextureDataAt(i);
				if(data!=null && (data!=handle.layerSources[i] || data.contentRevision!=handle.layerRevisions[i]))current=false;
			}
			if(current)return new gx.textures.TextureArrayPreparationStep(true);
			releaseTextureArrayHandle(family);handle=null;
		}
		if(handle==null || handle.preparationStoragePending) {
			// a staged plan reads the members' encoded bytes as it goes, so released ones come back first
			for(i in 0...family.layerCount) {
				var member=family.getTextureDataAt(i);
				if(member!=null && member.compressed!=null && !member.compressed.ensureBytes())
					throw new RenderError("Compressed texture `"+member.compressed.sourcePath+"` released its bytes and could not read them again.");
			}
			Profile.begin(ZONE_ARRAY_ALLOCATION);
			var step:gx.textures.TextureArrayPreparationStep;
			try step=allocatePreparedTextureArray(family,maxUploadBytes,deadline,handle)
			catch(error:Dynamic){Profile.end(ZONE_ARRAY_ALLOCATION);throw error;}
			Profile.end(ZONE_ARRAY_ALLOCATION);return step;
		}
		var plan=handle.preparation;
		if(!plan.matches()) { releaseTextureArrayHandle(family);throw new StateError("Array preparation membership or pixels changed."); }
		if(plan.needsReloadBuffer && !copyImageSupported && maxUploadBytes>=plan.minimumRowBytes && arrayReloadBuffer==null)
			arrayReloadBuffer=haxe.io.Bytes.alloc(gx.textures._internal.TextureArrayPreparation.RELOAD_STAGING_BYTES);
		var region=nextArrayPreparationRegion(plan,family,maxUploadBytes,deadline);
		// A short allowance, pending input or expired deadline can yield no rows. Do not
		// synchronize driver state until there is an actual transfer to submit.
		if(region!=null) {
			bindTexture0(cast handle.native,false,GL.TEXTURE_2D_ARRAY);GL.pixelStorei(GL.UNPACK_ALIGNMENT,1);drainGlErrors();
		}
		while(region!=null) {
			var rect=region.rect;
			if(region.gpuCopy==true) {
				if(!copyCompressedArrayRegion(region,handle)) {
					// Retry these unacknowledged rows through the bounded source path. No partial
					// family is sampled, and failed copies never advance row/revision state.
					copyImageSupported=false;
					region=nextArrayPreparationRegion(plan,family,maxUploadBytes-uploaded,deadline);continue;
				}
				copied+=region.byteLength;
			} else if (family.isCompressedFamily()) {
				var view=UInt8Array.fromBytes(region.bytes,region.byteOffset,region.byteLength);
				#if (js && html5)
				GL.compressedTexSubImage3DWEBGL(GL.TEXTURE_2D_ARRAY,region.level,0,Std.int(rect.y),region.layer,
					Std.int(rect.width),Std.int(rect.height),1,family.compressedInternalFormat,view);
				#else
				GL.compressedTexSubImage3D(GL.TEXTURE_2D_ARRAY,region.level,0,Std.int(rect.y),region.layer,
					Std.int(rect.width),Std.int(rect.height),1,family.compressedInternalFormat,region.byteLength,DataPointer.fromArrayBufferView(view));
				#end
			} else {
				var bytes=UInt8Array.fromBytes(region.bytes,region.byteOffset,region.byteLength);
				glTexSubImage3DCompat(GL.TEXTURE_2D_ARRAY,0,0,Std.int(rect.y),region.layer,Std.int(rect.width),Std.int(rect.height),1,GL.RGBA,GL.UNSIGNED_BYTE,bytes);
			}
			var error=GL.getError();
			if(error!=GL.NO_ERROR) { releaseTextureArrayHandle(family);throw new RenderError("Array preparation upload failed: "+error); }
			plan.acknowledge(region);uploaded+=region.byteLength;if(region.gpuCopy!=true)textureUploadCount++;
			if(plan.layerComplete(region.layer))handle.layerRevisions[region.layer]=region.revision;
			region=nextArrayPreparationRegion(plan,family,maxUploadBytes-uploaded,deadline);
		}
		var complete=plan.complete;
		if(complete){plan.dispose();handle.preparation=null;}
		return new gx.textures.TextureArrayPreparationStep(complete,uploaded,allocated,copied);
	}
	private function allocatePreparedTextureArray(family:TextureArrayFamily,maxUploadBytes:Int,deadline:Null<Float>,handle:TextureHandle):gx.textures.TextureArrayPreparationStep {
		var phase=ZONE_ARRAY_VALIDATE;
		Profile.begin(phase);
		try {
			var plan=handle!=null ? handle.preparation : new gx.textures._internal.TextureArrayPreparation(family);
			if(handle!=null && (plan==null || !plan.matches()))throw new StateError("Array allocation membership or pixels changed.");
			for(data in plan.sources)if(data!=null && !supportsTextureArraySource(data))
				throw new RenderError("Staged array source is unsupported for this format/layout/transport.");
			Profile.end(phase);phase=0;
			if(maxUploadBytes<plan.minimumRowBytes || (deadline!=null && TimeTools.nowSeconds()>=deadline))return new gx.textures.TextureArrayPreparationStep(false,0,0,0,handle!=null);
			if(handle==null) {
				phase=ZONE_ARRAY_CREATE;Profile.begin(phase);
				var nativeTexture=resources.createTexture();
				Profile.end(phase);phase=ZONE_ARRAY_REGISTER;Profile.begin(phase);
				if(nativeTexture==null)throw new RenderError("Array preparation could not create a texture.");
				handle=createTextureHandle(nativeTexture,family.width,family.height,family.mipMapping,false,false,GL.TEXTURE_2D_ARRAY,family.layerCount);
				handle.preparation=plan;handle.preparationStoragePending=true;handle.layerSources=plan.sources.copy();handle.layerRevisions=[for(_ in plan.sources)-1];
				textureArrayHandles.set(family,handle);for(data in plan.sources)if(data!=null)data.__registerContext(this);
				textureMemory.set(handle,1,0);Profile.end(phase);phase=0;
			}
			// A driver name can be expensive. Retain it unpublished rather than starting
			// storage after the caller's cooperative deadline has already elapsed.
			if(deadline!=null && TimeTools.nowSeconds()>=deadline)return new gx.textures.TextureArrayPreparationStep(false,0,0,0,true);
			// Error state and bindings are context-global, not durable preparation progress.
			// Keep precheck/setup/storage/verification together: yielding after a slow error
			// query would repeat it on every frame and can starve allocation indefinitely.
			phase=ZONE_ARRAY_PRECHECK;Profile.begin(phase);drainGlErrors();Profile.end(phase);phase=0;
			phase=ZONE_ARRAY_SETUP;Profile.begin(phase);
			bindTexture0(cast handle.native,false,GL.TEXTURE_2D_ARRAY);GL.pixelStorei(GL.UNPACK_ALIGNMENT,1);
			configureArrayTextureSampling(family.width,family.height,family.mipMapping,false);
			Profile.end(phase);phase=0;
			phase=ZONE_ARRAY_STORAGE;Profile.begin(phase);
			if(family.isCompressedFamily()) {
				GL.texStorage3D(GL.TEXTURE_2D_ARRAY,family.compressedMipLevelCount,family.compressedInternalFormat,family.width,family.height,family.layerCount);
				GL.texParameteri(GL.TEXTURE_2D_ARRAY,GL.TEXTURE_MAX_LEVEL,family.compressedMipLevelCount-1);
			} else glTexImage3DCompat(GL.TEXTURE_2D_ARRAY,0,getArrayTextureInternalFormat(),family.width,family.height,family.layerCount,0,GL.RGBA,GL.UNSIGNED_BYTE,null);
			Profile.end(phase);phase=ZONE_ARRAY_ERRORS;Profile.begin(phase);
			var error=GL.getError();
			Profile.end(phase);phase=ZONE_ARRAY_VERIFY;Profile.begin(phase);
			if(error==GL.NO_ERROR && family.isCompressedFamily()) {
				var immutable:Dynamic=GL.getTexParameter(GL.TEXTURE_2D_ARRAY,0x912F);
				if(immutable!=true && immutable!=1)error=GL.INVALID_OPERATION;
			}
			if(error!=GL.NO_ERROR)throw new RenderError("Array preparation allocation failed: "+error);
			Profile.end(phase);phase=ZONE_ARRAY_REGISTER;Profile.begin(phase);
			handle.preparationStoragePending=false;textureMemory.set(handle,1,plan.byteLength);Profile.end(phase);phase=0;
			// Allocation and transfer remain separate scheduling units.
			return new gx.textures.TextureArrayPreparationStep(false,0,plan.byteLength);
		} catch(error:Dynamic){if(phase!=0)Profile.end(phase);releaseTextureArrayHandle(family);invalidateRenderStateCache();throw error;}
	}
	private function nextArrayPreparationRegion(plan:gx.textures._internal.TextureArrayPreparation,family:TextureArrayFamily,budget:Int,deadline:Null<Float>):gx.textures._internal.TextureArrayPreparation.TextureArrayPreparationRegion {
		try {
			// Copy selection does not allocate staging or open a recipe. Allocate the shared strip
			// only if resident-copy selection declined for an actual reloadable layer.
			var selectCopy=copyImageSupported && compressedTextureCopiesEnabled && family.isCompressedFamily() ? residentCompressedCopy : null;
			var region=plan.next(budget,arrayReloadBuffer,deadline,selectCopy);
			if(region==null && plan.needsReloadBuffer && arrayReloadBuffer==null && budget>=plan.minimumRowBytes
				&& (deadline==null || TimeTools.nowSeconds()<deadline)) {
				arrayReloadBuffer=haxe.io.Bytes.alloc(gx.textures._internal.TextureArrayPreparation.RELOAD_STAGING_BYTES);
				region=plan.next(budget,arrayReloadBuffer,deadline,selectCopy);
			}
			return region;
		} catch(error:Dynamic){releaseTextureArrayHandle(family);throw error;}
	}

	public function cancelTextureArrayLayerRefresh(data:TextureData):Void {
		if (isFrameActive()) throw new StateError("Layer refresh cancellation must occur outside rendering.");
		if (data == null || data.arrayFamily == null) return;
		var handle = textureArrayHandles.get(data.arrayFamily);
		if (handle != null && handle.layerPreparations != null) handle.layerPreparations.remove(data);
	}

	public function refreshTextureArrayLayer(data:TextureData, maxUploadBytes:Int):gx.textures.TextureArrayPreparationStep {
		if (isFrameActive()) throw new StateError("Layer refresh must occur outside rendering.");
		if (maxUploadBytes < 0 || data == null || data.arrayFamily == null)
			throw new ArgumentError("Layer refresh requires an array member and non-negative byte budget.");
		ensureInitialized();
		var family = data.arrayFamily, layer = data.arrayFamilyLayer, handle = textureArrayHandles.get(family);
		if (!supportsTextureArrays() || handle == null || handle.preparation != null || handle.native == null
			|| layer < 0 || layer >= handle.layerSources.length || handle.layerSources[layer] != data
			|| handle.width != family.width || handle.height != family.height || handle.layerCount != family.layerCount)
			throw new StateError("Layer refresh requires existing compatible prepared storage.");
		if (handle.layerRevisions[layer] == data.contentRevision) return new gx.textures.TextureArrayPreparationStep(true);
		if (handle.layerPreparations == null) handle.layerPreparations = new ObjectMap();
		var plan = handle.layerPreparations.get(data);
		if (plan == null || !plan.matches()) {
			var dirty = data.__dirtyPixelsSince(handle.layerRevisions[layer]);
			plan = new gx.textures._internal.TextureLayerPreparation(data,
				dirty != null ? dirty : new Rectangle(0, 0, data.width, data.height));
			handle.layerPreparations.set(data, plan);
		}
		// Preserve the old acknowledged GPU revision until the entire region succeeds. Ordinary
		// peer draws skip this layer instead of finishing it implicitly with an unlimited upload.
		bindTexture0(cast handle.native, false, GL.TEXTURE_2D_ARRAY);
		GL.pixelStorei(GL.UNPACK_ALIGNMENT, 1); drainGlErrors();
		var uploaded = 0, part = plan.next(maxUploadBytes);
		while (part != null) {
			var bytes = UInt8Array.fromBytes(data.__pixelRegionBytes(part));
			glTexSubImage3DCompat(GL.TEXTURE_2D_ARRAY, 0, Std.int(part.x), Std.int(part.y), layer,
				Std.int(part.width), Std.int(part.height), 1, GL.RGBA, GL.UNSIGNED_BYTE, bytes);
			var error = GL.getError();
			if (error != GL.NO_ERROR) throw new RenderError("Layer refresh upload failed: " + error);
			plan.acknowledge(part); uploaded += bytes.length;
			handle.regionalUploadCount++; handle.regionalUploadBytes += bytes.length; textureUploadCount++;
			part = plan.next(maxUploadBytes - uploaded);
		}
		if (plan.complete) {
			handle.layerRevisions[layer] = plan.revision;
			handle.layerPreparations.remove(data);
		}
		return new gx.textures.TextureArrayPreparationStep(plan.complete, uploaded);
	}

	public function releaseVideo(video:Video):Void
	{
		if (video == null) return;

		#if (cpp || hl)
		if (video.nativeVideo != null)
		{
			invalidateRenderStateCache();
		}
		releaseNativeVideoPlaneSurfaces(video);
		releaseNativeVideoOutputSurface(video);
		#end

		#if (js && html5)
		if (video.__webTexture != null && video.__webTextureGeneration == contextGeneration)
		{
			for (unit in 0...currentBoundTextures.length)
			{
				if (currentBoundTextures[unit] == cast video.__webTexture)
				{
					bindTextureAt(unit, null, false, GL.TEXTURE_2D);
				}
			}
			resources.deleteTexture(cast video.__webTexture);
		}
		video.__webTexture = null;
		video.__webTextureGeneration = -1;
		video.__webTextureTime = -1.0;
		video.__webTextureWidth = 0;
		video.__webTextureHeight = 0;
		video.__webTextureDirty = true;
		#end
	}

	public function invalidateTextureArrayFamily(family:TextureArrayFamily):Void
	{
		if (family == null) return;
		// The storage is kept where what changed can be sent by itself, which is done at the next draw: some of a layer,
		// or all of one that another page has now. Other sizes, mip maps and compressed data are sent whole.
		var handle = textureArrayHandles.get(family);
		if (handle != null && !canKeepTextureArray(handle, family)) releaseTextureArrayHandle(family);
	}

	private function canKeepTextureArray(handle:TextureHandle, family:TextureArrayFamily):Bool
	{
		if (handle.preparation != null || handle.width != family.width || handle.height != family.height
			|| handle.layerSources.length != family.layerCount) return false;
		var live = false;
		for (layer in 0...family.layerCount)
		{
			var data = family.getTextureDataAt(layer);
			if (data == null) continue;
			live = true;
			// A family that is being disposed says so before it lets go of its layers
			if (data.arrayFamily != family || data.arrayFamilyLayer != layer) return false;
			if (canSendTextureArrayLayer(family, data)) continue;
			// What is drawn into a texture on the graphics card changes without its revision
			if (data != handle.layerSources[layer] || data.__revision != handle.layerRevisions[layer] || !data.isCompressed() && data.pixels == null)
				return false;
		}
		return live;
	}

	/** Whether a layer can be written from its own pixels while the others stay. */
	private function canSendTextureArrayLayer(family:TextureArrayFamily, data:TextureData):Bool
	{
		return !family.isCompressedFamily() && !family.mipMapping && !data.uploadOnly && !data.isRenderTarget() && !data.isCompressed() && data.pixels != null
			&& data.pixels.length >= family.width * family.height * 4;
	}

	/** Gives up the layer of `data`, and the array with its last one. */
	private function releaseTextureArrayLayer(data:TextureData):Void
	{
		var family = data.arrayFamily, handle = textureArrayHandles.get(family), live = false;
		if (handle == null) return;
		if (handle.layerPreparations != null) handle.layerPreparations.remove(data);
		for (layer in 0...handle.layerSources.length)
		{
			var source = handle.layerSources[layer];
			if (source == data)
			{
				handle.layerSources[layer] = null;
				handle.layerRevisions[layer] = -1;
			}
			else if (source != null && !source.disposed) live = true;
		}
		if (!live || handle.preparation != null || !canSendTextureArrayLayer(family, data)) releaseTextureArrayHandle(family);
	}

	public function setGraphicsProfilePolicy(profile:GraphicsProfile, allowFallback:Bool):Void
	{
		if (profile == null) profile = GraphicsProfile.AUTO;
		var changed = requestedGraphicsProfile != profile || allowGraphicsProfileFallback != allowFallback;
		requestedGraphicsProfile = profile;
		allowGraphicsProfileFallback = allowFallback;
		if (changed && program != null)
		{
			invalidate();
		}
	}

	public function beginFrame(viewport:Viewport, hostTransform:Matrix, clearColor:Int, clearAlpha:Float, clear:Bool, ?target:RenderTarget):Void
	{
		ensureInitialized();
		geometryStreamIndex = 0;

		drawCallCount = 0;
		frameMetrics.reset();
		renderedQuadCount = 0;
		textureUploadCount = 0;
		dynamicVertexBufferOrphaned = false;
		dynamicIndexBufferOrphaned = false;
		dynamicSelectorBufferOrphaned = false;
		dynamicSamplingBufferOrphaned = false;
		dynamicSecondarySelectorBufferOrphaned = false;
		dynamicParticleInstanceBufferOrphaned = false;
		activeVertexBuffer = null;
		activeSelectorBuffer = null;
		activeSecondarySelectorBuffer = null;
		activeParticleInstanceBuffer = null;
		activeIndexBuffer = null;
		if (target == null && windowFramebufferKnown)
		{
			// Bind, don't read back: reading GL state waits for every command queued before
			// it, which stalled frames 150-270 ms behind startup uploads and GPU load.
			GL.bindFramebuffer(GL.FRAMEBUFFER, windowFramebuffer);
			currentFramebuffer = windowFramebuffer;
		}
		else currentFramebuffer = GLBindings.framebuffer(GL.FRAMEBUFFER_BINDING);
		currentMaskDrawMode = false;
		currentBlendMode = null;
		currentProgramBinding = null;
		currentTexture0 = null;
		currentActiveTextureUnit = -1;
		currentBoundTextures.resize(0);
		currentBoundTextureTargets.resize(0);
		currentArrayBufferBinding = null;
		currentVertexArrayBinding = null;
		frameStateStack.resize(0);
		clipStateStack.resize(0);
		captureRetainedSupported = true;
		currentScissorEnabled = false;
		currentScissorX = 0;
		currentScissorY = 0;
		currentScissorWidth = 0;
		currentScissorHeight = 0;
		stencilReference = 0;
		currentStencilRestoreEnabled = false;
		currentStencilRestoreReference = -1;
		stencilRestoreStateDirty = true;
		currentColorMaskR = true;
		currentColorMaskG = true;
		currentColorMaskB = true;
		currentColorMaskA = true;
		colorMaskDirty = true;

		#if !(js && html5)
		GL.bindVertexArray(null);
		#end
		GL.disable(GL.CULL_FACE);
		GL.disable(GL.DEPTH_TEST);
		GL.enable(GL.BLEND);
		GL.disable(GL.SCISSOR_TEST);
		GL.disable(GL.STENCIL_TEST);
		setColorMask(true, true, true, true);
		useProgram(program);
		if (isUniformLocationValid(samplerLocation)) GL.uniform1i(samplerLocation, 0);
		if (isUniformLocationValid(texturedLocation)) GL.uniform1f(texturedLocation, 1.0);
		setMainMaskMode(false);

		pushRenderTarget(target, viewport, clearColor, clearAlpha, clear);
		frameActive = true;
		frameIsOpaqueWindow = target == null && clear && clearAlpha >= 1.0;
	}

	public inline function isFrameActive():Bool
	{
		// Standalone inline/offscreen drawing also owns a target stack. A filter
		// must nest its passes there, not beginFrame() and discard that stack.
		return frameActive || frameStateStack.length > 0;
	}

	public function beginOffscreenPass(viewport:Viewport, clearColor:Int, clearAlpha:Float, clear:Bool, target:RenderTarget, interop:Bool = false):Void
	{
		ensureInitialized();
		var restoreStandaloneState = currentProgramBinding == null;

		if (interop)
		{
			// External GL writers may disturb Graphaxe's transient buffer/program
			// bindings, so only the interop lane pays this reset cost.
			activeVertexBuffer = null;
			activeSelectorBuffer = null;
			activeSecondarySelectorBuffer = null;
			activeParticleInstanceBuffer = null;
			activeIndexBuffer = null;
			dynamicVertexBufferOrphaned = false;
			dynamicIndexBufferOrphaned = false;
			dynamicSelectorBufferOrphaned = false;
		dynamicSamplingBufferOrphaned = false;
			dynamicSecondarySelectorBufferOrphaned = false;
			dynamicParticleInstanceBufferOrphaned = false;
		}
		pushRenderTarget(target, viewport, clearColor, clearAlpha, clear);
		if (restoreStandaloneState)
		{
			prepareStandaloneOffscreenState();
		}
		else if (interop) restoreMainProgram();
	}

	public function switchOffscreenPass(viewport:Viewport, clearColor:Int, clearAlpha:Float, clear:Bool, target:RenderTarget, interop:Bool = false):Void
	{
		ensureInitialized();
		var restoreStandaloneState = currentProgramBinding == null;

		while (clipStateStack.length > 0)
		{
			popClipRect();
		}

		if (currentRenderTargetHandle != null)
		{
			resolveRenderTargetHandleIfNeeded(currentRenderTargetHandle);
		}

		if (target != null)
		{
			var targetHandle = ensureRenderTarget(target);
			applyFramebuffer(targetHandle.framebuffer);
			currentRenderTargetHandle = targetHandle;
			targetHandle.resolveDirty = targetHandle.resolveFramebuffer != null;
		}
		else if (frameStateStack.length > 0)
		{
			var currentState = frameStateStack[frameStateStack.length - 1];
			applyFramebuffer(currentState.framebuffer);
			currentRenderTargetHandle = currentState.renderTargetHandle;
		}

		if (viewport != null)
		{
			applyViewport(viewport.x, viewport.y, viewport.width, viewport.height);
		}

		setScissorState(false, 0, 0, 0, 0);
		restoreStencilState(0);
		setMainMaskMode(false);
		setColorMask(true, true, true, true);

		if (clear)
		{
			if (profilingEnabled && target != null) frameMetrics.renderTargetClearCount++;
			clearFramebuffer(
				clearColor,
				clearAlpha,
				target == null || target.useDepthStencil,
				target != null && target.texture != null && target.texture.data.premultipliedAlpha
			);
		}

		if (restoreStandaloneState)
		{
			prepareStandaloneOffscreenState();
		}
		else if (interop) restoreMainProgram();
	}

	public function beginExternalDraw(viewport:Viewport, interop:Bool = false):Void
	{
		ensureInitialized();
		if (viewport == null) return;
		if (captureRetainedFrame) captureRetainedSupported = false;

		flushCommands();

		var previousMaskDrawMode = currentMaskDrawMode;
		var previousScissorEnabled = currentScissorEnabled;
		var previousScissorX = currentScissorX;
		var previousScissorY = currentScissorY;
		var previousScissorWidth = currentScissorWidth;
		var previousScissorHeight = currentScissorHeight;
		var previousStencilReference = stencilReference;
		var restoreStandaloneState = currentProgramBinding == null;

		if (interop)
		{
			activeVertexBuffer = null;
			activeSelectorBuffer = null;
			activeSecondarySelectorBuffer = null;
			activeParticleInstanceBuffer = null;
			activeIndexBuffer = null;
			dynamicVertexBufferOrphaned = false;
			dynamicIndexBufferOrphaned = false;
			dynamicSelectorBufferOrphaned = false;
		dynamicSamplingBufferOrphaned = false;
			dynamicSecondarySelectorBufferOrphaned = false;
			dynamicParticleInstanceBufferOrphaned = false;
		}

		pushRenderTarget(null, viewport, 0x000000, 0.0, false);
		if (restoreStandaloneState)
		{
			prepareStandaloneOffscreenState();
		}
		else if (interop) restoreMainProgram();

		var nextScissorX = viewport.x;
		var nextScissorY = viewport.y;
		var nextScissorWidth = viewport.width;
		var nextScissorHeight = viewport.height;
		if (previousScissorEnabled)
		{
			var clipped = intersectScissor(nextScissorX, nextScissorY, nextScissorWidth, nextScissorHeight,
				previousScissorX, previousScissorY, previousScissorWidth, previousScissorHeight);
			nextScissorX = clipped.x;
			nextScissorY = clipped.y;
			nextScissorWidth = clipped.width;
			nextScissorHeight = clipped.height;
		}

		setScissorState(true, nextScissorX, nextScissorY, nextScissorWidth, nextScissorHeight);
		restoreStencilState(previousStencilReference);
		setMainMaskMode(previousMaskDrawMode);
		setColorMask(true, true, true, true);
	}

	public function beginManagedDraw():Void {
		if (!isFrameActive()) throw new StateError("Managed drawing requires an active target scope.");
		var state = managedDrawDepth < managedDrawStates.length ? managedDrawStates[managedDrawDepth] : null;
		if (state == null) { state = new ManagedDrawState(); managedDrawStates.push(state); }
		state.framebuffer = currentFramebuffer; state.target = currentRenderTargetHandle;
		state.blend = currentBlendMode; state.mask = currentMaskDrawMode; state.maskShapeOp = maskShapeOp; state.stencil = stencilReference;
		state.x = currentViewportX; state.y = currentViewportY;
		state.width = currentViewportWidth; state.height = currentViewportHeight;
		state.scissor = currentScissorEnabled; state.scissorX = currentScissorX; state.scissorY = currentScissorY;
		state.scissorWidth = currentScissorWidth; state.scissorHeight = currentScissorHeight;
		state.red = currentColorMaskR; state.green = currentColorMaskG; state.blue = currentColorMaskB; state.alpha = currentColorMaskA;
		managedDrawDepth++;
		// Never let a cooperating renderer rewrite a retained 2D VAO's attributes.
		#if !(js && html5)
		GL.bindVertexArray(null);
		currentVertexArrayBinding = null;
		#end
	}

	public function endManagedDraw():Void {
		if (managedDrawDepth == 0) throw new StateError("No managed draw scope is active.");
		var state = managedDrawStates[--managedDrawDepth];
		// Raw geometry/program/texture writes invalidate derived bindings, not the target scope.
		invalidateRenderStateCache();
		#if !(js && html5)
		GL.bindVertexArray(null);
		#end
		GL.bindBuffer(GL.ARRAY_BUFFER, null);
		GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER, null);
		GL.activeTexture(GL.TEXTURE0);
		GL.bindTexture(GL.TEXTURE_2D, null);
		currentActiveTextureUnit = 0;
		// Force even a null framebuffer: invalid cache state must not skip the back-buffer bind.
		GL.bindFramebuffer(GL.FRAMEBUFFER, state.framebuffer);
		currentFramebuffer = state.framebuffer; currentRenderTargetHandle = state.target;
		GL.disable(GL.CULL_FACE); GL.disable(GL.DEPTH_TEST); GL.depthMask(true);
		applyViewport(state.x, state.y, state.width, state.height);
		applyBlendMode(state.blend != null ? state.blend : BlendMode.NORMAL);
		setScissorState(state.scissor, state.scissorX, state.scissorY, state.scissorWidth, state.scissorHeight);
		setColorMask(state.red, state.green, state.blue, state.alpha);
		restoreStencilState(state.stencil);
		restoreMainProgram();
		setMainMaskMode(state.mask);
		// The rest of a mask's shape is still to come
		if (state.mask) takeMaskShape(state.maskShapeOp);
		state.release();
		collectRetiredRenderTargets();
	}

	public function beginRetainedFrameCapture(sceneRevision:Int):Void
	{
		captureRetainedFrame = true;
		captureRetainedSupported = true;
		captureDrawCallStart = drawCallCount;
		captureSceneRevision = sceneRevision;
		retainedSceneRevision = -1;
		clearRetainedBatches();
	}

	public function copyCurrentRenderTargetToTexture(texture:Texture, sourceRect:Rectangle, ?out:Rectangle):Rectangle
	{
		ensureInitialized();
		if (texture == null || texture.data == null || !texture.data.isRenderTarget())
		{
			throw new ArgumentError("copyCurrentRenderTargetToTexture requires a RenderTexture-backed Texture.");
		}
		if (sourceRect == null)
		{
			throw new ArgumentError("sourceRect must not be null.");
		}
		var targetData = texture.data;
		if (currentRenderTargetHandle != null && renderTargetHandles.get(targetData.renderTarget) == currentRenderTargetHandle)
		{
			throw new RenderError("copyCurrentRenderTargetToTexture cannot copy a render target into itself.");
		}
		if (captureRetainedFrame) captureRetainedSupported = false;

		var requestedX = Std.int(Math.floor(sourceRect.x));
		var requestedY = Std.int(Math.floor(sourceRect.y));
		var requestedWidth = Std.int(Math.ceil(sourceRect.width));
		var requestedHeight = Std.int(Math.ceil(sourceRect.height));
		if (requestedWidth < 1) requestedWidth = 1;
		if (requestedHeight < 1) requestedHeight = 1;

		if (out == null) out = new Rectangle();
		out.setTo(
			currentViewportX + requestedX,
			currentViewportY + currentViewportHeight - (requestedY + requestedHeight),
			requestedWidth,
			requestedHeight
		);

		var sourceFramebuffer = currentFramebuffer != null ? currentFramebuffer : GLBindings.framebuffer(GL.FRAMEBUFFER_BINDING);
		var previousReadFramebuffer:GLFramebuffer = hasSeparateReadFramebuffer() ? GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING) : null;
		var sourceHandle = currentRenderTargetHandle;
		var scopeDepth = frameStateStack.length;
		try
		{
			var targetHandle = uploadTexture(targetData);
			pushRenderTarget(targetData.renderTarget, new Viewport(0, 0, targetData.width, targetData.height, 1.0), 0x000000, 0.0, false);
			clearCurrentRenderTarget(0x000000, 0.0, targetData.renderTarget.useDepthStencil, targetData.premultipliedAlpha);
			popRenderTarget();

			var clipLeft = requestedX < 0 ? 0 : requestedX;
			var clipTop = requestedY < 0 ? 0 : requestedY;
			var clipRight = requestedX + requestedWidth;
			var clipBottom = requestedY + requestedHeight;
			if (clipRight > currentViewportWidth) clipRight = currentViewportWidth;
			if (clipBottom > currentViewportHeight) clipBottom = currentViewportHeight;
			if (clipRight > clipLeft && clipBottom > clipTop)
			{
				var copyWidth = clipRight - clipLeft;
				var copyHeight = clipBottom - clipTop;
				var destinationX = clipLeft - requestedX;
				var destinationTop = clipTop - requestedY;
				var destinationY = targetData.height - (destinationTop + copyHeight);
				if (destinationY < 0) destinationY = 0;

				resolveRenderTargetHandleIfNeeded(sourceHandle);
				var readFramebuffer = sourceHandle != null && sourceHandle.resolveFramebuffer != null ? sourceHandle.resolveFramebuffer : sourceFramebuffer;
				if (hasSeparateReadFramebuffer()) GL.bindFramebuffer(GL.READ_FRAMEBUFFER, readFramebuffer);
				else applyFramebuffer(readFramebuffer);
				bindTexture0(cast targetHandle.native, targetHandle.isRenderTarget, targetHandle.glTarget);
				GL.copyTexSubImage2D(
					targetHandle.glTarget, 0, destinationX, destinationY,
					currentViewportX + clipLeft, currentViewportY + currentViewportHeight - clipBottom,
					copyWidth, copyHeight
				);
			}
		}
		catch (error:Dynamic)
		{
			if (frameStateStack.length > scopeDepth)
			{
				// Unwind only our destination scope, without retrying a failed resolve.
				currentRenderTargetHandle = null;
				popRenderTarget();
			}
			restoreFramebufferBindings(sourceFramebuffer, previousReadFramebuffer);
			throw error;
		}
		restoreFramebufferBindings(sourceFramebuffer, previousReadFramebuffer);
		return out;
	}

	public function captureRenderTarget(target:RenderTarget):BitmapData
	{
		ensureInitialized();
		if (target == null)
		{
			throw new ArgumentError("captureRenderTarget requires a render target.");
		}

		flushCommands();
		var handle = ensureRenderTarget(target);
		var previousFramebuffer = currentFramebuffer != null ? currentFramebuffer : GLBindings.framebuffer(GL.FRAMEBUFFER_BINDING);
		var previousReadFramebuffer:GLFramebuffer = hasSeparateReadFramebuffer() ? GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING) : null;
		var pixels = new UInt8Array(target.width * target.height * 4);
		try
		{
			resolveRenderTargetHandleIfNeeded(handle);
			var framebuffer = handle.resolveFramebuffer != null ? handle.resolveFramebuffer : handle.framebuffer;
			// The draw cache may already match while an independent read binding differs.
			if (hasSeparateReadFramebuffer()) GL.bindFramebuffer(GL.READ_FRAMEBUFFER, framebuffer);
			else applyFramebuffer(framebuffer);
			glReadPixelsCompat(0, 0, target.width, target.height, GL.RGBA, GL.UNSIGNED_BYTE, pixels);
		}
		catch (error:Dynamic)
		{
			restoreFramebufferBindings(previousFramebuffer, previousReadFramebuffer);
			throw error;
		}
		restoreFramebufferBindings(previousFramebuffer, previousReadFramebuffer);
		return BitmapData.fromBytes(target.width, target.height, flipReadbackBytes(pixels, target.width, target.height), true,
			target.texture != null && target.texture.data != null ? target.texture.data.premultipliedAlpha : true);
	}

	public function captureTextureData(data:TextureData):BitmapData
	{
		ensureInitialized();
		if (data == null || data.disposed)
		{
			throw new ArgumentError("captureTextureData requires live texture data.");
		}
		if (data.isRenderTarget())
		{
			return captureRenderTarget(data.renderTarget);
		}

		flushCommands();
		var handle = uploadTexture(data);
		if (handle == null || handle.native == null || handle.glTarget != GL.TEXTURE_2D)
		{
			throw new RenderError("captureTextureData currently requires a live 2D texture.");
		}

		var previousFramebuffer = currentFramebuffer != null ? currentFramebuffer : GLBindings.framebuffer(GL.FRAMEBUFFER_BINDING);
		var previousReadFramebuffer:GLFramebuffer = hasSeparateReadFramebuffer() ? GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING) : null;
		var framebuffer = resources.createFramebuffer();
		if (framebuffer == null)
		{
			throw new RenderError("Failed to create capture framebuffer for texture readback.");
		}

		var pixels:UInt8Array;
		try
		{
			applyFramebuffer(framebuffer);
			GL.framebufferTexture2D(GL.FRAMEBUFFER, GL.COLOR_ATTACHMENT0, handle.glTarget, cast handle.native, 0);
			var status = GL.checkFramebufferStatus(GL.FRAMEBUFFER);
			if (status != GL.FRAMEBUFFER_COMPLETE)
			{
				throw new RenderError("Texture readback framebuffer incomplete: status=" + status);
			}

			pixels = new UInt8Array(data.width * data.height * 4);
			glReadPixelsCompat(0, 0, data.width, data.height, GL.RGBA, GL.UNSIGNED_BYTE, pixels);
		}
		catch (error:Dynamic)
		{
			restoreFramebufferBindings(previousFramebuffer, previousReadFramebuffer);
			resources.deleteFramebuffer(framebuffer);
			throw error;
		}
		restoreFramebufferBindings(previousFramebuffer, previousReadFramebuffer);
		resources.deleteFramebuffer(framebuffer);
		// Regular sampled textures are already stored in Graphaxe's top-left texture space.
		// Unlike render targets, readback from a texture-attached FBO should not be vertically
		// flipped again here or any repacked/captured copies will come back upside down.
		return BitmapData.fromBytes(data.width, data.height, copyReadbackBytes(pixels), true, data.premultipliedAlpha);
	}

	public function copyRenderPhaseMetrics(target:RenderPhaseMetrics):Void
	{
		if (profilingEnabled) target.copyFrom(frameMetrics);
		else target.reset();
	}

	public function clearCurrentRenderTarget(clearColor:Int = 0, clearAlpha:Float = 0.0, includeDepthStencil:Bool = true, premultiplyColor:Bool = false):Void
	{
		ensureInitialized();
		if (profilingEnabled && currentFramebuffer != null) frameMetrics.renderTargetClearCount++;
		if (currentRenderTargetHandle != null && currentRenderTargetHandle.resolveFramebuffer != null)
		{
			currentRenderTargetHandle.resolveDirty = true;
		}
		clearFramebuffer(clearColor, clearAlpha, includeDepthStencil, premultiplyColor);
	}

	public function drawTextureToTexture(targetTexture:Texture, sourceTexture:Texture, x:Float = 0.0, y:Float = 0.0, ?samplerState:SamplerState):Void
	{
		if (targetTexture == null || sourceTexture == null) return;

		ensureInitialized();
		if (captureRetainedFrame) captureRetainedSupported = false;

		var targetData = targetTexture.data;
		if (targetData == null || targetData.disposed)
		{
			throw new ArgumentError("drawTextureToTexture requires a live destination texture.");
		}
		if (targetData.isRenderTarget())
		{
			throw new ArgumentError("drawTextureToTexture requires a sampled destination texture, not a render target.");
		}
		if (targetData.isCompressed())
		{
			throw new ArgumentError("drawTextureToTexture cannot write into a compressed destination texture.");
		}

		flushCommands();
		var targetHandle = uploadTexture(targetData);
		if (targetHandle == null || targetHandle.native == null || targetHandle.glTarget != GL.TEXTURE_2D)
		{
			throw new RenderError("drawTextureToTexture requires a live 2D destination texture handle.");
		}

		if (textureWriteFramebuffer == null)
		{
			textureWriteFramebuffer = resources.createFramebuffer();
			if (textureWriteFramebuffer == null)
			{
				throw new RenderError("drawTextureToTexture could not allocate a scratch framebuffer.");
			}
		}

		var previousReadFramebuffer:GLFramebuffer = hasSeparateReadFramebuffer() ? GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING) : null;
		pushRenderTarget(null, new Viewport(0, 0, targetData.width, targetData.height, 1.0), 0x000000, 0.0, false);
		var drawError:Dynamic = null;
		try
		{
			applyFramebuffer(textureWriteFramebuffer);
			currentRenderTargetHandle = null;
			attachFramebufferTexture(GL.FRAMEBUFFER, GL.COLOR_ATTACHMENT0, cast targetHandle.native, targetHandle.glTarget, 0);
			var framebufferStatus = GL.checkFramebufferStatus(GL.FRAMEBUFFER);
			if (framebufferStatus != GL.FRAMEBUFFER_COMPLETE)
			{
				throw new RenderError("drawTextureToTexture destination framebuffer incomplete: status=" + framebufferStatus);
			}
			drawTextureQuadToCurrentTarget(targetTexture, sourceTexture, x, y, samplerState);
			if (targetData.usesMipMapping())
			{
				bindTexture0(cast targetHandle.native, false, targetHandle.glTarget);
				GL.generateMipmap(targetHandle.glTarget);
			}
			syncGpuWrittenTexture(targetData, targetHandle);
		}
		catch (error:Dynamic)
		{
			drawError = error;
		}
		// The scratch FBO must not retain the last destination's storage after disposal.
		try
		{
			applyFramebuffer(textureWriteFramebuffer);
			attachFramebufferTexture(GL.FRAMEBUFFER, GL.COLOR_ATTACHMENT0, null, targetHandle.glTarget, 0);
		}
		catch (error:Dynamic)
		{
			resources.deleteFramebuffer(textureWriteFramebuffer);
			textureWriteFramebuffer = null;
			if (drawError == null) drawError = error;
		}
		popRenderTarget();
		if (hasSeparateReadFramebuffer()) GL.bindFramebuffer(GL.READ_FRAMEBUFFER, previousReadFramebuffer);
		if (drawError != null) throw drawError;
	}

	public function drawFastQuadMesh(mesh:Mesh, transform:Matrix, alpha:Float):Bool
	{
		if (mesh == null || !mesh.supportsFastQuadRendering()) return false;
		if (captureRetainedFrame) return false;
		if(batchShaderObserver!=null && isFrameActive())batchShaderObserver.batchFastQuadUsed();

		ensureInitialized();
		ensureSimpleQuadInitialized();

		var material = mesh.material;
		if (material == null) return false;

		var raw = mesh.vertexData.rawData;
		var stride = FLOATS_PER_VERTEX;
		var left = raw[0];
		var top = raw[1];
		var width = raw[stride] - left;
		var height = raw[stride * 2 + 1] - top;
		var u = raw[2];
		var v = raw[3];
		var du = raw[stride * 2 + 2] - u;
		var dv = raw[stride * 2 + 3] - v;
		var effectiveAlpha = alpha < 0.0 ? 0.0 : (alpha > 1.0 ? 1.0 : alpha);
		var vertexAlpha = raw[7] * effectiveAlpha;
		var red = raw[4] * vertexAlpha;
		var green = raw[5] * vertexAlpha;
		var blue = raw[6] * vertexAlpha;
		var texture = material.texture;
		var hasTexture = texture != null;

		applyBlendMode(mesh.__getRenderBlendMode());
		useProgram(simpleQuadProgram);
		GL.uniform2f(simpleQuadViewSizeLocation, currentViewportWidth, currentViewportHeight);
		GL.uniform4f(simpleQuadLocalRectLocation, left, top, width, height);
		GL.uniform4f(simpleQuadUvRectLocation, u, v, du, dv);
		GL.uniform4f(simpleQuadColorLocation, red, green, blue, vertexAlpha);
		GL.uniform3f(simpleQuadModelXLocation, transform.a, transform.c, transform.tx);
		GL.uniform3f(simpleQuadModelYLocation, transform.b, transform.d, transform.ty);
		GL.uniform1f(simpleQuadTexturedLocation, hasTexture ? 1.0 : 0.0);
		GL.uniform1f(simpleQuadMaskModeLocation, currentMaskDrawMode ? 1.0 : 0.0);

		if (hasTexture)
		{
			var textureHandle = uploadTexture(texture.data);
			bindTexture0(cast textureHandle.native, textureHandle.isRenderTarget);
			applySamplerState(textureHandle, texture, material.samplerState);
			GL.uniform1f(simpleQuadTexturePmaLocation, texture.data.premultipliedAlpha ? 1.0 : 0.0);
		}
		else
		{
			bindTexture0(null);
			GL.uniform1f(simpleQuadTexturePmaLocation, 1.0);
		}

		bindSimpleQuadVertexBuffer();
		drawUnitQuadGeometry();
		recordDraw();
		if (profilingEnabled) frameMetrics.fastQuadDrawCalls++;
		renderedQuadCount++;
		return true;
	}

	public function drawDirectMesh(mesh:Mesh, transform:Matrix, alpha:Float):Bool
	{
		return false;
	}

	public function drawVideo(video:Video, transform:Matrix, alpha:Float, blendMode:BlendMode):Void
	{
		if (video == null) return;

		var width = video.getLocalBoundsWidth();
		var height = video.getLocalBoundsHeight();
		if (width <= 0.0 || height <= 0.0) return;

		ensureInitialized();
		ensureSimpleQuadInitialized();
		if (captureRetainedFrame) captureRetainedSupported = false;

		var effectiveAlpha = alpha < 0.0 ? 0.0 : (alpha > 1.0 ? 1.0 : alpha);

		#if (cpp || hl)
		if (video.nativeVideo != null && video.nativeVideo.source != null)
		{
			video.nativeVideo.__ensureContextGeneration(contextGeneration);
			if (drawNativeVideo(video, transform, width, height, effectiveAlpha, blendMode))
			{
				return;
			}
		}
		#end

		#if (js && html5)
		if (video.__webVideo != null && video.__webVideo.readyState >= 2)
		{
			var webTexture = ensureWebVideoTexture(video, video.smoothing);
			if (webTexture != null)
			{
				drawExternalTexturedQuad(webTexture, transform, width, height, effectiveAlpha, blendMode, video.smoothing);
			}
		}
		#end
	}

	public function drawProjectedVideo(video:Video, transform:Matrix, projection:Projection3D, alpha:Float, blendMode:BlendMode):Void
	{
		if (video == null || projection == null)
		{
			drawVideo(video, transform, alpha, blendMode);
			return;
		}

		var width = video.getLocalBoundsWidth();
		var height = video.getLocalBoundsHeight();
		if (width <= 0.0 || height <= 0.0) return;

		ensureInitialized();
		if (captureRetainedFrame) captureRetainedSupported = false;

		var effectiveAlpha = alpha < 0.0 ? 0.0 : (alpha > 1.0 ? 1.0 : alpha);

		#if (cpp || hl)
		if (video.nativeVideo != null && video.nativeVideo.source != null)
		{
			var nativeVideo = video.nativeVideo;
			nativeVideo.__ensureContextGeneration(contextGeneration);
			transform = nativeVideo.__frameTransform(transform, width, height);
			if (nativeVideo.__getRotation() % 180 != 0) {var swap = width; width = height; height = swap;}

			var surfaceKind = nativeVideo.__getSurfaceKind();
			var renderPath = NativeVideoRenderSelector.resolvePreferredPath(surfaceKind, nativeVideoGpuCompositionSupported, nativeVideoDirectYuvTargetSupported);
			var allowFallback = NativeVideoRenderSelector.allowsFallback();
			while (renderPath != null)
			{
				var texture:GLTexture = null;
				var flipY:Bool = false;

				switch (renderPath)
				{
					case DIRECT_YUV:
						if (ensureNativeVideoPlaneSurfaces(video, nativeVideo, video.smoothing))
						{
							try
							{
								nativeVideo.__setFrameMode(renderPath.getFrameMode());
								nativeVideo.__ensureFrameReadyForRender(contextGeneration);
								texture = composeNativeVideoTexture(video, nativeVideo, video.smoothing);
								flipY = texture != null;
							}
							catch (_:Dynamic)
							{
								texture = null;
								nativeVideoDirectYuvTargetSupported = false;
							}
						}
						else
						{
							nativeVideoDirectYuvTargetSupported = false;
						}

					case GPU_COMPOSITE:
						if (!ensureNativeVideoPlaneSurfaces(video, nativeVideo, video.smoothing))
						{
							texture = null;
						}
						else
						{
							try
							{
								nativeVideo.__setFrameMode(renderPath.getFrameMode());
								nativeVideo.__ensureFrameReadyForRender(contextGeneration);
								texture = composeNativeVideoTexture(video, nativeVideo, video.smoothing);
								flipY = texture != null;
							}
							catch (_:Dynamic)
							{
								texture = null;
							}
						}

					case NATIVE_RGBA_TEXTURE:
						releaseNativeVideoPlaneSurfaces(video);
						releaseNativeVideoOutputSurface(video);
						nativeVideo.__setFrameMode(renderPath.getFrameMode());
						nativeVideo.__ensureFrameReadyForRender(contextGeneration);
						// Borrowed until the decoder's next frame read; never publish it as
						// a GX-owned output surface or delete it during video cleanup.
						texture = cast nativeVideo.__getRGBATexture();
						// A pending first frame is not a transport failure. Reopening
						// for CPU fallback each frame would keep both decoders unready.
						if (texture == null) return;

					case CPU_UPLOAD:
						releaseNativeVideoPlaneSurfaces(video);
						nativeVideo.__setFrameMode(renderPath.getFrameMode());
						nativeVideo.__ensureFrameReadyForRender(contextGeneration);
						texture = uploadNativeVideoTexture(video, nativeVideo, video.smoothing);
				}

				if (texture != null)
				{
					drawProjectedExternalTexturedQuad(texture, transform, projection, width, height, effectiveAlpha, blendMode, video.smoothing, flipY);
					return;
				}

				if (!allowFallback) return;
				if (renderPath == NativeVideoRenderPath.GPU_COMPOSITE)
				{
					nativeVideoGpuCompositionSupported = false;
				}
				renderPath = NativeVideoRenderSelector.resolveFallbackPath(renderPath, surfaceKind, nativeVideoGpuCompositionSupported, nativeVideoDirectYuvTargetSupported);
			}
		}
		#end

		#if (js && html5)
		if (video.__webVideo != null && video.__webVideo.readyState >= 2)
		{
			var webTexture = ensureWebVideoTexture(video, video.smoothing);
			if (webTexture != null)
			{
				drawProjectedExternalTexturedQuad(webTexture, transform, projection, width, height, effectiveAlpha, blendMode, video.smoothing);
			}
		}
		#end
	}

	private function drawExternalTexturedQuad(texture:GLTexture, transform:Matrix, width:Float, height:Float, alpha:Float, blendMode:BlendMode, smoothing:Bool,
			flipY:Bool = false):Void
	{
		applyBlendMode(blendMode);
		useProgram(simpleQuadProgram);
		GL.uniform2f(simpleQuadViewSizeLocation, currentViewportWidth, currentViewportHeight);
		GL.uniform4f(simpleQuadLocalRectLocation, 0.0, 0.0, width, height);
		if (flipY)
		{
			GL.uniform4f(simpleQuadUvRectLocation, 0.0, 1.0, 1.0, -1.0);
		}
		else
		{
			GL.uniform4f(simpleQuadUvRectLocation, 0.0, 0.0, 1.0, 1.0);
		}
		GL.uniform4f(simpleQuadColorLocation, alpha, alpha, alpha, alpha);
		GL.uniform3f(simpleQuadModelXLocation, transform.a, transform.c, transform.tx);
		GL.uniform3f(simpleQuadModelYLocation, transform.b, transform.d, transform.ty);
		GL.uniform1f(simpleQuadTexturedLocation, 1.0);
		GL.uniform1f(simpleQuadTexturePmaLocation, 0.0);
		GL.uniform1f(simpleQuadMaskModeLocation, currentMaskDrawMode ? 1.0 : 0.0);
		bindTexture0(texture, false, GL.TEXTURE_2D);
		applyExternalVideoSampler(GL.TEXTURE_2D, smoothing);
		bindSimpleQuadVertexBuffer();
		drawUnitQuadGeometry();
		recordDraw();
		renderedQuadCount++;
		restoreMainProgram();
	}

	private function drawProjectedExternalTexturedQuad(texture:GLTexture, transform:Matrix, projection:Projection3D, width:Float, height:Float, alpha:Float,
			blendMode:BlendMode, smoothing:Bool, flipY:Bool = false):Void
	{
		if (texture == null || projection == null) return;

		var vertices = filteredQuadVertices;
		var colorValue = alpha;
		var vTop = flipY ? 1.0 : 0.0;
		var vBottom = flipY ? 0.0 : 1.0;

		writeProjectedTexturedVertex(vertices, 0, transform, projection, 0.0, 0.0, 0.0, vTop, colorValue);
		writeProjectedTexturedVertex(vertices, FLOATS_PER_VERTEX, transform, projection, width, 0.0, 1.0, vTop, colorValue);
		writeProjectedTexturedVertex(vertices, FLOATS_PER_VERTEX * 2, transform, projection, width, height, 1.0, vBottom, colorValue);
		writeProjectedTexturedVertex(vertices, FLOATS_PER_VERTEX * 3, transform, projection, 0.0, height, 0.0, vBottom, colorValue);

		applyBlendMode(blendMode);
		useProgram(program);
		if (isUniformLocationValid(samplerLocation)) GL.uniform1i(samplerLocation, 0);
		if (isUniformLocationValid(viewSizeLocation)) GL.uniform2f(viewSizeLocation, currentViewportWidth, currentViewportHeight);
		if (isUniformLocationValid(texturedLocation)) GL.uniform1f(texturedLocation, 1.0);
		if (isUniformLocationValid(texturePmaLocation)) GL.uniform1f(texturePmaLocation, 0.0);
		setMainMaskMode(currentMaskDrawMode);
		bindTexture0(texture, false, GL.TEXTURE_2D);
		applyExternalVideoSampler(GL.TEXTURE_2D, smoothing);
		uploadSharedBatchGeometry(vertices, 4, filteredQuadIndices, 6, 1, false, VertexDataFormat.STANDARD.stride);
		configureAttributesFor(positionLocation, texCoordLocation, colorLocation);
		submitBatchDraw(6, 1, profilingEnabled ? nowUs() : 0.0, TextureBatchMode.SINGLE);
		restoreMainProgram();
	}

	private function drawNativeVideo(video:Video, transform:Matrix, width:Float, height:Float, alpha:Float, blendMode:BlendMode):Bool
	{
		#if !(cpp || hl)
		return false;
		#else
		var nativeVideo = video.nativeVideo;
		if (nativeVideo == null) return false;
		transform = nativeVideo.__frameTransform(transform, width, height);
		if (nativeVideo.__getRotation() % 180 != 0) {var swap = width; width = height; height = swap;}
		var surfaceKind = nativeVideo.__getSurfaceKind();

		var renderPath = NativeVideoRenderSelector.resolvePreferredPath(surfaceKind, nativeVideoGpuCompositionSupported, nativeVideoDirectYuvTargetSupported);
		var allowFallback = NativeVideoRenderSelector.allowsFallback();
		while (renderPath != null)
		{
			var texture:GLTexture = null;
			switch (renderPath)
			{
				case DIRECT_YUV:
					releaseNativeVideoOutputSurface(video);
					if (ensureNativeVideoPlaneSurfaces(video, nativeVideo, video.smoothing))
					{
						try
						{
							nativeVideo.__setFrameMode(renderPath.getFrameMode());
							nativeVideo.__ensureFrameReadyForRender(contextGeneration);
							drawNativeVideoQuad(cast video.__nativePlaneTextureY, cast video.__nativePlaneTextureUV, transform, width, height, alpha, blendMode, video.smoothing, nativeVideo);
							return true;
						}
						catch (_:Dynamic)
						{
							nativeVideoDirectYuvTargetSupported = false;
						}
					}
					else
					{
						nativeVideoDirectYuvTargetSupported = false;
					}

				case GPU_COMPOSITE:
					if (!ensureNativeVideoPlaneSurfaces(video, nativeVideo, video.smoothing))
					{
						texture = null;
					}
					else
					{
						nativeVideo.__setFrameMode(renderPath.getFrameMode());
						nativeVideo.__ensureFrameReadyForRender(contextGeneration);
						try
						{
							texture = composeNativeVideoTexture(video, nativeVideo, video.smoothing);
						}
						catch (_:Dynamic)
						{
							texture = null;
						}
					}

				case NATIVE_RGBA_TEXTURE:
					releaseNativeVideoPlaneSurfaces(video);
					releaseNativeVideoOutputSurface(video);
					nativeVideo.__setFrameMode(renderPath.getFrameMode());
					nativeVideo.__ensureFrameReadyForRender(contextGeneration);
					texture = cast nativeVideo.__getRGBATexture();
					if (texture == null) return false;

				case CPU_UPLOAD:
					releaseNativeVideoPlaneSurfaces(video);
					nativeVideo.__setFrameMode(renderPath.getFrameMode());
					nativeVideo.__ensureFrameReadyForRender(contextGeneration);
					texture = uploadNativeVideoTexture(video, nativeVideo, video.smoothing);
			}

			if (texture != null)
			{
				drawExternalTexturedQuad(texture, transform, width, height, alpha, blendMode, video.smoothing, renderPath == NativeVideoRenderPath.GPU_COMPOSITE);
				return true;
			}

			if (!allowFallback) return false;

			if (renderPath == NativeVideoRenderPath.GPU_COMPOSITE)
			{
				nativeVideoGpuCompositionSupported = false;
			}

			renderPath = NativeVideoRenderSelector.resolveFallbackPath(renderPath, surfaceKind, nativeVideoGpuCompositionSupported, nativeVideoDirectYuvTargetSupported);
		}
		return false;
		#end
	}

	private function composeNativeVideoTexture(video:Video, nativeVideo:NativeVideo, smoothing:Bool):GLTexture
	{
		#if !(cpp || hl)
		return null;
		#else
		var width = nativeVideo.__getFrameWidth();
		var height = nativeVideo.__getFrameHeight();
		if (width <= 0 || height <= 0) return null;

		var textureY:GLTexture = cast video.__nativePlaneTextureY;
		var textureUv:GLTexture = cast video.__nativePlaneTextureUV;
		if (textureY == null || textureUv == null) return null;

		ensureVideoYuvInitialized();

		var outputTexture = ensureNativeVideoOutputSurface(video, width, height, true, smoothing);
		var outputFramebuffer:GLFramebuffer = cast video.__nativeOutputFramebuffer;
		if (outputTexture == null || outputFramebuffer == null) return null;

		var frameSerial = nativeVideo.__getFrameSerial();
		if (video.__nativeOutputSerial == frameSerial && video.__nativeOutputPath == NativeVideoRenderPath.GPU_COMPOSITE)
		{
			return outputTexture;
		}

		var previousFramebuffer = currentFramebuffer;
		var previousViewportX = currentViewportX;
		var previousViewportY = currentViewportY;
		var previousViewportWidth = currentViewportWidth;
		var previousViewportHeight = currentViewportHeight;
		var previousScissorEnabled = currentScissorEnabled;
		var previousScissorX = currentScissorX;
		var previousScissorY = currentScissorY;
		var previousScissorWidth = currentScissorWidth;
		var previousScissorHeight = currentScissorHeight;
		var previousStencilReference = stencilReference;
		var previousBlendEnabled = currentBlendMode != null ? currentBlendMode != BlendMode.NONE : GL.isEnabled(GL.BLEND);
		var previousColorMaskR = currentColorMaskR, previousColorMaskG = currentColorMaskG;
		var previousColorMaskB = currentColorMaskB, previousColorMaskA = currentColorMaskA;
		var framebufferTarget = hasSeparateReadFramebuffer() ? GL.DRAW_FRAMEBUFFER : GL.FRAMEBUFFER;
		var failed = false, failure:Dynamic = null;
		try
		{
			applyFramebuffer(outputFramebuffer, framebufferTarget);
			applyViewport(0, 0, width, height);
			setScissorState(false, 0, 0, 0, 0);
			restoreStencilState(0);
			setColorMask(true, true, true, true);
			GL.disable(GL.BLEND);
			GL.clearColor(0.0, 0.0, 0.0, 0.0);
			GL.clear(GL.COLOR_BUFFER_BIT);

			useProgram(videoYuvProgram);
			GL.uniform2f(videoYuvViewSizeLocation, width, height);
			GL.uniform4f(videoYuvLocalRectLocation, 0.0, 0.0, width, height);
			GL.uniform4f(videoYuvUvRectLocation, 0.0, 0.0, 1.0, 1.0);
			GL.uniform4f(videoYuvColorLocation, 1.0, 1.0, 1.0, 1.0);
			GL.uniform3f(videoYuvModelXLocation, 1.0, 0.0, 0.0);
			GL.uniform3f(videoYuvModelYLocation, 0.0, 1.0, 0.0);
			GL.uniform1f(videoYuvMaskModeLocation, 0.0);
			applyNativeVideoColorTransform(nativeVideo);
			bindExternalTextureAt(0, textureY, GL.TEXTURE_2D);
			applyExternalVideoSampler(GL.TEXTURE_2D, smoothing);
			bindExternalTextureAt(1, textureUv, GL.TEXTURE_2D);
			applyExternalVideoSampler(GL.TEXTURE_2D, smoothing);
			GL.uniform1i(videoYuvSamplerYLocation, 0);
			GL.uniform1i(videoYuvSamplerUvLocation, 1);
			bindUnitQuadVertexBuffer(videoYuvPositionLocation, videoYuvTexCoordLocation);
			drawUnitQuadGeometry();
			recordDraw();
			renderedQuadCount++;
		}
		catch (error:Dynamic)
		{
			failed = true;
			failure = error;
		}

		// This pass borrows the parent's draw target, never its separate read target.
		// Restore the scope even when allocation/setup/submission is rejected.
		applyFramebuffer(previousFramebuffer, framebufferTarget);
		applyViewport(previousViewportX, previousViewportY, previousViewportWidth, previousViewportHeight);
		setScissorState(previousScissorEnabled, previousScissorX, previousScissorY, previousScissorWidth, previousScissorHeight);
		restoreStencilState(previousStencilReference);
		setColorMask(previousColorMaskR, previousColorMaskG, previousColorMaskB, previousColorMaskA);
		if (currentMaskDrawMode) takeMaskShape(maskShapeOp);
		if (previousBlendEnabled) GL.enable(GL.BLEND); else GL.disable(GL.BLEND);
		if (failed)
		{
			recoverDrawSubmissionFailure();
			throw failure;
		}
		restoreMainProgram();

		video.__nativeOutputSerial = frameSerial;
		video.__nativeOutputPath = NativeVideoRenderPath.GPU_COMPOSITE;
		return outputTexture;
		#end
	}

	private function uploadNativeVideoTexture(video:Video, nativeVideo:NativeVideo, smoothing:Bool):GLTexture
	{
		#if !(cpp || hl)
		return null;
		#else
		var width = nativeVideo.__getFrameWidth();
		var height = nativeVideo.__getFrameHeight();
		if (width <= 0 || height <= 0) return null;

		var rgbaView = nativeVideo.__getRGBAFrameView();
		if (rgbaView == null) return null;

		var outputTexture = ensureNativeVideoOutputSurface(video, width, height, false, smoothing);
		if (outputTexture == null) return null;

		var frameSerial = nativeVideo.__getFrameSerial();
		if (video.__nativeOutputSerial == frameSerial && video.__nativeOutputPath == NativeVideoRenderPath.CPU_UPLOAD)
		{
			return outputTexture;
		}

		bindTexture0(outputTexture, false, GL.TEXTURE_2D);
		applyExternalVideoSampler(GL.TEXTURE_2D, smoothing);
		#if lime_webgl
		GL.texSubImage2DWEBGL(GL.TEXTURE_2D, 0, 0, 0, width, height, GL.RGBA, GL.UNSIGNED_BYTE, rgbaView);
		#else
		GL.texSubImage2D(GL.TEXTURE_2D, 0, 0, 0, width, height, GL.RGBA, GL.UNSIGNED_BYTE, rgbaView);
		#end

		video.__nativeOutputSerial = frameSerial;
		video.__nativeOutputPath = NativeVideoRenderPath.CPU_UPLOAD;
		return outputTexture;
		#end
	}

	private function drawNativeVideoQuad(textureY:GLTexture, textureUv:GLTexture, transform:Matrix, width:Float, height:Float, alpha:Float, blendMode:BlendMode,
			smoothing:Bool, nativeVideo:NativeVideo):Void
	{
		ensureVideoYuvInitialized();
		applyBlendMode(blendMode);
		useProgram(videoYuvProgram);
		GL.uniform2f(videoYuvViewSizeLocation, currentViewportWidth, currentViewportHeight);
		GL.uniform4f(videoYuvLocalRectLocation, 0.0, 0.0, width, height);
		GL.uniform4f(videoYuvUvRectLocation, 0.0, 0.0, 1.0, 1.0);
		GL.uniform4f(videoYuvColorLocation, alpha, alpha, alpha, alpha);
		GL.uniform3f(videoYuvModelXLocation, transform.a, transform.c, transform.tx);
		GL.uniform3f(videoYuvModelYLocation, transform.b, transform.d, transform.ty);
		GL.uniform1f(videoYuvMaskModeLocation, currentMaskDrawMode ? 1.0 : 0.0);
		applyNativeVideoColorTransform(nativeVideo);
		bindExternalTextureAt(0, textureY, GL.TEXTURE_2D);
		applyExternalVideoSampler(GL.TEXTURE_2D, smoothing);
		bindExternalTextureAt(1, textureUv, GL.TEXTURE_2D);
		applyExternalVideoSampler(GL.TEXTURE_2D, smoothing);
		GL.uniform1i(videoYuvSamplerYLocation, 0);
		GL.uniform1i(videoYuvSamplerUvLocation, 1);
		bindUnitQuadVertexBuffer(videoYuvPositionLocation, videoYuvTexCoordLocation);
		drawUnitQuadGeometry();
		recordDraw();
		renderedQuadCount++;
		restoreMainProgram();
	}

	private inline function applyExternalVideoSampler(target:Int, smoothing:Bool):Void
	{
		GL.texParameteri(target, GL.TEXTURE_MIN_FILTER, smoothing ? GL.LINEAR : GL.NEAREST);
		GL.texParameteri(target, GL.TEXTURE_MAG_FILTER, smoothing ? GL.LINEAR : GL.NEAREST);
		GL.texParameteri(target, GL.TEXTURE_WRAP_S, GL.CLAMP_TO_EDGE);
		GL.texParameteri(target, GL.TEXTURE_WRAP_T, GL.CLAMP_TO_EDGE);
	}

	private function applyNativeVideoColorTransform(video:NativeVideo):Void
	{
		var kr = .2126, kb = .0722;
		switch (video.__getColorMatrix()) {
			case lime.media.VideoColorMatrix.BT601: kr = .299; kb = .114;
			case lime.media.VideoColorMatrix.BT2020: kr = .2627; kb = .0593;
			default:
		}
		var full = video.__isFullRange(), ys = full ? 1.0 : 255.0 / 219.0, cs = full ? 1.0 : 255.0 / 224.0;
		var yOffset = full ? 0.0 : -16.0 / 219.0, center = 128.0 / 255.0;
		var rv = 2 * (1 - kr) * cs, bu = 2 * (1 - kb) * cs;
		var gu = -2 * kb * (1 - kb) / (1 - kr - kb) * cs, gv = -2 * kr * (1 - kr) / (1 - kr - kb) * cs;
		GL.uniform4f(videoYuvRedLocation, ys, 0, rv, yOffset - rv * center);
		GL.uniform4f(videoYuvGreenLocation, ys, gu, gv, yOffset - (gu + gv) * center);
		GL.uniform4f(videoYuvBlueLocation, ys, bu, 0, yOffset - bu * center);
	}

	private inline function bindExternalTextureAt(unit:Int, texture:GLTexture, target:Int = GL.TEXTURE_2D):Void
	{
		activateTextureUnit(unit);
		ensureTextureUnitState(unit);
		GL.bindTexture(target, texture);
		currentBoundTextures[unit] = texture;
		currentBoundTextureTargets[unit] = target;
		if (unit == 0) currentTexture0 = texture;
		if (profilingEnabled)
		{
			frameMetrics.textureBindCount++;
		}
	}

	private function ensureNativeVideoPlaneSurfaces(video:Video, nativeVideo:NativeVideo, smoothing:Bool):Bool
	{
		#if !(cpp || hl)
		return false;
		#else
		if (video == null || nativeVideo == null) return false;

		nativeVideo.__setFrameMode(NativeVideoFrameMode.CPU_YUV_UPLOAD);
		nativeVideo.__ensureFrameReadyForRender(contextGeneration);
		var width = nativeVideo.__getFrameWidth();
		var height = nativeVideo.__getFrameHeight();
		if (width <= 0 || height <= 0) return false;
		var yView = nativeVideo.__getYFrameView(), uvView = nativeVideo.__getUVFrameView();
		if (yView == null || uvView == null) return false;

		var generationMismatch = video.__nativePlaneGeneration != contextGeneration;
		var sizeMismatch = video.__nativePlaneWidth != width || video.__nativePlaneHeight != height;
		if (generationMismatch || sizeMismatch || video.__nativePlaneTextureY == null || video.__nativePlaneTextureUV == null)
		{
			releaseNativeVideoPlaneSurfaces(video);

			var textureY:GLTexture = null, textureUV:GLTexture = null;
			try
			{
				textureY = resources.createTexture();
				if (textureY == null) throw new RenderError("Cannot allocate video luma texture.");
				bindTexture0(textureY, false, GL.TEXTURE_2D);
				applyExternalVideoSampler(GL.TEXTURE_2D, smoothing);
				glTexImage2DCompat(GL.TEXTURE_2D, 0, GL.RED, width, height, 0, GL.RED, GL.UNSIGNED_BYTE, null);
				textureUV = resources.createTexture();
				if (textureUV == null) throw new RenderError("Cannot allocate video chroma texture.");
				bindTexture0(textureUV, false, GL.TEXTURE_2D);
				applyExternalVideoSampler(GL.TEXTURE_2D, smoothing);
				glTexImage2DCompat(GL.TEXTURE_2D, 0, GL.RG, (width + 1) >> 1, (height + 1) >> 1, 0, GL.RG, GL.UNSIGNED_BYTE, null);
			}
			catch (error:Dynamic)
			{
				bindTexture0(null, false, GL.TEXTURE_2D);
				if (textureY != null) resources.deleteTexture(textureY);
				if (textureUV != null) resources.deleteTexture(textureUV);
				throw error;
			}

			video.__nativePlaneTextureY = textureY;
			video.__nativePlaneTextureUV = textureUV;
			video.__nativePlaneGeneration = contextGeneration;
			video.__nativePlaneWidth = width;
			video.__nativePlaneHeight = height;
			video.__nativePlaneSerial = -1;
		}

		if (video.__nativePlaneSerial != nativeVideo.__getFrameSerial())
		{
			GL.pixelStorei(GL.UNPACK_ALIGNMENT, 1);
			bindTexture0(cast video.__nativePlaneTextureY, false, GL.TEXTURE_2D);
			glTexSubImage2DCompat(GL.TEXTURE_2D, 0, 0, 0, width, height, GL.RED, GL.UNSIGNED_BYTE, yView);
			bindTexture0(cast video.__nativePlaneTextureUV, false, GL.TEXTURE_2D);
			glTexSubImage2DCompat(GL.TEXTURE_2D, 0, 0, 0, (width + 1) >> 1, (height + 1) >> 1, GL.RG, GL.UNSIGNED_BYTE, uvView);
			video.__nativePlaneSerial = nativeVideo.__getFrameSerial();
		}
		return video.__nativePlaneTextureY != null && video.__nativePlaneTextureUV != null;
		#end
	}

	private function ensureNativeVideoOutputSurface(video:Video, width:Int, height:Int, requiresFramebuffer:Bool, smoothing:Bool):GLTexture
	{
		#if !(cpp || hl)
		return null;
		#else
		if (video == null || width <= 0 || height <= 0) return null;

		var generationMismatch = video.__nativeOutputGeneration != contextGeneration;
		var sizeMismatch = video.__nativeOutputWidth != width || video.__nativeOutputHeight != height;
		var framebufferMismatch = requiresFramebuffer && video.__nativeOutputFramebuffer == null;
		if (generationMismatch || sizeMismatch || framebufferMismatch || video.__nativeOutputTexture == null)
		{
			releaseNativeVideoOutputSurface(video);

			var previousFramebuffer = currentFramebuffer;
			var framebufferTarget = hasSeparateReadFramebuffer() ? GL.DRAW_FRAMEBUFFER : GL.FRAMEBUFFER;
			var nativeTexture:GLTexture = null, framebuffer:GLFramebuffer = null;
			var complete = false, failed = false, failure:Dynamic = null;
			try
			{
				nativeTexture = resources.createTexture();
				if (nativeTexture != null)
				{
					bindTexture0(nativeTexture, false, GL.TEXTURE_2D);
					applyExternalVideoSampler(GL.TEXTURE_2D, smoothing);
					glTexImage2DCompat(GL.TEXTURE_2D, 0, GL.RGBA, width, height, 0, GL.RGBA, GL.UNSIGNED_BYTE, null);
					if (requiresFramebuffer)
					{
						framebuffer = resources.createFramebuffer();
						if (framebuffer != null)
						{
							applyFramebuffer(framebuffer, framebufferTarget);
							GL.framebufferTexture2D(framebufferTarget, GL.COLOR_ATTACHMENT0, GL.TEXTURE_2D, nativeTexture, 0);
							complete = GL.checkFramebufferStatus(framebufferTarget) == GL.FRAMEBUFFER_COMPLETE;
						}
					}
					else complete = true;
				}
			}
			catch (error:Dynamic)
			{
				failed = true;
				failure = error;
			}
			applyFramebuffer(previousFramebuffer, framebufferTarget);
			if (!complete || failed)
			{
				if (framebuffer != null) resources.deleteFramebuffer(framebuffer);
				if (nativeTexture != null)
				{
					bindTexture0(null, false, GL.TEXTURE_2D);
					resources.deleteTexture(nativeTexture);
				}
				if (failed) throw failure;
				return null;
			}

			// Only complete surfaces are visible to reuse/retry. Texture bindings above
			// are tracked normally; invalidating every cache would lose the parent scope.
			video.__nativeOutputTexture = nativeTexture;
			video.__nativeOutputFramebuffer = framebuffer;
			video.__nativeOutputGeneration = contextGeneration;
			video.__nativeOutputWidth = width;
			video.__nativeOutputHeight = height;
			video.__nativeOutputSerial = -1;
			video.__nativeOutputPath = null;
		}

		return cast video.__nativeOutputTexture;
		#end
	}

	private function releaseNativeVideoOutputSurface(video:Video):Void
	{
		#if !(cpp || hl)
		return;
		#else
		if (video == null) return;

		var texture:GLTexture = cast video.__nativeOutputTexture;
		var framebuffer:GLFramebuffer = cast video.__nativeOutputFramebuffer;
		if (texture != null)
		{
			for (unit in 0...currentBoundTextures.length)
			{
				if (currentBoundTextures[unit] == texture)
				{
					bindTextureAt(unit, null, false, GL.TEXTURE_2D);
				}
			}
			resources.deleteTexture(texture);
		}

		if (framebuffer != null)
		{
			if (currentFramebuffer == framebuffer)
			{
				GL.bindFramebuffer(GL.FRAMEBUFFER, null);
				currentFramebuffer = null;
			}
			resources.deleteFramebuffer(framebuffer);
		}

		video.__nativeOutputTexture = null;
		video.__nativeOutputFramebuffer = null;
		video.__nativeOutputGeneration = -1;
		video.__nativeOutputWidth = 0;
		video.__nativeOutputHeight = 0;
		video.__nativeOutputSerial = -1;
		video.__nativeOutputPath = null;
		#end
	}

	private function releaseNativeVideoPlaneSurfaces(video:Video):Void
	{
		#if !(cpp || hl)
		return;
		#else
		if (video == null) return;

		var textureY:GLTexture = cast video.__nativePlaneTextureY;
		var textureUV:GLTexture = cast video.__nativePlaneTextureUV;
		if (textureY != null)
		{
			for (unit in 0...currentBoundTextures.length)
			{
				if (currentBoundTextures[unit] == textureY)
				{
					bindTextureAt(unit, null, false, GL.TEXTURE_2D);
				}
			}
			resources.deleteTexture(textureY);
		}
		if (textureUV != null)
		{
			for (unit in 0...currentBoundTextures.length)
			{
				if (currentBoundTextures[unit] == textureUV)
				{
					bindTextureAt(unit, null, false, GL.TEXTURE_2D);
				}
			}
			resources.deleteTexture(textureUV);
		}

		video.__nativePlaneTextureY = null;
		video.__nativePlaneTextureUV = null;
		video.__nativePlaneGeneration = -1;
		video.__nativePlaneWidth = 0;
		video.__nativePlaneHeight = 0;
		video.__nativePlaneSerial = -1;
		#end
	}

	#if (js && html5)
	private function ensureWebVideoTexture(video:Video, smoothing:Bool):GLTexture
	{
		if (video == null || video.__webVideo == null) return null;

		if (video.__webTexture == null || video.__webTextureGeneration != contextGeneration)
		{
			video.__webTexture = resources.createTexture();
			video.__webTextureGeneration = contextGeneration;
			video.__webTextureWidth = 0;
			video.__webTextureHeight = 0;
			video.__webTextureTime = -1.0;
			video.__webTextureDirty = true;
			bindTexture0(cast video.__webTexture, false, GL.TEXTURE_2D);
			applyExternalVideoSampler(GL.TEXTURE_2D, smoothing);
		}

		var currentTime = video.__webVideo.currentTime;
		if (Math.isNaN(currentTime)) currentTime = 0.0;
		var width = video.__webVideo.videoWidth;
		var height = video.__webVideo.videoHeight;
		if (width <= 0 || height <= 0) return cast video.__webTexture;

		if (video.__webTextureDirty || video.__webTextureTime != currentTime || video.__webTextureWidth != width || video.__webTextureHeight != height)
		{
			bindTexture0(cast video.__webTexture, false, GL.TEXTURE_2D);
			applyExternalVideoSampler(GL.TEXTURE_2D, smoothing);
			var webgl:Dynamic = cast GL.context;
			webgl.texImage2D(GL.TEXTURE_2D, 0, GL.RGBA, GL.RGBA, GL.UNSIGNED_BYTE, video.__webVideo);
			video.__webTextureWidth = width;
			video.__webTextureHeight = height;
			video.__webTextureTime = currentTime;
			video.__webTextureDirty = false;
		}

		return cast video.__webTexture;
	}
	#end

	public function drawParticleBatch(instanceData:Float32Array, instanceCount:Int, blendMode:BlendMode, textureInfo:BatchTextureInfo, ?samplerState:SamplerState):Void
	{
		if (instanceData == null || instanceCount <= 0) return;

		ensureInitialized();
		ensureSimpleQuadInitialized();
		if (captureRetainedFrame) captureRetainedSupported = false;

		var resolvedTextureInfo = textureInfo != null ? textureInfo : BatchTextureInfo.single(null);
		switch (resolvedTextureInfo.mode)
		{
			case TextureBatchMode.TEXTURE_ARRAY:
				drawParticleArrayBatch(instanceData, instanceCount, blendMode, resolvedTextureInfo, samplerState);

			case TextureBatchMode.MULTI_SAMPLER:
				drawParticleMultiSamplerBatch(instanceData, instanceCount, blendMode, resolvedTextureInfo, samplerState);

			default:
				drawParticleSingleBatch(instanceData, instanceCount, blendMode, resolvedTextureInfo, samplerState);
		}
	}

	public function beginMask():Void
	{
		ensureInitialized();
		if (captureRetainedFrame) captureRetainedSupported = false;

		ensureStencil();
		if (stencilReference == 0)
		{
			clearStencilBuffer();
		}

		takeMaskShape(GL.INCR);
	}

	public function beginIsolatedMask():Void
	{
		ensureInitialized();
		if (captureRetainedFrame) captureRetainedSupported = false;

		ensureStencil();
		clearStencilBufferActiveScissor();
		stencilReference = 0;
		takeMaskShape(GL.REPLACE);
	}

	/**
		What a filter or a blend is drawn into comes without a stencil, which would take as much again, and without one a mask cuts
		nothing. The first mask that is drawn into it gives it one, which it keeps.
	**/
	private function ensureStencil():Void
	{
		var handle = currentRenderTargetHandle;
		if (handle == null || handle.depthStencilBuffer != null) return;

		var width = handle.textureHandle.width, height = handle.textureHandle.height;
		var previous:GLRenderbuffer = GLBindings.renderbuffer();
		var buffer = resources.createRenderbuffer();
		if (buffer == null) throw new RenderError("Failed to allocate a stencil for a mask.");
		applyFramebuffer(handle.framebuffer);
		GL.bindRenderbuffer(GL.RENDERBUFFER, buffer);
		if (handle.sampleCount > 1) GL.renderbufferStorageMultisample(GL.RENDERBUFFER, handle.sampleCount, GL.DEPTH24_STENCIL8, width, height);
		else GL.renderbufferStorage(GL.RENDERBUFFER, depthStencilRenderbufferFormat(), width, height);
		GL.framebufferRenderbuffer(GL.FRAMEBUFFER, GL.DEPTH_STENCIL_ATTACHMENT, GL.RENDERBUFFER, buffer);
		var status = GL.checkFramebufferStatus(GL.FRAMEBUFFER);
		if (status != GL.FRAMEBUFFER_COMPLETE) GL.framebufferRenderbuffer(GL.FRAMEBUFFER, GL.DEPTH_STENCIL_ATTACHMENT, GL.RENDERBUFFER, null);
		GL.bindRenderbuffer(GL.RENDERBUFFER, previous);
		if (status != GL.FRAMEBUFFER_COMPLETE)
		{
			resources.deleteRenderbuffer(buffer);
			throw new RenderError("Failed to give a render target a stencil for a mask: status=" + status + " width=" + width + " height=" + height + " samples="
				+ handle.sampleCount);
		}
		handle.depthStencilBuffer = buffer;
		textureMemory.set(handle, 2, estimateRenderTargetBytes(width, height, handle.sampleCount, true));
	}

	/** What is drawn from here on is the shape of a mask: it isn't seen, and goes into the stencil. */
	private function takeMaskShape(op:Int):Void
	{
		maskShapeOp = op;
		GL.enable(GL.STENCIL_TEST);
		setMainMaskMode(true);
		GL.stencilMask(0xFF);
		setColorMask(false, false, false, false);
		if (op == GL.REPLACE) GL.stencilFunc(GL.ALWAYS, 1, 0xFF);
		else GL.stencilFunc(GL.EQUAL, stencilReference, 0xFF);
		GL.stencilOp(GL.KEEP, GL.KEEP, op);
		stencilRestoreStateDirty = true;
	}

	public function activateMask():Void
	{
		ensureInitialized();
		stencilReference++;
		setColorMask(true, true, true, true);
		setMainMaskMode(false);
		GL.stencilMask(0x00);
		GL.stencilFunc(GL.EQUAL, stencilReference, 0xFF);
		GL.stencilOp(GL.KEEP, GL.KEEP, GL.KEEP);
		stencilRestoreStateDirty = true;
	}

	public function activateIsolatedMask():Void
	{
		ensureInitialized();
		stencilReference = 1;
		setColorMask(true, true, true, true);
		setMainMaskMode(false);
		GL.stencilMask(0x00);
		GL.stencilFunc(GL.EQUAL, 1, 0xFF);
		GL.stencilOp(GL.KEEP, GL.KEEP, GL.KEEP);
		stencilRestoreStateDirty = true;
	}

	public function deactivateMask():Void
	{
		ensureInitialized();
		if (stencilReference <= 0) return;

		takeMaskShape(GL.DECR);
	}

	public function canUseIsolatedMaskFastPath():Bool
	{
		return stencilReference == 0;
	}

	public function supportsParticleInstancing():Bool
	{
		ensureInitialized();
		return particlesInstancingSupported;
	}

	public function supportsIndexedInstancing():Bool {
		ensureInitialized();
		if(!particlesInstancingSupported)return false;
		#if js
		if(particleInstancingExtension!=null)return indexedInstancingMethod()!=null;
		#end
		return true;
	}

	public function setVertexAttributeDivisor(location:Int,divisor:Int):Void {
		glVertexAttribDivisorCompat(location,divisor);
	}

	public function drawElementsInstanced(mode:Int,count:Int,indexType:Int,byteOffset:Int,instances:Int):Void {
		#if js
		if(particleInstancingExtension!=null) {
			var method=indexedInstancingMethod();
			if(method==null)throw new NotSupportedError("Indexed instancing is unavailable on this GL context.");
			Reflect.callMethod(particleInstancingExtension,method,[mode,count,indexType,byteOffset,instances]);return;
		}
		#end
		GL.drawElementsInstanced(mode,count,indexType,byteOffset,instances);
	}

	#if js
	private function indexedInstancingMethod():Dynamic {
		for(name in ["drawElementsInstancedANGLE","drawElementsInstancedEXT","drawElementsInstanced"]) {
			var method=Reflect.field(particleInstancingExtension,name);if(Reflect.isFunction(method))return method;
		}
		return null;
	}
	#end

	public function supportsOpaqueNormalAdditiveBatching():Bool
	{
		return frameActive && frameIsOpaqueWindow && frameStateStack.length == 1 && currentRenderTargetHandle == null && !currentMaskDrawMode;
	}

	public function drawFilteredQuad(transform:Matrix, width:Float, height:Float, alpha:Float, blendMode:BlendMode, texture:Texture, filter:FragmentFilter):Void
	{
		if (width <= 0.0 || height <= 0.0) return;

		ensureInitialized();
		if (captureRetainedFrame) captureRetainedSupported = false;

		var activeTexture = texture != null ? texture : whiteTexture;
		var hasTexture = texture != null;
		var textureHandle = hasTexture ? uploadTexture(activeTexture.data) : null;
		var filterProgram = getFilterProgram(filter);
		var effectiveAlpha = alpha < 0.0 ? 0.0 : (alpha > 1.0 ? 1.0 : alpha);
		var colorValue = effectiveAlpha;
		var vertices = filteredQuadVertices;
		if (filterProgram.usesUnitQuadVertex)
		{
			ensureSimpleQuadGeometryInitialized();
		}
		else
		{
			writeFilteredVertex(vertices, 0, transform, 0.0, 0.0, activeTexture.u1, activeTexture.v1, colorValue);
			writeFilteredVertex(vertices, FLOATS_PER_VERTEX, transform, width, 0.0, activeTexture.u2, activeTexture.v1, colorValue);
			writeFilteredVertex(vertices, FLOATS_PER_VERTEX * 2, transform, width, height, activeTexture.u2, activeTexture.v2, colorValue);
			writeFilteredVertex(vertices, FLOATS_PER_VERTEX * 3, transform, 0.0, height, activeTexture.u1, activeTexture.v2, colorValue);
		}

		applyBlendMode(blendMode);
		useProgram(filterProgram.program);
		GL.uniform1i(filterProgram.samplerLocation, 0);
		GL.uniform2f(filterProgram.viewSizeLocation, currentViewportWidth, currentViewportHeight);
		bindTexture0(cast textureHandle.native, textureHandle.isRenderTarget);
		applySamplerState(textureHandle, activeTexture, null);
		GL.uniform1f(filterProgram.texturePmaLocation, activeTexture.data.premultipliedAlpha ? 1.0 : 0.0);
		if (filterProgram.usesUnitQuadVertex)
		{
			GL.uniform4f(filterProgram.localRectLocation, 0.0, 0.0, width, height);
			GL.uniform4f(filterProgram.uvRectLocation, activeTexture.u1, activeTexture.v1, activeTexture.u2 - activeTexture.u1, activeTexture.v2 - activeTexture.v1);
			GL.uniform4f(filterProgram.colorUniformLocation, colorValue, colorValue, colorValue, colorValue);
			GL.uniform3f(filterProgram.modelXLocation, transform.a, transform.c, transform.tx);
			GL.uniform3f(filterProgram.modelYLocation, transform.b, transform.d, transform.ty);
		}
		applyFilterUniforms(filterProgram, filter.getUniforms());
		applyFilterTextureInputs(filterProgram, filter.getTextureInputs());
		if (filterProgram.usesUnitQuadVertex)
		{
			bindUnitQuadVertexBuffer(filterProgram.positionLocation, filterProgram.texCoordLocation);
			drawUnitQuadGeometry();
		}
		else
		{
			uploadVertexData(vertices, 4, VertexDataFormat.STANDARD.stride);
			configureAttributesFor(filterProgram.positionLocation, filterProgram.texCoordLocation, filterProgram.colorLocation);
			uploadIndexData(filteredQuadIndices, 6);
			drawIndexedGeometry(6);
		}

		recordDraw();
		renderedQuadCount++;
		restoreMainProgram();
	}

	public function drawTexturedQuad(transform:Matrix, width:Float, height:Float, alpha:Float, blendMode:BlendMode, texture:Texture, ?samplerState:SamplerState):Void
	{
		if (width <= 0.0 || height <= 0.0) return;

		ensureInitialized();
		if (captureRetainedFrame) captureRetainedSupported = false;

		var activeTexture = texture != null ? texture : whiteTexture;
		var textureHandle = uploadTexture(activeTexture.data);
		var vertices = filteredQuadVertices;
		var effectiveAlpha = alpha < 0.0 ? 0.0 : (alpha > 1.0 ? 1.0 : alpha);
		var colorValue = effectiveAlpha;

		writeFilteredVertex(vertices, 0, transform, 0.0, 0.0, activeTexture.u1, activeTexture.v1, colorValue);
		writeFilteredVertex(vertices, FLOATS_PER_VERTEX, transform, width, 0.0, activeTexture.u2, activeTexture.v1, colorValue);
		writeFilteredVertex(vertices, FLOATS_PER_VERTEX * 2, transform, width, height, activeTexture.u2, activeTexture.v2, colorValue);
		writeFilteredVertex(vertices, FLOATS_PER_VERTEX * 3, transform, 0.0, height, activeTexture.u1, activeTexture.v2, colorValue);

		applyBlendMode(blendMode);
		useProgram(program);
		if (isUniformLocationValid(samplerLocation)) GL.uniform1i(samplerLocation, 0);
		if (isUniformLocationValid(viewSizeLocation)) GL.uniform2f(viewSizeLocation, currentViewportWidth, currentViewportHeight);
		if (isUniformLocationValid(texturedLocation)) GL.uniform1f(texturedLocation, 1.0);
		bindTexture0(cast textureHandle.native, textureHandle.isRenderTarget, textureHandle.glTarget);
		applySamplerState(textureHandle, activeTexture, samplerState);
		if (isUniformLocationValid(texturePmaLocation)) GL.uniform1f(texturePmaLocation, activeTexture.data.premultipliedAlpha ? 1.0 : 0.0);
		setMainMaskMode(currentMaskDrawMode);
		uploadVertexData(vertices, 4, VertexDataFormat.STANDARD.stride);
		configureAttributes();
		uploadIndexData(filteredQuadIndices, 6);
		drawIndexedGeometry(6);

		recordDraw();
		if (profilingEnabled) frameMetrics.texturedQuadDrawCalls++;
		renderedQuadCount++;
	}

	private function drawTextureQuadToCurrentTarget(targetTexture:Texture, sourceTexture:Texture, x:Float, y:Float, ?samplerState:SamplerState):Void
	{
		if (targetTexture == null || sourceTexture == null) return;

		var activeTexture = sourceTexture;
		var textureHandle = uploadTexture(activeTexture.data);
		var vertices = filteredQuadVertices;
		var colorValue = 1.0;
		var destinationScale = targetTexture.scale > 0.0 ? targetTexture.scale : 1.0;
		var left = (x - activeTexture.frameX) * destinationScale;
		var height = activeTexture.trimmedHeight * destinationScale;
		// A texture's first row is its top one, and is drawn to as the lowest
		var top = targetTexture.data.height - (y - activeTexture.frameY) * destinationScale - height;
		var right = left + activeTexture.trimmedWidth * destinationScale;
		var bottom = top + height;
		var u1 = activeTexture.u1;
		var v1 = activeTexture.v2;
		var u2 = activeTexture.u2;
		var v2 = activeTexture.v1;

		if (activeTexture.rotated)
		{
			// Its rows lie along u
			writeRawFilteredVertex(vertices, 0, left, top, u1, v2, colorValue);
			writeRawFilteredVertex(vertices, FLOATS_PER_VERTEX, right, top, u1, v1, colorValue);
			writeRawFilteredVertex(vertices, FLOATS_PER_VERTEX * 2, right, bottom, u2, v1, colorValue);
			writeRawFilteredVertex(vertices, FLOATS_PER_VERTEX * 3, left, bottom, u2, v2, colorValue);
		}
		else
		{
			writeRawFilteredVertex(vertices, 0, left, top, u1, v1, colorValue);
			writeRawFilteredVertex(vertices, FLOATS_PER_VERTEX, right, top, u2, v1, colorValue);
			writeRawFilteredVertex(vertices, FLOATS_PER_VERTEX * 2, right, bottom, u2, v2, colorValue);
			writeRawFilteredVertex(vertices, FLOATS_PER_VERTEX * 3, left, bottom, u1, v2, colorValue);
		}

		// What is clear in the source is so in the copy, whatever was there
		applyBlendMode(BlendMode.NONE);
		useProgram(program);
		if (isUniformLocationValid(samplerLocation)) GL.uniform1i(samplerLocation, 0);
		if (isUniformLocationValid(viewSizeLocation)) GL.uniform2f(viewSizeLocation, currentViewportWidth, currentViewportHeight);
		if (isUniformLocationValid(texturedLocation)) GL.uniform1f(texturedLocation, 1.0);
		bindTexture0(cast textureHandle.native, textureHandle.isRenderTarget, textureHandle.glTarget);
		applySamplerState(textureHandle, activeTexture, samplerState);
		// drawTextureToTexture is a copy operation, so preserve source texels exactly
		// instead of running the normal straight-alpha -> PMA sampling conversion.
		if (isUniformLocationValid(texturePmaLocation)) GL.uniform1f(texturePmaLocation, 1.0);
		setMainMaskMode(false);
		uploadVertexData(vertices, 4, VertexDataFormat.STANDARD.stride);
		configureAttributes();
		uploadIndexData(filteredQuadIndices, 6);
		drawIndexedGeometry(6);

		recordDraw();
		if (profilingEnabled) frameMetrics.texturedQuadDrawCalls++;
		renderedQuadCount++;
	}

	public function drawStandaloneMeshBatch(meshBatch:MeshBatch, transform:Matrix, alpha:Float):Bool
	{
		if (meshBatch == null || meshBatch.numVertices == 0 || meshBatch.numIndices == 0) return false;

		var material = meshBatch.material;
		if (material == null || !material.supportsSingleFastPath()) return false;

		ensureInitialized();

		var directProgram = getDirectMeshProgram();
		var quadCount = meshBatch.getQuadCountEstimate();
		var activeTexture = material.texture != null ? material.texture : whiteTexture;
		var hasTexture = material.texture != null;
		var batchStartUs = profilingEnabled ? nowUs() : 0.0;
		var textureHandle:TextureHandle = null;

		if (hasTexture)
		{
			var textureResolveStartUs = profilingEnabled ? nowUs() : 0.0;
			textureHandle = uploadTexture(activeTexture.data);
			if (profilingEnabled)
			{
				frameMetrics.textureResolveUs += nowUs() - textureResolveStartUs;
			}
		}

		if (captureRetainedFrame && captureRetainedSupported)
		{
			try
			{
				retainedBatches.push(createRetainedBatchFromMesh(meshBatch, transform, alpha, hasTexture ? textureHandle : null, activeTexture, hasTexture,
					material.samplerState));
			}
			catch (error:Dynamic)
			{
				captureRetainedSupported = false;
				clearRetainedBatches();
				throw error;
			}
		}

		applyBlendMode(meshBatch.__getRenderBlendMode());
		useProgram(directProgram.program);
		if (isUniformLocationValid(directProgram.viewSizeLocation))
		{
			GL.uniform2f(directProgram.viewSizeLocation, currentViewportWidth, currentViewportHeight);
		}
		if (isUniformLocationValid(directProgram.maskModeLocation))
		{
			GL.uniform1f(directProgram.maskModeLocation, currentMaskDrawMode ? 1.0 : 0.0);
		}
		if (isUniformLocationValid(directProgram.modelXLocation))
		{
			GL.uniform3f(directProgram.modelXLocation, transform.a, transform.c, transform.tx);
		}
		if (isUniformLocationValid(directProgram.modelYLocation))
		{
			GL.uniform3f(directProgram.modelYLocation, transform.b, transform.d, transform.ty);
		}
		if (isUniformLocationValid(directProgram.alphaLocation))
		{
			GL.uniform1f(directProgram.alphaLocation, alpha < 0.0 ? 0.0 : (alpha > 1.0 ? 1.0 : alpha));
		}
		if (isUniformLocationValid(directProgram.texturedLocation))
		{
			GL.uniform1f(directProgram.texturedLocation, hasTexture ? 1.0 : 0.0);
		}

		var textureBindStartUs = profilingEnabled ? nowUs() : 0.0;
		if (hasTexture)
		{
			bindTexture0(cast textureHandle.native, textureHandle.isRenderTarget, textureHandle.glTarget);
			applySamplerState(textureHandle, activeTexture, material.samplerState);
			if (isUniformLocationValid(directProgram.samplerLocation))
			{
				GL.uniform1i(directProgram.samplerLocation, 0);
			}
			if (isUniformLocationValid(directProgram.texturePmaLocation))
			{
				GL.uniform1f(directProgram.texturePmaLocation, activeTexture.data.premultipliedAlpha ? 1.0 : 0.0);
			}
		}
		else
		{
			bindTexture0(null);
			if (isUniformLocationValid(directProgram.texturePmaLocation))
			{
				GL.uniform1f(directProgram.texturePmaLocation, 1.0);
			}
		}
		if (profilingEnabled && hasTexture)
		{
			frameMetrics.textureBindUs += nowUs() - textureBindStartUs;
		}

		var handle = ensureStandaloneMeshBatchHandle(meshBatch);
		bindStandaloneMeshBatchGeometry(handle, directProgram);
		submitBatchDraw(meshBatch.numIndices, quadCount, batchStartUs, TextureBatchMode.SINGLE);
		restoreMainProgram();
		restoreSharedBatchGeometryBindings();
		return true;
	}

	public function drawMeshBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode, textureInfo:BatchTextureInfo,
			quadCount:Int, useCanonicalQuadIndices:Bool = false, ?samplerState:SamplerState, ?material:Material, materialScale:Float = 1.0):Void
	{
		if (vertexCount == 0 || indexCount == 0) return;

		ensureInitialized();
		var resolvedTextureInfo = textureInfo != null ? textureInfo : BatchTextureInfo.single(null);
		var sdfMaterial:SDFMaterial = material != null && material.isSdfMaterial() ? cast material : null;
		if (sdfMaterial == null) resolvedTextureInfo = arrayLayerInfoForSingle(resolvedTextureInfo, vertexCount);
		var shaderMaterial:ShaderMaterial = material != null && material.isShaderMaterial() ? cast material : null;
		var vertexFormat = material != null ? material.getVertexFormat() : VertexDataFormat.STANDARD;
		if (!vertexFormat.isStandard() && shaderMaterial == null)
		{
			throw new RenderError("Custom vertex formats currently require ShaderMaterial.");
		}
		if (sdfMaterial != null && hasDistanceFieldTextureInfo(resolvedTextureInfo))
		{
			drawDistanceFieldBatch(vertices, vertexCount, indices, indexCount, blendMode, resolvedTextureInfo, quadCount, useCanonicalQuadIndices, samplerState,
				sdfMaterial, materialScale);
			return;
		}
		if (shaderMaterial != null)
		{
			drawShaderMaterialBatch(vertices, vertexCount, indices, indexCount, blendMode, resolvedTextureInfo, quadCount, useCanonicalQuadIndices, samplerState,
				shaderMaterial);
			return;
		}

		switch (resolvedTextureInfo.mode)
		{
			case TextureBatchMode.MULTI_SAMPLER:
				drawMultiSamplerBatch(vertices, vertexCount, indices, indexCount, blendMode, resolvedTextureInfo, quadCount, useCanonicalQuadIndices, samplerState);

			case TextureBatchMode.TEXTURE_ARRAY:
				drawTextureArrayBatch(vertices, vertexCount, indices, indexCount, blendMode, resolvedTextureInfo, quadCount, useCanonicalQuadIndices, samplerState);

			case TextureBatchMode.MULTI_ARRAY_SAMPLER:
				drawMultiArraySamplerBatch(vertices, vertexCount, indices, indexCount, blendMode, resolvedTextureInfo, quadCount, useCanonicalQuadIndices, samplerState);

			default:
				drawSingleTextureBatch(vertices, vertexCount, indices, indexCount, blendMode, resolvedTextureInfo.texture, quadCount, useCanonicalQuadIndices, samplerState);
		}
	}

	/**
		A single-texture batch whose texture is a texture-array member samples its array layer when the member has no 2D
		copy of its own. Batches start single and switch to array sampling only when a second texture joins, so a lone draw
		of a member (a shader-effect image, say) would otherwise upload the same pixels again as a 2D texture that then
		stays resident beside the array. Batches with source-sampling data, and retained-frame capture, keep the 2D path.
	**/
	private function arrayLayerInfoForSingle(info:BatchTextureInfo, vertexCount:Int):BatchTextureInfo
	{
		if (info.mode != TextureBatchMode.SINGLE || info.samplingData != null || captureRetainedFrame) return info;
		var texture = info.texture;
		var data = texture != null ? texture.data : null;
		if (data == null || data.arrayFamily == null || data.arrayFamilyLayer < 0 || data.isRenderTarget()) return info;
		if (textureHandles.get(data) != null || !supportsTextureArrays()) return info;
		var arrayHandle = textureArrayHandles.get(data.arrayFamily);
		if (arrayHandle != null && arrayHandle.preparation != null) return info;
		// A family of too few to need its array doesn't get one for this, but one that is there is used
		if (arrayHandle == null && data.arrayFamily.layerCount < data.arrayFamily.minimumLayers) return info;
		if (singleArraySelectors == null || singleArraySelectors.length < vertexCount)
		{
			singleArraySelectors = new Float32Array(Std.int(Math.max(vertexCount, singleArraySelectors != null ? singleArraySelectors.length * 2 : 256)));
		}
		var layer:Float = data.arrayFamilyLayer;
		for (i in 0...vertexCount) singleArraySelectors[i] = layer;
		if (singleArrayInfo == null) singleArrayInfo = BatchTextureInfo.textureArray(null, null, 0);
		singleArrayInfo.arrayFamily = data.arrayFamily;
		singleArrayInfo.selectorData = singleArraySelectors;
		singleArrayInfo.selectorCount = vertexCount;
		return singleArrayInfo;
	}

	private inline function hasDistanceFieldTextureInfo(textureInfo:BatchTextureInfo):Bool
	{
		if (textureInfo == null) return false;
		return switch (textureInfo.mode)
		{
			case TextureBatchMode.MULTI_SAMPLER: textureInfo.textures != null && textureInfo.textures.length > 0;
			case TextureBatchMode.TEXTURE_ARRAY: textureInfo.arrayFamily != null;
			default: textureInfo.texture != null;
		}
	}

	public function supportsTextureSamplingData():Bool return true;

	private function drawDistanceFieldBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode, textureInfo:BatchTextureInfo,
			quadCount:Int, useCanonicalQuadIndices:Bool, samplerState:SamplerState, material:SDFMaterial, materialScale:Float):Void
	{
		switch (textureInfo.mode)
		{
			case TextureBatchMode.MULTI_SAMPLER:
				drawDistanceFieldMultiSamplerBatch(vertices, vertexCount, indices, indexCount, blendMode, textureInfo, quadCount, useCanonicalQuadIndices, samplerState,
					material, materialScale);

			case TextureBatchMode.TEXTURE_ARRAY:
				drawDistanceFieldTextureArrayBatch(vertices, vertexCount, indices, indexCount, blendMode, textureInfo, quadCount, useCanonicalQuadIndices, samplerState,
					material, materialScale);

			default:
				drawDistanceFieldSingleBatch(vertices, vertexCount, indices, indexCount, blendMode, textureInfo.texture, quadCount, useCanonicalQuadIndices, samplerState,
					material, materialScale, textureInfo);
		}
	}

	private function drawDistanceFieldSingleBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode, texture:Texture,
			quadCount:Int, useCanonicalQuadIndices:Bool, samplerState:SamplerState, material:SDFMaterial, materialScale:Float, ?textureInfo:BatchTextureInfo):Void
	{
		if (texture == null)
		{
			drawSingleTextureBatch(vertices, vertexCount, indices, indexCount, blendMode, null, quadCount, useCanonicalQuadIndices, samplerState);
			return;
		}

		if (captureRetainedFrame) captureRetainedSupported = false;

		var programHandle = getDistanceFieldProgram(TextureBatchMode.SINGLE, material.mode, material.multiChannel, 1, hasSourceSampling(textureInfo, vertexCount, material));
		useProgram(programHandle.program);
		if (isUniformLocationValid(programHandle.viewSizeLocation))
		{
			GL.uniform2f(programHandle.viewSizeLocation, currentViewportWidth, currentViewportHeight);
		}
		if (isUniformLocationValid(programHandle.maskModeLocation))
		{
			GL.uniform1f(programHandle.maskModeLocation, currentMaskDrawMode ? 1.0 : 0.0);
		}

		applyBlendMode(blendMode);
		var batchStartUs = profilingEnabled ? nowUs() : 0.0;
		var usesCanonicalIndices = useCanonicalQuadIndices && vertexCount == quadCount * 4 && indexCount == quadCount * 6;
		var textureResolveStartUs = profilingEnabled ? nowUs() : 0.0;
		var textureHandle = uploadTexture(texture.data);
		if (profilingEnabled)
		{
			frameMetrics.textureResolveUs += nowUs() - textureResolveStartUs;
		}

		var textureBindStartUs = profilingEnabled ? nowUs() : 0.0;
		bindTexture0(cast textureHandle.native, textureHandle.isRenderTarget, textureHandle.glTarget);
		applySamplerState(textureHandle, texture, samplerState);
		if (isUniformLocationValid(programHandle.samplerLocation))
		{
			GL.uniform1i(programHandle.samplerLocation, 0);
		}
		if (isUniformLocationValid(programHandle.texturePmaLocation))
		{
			GL.uniform1f(programHandle.texturePmaLocation, texture.data.premultipliedAlpha ? 1.0 : 0.0);
		}
		if (profilingEnabled)
		{
			frameMetrics.textureBindUs += nowUs() - textureBindStartUs;
		}

		uploadSharedBatchGeometry(vertices, vertexCount, indices, indexCount, quadCount, usesCanonicalIndices, VertexDataFormat.STANDARD.stride);
		configureAttributesFor(programHandle.positionLocation, programHandle.texCoordLocation, programHandle.colorLocation);
		configureSourceSampling(programHandle, textureInfo, vertexCount);
		applyDistanceFieldUniforms(programHandle, material, materialScale, texture);
		submitBatchDraw(indexCount, quadCount, batchStartUs, TextureBatchMode.SINGLE);
		restoreMainProgram();
	}

	private function drawDistanceFieldMultiSamplerBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode,
			textureInfo:BatchTextureInfo, quadCount:Int, useCanonicalQuadIndices:Bool, samplerState:SamplerState, material:SDFMaterial, materialScale:Float):Void
	{
		var textures = textureInfo != null ? textureInfo.textures : null;
		if (textures == null || textures.length == 0)
		{
			drawDistanceFieldSingleBatch(vertices, vertexCount, indices, indexCount, blendMode, null, quadCount, useCanonicalQuadIndices, samplerState, material,
				materialScale);
			return;
		}

		if (captureRetainedFrame) captureRetainedSupported = false;

		var activeTextureCount = textures.length;
		var programHandle = getDistanceFieldProgram(TextureBatchMode.MULTI_SAMPLER, material.mode, material.multiChannel, activeTextureCount, hasSourceSampling(textureInfo, vertexCount, material));
		useProgram(programHandle.program);
		if (isUniformLocationValid(programHandle.viewSizeLocation))
		{
			GL.uniform2f(programHandle.viewSizeLocation, currentViewportWidth, currentViewportHeight);
		}
		if (isUniformLocationValid(programHandle.maskModeLocation))
		{
			GL.uniform1f(programHandle.maskModeLocation, currentMaskDrawMode ? 1.0 : 0.0);
		}

		applyBlendMode(blendMode);
		var batchStartUs = profilingEnabled ? nowUs() : 0.0;
		var usesCanonicalIndices = useCanonicalQuadIndices && vertexCount == quadCount * 4 && indexCount == quadCount * 6;
		var textureResolveStartUs = profilingEnabled ? nowUs() : 0.0;
		sharedTextureHandles.resize(0);
		for (texture in textures)
		{
			sharedTextureHandles.push(uploadTexture(texture.data));
		}
		if (profilingEnabled)
		{
			frameMetrics.textureResolveUs += nowUs() - textureResolveStartUs;
		}

		var textureBindStartUs = profilingEnabled ? nowUs() : 0.0;
		for (index in 0...activeTextureCount)
		{
			var handle = sharedTextureHandles[index];
			var texture = textures[index];
			bindTextureAt(index, cast handle.native, handle.isRenderTarget, handle.glTarget);
			applySamplerState(handle, texture, samplerState);
			if (index < programHandle.samplerLocations.length && isUniformLocationValid(programHandle.samplerLocations[index]))
			{
				GL.uniform1i(programHandle.samplerLocations[index], index);
			}
			if (index < programHandle.texturePmaLocations.length && isUniformLocationValid(programHandle.texturePmaLocations[index]))
			{
				GL.uniform1f(programHandle.texturePmaLocations[index], texture.data.premultipliedAlpha ? 1.0 : 0.0);
			}
		}
		if (profilingEnabled)
		{
			frameMetrics.textureBindUs += nowUs() - textureBindStartUs;
		}

		uploadSharedBatchGeometry(vertices, vertexCount, indices, indexCount, quadCount, usesCanonicalIndices, VertexDataFormat.STANDARD.stride);
		uploadSelectorData(textureInfo.selectorData, textureInfo.selectorCount);
		resetUnusedBatchSamplers(programHandle, activeTextureCount);
		configureAttributesWithSelector(programHandle);
		configureSourceSampling(programHandle, textureInfo, vertexCount);
		applyDistanceFieldUniforms(programHandle, material, materialScale, material.texture != null ? material.texture : textures[0]);
		submitBatchDraw(indexCount, quadCount, batchStartUs, TextureBatchMode.MULTI_SAMPLER);
		restoreMainProgram();
	}

	private function drawDistanceFieldTextureArrayBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode,
			textureInfo:BatchTextureInfo, quadCount:Int, useCanonicalQuadIndices:Bool, samplerState:SamplerState, material:SDFMaterial, materialScale:Float):Void
	{
		var family = textureInfo != null ? textureInfo.arrayFamily : null;
		if (family == null || !supportsTextureArrays())
		{
			throw new RenderError("Texture array batch submitted without texture array support.");
		}

		if (captureRetainedFrame) captureRetainedSupported = false;

		var programHandle = getDistanceFieldProgram(TextureBatchMode.TEXTURE_ARRAY, material.mode, material.multiChannel, 1, hasSourceSampling(textureInfo, vertexCount, material));
		useProgram(programHandle.program);
		if (isUniformLocationValid(programHandle.viewSizeLocation))
		{
			GL.uniform2f(programHandle.viewSizeLocation, currentViewportWidth, currentViewportHeight);
		}
		if (isUniformLocationValid(programHandle.maskModeLocation))
		{
			GL.uniform1f(programHandle.maskModeLocation, currentMaskDrawMode ? 1.0 : 0.0);
		}

		applyBlendMode(blendMode);
		var batchStartUs = profilingEnabled ? nowUs() : 0.0;
		var usesCanonicalIndices = useCanonicalQuadIndices && vertexCount == quadCount * 4 && indexCount == quadCount * 6;
		var textureResolveStartUs = profilingEnabled ? nowUs() : 0.0;
		var arrayHandle = uploadTextureArrayFamily(family);
		if (profilingEnabled)
		{
			frameMetrics.textureResolveUs += nowUs() - textureResolveStartUs;
		}

		var textureBindStartUs = profilingEnabled ? nowUs() : 0.0;
		bindTextureAt(0, cast arrayHandle.native, false, arrayHandle.glTarget);
		applyArraySamplerState(arrayHandle, samplerState);
		if (isUniformLocationValid(programHandle.arraySamplerLocation))
		{
			GL.uniform1i(programHandle.arraySamplerLocation, 0);
		}
		if (isUniformLocationValid(programHandle.texturePmaLocation))
		{
			GL.uniform1f(programHandle.texturePmaLocation, family.premultipliedAlpha ? 1.0 : 0.0);
		}
		if (profilingEnabled)
		{
			frameMetrics.textureBindUs += nowUs() - textureBindStartUs;
		}

		uploadSharedBatchGeometry(vertices, vertexCount, indices, indexCount, quadCount, usesCanonicalIndices, VertexDataFormat.STANDARD.stride);
		uploadSelectorData(textureInfo.selectorData, textureInfo.selectorCount);
		configureAttributesWithSelector(programHandle);
		configureSourceSampling(programHandle, textureInfo, vertexCount);
		applyDistanceFieldUniforms(programHandle, material, materialScale, material.texture);
		submitBatchDraw(indexCount, quadCount, batchStartUs, TextureBatchMode.TEXTURE_ARRAY);
		restoreMainProgram();
	}

	private function drawShaderMaterialBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode,
			textureInfo:BatchTextureInfo, quadCount:Int, useCanonicalQuadIndices:Bool, samplerState:SamplerState, material:ShaderMaterial):Void
	{
		switch (textureInfo.mode)
		{
			case TextureBatchMode.MULTI_SAMPLER:
				drawShaderMaterialMultiSamplerBatch(vertices, vertexCount, indices, indexCount, blendMode, textureInfo, quadCount, useCanonicalQuadIndices, samplerState,
					material);

			case TextureBatchMode.TEXTURE_ARRAY:
				drawShaderMaterialTextureArrayBatch(vertices, vertexCount, indices, indexCount, blendMode, textureInfo, quadCount, useCanonicalQuadIndices, samplerState,
					material);

			default:
				drawShaderMaterialSingleBatch(vertices, vertexCount, indices, indexCount, blendMode, textureInfo != null ? textureInfo.texture : null, quadCount,
					useCanonicalQuadIndices, samplerState, material);
		}
	}

	private function drawShaderMaterialSingleBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode, texture:Texture,
			quadCount:Int, useCanonicalQuadIndices:Bool, samplerState:SamplerState, material:ShaderMaterial):Void
	{
		if (captureRetainedFrame) captureRetainedSupported = false;

		var activeTexture = texture != null ? texture : whiteTexture;
		var vertexFormat = material.getVertexFormat();
		var programHandle = getShaderMaterialProgram(TextureBatchMode.SINGLE, material.effect, vertexFormat, 1, material.getReservedTextureSlotCount());
		useProgram(programHandle.program);
		if (isUniformLocationValid(programHandle.viewSizeLocation))
		{
			GL.uniform2f(programHandle.viewSizeLocation, currentViewportWidth, currentViewportHeight);
		}
		if (isUniformLocationValid(programHandle.maskModeLocation))
		{
			GL.uniform1f(programHandle.maskModeLocation, currentMaskDrawMode ? 1.0 : 0.0);
		}

		applyBlendMode(blendMode);
		var batchStartUs = profilingEnabled ? nowUs() : 0.0;
		var usesCanonicalIndices = useCanonicalQuadIndices && vertexCount == quadCount * 4 && indexCount == quadCount * 6;
		var textureResolveStartUs = profilingEnabled ? nowUs() : 0.0;
		var textureHandle = uploadTexture(activeTexture.data);
		if (profilingEnabled)
		{
			frameMetrics.textureResolveUs += nowUs() - textureResolveStartUs;
		}

		var textureBindStartUs = profilingEnabled ? nowUs() : 0.0;
		bindTexture0(cast textureHandle.native, textureHandle.isRenderTarget, textureHandle.glTarget);
		applySamplerState(textureHandle, activeTexture, samplerState);
		if (isUniformLocationValid(programHandle.samplerLocation))
		{
			GL.uniform1i(programHandle.samplerLocation, 0);
		}
		if (isUniformLocationValid(programHandle.texturePmaLocation))
		{
			GL.uniform1f(programHandle.texturePmaLocation, activeTexture.data.premultipliedAlpha ? 1.0 : 0.0);
		}
		var vertexColorPmaLocation = getCachedShaderMaterialLocation(programHandle, "u_vertexColorPma");
		if (isUniformLocationValid(vertexColorPmaLocation))
		{
			GL.uniform1f(vertexColorPmaLocation, material.usesPremultipliedVertexColor() ? 1.0 : 0.0);
		}
		applyShaderMaterialUniforms(programHandle, material.uniforms);
		applyShaderMaterialTextureInputs(programHandle, material.textureInputs, 1);
		if (profilingEnabled)
		{
			frameMetrics.textureBindUs += nowUs() - textureBindStartUs;
		}

		uploadSharedBatchGeometry(vertices, vertexCount, indices, indexCount, quadCount, usesCanonicalIndices, vertexFormat.stride);
		configureShaderMaterialAttributes(programHandle, vertexFormat);
		submitBatchDraw(indexCount, quadCount, batchStartUs, TextureBatchMode.SINGLE);
		restoreMainProgram();
	}

	private function drawShaderMaterialMultiSamplerBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode,
			textureInfo:BatchTextureInfo, quadCount:Int, useCanonicalQuadIndices:Bool, samplerState:SamplerState, material:ShaderMaterial):Void
	{
		var textures = textureInfo != null ? textureInfo.textures : null;
		if (textures == null || textures.length == 0)
		{
			drawShaderMaterialSingleBatch(vertices, vertexCount, indices, indexCount, blendMode, null, quadCount, useCanonicalQuadIndices, samplerState, material);
			return;
		}

		if (captureRetainedFrame) captureRetainedSupported = false;

		var activeTextureCount = textures.length;
		var vertexFormat = material.getVertexFormat();
		var programHandle = getShaderMaterialProgram(TextureBatchMode.MULTI_SAMPLER, material.effect, vertexFormat, activeTextureCount, material.getReservedTextureSlotCount());
		useProgram(programHandle.program);
		if (isUniformLocationValid(programHandle.viewSizeLocation))
		{
			GL.uniform2f(programHandle.viewSizeLocation, currentViewportWidth, currentViewportHeight);
		}
		if (isUniformLocationValid(programHandle.maskModeLocation))
		{
			GL.uniform1f(programHandle.maskModeLocation, currentMaskDrawMode ? 1.0 : 0.0);
		}

		applyBlendMode(blendMode);
		var batchStartUs = profilingEnabled ? nowUs() : 0.0;
		var usesCanonicalIndices = useCanonicalQuadIndices && vertexCount == quadCount * 4 && indexCount == quadCount * 6;
		var textureResolveStartUs = profilingEnabled ? nowUs() : 0.0;
		sharedTextureHandles.resize(0);
		for (texture in textures)
		{
			sharedTextureHandles.push(uploadTexture(texture.data));
		}
		if (profilingEnabled)
		{
			frameMetrics.textureResolveUs += nowUs() - textureResolveStartUs;
		}

		var textureBindStartUs = profilingEnabled ? nowUs() : 0.0;
		for (index in 0...activeTextureCount)
		{
			var handle = sharedTextureHandles[index];
			var texture = textures[index];
			bindTextureAt(index, cast handle.native, handle.isRenderTarget, handle.glTarget);
			applySamplerState(handle, texture, samplerState);
			if (index < programHandle.samplerLocations.length && isUniformLocationValid(programHandle.samplerLocations[index]))
			{
				GL.uniform1i(programHandle.samplerLocations[index], index);
			}
			if (index < programHandle.texturePmaLocations.length && isUniformLocationValid(programHandle.texturePmaLocations[index]))
			{
				GL.uniform1f(programHandle.texturePmaLocations[index], texture.data.premultipliedAlpha ? 1.0 : 0.0);
			}
		}
		applyShaderMaterialUniforms(programHandle, material.uniforms);
		applyShaderMaterialTextureInputs(programHandle, material.textureInputs, activeTextureCount);
		if (profilingEnabled)
		{
			frameMetrics.textureBindUs += nowUs() - textureBindStartUs;
		}

		var vertexColorPmaLocation = getCachedShaderMaterialLocation(programHandle, "u_vertexColorPma");
		if (isUniformLocationValid(vertexColorPmaLocation))
		{
			GL.uniform1f(vertexColorPmaLocation, material.usesPremultipliedVertexColor() ? 1.0 : 0.0);
		}

		uploadSharedBatchGeometry(vertices, vertexCount, indices, indexCount, quadCount, usesCanonicalIndices, vertexFormat.stride);
		uploadSelectorData(textureInfo.selectorData, textureInfo.selectorCount);
		configureShaderMaterialAttributes(programHandle, vertexFormat, true);
		submitBatchDraw(indexCount, quadCount, batchStartUs, TextureBatchMode.MULTI_SAMPLER);
		restoreMainProgram();
	}

	private function drawShaderMaterialTextureArrayBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode,
			textureInfo:BatchTextureInfo, quadCount:Int, useCanonicalQuadIndices:Bool, samplerState:SamplerState, material:ShaderMaterial):Void
	{
		var family = textureInfo != null ? textureInfo.arrayFamily : null;
		if (family == null || !supportsTextureArrays())
		{
			throw new RenderError("Texture array batch submitted without texture array support.");
		}

		if (captureRetainedFrame) captureRetainedSupported = false;

		var vertexFormat = material.getVertexFormat();
		var programHandle = getShaderMaterialProgram(TextureBatchMode.TEXTURE_ARRAY, material.effect, vertexFormat, 1, material.getReservedTextureSlotCount());
		useProgram(programHandle.program);
		if (isUniformLocationValid(programHandle.viewSizeLocation))
		{
			GL.uniform2f(programHandle.viewSizeLocation, currentViewportWidth, currentViewportHeight);
		}
		if (isUniformLocationValid(programHandle.maskModeLocation))
		{
			GL.uniform1f(programHandle.maskModeLocation, currentMaskDrawMode ? 1.0 : 0.0);
		}

		applyBlendMode(blendMode);
		var batchStartUs = profilingEnabled ? nowUs() : 0.0;
		var usesCanonicalIndices = useCanonicalQuadIndices && vertexCount == quadCount * 4 && indexCount == quadCount * 6;
		var textureResolveStartUs = profilingEnabled ? nowUs() : 0.0;
		var arrayHandle = uploadTextureArrayFamily(family);
		if (profilingEnabled)
		{
			frameMetrics.textureResolveUs += nowUs() - textureResolveStartUs;
		}

		var textureBindStartUs = profilingEnabled ? nowUs() : 0.0;
		bindTextureAt(0, cast arrayHandle.native, false, arrayHandle.glTarget);
		applyArraySamplerState(arrayHandle, samplerState);
		if (isUniformLocationValid(programHandle.arraySamplerLocation))
		{
			GL.uniform1i(programHandle.arraySamplerLocation, 0);
		}
		if (isUniformLocationValid(programHandle.texturePmaLocation))
		{
			GL.uniform1f(programHandle.texturePmaLocation, family.premultipliedAlpha ? 1.0 : 0.0);
		}
		applyShaderMaterialUniforms(programHandle, material.uniforms);
		applyShaderMaterialTextureInputs(programHandle, material.textureInputs, 1);
		if (profilingEnabled)
		{
			frameMetrics.textureBindUs += nowUs() - textureBindStartUs;
		}

		var vertexColorPmaLocation = getCachedShaderMaterialLocation(programHandle, "u_vertexColorPma");
		if (isUniformLocationValid(vertexColorPmaLocation))
		{
			GL.uniform1f(vertexColorPmaLocation, material.usesPremultipliedVertexColor() ? 1.0 : 0.0);
		}

		uploadSharedBatchGeometry(vertices, vertexCount, indices, indexCount, quadCount, usesCanonicalIndices, vertexFormat.stride);
		uploadSelectorData(textureInfo.selectorData, textureInfo.selectorCount);
		configureShaderMaterialAttributes(programHandle, vertexFormat, true);
		submitBatchDraw(indexCount, quadCount, batchStartUs, TextureBatchMode.TEXTURE_ARRAY);
		restoreMainProgram();
	}

	private function drawSingleTextureBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode, texture:Texture, quadCount:Int,
			useCanonicalQuadIndices:Bool, samplerState:SamplerState):Void
	{
		var batchStartUs = profilingEnabled ? nowUs() : 0.0;
		var usesCanonicalIndices = useCanonicalQuadIndices && vertexCount == quadCount * 4 && indexCount == quadCount * 6;
		var hasTexture = texture != null;
		var activeTexture = texture;
		var textureHandle:TextureHandle = null;
		if (hasTexture)
		{
			var textureResolveStartUs = profilingEnabled ? nowUs() : 0.0;
			textureHandle = uploadTexture(activeTexture.data);
			if (profilingEnabled)
			{
				frameMetrics.textureResolveUs += nowUs() - textureResolveStartUs;
			}
		}

		if (captureRetainedFrame && captureRetainedSupported)
		{
			try
			{
				retainedBatches.push(createRetainedBatch(vertices, vertexCount, indices, indexCount, blendMode, textureHandle, activeTexture,
					hasTexture && activeTexture.data != null ? activeTexture.data.premultipliedAlpha : true, quadCount, hasTexture, samplerState, usesCanonicalIndices));
			}
			catch (error:Dynamic)
			{
				captureRetainedSupported = false;
				clearRetainedBatches();
				throw error;
			}
		}

		applyBlendMode(blendMode);
		useProgram(program);
		if (isUniformLocationValid(samplerLocation)) GL.uniform1i(samplerLocation, 0);
		if (isUniformLocationValid(viewSizeLocation)) GL.uniform2f(viewSizeLocation, currentViewportWidth, currentViewportHeight);
		if (isUniformLocationValid(texturedLocation)) GL.uniform1f(texturedLocation, hasTexture ? 1.0 : 0.0);
		setMainMaskMode(currentMaskDrawMode);
		var textureBindStartUs = hasTexture && profilingEnabled ? nowUs() : 0.0;
		if (hasTexture)
		{
			bindTexture0(cast textureHandle.native, textureHandle.isRenderTarget, textureHandle.glTarget);
			applySamplerState(textureHandle, activeTexture, samplerState);
			if (isUniformLocationValid(texturePmaLocation)) GL.uniform1f(texturePmaLocation, activeTexture.data.premultipliedAlpha ? 1.0 : 0.0);
			if (profilingEnabled)
			{
				frameMetrics.textureBindUs += nowUs() - textureBindStartUs;
			}
		}
		else
		{
			bindTexture0(null);
			if (isUniformLocationValid(texturePmaLocation)) GL.uniform1f(texturePmaLocation, 1.0);
		}

		uploadSharedBatchGeometry(vertices, vertexCount, indices, indexCount, quadCount, usesCanonicalIndices, VertexDataFormat.STANDARD.stride);
		submitBatchDraw(indexCount, quadCount, batchStartUs, TextureBatchMode.SINGLE);
	}

	private function drawMultiSamplerBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode, textureInfo:BatchTextureInfo,
			quadCount:Int, useCanonicalQuadIndices:Bool, samplerState:SamplerState):Void
	{
		var textures = textureInfo != null ? textureInfo.textures : null;
		if (textures == null || textures.length == 0)
		{
			drawSingleTextureBatch(vertices, vertexCount, indices, indexCount, blendMode, null, quadCount, useCanonicalQuadIndices, samplerState);
			return;
		}

		if (captureRetainedFrame) captureRetainedSupported = false;

		var activeTextureCount = textures.length;
		var programHandle = getMultiSamplerProgram(activeTextureCount);
		useProgram(programHandle.program);
		GL.uniform2f(programHandle.viewSizeLocation, currentViewportWidth, currentViewportHeight);
		GL.uniform1f(programHandle.maskModeLocation, currentMaskDrawMode ? 1.0 : 0.0);

		applyBlendMode(blendMode);
		var batchStartUs = profilingEnabled ? nowUs() : 0.0;
		var usesCanonicalIndices = useCanonicalQuadIndices && vertexCount == quadCount * 4 && indexCount == quadCount * 6;
		var textureResolveStartUs = profilingEnabled ? nowUs() : 0.0;
		sharedTextureHandles.resize(0);
		for (texture in textures)
		{
			sharedTextureHandles.push(uploadTexture(texture.data));
		}
		if (profilingEnabled)
		{
			frameMetrics.textureResolveUs += nowUs() - textureResolveStartUs;
		}

		var textureBindStartUs = profilingEnabled ? nowUs() : 0.0;
		for (index in 0...activeTextureCount)
		{
			var handle = sharedTextureHandles[index];
			var texture = textures[index];
			bindTextureAt(index, cast handle.native, handle.isRenderTarget, handle.glTarget);
			applySamplerState(handle, texture, textureInfo.samplerAt(index, samplerState));
			GL.uniform1i(programHandle.samplerLocations[index], index);
			GL.uniform1f(programHandle.texturePmaLocations[index], texture.data.premultipliedAlpha ? 1.0 : 0.0);
		}
		resetUnusedBatchSamplers(programHandle, activeTextureCount);
		if (profilingEnabled)
		{
			frameMetrics.textureBindUs += nowUs() - textureBindStartUs;
		}

		uploadSharedBatchGeometry(vertices, vertexCount, indices, indexCount, quadCount, usesCanonicalIndices, VertexDataFormat.STANDARD.stride);
		uploadSelectorData(textureInfo.selectorData, textureInfo.selectorCount);
		configureAttributesWithSelector(programHandle);
		submitBatchDraw(indexCount, quadCount, batchStartUs, TextureBatchMode.MULTI_SAMPLER);
		restoreMainProgram();
	}

	private function drawTextureArrayBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode, textureInfo:BatchTextureInfo,
			quadCount:Int, useCanonicalQuadIndices:Bool, samplerState:SamplerState):Void
	{
		var family = textureInfo != null ? textureInfo.arrayFamily : null;
		if (family == null || !supportsTextureArrays())
		{
			throw new RenderError("Texture array batch submitted without texture array support.");
		}

		if (captureRetainedFrame) captureRetainedSupported = false;

		var programHandle = getArrayProgram();
		useProgram(programHandle.program);
		if (isUniformLocationValid(programHandle.viewSizeLocation))
		{
			GL.uniform2f(programHandle.viewSizeLocation, currentViewportWidth, currentViewportHeight);
		}
		if (isUniformLocationValid(programHandle.maskModeLocation))
		{
			GL.uniform1f(programHandle.maskModeLocation, currentMaskDrawMode ? 1.0 : 0.0);
		}

		applyBlendMode(blendMode);
		var batchStartUs = profilingEnabled ? nowUs() : 0.0;
		var usesCanonicalIndices = useCanonicalQuadIndices && vertexCount == quadCount * 4 && indexCount == quadCount * 6;
		var textureResolveStartUs = profilingEnabled ? nowUs() : 0.0;
		var arrayHandle = uploadTextureArrayFamily(family);
		if (profilingEnabled)
		{
			frameMetrics.textureResolveUs += nowUs() - textureResolveStartUs;
		}

		var textureBindStartUs = profilingEnabled ? nowUs() : 0.0;
		bindTextureAt(0, cast arrayHandle.native, false, arrayHandle.glTarget);
		applyArraySamplerState(arrayHandle, samplerState);
		if (isUniformLocationValid(programHandle.arraySamplerLocation))
		{
			GL.uniform1i(programHandle.arraySamplerLocation, 0);
		}
		if (isUniformLocationValid(programHandle.texturePmaLocation))
		{
			GL.uniform1f(programHandle.texturePmaLocation, family.premultipliedAlpha ? 1.0 : 0.0);
		}
		if (profilingEnabled)
		{
			frameMetrics.textureBindUs += nowUs() - textureBindStartUs;
		}

		uploadSharedBatchGeometry(vertices, vertexCount, indices, indexCount, quadCount, usesCanonicalIndices, VertexDataFormat.STANDARD.stride);
		uploadSelectorData(textureInfo.selectorData, textureInfo.selectorCount);
		configureAttributesWithSelector(programHandle);
		submitBatchDraw(indexCount, quadCount, batchStartUs, TextureBatchMode.TEXTURE_ARRAY);
		restoreMainProgram();
	}

	private function drawMultiArraySamplerBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode,
			textureInfo:BatchTextureInfo, quadCount:Int, useCanonicalQuadIndices:Bool, samplerState:SamplerState):Void
	{
		var families = textureInfo != null ? textureInfo.arrayFamilies : null;
		if (families == null || families.length == 0 || !supportsTextureArrays())
		{
			throw new RenderError("Multi-array batch submitted without texture array support.");
		}

		if (captureRetainedFrame) captureRetainedSupported = false;

		var activeTextureCount = families.length;
		var programHandle = getMultiArraySamplerProgram(activeTextureCount);
		useProgram(programHandle.program);
		GL.uniform2f(programHandle.viewSizeLocation, currentViewportWidth, currentViewportHeight);
		GL.uniform1f(programHandle.maskModeLocation, currentMaskDrawMode ? 1.0 : 0.0);

		applyBlendMode(blendMode);
		var batchStartUs = profilingEnabled ? nowUs() : 0.0;
		var usesCanonicalIndices = useCanonicalQuadIndices && vertexCount == quadCount * 4 && indexCount == quadCount * 6;
		var textureResolveStartUs = profilingEnabled ? nowUs() : 0.0;
		sharedTextureHandles.resize(0);
		for (family in families)
		{
			sharedTextureHandles.push(uploadTextureArrayFamily(family));
		}
		if (profilingEnabled)
		{
			frameMetrics.textureResolveUs += nowUs() - textureResolveStartUs;
		}

		var textureBindStartUs = profilingEnabled ? nowUs() : 0.0;
		for (index in 0...activeTextureCount)
		{
			var handle = sharedTextureHandles[index];
			var family = families[index];
			bindTextureAt(index, cast handle.native, false, handle.glTarget);
			applyArraySamplerState(handle, textureInfo.samplerAt(index, samplerState));
			GL.uniform1i(programHandle.samplerLocations[index], index);
			GL.uniform1f(programHandle.texturePmaLocations[index], family != null && family.premultipliedAlpha ? 1.0 : 0.0);
		}
		resetUnusedBatchSamplers(programHandle, activeTextureCount);
		if (profilingEnabled)
		{
			frameMetrics.textureBindUs += nowUs() - textureBindStartUs;
		}

		uploadSharedBatchGeometry(vertices, vertexCount, indices, indexCount, quadCount, usesCanonicalIndices, VertexDataFormat.STANDARD.stride);
		uploadSelectorData(textureInfo.selectorData, textureInfo.selectorCount);
		uploadSecondarySelectorData(textureInfo.secondarySelectorData, textureInfo.secondarySelectorCount);
		configureAttributesWithSelector(programHandle);
		submitBatchDraw(indexCount, quadCount, batchStartUs, TextureBatchMode.MULTI_ARRAY_SAMPLER);
		restoreMainProgram();
	}

	private function drawParticleSingleBatch(instanceData:Float32Array, instanceCount:Int, blendMode:BlendMode, textureInfo:BatchTextureInfo,
			samplerState:SamplerState):Void
	{
		var texture = textureInfo != null ? textureInfo.texture : null;
		var activeTexture = texture != null ? texture : whiteTexture;
		var hasTexture = texture != null;
		var textureHandle:TextureHandle = null;
		var batchStartUs = profilingEnabled ? nowUs() : 0.0;

		if (hasTexture)
		{
			var textureResolveStartUs = profilingEnabled ? nowUs() : 0.0;
			textureHandle = uploadTexture(activeTexture.data);
			if (profilingEnabled)
			{
				frameMetrics.textureResolveUs += nowUs() - textureResolveStartUs;
			}
		}

		var programHandle = getParticleProgram();
		useProgram(programHandle.program);
		applyBlendMode(blendMode);
		if (isUniformLocationValid(programHandle.viewSizeLocation))
		{
			GL.uniform2f(programHandle.viewSizeLocation, currentViewportWidth, currentViewportHeight);
		}
		if (isUniformLocationValid(programHandle.maskModeLocation))
		{
			GL.uniform1f(programHandle.maskModeLocation, currentMaskDrawMode ? 1.0 : 0.0);
		}

		var textureBindStartUs = profilingEnabled ? nowUs() : 0.0;
		if (hasTexture)
		{
			bindTexture0(cast textureHandle.native, textureHandle.isRenderTarget, textureHandle.glTarget);
			applySamplerState(textureHandle, activeTexture, samplerState);
			if (isUniformLocationValid(programHandle.samplerLocation))
			{
				GL.uniform1i(programHandle.samplerLocation, 0);
			}
			if (isUniformLocationValid(programHandle.texturePmaLocation))
			{
				GL.uniform1f(programHandle.texturePmaLocation, activeTexture.data.premultipliedAlpha ? 1.0 : 0.0);
			}
		}
		else if (isUniformLocationValid(programHandle.texturePmaLocation))
		{
			bindTexture0(null);
			GL.uniform1f(programHandle.texturePmaLocation, 1.0);
		}
		if (profilingEnabled && hasTexture)
		{
			frameMetrics.textureBindUs += nowUs() - textureBindStartUs;
		}

		uploadParticleInstanceData(instanceData, instanceCount);
		var drawSubmitUs = submitParticleDraw(programHandle, instanceCount);
		if (profilingEnabled)
		{
			frameMetrics.drawSubmitUs += drawSubmitUs;
			frameMetrics.batchSubmitUs += nowUs() - batchStartUs;
			frameMetrics.meshBatchDrawCalls++;
			frameMetrics.singleTextureBatchDrawCalls++;
		}

		recordDraw();
		renderedQuadCount += instanceCount;
		resetParticleAttributes(programHandle);
		restoreMainProgram();
	}

	private function drawParticleMultiSamplerBatch(instanceData:Float32Array, instanceCount:Int, blendMode:BlendMode, textureInfo:BatchTextureInfo,
			samplerState:SamplerState):Void
	{
		var textures = textureInfo != null ? textureInfo.textures : null;
		if (textures == null || textures.length == 0)
		{
			throw new RenderError("Instanced particle multi-sampler batch submitted without textures.");
		}

		var activeTextureCount = textures.length;
		var programHandle = getParticleMultiSamplerProgram(activeTextureCount);
		useProgram(programHandle.program);
		applyBlendMode(blendMode);
		if (isUniformLocationValid(programHandle.viewSizeLocation))
		{
			GL.uniform2f(programHandle.viewSizeLocation, currentViewportWidth, currentViewportHeight);
		}
		if (isUniformLocationValid(programHandle.maskModeLocation))
		{
			GL.uniform1f(programHandle.maskModeLocation, currentMaskDrawMode ? 1.0 : 0.0);
		}

		var batchStartUs = profilingEnabled ? nowUs() : 0.0;
		var textureResolveStartUs = profilingEnabled ? nowUs() : 0.0;
		sharedTextureHandles.resize(0);
		for (texture in textures)
		{
			sharedTextureHandles.push(uploadTexture((texture != null ? texture : whiteTexture).data));
		}
		if (profilingEnabled)
		{
			frameMetrics.textureResolveUs += nowUs() - textureResolveStartUs;
		}

		var textureBindStartUs = profilingEnabled ? nowUs() : 0.0;
		for (index in 0...activeTextureCount)
		{
			var handle = sharedTextureHandles[index];
			var location = index < programHandle.samplerLocations.length ? programHandle.samplerLocations[index] : null;
			var pmaLocation = index < programHandle.texturePmaLocations.length ? programHandle.texturePmaLocations[index] : null;
			if (handle == null || location == null) continue;
			bindTextureAt(index, cast handle.native, false, handle.glTarget);
			applySamplerState(handle, textures[index] != null ? textures[index] : whiteTexture, samplerState);
			GL.uniform1i(location, index);
			if (isUniformLocationValid(pmaLocation))
			{
				GL.uniform1f(pmaLocation, textures[index] != null && textures[index].data != null && textures[index].data.premultipliedAlpha ? 1.0 : 0.0);
			}
		}
		if (profilingEnabled)
		{
			frameMetrics.textureBindUs += nowUs() - textureBindStartUs;
		}

		uploadParticleInstanceData(instanceData, instanceCount);
		var drawSubmitUs = submitParticleDraw(programHandle, instanceCount);
		if (profilingEnabled)
		{
			frameMetrics.drawSubmitUs += drawSubmitUs;
			frameMetrics.batchSubmitUs += nowUs() - batchStartUs;
			frameMetrics.meshBatchDrawCalls++;
			frameMetrics.multiTextureBatchDrawCalls++;
		}

		recordDraw();
		renderedQuadCount += instanceCount;
		resetParticleAttributes(programHandle);
		restoreMainProgram();
	}

	private function drawParticleArrayBatch(instanceData:Float32Array, instanceCount:Int, blendMode:BlendMode, textureInfo:BatchTextureInfo,
			samplerState:SamplerState):Void
	{
		var family = textureInfo != null ? textureInfo.arrayFamily : null;
		if (family == null || !supportsTextureArrays())
		{
			throw new RenderError("Instanced particle batch submitted without texture array support.");
		}

		var batchStartUs = profilingEnabled ? nowUs() : 0.0;
		var textureResolveStartUs = profilingEnabled ? nowUs() : 0.0;
		var arrayHandle = uploadTextureArrayFamily(family);
		if (profilingEnabled)
		{
			frameMetrics.textureResolveUs += nowUs() - textureResolveStartUs;
		}

		var programHandle = getParticleArrayProgram();
		useProgram(programHandle.program);
		applyBlendMode(blendMode);
		if (isUniformLocationValid(programHandle.viewSizeLocation))
		{
			GL.uniform2f(programHandle.viewSizeLocation, currentViewportWidth, currentViewportHeight);
		}
		if (isUniformLocationValid(programHandle.maskModeLocation))
		{
			GL.uniform1f(programHandle.maskModeLocation, currentMaskDrawMode ? 1.0 : 0.0);
		}

		var textureBindStartUs = profilingEnabled ? nowUs() : 0.0;
		bindTextureAt(0, cast arrayHandle.native, false, arrayHandle.glTarget);
		applyArraySamplerState(arrayHandle, samplerState);
		if (isUniformLocationValid(programHandle.arraySamplerLocation))
		{
			GL.uniform1i(programHandle.arraySamplerLocation, 0);
		}
		if (isUniformLocationValid(programHandle.texturePmaLocation))
		{
			GL.uniform1f(programHandle.texturePmaLocation, family.premultipliedAlpha ? 1.0 : 0.0);
		}
		if (profilingEnabled)
		{
			frameMetrics.textureBindUs += nowUs() - textureBindStartUs;
		}

		uploadParticleInstanceData(instanceData, instanceCount);
		var drawSubmitUs = submitParticleDraw(programHandle, instanceCount);
		if (profilingEnabled)
		{
			frameMetrics.drawSubmitUs += drawSubmitUs;
			frameMetrics.batchSubmitUs += nowUs() - batchStartUs;
			frameMetrics.meshBatchDrawCalls++;
			frameMetrics.arrayTextureBatchDrawCalls++;
		}

		recordDraw();
		renderedQuadCount += instanceCount;
		resetParticleAttributes(programHandle);
		restoreMainProgram();
	}

	private function uploadSharedBatchGeometry(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, quadCount:Int,
			usesCanonicalIndices:Bool, vertexStride:Int):Void
	{
		var vertexUploadStartUs = profilingEnabled ? nowUs() : 0.0;
		uploadVertexData(vertices, vertexCount, vertexStride);
		if (profilingEnabled)
		{
			frameMetrics.vertexUploadUs += nowUs() - vertexUploadStartUs;
			frameMetrics.vertexUploadBytes += lastVertexUploadBytes;
		}

		var indexUploadStartUs = profilingEnabled ? nowUs() : 0.0;
		if (usesCanonicalIndices)
		{
			bindCanonicalQuadIndexBuffer(quadCount);
		}
		else
		{
			uploadIndexData(indices, indexCount);
		}
		if (profilingEnabled)
		{
			frameMetrics.indexUploadUs += nowUs() - indexUploadStartUs;
			if (usesCanonicalIndices) frameMetrics.canonicalIndexBatches++;
			else frameMetrics.indexUploadBytes += indexCount * UInt16Array.BYTES_PER_ELEMENT;
		}
	}

	private function submitBatchDraw(indexCount:Int, quadCount:Int, batchStartUs:Float, mode:TextureBatchMode):Void
	{
		var drawStartUs = profilingEnabled ? nowUs() : 0.0;
		drawIndexedGeometry(indexCount);
		if (profilingEnabled)
		{
			frameMetrics.drawSubmitUs += nowUs() - drawStartUs;
			frameMetrics.batchSubmitUs += nowUs() - batchStartUs;
			frameMetrics.meshBatchDrawCalls++;
			switch (mode)
			{
				case TextureBatchMode.MULTI_SAMPLER:
					frameMetrics.multiTextureBatchDrawCalls++;
				case TextureBatchMode.TEXTURE_ARRAY, TextureBatchMode.MULTI_ARRAY_SAMPLER:
					frameMetrics.arrayTextureBatchDrawCalls++;
				default:
					frameMetrics.singleTextureBatchDrawCalls++;
			}
		}

		recordDraw();
		renderedQuadCount += quadCount;
	}

	public function endFrame():Void
	{
		if (captureRetainedFrame)
		{
			// Capture records are created before upload/setup/submission. A failed
			// draw must not become a ready frame even if callers catch and continue.
			if (captureRetainedSupported && drawCallCount - captureDrawCallStart == retainedBatches.length)
			{
				retainedSceneRevision = captureSceneRevision;
			}
			else
			{
				clearRetainedBatches();
				retainedSceneRevision = -1;
			}
			captureRetainedFrame = false;
			captureRetainedSupported = true;
			captureDrawCallStart = 0;
			captureSceneRevision = -1;
		}

		while (clipStateStack.length > 0)
		{
			popClipRect();
		}

		while (frameStateStack.length > 0)
		{
			popRenderTarget();
		}

		activeVertexBuffer = null;
		activeSelectorBuffer = null;
		activeParticleInstanceBuffer = null;
		activeIndexBuffer = null;
		bindTexture0(null);
		#if !(js && html5)
		GL.bindVertexArray(null);
		currentVertexArrayBinding = null;
		#end
		GL.bindBuffer(GL.ARRAY_BUFFER, null);
		currentArrayBufferBinding = null;
		GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER, null);
		setMainMaskMode(false);
		setColorMask(true, true, true, true);
		GL.disable(GL.STENCIL_TEST);
		stencilReference = 0;
		currentStencilRestoreEnabled = false;
		currentStencilRestoreReference = -1;
		stencilRestoreStateDirty = true;
		useProgram(null);
		frameActive = false;
	}

	public function endOffscreenPass(interop:Bool = false):Void
	{
		// Close this scope only. A lazy RenderView sync may be nested inside
		// an ordinary frame or another offscreen capture.
		popRenderTarget();

		if (interop) restoreMainProgram();
	}

	public function endExternalDraw(interop:Bool = false):Void
	{
		flushCommands();
		markRenderTargetWritten();
		popRenderTarget();
		if (interop) restoreMainProgram();
	}

	public function setProfilingEnabled(value:Bool):Void
	{
		profilingEnabled = value;
	}

	public function endMask():Void
	{
		ensureInitialized();

		setColorMask(true, true, true, true);
		setMainMaskMode(false);
		if (stencilReference > 0)
		{
			stencilReference--;
		}
		restoreStencilState(stencilReference);
	}

	public function endIsolatedMask():Void
	{
		ensureInitialized();

		setColorMask(true, true, true, true);
		setMainMaskMode(false);
		clearStencilBufferActiveScissor();
		restoreStencilState(0);
	}

	public function flushCommands():Void
	{
		ensureInitialized();
		GL.flush();
	}

	public function getDrawCallCount():Int
	{
		return drawCallCount;
	}

	public function getGPUBackend():GPUBackend
	{
		#if (js && html5)
		return GPUBackend.WEBGL;
		#else
		return GPUBackend.OPENGL;
		#end
	}

	public function getDetectedGraphicsProfile():GraphicsProfile
	{
		ensureInitialized();
		return detectedGraphicsProfile;
	}

	public function getMaxBatchTextureSlots():Int
	{
		ensureInitialized();
		return maxBatchTextureSlots;
	}

	public function getMaxTextureSize():Int
	{
		ensureInitialized();
		return maxTextureSize;
	}

	public function getMaxRenderTargetSamples():Int
	{
		ensureInitialized();
		return maxMsaaSamples;
	}

	public function getProfileTextureSlotCap():Int
	{
		ensureInitialized();
		return profileTextureSlotCap;
	}

	public function getReportedTextureSlots():Int
	{
		ensureInitialized();
		return reportedTextureSlots;
	}

	public function getGraphicsProfileSummary():String
	{
		ensureInitialized();
		return graphicsProfileDecision;
	}

	public function getResolvedGraphicsProfile():GraphicsProfile
	{
		ensureInitialized();
		return resolvedGraphicsProfile;
	}

	public function getVideoMemoryBytes():Float
	{
		// The texture totals are always kept; reporting them is off unless asked for (advanced_stats, or vram_stats on its own)
		#if (advanced_stats || vram_stats)
		return textureMemory.totalBytes;
		#else
		return -1.0;
		#end
	}
	public function getTextureMemoryStats():gx.rendering.TextureMemoryStats {
		var result=textureMemory.snapshot();result.stagingCpuBytes=arrayReloadBuffer!=null ? arrayReloadBuffer.length : 0;
		for(handle in textureArrayHandles) if(handle.preparation!=null) result.decoderReservedBytes+=handle.preparation.decoderReservedBytes;
		return result;
	}
	#if telemetry
	public function timeGpu(wanted:Bool):Void
	{
		// Query objects are WebGL 2's, OpenGL ES 3's and OpenGL 3's: WebGL 1 has its timer queries on the extension alone
		gpuTimer.wanted = wanted && switch (detectedGLProfile)
		{
			case GLProfile.WEBGL2, GLProfile.OPENGLES3, GLProfile.OPENGL3: true;
			default: false;
		};
	}

	public function endGpuFrame(frame:Int):Void gpuTimer.end(frame);

	public function takeGpuTimes():Array<Array<Int>> return gpuTimer.take();

	public function listTextures():Array<gx.rendering._internal.ITextureInventoryContext.TextureInventoryEntry>
	{
		var list:Array<gx.rendering._internal.ITextureInventoryContext.TextureInventoryEntry> = [];
		for (data in textureHandles.keys())
		{
			// One in an array family is there
			var bytes = textureMemory.bytes(textureHandles.get(data));
			var kept:Float = data.pixels != null ? data.pixels.length : 0.0;
			if (bytes > 0.0 || kept > 0.0) list.push({name: "Texture", width: data.width, height: data.height, bytes: bytes, keptBytes: kept});
		}
		for (family in textureArrayHandles.keys())
		{
			list.push({name: "Texture array of " + family.layerCount, width: family.width, height: family.height,
				bytes: textureMemory.bytes(textureArrayHandles.get(family)), keptBytes: 0.0});
		}
		for (target in renderTargetHandles.keys())
		{
			list.push({name: "Render target", width: target.width, height: target.height, bytes: textureMemory.bytes(renderTargetHandles.get(target)), keptBytes: 0.0});
		}
		return list;
	}
	#end
	public function getTextureGeneration():Int return contextGeneration;
	public function getTextureDataMemoryBytes(data:TextureData):Float {
		if(data==null)return 0;
		return textureMemory.bytes(data.isRenderTarget() ? cast renderTargetHandles.get(data.renderTarget) : cast textureHandles.get(data));
	}
	public function getTextureArrayMemoryBytes(family:TextureArrayFamily):Float
		return family!=null ? textureMemory.bytes(textureArrayHandles.get(family)) : 0;

	public function getTextureUploadCount():Int
	{
		return textureUploadCount;
	}

	public function getRenderedQuadCount():Int
	{
		return renderedQuadCount;
	}

	public function getTextureArraySupportReason():String
	{
		ensureInitialized();
		return textureArraySupportReason;
	}

	public function supportsTextureArrays():Bool
	{
		ensureInitialized();
		return textureArraysSupported;
	}

	public function supportsPackedTextureFamily(family:PackedTextureVariantFamily):Bool
	{
		ensureInitialized();
		return switch (family)
		{
			case PackedTextureVariantFamily.RAW, null: true;
			case PackedTextureVariantFamily.ASTC: enableExtensionSet(["WEBGL_compressed_texture_astc", "WEBKIT_WEBGL_compressed_texture_astc",
				"KHR_texture_compression_astc_ldr", "GL_KHR_texture_compression_astc_ldr", "OES_texture_compression_astc", "GL_OES_texture_compression_astc"]);
			case PackedTextureVariantFamily.BC7: enableExtensionSet(["EXT_texture_compression_bptc", "GL_EXT_texture_compression_bptc", "ARB_texture_compression_bptc",
				"GL_ARB_texture_compression_bptc"]);
			case _: false;
		};
	}

	public function hasRetainedFrame(sceneRevision:Int):Bool
	{
		if (retainedSceneRevision != sceneRevision || retainedBatches.length == 0) return false;
		for (batch in retainedBatches)
		{
			var current = batch.isTextureCurrent();
			if (current && batch.textured)
			{
				var data = batch.textureData;
				if (data.isRenderTarget())
				{
					var target = renderTargetHandles.get(data.renderTarget);
					current = target != null && target.textureHandle == batch.textureHandle;
				}
				else current = textureHandles.get(data) == batch.textureHandle;
			}
			if (!current) return false;
		}
		return true;
	}

	public function popClipRect():Void
	{
		if (clipStateStack.length == 0) return;

		var previous = clipStateStack.pop();
		setScissorState(previous.enabled, previous.x, previous.y, previous.width, previous.height);
	}

	public function popRenderTarget():Void
	{
		if (frameStateStack.length == 0) return;

		// A nested external viewport borrows the same target; its pop is not
		// the end of that target's pass and must not resolve it prematurely.
		var previous = frameStateStack[frameStateStack.length - 1];
		while (clipStateStack.length > previous.clipDepth) popClipRect();
		if (currentRenderTargetHandle != null && currentRenderTargetHandle != previous.renderTargetHandle)
		{
			resolveRenderTargetHandleIfNeeded(currentRenderTargetHandle);
		}

		frameStateStack.pop();
		applyFramebuffer(previous.framebuffer);
		currentRenderTargetHandle = previous.renderTargetHandle;
		applyViewport(previous.viewportX, previous.viewportY, previous.viewportWidth, previous.viewportHeight);
		setScissorState(previous.scissorEnabled, previous.scissorX, previous.scissorY, previous.scissorWidth, previous.scissorHeight);
		setColorMask(true, true, true, true);
		restoreStencilState(previous.stencilReference);
		setMainMaskMode(previous.maskDrawMode);
		// Something in a mask's shape was drawn into a texture first. The rest of the shape is still to come
		if (previous.maskDrawMode) takeMaskShape(previous.maskShapeOp);
		collectRetiredRenderTargets();
	}

	public function pushClipRect(rect:Rectangle):Void
	{
		ensureInitialized();
		if (captureRetainedFrame) captureRetainedSupported = false;

		var previousEnabled = currentScissorEnabled;
		var previousX = currentScissorX;
		var previousY = currentScissorY;
		var previousWidth = currentScissorWidth;
		var previousHeight = currentScissorHeight;

		clipStateStack.push(new ClipState(previousEnabled, previousX, previousY, previousWidth, previousHeight));

		var left = ClipPixels.left(rect), bottom = ClipPixels.bottom(rect);
		var nextX = currentViewportX + left;
		var nextY = currentViewportY + currentViewportHeight - bottom;
		var nextWidth = ClipPixels.right(rect) - left;
		var nextHeight = bottom - ClipPixels.top(rect);

		if (previousEnabled)
		{
			var clipped = intersectScissor(nextX, nextY, nextWidth, nextHeight, previousX, previousY, previousWidth, previousHeight);
			nextX = clipped.x;
			nextY = clipped.y;
			nextWidth = clipped.width;
			nextHeight = clipped.height;
		}

		setScissorState(true, nextX, nextY, nextWidth < 0 ? 0 : nextWidth, nextHeight < 0 ? 0 : nextHeight);
	}

	public function pushRenderTarget(?target:RenderTarget, ?viewport:Viewport, clearColor:Int = 0, clearAlpha:Float = 0.0, clear:Bool = false):Void
	{
		ensureInitialized();
		#if telemetry
		// Everything drawn is drawn into a target, so this comes before the first of a frame
		gpuTimer.begin();
		#end
		// Allocation can fail. Do not leave a phantom stack frame for the caller to pop.
		var targetHandle = target != null ? ensureRenderTarget(target) : null;

		frameStateStack.push(new FrameState(
			currentFramebuffer,
			currentMaskDrawMode,
			maskShapeOp,
			currentRenderTargetHandle,
			currentScissorEnabled,
			currentScissorHeight,
			currentScissorWidth,
			currentScissorX,
			currentScissorY,
			stencilReference,
			currentViewportHeight,
			currentViewportWidth,
			currentViewportX,
			currentViewportY,
			clipStateStack.length
		));

		if (target != null)
		{
			applyFramebuffer(targetHandle.framebuffer);
			currentRenderTargetHandle = targetHandle;
			targetHandle.resolveDirty = targetHandle.resolveFramebuffer != null;
		}
		else
		{
			var currentState = frameStateStack[frameStateStack.length - 1];
			applyFramebuffer(currentState.framebuffer);
			currentRenderTargetHandle = currentState.renderTargetHandle;
		}

		if (viewport != null)
		{
			applyViewport(viewport.x, viewport.y, viewport.width, viewport.height);
		}

		setScissorState(false, 0, 0, 0, 0);
		restoreStencilState(0);
		setMainMaskMode(false);
		setColorMask(true, true, true, true);

		if (clear)
		{
			if (profilingEnabled && target != null) frameMetrics.renderTargetClearCount++;
			clearFramebuffer(
				clearColor,
				clearAlpha,
				target == null || target.useDepthStencil,
				target != null && target.texture != null && target.texture.data.premultipliedAlpha
			);
		}
	}

	public function replayRetainedFrame(sceneRevision:Int):Void
	{
		if (!hasRetainedFrame(sceneRevision))
		{
			// Readiness is metadata-only; reclaim stale geometry at this draw boundary.
			if (retainedSceneRevision == sceneRevision) clearRetainedBatches();
			return;
		}

		useProgram(program);
		if (isUniformLocationValid(samplerLocation)) GL.uniform1i(samplerLocation, 0);
		if (isUniformLocationValid(viewSizeLocation)) GL.uniform2f(viewSizeLocation, currentViewportWidth, currentViewportHeight);
		setMainMaskMode(currentMaskDrawMode);
		for (batch in retainedBatches)
		{
			#if benchmark_phase_metrics
			var batchStartUs = profilingEnabled ? nowUs() : 0.0;
			#end
			applyBlendMode(batch.blendMode);
			if (batch.textured)
			{
				if (isUniformLocationValid(texturedLocation)) GL.uniform1f(texturedLocation, 1.0);
				bindTexture0(cast batch.textureHandle.native, batch.textureHandle.isRenderTarget, batch.textureHandle.glTarget);
				applySamplerState(batch.textureHandle, batch.texture, batch.samplerState);
				if (isUniformLocationValid(texturePmaLocation)) GL.uniform1f(texturePmaLocation, batch.texturePma ? 1.0 : 0.0);
			}
			else
			{
				if (isUniformLocationValid(texturedLocation)) GL.uniform1f(texturedLocation, 0.0);
			}
			bindRetainedBatchGeometry(batch);
			#if benchmark_phase_metrics
			var drawStartUs = profilingEnabled ? nowUs() : 0.0;
			#end
			drawIndexedGeometry(batch.indexCount);
			#if benchmark_phase_metrics
			if (profilingEnabled)
			{
				frameMetrics.drawSubmitUs += nowUs() - drawStartUs;
				frameMetrics.batchSubmitUs += nowUs() - batchStartUs;
			}
			#end
			if (profilingEnabled) frameMetrics.retainedReplayDrawCalls++;
			recordDraw();
			renderedQuadCount += batch.quadCount;
		}
	}

	private function ensureInitialized():Void
	{
		if (program != null)
		{
			if (currentViewportWidth < 0)
			{
				// External writer invalidation means unknown, not framebuffer 0 or
				// a -1-sized view. Recover once before any draw or nested target push.
				currentFramebuffer = GLBindings.framebuffer(GL.FRAMEBUFFER_BINDING);
				var actualViewport:lime.utils.Int32Array = cast GL.getParameter(GL.VIEWPORT);
				currentViewportX = Std.int(actualViewport[0]);
				currentViewportY = Std.int(actualViewport[1]);
				currentViewportWidth = Std.int(actualViewport[2]);
				currentViewportHeight = Std.int(actualViewport[3]);
				currentScissorEnabled = GL.isEnabled(GL.SCISSOR_TEST);
				var actualScissor:lime.utils.Int32Array = cast GL.getParameter(GL.SCISSOR_BOX);
				currentScissorX = Std.int(actualScissor[0]);
				currentScissorY = Std.int(actualScissor[1]);
				currentScissorWidth = Std.int(actualScissor[2]);
				currentScissorHeight = Std.int(actualScissor[3]);
			}
			return;
		}

		// A context Graphaxe presents to its own window draws frames into that window's
		// default framebuffer, which is bound now, before any work is queued. A context
		// embedded in another renderer (no native window) draws wherever the host binds.
		windowFramebufferKnown = nativeWindow != null;
		windowFramebuffer = windowFramebufferKnown ? GLBindings.framebuffer(GL.FRAMEBUFFER_BINDING) : null;
		resolveContextBackendInfo();
		resolveBlockUploadSupport();
		resolveBlendEquationSupport();
		var pendingProgram = buildProgram(VERTEX_SHADER, FRAGMENT_SHADER);
		var pendingVertexBuffer:GLBuffer = null;
		var pendingSelectorBuffer:GLBuffer = null;
		var pendingSecondarySelectorBuffer:GLBuffer = null;
		var pendingIndexBuffer:GLBuffer = null;
		try
		{
			pendingVertexBuffer = resources.createBuffer();
			if (pendingVertexBuffer == null) throw new RenderError("Could not allocate core vertex buffer.");
			pendingSelectorBuffer = resources.createBuffer();
			if (pendingSelectorBuffer == null) throw new RenderError("Could not allocate core selector buffer.");
			pendingSecondarySelectorBuffer = resources.createBuffer();
			if (pendingSecondarySelectorBuffer == null) throw new RenderError("Could not allocate core secondary selector buffer.");
			pendingIndexBuffer = resources.createBuffer();
			if (pendingIndexBuffer == null) throw new RenderError("Could not allocate core index buffer.");
			var pendingViewSizeLocation = GL.getUniformLocation(pendingProgram, "u_viewSize");
			var pendingSamplerLocation = GL.getUniformLocation(pendingProgram, "u_texture");
			var pendingTexturedLocation = GL.getUniformLocation(pendingProgram, "u_textured");
			var pendingTexturePmaLocation = GL.getUniformLocation(pendingProgram, "u_texturePma");
			var pendingMaskModeLocation = GL.getUniformLocation(pendingProgram, "u_maskMode");
			var pendingPositionLocation = GL.getAttribLocation(pendingProgram, "a_position");
			var pendingTexCoordLocation = GL.getAttribLocation(pendingProgram, "a_texCoord");
			var pendingColorLocation = GL.getAttribLocation(pendingProgram, "a_color");
			reportedTextureSlots = queryReportedTextureSlots();
			maxTextureSize = queryMaxTextureSize();
			// Direct native-video YUV rendering now uses regular RED/RG textures plus our own shader,
			// not EXT_YUV_target. On native GL backends, treat that path as available by default and
			// let runtime fallback handle any unexpected driver/backend failures.
			nativeVideoDirectYuvTargetSupported = true;
			// Keep desktop/native video on the C++ NV12->RGBA upload path by default for now.
			// The GPU composition path remains available for future opt-in/validation work.
			nativeVideoGpuCompositionSupported = false;
			resolveMSAARenderTargetSupport();
			validatedTextureArraysSupported = resolveTextureArraySupport();
			resolveGraphicsProfileInfo();
			textureArraysSupported = resolvedGraphicsProfile.supportsTextureArrays() && validatedTextureArraysSupported;
			particlesInstancingSupported = resolveParticleInstancingSupport();
			profileTextureSlotCap = resolvedGraphicsProfile.getTextureSlotCap();
			maxBatchTextureSlots = resolveMaxBatchTextureSlots();
			updateTextureArrayPolicyReason();

			// Publish the core only after all required setup has completed.
			vertexBuffer = pendingVertexBuffer;
			selectorBuffer = pendingSelectorBuffer;
			secondarySelectorBuffer = pendingSecondarySelectorBuffer;
			indexBuffer = pendingIndexBuffer;
			viewSizeLocation = pendingViewSizeLocation;
			samplerLocation = pendingSamplerLocation;
			texturedLocation = pendingTexturedLocation;
			texturePmaLocation = pendingTexturePmaLocation;
			maskModeLocation = pendingMaskModeLocation;
			mainMaskMode = false;
			positionLocation = pendingPositionLocation;
			texCoordLocation = pendingTexCoordLocation;
			colorLocation = pendingColorLocation;
			program = pendingProgram;
		}
		catch (error:Dynamic)
		{
			if (pendingVertexBuffer != null) resources.deleteBuffer(pendingVertexBuffer);
			if (pendingSelectorBuffer != null) resources.deleteBuffer(pendingSelectorBuffer);
			if (pendingSecondarySelectorBuffer != null) resources.deleteBuffer(pendingSecondarySelectorBuffer);
			if (pendingIndexBuffer != null) resources.deleteBuffer(pendingIndexBuffer);
			resources.deleteProgram(pendingProgram);
			throw error;
		}
	}

	private function ensureSimpleQuadInitialized():Void
	{
		ensureSimpleQuadProgramInitialized();
		ensureSimpleQuadGeometryInitialized();
	}

	/** Filters share unit-quad geometry, not the ordinary quad program. */
	private function ensureSimpleQuadGeometryInitialized():Void
	{
		if (simpleQuadVertexBuffer != null) return;

		var pendingBuffer = resources.createBuffer();
		if (pendingBuffer == null) throw new RenderError('Could not allocate unit-quad vertex buffer.');
		try
		{
			var vertices = new Float32Array(16);
			vertices[0] = 0.0; vertices[1] = 0.0; vertices[2] = 0.0; vertices[3] = 0.0;
			vertices[4] = 1.0; vertices[5] = 0.0; vertices[6] = 1.0; vertices[7] = 0.0;
			vertices[8] = 1.0; vertices[9] = 1.0; vertices[10] = 1.0; vertices[11] = 1.0;
			vertices[12] = 0.0; vertices[13] = 1.0; vertices[14] = 0.0; vertices[15] = 1.0;
			bindArrayBuffer(pendingBuffer);
			#if (js && html5)
			GL.bufferDataWEBGL(GL.ARRAY_BUFFER, vertices, GL.STATIC_DRAW);
			#else
			GL.bufferData(GL.ARRAY_BUFFER, vertices.byteLength, vertices, GL.STATIC_DRAW);
			#end
			simpleQuadVertexBuffer = pendingBuffer;
		}
		catch (error:Dynamic)
		{
			if (currentArrayBufferBinding == pendingBuffer) currentArrayBufferBinding = null;
			resources.deleteBuffer(pendingBuffer);
			throw error;
		}
	}

	private function ensureSimpleQuadProgramInitialized():Void
	{
		if (simpleQuadProgram == null)
		{
			var started=batchShaderObserver!=null ? gx.utils.TimeTools.nowSeconds() : 0.0;
			var pendingProgram = buildProgram(SIMPLE_QUAD_VERTEX_SHADER, SIMPLE_QUAD_FRAGMENT_SHADER);
			try
			{
				var pendingSimpleQuadViewSizeLocation = GL.getUniformLocation(pendingProgram, "u_viewSize");
				var pendingSimpleQuadMaskModeLocation = GL.getUniformLocation(pendingProgram, "u_maskMode");
				var pendingSimpleQuadSamplerLocation = GL.getUniformLocation(pendingProgram, "u_texture");
				var pendingSimpleQuadTexturedLocation = GL.getUniformLocation(pendingProgram, "u_textured");
				var pendingSimpleQuadTexturePmaLocation = GL.getUniformLocation(pendingProgram, "u_texturePma");
				var pendingSimpleQuadLocalRectLocation = GL.getUniformLocation(pendingProgram, "u_localRect");
				var pendingSimpleQuadUvRectLocation = GL.getUniformLocation(pendingProgram, "u_uvRect");
				var pendingSimpleQuadColorLocation = GL.getUniformLocation(pendingProgram, "u_color");
				var pendingSimpleQuadModelXLocation = GL.getUniformLocation(pendingProgram, "u_modelX");
				var pendingSimpleQuadModelYLocation = GL.getUniformLocation(pendingProgram, "u_modelY");
				var pendingSimpleQuadPositionLocation = GL.getAttribLocation(pendingProgram, "a_positionUnit");
				var pendingSimpleQuadTexCoordLocation = GL.getAttribLocation(pendingProgram, "a_texCoordUnit");
				simpleQuadViewSizeLocation = pendingSimpleQuadViewSizeLocation;
				simpleQuadMaskModeLocation = pendingSimpleQuadMaskModeLocation;
				simpleQuadSamplerLocation = pendingSimpleQuadSamplerLocation;
				simpleQuadTexturedLocation = pendingSimpleQuadTexturedLocation;
				simpleQuadTexturePmaLocation = pendingSimpleQuadTexturePmaLocation;
				simpleQuadLocalRectLocation = pendingSimpleQuadLocalRectLocation;
				simpleQuadUvRectLocation = pendingSimpleQuadUvRectLocation;
				simpleQuadColorLocation = pendingSimpleQuadColorLocation;
				simpleQuadModelXLocation = pendingSimpleQuadModelXLocation;
				simpleQuadModelYLocation = pendingSimpleQuadModelYLocation;
				simpleQuadPositionLocation = pendingSimpleQuadPositionLocation;
				simpleQuadTexCoordLocation = pendingSimpleQuadTexCoordLocation;
				simpleQuadProgram = pendingProgram;
			}
			catch (error:Dynamic)
			{
				resources.deleteProgram(pendingProgram);
				throw error;
			}
			if(batchShaderObserver!=null)batchShaderObserver.batchFastQuadCompiled((gx.utils.TimeTools.nowSeconds()-started)*1000);
		}
	}

	private function ensureVideoYuvInitialized():Void
	{
		ensureSimpleQuadInitialized();
		if (videoYuvProgram != null) return;

		var compiledProgram = buildProgram(SIMPLE_QUAD_VERTEX_SHADER, VIDEO_YUV_FRAGMENT_SHADER);
		try
		{
			var pendingVideoYuvViewSizeLocation = GL.getUniformLocation(compiledProgram, "u_viewSize");
			var pendingVideoYuvMaskModeLocation = GL.getUniformLocation(compiledProgram, "u_maskMode");
			var pendingVideoYuvSamplerYLocation = GL.getUniformLocation(compiledProgram, "u_textureY");
			var pendingVideoYuvSamplerUvLocation = GL.getUniformLocation(compiledProgram, "u_textureUV");
			var pendingVideoYuvLocalRectLocation = GL.getUniformLocation(compiledProgram, "u_localRect");
			var pendingVideoYuvUvRectLocation = GL.getUniformLocation(compiledProgram, "u_uvRect");
			var pendingVideoYuvColorLocation = GL.getUniformLocation(compiledProgram, "u_color");
			var pendingRedLocation = GL.getUniformLocation(compiledProgram, "u_yuvRed");
			var pendingGreenLocation = GL.getUniformLocation(compiledProgram, "u_yuvGreen");
			var pendingBlueLocation = GL.getUniformLocation(compiledProgram, "u_yuvBlue");
			var pendingVideoYuvModelXLocation = GL.getUniformLocation(compiledProgram, "u_modelX");
			var pendingVideoYuvModelYLocation = GL.getUniformLocation(compiledProgram, "u_modelY");
			var pendingVideoYuvPositionLocation = GL.getAttribLocation(compiledProgram, "a_positionUnit");
			var pendingVideoYuvTexCoordLocation = GL.getAttribLocation(compiledProgram, "a_texCoordUnit");
			videoYuvViewSizeLocation = pendingVideoYuvViewSizeLocation;
			videoYuvMaskModeLocation = pendingVideoYuvMaskModeLocation;
			videoYuvSamplerYLocation = pendingVideoYuvSamplerYLocation;
			videoYuvSamplerUvLocation = pendingVideoYuvSamplerUvLocation;
			videoYuvLocalRectLocation = pendingVideoYuvLocalRectLocation;
			videoYuvUvRectLocation = pendingVideoYuvUvRectLocation;
			videoYuvColorLocation = pendingVideoYuvColorLocation;
			videoYuvRedLocation = pendingRedLocation;
			videoYuvGreenLocation = pendingGreenLocation;
			videoYuvBlueLocation = pendingBlueLocation;
			videoYuvModelXLocation = pendingVideoYuvModelXLocation;
			videoYuvModelYLocation = pendingVideoYuvModelYLocation;
			videoYuvPositionLocation = pendingVideoYuvPositionLocation;
			videoYuvTexCoordLocation = pendingVideoYuvTexCoordLocation;
			videoYuvProgram = compiledProgram;
		}
		catch (error:Dynamic)
		{
			resources.deleteProgram(compiledProgram);
			throw error;
		}
	}

	private function applyBlendMode(mode:BlendMode):Void
	{
		#if (js && html5)
		// The page shows through where these cut: what is added there has to bring its alpha from here on
		if ((mode == ERASE || mode == MASK) && currentRenderTargetHandle == null) frameIsOpaqueWindow = false;
		#end
		if (currentBlendMode == mode) return;

		switch (mode)
		{
			case NONE:
				disableBlend();
			case ADD:
				applyUnifiedBlend(GL.ONE, GL.ONE);
			case MULTIPLY:
				applyUnifiedBlend(GL.DST_COLOR, GL.ONE_MINUS_SRC_ALPHA);
			case SCREEN:
				applyUnifiedBlend(GL.ONE, GL.ONE_MINUS_SRC_COLOR);
			case ERASE:
				applyUnifiedBlend(GL.ZERO, GL.ONE_MINUS_SRC_ALPHA);
			case MASK:
				applyUnifiedBlend(GL.ZERO, GL.SRC_ALPHA);
			case BELOW:
				applyUnifiedBlend(GL.ONE_MINUS_DST_ALPHA, GL.DST_ALPHA);
			case SUBTRACT:
				applySeparateBlend(GL.ONE, GL.ONE, GL.ONE, GL.ONE_MINUS_SRC_ALPHA, GL.FUNC_REVERSE_SUBTRACT, GL.FUNC_ADD);
			case LIGHTEN:
				if (blendMinMaxSupported) applySeparateBlend(GL.ONE, GL.ONE, GL.ONE, GL.ONE_MINUS_SRC_ALPHA, blendMaxEquation, GL.FUNC_ADD);
				else applyUnifiedBlend(GL.ONE, GL.ONE_MINUS_SRC_ALPHA);
			case DARKEN:
				if (blendMinMaxSupported) applySeparateBlend(GL.ONE, GL.ONE, GL.ONE, GL.ONE_MINUS_SRC_ALPHA, blendMinEquation, GL.FUNC_ADD);
				else applyUnifiedBlend(GL.ONE, GL.ONE_MINUS_SRC_ALPHA);
			case OVERLAY, HARDLIGHT, DIFFERENCE, INVERT, EXCLUSION, SOFTLIGHT, COLOR_DODGE, COLOR_BURN:
				applyUnifiedBlend(GL.ONE, GL.ONE_MINUS_SRC_ALPHA);
			case NORMAL:
				applyUnifiedBlend(GL.ONE, GL.ONE_MINUS_SRC_ALPHA);
			default:
				applyUnifiedBlend(GL.ONE, GL.ONE_MINUS_SRC_ALPHA);
		}

		currentBlendMode = mode;
	}

	private inline function disableBlend():Void
	{
		GL.disable(GL.BLEND);
	}

	private inline function applyUnifiedBlend(sourceFactor:Int, destinationFactor:Int, equationRGB:Int = GL.FUNC_ADD, equationAlpha:Int = GL.FUNC_ADD):Void
	{
		GL.enable(GL.BLEND);
		GL.blendEquationSeparate(equationRGB, equationAlpha);
		GL.blendFunc(sourceFactor, destinationFactor);
	}

	private inline function applySeparateBlend(sourceRGB:Int, destinationRGB:Int, sourceAlpha:Int, destinationAlpha:Int, equationRGB:Int = GL.FUNC_ADD,
			equationAlpha:Int = GL.FUNC_ADD):Void
	{
		GL.enable(GL.BLEND);
		GL.blendEquationSeparate(equationRGB, equationAlpha);
		GL.blendFuncSeparate(sourceRGB, destinationRGB, sourceAlpha, destinationAlpha);
	}

	private inline function applyViewport(x:Int, y:Int, width:Int, height:Int):Void
	{
		var resolvedWidth = width >= 0 ? width : 0;
		var resolvedHeight = height >= 0 ? height : 0;
		if (currentViewportX == x && currentViewportY == y && currentViewportWidth == resolvedWidth && currentViewportHeight == resolvedHeight) return;

		currentViewportX = x;
		currentViewportY = y;
		currentViewportWidth = resolvedWidth;
		currentViewportHeight = resolvedHeight;
		GL.viewport(x, y, resolvedWidth, resolvedHeight);
		if (currentProgramBinding == program && isUniformLocationValid(viewSizeLocation))
		{
			GL.uniform2f(viewSizeLocation, resolvedWidth, resolvedHeight);
		}
	}

	private inline function applyFramebuffer(framebuffer:GLFramebuffer, target:Int = GL.FRAMEBUFFER):Void
	{
		if (currentFramebuffer == framebuffer) return;

		currentFramebuffer = framebuffer;
		GL.bindFramebuffer(target, framebuffer);
		if (profilingEnabled) frameMetrics.framebufferSwitchCount++;
	}

	private inline function hasSeparateReadFramebuffer():Bool
	{
		return switch (detectedGLProfile) {
			case GLProfile.WEBGL2, GLProfile.OPENGLES3, GLProfile.OPENGL3: true;
			default: false;
		};
	}

	/** Copy/resolve calls bind directly, so restore even when the draw cache looks unchanged. */
	private function restoreFramebufferBindings(framebuffer:GLFramebuffer, readFramebuffer:GLFramebuffer):Void
	{
		GL.bindFramebuffer(GL.FRAMEBUFFER, framebuffer);
		if (hasSeparateReadFramebuffer()) GL.bindFramebuffer(GL.READ_FRAMEBUFFER, readFramebuffer);
		if (profilingEnabled && currentFramebuffer != framebuffer) frameMetrics.framebufferSwitchCount++;
		currentFramebuffer = framebuffer;
	}

	private inline function bindTexture0(texture:GLTexture, isRenderTarget:Bool = false, target:Int = GL.TEXTURE_2D):Void
	{
		bindTextureAt(0, texture, isRenderTarget, target);
		currentTexture0 = texture;
	}

	private inline function bindTextureAt(unit:Int, texture:GLTexture, isRenderTarget:Bool = false, target:Int = GL.TEXTURE_2D):Void
	{
		activateTextureUnit(unit);
		ensureTextureUnitState(unit);
		if (currentBoundTextures[unit] == texture && currentBoundTextureTargets[unit] == target) return;

		GL.bindTexture(target, texture);
		currentBoundTextures[unit] = texture;
		currentBoundTextureTargets[unit] = target;
		if (unit == 0) currentTexture0 = texture;
		if (profilingEnabled)
		{
			frameMetrics.textureBindCount++;
			if (isRenderTarget) frameMetrics.renderTargetTextureBindCount++;
		}
	}

	private inline function bindIndexBuffer(buffer:GLBuffer):Void
	{
		ensureDefaultVertexArrayBinding();
		if (activeIndexBuffer == buffer) return;
		GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER, buffer);
		activeIndexBuffer = buffer;
	}

	private inline function bindArrayBuffer(buffer:GLBuffer):Void
	{
		ensureDefaultVertexArrayBinding();
		if (currentArrayBufferBinding == buffer) return;
		GL.bindBuffer(GL.ARRAY_BUFFER, buffer);
		currentArrayBufferBinding = buffer;
	}

	private inline function bindVertexBuffer(buffer:GLBuffer):Void
	{
		if (activeVertexBuffer == buffer && currentArrayBufferBinding == buffer) return;
		try
		{
			bindArrayBuffer(buffer);
			configureAttributes();
			activeVertexBuffer = buffer;
		}
		catch (error:Dynamic)
		{
			recoverVertexAttributeSetup();
			throw error;
		}
	}

	private inline function bindVertexArray(vertexArray:GLVertexArrayObject):Void
	{
		#if !(js && html5)
		if (currentVertexArrayBinding == vertexArray) return;
		// Extra attributes belong to the current layout, not the destination VAO.
		disableActiveCustomVertexAttributes();
		GL.bindVertexArray(vertexArray);
		currentVertexArrayBinding = vertexArray;
		currentArrayBufferBinding = null;
		activeVertexBuffer = null;
		activeSelectorBuffer = null;
		activeSecondarySelectorBuffer = null;
		activeParticleInstanceBuffer = null;
		activeIndexBuffer = null;
		#end
	}

	private inline function ensureDefaultVertexArrayBinding():Void
	{
		#if !(js && html5)
		if (currentVertexArrayBinding == null) return;
		GL.bindVertexArray(null);
		currentVertexArrayBinding = null;
		currentArrayBufferBinding = null;
		activeVertexBuffer = null;
		activeSelectorBuffer = null;
		activeSecondarySelectorBuffer = null;
		activeParticleInstanceBuffer = null;
		activeIndexBuffer = null;
		#end
	}

	private inline function bindSelectorBuffer(buffer:GLBuffer):Void
	{
		if (activeSelectorBuffer == buffer && currentArrayBufferBinding == buffer) return;
		bindArrayBuffer(buffer);
		activeSelectorBuffer = buffer;
	}

	private inline function bindSecondarySelectorBuffer(buffer:GLBuffer):Void
	{
		if (activeSecondarySelectorBuffer == buffer && currentArrayBufferBinding == buffer) return;
		bindArrayBuffer(buffer);
		activeSecondarySelectorBuffer = buffer;
	}

	private inline function bindSimpleQuadVertexBuffer():Void
	{
		bindUnitQuadVertexBuffer(simpleQuadPositionLocation, simpleQuadTexCoordLocation);
		GL.uniform1i(simpleQuadSamplerLocation, 0);
	}

	private inline function bindUnitQuadVertexBuffer(positionLocation:Int, texCoordLocation:Int):Void
	{
		try
		{
			disableActiveCustomVertexAttributes();
			bindArrayBuffer(simpleQuadVertexBuffer);
			GL.enableVertexAttribArray(positionLocation);
			GL.enableVertexAttribArray(texCoordLocation);
			GL.vertexAttribPointer(positionLocation, 2, GL.FLOAT, false, Float32Array.BYTES_PER_ELEMENT * 4, 0);
			GL.vertexAttribPointer(texCoordLocation, 2, GL.FLOAT, false, Float32Array.BYTES_PER_ELEMENT * 4, Float32Array.BYTES_PER_ELEMENT * 2);
			activeVertexBuffer = simpleQuadVertexBuffer;
		}
		catch (error:Dynamic)
		{
			recoverVertexAttributeSetup();
			throw error;
		}
	}

	private inline function bindParticleInstanceBuffer(buffer:GLBuffer):Void
	{
		if (activeParticleInstanceBuffer == buffer && currentArrayBufferBinding == buffer) return;
		bindArrayBuffer(buffer);
		activeParticleInstanceBuffer = buffer;
	}

	private function applyFilterUniforms(filterProgram:FilterProgramHandle, uniforms:Array<FilterUniform>):Void
	{
		for (uniform in uniforms)
		{
			var location = getCachedFilterLocation(filterProgram, uniform.name);
			if (!isUniformLocationValid(location)) continue;

			switch (uniform.type)
			{
				case FLOAT1:
					if (uniform.values.length >= 1) GL.uniform1f(location, uniform.values[0]);
				case FLOAT2:
					if (uniform.values.length >= 2) GL.uniform2f(location, uniform.values[0], uniform.values[1]);
				case FLOAT4:
					if (uniform.values.length >= 4) GL.uniform4f(location, uniform.values[0], uniform.values[1], uniform.values[2], uniform.values[3]);
				case MATRIX4:
					if (uniform.values.length >= 16)
					{
						var webgl:WebGLRenderContext = GL;
						for (i in 0...16) filterMatrixScratch[i] = uniform.values[i];
						webgl.uniformMatrix4fv(location, false, filterMatrixScratch);
					}
			}
		}
	}

	private function applyShaderMaterialUniforms(programHandle:ShaderMaterialProgramHandle, uniforms:Array<ShaderUniform>):Void
	{
		if (uniforms == null || uniforms.length == 0) return;

		for (uniform in uniforms)
		{
			if (uniform == null) continue;

			var location = getCachedShaderMaterialLocation(programHandle, uniform.name);
			if (!isUniformLocationValid(location)) continue;

			switch (uniform.type)
			{
				case FLOAT1:
					if (uniform.values.length >= 1) GL.uniform1f(location, uniform.values[0]);
				case FLOAT2:
					if (uniform.values.length >= 2) GL.uniform2f(location, uniform.values[0], uniform.values[1]);
				case FLOAT4:
					if (uniform.values.length >= 4) GL.uniform4f(location, uniform.values[0], uniform.values[1], uniform.values[2], uniform.values[3]);
				case MATRIX4:
					if (uniform.values.length >= 16)
					{
						var webgl:WebGLRenderContext = GL;
						for (index in 0...16) filterMatrixScratch[index] = uniform.values[index];
						webgl.uniformMatrix4fv(location, false, filterMatrixScratch);
					}
			}
		}
	}

	private function applyDistanceFieldUniforms(programHandle:DistanceFieldProgramHandle, material:SDFMaterial, materialScale:Float, referenceTexture:Texture):Void
	{
		if (material == null) return;

		var safeScale = materialScale > 0.0001 ? materialScale : 0.0001;
		var shadowOffsetU = 0.0;
		var shadowOffsetV = 0.0;
		if (programHandle.sourceSampling) {
			shadowOffsetU = material.shadowOffsetX;
			shadowOffsetV = material.shadowOffsetY;
		}
		else if (referenceTexture != null && referenceTexture.nativeWidth > 0 && referenceTexture.nativeHeight > 0)
		{
			shadowOffsetU = material.shadowOffsetX * referenceTexture.scale / referenceTexture.nativeWidth;
			shadowOffsetV = material.shadowOffsetY * referenceTexture.scale / referenceTexture.nativeHeight;
		}

		if (isUniformLocationValid(programHandle.dfThresholdLocation))
		{
			GL.uniform1f(programHandle.dfThresholdLocation, material.threshold);
		}
		if (isUniformLocationValid(programHandle.dfSoftnessLocation))
		{
			GL.uniform1f(programHandle.dfSoftnessLocation, material.softness);
		}
		if (isUniformLocationValid(programHandle.dfScaleLocation))
		{
			GL.uniform1f(programHandle.dfScaleLocation, safeScale);
		}
		if (isUniformLocationValid(programHandle.dfAlphaLocation))
		{
			GL.uniform1f(programHandle.dfAlphaLocation, material.alpha);
		}
		if (isUniformLocationValid(programHandle.dfOuterThresholdLocation))
		{
			GL.uniform1f(programHandle.dfOuterThresholdLocation, material.outerThreshold);
		}
		if (isUniformLocationValid(programHandle.dfOuterAlphaStartLocation))
		{
			GL.uniform1f(programHandle.dfOuterAlphaStartLocation, material.outerAlphaStart);
		}
		if (isUniformLocationValid(programHandle.dfOuterAlphaEndLocation))
		{
			GL.uniform1f(programHandle.dfOuterAlphaEndLocation, material.outerAlphaEnd);
		}
		if (isUniformLocationValid(programHandle.dfOuterColorLocation))
		{
			GL.uniform3f(programHandle.dfOuterColorLocation, Color.getRed(material.outerColor) / 255.0, Color.getGreen(material.outerColor) / 255.0,
				Color.getBlue(material.outerColor) / 255.0);
		}
		if (isUniformLocationValid(programHandle.dfShadowOffsetLocation))
		{
			GL.uniform2f(programHandle.dfShadowOffsetLocation, shadowOffsetU, shadowOffsetV);
		}
	}

	private function applyFilterTextureInputs(filterProgram:FilterProgramHandle, inputs:Array<FilterTextureInput>):Void
	{
		if (inputs == null || inputs.length == 0)
		{
			activateTextureUnit(0);
			return;
		}

		var textureUnit = 1;
		for (input in inputs)
		{
			if (input == null || input.texture == null) continue;

			var location = getCachedFilterLocation(filterProgram, input.name);
			if (!isUniformLocationValid(location))
			{
				textureUnit++;
				continue;
			}

			var textureHandle = uploadTexture(input.texture.data);
			bindTextureAt(textureUnit, cast textureHandle.native, textureHandle.isRenderTarget, textureHandle.glTarget);
			applySamplerState(textureHandle, input.texture, null);
			GL.uniform1i(location, textureUnit);

			if (input.pmaUniformName != null)
			{
				var pmaLocation = getCachedFilterLocation(filterProgram, input.pmaUniformName);
				if (isUniformLocationValid(pmaLocation))
				{
					GL.uniform1f(pmaLocation, input.texture.data.premultipliedAlpha ? 1.0 : 0.0);
				}
			}

			textureUnit++;
		}

		activateTextureUnit(0);
	}

	private function applyShaderMaterialTextureInputs(programHandle:ShaderMaterialProgramHandle, inputs:Array<ShaderTextureInput>, startTextureUnit:Int):Void
	{
		if (inputs == null || inputs.length == 0)
		{
			activateTextureUnit(0);
			return;
		}

		var textureUnit = startTextureUnit;
		for (input in inputs)
		{
			if (input == null || input.texture == null) continue;
			if (textureUnit >= maxBatchTextureSlots)
			{
				throw new RenderError("ShaderMaterial exceeds the available texture slot budget.");
			}

			var location = getCachedShaderMaterialLocation(programHandle, input.name);
			if (!isUniformLocationValid(location))
			{
				textureUnit++;
				continue;
			}

			var textureHandle = uploadTexture(input.texture.data);
			bindTextureAt(textureUnit, cast textureHandle.native, textureHandle.isRenderTarget, textureHandle.glTarget);
			applySamplerState(textureHandle, input.texture, null);
			GL.uniform1i(location, textureUnit);

			if (input.pmaUniformName != null)
			{
				var pmaLocation = getCachedShaderMaterialLocation(programHandle, input.pmaUniformName);
				if (isUniformLocationValid(pmaLocation))
				{
					GL.uniform1f(pmaLocation, input.texture.data.premultipliedAlpha ? 1.0 : 0.0);
				}
			}

			textureUnit++;
		}

		activateTextureUnit(0);
	}

	private function buildProgram(vertexSource:String, fragmentSource:String):GLProgram
	{
		var vertexShader = compileShader(GL.VERTEX_SHADER, vertexSource);
		var fragmentShader:GLShader=null,result:GLProgram=null;
		try {
			fragmentShader=compileShader(GL.FRAGMENT_SHADER,fragmentSource);result=resources.createProgram();
			if(result==null)throw new RenderError("Could not allocate Graphaxe GL program.");
			GL.attachShader(result,vertexShader);GL.attachShader(result,fragmentShader);GL.linkProgram(result);
			if(GL.getProgramParameter(result,GL.LINK_STATUS)==0)
				throw new RenderError("Failed to link Graphaxe GL program: "+GL.getProgramInfoLog(result));
			GL.detachShader(result,vertexShader);GL.detachShader(result,fragmentShader);
		} catch(error:Dynamic) {
			if(result!=null)resources.deleteProgram(result);
			resources.deleteShader(vertexShader);if(fragmentShader!=null)resources.deleteShader(fragmentShader);throw error;
		}
		resources.deleteShader(vertexShader);resources.deleteShader(fragmentShader);
		shaderProgramCompilations++;
		return result;
	}

	private function clearFramebuffer(clearColor:Int, clearAlpha:Float, includeDepthStencil:Bool, premultiplyColor:Bool = false):Void
	{
		var red = ((clearColor >> 16) & 0xFF) / 255.0;
		var green = ((clearColor >> 8) & 0xFF) / 255.0;
		var blue = (clearColor & 0xFF) / 255.0;
		if (premultiplyColor)
		{
			red *= clearAlpha;
			green *= clearAlpha;
			blue *= clearAlpha;
		}
		GL.clearColor(red, green, blue, clearAlpha);
		var clearMask = GL.COLOR_BUFFER_BIT;
		if (includeDepthStencil)
		{
			clearMask |= GL.DEPTH_BUFFER_BIT | GL.STENCIL_BUFFER_BIT;
		}
		GL.clear(clearMask);
	}

	private function clearStencilBuffer():Void
	{
		var previousScissorEnabled = currentScissorEnabled;
		var previousScissorX = currentScissorX;
		var previousScissorY = currentScissorY;
		var previousScissorWidth = currentScissorWidth;
		var previousScissorHeight = currentScissorHeight;

		setScissorState(false, 0, 0, 0, 0);
		GL.stencilMask(0xFF);
		GL.clear(GL.STENCIL_BUFFER_BIT);
		setScissorState(previousScissorEnabled, previousScissorX, previousScissorY, previousScissorWidth, previousScissorHeight);
	}

	private function clearStencilBufferActiveScissor():Void
	{
		GL.stencilMask(0xFF);
		GL.clear(GL.STENCIL_BUFFER_BIT);
	}

	private function ownsProgram(value:GLProgram):Bool
	{
		if (value == program || value == simpleQuadProgram || value == videoYuvProgram) return true;
		for (handle in [directMeshProgram,arrayProgram,particleProgram,particleArrayProgram])
			if (handle != null && handle.program == value) return true;
		for (cache in [multiSamplerPrograms,multiArraySamplerPrograms])
			for (handle in cache) if (handle.program == value) return true;
		for (handle in particleMultiSamplerPrograms) if (handle.program == value) return true;
		for (handle in distanceFieldPrograms) if (handle.program == value) return true;
		for (handle in shaderMaterialPrograms) if (handle.program == value) return true;
		for (handle in filterPrograms) if (handle.program == value) return true;
		return false;
	}

	private function detachOwnedProgram():Void
	{
		// Deleting a current program defers its destruction until unbinding.
		// Never leave that stale object for another renderer's state snapshot.
		var bound:GLProgram = GLBindings.program();
		if (bound != null && ownsProgram(bound))
		{
			GL.useProgram(null);
			if (currentProgramBinding == bound) currentProgramBinding = null;
		}
	}

	/** Cold teardown only: raw writers may have invalidated our binding cache. */
	private function detachOwnedTextures():Void
	{
		var owned:Array<GLTexture> = [];
		for (handle in textureHandles) if (handle.native != null) owned.push(cast handle.native);
		for (handle in textureArrayHandles) if (handle.native != null) owned.push(cast handle.native);
		for (handle in renderTargetHandles) if (handle.textureHandle != null && handle.textureHandle.native != null) owned.push(cast handle.textureHandle.native);
		for (handle in retiredRenderTargetHandles) if (handle.textureHandle != null && handle.textureHandle.native != null) owned.push(cast handle.textureHandle.native);
		if (owned.length == 0) return;
		var active:Int = Std.int(GL.getParameter(GL.ACTIVE_TEXTURE));
		var units:Int = Std.int(GL.getParameter(GL.MAX_COMBINED_TEXTURE_IMAGE_UNITS));
		for (unit in 0...units)
		{
			GL.activeTexture(GL.TEXTURE0 + unit);
			if (owned.indexOf(GLBindings.texture(GL.TEXTURE_BINDING_2D)) >= 0) GL.bindTexture(GL.TEXTURE_2D, null);
			if (detectedGLProfile.supportsTextureArrays() && owned.indexOf(GLBindings.texture(GL.TEXTURE_BINDING_2D_ARRAY)) >= 0)
				GL.bindTexture(GL.TEXTURE_2D_ARRAY, null);
		}
		GL.activeTexture(active);
	}

	private function clearFilterPrograms():Void
	{
		for (filterProgram in filterPrograms)
		{
			if (!abandoningContext && filterProgram.program != null) resources.deleteProgram(filterProgram.program);
		}

		filterPrograms = new StringMap();
	}

	private function clearShaderMaterialPrograms():Void
	{
		for (programHandle in shaderMaterialPrograms)
		{
			if (!abandoningContext && programHandle.program != null) resources.deleteProgram(programHandle.program);
		}

		shaderMaterialPrograms = new StringMap();
	}

	private function clearDistanceFieldPrograms():Void
	{
		for (programHandle in distanceFieldPrograms)
		{
			if (!abandoningContext && programHandle.program != null) resources.deleteProgram(programHandle.program);
		}

		distanceFieldPrograms = new StringMap();
	}

	private function clearRenderTargetHandles():Void
	{
		for (target in renderTargetHandles.keys())
		{
			var handle = renderTargetHandles.get(target);
			if (target.texture != null && target.texture.data != null)
			{
				target.texture.data.__unregisterContext(this, handle.textureHandle);
			}
			if (target.__nativeHandle == handle) target.__nativeHandle = null;
			deleteRenderTargetHandle(handle);
		}

		renderTargetHandles = new ObjectMap();
		// Teardown abandons every scope, so even scope-owned retirements can go now.
		for (handle in retiredRenderTargetHandles) deleteRenderTargetHandle(handle);
		retiredRenderTargetHandles.resize(0);
	}

	private function clearTextureArrayHandles():Void
	{
		arrayReloadBuffer=null;
		for (family in textureArrayHandles.keys())
		{
			releaseTextureArrayHandle(family);
		}

		textureArrayHandles = new ObjectMap();
	}

	private function clearTextureHandles():Void
	{
		for (data in textureHandles.keys())
		{
			var handle = textureHandles.get(data);
			if (!abandoningContext && handle != null && handle.native != null)
			{
				resources.deleteTexture(cast handle.native);
			}
			data.__unregisterContext(this, handle);
			textureMemory.remove(handle);
		}

		textureHandles = new ObjectMap();
	}

	/** Cold retirement only: attribute pointers retain buffer references on the shared default VAO. */
	private function detachVertexBufferAttributes(buffers:Array<GLBuffer>):Void
	{
		var hasBuffer = false;
		for (buffer in buffers) if (buffer != null) {hasBuffer = true;break;}
		if (!hasBuffer) return;
		#if !(js && html5)
		var ownedIds = [for (buffer in buffers) if (buffer != null) @:privateAccess buffer.id];
		#end

		var restore:Void->Void = null;
		#if (js && html5)
		var webgl:Dynamic = GL.context;
		if (detectedGLProfile == GLProfile.WEBGL2) {
			var previous = webgl.getParameter(GL.VERTEX_ARRAY_BINDING);
			if (previous != null) {webgl.bindVertexArray(null);restore = function() webgl.bindVertexArray(previous);}
		} else if (detectedGLProfile == GLProfile.WEBGL1) {
			var extension:Dynamic = webgl.getExtension("OES_vertex_array_object");
			if (extension != null) {
				var previous = webgl.getParameter(extension.VERTEX_ARRAY_BINDING_OES);
				if (previous != null) {extension.bindVertexArrayOES(null);restore = function() extension.bindVertexArrayOES(previous);}
			}
		}
		#else
		var hasVertexArrays = detectedGLProfile.supportsCoreTextureArrays()
			|| (detectedGLProfile == GLProfile.OPENGL_LEGACY_EXT
				&& (hasSupportedExtension("GL_ARB_vertex_array_object") || hasSupportedExtension("ARB_vertex_array_object")
					|| hasSupportedExtension("GL_APPLE_vertex_array_object") || hasSupportedExtension("APPLE_vertex_array_object")));
		if (hasVertexArrays) {
			var previous = GLBindings.vertexArray();
			if (previous != null) {
				GL.bindVertexArray(null);restore = function() GL.bindVertexArray(previous);
			}
		}
		#end
		try {
			var count = Std.int(GL.getParameter(GL.MAX_VERTEX_ATTRIBS));
			for (location in 0...count) {
				#if (js && html5)
				var buffer:GLBuffer = cast GL.getVertexAttrib(location, GL.VERTEX_ATTRIB_ARRAY_BUFFER_BINDING);
				if (buffer == null || buffers.indexOf(buffer) < 0) continue;
				#else
				var bufferId = GL.getVertexAttribi(location, GL.VERTEX_ATTRIB_ARRAY_BUFFER_BINDING);
				if (bufferId == 0 || ownedIds.indexOf(bufferId) < 0) continue;
				#end
				GL.disableVertexAttribArray(location);
				if (particlesInstancingSupported) glVertexAttribDivisorCompat(location, 0);
				activeVertexBuffer = null;
			}
		} catch (error:Dynamic) {
			if (restore != null) try restore() catch (_:Dynamic) {}
			throw error;
		}
		if (restore != null) restore();
	}

	private function ownedVertexBuffers():Array<GLBuffer>
	{
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		return resources.buffers();
		#else
		var buffers = [vertexBuffer, selectorBuffer, samplingBuffer, secondarySelectorBuffer, particleInstanceBuffer, simpleQuadVertexBuffer];
		for (stream in geometryStreams) stream.eachBuffer(buffer -> buffers.push(buffer));
		for (batch in retainedBatches) buffers.push(batch.vertexBuffer);
		return buffers;
		#end
	}

	private function clearRetainedBatches():Void
	{
		if (!abandoningContext && retainedBatches.length > 0) detachVertexBufferAttributes([for (batch in retainedBatches) batch.vertexBuffer]);
		for (batch in retainedBatches)
		{
			#if !(js && html5)
			if (!abandoningContext && batch.vertexArray != null && currentVertexArrayBinding == batch.vertexArray) bindVertexArray(null);
			if (!abandoningContext && batch.vertexArray != null) resources.deleteVertexArray(batch.vertexArray);
			#end
			if (currentArrayBufferBinding == batch.vertexBuffer) currentArrayBufferBinding = null;
			if (activeVertexBuffer == batch.vertexBuffer) activeVertexBuffer = null;
			if (activeIndexBuffer == batch.indexBuffer) activeIndexBuffer = null;
			if (!abandoningContext && batch.vertexBuffer != null) resources.deleteBuffer(batch.vertexBuffer);
			if (!abandoningContext && batch.indexBuffer != null) resources.deleteBuffer(batch.indexBuffer);
		}

		retainedBatches.resize(0);
		retainedSceneRevision = -1;
	}

	private function invalidateRetainedTextureHandle(handle:TextureHandle):Void
	{
		if (handle == null) return;
		for (batch in retainedBatches)
		{
			if (batch.textureHandle == handle)
			{
				if (captureRetainedFrame) captureRetainedSupported = false;
				clearRetainedBatches();
				return;
			}
		}
	}

	private function bindCanonicalQuadIndexBuffer(requiredQuads:Int):Void
	{
		ensureCanonicalQuadIndexCapacity(requiredQuads);
		bindIndexBuffer(canonicalQuadIndexBuffer);
	}

	private function compileShader(type:Int, source:String):GLShader
	{
		var shader = resources.createShader(type);
		if(shader==null)throw new RenderError("Could not allocate Graphaxe GL shader.");
		try {
			GL.shaderSource(shader,source);GL.compileShader(shader);
			if(GL.getShaderParameter(shader,GL.COMPILE_STATUS)==0)
				throw new RenderError("Failed to compile Graphaxe shader: "+GL.getShaderInfoLog(shader));
		} catch(error:Dynamic){resources.deleteShader(shader);throw error;}
		return shader;
	}

	private function configureAttributes():Void
	{
		configureAttributesFor(positionLocation, texCoordLocation, colorLocation);
	}

	private function configureAttributesWithSelector(programHandle:MeshProgramHandle):Void
	{
		try
		{
			bindVertexBuffer(uploadedVertexBuffer != null ? uploadedVertexBuffer : vertexBuffer);
			configureAttributesFor(programHandle.positionLocation, programHandle.texCoordLocation, programHandle.colorLocation);
			configureSelectorAttributes(programHandle);
		}
		catch (error:Dynamic)
		{
			recoverVertexAttributeSetup();
			throw error;
		}
	}

	private function configureSelectorAttributes(programHandle:MeshProgramHandle):Void
	{
		if (programHandle.selectorLocation >= 0)
		{
			var buffer = uploadedSelectorBuffer != null ? uploadedSelectorBuffer : selectorBuffer;
			bindArrayBuffer(buffer);
			configureCustomVertexAttribute(programHandle.selectorLocation, 1, Float32Array.BYTES_PER_ELEMENT, 0);
			activeSelectorBuffer = buffer;
		}
		if (programHandle.secondarySelectorLocation >= 0)
		{
			var buffer = uploadedSecondarySelectorBuffer != null ? uploadedSecondarySelectorBuffer : secondarySelectorBuffer;
			bindArrayBuffer(buffer);
			configureCustomVertexAttribute(programHandle.secondarySelectorLocation, 1, Float32Array.BYTES_PER_ELEMENT, 0);
			activeSecondarySelectorBuffer = buffer;
		}
	}

	private function configureAttributesFor(position:Int, texCoord:Int, color:Int):Void
	{
		disableActiveCustomVertexAttributes();
		var stride = FLOATS_PER_VERTEX * Float32Array.BYTES_PER_ELEMENT;

		if (position >= 0)
		{
			GL.enableVertexAttribArray(position);
			GL.vertexAttribPointer(position, 2, GL.FLOAT, false, stride, 0);
		}
		if (texCoord >= 0)
		{
			GL.enableVertexAttribArray(texCoord);
			GL.vertexAttribPointer(texCoord, 2, GL.FLOAT, false, stride, 2 * Float32Array.BYTES_PER_ELEMENT);
		}
		if (color >= 0)
		{
			GL.enableVertexAttribArray(color);
			GL.vertexAttribPointer(color, 4, GL.FLOAT, false, stride, 4 * Float32Array.BYTES_PER_ELEMENT);
		}
	}

	private function submitParticleDraw(programHandle:ParticleProgramHandle, instanceCount:Int):Float
	{
		try
		{
			configureParticleAttributes(programHandle);
			var drawStartUs = profilingEnabled ? nowUs() : 0.0;
			glDrawArraysInstancedCompat(GL.TRIANGLE_FAN, 0, 4, instanceCount);
			return profilingEnabled ? nowUs() - drawStartUs : 0.0;
		}
		catch (error:Dynamic)
		{
			// An interrupted setup or draw must not leave per-instance divisors on
			// the shared vertex layout. Preserve the original failure if GL is lost.
			try resetParticleAttributes(programHandle) catch (_:Dynamic) {}
			recoverDrawSubmissionFailure();
			throw error;
		}
	}

	private function configureParticleAttributes(programHandle:ParticleProgramHandle):Void
	{
		bindUnitQuadVertexBuffer(programHandle.positionLocation, programHandle.texCoordLocation);
		glVertexAttribDivisorCompat(programHandle.positionLocation, 0);
		glVertexAttribDivisorCompat(programHandle.texCoordLocation, 0);

		bindParticleInstanceBuffer(particleInstanceBuffer);
		var stride = ParticleBatch.INSTANCE_FLOATS * Float32Array.BYTES_PER_ELEMENT;
		configureParticleInstanceAttribute(programHandle.instanceBasisLocation, 4, stride, 0);
		configureParticleInstanceAttribute(programHandle.instanceTranslateSelectorLocation, 4, stride, 4 * Float32Array.BYTES_PER_ELEMENT);
		configureParticleInstanceAttribute(programHandle.instanceLocalRectLocation, 4, stride, 8 * Float32Array.BYTES_PER_ELEMENT);
		configureParticleInstanceAttribute(programHandle.instanceUvRectLocation, 4, stride, 12 * Float32Array.BYTES_PER_ELEMENT);
		configureParticleInstanceAttribute(programHandle.instanceColorLocation, 4, stride, 16 * Float32Array.BYTES_PER_ELEMENT);
	}

	private inline function configureParticleInstanceAttribute(location:Int, size:Int, stride:Int, offset:Int):Void
	{
		if (location < 0) return;
		GL.enableVertexAttribArray(location);
		GL.vertexAttribPointer(location, size, GL.FLOAT, false, stride, offset);
		glVertexAttribDivisorCompat(location, 1);
	}

	private function resetParticleAttributes(programHandle:ParticleProgramHandle):Void
	{
		resetParticleAttribute(programHandle.instanceBasisLocation);
		resetParticleAttribute(programHandle.instanceTranslateSelectorLocation);
		resetParticleAttribute(programHandle.instanceLocalRectLocation);
		resetParticleAttribute(programHandle.instanceUvRectLocation);
		resetParticleAttribute(programHandle.instanceColorLocation);
	}

	private inline function resetParticleAttribute(location:Int):Void
	{
		if (location >= 0)
		{
			glVertexAttribDivisorCompat(location, 0);
			GL.disableVertexAttribArray(location);
		}
	}

	private function bindStandaloneMeshBatchGeometry(handle:StandaloneMeshBatchHandle, programHandle:DirectMeshProgramHandle):Void
	{
		try
		{
			bindArrayBuffer(handle.vertexBuffer);
			configureAttributesFor(programHandle.positionLocation, programHandle.texCoordLocation, programHandle.colorLocation);
			bindIndexBuffer(handle.indexBuffer);
			activeVertexBuffer = handle.vertexBuffer;
		}
		catch (error:Dynamic)
		{
			recoverVertexAttributeSetup();
			throw error;
		}
	}

	private function bindRetainedBatchGeometry(batch:RetainedBatch):Void
	{
		try
		{
			#if !(js && html5)
			if (batch.vertexArray != null) bindVertexArray(batch.vertexArray);
			else
			#end
			{
				bindVertexBuffer(batch.vertexBuffer);
				bindIndexBuffer(batch.indexBuffer);
			}
		}
		catch (error:Dynamic)
		{
			recoverVertexAttributeSetup();
			throw error;
		}
	}

	private function createRetainedBatchFromMesh(meshBatch:MeshBatch, transform:Matrix, alpha:Float, textureHandle:TextureHandle, texture:Texture, textured:Bool,
			samplerState:SamplerState):RetainedBatch
	{
		var retainedVertices = new Float32Array(meshBatch.numVertices * FLOATS_PER_VERTEX);
		meshBatch.material.copyVertexDataToRaw(meshBatch.vertexData, retainedVertices, 0, transform, alpha);
		return createRetainedBatch(
			retainedVertices,
			meshBatch.numVertices,
			meshBatch.indexData.rawData,
			meshBatch.numIndices,
			meshBatch.__getRenderBlendMode(),
			textureHandle,
			texture,
			texture != null && texture.data != null ? texture.data.premultipliedAlpha : true,
			meshBatch.getQuadCountEstimate(),
			textured,
			samplerState,
			false
		);
	}

	private function createRetainedBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode,
			textureHandle:TextureHandle, texture:Texture, texturePma:Bool, quadCount:Int, textured:Bool, samplerState:SamplerState,
			useCanonicalQuadIndices:Bool):RetainedBatch
	{
		var vertexFloatCount = vertexCount * FLOATS_PER_VERTEX;
		var retainedVertices = new Float32Array(vertexFloatCount);
		for (index in 0...vertexFloatCount)
		{
			retainedVertices[index] = vertices[index];
		}

		var retainedIndices = new UInt16Array(indexCount);
		if (useCanonicalQuadIndices)
		{
			var vertexOffset = 0;
			var indexOffset = 0;
			for (_ in 0...quadCount)
			{
				retainedIndices[indexOffset] = vertexOffset;
				retainedIndices[indexOffset + 1] = vertexOffset + 1;
				retainedIndices[indexOffset + 2] = vertexOffset + 2;
				retainedIndices[indexOffset + 3] = vertexOffset;
				retainedIndices[indexOffset + 4] = vertexOffset + 2;
				retainedIndices[indexOffset + 5] = vertexOffset + 3;
				vertexOffset += 4;
				indexOffset += 6;
			}
		}
		else
		{
			for (index in 0...indexCount)
			{
				retainedIndices[index] = indices[index];
			}
		}

		var retainedVertexBuffer:GLBuffer = null;
		var retainedIndexBuffer:GLBuffer = null;
		var retainedVertexArray:GLVertexArrayObject = null;
		try
		{
			retainedVertexBuffer = resources.createBuffer();
			if (retainedVertexBuffer == null) throw new RenderError("Failed to allocate retained vertex buffer.");
			bindArrayBuffer(retainedVertexBuffer);
			#if (js && html5)
			GL.bufferDataWEBGL(GL.ARRAY_BUFFER, retainedVertices, GL.STATIC_DRAW);
			#else
			GL.bufferData(GL.ARRAY_BUFFER, retainedVertices.byteLength, retainedVertices, GL.STATIC_DRAW);
			#end

			retainedIndexBuffer = resources.createBuffer();
			if (retainedIndexBuffer == null) throw new RenderError("Failed to allocate retained index buffer.");
			GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER, retainedIndexBuffer);
			#if (js && html5)
			GL.bufferDataWEBGL(GL.ELEMENT_ARRAY_BUFFER, retainedIndices, GL.STATIC_DRAW);
			#else
			GL.bufferData(GL.ELEMENT_ARRAY_BUFFER, retainedIndices.byteLength, retainedIndices, GL.STATIC_DRAW);
			#end

			activeVertexBuffer = null;
			activeIndexBuffer = null;
			#if !(js && html5)
			retainedVertexArray = resources.createVertexArray();
			// VAOs remain optional; a null result retains the existing buffer-binding path.
			bindVertexArray(retainedVertexArray);
			GL.bindBuffer(GL.ARRAY_BUFFER, retainedVertexBuffer);
			currentArrayBufferBinding = retainedVertexBuffer;
			configureAttributes();
			GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER, retainedIndexBuffer);
			activeIndexBuffer = retainedIndexBuffer;
			bindVertexArray(null);
			#end

			return new RetainedBatch(
				blendMode, retainedIndexBuffer, indexCount, quadCount,
				samplerState != null ? samplerState.clone() : new SamplerState(),
				textured, textured ? texture : null, textureHandle, texturePma,
				retainedVertexBuffer, retainedVertexArray
			);
		}
		catch (error:Dynamic)
		{
			// Reset only geometry bindings, not the parent's framebuffer/viewport/clip state.
			#if !(js && html5)
			GL.bindVertexArray(null);
			currentVertexArrayBinding = null;
			#end
			GL.bindBuffer(GL.ARRAY_BUFFER, null);
			GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER, null);
			currentArrayBufferBinding = null;
			activeVertexBuffer = activeSelectorBuffer = activeSecondarySelectorBuffer = activeParticleInstanceBuffer = activeIndexBuffer = null;
			if (retainedVertexArray != null) resources.deleteVertexArray(retainedVertexArray);
			if (retainedIndexBuffer != null) resources.deleteBuffer(retainedIndexBuffer);
			if (retainedVertexBuffer != null) resources.deleteBuffer(retainedVertexBuffer);
			throw error;
		}
	}

	private function ensureIndexCapacity(requiredIndexCount:Int):Void
	{
		if (requiredIndexCount <= currentIndexCapacity) return;

		var capacity = expandCapacity(currentIndexCapacity, requiredIndexCount);
		var capacityIndices = new UInt16Array(capacity);
		bindIndexBuffer(indexBuffer);
		#if (js && html5)
		GL.bufferDataWEBGL(GL.ELEMENT_ARRAY_BUFFER, capacityIndices, GL.STREAM_DRAW);
		#else
		GL.bufferData(GL.ELEMENT_ARRAY_BUFFER, capacityIndices.byteLength, capacityIndices, GL.STREAM_DRAW);
		#end
		currentIndexCapacity = capacity;
	}

	private function ensureStandaloneMeshBatchHandle(meshBatch:MeshBatch):StandaloneMeshBatchHandle
	{
		var handle = meshBatch._standaloneHandle;
		if (handle == null)
		{
			handle = new StandaloneMeshBatchHandle(contextToken, contextGeneration, resources);
			meshBatch._standaloneHandle = handle;
		}
		else if (!handle.matchesContext(contextToken, contextGeneration))
		{
			handle.resetForContext(contextToken, contextGeneration, resources);
		}

		try
		{
			var vertexFloatCount = meshBatch.numVertices * FLOATS_PER_VERTEX;
			if (handle.vertexBuffer == null)
			{
				handle.vertexBuffer = resources.createBuffer();
				if (handle.vertexBuffer == null) throw new RenderError('Could not allocate standalone vertex buffer.');
				handle.vertexRevision = -1;
			}
			if (handle.indexBuffer == null)
			{
				handle.indexBuffer = resources.createBuffer();
				if (handle.indexBuffer == null) throw new RenderError('Could not allocate standalone index buffer.');
				handle.indexRevision = -1;
			}

			if (vertexFloatCount > handle.vertexFloatCapacity)
			{
				handle.geometryStream.invalidate();
				var capacity = expandCapacity(handle.vertexFloatCapacity, vertexFloatCount);
				bindArrayBuffer(handle.vertexBuffer);
				#if (js && html5)
				var capacityVertices = new Float32Array(capacity);
				GL.bufferDataWEBGL(GL.ARRAY_BUFFER, capacityVertices, GL.STATIC_DRAW);
				#else
				GL.bufferData(GL.ARRAY_BUFFER, capacity * Float32Array.BYTES_PER_ELEMENT, cast null, GL.STATIC_DRAW);
				#end
				handle.vertexFloatCapacity = capacity;
				handle.vertexRevision = -1;
				activeVertexBuffer = null;
			}

			if (meshBatch.numIndices > handle.indexCapacity)
			{
				var capacity = expandCapacity(handle.indexCapacity, meshBatch.numIndices);
				bindIndexBuffer(handle.indexBuffer);
				#if (js && html5)
				var capacityIndices = new UInt16Array(capacity);
				GL.bufferDataWEBGL(GL.ELEMENT_ARRAY_BUFFER, capacityIndices, GL.STATIC_DRAW);
				#else
				GL.bufferData(GL.ELEMENT_ARRAY_BUFFER, capacity * UInt16Array.BYTES_PER_ELEMENT, cast null, GL.STATIC_DRAW);
				#end
				handle.indexCapacity = capacity;
				handle.indexRevision = -1;
				activeIndexBuffer = null;
			}

			if (handle.vertexRevision != meshBatch._vertexDataRevision)
			{
				var vertexUploadStartUs = profilingEnabled ? nowUs() : 0.0;
				var floats = handle.geometryStream.update(meshBatch.vertexData.rawData,vertexFloatCount);
				bindArrayBuffer(handle.vertexBuffer);
				sendChanges(handle.geometryStream, meshBatch.vertexData.rawData);
				if (profilingEnabled)
				{
					frameMetrics.vertexUploadUs += nowUs() - vertexUploadStartUs;
					frameMetrics.vertexUploadBytes += floats * Float32Array.BYTES_PER_ELEMENT;
				}
				handle.vertexRevision = meshBatch._vertexDataRevision;
			}

			if (handle.indexRevision != meshBatch._indexDataRevision)
			{
				var indexUploadStartUs = profilingEnabled ? nowUs() : 0.0;
				uploadStandaloneIndexData(handle.indexBuffer, meshBatch.indexData.rawData, meshBatch.numIndices);
				if (profilingEnabled)
				{
					frameMetrics.indexUploadUs += nowUs() - indexUploadStartUs;
					frameMetrics.indexUploadBytes += meshBatch.numIndices * UInt16Array.BYTES_PER_ELEMENT;
				}
				handle.indexRevision = meshBatch._indexDataRevision;
			}

			return handle;
		}
		catch (error:Dynamic)
		{
			// A partial upload cannot validate the CPU shadow or either revision.
			// Retire only this mesh's buffers; keep the parent's drawing scope intact.
			if (currentArrayBufferBinding == handle.vertexBuffer) currentArrayBufferBinding = null;
			if (activeVertexBuffer == handle.vertexBuffer) activeVertexBuffer = null;
			if (activeIndexBuffer == handle.indexBuffer) activeIndexBuffer = null;
			handle.dispose();
			throw error;
		}
	}

	private function ensureCanonicalQuadIndexCapacity(requiredQuads:Int):Void
	{
		if (requiredQuads <= canonicalQuadIndexCapacity && canonicalQuadIndexBuffer != null) return;

		var capacity = expandCapacity(canonicalQuadIndexCapacity, requiredQuads);
		if (canonicalQuadIndexBuffer == null)
		{
			canonicalQuadIndexBuffer = resources.createBuffer();
			if (canonicalQuadIndexBuffer == null) throw new RenderError('Could not allocate canonical index buffer.');
		}

		var indexCount = capacity * 6;
		var capacityIndices = new UInt16Array(indexCount);
		var vertexOffset = 0;
		var indexOffset = 0;
		for (_ in 0...capacity)
		{
			capacityIndices[indexOffset] = vertexOffset;
			capacityIndices[indexOffset + 1] = vertexOffset + 1;
			capacityIndices[indexOffset + 2] = vertexOffset + 2;
			capacityIndices[indexOffset + 3] = vertexOffset;
			capacityIndices[indexOffset + 4] = vertexOffset + 2;
			capacityIndices[indexOffset + 5] = vertexOffset + 3;
			vertexOffset += 4;
			indexOffset += 6;
		}

		bindIndexBuffer(canonicalQuadIndexBuffer);
		#if (js && html5)
		GL.bufferDataWEBGL(GL.ELEMENT_ARRAY_BUFFER, capacityIndices, GL.STATIC_DRAW);
		#else
		GL.bufferData(GL.ELEMENT_ARRAY_BUFFER, capacityIndices.byteLength, capacityIndices, GL.STATIC_DRAW);
		#end
		canonicalQuadIndexCapacity = capacity;
	}

	private function ensureParticleInstanceCapacity(requiredInstances:Int):Void
	{
		if (particleInstanceBuffer == null)
		{
			particleInstanceBuffer = resources.createBuffer();
			if (particleInstanceBuffer == null) throw new RenderError('Could not allocate particle instance buffer.');
			activeParticleInstanceBuffer = null;
			currentParticleInstanceCapacity = 0;
		}

		if (requiredInstances <= currentParticleInstanceCapacity) return;

		var capacity = expandCapacity(currentParticleInstanceCapacity, requiredInstances);
		var capacityData = new Float32Array(capacity * ParticleBatch.INSTANCE_FLOATS);
		bindParticleInstanceBuffer(particleInstanceBuffer);
		glBufferDataCompat(GL.ARRAY_BUFFER, capacityData, GL.STREAM_DRAW);
		currentParticleInstanceCapacity = capacity;
		dynamicParticleInstanceBufferOrphaned = true;
	}

	private function ensureRenderTarget(target:RenderTarget):RenderTargetHandle
	{
		if (target.texture != null && (target.texture.data == null || target.texture.data.disposed))
			throw new StateError("Cannot use a disposed render target.");
		// RenderTarget objects can be shared by display-tree caches across Graphaxe windows, but
		// GL framebuffer and texture object names are context-local. Always resolve through this
		// render context's handle map instead of trusting RenderTarget.__nativeHandle, which only
		// records the most recent context that touched the target.
		var handle:RenderTargetHandle = renderTargetHandles.get(target);
		if (handle != null)
		{
			if (target.texture != null && target.texture.data != null)
			{
				target.texture.data.__registerContext(this, handle.textureHandle);
			}
			return handle;
		}

		var resolvedSamples = resolveRequestedRenderTargetSamples(target.sampleCount);
		var previousFramebuffer = currentFramebuffer != null ? currentFramebuffer : GLBindings.framebuffer(GL.FRAMEBUFFER_BINDING);
		var previousRenderbuffer:GLRenderbuffer = GLBindings.renderbuffer();
		var separateReadFramebuffer = switch (detectedGLProfile) {
			case GLProfile.WEBGL2, GLProfile.OPENGLES3, GLProfile.OPENGL3: true;
			default: false;
		};
		var previousReadFramebuffer:GLFramebuffer = separateReadFramebuffer ? GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING) : null;
		var nativeTexture:GLTexture = null;
		var framebuffer:GLFramebuffer = null;
		var resolveFramebuffer:GLFramebuffer = null;
		var colorBuffer:GLRenderbuffer = null;
		var depthStencilBuffer:GLRenderbuffer = null;
		try
		{
			nativeTexture = resources.createTexture();
			if (nativeTexture == null) throw new RenderError("Failed to allocate render target texture.");
			bindTexture0(nativeTexture);
			GL.pixelStorei(GL.UNPACK_ALIGNMENT, 1);
			GL.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_MIN_FILTER, GL.LINEAR);
			GL.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_MAG_FILTER, GL.LINEAR);
			GL.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_WRAP_S, GL.CLAMP_TO_EDGE);
			GL.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_WRAP_T, GL.CLAMP_TO_EDGE);
			#if (js && html5)
			GL.texImage2DWEBGL(GL.TEXTURE_2D, 0, GL.RGBA, target.width, target.height, 0, GL.RGBA, GL.UNSIGNED_BYTE, null);
			#else
			GL.texImage2D(GL.TEXTURE_2D, 0, GL.RGBA, target.width, target.height, 0, GL.RGBA, GL.UNSIGNED_BYTE, cast null);
			#end

			framebuffer = resources.createFramebuffer();
			if (framebuffer == null) throw new RenderError("Failed to allocate render target framebuffer.");
			var status = GL.FRAMEBUFFER_COMPLETE;

			if (resolvedSamples > 1)
			{
				resolveFramebuffer = resources.createFramebuffer();
				if (resolveFramebuffer == null) throw new RenderError("Failed to allocate render target resolve framebuffer.");
				applyFramebuffer(resolveFramebuffer);
				attachFramebufferTexture(GL.FRAMEBUFFER, GL.COLOR_ATTACHMENT0, nativeTexture, GL.TEXTURE_2D, 0);
				status = GL.checkFramebufferStatus(GL.FRAMEBUFFER);
				if (status != GL.FRAMEBUFFER_COMPLETE)
				{
					throw new RenderError("Failed to create MSAA resolve framebuffer: status=" + status + " width=" + target.width + " height=" + target.height
						+ " samples=" + resolvedSamples + " depthStencil=" + target.useDepthStencil);
				}

				applyFramebuffer(framebuffer);
				colorBuffer = resources.createRenderbuffer();
				if (colorBuffer == null) throw new RenderError("Failed to allocate render target color buffer.");
				GL.bindRenderbuffer(GL.RENDERBUFFER, colorBuffer);
				GL.renderbufferStorageMultisample(GL.RENDERBUFFER, resolvedSamples, GL.RGBA8, target.width, target.height);
				GL.framebufferRenderbuffer(GL.FRAMEBUFFER, GL.COLOR_ATTACHMENT0, GL.RENDERBUFFER, colorBuffer);

				if (target.useDepthStencil)
				{
					depthStencilBuffer = resources.createRenderbuffer();
					if (depthStencilBuffer == null) throw new RenderError("Failed to allocate render target depth-stencil buffer.");
					GL.bindRenderbuffer(GL.RENDERBUFFER, depthStencilBuffer);
					GL.renderbufferStorageMultisample(GL.RENDERBUFFER, resolvedSamples, GL.DEPTH24_STENCIL8, target.width, target.height);
					GL.framebufferRenderbuffer(GL.FRAMEBUFFER, GL.DEPTH_STENCIL_ATTACHMENT, GL.RENDERBUFFER, depthStencilBuffer);
				}

				GL.bindRenderbuffer(GL.RENDERBUFFER, null);
				status = GL.checkFramebufferStatus(GL.FRAMEBUFFER);
				if (status != GL.FRAMEBUFFER_COMPLETE)
				{
					throw new RenderError("Failed to create multisampled render target framebuffer: status=" + status + " width=" + target.width + " height="
						+ target.height + " samples=" + resolvedSamples + " depthStencil=" + target.useDepthStencil);
				}
			}
			else
			{
				applyFramebuffer(framebuffer);
				attachFramebufferTexture(GL.FRAMEBUFFER, GL.COLOR_ATTACHMENT0, nativeTexture, GL.TEXTURE_2D, 0);

				if (target.useDepthStencil)
				{
					depthStencilBuffer = resources.createRenderbuffer();
					if (depthStencilBuffer == null) throw new RenderError("Failed to allocate render target depth-stencil buffer.");
					GL.bindRenderbuffer(GL.RENDERBUFFER, depthStencilBuffer);
					GL.renderbufferStorage(GL.RENDERBUFFER, depthStencilRenderbufferFormat(), target.width, target.height);
					GL.framebufferRenderbuffer(GL.FRAMEBUFFER, GL.DEPTH_STENCIL_ATTACHMENT, GL.RENDERBUFFER, depthStencilBuffer);
					GL.bindRenderbuffer(GL.RENDERBUFFER, null);
				}

				status = GL.checkFramebufferStatus(GL.FRAMEBUFFER);
			}

			if (status != GL.FRAMEBUFFER_COMPLETE)
			{
				throw new RenderError("Failed to create render target framebuffer: status=" + status + " width=" + target.width + " height=" + target.height
					+ " samples=" + resolvedSamples + " depthStencil=" + target.useDepthStencil);
			}
		}
		catch (error:Dynamic)
		{
			// Nothing is published until every attachment is complete. Preserve the
			// caller's framebuffer/clip scope and retire even partially built targets.
			applyFramebuffer(previousFramebuffer);
			if (separateReadFramebuffer) GL.bindFramebuffer(GL.READ_FRAMEBUFFER, previousReadFramebuffer);
			GL.bindRenderbuffer(GL.RENDERBUFFER, previousRenderbuffer);
			if (framebuffer != null) resources.deleteFramebuffer(framebuffer);
			if (resolveFramebuffer != null) resources.deleteFramebuffer(resolveFramebuffer);
			if (colorBuffer != null) resources.deleteRenderbuffer(colorBuffer);
			if (depthStencilBuffer != null) resources.deleteRenderbuffer(depthStencilBuffer);
			if (nativeTexture != null) resources.deleteTexture(nativeTexture);
			// Deletion can unbind unit zero. Establish a known binding without
			// invalidating the parent's viewport, stencil or clip bookkeeping.
			activateTextureUnit(0);
			GL.bindTexture(GL.TEXTURE_2D, null);
			ensureTextureUnitState(0);
			currentTexture0 = currentBoundTextures[0] = null;
			currentBoundTextureTargets[0] = GL.TEXTURE_2D;
			throw error;
		}
		GL.bindRenderbuffer(GL.RENDERBUFFER, previousRenderbuffer);

		applyFramebuffer(previousFramebuffer);
		if (separateReadFramebuffer) GL.bindFramebuffer(GL.READ_FRAMEBUFFER, previousReadFramebuffer);
		handle = new RenderTargetHandle(
			depthStencilBuffer,
			framebuffer,
			createTextureHandle(nativeTexture, target.width, target.height, false, false, true, GL.TEXTURE_2D),
			colorBuffer,
			resolveFramebuffer,
			resolvedSamples
		);
		textureMemory.set(handle, 2, estimateRenderTargetBytes(target.width, target.height, resolvedSamples, target.useDepthStencil));
		target.__nativeHandle = handle;
		if (target.texture != null && target.texture.data != null)
		{
			target.texture.data.__registerContext(this, handle.textureHandle);
		}
		renderTargetHandles.set(target, handle);
		textureUploadCount++;
		return handle;
	}

	private function estimateRenderTargetBytes(width:Int, height:Int, samples:Int, depthStencil:Bool):Float
	{
		var colorBytes = estimateTextureBytes(width, height, false);
		var depthBytes = depthStencil ? estimateDepthStencilBytes(width, height) : 0;
		return colorBytes + (samples > 1 ? (colorBytes + depthBytes) * samples : depthBytes);
	}

	private inline function resolveRequestedRenderTargetSamples(requested:Int):Int
	{
		if (requested <= 1 || !msaaRenderTargetsSupported || maxMsaaSamples < 2)
		{
			return 1;
		}

		if (requested <= maxMsaaSamples) return requested;
		if (maxMsaaSamples >= 16 && requested > 16) return 16;
		if (maxMsaaSamples >= 8 && requested > 8) return 8;
		if (maxMsaaSamples >= 4 && requested > 4) return 4;
		if (maxMsaaSamples >= 2) return 2;
		return 1;
	}

	private function resolveRenderTargetHandleIfNeeded(handle:RenderTargetHandle):Void
	{
		if (handle == null || handle.resolveFramebuffer == null || !handle.resolveDirty) return;

		// Resolve attachment extent, not a nested view's viewport. Blits also
		// honor scissor state, which belongs to drawing rather than this copy.
		var width = handle.textureHandle.width;
		var height = handle.textureHandle.height;
		var restoreScissor = currentScissorEnabled;
		var previousFramebuffer = currentFramebuffer != null ? currentFramebuffer : GLBindings.framebuffer(GL.FRAMEBUFFER_BINDING);
		var previousReadFramebuffer:GLFramebuffer = GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING);
		try
		{
			if (restoreScissor) GL.disable(GL.SCISSOR_TEST);
			GL.bindFramebuffer(GL.READ_FRAMEBUFFER, handle.framebuffer);
			GL.bindFramebuffer(GL.DRAW_FRAMEBUFFER, handle.resolveFramebuffer);
			GL.blitFramebuffer(0, 0, width, height, 0, 0, width, height, GL.COLOR_BUFFER_BIT, GL.NEAREST);
		}
		catch (error:Dynamic)
		{
			restoreFramebufferBindings(previousFramebuffer, previousReadFramebuffer);
			if (restoreScissor) GL.enable(GL.SCISSOR_TEST);
			throw error;
		}
		restoreFramebufferBindings(previousFramebuffer, previousReadFramebuffer);
		if (restoreScissor) GL.enable(GL.SCISSOR_TEST);
		handle.resolveDirty = false;
	}

	private inline function recordDraw():Void
	{
		drawCallCount++;
		markRenderTargetWritten();
	}

	private inline function markRenderTargetWritten():Void
	{
		if (currentRenderTargetHandle != null && currentRenderTargetHandle.resolveFramebuffer != null)
			currentRenderTargetHandle.resolveDirty = true;
	}

	private function ensureVertexCapacity(requiredVertexFloats:Int):Void
	{
		if (requiredVertexFloats <= currentVertexCapacity) return;

		var capacity = expandCapacity(currentVertexCapacity, requiredVertexFloats);
		var capacityVertices = new Float32Array(capacity);
		bindVertexBuffer(vertexBuffer);
		#if (js && html5)
		GL.bufferDataWEBGL(GL.ARRAY_BUFFER, capacityVertices, GL.STREAM_DRAW);
		#else
		GL.bufferData(GL.ARRAY_BUFFER, capacityVertices.byteLength, capacityVertices, GL.STREAM_DRAW);
		#end
		currentVertexCapacity = capacity;
	}

	private function ensureSelectorCapacity(requiredSelectors:Int):Void
	{
		if (requiredSelectors <= currentSelectorCapacity) return;

		var capacity = expandCapacity(currentSelectorCapacity, requiredSelectors);
		var capacitySelectors = new Float32Array(capacity);
		bindSelectorBuffer(selectorBuffer);
		#if (js && html5)
		GL.bufferDataWEBGL(GL.ARRAY_BUFFER, capacitySelectors, GL.STREAM_DRAW);
		#else
		GL.bufferData(GL.ARRAY_BUFFER, capacitySelectors.byteLength, capacitySelectors, GL.STREAM_DRAW);
		#end
		currentSelectorCapacity = capacity;
		dynamicSelectorBufferOrphaned = true;
	}

	private function ensureSecondarySelectorCapacity(requiredSelectors:Int):Void
	{
		if (requiredSelectors <= currentSecondarySelectorCapacity) return;

		var capacity = expandCapacity(currentSecondarySelectorCapacity, requiredSelectors);
		var capacitySelectors = new Float32Array(capacity);
		bindSecondarySelectorBuffer(secondarySelectorBuffer);
		#if (js && html5)
		GL.bufferDataWEBGL(GL.ARRAY_BUFFER, capacitySelectors, GL.STREAM_DRAW);
		#else
		GL.bufferData(GL.ARRAY_BUFFER, capacitySelectors.byteLength, capacitySelectors, GL.STREAM_DRAW);
		#end
		currentSecondarySelectorCapacity = capacity;
		dynamicSecondarySelectorBufferOrphaned = true;
	}

	private function expandCapacity(current:Int, required:Int):Int
	{
		var capacity = current > 0 ? current : 1;
		while (capacity < required)
		{
			capacity <<= 1;
		}

		return capacity;
	}

	private function resolveNativeFloatUploadData(source:Float32Array, floatCount:Int):Float32Array
	{
		// The upload names its byte size and the native pointer starts at the view's offset, so a longer source uploads
		// as it is: copying it into a scratch sized to each count allocated on most draws
		if (source == null || floatCount <= 0 || source.length >= floatCount)
		{
			return source;
		}

		if (nativeFloatUploadScratch == null || nativeFloatUploadScratch.length != floatCount)
		{
			nativeFloatUploadScratch = new Float32Array(floatCount);
		}

		for (index in 0...floatCount)
		{
			nativeFloatUploadScratch[index] = source[index];
		}

		return nativeFloatUploadScratch;
	}

	private function resolveNativeUInt16UploadData(source:UInt16Array, count:Int):UInt16Array
	{
		// As resolveNativeFloatUploadData: the upload's explicit size reads only the first `count` values
		if (source == null || count <= 0 || source.length >= count)
		{
			return source;
		}

		if (nativeUInt16UploadScratch == null || nativeUInt16UploadScratch.length != count)
		{
			nativeUInt16UploadScratch = new UInt16Array(count);
		}

		for (index in 0...count)
		{
			nativeUInt16UploadScratch[index] = source[index];
		}

		return nativeUInt16UploadScratch;
	}

	private function uploadIndexData(indices:UInt16Array, indexCount:Int):Void
	{
		ensureIndexCapacity(indexCount);
		bindIndexBuffer(indexBuffer);

		#if (js && html5)
		var uploadIndices = indexCount == indices.length ? indices : indices.subarray(0, indexCount);
		GL.bufferSubDataWEBGL(GL.ELEMENT_ARRAY_BUFFER, 0, uploadIndices);
		#else
		if (!dynamicIndexBufferOrphaned)
		{
			GL.bufferData(GL.ELEMENT_ARRAY_BUFFER, currentIndexCapacity * UInt16Array.BYTES_PER_ELEMENT, cast null, GL.STREAM_DRAW);
			dynamicIndexBufferOrphaned = true;
		}
		var uploadIndices = resolveNativeUInt16UploadData(indices, indexCount);
		GL.bufferSubData(GL.ELEMENT_ARRAY_BUFFER, 0, indexCount * UInt16Array.BYTES_PER_ELEMENT, uploadIndices);
		#end
	}

	private function uploadStandaloneIndexData(buffer:GLBuffer, indices:UInt16Array, indexCount:Int):Void
	{
		bindIndexBuffer(buffer);

		#if (js && html5)
		var uploadIndices = indexCount == indices.length ? indices : indices.subarray(0, indexCount);
		GL.bufferSubDataWEBGL(GL.ELEMENT_ARRAY_BUFFER, 0, uploadIndices);
		#else
		var uploadIndices = resolveNativeUInt16UploadData(indices, indexCount);
		GL.bufferSubData(GL.ELEMENT_ARRAY_BUFFER, 0, indexCount * UInt16Array.BYTES_PER_ELEMENT, uploadIndices);
		#end
	}

	private function uploadSelectorData(selectors:Float32Array, selectorCount:Int):Void
	{
		if (selectors == null || selectorCount <= 0) return;
		if (geometryStream != null)
		{
			if (geometryStream.selectors == null) geometryStream.selectors = new GeometryStreamHandle();
			lastVertexUploadBytes = 0;
			uploadedSelectorBuffer = uploadStream(geometryStream.selectors, selectors, selectorCount);
			if (profilingEnabled) frameMetrics.vertexUploadBytes += lastVertexUploadBytes;
			if (uploadedSelectorBuffer != null) return;
		}
		if (profilingEnabled) frameMetrics.vertexUploadBytes += selectorCount * Float32Array.BYTES_PER_ELEMENT;
		ensureSelectorCapacity(selectorCount);
		bindSelectorBuffer(selectorBuffer);

		#if (js && html5)
		var uploadSelectors = selectorCount == selectors.length ? selectors : selectors.subarray(0, selectorCount);
		GL.bufferSubDataWEBGL(GL.ARRAY_BUFFER, 0, uploadSelectors);
		#else
		if (!dynamicSelectorBufferOrphaned)
		{
			GL.bufferData(GL.ARRAY_BUFFER, currentSelectorCapacity * Float32Array.BYTES_PER_ELEMENT, cast null, GL.STREAM_DRAW);
			dynamicSelectorBufferOrphaned = true;
		}
		var uploadSelectors = resolveNativeFloatUploadData(selectors, selectorCount);
		GL.bufferSubData(GL.ARRAY_BUFFER, 0, selectorCount * Float32Array.BYTES_PER_ELEMENT, uploadSelectors);
		#end
	}

	private function uploadSecondarySelectorData(selectors:Float32Array, selectorCount:Int):Void
	{
		if (selectors == null || selectorCount <= 0) return;
		if (geometryStream != null)
		{
			if (geometryStream.secondarySelectors == null) geometryStream.secondarySelectors = new GeometryStreamHandle();
			lastVertexUploadBytes = 0;
			uploadedSecondarySelectorBuffer = uploadStream(geometryStream.secondarySelectors, selectors, selectorCount);
			if (profilingEnabled) frameMetrics.vertexUploadBytes += lastVertexUploadBytes;
			if (uploadedSecondarySelectorBuffer != null) return;
		}
		if (profilingEnabled) frameMetrics.vertexUploadBytes += selectorCount * Float32Array.BYTES_PER_ELEMENT;
		ensureSecondarySelectorCapacity(selectorCount);
		bindSecondarySelectorBuffer(secondarySelectorBuffer);

		#if (js && html5)
		var uploadSelectors = selectorCount == selectors.length ? selectors : selectors.subarray(0, selectorCount);
		GL.bufferSubDataWEBGL(GL.ARRAY_BUFFER, 0, uploadSelectors);
		#else
		if (!dynamicSecondarySelectorBufferOrphaned)
		{
			GL.bufferData(GL.ARRAY_BUFFER, currentSecondarySelectorCapacity * Float32Array.BYTES_PER_ELEMENT, cast null, GL.STREAM_DRAW);
			dynamicSecondarySelectorBufferOrphaned = true;
		}
		var uploadSelectors = resolveNativeFloatUploadData(selectors, selectorCount);
		GL.bufferSubData(GL.ARRAY_BUFFER, 0, selectorCount * Float32Array.BYTES_PER_ELEMENT, uploadSelectors);
		#end
	}

	/**
		The texture's GPU handle, uploading it (or what changed) first. Uploading binds it to unit 0, so whatever a draw
		had bound there, and the active unit, are put back afterwards: a filter's or material's own textures are uploaded
		after the draw's texture is bound to unit 0, and the first time one is drawn it took that place (a colour grade's
		table sampled as the picture).
	**/
	private function uploadTexture(data:TextureData):TextureHandle
	{
		var unit0 = currentBoundTextures.length > 0 ? currentBoundTextures[0] : null;
		var target0 = currentBoundTextureTargets.length > 0 ? currentBoundTextureTargets[0] : GL.TEXTURE_2D;
		var activeUnit = currentActiveTextureUnit;
		var handle = uploadTextureData(data);
		if (unit0 != null && currentBoundTextures[0] != unit0) bindTextureAt(0, unit0, false, target0);
		if (activeUnit >= 0) activateTextureUnit(activeUnit);
		return handle;
	}

	private function uploadTextureData(data:TextureData):TextureHandle
	{
		if (data == null || data.disposed) throw new StateError("Cannot upload disposed texture data.");

		if (data.isRenderTarget())
		{
			return ensureRenderTarget(data.renderTarget).textureHandle;
		}

		var handle = textureHandles.get(data);
		if (handle != null)
		{
			if(handle.pixelPreparation!=null || handle.uploadPending)throw new StateError("Cannot sample an incompletely prepared texture.");
			refreshTextureHandle(handle, data);
			return handle;
		}
		if (data.uploadOnly) throw new StateError("Source-backed texture lost its GPU storage. Advance its owning upload queue before sampling.");
		if (data.pixels == null && !data.isCompressed()) throw new StateError("Cannot upload texture data without pixels or a render target.");

		var nativeTexture = resources.createTexture();
		if (nativeTexture == null) throw new RenderError("Could not allocate texture storage.");
		try {
			bindTexture0(nativeTexture);
			GL.pixelStorei(GL.UNPACK_ALIGNMENT, 1);
			GL.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_MIN_FILTER, GL.LINEAR);
			GL.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_MAG_FILTER, GL.LINEAR);
			GL.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_WRAP_S, GL.CLAMP_TO_EDGE);
			GL.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_WRAP_T, GL.CLAMP_TO_EDGE);

			if (data.isCompressed())
			{
				var payload = data.compressed;
				if (payload == null || !supportsPackedTextureFamily(payload.family))
				{
					throw new RenderError("Compressed texture family `" + (payload != null ? payload.family : "unknown") + "` is not supported by the active GL context.");
				}
				if (!payload.ensureBytes()) throw new RenderError("Compressed texture `" + payload.sourcePath + "` released its bytes and could not read them again.");

				configureCompressedMipRange(GL.TEXTURE_2D,payload.levels.length);
				for (levelIndex in 0...payload.levels.length)
				{
					var level = payload.levels[levelIndex];
					#if (js && html5)
					GL.compressedTexImage2DWEBGL(GL.TEXTURE_2D, levelIndex, payload.internalFormat, level.width, level.height, 0, UInt8Array.fromBytes(level.bytes));
					#else
					GL.compressedTexImage2D(GL.TEXTURE_2D, levelIndex, payload.internalFormat, level.width, level.height, 0, level.bytes.length, DataPointer.fromBytes(level.bytes));
					#end
				}
			}
			else
			{
				var written = data.__writtenRegions(), pixels = written == null ? UInt8Array.fromBytes(data.pixels) : null;
				#if (js && html5)
				GL.texImage2DWEBGL(GL.TEXTURE_2D, 0, GL.RGBA, data.width, data.height, 0, GL.RGBA, GL.UNSIGNED_BYTE, pixels);
				#else
				GL.texImage2D(GL.TEXTURE_2D, 0, GL.RGBA, data.width, data.height, 0, GL.RGBA, GL.UNSIGNED_BYTE, pixels);
				#end
				if (written != null) for (region in written)
					glTexSubImage2DCompat(GL.TEXTURE_2D, 0, Std.int(region.x), Std.int(region.y), Std.int(region.width), Std.int(region.height), GL.RGBA,
						GL.UNSIGNED_BYTE, UInt8Array.fromBytes(data.__pixelRegionBytes(region)));
			}
			if (!data.isCompressed() && data.usesMipMapping())
			{
				GL.generateMipmap(GL.TEXTURE_2D);
			}

			handle = createTextureHandle(nativeTexture, data.width, data.height, data.usesMipMapping(), false, false, GL.TEXTURE_2D);
			handle.sourceRevision = data.__revision;
			data.__registerContext(this, handle);
			textureHandles.set(data, handle);
			textureMemory.set(handle,0,data.isCompressed() ? data.compressed.totalBytes : estimateTextureBytes(data.width,data.height,data.usesMipMapping()));
			textureUploadCount++;
			if (data.compressed != null && data.compressed.releaseAfterUpload) data.compressed.releaseBytes();
			return handle;
		} catch (error:Dynamic) {
			if (handle != null) {
				data.__unregisterContext(this, handle);
				textureHandles.remove(data);
				textureMemory.remove(handle);
			}
			resources.deleteTexture(nativeTexture);
			invalidateRenderStateCache();
			throw error;
		}
	}

	private function refreshTextureHandle(handle:TextureHandle, data:TextureData):Void
	{
		if (handle == null || data == null || data.disposed || data.isRenderTarget()) return;

		var nextHasMipMaps:Bool = data.usesMipMapping();
		var needsReupload:Bool = handle.sourceRevision != data.__revision
			|| handle.width != data.width
			|| handle.height != data.height
			|| handle.hasMipMaps != nextHasMipMaps;
		if (!needsReupload) return;
		if (data.uploadOnly) throw new StateError("Source-backed storage cannot be redefined; reload through its owning upload queue.");
		if (data.pixels == null && !data.isCompressed()) throw new StateError("Cannot upload texture data without pixels or a render target.");

		bindTexture0(cast handle.native, false, handle.glTarget);
		GL.pixelStorei(GL.UNPACK_ALIGNMENT, 1);

		if (data.isCompressed())
		{
			var payload = data.compressed;
			if (payload == null || !supportsPackedTextureFamily(payload.family))
			{
				throw new RenderError("Compressed texture family `" + (payload != null ? payload.family : "unknown") + "` is not supported by the active GL context.");
			}
			if (!payload.ensureBytes()) throw new RenderError("Compressed texture `" + payload.sourcePath + "` released its bytes and could not read them again.");

			configureCompressedMipRange(GL.TEXTURE_2D,payload.levels.length);
			for (levelIndex in 0...payload.levels.length)
			{
				var level = payload.levels[levelIndex];
				#if (js && html5)
				GL.compressedTexImage2DWEBGL(GL.TEXTURE_2D, levelIndex, payload.internalFormat, level.width, level.height, 0, UInt8Array.fromBytes(level.bytes));
				#else
				GL.compressedTexImage2D(GL.TEXTURE_2D, levelIndex, payload.internalFormat, level.width, level.height, 0, level.bytes.length, DataPointer.fromBytes(level.bytes));
				#end
			}
		}
		else
		{
			var sameSize = handle.width == data.width && handle.height == data.height;
			var dirty = sameSize ? data.__dirtyRegionsSince(handle.sourceRevision) : null;
			if (dirty != null)
			{
				for (region in dirty)
				{
					var bytes = UInt8Array.fromBytes(data.__pixelRegionBytes(region));
					glTexSubImage2DCompat(GL.TEXTURE_2D, 0, Std.int(region.x), Std.int(region.y), Std.int(region.width), Std.int(region.height), GL.RGBA,
						GL.UNSIGNED_BYTE, bytes);
					handle.regionalUploadCount++;
					handle.regionalUploadBytes += bytes.length;
				}
			}
			else if (sameSize)
			{
				glTexSubImage2DCompat(GL.TEXTURE_2D, 0, 0, 0, data.width, data.height, GL.RGBA, GL.UNSIGNED_BYTE, UInt8Array.fromBytes(data.pixels));
			}
			else
			{
				glTexImage2DCompat(GL.TEXTURE_2D, 0, GL.RGBA, data.width, data.height, 0, GL.RGBA, GL.UNSIGNED_BYTE, UInt8Array.fromBytes(data.pixels));
			}
		}

		if (!data.isCompressed() && nextHasMipMaps)
		{
			GL.generateMipmap(GL.TEXTURE_2D);
		}

		handle.lastSamplerBits = INVALID_SAMPLER_BITS;
		@:privateAccess handle.__syncUploadState(data.width, data.height, nextHasMipMaps, data.__revision);
		data.__registerContext(this, handle);

		var nextBytes:Float = data.isCompressed() ? data.compressed.totalBytes : estimateTextureBytes(data.width, data.height, nextHasMipMaps);
		textureMemory.set(handle,0,nextBytes);

		textureUploadCount++;
	}

	private function syncGpuWrittenTexture(data:TextureData, handle:TextureHandle):Void
	{
		if (data == null || handle == null || data.disposed) return;
		data.pixels = null;
		data.__revision++;
		if (data.arrayFamily != null)
		{
			invalidateTextureArrayFamily(data.arrayFamily);
		}
		handle.lastSamplerBits = INVALID_SAMPLER_BITS;
		@:privateAccess handle.__syncUploadState(data.width, data.height, data.usesMipMapping(), data.__revision);
		data.__registerContext(this, handle);
	}

	private function uploadTextureArrayFamily(family:TextureArrayFamily):TextureHandle
	{
		if (family == null) throw new ArgumentError("TextureArrayFamily must not be null.");
		if (!supportsTextureArrays())
		{
			throw new RenderError("Texture array uploads are disabled: " + textureArraySupportReason);
		}

		var existing = textureArrayHandles.get(family);
		if(existing!=null && existing.preparation!=null) {
			throw new gx.errors.StateError("Complete explicit array preparation before submitting its family.");
		}
		if(existing==null)for(i in 0...family.layerCount) {
			var data=family.getTextureDataAt(i);
			if(data!=null && data.uploadOnly)throw new StateError("Source-backed arrays require complete explicit row preparation before sampling.");
		}
		// A new array needs no layers for pages that went from the end. One that is there keeps them, for it would be made again
		if (existing == null) family.trimEmptyTail();
		if (existing != null) {
			refreshTextureArray(existing, family);
			return existing;
		}

		var nativeTexture = resources.createTexture();
		var layerCount = family.layerCount;
		var compressedFamily = family.isCompressedFamily();
		// Layers that only the graphics card has are copied there: asking it what is bound for that takes longer than the rest
		var copiesLayers = false;
		if (!compressedFamily) for (layer in 0...layerCount)
		{
			var data = family.getTextureDataAt(layer);
			if (data != null && data.pixels == null) copiesLayers = true;
		}
		// Every question about errors waits for the card, about 0.2 ms each in a browser, and an array may be made in the middle of
		// play. So the first of a size is asked about, and the next ones are trusted, as ordinary textures are
		var size = family.width + "x" + family.height + "x" + layerCount + (family.mipMapping ? "m" : "");
		var asks = compressedFamily || copiesLayers || !provenArraySizes.exists(size);
		if (asks) drainGlErrors();
		bindTexture0(nativeTexture, false, GL.TEXTURE_2D_ARRAY);
		GL.pixelStorei(GL.UNPACK_ALIGNMENT, 1);
		configureArrayTextureSampling(family.width, family.height, family.mipMapping, false);
		if (compressedFamily) configureCompressedMipRange(GL.TEXTURE_2D_ARRAY,family.compressedMipLevelCount);
		var samplingError = asks ? GL.getError() : GL.NO_ERROR;
		if (samplingError != GL.NO_ERROR)
		{
			resources.deleteTexture(nativeTexture);
			textureArraysSupported = false;
			textureArraySupportReason = "disabled: array sampler setup failed for family " + family.id + " (" + samplingError + ")";
			throw new RenderError("Texture array sampler setup failed for family " + family.id + " (" + samplingError + "); disabling texture-array batching.");
		}
		if (compressedFamily)
		{
			if (!supportsPackedTextureFamily(family.compressedFamily))
			{
				resources.deleteTexture(nativeTexture);
				throw new RenderError("Compressed texture family `" + family.compressedFamily + "` is not supported by the active GL context.");
			}
			#if lime_webgl
			// A browser makes no compressed level without its bytes, so all levels are made at once and the layers sent after
			GL.texStorage3D(GL.TEXTURE_2D_ARRAY, family.compressedMipLevelCount, family.compressedInternalFormat, family.width, family.height, layerCount);
			#else
			for (levelIndex in 0...family.compressedMipLevelCount)
			{
				GL.compressedTexImage3D(GL.TEXTURE_2D_ARRAY, levelIndex, family.compressedInternalFormat, family.compressedLevelWidths[levelIndex],
					family.compressedLevelHeights[levelIndex], layerCount, 0, family.compressedLevelByteSizes[levelIndex] * layerCount, cast 0);
			}
			#end
		}
		else
		{
			glTexImage3DCompat(GL.TEXTURE_2D_ARRAY, 0, getArrayTextureInternalFormat(), family.width, family.height, layerCount, 0, GL.RGBA, GL.UNSIGNED_BYTE, null);
		}
		var allocationError = asks ? GL.getError() : GL.NO_ERROR;
		if (allocationError != GL.NO_ERROR)
		{
			resources.deleteTexture(nativeTexture);
			if (!compressedFamily)
			{
				textureArraysSupported = false;
				textureArraySupportReason = "disabled: array allocation failed for family " + family.id + " (" + allocationError + ")";
				throw new RenderError("Texture array allocation failed for family " + family.id + " (" + allocationError + "); disabling texture-array batching.");
			}
			throw new RenderError("Compressed texture array allocation failed for family " + family.id + " (" + allocationError + ").");
		}
		var previousFramebuffer:GLFramebuffer = null;
		// Track storage before layer copies: those may lazily allocate original 2D images.
		var handle=createTextureHandle(nativeTexture,family.width,family.height,family.mipMapping,false,false,GL.TEXTURE_2D_ARRAY,layerCount);
		textureMemory.set(handle,1,estimateTextureArrayFamilyBytes(family));
		var previousReadFramebuffer:GLFramebuffer = null;
		var previousDrawFramebuffer:GLFramebuffer = null;
		var readFramebuffer:GLFramebuffer = null;
		var drawFramebuffer:GLFramebuffer = null;
		var layerUploadError:Dynamic = null;
		try
		{
			if (compressedFamily)
			{
				for (layer in 0...layerCount)
				{
					var data = family.getTextureDataAt(layer);
					if (data == null) continue;
					uploadCompressedTextureArrayLayer(nativeTexture, family, layer, data);
				}
			}
			else
			{
				if (copiesLayers)
				{
					previousFramebuffer = currentFramebuffer != null ? currentFramebuffer : GLBindings.framebuffer(GL.FRAMEBUFFER_BINDING);
					previousReadFramebuffer = GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING);
					previousDrawFramebuffer = GLBindings.framebuffer(GL.DRAW_FRAMEBUFFER_BINDING);
					readFramebuffer = resources.createFramebuffer();
					drawFramebuffer = resources.createFramebuffer();
					if (readFramebuffer == null || drawFramebuffer == null)
					{
						throw new RenderError("Texture array upload failed for family " + family.id + ": could not create layer upload framebuffer.");
					}
				}
				for (layer in 0...layerCount)
				{
					var data = family.getTextureDataAt(layer);
					if (data == null) continue;
					uploadTextureArrayLayer(nativeTexture, family, layer, data, readFramebuffer, drawFramebuffer);
				}
			}
		}
		catch (error:Dynamic)
		{
			layerUploadError = error;
		}
		if (copiesLayers)
		{
			GL.bindFramebuffer(GL.READ_FRAMEBUFFER, previousReadFramebuffer);
			GL.bindFramebuffer(GL.DRAW_FRAMEBUFFER, previousDrawFramebuffer);
			applyFramebuffer(previousFramebuffer);
			if (readFramebuffer != null) resources.deleteFramebuffer(readFramebuffer);
			if (drawFramebuffer != null) resources.deleteFramebuffer(drawFramebuffer);
		}
		if (layerUploadError != null)
		{
			resources.deleteTexture(nativeTexture);
			textureMemory.remove(handle);
			throw layerUploadError;
		}
		if (family.mipMapping && !compressedFamily)
		{
			GL.generateMipmap(GL.TEXTURE_2D_ARRAY);
		}
		var uploadError = asks ? GL.getError() : GL.NO_ERROR;
		if (uploadError != GL.NO_ERROR)
		{
			resources.deleteTexture(nativeTexture);
			textureMemory.remove(handle);
			if (!compressedFamily)
			{
				textureArraysSupported = false;
				textureArraySupportReason = "disabled: array upload failed for family " + family.id + " (" + uploadError + ")";
				throw new RenderError("Texture array upload failed for family " + family.id + " (" + uploadError + "); disabling texture-array batching.");
			}
			throw new RenderError("Compressed texture array upload failed for family " + family.id + " (" + uploadError + ").");
		}
		provenArraySizes.set(size, true);

		for (layer in 0...layerCount) {
			var data = family.getTextureDataAt(layer);
			handle.layerSources.push(data); handle.layerRevisions.push(data != null ? data.__revision : -1);
		}
		textureArrayHandles.set(family, handle);
		textureUploadCount++;
		return handle;
	}

	/** Sends what changed of the family's layers: some of one, or all of one that has another page now. */
	private function refreshTextureArray(handle:TextureHandle, family:TextureArrayFamily):Void
	{
		if (handle.layerSources.length != family.layerCount) return;
		var bound = false;
		for (layer in 0...family.layerCount)
		{
			var data = family.getTextureDataAt(layer);
			if (data == null) continue;
			var same = data == handle.layerSources[layer];
			if (same && (data.__revision == handle.layerRevisions[layer]
				|| handle.layerPreparations != null && handle.layerPreparations.exists(data))) continue;
			if (!canSendTextureArrayLayer(family, data)) continue;
			if (!bound)
			{
				bindTexture0(cast handle.native, false, GL.TEXTURE_2D_ARRAY);
				GL.pixelStorei(GL.UNPACK_ALIGNMENT, 1);
				bound = true;
			}
			var regions = same ? data.__dirtyRegionsSince(handle.layerRevisions[layer]) : data.__writtenRegions();
			handle.regionalUploadBytes += sendTextureArrayLayer(family, layer, data, regions);
			handle.regionalUploadCount += regions != null ? regions.length : 1;
			if (!same)
			{
				if (handle.layerPreparations != null && handle.layerSources[layer] != null) handle.layerPreparations.remove(handle.layerSources[layer]);
				handle.layerSources[layer] = data;
				data.__registerContext(this);
			}
			handle.layerRevisions[layer] = data.__revision;
			textureUploadCount++;
		}
	}

	/** Sends `regions` of a layer, or with null all of it, to the array that is bound. @return How many bytes that is. */
	private function sendTextureArrayLayer(family:TextureArrayFamily, layer:Int, data:TextureData, regions:Array<Rectangle>):Int
	{
		if (regions == null)
		{
			glTexSubImage3DCompat(GL.TEXTURE_2D_ARRAY, 0, 0, 0, layer, family.width, family.height, 1, GL.RGBA, GL.UNSIGNED_BYTE, UInt8Array.fromBytes(data.pixels));
			return family.width * family.height * 4;
		}
		var sent = 0;
		for (region in regions)
		{
			var bytes = UInt8Array.fromBytes(data.__pixelRegionBytes(region));
			glTexSubImage3DCompat(GL.TEXTURE_2D_ARRAY, 0, Std.int(region.x), Std.int(region.y), layer, Std.int(region.width), Std.int(region.height), 1, GL.RGBA,
				GL.UNSIGNED_BYTE, bytes);
			sent += bytes.length;
		}
		return sent;
	}

	private function uploadCompressedTextureArrayLayer(arrayTexture:GLTexture, family:TextureArrayFamily, layer:Int, data:TextureData):Void
	{
		if (data == null || !data.isCompressed()) return;
		var payload = data.compressed;
		if (payload == null)
		{
			throw new RenderError("Compressed texture array upload is missing payload data.");
		}
		if (payload.family != family.compressedFamily || payload.internalFormat != family.compressedInternalFormat)
		{
			throw new RenderError("Compressed texture array family `" + family.id + "` contains incompatible member formats.");
		}
		if (!payload.ensureBytes()) throw new RenderError("Compressed texture `" + payload.sourcePath + "` released its bytes and could not read them again.");

		bindTexture0(arrayTexture, false, GL.TEXTURE_2D_ARRAY);
		GL.pixelStorei(GL.UNPACK_ALIGNMENT, 1);
		for (levelIndex in 0...payload.levels.length)
		{
			var level = payload.levels[levelIndex];
			if (level == null || level.bytes == null) continue;
			glCompressedTexSubImage3DCompat(GL.TEXTURE_2D_ARRAY, levelIndex, 0, 0, layer, level.width, level.height, 1, payload.internalFormat, level.bytes);
		}
		data.__registerContext(this);
		if (payload.releaseAfterUpload) payload.releaseBytes();
	}

	private function uploadTextureArrayLayer(arrayTexture:GLTexture, family:TextureArrayFamily, layer:Int, data:TextureData, readFramebuffer:GLFramebuffer,
			drawFramebuffer:GLFramebuffer):Void
	{
		if (data == null) return;
		var sourceIsRenderTarget = data.isRenderTarget();

		if (data.pixels != null)
		{
			bindTexture0(arrayTexture, false, GL.TEXTURE_2D_ARRAY);
			sendTextureArrayLayer(family, layer, data, data.__writtenRegions());
			data.__registerContext(this);
			return;
		}

		flushCommands();
		var sourceHandle:TextureHandle = null;
		if (data.isRenderTarget())
		{
			var targetHandle = ensureRenderTarget(data.renderTarget);
			resolveRenderTargetHandleIfNeeded(targetHandle);
			sourceHandle = targetHandle.textureHandle;
		}
		else
		{
			sourceHandle = uploadTexture(data);
		}

		if (sourceHandle == null || sourceHandle.native == null || sourceHandle.glTarget != GL.TEXTURE_2D)
		{
			throw new RenderError("Texture array upload currently requires 2D texture sources.");
		}

		GL.bindFramebuffer(GL.READ_FRAMEBUFFER, readFramebuffer);
		attachFramebufferTexture(GL.READ_FRAMEBUFFER, GL.COLOR_ATTACHMENT0, cast sourceHandle.native, sourceHandle.glTarget, 0);
		var readStatus = GL.checkFramebufferStatus(GL.READ_FRAMEBUFFER);
		if (readStatus != GL.FRAMEBUFFER_COMPLETE)
		{
			throw new RenderError("Texture array upload source framebuffer incomplete for family " + family.id + ": status=" + readStatus);
		}
		GL.bindFramebuffer(GL.DRAW_FRAMEBUFFER, drawFramebuffer);
		attachFramebufferTexture(GL.DRAW_FRAMEBUFFER, GL.COLOR_ATTACHMENT0, arrayTexture, GL.TEXTURE_2D_ARRAY, 0, layer);
		var drawStatus = GL.checkFramebufferStatus(GL.DRAW_FRAMEBUFFER);
		if (drawStatus != GL.FRAMEBUFFER_COMPLETE)
		{
			throw new RenderError("Texture array upload destination framebuffer incomplete for family " + family.id + ": status=" + drawStatus);
		}
		try
		{
			GL.readBuffer(GL.COLOR_ATTACHMENT0);
		}
		catch (_:Dynamic) {}
		try
		{
			GL.drawBuffers([GL.COLOR_ATTACHMENT0]);
		}
		catch (_:Dynamic) {}
		if (sourceIsRenderTarget)
		{
			// Render-target-backed sources still need the traditional Y-flip when copied through
			// framebuffer space into a texture-array layer.
			GL.blitFramebuffer(0, 0, family.width, family.height, 0, family.height, family.width, 0, GL.COLOR_BUFFER_BIT, GL.NEAREST);
		}
		else
		{
			// Plain 2D textures, including GPU-authored dynamic atlas pages, already live in the
			// same sampling orientation as the array layer. Flipping them here makes the array
			// representation disagree with the page texture and breaks atlas-backed batching.
			GL.blitFramebuffer(0, 0, family.width, family.height, 0, 0, family.width, family.height, GL.COLOR_BUFFER_BIT, GL.NEAREST);
		}
		data.__registerContext(this);
	}

	private function releaseRenderTargetHandle(target:RenderTarget):Void
	{
		if (target == null) return;

		var handle:RenderTargetHandle = renderTargetHandles.get(target);
		if (handle == null) return;
		invalidateRetainedTextureHandle(handle.textureHandle);
		renderTargetHandles.remove(target);
		if (target.texture != null && target.texture.data != null)
			target.texture.data.__unregisterContext(this, handle.textureHandle);
		if (target.__nativeHandle == handle) target.__nativeHandle = null;

		// Logical ownership ends now, but saved draw scopes still need their native target.
		if (isRenderTargetHandleReferenced(handle)) retiredRenderTargetHandles.push(handle);
		else deleteRenderTargetHandle(handle);
	}

	private inline function isRenderTargetFramebuffer(framebuffer:GLFramebuffer, handle:RenderTargetHandle):Bool
	{
		return framebuffer != null && (framebuffer == handle.framebuffer || framebuffer == handle.resolveFramebuffer);
	}

	private function isRenderTargetHandleReferenced(handle:RenderTargetHandle):Bool
	{
		if (currentRenderTargetHandle == handle || isRenderTargetFramebuffer(currentFramebuffer, handle)) return true;
		for (state in frameStateStack)
			if (state.renderTargetHandle == handle || isRenderTargetFramebuffer(state.framebuffer, handle)) return true;
		for (i in 0...managedDrawDepth)
		{
			var state = managedDrawStates[i];
			if (state.target == handle || isRenderTargetFramebuffer(state.framebuffer, handle)) return true;
		}
		return false;
	}

	private function collectRetiredRenderTargets():Void
	{
		if (retiredRenderTargetHandles.length == 0) return;
		var retained = 0;
		for (handle in retiredRenderTargetHandles)
		{
			if (isRenderTargetHandleReferenced(handle)) retiredRenderTargetHandles[retained++] = handle;
			else deleteRenderTargetHandle(handle);
		}
		retiredRenderTargetHandles.resize(retained);
	}

	private function deleteRenderTargetHandle(handle:RenderTargetHandle):Void
	{
		if (abandoningContext) {if (handle != null) textureMemory.remove(handle);return;}
		if (handle != null)
		{
			if (handle.textureHandle != null && handle.textureHandle.native != null)
			{
				for (unit in 0...currentBoundTextures.length)
				{
					if (currentBoundTextures[unit] == cast handle.textureHandle.native)
					{
						bindTextureAt(unit, null, false, handle.textureHandle.glTarget);
					}
				}
			}

			if (isRenderTargetFramebuffer(currentFramebuffer, handle))
			{
				applyFramebuffer(null);
			}
			if (currentRenderTargetHandle == handle)
			{
				currentRenderTargetHandle = null;
			}

			if (handle.colorBuffer != null) resources.deleteRenderbuffer(handle.colorBuffer);
			if (handle.framebuffer != null) resources.deleteFramebuffer(handle.framebuffer);
			if (handle.resolveFramebuffer != null) resources.deleteFramebuffer(handle.resolveFramebuffer);
			if (handle.depthStencilBuffer != null) resources.deleteRenderbuffer(handle.depthStencilBuffer);
			if (handle.textureHandle != null && handle.textureHandle.native != null)
			{
				resources.deleteTexture(cast handle.textureHandle.native);
			}

			textureMemory.remove(handle);
		}
	}

	private function releaseTextureHandle(data:TextureData, handle:TextureHandle):Void
	{
		invalidateRetainedTextureHandle(handle);
		if (handle != null && handle.native != null)
		{
			for (unit in 0...currentBoundTextures.length)
			{
				if (currentBoundTextures[unit] == cast handle.native)
				{
					bindTextureAt(unit, null, false, handle.glTarget);
				}
			}

			resources.deleteTexture(cast handle.native);
		}

		textureHandles.remove(data);
		data.__unregisterContext(this, handle);
		textureMemory.remove(handle);
	}

	private function releaseTextureArrayHandle(family:TextureArrayFamily):Void
	{
		if (family == null) return;

		var handle = textureArrayHandles.get(family);
		if (handle == null) return;
		invalidateRetainedTextureHandle(handle);
		if(handle.preparation!=null){handle.preparation.dispose();handle.preparation=null;}

		if (!abandoningContext && handle.native != null)
		{
			for (unit in 0...currentBoundTextures.length)
			{
				if (currentBoundTextures[unit] == cast handle.native)
				{
					bindTextureAt(unit, null, false, handle.glTarget);
				}
			}

			resources.deleteTexture(cast handle.native);
		}

		textureArrayHandles.remove(family);
		textureMemory.remove(handle);
	}

	private inline function createTextureHandle(nativeTexture:GLTexture, width:Int, height:Int, hasMipMaps:Bool, canRepeat:Bool, isRenderTarget:Bool, glTarget:Int,
			layerCount:Int = 1):TextureHandle
	{
		var handle = new TextureHandle(nativeTexture, width, height, hasMipMaps, isRenderTarget, glTarget, layerCount);
		if (!hasMipMaps)
		{
			handle.lastSamplerBits = DEFAULT_SAMPLER_BITS;
		}
		else if (!canRepeat)
		{
			handle.lastSamplerBits = INVALID_SAMPLER_BITS;
		}
		return handle;
	}

	private function applySamplerState(handle:TextureHandle, texture:Texture, samplerState:SamplerState):Void
	{
		if (handle == null || texture == null) return;
		var activeState = samplerState != null ? samplerState : getDefaultSamplerState();
		var textureData = texture.data;
		var canRepeat = activeState.repeat && isPowerOfTwo(textureData.width) && isPowerOfTwo(textureData.height);
		var hasMipMaps = textureData.usesMipMapping();
		var minFilter = GL.LINEAR;
		var magFilter = GL.LINEAR;
		switch (activeState.smoothingMode)
		{
			case SamplerState.MODE_NONE:
				minFilter = GL.NEAREST;
				magFilter = GL.NEAREST;
			case SamplerState.MODE_TRILINEAR:
				minFilter = hasMipMaps ? GL.LINEAR_MIPMAP_LINEAR : GL.LINEAR;
				magFilter = GL.LINEAR;
			default:
				minFilter = hasMipMaps ? GL.LINEAR_MIPMAP_NEAREST : GL.LINEAR;
				magFilter = GL.LINEAR;
		}

		var samplerBits = buildSamplerBits(activeState.smoothingMode, hasMipMaps, canRepeat);
		if (handle.lastSamplerBits == samplerBits) return;

		GL.texParameteri(handle.glTarget, GL.TEXTURE_MIN_FILTER, minFilter);
		GL.texParameteri(handle.glTarget, GL.TEXTURE_MAG_FILTER, magFilter);
		GL.texParameteri(handle.glTarget, GL.TEXTURE_WRAP_S, canRepeat ? GL.REPEAT : GL.CLAMP_TO_EDGE);
		GL.texParameteri(handle.glTarget, GL.TEXTURE_WRAP_T, canRepeat ? GL.REPEAT : GL.CLAMP_TO_EDGE);
		handle.lastSamplerBits = samplerBits;
	}

	private function applyArraySamplerState(handle:TextureHandle, samplerState:SamplerState):Void
	{
		if (handle == null) return;
		var activeState = samplerState != null ? samplerState : getDefaultSamplerState();
		var minFilter = GL.LINEAR;
		var magFilter = GL.LINEAR;
		switch (activeState.smoothingMode)
		{
			case SamplerState.MODE_NONE:
				minFilter = GL.NEAREST;
				magFilter = GL.NEAREST;
			case SamplerState.MODE_TRILINEAR:
				minFilter = handle.hasMipMaps ? GL.LINEAR_MIPMAP_LINEAR : GL.LINEAR;
				magFilter = GL.LINEAR;
			default:
				minFilter = handle.hasMipMaps ? GL.LINEAR_MIPMAP_NEAREST : GL.LINEAR;
				magFilter = GL.LINEAR;
		}

		var samplerBits = buildSamplerBits(activeState.smoothingMode, handle.hasMipMaps, false);
		if (handle.lastSamplerBits == samplerBits) return;

		GL.texParameteri(handle.glTarget, GL.TEXTURE_MIN_FILTER, minFilter);
		GL.texParameteri(handle.glTarget, GL.TEXTURE_MAG_FILTER, magFilter);
		GL.texParameteri(handle.glTarget, GL.TEXTURE_WRAP_S, GL.CLAMP_TO_EDGE);
		GL.texParameteri(handle.glTarget, GL.TEXTURE_WRAP_T, GL.CLAMP_TO_EDGE);
		handle.lastSamplerBits = samplerBits;
	}

	private static inline function buildSamplerBits(smoothingMode:Int, hasMipMaps:Bool, canRepeat:Bool):Int
	{
		return (smoothingMode << SAMPLER_BITS_SMOOTHING_SHIFT)
			| (canRepeat ? SAMPLER_BITS_REPEAT : 0)
			| (hasMipMaps ? SAMPLER_BITS_MIPMAP : 0);
	}

	private inline function estimateTextureBytes(width:Int, height:Int, usesMipMaps:Bool):Float
	{
		var bytes = width * 1.0 * height * 4;
		if(usesMipMaps)while(width>1 || height>1) {
			width=Std.int(Math.max(1,Math.floor(width/2)));height=Std.int(Math.max(1,Math.floor(height/2)));
			bytes+=width*1.0*height*4;
		}
		return bytes;
	}

	private inline function estimateTextureArrayFamilyBytes(family:TextureArrayFamily):Float
	{
		if (family == null) return 0.0;
		if (family.isCompressedFamily())
		{
			return family.compressedBytesPerLayer * 1.0 * family.layerCount;
		}
		return estimateTextureBytes(family.width, family.height, family.mipMapping) * family.layerCount;
	}

	private inline function estimateDepthStencilBytes(width:Int, height:Int):Float
	{
		return width * 1.0 * height * 4;
	}


	private static inline function isPowerOfTwo(value:Int):Bool
	{
		return value > 0 && (value & (value - 1)) == 0;
	}

	private static function buildSelectorVertexShader():String
	{
		return "
attribute vec2 a_position;
attribute vec2 a_texCoord;
attribute vec4 a_color;
attribute float a_textureIndex;
uniform vec2 u_viewSize;
varying vec2 v_texCoord;
varying vec4 v_color;
varying float v_textureIndex;
void main() {
	vec2 clip = vec2((a_position.x / u_viewSize.x) * 2.0 - 1.0, 1.0 - (a_position.y / u_viewSize.y) * 2.0);
	gl_Position = vec4(clip, 0.0, 1.0);
	v_texCoord = a_texCoord;
	v_color = a_color;
	v_textureIndex = a_textureIndex;
}";
	}

	private static function buildDualSelectorVertexShader():String
	{
		return "
attribute vec2 a_position;
attribute vec2 a_texCoord;
attribute vec4 a_color;
attribute float a_textureIndex;
attribute float a_textureLayer;
uniform vec2 u_viewSize;
varying vec2 v_texCoord;
varying vec4 v_color;
varying float v_textureIndex;
varying float v_textureLayer;
void main() {
	vec2 clip = vec2((a_position.x / u_viewSize.x) * 2.0 - 1.0, 1.0 - (a_position.y / u_viewSize.y) * 2.0);
	gl_Position = vec4(clip, 0.0, 1.0);
	v_texCoord = a_texCoord;
	v_color = a_color;
	v_textureIndex = a_textureIndex;
	v_textureLayer = a_textureLayer;
}";
	}

	private static function buildMultiSamplerFragmentShader(textureCount:Int):String
	{
		var lines = [
			"#ifdef GL_ES",
			"precision mediump float;",
			"#endif",
			"varying vec2 v_texCoord;",
			"varying vec4 v_color;",
			"varying float v_textureIndex;",
			"uniform float u_maskMode;"
		];

		for (index in 0...textureCount)
		{
			lines.push("uniform sampler2D u_texture" + index + ";");
			lines.push("uniform float u_texture" + index + "Pma;");
		}

		lines.push("vec4 sampleTexture(vec2 uv) {");
		lines.push("	float index = floor(v_textureIndex + 0.5);");
		for (index in 0...textureCount)
		{
			var prefix = index == 0 ? "	if" : "	else if";
			lines.push(prefix + " (index < " + (index + 0.5) + ") {");
			lines.push("		vec4 texColor = texture2D(u_texture" + index + ", uv);");
			lines.push("		texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texture" + index + "Pma);");
			lines.push("		return texColor;");
			lines.push("	}");
		}
		lines.push("	return vec4(1.0);");
		lines.push("}");
		lines.push("void main() {");
		lines.push("	vec4 outputColor = sampleTexture(v_texCoord) * v_color;");
		lines.push("	if (u_maskMode > 0.5 && outputColor.a <= 0.001) discard;");
		lines.push("	gl_FragColor = outputColor;");
		lines.push("}");

		return lines.join("\n");
	}

	private function buildMultiArrayVertexShader():String
	{
		return switch (arrayShaderFlavor)
		{
			case ARRAY_SHADER_FLAVOR_GLES3:
				"#version 300 es\n"
				+ "precision mediump float;\n"
				+ "in vec2 a_position;\n"
				+ "in vec2 a_texCoord;\n"
				+ "in vec4 a_color;\n"
				+ "in float a_textureIndex;\n"
				+ "in float a_textureLayer;\n"
				+ "uniform vec2 u_viewSize;\n"
				+ "out vec2 v_texCoord;\n"
				+ "out vec4 v_color;\n"
				+ "flat out int v_textureIndex;\n"
				+ "flat out int v_textureLayer;\n"
				+ "void main() {\n"
				+ "	vec2 clip = vec2((a_position.x / u_viewSize.x) * 2.0 - 1.0, 1.0 - (a_position.y / u_viewSize.y) * 2.0);\n"
				+ "	gl_Position = vec4(clip, 0.0, 1.0);\n"
				+ "	v_texCoord = a_texCoord;\n"
				+ "	v_color = a_color;\n"
				+ "	v_textureIndex = int(a_textureIndex + 0.5);\n"
				+ "	v_textureLayer = int(a_textureLayer + 0.5);\n"
				+ "}";

			case ARRAY_SHADER_FLAVOR_GL3:
				"#version 130\n"
				+ "in vec2 a_position;\n"
				+ "in vec2 a_texCoord;\n"
				+ "in vec4 a_color;\n"
				+ "in float a_textureIndex;\n"
				+ "in float a_textureLayer;\n"
				+ "uniform vec2 u_viewSize;\n"
				+ "out vec2 v_texCoord;\n"
				+ "out vec4 v_color;\n"
				+ "flat out int v_textureIndex;\n"
				+ "flat out int v_textureLayer;\n"
				+ "void main() {\n"
				+ "	vec2 clip = vec2((a_position.x / u_viewSize.x) * 2.0 - 1.0, 1.0 - (a_position.y / u_viewSize.y) * 2.0);\n"
				+ "	gl_Position = vec4(clip, 0.0, 1.0);\n"
				+ "	v_texCoord = a_texCoord;\n"
				+ "	v_color = a_color;\n"
				+ "	v_textureIndex = int(a_textureIndex + 0.5);\n"
				+ "	v_textureLayer = int(a_textureLayer + 0.5);\n"
				+ "}";

			default:
				buildDualSelectorVertexShader();
		}
	}

	private function buildMultiArrayFragmentShader(textureCount:Int):String
	{
		var isModern = arrayShaderFlavor == ARRAY_SHADER_FLAVOR_GLES3 || arrayShaderFlavor == ARRAY_SHADER_FLAVOR_GL3;
		var lines = switch (arrayShaderFlavor)
		{
			case ARRAY_SHADER_FLAVOR_GLES3:
				[
					"#version 300 es",
					"precision mediump float;",
					"in vec2 v_texCoord;",
					"in vec4 v_color;",
					"flat in int v_textureIndex;",
					"flat in int v_textureLayer;",
					"uniform float u_maskMode;",
					"out vec4 fragColor;"
				];
			case ARRAY_SHADER_FLAVOR_GL3:
				[
					"#version 130",
					"in vec2 v_texCoord;",
					"in vec4 v_color;",
					"flat in int v_textureIndex;",
					"flat in int v_textureLayer;",
					"uniform float u_maskMode;",
					"out vec4 fragColor;"
				];
			default:
				[
					"#extension GL_EXT_texture_array : require",
					"#ifdef GL_ES",
					"#ifdef GL_FRAGMENT_PRECISION_HIGH",
					"precision highp float;",
					"#else",
					"precision mediump float;",
					"#endif",
					"#endif",
					"varying vec2 v_texCoord;",
					"varying vec4 v_color;",
					"varying float v_textureIndex;",
					"varying float v_textureLayer;",
					"uniform float u_maskMode;"
				];
		};

		for (index in 0...textureCount)
		{
			lines.push((arrayShaderFlavor == ARRAY_SHADER_FLAVOR_GLES3
				? "uniform highp sampler2DArray u_textureArray"
				: "uniform sampler2DArray u_textureArray") + index + ";");
			lines.push("uniform float u_textureArray" + index + "Pma;");
		}

		lines.push("vec4 sampleTexture(vec2 uv) {");
		lines.push("	float index = " + (isModern ? "float(v_textureIndex);" : "floor(v_textureIndex + 0.5);"));
		lines.push("	float layer = " + (isModern ? "float(v_textureLayer);" : "floor(v_textureLayer + 0.5);"));
		for (index in 0...textureCount)
		{
			var prefix = index == 0 ? "	if" : "	else if";
			lines.push(prefix + " (index < " + (index + 0.5) + ") {");
			var sampleCall = isModern
				? "texture(u_textureArray" + index + ", vec3(uv, layer))"
				: "texture2DArray(u_textureArray" + index + ", vec3(uv, layer))";
			lines.push("		vec4 texColor = " + sampleCall + ";");
			lines.push("		texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_textureArray" + index + "Pma);");
			lines.push("		return texColor;");
			lines.push("	}");
		}
		lines.push("	return vec4(1.0);");
		lines.push("}");
		lines.push("void main() {");
		lines.push("	vec4 outputColor = sampleTexture(v_texCoord) * v_color;");
		lines.push("	if (u_maskMode > 0.5 && outputColor.a <= 0.001) discard;");
		lines.push((isModern ? "	fragColor" : "	gl_FragColor") + " = outputColor;");
		lines.push("}");

		return lines.join("\n");
	}

	private inline function sampleTexture2D(samplerName:String, uvExpression:String):String
	{
		return switch (arrayShaderFlavor)
		{
			case ARRAY_SHADER_FLAVOR_GLES3, ARRAY_SHADER_FLAVOR_GL3: "texture(" + samplerName + ", " + uvExpression + ")";
			default: "texture2D(" + samplerName + ", " + uvExpression + ")";
		};
	}

	private inline function particleMultiSamplerSelectorExpression():String
	{
		return switch (arrayShaderFlavor)
		{
			case ARRAY_SHADER_FLAVOR_GLES3, ARRAY_SHADER_FLAVOR_GL3: "v_textureIndex";
			default: "int(floor(v_textureIndex + 0.5))";
		};
	}

	private inline function particleMultiSamplerOutputAssignment(colorExpression:String):String
	{
		return switch (arrayShaderFlavor)
		{
			case ARRAY_SHADER_FLAVOR_GLES3, ARRAY_SHADER_FLAVOR_GL3: "fragColor = " + colorExpression + ";";
			default: "gl_FragColor = " + colorExpression + ";";
		};
	}

	private function buildShaderMaterialVertexShader(mode:TextureBatchMode, effect:ShaderEffect, format:VertexDataFormat):String
	{
		var vertexHookSource = effect != null ? effect.getVertexSource() : null;
		return switch (mode)
		{
			case TextureBatchMode.MULTI_SAMPLER:
				buildShaderMaterialLegacyVertexShader(true, vertexHookSource, format);

			case TextureBatchMode.TEXTURE_ARRAY:
				buildShaderMaterialArrayVertexShader(vertexHookSource, format);

			default:
				buildShaderMaterialLegacyVertexShader(false, vertexHookSource, format);
		}
	}

	private static function buildShaderMaterialLegacyVertexShader(hasSelector:Bool, vertexHookSource:Null<String>, format:VertexDataFormat):String
	{
		var lines = [
			"attribute vec2 a_position;",
			"attribute vec2 a_texCoord;",
			"attribute vec4 a_color;"
		];
		appendCustomShaderMaterialAttributeDeclarations(lines, format, false);

		if (hasSelector)
		{
			lines.push("attribute float a_textureIndex;");
		}

		lines.push("uniform vec2 u_viewSize;");
		lines.push("varying vec2 v_texCoord;");
		lines.push("varying vec4 v_color;");
		lines.push("varying float v_textureIndex;");
		lines.push(resolveShaderMaterialVertexHookSource(vertexHookSource));
		lines.push("void main() {");
		lines.push("	vec2 position = a_position;");
		lines.push("	vec2 texCoord = a_texCoord;");
		lines.push("	vec4 color = a_color;");
		lines.push("	float textureIndex = " + (hasSelector ? "a_textureIndex;" : "0.0;"));
		lines.push("	graphaxeEffectVertex(position, texCoord, color, textureIndex);");
		lines.push("	vec2 clip = vec2((position.x / u_viewSize.x) * 2.0 - 1.0, 1.0 - (position.y / u_viewSize.y) * 2.0);");
		lines.push("	gl_Position = vec4(clip, 0.0, 1.0);");
		lines.push("	v_texCoord = texCoord;");
		lines.push("	v_color = color;");
		lines.push("	v_textureIndex = textureIndex;");
		lines.push("}");
		return lines.join("\n");
	}

	private function buildShaderMaterialArrayVertexShader(vertexHookSource:Null<String>, format:VertexDataFormat):String
	{
		var customDeclarations = buildCustomShaderMaterialAttributeDeclarations(format, true);
		return switch (arrayShaderFlavor)
		{
			case ARRAY_SHADER_FLAVOR_GLES3:
				"#version 300 es\n"
				+ "precision mediump float;\n"
				+ "in vec2 a_position;\n"
				+ "in vec2 a_texCoord;\n"
				+ "in vec4 a_color;\n"
				+ customDeclarations
				+ "in float a_textureIndex;\n"
				+ "uniform vec2 u_viewSize;\n"
				+ "out vec2 v_texCoord;\n"
				+ "out vec4 v_color;\n"
				+ "flat out int v_textureIndex;\n"
				+ resolveShaderMaterialVertexHookSource(vertexHookSource) + "\n"
				+ "void main() {\n"
				+ "	vec2 position = a_position;\n"
				+ "	vec2 texCoord = a_texCoord;\n"
				+ "	vec4 color = a_color;\n"
				+ "	float textureIndex = a_textureIndex;\n"
				+ "	graphaxeEffectVertex(position, texCoord, color, textureIndex);\n"
				+ "	vec2 clip = vec2((position.x / u_viewSize.x) * 2.0 - 1.0, 1.0 - (position.y / u_viewSize.y) * 2.0);\n"
				+ "	gl_Position = vec4(clip, 0.0, 1.0);\n"
				+ "	v_texCoord = texCoord;\n"
				+ "	v_color = color;\n"
				+ "	v_textureIndex = int(textureIndex + 0.5);\n"
				+ "}";

			case ARRAY_SHADER_FLAVOR_GL3:
				"#version 130\n"
				+ "in vec2 a_position;\n"
				+ "in vec2 a_texCoord;\n"
				+ "in vec4 a_color;\n"
				+ customDeclarations
				+ "in float a_textureIndex;\n"
				+ "uniform vec2 u_viewSize;\n"
				+ "out vec2 v_texCoord;\n"
				+ "out vec4 v_color;\n"
				+ "flat out int v_textureIndex;\n"
				+ resolveShaderMaterialVertexHookSource(vertexHookSource) + "\n"
				+ "void main() {\n"
				+ "	vec2 position = a_position;\n"
				+ "	vec2 texCoord = a_texCoord;\n"
				+ "	vec4 color = a_color;\n"
				+ "	float textureIndex = a_textureIndex;\n"
				+ "	graphaxeEffectVertex(position, texCoord, color, textureIndex);\n"
				+ "	vec2 clip = vec2((position.x / u_viewSize.x) * 2.0 - 1.0, 1.0 - (position.y / u_viewSize.y) * 2.0);\n"
				+ "	gl_Position = vec4(clip, 0.0, 1.0);\n"
				+ "	v_texCoord = texCoord;\n"
				+ "	v_color = color;\n"
				+ "	v_textureIndex = int(textureIndex + 0.5);\n"
				+ "}";

			default:
				buildShaderMaterialLegacyVertexShader(true, vertexHookSource, format);
		}
	}

	private function buildShaderMaterialSingleFragmentShader(effectSource:String):String
	{
		var declarations = [
			"varying vec2 v_texCoord;",
			"varying vec4 v_color;",
			"varying float v_textureIndex;",
			"uniform sampler2D u_texture;",
			"uniform float u_texturePma;",
			"uniform float u_vertexColorPma;",
			"uniform float u_maskMode;"
		];
		var sampleFunction = [
			"vec4 graphaxeSamplePrimaryTexture(vec2 uv, float textureIndex) {",
			"	vec4 texColor = texture2D(u_texture, uv);",
			"	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);",
			"	return texColor;",
			"}"
		];
		return buildShaderMaterialFragmentShader("#ifdef GL_ES\nprecision mediump float;\n#endif", declarations, effectSource, sampleFunction,
			"float textureIndex = v_textureIndex;", "gl_FragColor = outputColor;");
	}

	private function buildShaderMaterialMultiSamplerFragmentShader(textureCount:Int, effectSource:String):String
	{
		var declarations = [
			"#ifdef GL_ES",
			"precision mediump float;",
			"#endif",
			"varying vec2 v_texCoord;",
			"varying vec4 v_color;",
			"varying float v_textureIndex;",
			"uniform float u_vertexColorPma;",
			"uniform float u_maskMode;"
		];

		for (index in 0...textureCount)
		{
			declarations.push("uniform sampler2D u_texture" + index + ";");
			declarations.push("uniform float u_texture" + index + "Pma;");
		}

		var sampleFunction = [
			"vec4 graphaxeSamplePrimaryTexture(vec2 uv, float textureIndex) {",
			"	float resolvedIndex = floor(textureIndex + 0.5);"
		];
		for (index in 0...textureCount)
		{
			var prefix = index == 0 ? "	if" : "	else if";
			sampleFunction.push(prefix + " (resolvedIndex < " + (index + 0.5) + ") {");
			sampleFunction.push("		vec4 texColor = texture2D(u_texture" + index + ", uv);");
			sampleFunction.push("		texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texture" + index + "Pma);");
			sampleFunction.push("		return texColor;");
			sampleFunction.push("	}");
		}
		sampleFunction.push("	return vec4(1.0);");
		sampleFunction.push("}");

		return buildShaderMaterialFragmentShader("", declarations, effectSource, sampleFunction, "float textureIndex = floor(v_textureIndex + 0.5);",
			"gl_FragColor = outputColor;");
	}

	private function buildShaderMaterialTextureArrayFragmentShader(effectSource:String):String
	{
		return switch (arrayShaderFlavor)
		{
			case ARRAY_SHADER_FLAVOR_GLES3:
				buildShaderMaterialFragmentShader("#version 300 es\nprecision mediump float;", [
					"in vec2 v_texCoord;",
					"in vec4 v_color;",
					"flat in int v_textureIndex;",
					"uniform highp sampler2DArray u_textureArray;",
					"uniform float u_texturePma;",
					"uniform float u_vertexColorPma;",
					"uniform float u_maskMode;",
					"out vec4 fragColor;"
				], effectSource, [
					"vec4 graphaxeSamplePrimaryTexture(vec2 uv, float textureIndex) {",
					"	vec4 texColor = texture(u_textureArray, vec3(uv, float(int(textureIndex + 0.5))));",
					"	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);",
					"	return texColor;",
					"}"
				], "float textureIndex = float(v_textureIndex);", "fragColor = outputColor;");

			case ARRAY_SHADER_FLAVOR_GL3:
				buildShaderMaterialFragmentShader("#version 130", [
					"in vec2 v_texCoord;",
					"in vec4 v_color;",
					"flat in int v_textureIndex;",
					"uniform sampler2DArray u_textureArray;",
					"uniform float u_texturePma;",
					"uniform float u_vertexColorPma;",
					"uniform float u_maskMode;",
					"out vec4 fragColor;"
				], effectSource, [
					"vec4 graphaxeSamplePrimaryTexture(vec2 uv, float textureIndex) {",
					"	vec4 texColor = texture(u_textureArray, vec3(uv, float(int(textureIndex + 0.5))));",
					"	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);",
					"	return texColor;",
					"}"
				], "float textureIndex = float(v_textureIndex);", "fragColor = outputColor;");

			default:
				buildShaderMaterialFragmentShader("#extension GL_EXT_texture_array : require\n#ifdef GL_ES\nprecision mediump float;\n#endif", [
					"varying vec2 v_texCoord;",
					"varying vec4 v_color;",
					"varying float v_textureIndex;",
					"uniform sampler2DArray u_textureArray;",
					"uniform float u_texturePma;",
					"uniform float u_vertexColorPma;",
					"uniform float u_maskMode;"
				], effectSource, [
					"vec4 graphaxeSamplePrimaryTexture(vec2 uv, float textureIndex) {",
					"	vec4 texColor = texture2DArray(u_textureArray, vec3(uv, floor(textureIndex + 0.5)));",
					"	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);",
					"	return texColor;",
					"}"
				], "float textureIndex = floor(v_textureIndex + 0.5);", "gl_FragColor = outputColor;");
		}
	}

	private static function buildShaderMaterialFragmentShader(header:String, declarations:Array<String>, effectSource:String, sampleFunction:Array<String>,
			textureIndexLine:String, outputLine:String):String
	{
		var lines = [];
		if (header != null && header.length > 0) lines.push(header);
		for (declaration in declarations)
		{
			lines.push(declaration);
		}
		for (line in sampleFunction)
		{
			lines.push(line);
		}
		lines.push(resolveShaderMaterialFragmentHookSource(effectSource));
		lines.push("void main() {");
		lines.push("	" + textureIndexLine);
		lines.push("	vec4 sampledColor = graphaxeSamplePrimaryTexture(v_texCoord, textureIndex);");
		lines.push("	vec4 vertexColor = v_color;");
		lines.push("	vertexColor.rgb = mix(vertexColor.rgb * vertexColor.a, vertexColor.rgb, u_vertexColorPma);");
		lines.push("	vec4 outputColor = graphaxeEffectFragment(v_texCoord, vertexColor, sampledColor, textureIndex);");
		lines.push("	if (u_maskMode > 0.5 && outputColor.a <= 0.001) discard;");
		lines.push("	" + outputLine);
		lines.push("}");
		return lines.join("\n");
	}

	private static inline function resolveShaderMaterialFragmentHookSource(effectSource:Null<String>):String
	{
		return effectSource != null && effectSource.length > 0
			? effectSource
			: "vec4 graphaxeEffectFragment(vec2 texCoord, vec4 vertexColor, vec4 sampledColor, float textureIndex) { return sampledColor * vertexColor; }";
	}

	private static inline function resolveShaderMaterialVertexHookSource(vertexHookSource:Null<String>):String
	{
		return vertexHookSource != null && vertexHookSource.length > 0
			? vertexHookSource
			: "void graphaxeEffectVertex(inout vec2 position, inout vec2 texCoord, inout vec4 color, inout float textureIndex) {}";
	}

	private static function buildCustomShaderMaterialAttributeDeclarations(format:VertexDataFormat, useInKeyword:Bool):String
	{
		var lines = [];
		appendCustomShaderMaterialAttributeDeclarations(lines, format, useInKeyword);
		return lines.length > 0 ? lines.join("\n") + "\n" : "";
	}

	private static function appendCustomShaderMaterialAttributeDeclarations(lines:Array<String>, format:VertexDataFormat, useInKeyword:Bool):Void
	{
		var resolvedFormat = format != null ? format : VertexDataFormat.STANDARD;
		var prefix = useInKeyword ? "in " : "attribute ";
		for (attribute in resolvedFormat.attributes)
		{
			if (attribute == null || isStandardVertexAttribute(attribute.name)) continue;
			lines.push(prefix + resolveShaderAttributeType(attribute.size) + " " + attribute.getShaderAttributeName() + ";");
		}
	}

	private static inline function isStandardVertexAttribute(name:String):Bool
	{
		return name == VertexDataFormat.ATTRIBUTE_POSITION
			|| name == VertexDataFormat.ATTRIBUTE_TEX_COORDS
			|| name == VertexDataFormat.ATTRIBUTE_COLOR;
	}

	private static function resolveShaderAttributeType(size:Int):String
	{
		return switch (size)
		{
			case 1: "float";
			case 2: "vec2";
			case 3: "vec3";
			case 4: "vec4";
			default: throw new NotSupportedError("Unsupported shader vertex attribute size: " + size);
		};
	}

	private function buildDistanceFieldSingleFragmentShader(mode:String, multiChannel:Bool):String
	{
		var lines = [
			"#ifdef GL_ES",
			"#ifdef GL_FRAGMENT_PRECISION_HIGH",
			"precision highp float;",
			"#else",
			"precision mediump float;",
			"#endif",
			"#endif",
			"varying vec2 v_texCoord;",
			"varying vec4 v_color;",
			"uniform sampler2D u_texture;",
			"uniform float u_texturePma;",
			"uniform float u_maskMode;",
			"uniform float u_dfThreshold;",
			"uniform float u_dfSoftness;",
			"uniform float u_dfScale;",
			"uniform float u_dfAlpha;",
			"uniform float u_dfOuterThreshold;",
			"uniform float u_dfOuterAlphaStart;",
			"uniform float u_dfOuterAlphaEnd;",
			"uniform vec3 u_dfOuterColor;",
			"uniform vec2 u_dfShadowOffset;"
		];

		appendDistanceFieldDecode(lines, multiChannel);
		lines.push("float sampleDistance(vec2 uv) {");
		lines.push("	vec4 texColor = texture2D(u_texture, uv);");
		lines.push("	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);");
		lines.push("	return decodeDistance(texColor);");
		lines.push("}");
		appendDistanceFieldMain(lines, mode, "sampleDistance(v_texCoord)", "sampleDistance(v_texCoord - u_dfShadowOffset)");
		return lines.join("\n");
	}

	private function buildDistanceFieldMultiSamplerFragmentShader(textureCount:Int, mode:String, multiChannel:Bool):String
	{
		var lines = [
			"#ifdef GL_ES",
			"#ifdef GL_FRAGMENT_PRECISION_HIGH",
			"precision highp float;",
			"#else",
			"precision mediump float;",
			"#endif",
			"#endif",
			"varying vec2 v_texCoord;",
			"varying vec4 v_color;",
			"varying float v_textureIndex;",
			"uniform float u_maskMode;",
			"uniform float u_dfThreshold;",
			"uniform float u_dfSoftness;",
			"uniform float u_dfScale;",
			"uniform float u_dfAlpha;",
			"uniform float u_dfOuterThreshold;",
			"uniform float u_dfOuterAlphaStart;",
			"uniform float u_dfOuterAlphaEnd;",
			"uniform vec3 u_dfOuterColor;",
			"uniform vec2 u_dfShadowOffset;"
		];

		for (index in 0...textureCount)
		{
			lines.push("uniform sampler2D u_texture" + index + ";");
			lines.push("uniform float u_texture" + index + "Pma;");
		}

		appendDistanceFieldDecode(lines, multiChannel);
		lines.push("float sampleDistance(vec2 uv) {");
		lines.push("	float index = floor(v_textureIndex + 0.5);");
		for (index in 0...textureCount)
		{
			var prefix = index == 0 ? "	if" : "	else if";
			lines.push(prefix + " (index < " + (index + 0.5) + ") {");
			lines.push("		vec4 texColor = texture2D(u_texture" + index + ", uv);");
			lines.push("		texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texture" + index + "Pma);");
			lines.push("		return decodeDistance(texColor);");
			lines.push("	}");
		}
		lines.push("	return 0.0;");
		lines.push("}");
		appendDistanceFieldMain(lines, mode, "sampleDistance(v_texCoord)", "sampleDistance(v_texCoord - u_dfShadowOffset)");
		return lines.join("\n");
	}

	private function buildArrayVertexShader():String
	{
		return switch (arrayShaderFlavor)
		{
			case ARRAY_SHADER_FLAVOR_GLES3:
				"#version 300 es\n"
				+ "precision mediump float;\n"
				+ "in vec2 a_position;\n"
				+ "in vec2 a_texCoord;\n"
				+ "in vec4 a_color;\n"
				+ "in float a_textureIndex;\n"
				+ "uniform vec2 u_viewSize;\n"
				+ "out vec2 v_texCoord;\n"
				+ "out vec4 v_color;\n"
				+ "flat out int v_textureIndex;\n"
				+ "void main() {\n"
				+ "	vec2 clip = vec2((a_position.x / u_viewSize.x) * 2.0 - 1.0, 1.0 - (a_position.y / u_viewSize.y) * 2.0);\n"
				+ "	gl_Position = vec4(clip, 0.0, 1.0);\n"
				+ "	v_texCoord = a_texCoord;\n"
				+ "	v_color = a_color;\n"
				+ "	v_textureIndex = int(a_textureIndex + 0.5);\n"
				+ "}";

			case ARRAY_SHADER_FLAVOR_GL3:
				"#version 130\n"
				+ "in vec2 a_position;\n"
				+ "in vec2 a_texCoord;\n"
				+ "in vec4 a_color;\n"
				+ "in float a_textureIndex;\n"
				+ "uniform vec2 u_viewSize;\n"
				+ "out vec2 v_texCoord;\n"
				+ "out vec4 v_color;\n"
				+ "flat out int v_textureIndex;\n"
				+ "void main() {\n"
				+ "	vec2 clip = vec2((a_position.x / u_viewSize.x) * 2.0 - 1.0, 1.0 - (a_position.y / u_viewSize.y) * 2.0);\n"
				+ "	gl_Position = vec4(clip, 0.0, 1.0);\n"
				+ "	v_texCoord = a_texCoord;\n"
				+ "	v_color = a_color;\n"
				+ "	v_textureIndex = int(a_textureIndex + 0.5);\n"
				+ "}";

			default:
				buildSelectorVertexShader();
		}
	}

	private function buildTextureArrayFragmentShader():String
	{
		return switch (arrayShaderFlavor)
		{
			case ARRAY_SHADER_FLAVOR_GLES3:
				"#version 300 es\n"
				+ "precision mediump float;\n"
				+ "in vec2 v_texCoord;\n"
				+ "in vec4 v_color;\n"
				+ "flat in int v_textureIndex;\n"
				+ "uniform highp sampler2DArray u_textureArray;\n"
				+ "uniform float u_texturePma;\n"
				+ "uniform float u_maskMode;\n"
				+ "out vec4 fragColor;\n"
				+ "void main() {\n"
				+ "	vec4 texColor = texture(u_textureArray, vec3(v_texCoord, float(v_textureIndex)));\n"
				+ "	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);\n"
				+ "	vec4 outputColor = texColor * v_color;\n"
				+ "	if (u_maskMode > 0.5 && outputColor.a <= 0.001) discard;\n"
				+ "	fragColor = outputColor;\n"
				+ "}";

			case ARRAY_SHADER_FLAVOR_GL3:
				"#version 130\n"
				+ "in vec2 v_texCoord;\n"
				+ "in vec4 v_color;\n"
				+ "flat in int v_textureIndex;\n"
				+ "uniform sampler2DArray u_textureArray;\n"
				+ "uniform float u_texturePma;\n"
				+ "uniform float u_maskMode;\n"
				+ "out vec4 fragColor;\n"
				+ "void main() {\n"
				+ "	vec4 texColor = texture(u_textureArray, vec3(v_texCoord, float(v_textureIndex)));\n"
				+ "	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);\n"
				+ "	vec4 outputColor = texColor * v_color;\n"
				+ "	if (u_maskMode > 0.5 && outputColor.a <= 0.001) discard;\n"
				+ "	fragColor = outputColor;\n"
				+ "}";

			default:
				"#extension GL_EXT_texture_array : require\n"
				+ "#ifdef GL_ES\n"
				+ "precision mediump float;\n"
				+ "#endif\n"
				+ "varying vec2 v_texCoord;\n"
				+ "varying vec4 v_color;\n"
				+ "varying float v_textureIndex;\n"
				+ "uniform sampler2DArray u_textureArray;\n"
				+ "uniform float u_texturePma;\n"
				+ "uniform float u_maskMode;\n"
				+ "void main() {\n"
				+ "	vec4 texColor = texture2DArray(u_textureArray, vec3(v_texCoord, floor(v_textureIndex + 0.5)));\n"
				+ "	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);\n"
				+ "	vec4 outputColor = texColor * v_color;\n"
				+ "	if (u_maskMode > 0.5 && outputColor.a <= 0.001) discard;\n"
				+ "	gl_FragColor = outputColor;\n"
				+ "}";
		}
	}

	private function buildParticleVertexShader():String
	{
		return switch (arrayShaderFlavor)
		{
			case ARRAY_SHADER_FLAVOR_GLES3:
				"#version 300 es\n"
				+ "in vec2 a_positionUnit;\n"
				+ "in vec2 a_texCoordUnit;\n"
				+ "in vec4 a_particleBasis;\n"
				+ "in vec4 a_particleTranslateSelector;\n"
				+ "in vec4 a_particleLocalRect;\n"
				+ "in vec4 a_particleUvRect;\n"
				+ "in vec4 a_particleColor;\n"
				+ "uniform vec2 u_viewSize;\n"
				+ "out vec2 v_texCoord;\n"
				+ "out vec4 v_color;\n"
				+ "void main() {\n"
				+ "	vec2 localPosition = a_particleLocalRect.xy + a_positionUnit * a_particleLocalRect.zw;\n"
				+ "	float stageX = a_particleBasis.x * localPosition.x + a_particleBasis.z * localPosition.y + a_particleTranslateSelector.x;\n"
				+ "	float stageY = a_particleBasis.y * localPosition.x + a_particleBasis.w * localPosition.y + a_particleTranslateSelector.y;\n"
				+ "	vec2 clip = vec2((stageX / u_viewSize.x) * 2.0 - 1.0, 1.0 - (stageY / u_viewSize.y) * 2.0);\n"
				+ "	gl_Position = vec4(clip, 0.0, 1.0);\n"
				+ "	v_texCoord = a_particleUvRect.xy + a_texCoordUnit * a_particleUvRect.zw;\n"
				+ "	v_color = a_particleColor;\n"
				+ "}";

			case ARRAY_SHADER_FLAVOR_GL3:
				"#version 130\n"
				+ "in vec2 a_positionUnit;\n"
				+ "in vec2 a_texCoordUnit;\n"
				+ "in vec4 a_particleBasis;\n"
				+ "in vec4 a_particleTranslateSelector;\n"
				+ "in vec4 a_particleLocalRect;\n"
				+ "in vec4 a_particleUvRect;\n"
				+ "in vec4 a_particleColor;\n"
				+ "uniform vec2 u_viewSize;\n"
				+ "out vec2 v_texCoord;\n"
				+ "out vec4 v_color;\n"
				+ "void main() {\n"
				+ "	vec2 localPosition = a_particleLocalRect.xy + a_positionUnit * a_particleLocalRect.zw;\n"
				+ "	float stageX = a_particleBasis.x * localPosition.x + a_particleBasis.z * localPosition.y + a_particleTranslateSelector.x;\n"
				+ "	float stageY = a_particleBasis.y * localPosition.x + a_particleBasis.w * localPosition.y + a_particleTranslateSelector.y;\n"
				+ "	vec2 clip = vec2((stageX / u_viewSize.x) * 2.0 - 1.0, 1.0 - (stageY / u_viewSize.y) * 2.0);\n"
				+ "	gl_Position = vec4(clip, 0.0, 1.0);\n"
				+ "	v_texCoord = a_particleUvRect.xy + a_texCoordUnit * a_particleUvRect.zw;\n"
				+ "	v_color = a_particleColor;\n"
				+ "}";

			default:
				"#ifdef GL_ES\n"
				+ "precision mediump float;\n"
				+ "#endif\n"
				+ "attribute vec2 a_positionUnit;\n"
				+ "attribute vec2 a_texCoordUnit;\n"
				+ "attribute vec4 a_particleBasis;\n"
				+ "attribute vec4 a_particleTranslateSelector;\n"
				+ "attribute vec4 a_particleLocalRect;\n"
				+ "attribute vec4 a_particleUvRect;\n"
				+ "attribute vec4 a_particleColor;\n"
				+ "uniform vec2 u_viewSize;\n"
				+ "varying vec2 v_texCoord;\n"
				+ "varying vec4 v_color;\n"
				+ "void main() {\n"
				+ "	vec2 localPosition = a_particleLocalRect.xy + a_positionUnit * a_particleLocalRect.zw;\n"
				+ "	float stageX = a_particleBasis.x * localPosition.x + a_particleBasis.z * localPosition.y + a_particleTranslateSelector.x;\n"
				+ "	float stageY = a_particleBasis.y * localPosition.x + a_particleBasis.w * localPosition.y + a_particleTranslateSelector.y;\n"
				+ "	vec2 clip = vec2((stageX / u_viewSize.x) * 2.0 - 1.0, 1.0 - (stageY / u_viewSize.y) * 2.0);\n"
				+ "	gl_Position = vec4(clip, 0.0, 1.0);\n"
				+ "	v_texCoord = a_particleUvRect.xy + a_texCoordUnit * a_particleUvRect.zw;\n"
				+ "	v_color = a_particleColor;\n"
				+ "}";
		}
	}

	private function buildParticleFragmentShader():String
	{
		return switch (arrayShaderFlavor)
		{
			case ARRAY_SHADER_FLAVOR_GLES3:
				"#version 300 es\n"
				+ "precision mediump float;\n"
				+ "in vec2 v_texCoord;\n"
				+ "in vec4 v_color;\n"
				+ "uniform sampler2D u_texture;\n"
				+ "uniform float u_texturePma;\n"
				+ "uniform float u_maskMode;\n"
				+ "out vec4 fragColor;\n"
				+ "void main() {\n"
				+ "	vec4 texColor = texture(u_texture, v_texCoord);\n"
				+ "	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);\n"
				+ "	vec4 outputColor = texColor * v_color;\n"
				+ "	if (u_maskMode > 0.5 && outputColor.a <= 0.001) discard;\n"
				+ "	fragColor = outputColor;\n"
				+ "}";

			case ARRAY_SHADER_FLAVOR_GL3:
				"#version 130\n"
				+ "in vec2 v_texCoord;\n"
				+ "in vec4 v_color;\n"
				+ "uniform sampler2D u_texture;\n"
				+ "uniform float u_texturePma;\n"
				+ "uniform float u_maskMode;\n"
				+ "out vec4 fragColor;\n"
				+ "void main() {\n"
				+ "	vec4 texColor = texture(u_texture, v_texCoord);\n"
				+ "	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);\n"
				+ "	vec4 outputColor = texColor * v_color;\n"
				+ "	if (u_maskMode > 0.5 && outputColor.a <= 0.001) discard;\n"
				+ "	fragColor = outputColor;\n"
				+ "}";

			default:
				"#ifdef GL_ES\n"
				+ "precision mediump float;\n"
				+ "#endif\n"
				+ "varying vec2 v_texCoord;\n"
				+ "varying vec4 v_color;\n"
				+ "uniform sampler2D u_texture;\n"
				+ "uniform float u_texturePma;\n"
				+ "uniform float u_maskMode;\n"
				+ "void main() {\n"
				+ "	vec4 texColor = texture2D(u_texture, v_texCoord);\n"
				+ "	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);\n"
				+ "	vec4 outputColor = texColor * v_color;\n"
				+ "	if (u_maskMode > 0.5 && outputColor.a <= 0.001) discard;\n"
				+ "	gl_FragColor = outputColor;\n"
				+ "}";
		}
	}

	private function buildParticleMultiSamplerVertexShader():String
	{
		return switch (arrayShaderFlavor)
		{
			case ARRAY_SHADER_FLAVOR_GLES3:
				"#version 300 es\n"
				+ "in vec2 a_positionUnit;\n"
				+ "in vec2 a_texCoordUnit;\n"
				+ "in vec4 a_particleBasis;\n"
				+ "in vec4 a_particleTranslateSelector;\n"
				+ "in vec4 a_particleLocalRect;\n"
				+ "in vec4 a_particleUvRect;\n"
				+ "in vec4 a_particleColor;\n"
				+ "uniform vec2 u_viewSize;\n"
				+ "out vec2 v_texCoord;\n"
				+ "out vec4 v_color;\n"
				+ "flat out int v_textureIndex;\n"
				+ "void main() {\n"
				+ "	vec2 localPosition = a_particleLocalRect.xy + a_positionUnit * a_particleLocalRect.zw;\n"
				+ "	float stageX = a_particleBasis.x * localPosition.x + a_particleBasis.z * localPosition.y + a_particleTranslateSelector.x;\n"
				+ "	float stageY = a_particleBasis.y * localPosition.x + a_particleBasis.w * localPosition.y + a_particleTranslateSelector.y;\n"
				+ "	vec2 clip = vec2((stageX / u_viewSize.x) * 2.0 - 1.0, 1.0 - (stageY / u_viewSize.y) * 2.0);\n"
				+ "	gl_Position = vec4(clip, 0.0, 1.0);\n"
				+ "	v_texCoord = a_particleUvRect.xy + a_texCoordUnit * a_particleUvRect.zw;\n"
				+ "	v_color = a_particleColor;\n"
				+ "	v_textureIndex = int(a_particleTranslateSelector.z + 0.5);\n"
				+ "}";

			case ARRAY_SHADER_FLAVOR_GL3:
				"#version 130\n"
				+ "in vec2 a_positionUnit;\n"
				+ "in vec2 a_texCoordUnit;\n"
				+ "in vec4 a_particleBasis;\n"
				+ "in vec4 a_particleTranslateSelector;\n"
				+ "in vec4 a_particleLocalRect;\n"
				+ "in vec4 a_particleUvRect;\n"
				+ "in vec4 a_particleColor;\n"
				+ "uniform vec2 u_viewSize;\n"
				+ "out vec2 v_texCoord;\n"
				+ "out vec4 v_color;\n"
				+ "flat out int v_textureIndex;\n"
				+ "void main() {\n"
				+ "	vec2 localPosition = a_particleLocalRect.xy + a_positionUnit * a_particleLocalRect.zw;\n"
				+ "	float stageX = a_particleBasis.x * localPosition.x + a_particleBasis.z * localPosition.y + a_particleTranslateSelector.x;\n"
				+ "	float stageY = a_particleBasis.y * localPosition.x + a_particleBasis.w * localPosition.y + a_particleTranslateSelector.y;\n"
				+ "	vec2 clip = vec2((stageX / u_viewSize.x) * 2.0 - 1.0, 1.0 - (stageY / u_viewSize.y) * 2.0);\n"
				+ "	gl_Position = vec4(clip, 0.0, 1.0);\n"
				+ "	v_texCoord = a_particleUvRect.xy + a_texCoordUnit * a_particleUvRect.zw;\n"
				+ "	v_color = a_particleColor;\n"
				+ "	v_textureIndex = int(a_particleTranslateSelector.z + 0.5);\n"
				+ "}";

			default:
				"#ifdef GL_ES\n"
				+ "precision mediump float;\n"
				+ "#endif\n"
				+ "attribute vec2 a_positionUnit;\n"
				+ "attribute vec2 a_texCoordUnit;\n"
				+ "attribute vec4 a_particleBasis;\n"
				+ "attribute vec4 a_particleTranslateSelector;\n"
				+ "attribute vec4 a_particleLocalRect;\n"
				+ "attribute vec4 a_particleUvRect;\n"
				+ "attribute vec4 a_particleColor;\n"
				+ "uniform vec2 u_viewSize;\n"
				+ "varying vec2 v_texCoord;\n"
				+ "varying vec4 v_color;\n"
				+ "varying float v_textureIndex;\n"
				+ "void main() {\n"
				+ "	vec2 localPosition = a_particleLocalRect.xy + a_positionUnit * a_particleLocalRect.zw;\n"
				+ "	float stageX = a_particleBasis.x * localPosition.x + a_particleBasis.z * localPosition.y + a_particleTranslateSelector.x;\n"
				+ "	float stageY = a_particleBasis.y * localPosition.x + a_particleBasis.w * localPosition.y + a_particleTranslateSelector.y;\n"
				+ "	vec2 clip = vec2((stageX / u_viewSize.x) * 2.0 - 1.0, 1.0 - (stageY / u_viewSize.y) * 2.0);\n"
				+ "	gl_Position = vec4(clip, 0.0, 1.0);\n"
				+ "	v_texCoord = a_particleUvRect.xy + a_texCoordUnit * a_particleUvRect.zw;\n"
				+ "	v_color = a_particleColor;\n"
				+ "	v_textureIndex = a_particleTranslateSelector.z;\n"
				+ "}";
		}
	}

	private function buildParticleMultiSamplerFragmentShader(textureCount:Int):String
	{
		var lines = switch (arrayShaderFlavor)
		{
			case ARRAY_SHADER_FLAVOR_GLES3:
				[
					"#version 300 es",
					"precision mediump float;",
					"in vec2 v_texCoord;",
					"in vec4 v_color;",
					"flat in int v_textureIndex;",
					"uniform float u_maskMode;",
					"out vec4 fragColor;"
				];

			case ARRAY_SHADER_FLAVOR_GL3:
				[
					"#version 130",
					"in vec2 v_texCoord;",
					"in vec4 v_color;",
					"flat in int v_textureIndex;",
					"uniform float u_maskMode;",
					"out vec4 fragColor;"
				];

			default:
				[
					"#ifdef GL_ES",
					"precision mediump float;",
					"#endif",
					"varying vec2 v_texCoord;",
					"varying vec4 v_color;",
					"varying float v_textureIndex;",
					"uniform float u_maskMode;"
				];
		};

		for (index in 0...textureCount)
		{
			lines.push("uniform sampler2D u_texture" + index + ";");
			lines.push("uniform float u_texture" + index + "Pma;");
		}

		lines.push("vec4 sampleParticleTexture(int index, vec2 uv) {");
		for (index in 0...textureCount)
		{
			var condition = index == 0 ? "if" : "else if";
			lines.push(condition + " (index == " + index + ") {");
			lines.push("	vec4 texColor = " + sampleTexture2D("u_texture" + index, "uv") + ";");
			lines.push("	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texture" + index + "Pma);");
			lines.push("	return texColor;");
			lines.push("}");
		}
		lines.push("return vec4(0.0);");
		lines.push("}");
		lines.push("void main() {");
		lines.push("	int textureIndex = " + particleMultiSamplerSelectorExpression() + ";");
		lines.push("	vec4 texColor = sampleParticleTexture(textureIndex, v_texCoord);");
		lines.push("	vec4 outputColor = texColor * v_color;");
		lines.push("	if (u_maskMode > 0.5 && outputColor.a <= 0.001) discard;");
		lines.push(particleMultiSamplerOutputAssignment("outputColor"));
		lines.push("}");
		return lines.join("\n");
	}

	private function buildParticleArrayVertexShader():String
	{
		return switch (arrayShaderFlavor)
		{
			case ARRAY_SHADER_FLAVOR_GLES3:
				"#version 300 es\n"
				+ "in vec2 a_positionUnit;\n"
				+ "in vec2 a_texCoordUnit;\n"
				+ "in vec4 a_particleBasis;\n"
				+ "in vec4 a_particleTranslateSelector;\n"
				+ "in vec4 a_particleLocalRect;\n"
				+ "in vec4 a_particleUvRect;\n"
				+ "in vec4 a_particleColor;\n"
				+ "uniform vec2 u_viewSize;\n"
				+ "out vec2 v_texCoord;\n"
				+ "out vec4 v_color;\n"
				+ "flat out int v_textureIndex;\n"
				+ "void main() {\n"
				+ "	vec2 localPosition = a_particleLocalRect.xy + a_positionUnit * a_particleLocalRect.zw;\n"
				+ "	float stageX = a_particleBasis.x * localPosition.x + a_particleBasis.z * localPosition.y + a_particleTranslateSelector.x;\n"
				+ "	float stageY = a_particleBasis.y * localPosition.x + a_particleBasis.w * localPosition.y + a_particleTranslateSelector.y;\n"
				+ "	vec2 clip = vec2((stageX / u_viewSize.x) * 2.0 - 1.0, 1.0 - (stageY / u_viewSize.y) * 2.0);\n"
				+ "	gl_Position = vec4(clip, 0.0, 1.0);\n"
				+ "	v_texCoord = a_particleUvRect.xy + a_texCoordUnit * a_particleUvRect.zw;\n"
				+ "	v_color = a_particleColor;\n"
				+ "	v_textureIndex = int(a_particleTranslateSelector.w + 0.5);\n"
				+ "}";

			case ARRAY_SHADER_FLAVOR_GL3:
				"#version 130\n"
				+ "in vec2 a_positionUnit;\n"
				+ "in vec2 a_texCoordUnit;\n"
				+ "in vec4 a_particleBasis;\n"
				+ "in vec4 a_particleTranslateSelector;\n"
				+ "in vec4 a_particleLocalRect;\n"
				+ "in vec4 a_particleUvRect;\n"
				+ "in vec4 a_particleColor;\n"
				+ "uniform vec2 u_viewSize;\n"
				+ "out vec2 v_texCoord;\n"
				+ "out vec4 v_color;\n"
				+ "flat out int v_textureIndex;\n"
				+ "void main() {\n"
				+ "	vec2 localPosition = a_particleLocalRect.xy + a_positionUnit * a_particleLocalRect.zw;\n"
				+ "	float stageX = a_particleBasis.x * localPosition.x + a_particleBasis.z * localPosition.y + a_particleTranslateSelector.x;\n"
				+ "	float stageY = a_particleBasis.y * localPosition.x + a_particleBasis.w * localPosition.y + a_particleTranslateSelector.y;\n"
				+ "	vec2 clip = vec2((stageX / u_viewSize.x) * 2.0 - 1.0, 1.0 - (stageY / u_viewSize.y) * 2.0);\n"
				+ "	gl_Position = vec4(clip, 0.0, 1.0);\n"
				+ "	v_texCoord = a_particleUvRect.xy + a_texCoordUnit * a_particleUvRect.zw;\n"
				+ "	v_color = a_particleColor;\n"
				+ "	v_textureIndex = int(a_particleTranslateSelector.w + 0.5);\n"
				+ "}";

			default:
				"#extension GL_EXT_texture_array : require\n"
				+ "#ifdef GL_ES\n"
				+ "precision mediump float;\n"
				+ "#endif\n"
				+ "attribute vec2 a_positionUnit;\n"
				+ "attribute vec2 a_texCoordUnit;\n"
				+ "attribute vec4 a_particleBasis;\n"
				+ "attribute vec4 a_particleTranslateSelector;\n"
				+ "attribute vec4 a_particleLocalRect;\n"
				+ "attribute vec4 a_particleUvRect;\n"
				+ "attribute vec4 a_particleColor;\n"
				+ "uniform vec2 u_viewSize;\n"
				+ "varying vec2 v_texCoord;\n"
				+ "varying vec4 v_color;\n"
				+ "varying float v_textureIndex;\n"
				+ "void main() {\n"
				+ "	vec2 localPosition = a_particleLocalRect.xy + a_positionUnit * a_particleLocalRect.zw;\n"
				+ "	float stageX = a_particleBasis.x * localPosition.x + a_particleBasis.z * localPosition.y + a_particleTranslateSelector.x;\n"
				+ "	float stageY = a_particleBasis.y * localPosition.x + a_particleBasis.w * localPosition.y + a_particleTranslateSelector.y;\n"
				+ "	vec2 clip = vec2((stageX / u_viewSize.x) * 2.0 - 1.0, 1.0 - (stageY / u_viewSize.y) * 2.0);\n"
				+ "	gl_Position = vec4(clip, 0.0, 1.0);\n"
				+ "	v_texCoord = a_particleUvRect.xy + a_texCoordUnit * a_particleUvRect.zw;\n"
				+ "	v_color = a_particleColor;\n"
				+ "	v_textureIndex = a_particleTranslateSelector.w;\n"
				+ "}";
		}
	}

	private function buildParticleArrayFragmentShader():String
	{
		return switch (arrayShaderFlavor)
		{
			case ARRAY_SHADER_FLAVOR_GLES3:
				"#version 300 es\n"
				+ "precision mediump float;\n"
				+ "in vec2 v_texCoord;\n"
				+ "in vec4 v_color;\n"
				+ "flat in int v_textureIndex;\n"
				+ "uniform highp sampler2DArray u_textureArray;\n"
				+ "uniform float u_texturePma;\n"
				+ "uniform float u_maskMode;\n"
				+ "out vec4 fragColor;\n"
				+ "void main() {\n"
				+ "	vec4 texColor = texture(u_textureArray, vec3(v_texCoord, float(v_textureIndex)));\n"
				+ "	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);\n"
				+ "	vec4 outputColor = texColor * v_color;\n"
				+ "	if (u_maskMode > 0.5 && outputColor.a <= 0.001) discard;\n"
				+ "	fragColor = outputColor;\n"
				+ "}";

			case ARRAY_SHADER_FLAVOR_GL3:
				"#version 130\n"
				+ "in vec2 v_texCoord;\n"
				+ "in vec4 v_color;\n"
				+ "flat in int v_textureIndex;\n"
				+ "uniform sampler2DArray u_textureArray;\n"
				+ "uniform float u_texturePma;\n"
				+ "uniform float u_maskMode;\n"
				+ "out vec4 fragColor;\n"
				+ "void main() {\n"
				+ "	vec4 texColor = texture(u_textureArray, vec3(v_texCoord, float(v_textureIndex)));\n"
				+ "	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);\n"
				+ "	vec4 outputColor = texColor * v_color;\n"
				+ "	if (u_maskMode > 0.5 && outputColor.a <= 0.001) discard;\n"
				+ "	fragColor = outputColor;\n"
				+ "}";

			default:
				"#extension GL_EXT_texture_array : require\n"
				+ "#ifdef GL_ES\n"
				+ "precision mediump float;\n"
				+ "#endif\n"
				+ "varying vec2 v_texCoord;\n"
				+ "varying vec4 v_color;\n"
				+ "varying float v_textureIndex;\n"
				+ "uniform sampler2DArray u_textureArray;\n"
				+ "uniform float u_texturePma;\n"
				+ "uniform float u_maskMode;\n"
				+ "void main() {\n"
				+ "	vec4 texColor = texture2DArray(u_textureArray, vec3(v_texCoord, floor(v_textureIndex + 0.5)));\n"
				+ "	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);\n"
				+ "	vec4 outputColor = texColor * v_color;\n"
				+ "	if (u_maskMode > 0.5 && outputColor.a <= 0.001) discard;\n"
				+ "	gl_FragColor = outputColor;\n"
				+ "}";
		}
	}

	private function buildDistanceFieldTextureArrayFragmentShader(mode:String, multiChannel:Bool):String
	{
		return switch (arrayShaderFlavor)
		{
			case ARRAY_SHADER_FLAVOR_GLES3:
				buildDistanceFieldArrayFragmentShaderBody(mode, multiChannel, "#version 300 es\n#ifdef GL_FRAGMENT_PRECISION_HIGH\nprecision highp float;\n#else\nprecision mediump float;\n#endif\n", "in vec2 v_texCoord;\n"
					+ "in vec4 v_color;\n"
					+ "flat in int v_textureIndex;\n"
					+ "uniform highp sampler2DArray u_textureArray;\n"
					+ "uniform float u_texturePma;\n"
					+ "uniform float u_maskMode;\n"
					+ "uniform float u_dfThreshold;\n"
					+ "uniform float u_dfSoftness;\n"
					+ "uniform float u_dfScale;\n"
					+ "uniform float u_dfAlpha;\n"
					+ "uniform float u_dfOuterThreshold;\n"
					+ "uniform float u_dfOuterAlphaStart;\n"
					+ "uniform float u_dfOuterAlphaEnd;\n"
					+ "uniform vec3 u_dfOuterColor;\n"
					+ "uniform vec2 u_dfShadowOffset;\n", "out vec4 fragColor;\n",
					"vec4 texColor = texture(u_textureArray, vec3(uv, float(v_textureIndex)));", "fragColor = outputColor;");

			case ARRAY_SHADER_FLAVOR_GL3:
				buildDistanceFieldArrayFragmentShaderBody(mode, multiChannel, "#version 130\n", "in vec2 v_texCoord;\n"
					+ "in vec4 v_color;\n"
					+ "flat in int v_textureIndex;\n"
					+ "uniform sampler2DArray u_textureArray;\n"
					+ "uniform float u_texturePma;\n"
					+ "uniform float u_maskMode;\n"
					+ "uniform float u_dfThreshold;\n"
					+ "uniform float u_dfSoftness;\n"
					+ "uniform float u_dfScale;\n"
					+ "uniform float u_dfAlpha;\n"
					+ "uniform float u_dfOuterThreshold;\n"
					+ "uniform float u_dfOuterAlphaStart;\n"
					+ "uniform float u_dfOuterAlphaEnd;\n"
					+ "uniform vec3 u_dfOuterColor;\n"
					+ "uniform vec2 u_dfShadowOffset;\n", "out vec4 fragColor;\n",
					"vec4 texColor = texture(u_textureArray, vec3(uv, float(v_textureIndex)));", "fragColor = outputColor;");

			default:
				buildDistanceFieldArrayFragmentShaderBody(mode, multiChannel, "#extension GL_EXT_texture_array : require\n#ifdef GL_ES\n#ifdef GL_FRAGMENT_PRECISION_HIGH\nprecision highp float;\n#else\nprecision mediump float;\n#endif\n#endif\n",
					"varying vec2 v_texCoord;\n"
					+ "varying vec4 v_color;\n"
					+ "varying float v_textureIndex;\n"
					+ "uniform sampler2DArray u_textureArray;\n"
					+ "uniform float u_texturePma;\n"
					+ "uniform float u_maskMode;\n"
					+ "uniform float u_dfThreshold;\n"
					+ "uniform float u_dfSoftness;\n"
					+ "uniform float u_dfScale;\n"
					+ "uniform float u_dfAlpha;\n"
					+ "uniform float u_dfOuterThreshold;\n"
					+ "uniform float u_dfOuterAlphaStart;\n"
					+ "uniform float u_dfOuterAlphaEnd;\n"
					+ "uniform vec3 u_dfOuterColor;\n"
					+ "uniform vec2 u_dfShadowOffset;\n", "",
					"vec4 texColor = texture2DArray(u_textureArray, vec3(uv, floor(v_textureIndex + 0.5)));", "gl_FragColor = outputColor;");
		}
	}

	private function buildDistanceFieldArrayFragmentShaderBody(mode:String, multiChannel:Bool, header:String, declarations:String, outputDeclaration:String,
			textureSampleLine:String, outputLine:String):String
	{
		var lines = [header + declarations + outputDeclaration];
		appendDistanceFieldDecode(lines, multiChannel);
		lines.push("float sampleDistance(vec2 uv) {");
		lines.push("	" + textureSampleLine);
		lines.push("	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);");
		lines.push("	return decodeDistance(texColor);");
		lines.push("}");
		appendDistanceFieldMain(lines, mode, "sampleDistance(v_texCoord)", "sampleDistance(v_texCoord - u_dfShadowOffset)", outputLine);
		return lines.join("\n");
	}

	private function appendDistanceFieldDecode(lines:Array<String>, multiChannel:Bool):Void
	{
		if (multiChannel)
		{
			lines.push("float median3(vec3 value) {");
			lines.push("	return max(min(value.r, value.g), min(max(value.r, value.g), value.b));");
			lines.push("}");
		}

		lines.push("float decodeDistance(vec4 texColor) {");
		lines.push(multiChannel ? "	return median3(texColor.rgb);" : "	return texColor.r;");
		lines.push("}");
	}

	private function appendDistanceFieldMain(lines:Array<String>, mode:String, distanceSample:String, shadowDistanceSample:String, outputLine:String = "gl_FragColor = outputColor;"):Void
	{
		var isBasicMode = mode == SDFMaterial.MODE_BASIC;
		var isShadowMode = mode == SDFMaterial.MODE_SHADOW;

		lines.push("void main() {");
		lines.push("	float softness = max(u_dfSoftness / max(u_dfScale, 0.0001), 0.0001);");
		lines.push("	float thresholdMin = clamp(u_dfThreshold - softness, 0.0, 1.0);");
		lines.push("	float thresholdMax = clamp(u_dfThreshold + softness, 0.0, 1.0);");
		lines.push("	float distanceValue = " + distanceSample + ";");
		lines.push("	float innerMask = smoothstep(thresholdMin, thresholdMax, distanceValue);");
		lines.push("	vec4 outputColor = v_color * (innerMask * u_dfAlpha);");

		if (!isBasicMode)
		{
			lines.push("	float outerThresholdMin = clamp(u_dfOuterThreshold - softness, 0.0, 1.0);");
			lines.push("	float outerThresholdMax = clamp(u_dfOuterThreshold + softness, 0.0, 1.0);");
			lines.push("	float outerDistance = " + (isShadowMode ? shadowDistanceSample : "distanceValue") + ";");
			lines.push("	float outerMask = clamp(smoothstep(outerThresholdMin, outerThresholdMax, outerDistance) - innerMask, 0.0, 1.0);");
			lines.push("	float outerGradientEnd = " + (isShadowMode
				? "clamp(u_dfThreshold + (u_dfThreshold - u_dfOuterThreshold), 0.0, 1.0);"
				: "thresholdMin;"));
			lines.push("	float outerRampMax = max(outerGradientEnd, outerThresholdMin + 0.0001);");
			lines.push("	float outerGradient = smoothstep(outerThresholdMin, outerRampMax, outerDistance);");
			lines.push("	float outerAlpha = mix(u_dfOuterAlphaEnd, u_dfOuterAlphaStart, outerGradient) * outerMask * v_color.a;");
			lines.push("	outputColor += vec4(u_dfOuterColor * outerAlpha, outerAlpha);");
		}

		lines.push("	if (u_maskMode > 0.5 && outputColor.a <= 0.001) discard;");
		lines.push("	" + outputLine);
		lines.push("}");
	}

	private function resolveContextBackendInfo():Void
	{
		contextVersionSummary = safeGetContextString(GL.VERSION);
		contextRendererSummary = safeGetContextString(GL.RENDERER);
		contextShaderVersionSummary = safeGetContextString(GL.SHADING_LANGUAGE_VERSION);
		detectedGLProfile = detectGLProfile();

		arrayShaderFlavor = switch (detectedGLProfile)
		{
			case GLProfile.WEBGL2, GLProfile.OPENGLES3: ARRAY_SHADER_FLAVOR_GLES3;
			case GLProfile.OPENGL3: ARRAY_SHADER_FLAVOR_GL3;
			default: ARRAY_SHADER_FLAVOR_LEGACY;
		}

		contextProfileSummary = detectedGLProfile.getLabel();
	}

	private function resolveBlockUploadSupport():Void
	{
		copyImageSupported=false;
		#if (lime_cffi && !macro && (cpp || neko || hl) && !html5)
		var copyVersion=~/^\s*(\d+)\.(\d+)/;
		var copyCore=copyVersion.match(contextVersionSummary) && (Std.parseInt(copyVersion.matched(1))>4
			|| (Std.parseInt(copyVersion.matched(1))==4 && Std.parseInt(copyVersion.matched(2))>=3));
		copyImageSupported=copyCore || hasSupportedExtension("GL_ARB_copy_image");
		#end
		var desktopCore42 = false;
		immutableTextureStorageSupported = switch (detectedGLProfile)
		{
			case GLProfile.WEBGL2, GLProfile.OPENGLES3: true;
			case GLProfile.OPENGL3, GLProfile.OPENGL_LEGACY_EXT:
				var version = ~/^\s*(\d+)\.(\d+)/;
				var core = version.match(contextVersionSummary) && (Std.parseInt(version.matched(1)) > 4
					|| (Std.parseInt(version.matched(1)) == 4 && Std.parseInt(version.matched(2)) >= 2));
				desktopCore42 = core;
				core || hasSupportedExtension("GL_ARB_texture_storage") || hasSupportedExtension("ARB_texture_storage");
			case _: false;
		};
		// Cache outside upload selection and draw loops. WebGL extensions must be enabled first.
		blockUploadBC7Supported = desktopCore42 || enableExtensionSet(["EXT_texture_compression_bptc", "GL_EXT_texture_compression_bptc",
			"ARB_texture_compression_bptc", "GL_ARB_texture_compression_bptc"]);
		blockUploadASTCSupported = enableExtensionSet(["WEBGL_compressed_texture_astc", "WEBKIT_WEBGL_compressed_texture_astc",
			"KHR_texture_compression_astc_ldr", "GL_KHR_texture_compression_astc_ldr", "OES_texture_compression_astc", "GL_OES_texture_compression_astc"]);
	}

	private function resolveBlendEquationSupport():Void
	{
		blendMinEquation = GL.MIN;
		blendMaxEquation = GL.MAX;
		blendMinMaxSupported = switch (detectedGLProfile)
		{
			case GLProfile.WEBGL2, GLProfile.OPENGLES3, GLProfile.OPENGL3, GLProfile.OPENGL_LEGACY_EXT: true;
			default: hasSupportedExtension("EXT_blend_minmax") || hasSupportedExtension("GL_EXT_blend_minmax");
		};

		if (!blendMinMaxSupported) return;

		var extension:Dynamic = null;
		try
		{
			extension = GL.getExtension("EXT_blend_minmax");
			if (extension == null) extension = GL.getExtension("GL_EXT_blend_minmax");
		}
		catch (_:Dynamic) {}

		if (extension == null) return;

		var minValue:Dynamic = Reflect.field(extension, "MIN_EXT");
		var maxValue:Dynamic = Reflect.field(extension, "MAX_EXT");
		if (Std.isOfType(minValue, Int)) blendMinEquation = cast minValue;
		if (Std.isOfType(maxValue, Int)) blendMaxEquation = cast maxValue;
	}

	private function resolveMSAARenderTargetSupport():Void
	{
		msaaRenderTargetsSupported = switch (detectedGLProfile)
		{
			case GLProfile.WEBGL2, GLProfile.OPENGLES3, GLProfile.OPENGL3: true;
			default: false;
		};

		if (!msaaRenderTargetsSupported)
		{
			maxMsaaSamples = 1;
			return;
		}

		try
		{
			var value:Dynamic = GL.getParameter(GL.MAX_SAMPLES);
			maxMsaaSamples = Std.isOfType(value, Int) ? cast value : Std.int(value);
		}
		catch (_:Dynamic)
		{
			maxMsaaSamples = 1;
		}

		if (maxMsaaSamples < 2)
		{
			msaaRenderTargetsSupported = false;
			maxMsaaSamples = 1;
		}
	}

	private function configureShaderMaterialAttributes(programHandle:ShaderMaterialProgramHandle, format:VertexDataFormat, withSelector:Bool = false):Void
	{
		try
		{
			configureShaderMaterialAttributeLayout(programHandle, format);
			if (withSelector) configureSelectorAttributes(programHandle);
		}
		catch (error:Dynamic)
		{
			recoverVertexAttributeSetup();
			throw error;
		}
	}

	private function configureShaderMaterialAttributeLayout(programHandle:ShaderMaterialProgramHandle, format:VertexDataFormat):Void
	{
		bindVertexBuffer(uploadedVertexBuffer != null ? uploadedVertexBuffer : vertexBuffer);
		disableActiveCustomVertexAttributes();

		var resolvedFormat = format != null ? format : VertexDataFormat.STANDARD;
		var stride = resolvedFormat.stride * Float32Array.BYTES_PER_ELEMENT;
		var positionAttribute = resolvedFormat.requireAttribute(VertexDataFormat.ATTRIBUTE_POSITION);
		var texCoordAttribute = resolvedFormat.requireAttribute(VertexDataFormat.ATTRIBUTE_TEX_COORDS);
		var colorAttribute = resolvedFormat.requireAttribute(VertexDataFormat.ATTRIBUTE_COLOR);

		if (programHandle.positionLocation >= 0)
		{
			GL.enableVertexAttribArray(programHandle.positionLocation);
			GL.vertexAttribPointer(programHandle.positionLocation, positionAttribute.size, GL.FLOAT, false, stride,
				positionAttribute.offset * Float32Array.BYTES_PER_ELEMENT);
		}
		if (programHandle.texCoordLocation >= 0)
		{
			GL.enableVertexAttribArray(programHandle.texCoordLocation);
			GL.vertexAttribPointer(programHandle.texCoordLocation, texCoordAttribute.size, GL.FLOAT, false, stride,
				texCoordAttribute.offset * Float32Array.BYTES_PER_ELEMENT);
		}
		if (programHandle.colorLocation >= 0)
		{
			GL.enableVertexAttribArray(programHandle.colorLocation);
			GL.vertexAttribPointer(programHandle.colorLocation, colorAttribute.size, GL.FLOAT, false, stride,
				colorAttribute.offset * Float32Array.BYTES_PER_ELEMENT);
		}

		for (attribute in resolvedFormat.attributes)
		{
			if (attribute == null || isStandardVertexAttribute(attribute.name)) continue;

			var location = getCachedShaderMaterialAttributeLocation(programHandle, attribute.getShaderAttributeName());
			if (location < 0) continue;

			configureCustomVertexAttribute(location, attribute.size, stride, attribute.offset * Float32Array.BYTES_PER_ELEMENT);
		}
	}

	private inline function configureCustomVertexAttribute(location:Int, size:Int, stride:Int, offset:Int):Void
	{
		// Track before either GL operation: pointer setup can throw after enabling.
		activeCustomVertexAttributeLocations.push(location);
		GL.enableVertexAttribArray(location);
		GL.vertexAttribPointer(location, size, GL.FLOAT, false, stride, offset);
	}

	private function recoverVertexAttributeSetup():Void
	{
		activeVertexBuffer = null;
		try disableActiveCustomVertexAttributes() catch (_:Dynamic) {}
		try restoreMainProgram() catch (_:Dynamic) {}
	}

	private function recoverDrawSubmissionFailure():Void
	{
		if (captureRetainedFrame)
		{
			// Recorded geometry is not proof that its draw was submitted. Never
			// publish a failed capture or keep its partially recorded buffers.
			captureRetainedSupported = false;
			try clearRetainedBatches() catch (_:Dynamic) {}
		}
		recoverVertexAttributeSetup();
	}

	private inline function drawIndexedGeometry(indexCount:Int):Void
	{
		try GL.drawElements(GL.TRIANGLES, indexCount, GL.UNSIGNED_SHORT, 0)
		catch (error:Dynamic)
		{
			recoverDrawSubmissionFailure();
			throw error;
		}
		// What comes next isn't this batch's
		geometryStream = null;
	}

	private inline function drawUnitQuadGeometry():Void
	{
		try GL.drawArrays(GL.TRIANGLE_FAN, 0, 4)
		catch (error:Dynamic)
		{
			recoverDrawSubmissionFailure();
			throw error;
		}
	}

	private inline function disableActiveCustomVertexAttributes():Void
	{
		for (location in activeCustomVertexAttributeLocations)
		{
			if (location >= 0) GL.disableVertexAttribArray(location);
		}
		activeCustomVertexAttributeLocations.resize(0);
	}

	private function detectGLProfile():GLProfile
	{
		var lowerVersion = contextVersionSummary.toLowerCase();
		if (lowerVersion.indexOf("webgl 2") >= 0) return GLProfile.WEBGL2;
		if (lowerVersion.indexOf("webgl") >= 0) return GLProfile.WEBGL1;
		if (lowerVersion.indexOf("opengl es 3") >= 0) return GLProfile.OPENGLES3;
		if (lowerVersion.indexOf("opengl es 2") >= 0) return GLProfile.OPENGLES2;
		if (lowerVersion.indexOf("opengl es 1") >= 0) return GLProfile.UNKNOWN;

		var major = parseLeadingMajorVersion(contextVersionSummary);
		if (major >= 3) return GLProfile.OPENGL3;
		if (major > 0) return GLProfile.OPENGL_LEGACY_EXT;

		return GLProfile.UNKNOWN;
	}

	private function resolveGraphicsProfileInfo():Void
	{
		detectedGraphicsProfile = detectGraphicsProfile();
		resolvedGraphicsProfile = resolveGraphicsProfilePolicy(detectedGraphicsProfile);
		graphicsProfileDecision = "resolved " + resolvedGraphicsProfile.getLabel() + " | detected " + detectedGraphicsProfile.getLabel();
		if (requestedGraphicsProfile != GraphicsProfile.AUTO)
		{
			graphicsProfileDecision += " | requested " + requestedGraphicsProfile.getLabel();
			if (resolvedGraphicsProfile != requestedGraphicsProfile)
			{
				graphicsProfileDecision += allowGraphicsProfileFallback ? " | fallback" : " | strict";
			}
		}
		graphicsProfileDecision += " | backend " + detectedGLProfile.getLabel();
		if (contextRendererSummary != "")
		{
			graphicsProfileDecision += " | " + contextRendererSummary;
		}
		if (contextVersionSummary != "")
		{
			graphicsProfileDecision += " | version " + contextVersionSummary;
		}
	}

	private function detectGraphicsProfile():GraphicsProfile
	{
		return switch (detectedGLProfile)
		{
			case GLProfile.UNKNOWN:
				GraphicsProfile.BASELINE_CONSTRAINED;

			case GLProfile.WEBGL1, GLProfile.OPENGLES2:
				GraphicsProfile.BASELINE;

			case GLProfile.OPENGL_LEGACY_EXT:
				validatedTextureArraysSupported ? GraphicsProfile.resolveValidatedStandardTier(reportedTextureSlots) : GraphicsProfile.BASELINE;

			case GLProfile.WEBGL2, GLProfile.OPENGLES3, GLProfile.OPENGL3:
				validatedTextureArraysSupported ? GraphicsProfile.resolveValidatedStandardTier(reportedTextureSlots) : GraphicsProfile.STANDARD_CONSTRAINED;

			default:
				GraphicsProfile.BASELINE_CONSTRAINED;
		}
	}

	private function resolveGraphicsProfilePolicy(detected:GraphicsProfile):GraphicsProfile
	{
		if (requestedGraphicsProfile == GraphicsProfile.AUTO || requestedGraphicsProfile == null)
		{
			return detected;
		}

		if (detected.canSatisfy(requestedGraphicsProfile))
		{
			return requestedGraphicsProfile;
		}

		if (!allowGraphicsProfileFallback)
		{
			throw new RenderError("Requested graphics profile " + requestedGraphicsProfile.getLabel() + " is incompatible with detected profile " + detected.getLabel() + ".");
		}

		return detected;
	}

	private function queryReportedTextureSlots():Int
	{
		var reported = 1;
		try
		{
			reported = cast GL.getParameter(GL.MAX_TEXTURE_IMAGE_UNITS);
		}
		catch (_:Dynamic)
		{
			reported = 1;
		}

		if (reported < 1) reported = 1;
		return reported;
	}

	private function queryMaxTextureSize():Int
	{
		var reported = 1;
		try
		{
			reported = cast GL.getParameter(GL.MAX_TEXTURE_SIZE);
		}
		catch (_:Dynamic)
		{
			reported = 1;
		}

		if (reported < 1) reported = 1;
		return reported;
	}

	private function resolveMaxBatchTextureSlots():Int
	{
		var reported = reportedTextureSlots;
		profileTextureSlotCap = resolvedGraphicsProfile.getTextureSlotCap();
		if (reported > profileTextureSlotCap) reported = profileTextureSlotCap;
		return reported;
	}

	private function resolveTextureArraySupport():Bool
	{
		validatedTextureArraySupportReason = "checking";
		if (!detectedGLProfile.supportsTextureArrays())
		{
			validatedTextureArraySupportReason = "disabled: backend " + detectedGLProfile.getLabel() + " does not expose texture arrays";
			return false;
		}

		if (reportedTextureSlots <= 0)
		{
			validatedTextureArraySupportReason = "disabled: no fragment texture units";
			return false;
		}

		try
		{
			var layerCount:Dynamic = GL.getParameter(GL.MAX_ARRAY_TEXTURE_LAYERS);
			if (layerCount == null || Std.int(layerCount) <= 0)
			{
				validatedTextureArraySupportReason = "disabled: MAX_ARRAY_TEXTURE_LAYERS unavailable";
				return false;
			}

			if (!supportsArrayShaderFlavor())
			{
				validatedTextureArraySupportReason = "disabled: requires WebGL2 / GLES3 / OpenGL3 / texture-array extension";
				return false;
			}

			var programHandle = getArrayProgram();
			if (programHandle == null)
			{
				if (validatedTextureArraySupportReason == "checking") validatedTextureArraySupportReason = "disabled: array shader unavailable";
				return false;
			}

			if (!validateTextureArrayRendering(programHandle))
			{
				if (validatedTextureArraySupportReason == "checking") validatedTextureArraySupportReason = "disabled: texture-array smoke test failed";
				return false;
			}

			validatedTextureArraySupportReason = "enabled: validated | " + getArrayShaderFlavorName() + " | layers " + Std.int(layerCount);
			return true;
		}
		catch (error:Dynamic)
		{
			validatedTextureArraySupportReason = "disabled: " + Std.string(error);
			return false;
		}
	}

	private function updateTextureArrayPolicyReason():Void
	{
		if (!validatedTextureArraysSupported)
		{
			textureArraySupportReason = validatedTextureArraySupportReason;
			return;
		}

		if (!resolvedGraphicsProfile.supportsTextureArrays())
		{
			textureArraySupportReason = "disabled: profile " + resolvedGraphicsProfile.getLabel() + " does not enable texture arrays";
			return;
		}

		textureArraySupportReason = validatedTextureArraySupportReason;
	}

	private function resolveParticleInstancingSupport():Bool
	{
		particleInstancingExtension = null;

		switch (detectedGLProfile)
		{
			case GLProfile.WEBGL2, GLProfile.OPENGLES3, GLProfile.OPENGL3:
				return true;

			default:
				return resolveParticleInstancingExtensionSupport();
		}
	}

	private function resolveParticleInstancingExtensionSupport():Bool
	{
		var extensionNames = [
			"ANGLE_instanced_arrays",
			"EXT_instanced_arrays",
			"ARB_instanced_arrays",
			"GL_ARB_instanced_arrays",
			"GL_EXT_instanced_arrays",
			"NV_instanced_arrays"
		];

		for (name in extensionNames)
		{
			if (!hasSupportedExtension(name)) continue;
			try
			{
				var extension:Dynamic = GL.getExtension(name);
				#if js
				if (hasParticleInstancingExtensionMethods(extension))
				{
					particleInstancingExtension = extension;
					return true;
				}
				#else
				particleInstancingExtension = extension;
				return true;
				#end
			}
			catch (_:Dynamic) {}

			#if !js
			return true;
			#end
		}

		return false;
	}

	private function hasParticleInstancingExtensionMethods(extension:Dynamic):Bool
	{
		if (extension == null) return false;
		return (Reflect.isFunction(Reflect.field(extension, "drawArraysInstancedANGLE"))
			&& Reflect.isFunction(Reflect.field(extension, "vertexAttribDivisorANGLE")))
			|| (Reflect.isFunction(Reflect.field(extension, "drawArraysInstancedEXT"))
				&& Reflect.isFunction(Reflect.field(extension, "vertexAttribDivisorEXT")))
			|| (Reflect.isFunction(Reflect.field(extension, "drawArraysInstanced"))
				&& Reflect.isFunction(Reflect.field(extension, "vertexAttribDivisor")));
	}

	private function glDrawArraysInstancedCompat(mode:Int, first:Int, count:Int, instanceCount:Int):Void
	{
		#if js
		if (particleInstancingExtension != null)
		{
			var drawArraysInstanced:Dynamic = Reflect.field(particleInstancingExtension, "drawArraysInstancedANGLE");
			if (!Reflect.isFunction(drawArraysInstanced))
			{
				drawArraysInstanced = Reflect.field(particleInstancingExtension, "drawArraysInstancedEXT");
			}
			if (!Reflect.isFunction(drawArraysInstanced))
			{
				drawArraysInstanced = Reflect.field(particleInstancingExtension, "drawArraysInstanced");
			}
			if (Reflect.isFunction(drawArraysInstanced))
			{
				Reflect.callMethod(particleInstancingExtension, drawArraysInstanced, [mode, first, count, instanceCount]);
				return;
			}
		}
		#end

		GL.drawArraysInstanced(mode, first, count, instanceCount);
	}

	private function glVertexAttribDivisorCompat(location:Int, divisor:Int):Void
	{
		#if js
		if (particleInstancingExtension != null)
		{
			var vertexAttribDivisor:Dynamic = Reflect.field(particleInstancingExtension, "vertexAttribDivisorANGLE");
			if (!Reflect.isFunction(vertexAttribDivisor))
			{
				vertexAttribDivisor = Reflect.field(particleInstancingExtension, "vertexAttribDivisorEXT");
			}
			if (!Reflect.isFunction(vertexAttribDivisor))
			{
				vertexAttribDivisor = Reflect.field(particleInstancingExtension, "vertexAttribDivisor");
			}
			if (Reflect.isFunction(vertexAttribDivisor))
			{
				Reflect.callMethod(particleInstancingExtension, vertexAttribDivisor, [location, divisor]);
				return;
			}
		}
		#end

		GL.vertexAttribDivisor(location, divisor);
	}

	private function validateTextureArrayRendering(programHandle:MeshProgramHandle):Bool
	{
		var arrayTexture:GLTexture = null;
		var arrayFramebuffer:GLFramebuffer = null;
		var colorTexture:GLTexture = null;
		var framebuffer:GLFramebuffer = null;
		var vertexTestBuffer:GLBuffer = null;
		var selectorTestBuffer:GLBuffer = null;
		var indexTestBuffer:GLBuffer = null;
		var state = new TextureArrayProbeState(this, programHandle);
		var vertexArray:GLVertexArrayObject = null;
		var succeeded = false;
		var validationAbort = "__graphaxe_array_validation_abort__";
		var arrayLayerDiagnostic:String = null;

		try
		{
			inline function abortValidation(reason:String):Void
			{
				validatedTextureArraySupportReason = reason;
				throw validationAbort;
			}

			state.prepare();
			if (state.isolateVertexArray)
			{
				vertexArray = resources.createVertexArray();
				if (vertexArray == null) abortValidation("disabled: failed to create array validation vertex array");
				GL.bindVertexArray(vertexArray);
			}

			var redPixels = new UInt8Array(4);
			redPixels[0] = 255;
			redPixels[1] = 0;
			redPixels[2] = 0;
			redPixels[3] = 255;

			var readback = new UInt8Array(4);
			var vertices = new Float32Array([
				0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0, 1.0,
				1.0, 0.0, 1.0, 0.0, 1.0, 1.0, 1.0, 1.0,
				1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
				0.0, 1.0, 0.0, 1.0, 1.0, 1.0, 1.0, 1.0
			]);
			var selectors = new Float32Array([0.0, 0.0, 0.0, 0.0]);
			var indices = new UInt16Array([0, 1, 2, 0, 2, 3]);

			arrayTexture = resources.createTexture();
			if (arrayTexture == null) abortValidation("disabled: failed to create array validation texture");
			drainGlErrors();
			GL.bindTexture(GL.TEXTURE_2D_ARRAY, arrayTexture);
			GL.pixelStorei(GL.UNPACK_ALIGNMENT, 1);
			configureArrayTextureSampling(1, 1, false, true);
			var arraySamplingError = GL.getError();
			if (arraySamplingError != GL.NO_ERROR)
			{
				abortValidation("disabled: array sampler self-test failed (" + arraySamplingError + ")");
			}
			drainGlErrors();
			glTexImage3DCompat(GL.TEXTURE_2D_ARRAY, 0, getArrayTextureInternalFormat(), 1, 1, 1, 0, GL.RGBA, GL.UNSIGNED_BYTE, redPixels);
			var arrayUploadError = GL.getError();
			if (arrayUploadError != GL.NO_ERROR)
			{
				abortValidation("disabled: array upload self-test failed (" + arrayUploadError + ")");
			}

			arrayFramebuffer = resources.createFramebuffer();
			if (arrayFramebuffer == null) abortValidation("disabled: failed to create array validation layer framebuffer");
			GL.bindFramebuffer(GL.FRAMEBUFFER, arrayFramebuffer);
			attachFramebufferTexture(GL.FRAMEBUFFER, GL.COLOR_ATTACHMENT0, arrayTexture, GL.TEXTURE_2D_ARRAY, 0, 0);
			var arrayAttachError = GL.getError();
			if (arrayAttachError != GL.NO_ERROR)
			{
				arrayLayerDiagnostic = "array layer attachment error (" + arrayAttachError + ")";
			}
			else
			{
				var arrayFramebufferStatus = GL.checkFramebufferStatus(GL.FRAMEBUFFER);
				if (arrayFramebufferStatus != GL.FRAMEBUFFER_COMPLETE)
				{
					arrayLayerDiagnostic = "array layer attachment incomplete (" + arrayFramebufferStatus + ")";
				}
			}

			colorTexture = resources.createTexture();
			if (colorTexture == null) abortValidation("disabled: failed to create validation color texture");
			GL.bindTexture(GL.TEXTURE_2D, colorTexture);
			GL.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_MIN_FILTER, GL.NEAREST);
			GL.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_MAG_FILTER, GL.NEAREST);
			GL.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_WRAP_S, GL.CLAMP_TO_EDGE);
			GL.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_WRAP_T, GL.CLAMP_TO_EDGE);
			glTexImage2DCompat(GL.TEXTURE_2D, 0, getArrayTextureInternalFormat(), 1, 1, 0, GL.RGBA, GL.UNSIGNED_BYTE, null);

			framebuffer = resources.createFramebuffer();
			if (framebuffer == null) abortValidation("disabled: failed to create validation framebuffer");
			GL.bindFramebuffer(GL.FRAMEBUFFER, framebuffer);
			GL.framebufferTexture2D(GL.FRAMEBUFFER, GL.COLOR_ATTACHMENT0, GL.TEXTURE_2D, colorTexture, 0);
			var framebufferStatus = GL.checkFramebufferStatus(GL.FRAMEBUFFER);
			if (framebufferStatus != GL.FRAMEBUFFER_COMPLETE)
			{
				abortValidation("disabled: array validation framebuffer incomplete (" + framebufferStatus + ")");
			}

			GL.drawBuffers([GL.COLOR_ATTACHMENT0]);
			try
			{
				GL.readBuffer(GL.COLOR_ATTACHMENT0);
			}
			catch (_:Dynamic) {}

			GL.viewport(0, 0, 1, 1);
			GL.disable(GL.CULL_FACE);
			GL.disable(GL.DEPTH_TEST);
			GL.disable(GL.BLEND);
			GL.disable(GL.SCISSOR_TEST);
			GL.disable(GL.STENCIL_TEST);
			GL.colorMask(true, true, true, true);
			GL.clearColor(0.0, 0.0, 0.0, 0.0);
			GL.clear(GL.COLOR_BUFFER_BIT);

			GL.useProgram(programHandle.program);
			if (isUniformLocationValid(programHandle.viewSizeLocation))
			{
				GL.uniform2f(programHandle.viewSizeLocation, 1.0, 1.0);
			}
			if (isUniformLocationValid(programHandle.maskModeLocation))
			{
				GL.uniform1f(programHandle.maskModeLocation, 0.0);
			}
			if (isUniformLocationValid(programHandle.arraySamplerLocation))
			{
				GL.uniform1i(programHandle.arraySamplerLocation, 0);
			}
			if (isUniformLocationValid(programHandle.texturePmaLocation))
			{
				GL.uniform1f(programHandle.texturePmaLocation, 1.0);
			}

			vertexTestBuffer = resources.createBuffer();
			selectorTestBuffer = resources.createBuffer();
			indexTestBuffer = resources.createBuffer();
			if (vertexTestBuffer == null || selectorTestBuffer == null || indexTestBuffer == null)
			{
				abortValidation("disabled: failed to create validation buffers");
			}

			GL.bindBuffer(GL.ARRAY_BUFFER, vertexTestBuffer);
			glBufferDataCompat(GL.ARRAY_BUFFER, vertices, GL.STATIC_DRAW);
			configureAttributesFor(programHandle.positionLocation, programHandle.texCoordLocation, programHandle.colorLocation);

			GL.bindBuffer(GL.ARRAY_BUFFER, selectorTestBuffer);
			glBufferDataCompat(GL.ARRAY_BUFFER, selectors, GL.STATIC_DRAW);
			if (programHandle.selectorLocation >= 0)
			{
				GL.enableVertexAttribArray(programHandle.selectorLocation);
				GL.vertexAttribPointer(programHandle.selectorLocation, 1, GL.FLOAT, false, Float32Array.BYTES_PER_ELEMENT, 0);
			}

			GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER, indexTestBuffer);
			glBufferDataCompat(GL.ELEMENT_ARRAY_BUFFER, indices, GL.STATIC_DRAW);
			GL.activeTexture(GL.TEXTURE0);
			GL.bindTexture(GL.TEXTURE_2D_ARRAY, arrayTexture);
			GL.drawElements(GL.TRIANGLES, 6, GL.UNSIGNED_SHORT, 0);
			if (GL.getError() != GL.NO_ERROR)
			{
				abortValidation("disabled: array draw self-test failed");
			}

			glReadPixelsCompat(0, 0, 1, 1, GL.RGBA, GL.UNSIGNED_BYTE, readback);
			if (GL.getError() != GL.NO_ERROR)
			{
				abortValidation("disabled: array readback self-test failed");
			}

			succeeded = readback[0] >= 200 && readback[1] <= 32 && readback[2] <= 32 && readback[3] >= 200;
			if (!succeeded)
			{
				validatedTextureArraySupportReason = "disabled: array shader sample returned "
					+ readback[0] + "," + readback[1] + "," + readback[2] + "," + readback[3]
					+ (arrayLayerDiagnostic != null ? " | " + arrayLayerDiagnostic : "");
			}
			else
			{
				validatedTextureArraySupportReason = "enabled: sample ok"
					+ (arrayLayerDiagnostic != null ? " | " + arrayLayerDiagnostic : "");
			}
		}
		catch (error:Dynamic)
		{
			if (Std.string(error) != validationAbort)
			{
				validatedTextureArraySupportReason = "disabled: array validation threw: " + Std.string(error);
			}
			succeeded = false;
		}

		state.restore();
		if (vertexArray != null) resources.deleteVertexArray(vertexArray);

		if (vertexTestBuffer != null) resources.deleteBuffer(vertexTestBuffer);
		if (selectorTestBuffer != null) resources.deleteBuffer(selectorTestBuffer);
		if (indexTestBuffer != null) resources.deleteBuffer(indexTestBuffer);
		if (arrayFramebuffer != null) resources.deleteFramebuffer(arrayFramebuffer);
		if (framebuffer != null) resources.deleteFramebuffer(framebuffer);
		if (colorTexture != null) resources.deleteTexture(colorTexture);
		if (arrayTexture != null) resources.deleteTexture(arrayTexture);

		return succeeded;
	}

	private function supportsArrayShaderFlavor():Bool
	{
		if (arrayShaderFlavor != ARRAY_SHADER_FLAVOR_LEGACY) return true;

		if (hasSupportedExtension("GL_EXT_texture_array")
			|| hasSupportedExtension("EXT_texture_array")
			|| hasSupportedExtension("OES_texture_3D"))
		{
			return true;
		}

		return false;
	}

	/**
	 * The renderbuffer format a single-sampled render target's depth and stencil take. WebGL takes
	 * `DEPTH_STENCIL`, and desktop GL takes it as an unsized format; OpenGL ES refuses it
	 * (`INVALID_ENUM`, then an incomplete framebuffer) and takes `DEPTH24_STENCIL8`, which ES 2 has
	 * through `OES_packed_depth_stencil`.
	 */
	private function depthStencilRenderbufferFormat():Int
	{
		return switch (detectedGLProfile)
		{
			case GLProfile.OPENGLES2, GLProfile.OPENGLES3: GL.DEPTH24_STENCIL8;
			default: GL.DEPTH_STENCIL;
		}
	}

	private function hasSupportedExtension(name:String):Bool
	{
		var extensions = GL.getSupportedExtensions();
		if (extensions == null || name == null || name.length == 0)
		{
			return false;
		}

		for (extension in extensions)
		{
			if (extension == name) return true;
		}

		return false;
	}

	private function enableExtensionSet(names:Array<String>):Bool
	{
		if (names == null || names.length == 0) return false;
		for (name in names)
		{
			if (name == null || name.length == 0) continue;
			if (!hasSupportedExtension(name)) continue;
			try
			{
				GL.getExtension(name);
			}
			catch (_:Dynamic) {}
			return true;
		}
		return false;
	}

	private function safeGetContextString(parameter:Int):String
	{
		try
		{
			var value:Dynamic = GL.getParameter(parameter);
			return value != null ? Std.string(value) : "";
		}
		catch (_:Dynamic)
		{
			return "";
		}
	}

	private function parseLeadingMajorVersion(value:String):Int
	{
		if (value == null || value.length == 0) return -1;
		var matcher = ~/([0-9]+)\./;
		if (matcher.match(value))
		{
			var major = Std.parseInt(matcher.matched(1));
			return major != null ? major : -1;
		}

		return -1;
	}

	private function getArrayShaderFlavorName():String
	{
		return switch (arrayShaderFlavor)
		{
			case ARRAY_SHADER_FLAVOR_GLES3: "glsl300es";
			case ARRAY_SHADER_FLAVOR_GL3: "glsl130";
			default: "legacy-extension";
		}
	}

	private function configureCompressedMipRange(target:Int,count:Int):Void {
		// Partial authored chains are complete only up to their declared last level.
		switch (detectedGLProfile) {
			case GLProfile.WEBGL2, GLProfile.OPENGLES3, GLProfile.OPENGL3:
				GL.texParameteri(target,GL.TEXTURE_MAX_LEVEL,count-1);
			case _:
		}
	}

	private function configureArrayTextureSampling(width:Int, height:Int, useMipMapping:Bool, useNearest:Bool):Void
	{
		GL.texParameteri(GL.TEXTURE_2D_ARRAY, GL.TEXTURE_MIN_FILTER,
			useNearest ? GL.NEAREST : (useMipMapping ? GL.LINEAR_MIPMAP_LINEAR : GL.LINEAR));
		GL.texParameteri(GL.TEXTURE_2D_ARRAY, GL.TEXTURE_MAG_FILTER, useNearest ? GL.NEAREST : GL.LINEAR);
		GL.texParameteri(GL.TEXTURE_2D_ARRAY, GL.TEXTURE_WRAP_S, GL.CLAMP_TO_EDGE);
		GL.texParameteri(GL.TEXTURE_2D_ARRAY, GL.TEXTURE_WRAP_T, GL.CLAMP_TO_EDGE);
		try
		{
			GL.texParameteri(GL.TEXTURE_2D_ARRAY, GL.TEXTURE_WRAP_R, GL.CLAMP_TO_EDGE);
		}
		catch (_:Dynamic) {}
	}

	private inline function attachFramebufferTexture(framebufferTarget:Int, attachment:Int, texture:GLTexture, textureTarget:Int, level:Int,
			layer:Int = 0):Void
	{
		if (textureTarget == GL.TEXTURE_2D_ARRAY)
		{
			GL.framebufferTextureLayer(framebufferTarget, attachment, texture, level, layer);
		}
		else
		{
			GL.framebufferTexture2D(framebufferTarget, attachment, textureTarget, texture, level);
		}
	}

	private inline function drainGlErrors():Void
	{
		var safety = 0;
		while (safety < 16 && GL.getError() != GL.NO_ERROR)
		{
			safety++;
		}
	}

	private function calculateMaxMipLevel(width:Int, height:Int):Int
	{
		var currentWidth = width > 0 ? width : 1;
		var currentHeight = height > 0 ? height : 1;
		var level = 0;

		while (currentWidth > 1 || currentHeight > 1)
		{
			currentWidth = currentWidth > 1 ? (currentWidth >> 1) : 1;
			currentHeight = currentHeight > 1 ? (currentHeight >> 1) : 1;
			level++;
		}

		return level;
	}

	private inline function getTextureInternalFormat():Int
	{
		#if (js && html5)
		return GL.RGBA;
		#else
		return GL.RGBA8;
		#end
	}

	private inline function getArrayTextureInternalFormat():Int
	{
		return switch (arrayShaderFlavor)
		{
			case ARRAY_SHADER_FLAVOR_GLES3, ARRAY_SHADER_FLAVOR_GL3: GL.RGBA8;
			default: getTextureInternalFormat();
		}
	}

	private inline function glTexImage2DCompat(target:Int, level:Int, internalformat:Int, width:Int, height:Int, border:Int, format:Int, type:Int,
			data:Null<ArrayBufferView>):Void
	{
		#if lime_webgl
		GL.texImage2DWEBGL(target, level, internalformat, width, height, border, format, type, data);
		#else
		GL.texImage2D(target, level, internalformat, width, height, border, format, type, data != null ? DataPointer.fromArrayBufferView(data) : cast 0);
		#end
	}

	private inline function glTexSubImage2DCompat(target:Int, level:Int, xoffset:Int, yoffset:Int, width:Int, height:Int, format:Int, type:Int,
			data:Null<ArrayBufferView>):Void
	{
		#if lime_webgl
		GL.texSubImage2DWEBGL(target, level, xoffset, yoffset, width, height, format, type, data);
		#else
		if (data != null)
		{
			GL.texSubImage2D(target, level, xoffset, yoffset, width, height, format, type, data);
		}
		#end
	}

	private inline function glTexImage3DCompat(target:Int, level:Int, internalformat:Int, width:Int, height:Int, depth:Int, border:Int, format:Int, type:Int,
			data:Null<ArrayBufferView>):Void
	{
		#if lime_webgl
		if (data == null)
		{
			var webgl:Dynamic = cast GL.context;
			webgl.texImage3D(target, level, internalformat, width, height, depth, border, format, type, null);
		}
		else
		{
			GL.texImage3DWEBGL(target, level, internalformat, width, height, depth, border, format, type, data);
		}
		#else
		GL.texImage3D(target, level, internalformat, width, height, depth, border, format, type, data != null ? DataPointer.fromArrayBufferView(data) : cast 0);
		#end
	}

	private inline function glTexSubImage3DCompat(target:Int, level:Int, xoffset:Int, yoffset:Int, zoffset:Int, width:Int, height:Int, depth:Int, format:Int, type:Int,
			data:Null<ArrayBufferView>):Void
	{
		#if lime_webgl
		GL.texSubImage3DWEBGL(target, level, xoffset, yoffset, zoffset, width, height, depth, format, type, data, 0);
		#else
		if (data != null)
		{
			GL.texSubImage3D(target, level, xoffset, yoffset, zoffset, width, height, depth, format, type, DataPointer.fromArrayBufferView(data));
		}
		#end
	}

	private inline function glCompressedTexSubImage3DCompat(target:Int, level:Int, xoffset:Int, yoffset:Int, zoffset:Int, width:Int, height:Int, depth:Int, format:Int,
			data:Null<Bytes>):Void
	{
		#if lime_webgl
		GL.compressedTexSubImage3DWEBGL(target, level, xoffset, yoffset, zoffset, width, height, depth, format, data != null ? UInt8Array.fromBytes(data) : null, 0,
			data != null ? data.length : 0);
		#else
		if (data != null)
		{
			GL.compressedTexSubImage3D(target, level, xoffset, yoffset, zoffset, width, height, depth, format, data.length, DataPointer.fromBytes(data));
		}
		#end
	}

	private inline function glCopyTexSubImage3DCompat(target:Int, level:Int, xoffset:Int, yoffset:Int, zoffset:Int, x:Int, y:Int, width:Int, height:Int):Void
	{
		GL.copyTexSubImage3D(target, level, xoffset, yoffset, zoffset, x, y, width, height);
	}

	private inline function glBufferDataCompat(target:Int, data:ArrayBufferView, usage:Int):Void
	{
		#if lime_webgl
		GL.bufferDataWEBGL(target, data, usage);
		#else
		GL.bufferData(target, data != null ? data.byteLength : 0, data != null ? DataPointer.fromArrayBufferView(data) : cast 0, usage);
		#end
	}

	private inline function glReadPixelsCompat(x:Int, y:Int, width:Int, height:Int, format:Int, type:Int, pixels:ArrayBufferView):Void
	{
		#if lime_webgl
		GL.readPixelsWEBGL(x, y, width, height, format, type, pixels);
		#else
		GL.readPixels(x, y, width, height, format, type, BytePointer.fromArrayBufferView(pixels));
		#end
	}

	private function flipReadbackBytes(source:UInt8Array, width:Int, height:Int):Bytes
	{
		var rowBytes = width * 4;
		var output = Bytes.alloc(rowBytes * height);
		for (row in 0...height)
		{
			var sourceOffset = (height - 1 - row) * rowBytes;
			var destinationOffset = row * rowBytes;
			for (column in 0...rowBytes)
			{
				output.set(destinationOffset + column, source[sourceOffset + column]);
			}
		}
		return output;
	}

	private function copyReadbackBytes(source:UInt8Array):Bytes
	{
		var length = source != null ? source.length : 0;
		var output = Bytes.alloc(length);
		for (index in 0...length)
		{
			output.set(index, source[index]);
		}
		return output;
	}

	private function resetUnusedBatchSamplers(handle:MeshProgramHandle, activeCount:Int):Void
	{
		// A smaller batch can reuse this program after a wider one. Every active
		// sampler uniform must still name a valid unit, even if its branch is not
		// selected by this draw. Unit zero has a live texture of the right target.
		var previousCount = handle.samplerStateRevision == batchSamplerStateRevision
			? handle.activeSamplerCount : handle.samplerLocations.length;
		for (index in activeCount...previousCount)
			GL.uniform1i(handle.samplerLocations[index], 0);
		handle.activeSamplerCount = activeCount;
		handle.samplerStateRevision = batchSamplerStateRevision;
	}

	private function getMultiSamplerProgram(textureCount:Int):MeshProgramHandle
	{
		var resolvedCount = SamplerProgramCapacity.resolve(textureCount, maxBatchTextureSlots);
		if(batchShaderObserver!=null && isFrameActive())batchShaderObserver.batchShaderUsed(TextureBatchMode.MULTI_SAMPLER,resolvedCount);
		var handle = multiSamplerPrograms.get(resolvedCount);
		if (handle != null) return handle;
		var started=batchShaderObserver!=null ? gx.utils.TimeTools.nowSeconds() : 0.0;

		var compiledProgram = buildProgram(buildSelectorVertexShader(), buildMultiSamplerFragmentShader(resolvedCount));
		try
		{
			handle = new MeshProgramHandle(compiledProgram);
			handle.arraySamplerLocation = null;
			handle.colorLocation = GL.getAttribLocation(compiledProgram, "a_color");
			handle.maskModeLocation = GL.getUniformLocation(compiledProgram, "u_maskMode");
			handle.positionLocation = GL.getAttribLocation(compiledProgram, "a_position");
			handle.selectorLocation = GL.getAttribLocation(compiledProgram, "a_textureIndex");
			handle.texCoordLocation = GL.getAttribLocation(compiledProgram, "a_texCoord");
			handle.texturePmaLocation = null;
			handle.viewSizeLocation = GL.getUniformLocation(compiledProgram, "u_viewSize");

			for (index in 0...resolvedCount)
			{
				handle.samplerLocations.push(GL.getUniformLocation(compiledProgram, "u_texture" + index));
				handle.texturePmaLocations.push(GL.getUniformLocation(compiledProgram, "u_texture" + index + "Pma"));
			}
		}
		catch (error:Dynamic)
		{
			resources.deleteProgram(compiledProgram);
			throw error;
		}

		multiSamplerPrograms.set(resolvedCount, handle);
		batchShaderCompilations++;
		if(batchShaderObserver!=null)batchShaderObserver.batchShaderCompiled(TextureBatchMode.MULTI_SAMPLER,resolvedCount,(gx.utils.TimeTools.nowSeconds()-started)*1000);
		return handle;
	}

	private function getMultiArraySamplerProgram(textureCount:Int):MeshProgramHandle
	{
		var resolvedCount = SamplerProgramCapacity.resolve(textureCount, maxBatchTextureSlots);
		if(batchShaderObserver!=null && isFrameActive())batchShaderObserver.batchShaderUsed(TextureBatchMode.MULTI_ARRAY_SAMPLER,resolvedCount);
		var handle = multiArraySamplerPrograms.get(resolvedCount);
		if (handle != null) return handle;
		var started=batchShaderObserver!=null ? gx.utils.TimeTools.nowSeconds() : 0.0;

		var compiledProgram = buildProgram(buildMultiArrayVertexShader(), buildMultiArrayFragmentShader(resolvedCount));
		try
		{
			handle = new MeshProgramHandle(compiledProgram);
			handle.arraySamplerLocation = null;
			handle.colorLocation = GL.getAttribLocation(compiledProgram, "a_color");
			handle.maskModeLocation = GL.getUniformLocation(compiledProgram, "u_maskMode");
			handle.positionLocation = GL.getAttribLocation(compiledProgram, "a_position");
			handle.selectorLocation = GL.getAttribLocation(compiledProgram, "a_textureIndex");
			handle.secondarySelectorLocation = GL.getAttribLocation(compiledProgram, "a_textureLayer");
			handle.texCoordLocation = GL.getAttribLocation(compiledProgram, "a_texCoord");
			handle.texturePmaLocation = null;
			handle.viewSizeLocation = GL.getUniformLocation(compiledProgram, "u_viewSize");

			for (index in 0...resolvedCount)
			{
				handle.samplerLocations.push(GL.getUniformLocation(compiledProgram, "u_textureArray" + index));
				handle.texturePmaLocations.push(GL.getUniformLocation(compiledProgram, "u_textureArray" + index + "Pma"));
			}
		}
		catch (error:Dynamic)
		{
			resources.deleteProgram(compiledProgram);
			throw error;
		}

		multiArraySamplerPrograms.set(resolvedCount, handle);
		batchShaderCompilations++;
		if(batchShaderObserver!=null)batchShaderObserver.batchShaderCompiled(TextureBatchMode.MULTI_ARRAY_SAMPLER,resolvedCount,(gx.utils.TimeTools.nowSeconds()-started)*1000);
		return handle;
	}

	private function getDirectMeshProgram():DirectMeshProgramHandle
	{
		if (directMeshProgram != null) return directMeshProgram;

		var compiledProgram = buildProgram(DIRECT_MESH_VERTEX_SHADER, DIRECT_MESH_FRAGMENT_SHADER);
		var handle:DirectMeshProgramHandle = null;
		try
		{
			handle = new DirectMeshProgramHandle(compiledProgram);
			handle.alphaLocation = GL.getUniformLocation(compiledProgram, "u_alpha");
			handle.colorLocation = GL.getAttribLocation(compiledProgram, "a_color");
			handle.maskModeLocation = GL.getUniformLocation(compiledProgram, "u_maskMode");
			handle.modelXLocation = GL.getUniformLocation(compiledProgram, "u_modelX");
			handle.modelYLocation = GL.getUniformLocation(compiledProgram, "u_modelY");
			handle.positionLocation = GL.getAttribLocation(compiledProgram, "a_position");
			handle.samplerLocation = GL.getUniformLocation(compiledProgram, "u_texture");
			handle.texCoordLocation = GL.getAttribLocation(compiledProgram, "a_texCoord");
			handle.texturePmaLocation = GL.getUniformLocation(compiledProgram, "u_texturePma");
			handle.texturedLocation = GL.getUniformLocation(compiledProgram, "u_textured");
			handle.viewSizeLocation = GL.getUniformLocation(compiledProgram, "u_viewSize");
		}
		catch (error:Dynamic)
		{
			resources.deleteProgram(compiledProgram);
			throw error;
		}
		directMeshProgram = handle;

		return directMeshProgram;
	}

	private function getArrayProgram():MeshProgramHandle
	{
		if(batchShaderObserver!=null && isFrameActive())batchShaderObserver.batchShaderUsed(TextureBatchMode.TEXTURE_ARRAY,1);
		if (arrayProgram != null) return arrayProgram;
		var started=batchShaderObserver!=null ? gx.utils.TimeTools.nowSeconds() : 0.0;

		var compiledProgram = buildProgram(buildArrayVertexShader(), buildTextureArrayFragmentShader());
		var handle:MeshProgramHandle = null;
		try
		{
			handle = new MeshProgramHandle(compiledProgram);
			handle.arraySamplerLocation = GL.getUniformLocation(compiledProgram, "u_textureArray");
			handle.colorLocation = GL.getAttribLocation(compiledProgram, "a_color");
			handle.maskModeLocation = GL.getUniformLocation(compiledProgram, "u_maskMode");
			handle.positionLocation = GL.getAttribLocation(compiledProgram, "a_position");
			handle.selectorLocation = GL.getAttribLocation(compiledProgram, "a_textureIndex");
			handle.texCoordLocation = GL.getAttribLocation(compiledProgram, "a_texCoord");
			handle.texturePmaLocation = GL.getUniformLocation(compiledProgram, "u_texturePma");
			handle.viewSizeLocation = GL.getUniformLocation(compiledProgram, "u_viewSize");
		}
		catch (error:Dynamic)
		{
			resources.deleteProgram(compiledProgram);
			throw error;
		}
		arrayProgram = handle;

		batchShaderCompilations++;
		if(batchShaderObserver!=null)batchShaderObserver.batchShaderCompiled(TextureBatchMode.TEXTURE_ARRAY,1,(gx.utils.TimeTools.nowSeconds()-started)*1000);
		return arrayProgram;
	}

	private function getParticleProgram():ParticleProgramHandle
	{
		if (particleProgram != null) return particleProgram;

		var compiledProgram = buildProgram(buildParticleVertexShader(), buildParticleFragmentShader());
		var handle:ParticleProgramHandle = null;
		try
		{
			handle = new ParticleProgramHandle(compiledProgram);
			handle.colorLocation = -1;
			handle.instanceBasisLocation = GL.getAttribLocation(compiledProgram, "a_particleBasis");
			handle.instanceColorLocation = GL.getAttribLocation(compiledProgram, "a_particleColor");
			handle.instanceLocalRectLocation = GL.getAttribLocation(compiledProgram, "a_particleLocalRect");
			handle.instanceTranslateSelectorLocation = GL.getAttribLocation(compiledProgram, "a_particleTranslateSelector");
			handle.instanceUvRectLocation = GL.getAttribLocation(compiledProgram, "a_particleUvRect");
			handle.maskModeLocation = GL.getUniformLocation(compiledProgram, "u_maskMode");
			handle.positionLocation = GL.getAttribLocation(compiledProgram, "a_positionUnit");
			handle.samplerLocation = GL.getUniformLocation(compiledProgram, "u_texture");
			handle.selectorLocation = -1;
			handle.texCoordLocation = GL.getAttribLocation(compiledProgram, "a_texCoordUnit");
			handle.texturePmaLocation = GL.getUniformLocation(compiledProgram, "u_texturePma");
			handle.viewSizeLocation = GL.getUniformLocation(compiledProgram, "u_viewSize");
		}
		catch (error:Dynamic)
		{
			resources.deleteProgram(compiledProgram);
			throw error;
		}
		particleProgram = handle;

		return particleProgram;
	}

	private function getParticleMultiSamplerProgram(textureCount:Int):ParticleProgramHandle
	{
		var resolvedCount = textureCount < 2 ? 2 : (textureCount > maxBatchTextureSlots ? maxBatchTextureSlots : textureCount);
		var handle = particleMultiSamplerPrograms.get(resolvedCount);
		if (handle != null) return handle;

		var compiledProgram = buildProgram(buildParticleMultiSamplerVertexShader(), buildParticleMultiSamplerFragmentShader(resolvedCount));
		try
		{
			handle = new ParticleProgramHandle(compiledProgram);
			handle.colorLocation = -1;
			handle.instanceBasisLocation = GL.getAttribLocation(compiledProgram, "a_particleBasis");
			handle.instanceColorLocation = GL.getAttribLocation(compiledProgram, "a_particleColor");
			handle.instanceLocalRectLocation = GL.getAttribLocation(compiledProgram, "a_particleLocalRect");
			handle.instanceTranslateSelectorLocation = GL.getAttribLocation(compiledProgram, "a_particleTranslateSelector");
			handle.instanceUvRectLocation = GL.getAttribLocation(compiledProgram, "a_particleUvRect");
			handle.maskModeLocation = GL.getUniformLocation(compiledProgram, "u_maskMode");
			handle.positionLocation = GL.getAttribLocation(compiledProgram, "a_positionUnit");
			handle.samplerLocation = null;
			handle.selectorLocation = -1;
			handle.texCoordLocation = GL.getAttribLocation(compiledProgram, "a_texCoordUnit");
			handle.texturePmaLocation = null;
			handle.viewSizeLocation = GL.getUniformLocation(compiledProgram, "u_viewSize");

			for (index in 0...resolvedCount)
			{
				handle.samplerLocations.push(GL.getUniformLocation(compiledProgram, "u_texture" + index));
				handle.texturePmaLocations.push(GL.getUniformLocation(compiledProgram, "u_texture" + index + "Pma"));
			}
		}
		catch (error:Dynamic)
		{
			resources.deleteProgram(compiledProgram);
			throw error;
		}

		particleMultiSamplerPrograms.set(resolvedCount, handle);
		return handle;
	}

	private function getParticleArrayProgram():ParticleProgramHandle
	{
		if (particleArrayProgram != null) return particleArrayProgram;

		var compiledProgram = buildProgram(buildParticleArrayVertexShader(), buildParticleArrayFragmentShader());
		var handle:ParticleProgramHandle = null;
		try
		{
			handle = new ParticleProgramHandle(compiledProgram);
			handle.arraySamplerLocation = GL.getUniformLocation(compiledProgram, "u_textureArray");
			handle.colorLocation = -1;
			handle.instanceBasisLocation = GL.getAttribLocation(compiledProgram, "a_particleBasis");
			handle.instanceColorLocation = GL.getAttribLocation(compiledProgram, "a_particleColor");
			handle.instanceLocalRectLocation = GL.getAttribLocation(compiledProgram, "a_particleLocalRect");
			handle.instanceTranslateSelectorLocation = GL.getAttribLocation(compiledProgram, "a_particleTranslateSelector");
			handle.instanceUvRectLocation = GL.getAttribLocation(compiledProgram, "a_particleUvRect");
			handle.maskModeLocation = GL.getUniformLocation(compiledProgram, "u_maskMode");
			handle.positionLocation = GL.getAttribLocation(compiledProgram, "a_positionUnit");
			handle.samplerLocation = null;
			handle.selectorLocation = -1;
			handle.texCoordLocation = GL.getAttribLocation(compiledProgram, "a_texCoordUnit");
			handle.texturePmaLocation = GL.getUniformLocation(compiledProgram, "u_texturePma");
			handle.viewSizeLocation = GL.getUniformLocation(compiledProgram, "u_viewSize");
		}
		catch (error:Dynamic)
		{
			resources.deleteProgram(compiledProgram);
			throw error;
		}
		particleArrayProgram = handle;

		return particleArrayProgram;
	}

	private static function hasSourceSampling(info:BatchTextureInfo, vertexCount:Int, material:SDFMaterial):Bool {
		return material.mode == SDFMaterial.MODE_SHADOW && !material.samplerState.repeat
			&& info != null && info.samplingData != null && info.samplingVertexCount == vertexCount
			&& info.samplingData.length >= vertexCount * 6;
	}
	private function configureSourceSampling(handle:DistanceFieldProgramHandle, info:BatchTextureInfo, vertexCount:Int):Void {
		if (!handle.sourceSampling) return;
		try configureSourceSamplingLayout(handle, info, vertexCount)
		catch (error:Dynamic) {
			recoverVertexAttributeSetup();
			throw error;
		}
	}
	private function configureSourceSamplingLayout(handle:DistanceFieldProgramHandle, info:BatchTextureInfo, vertexCount:Int):Void {
		if (samplingBuffer == null) {
			samplingBuffer = resources.createBuffer();
			if (samplingBuffer == null) throw new RenderError("Could not allocate source sampling buffer.");
		}
		var count = vertexCount * 6;
		bindArrayBuffer(samplingBuffer);
		if (samplingCapacity < count) {
			var capacity = expandCapacity(samplingCapacity, count);
			#if (js && html5)
			GL.bufferDataWEBGL(GL.ARRAY_BUFFER, new Float32Array(capacity), GL.STREAM_DRAW);
			#else
			GL.bufferData(GL.ARRAY_BUFFER, capacity * Float32Array.BYTES_PER_ELEMENT, cast null, GL.STREAM_DRAW);
			#end
			samplingCapacity = capacity;
			dynamicSamplingBufferOrphaned = true;
		}
		#if (js && html5)
		GL.bufferSubDataWEBGL(GL.ARRAY_BUFFER, 0, info.samplingData.subarray(0, count));
		#else
		if (!dynamicSamplingBufferOrphaned) {
			GL.bufferData(GL.ARRAY_BUFFER, samplingCapacity * Float32Array.BYTES_PER_ELEMENT, cast null, GL.STREAM_DRAW);
			dynamicSamplingBufferOrphaned = true;
		}
		GL.bufferSubData(GL.ARRAY_BUFFER, 0, count * Float32Array.BYTES_PER_ELEMENT, resolveNativeFloatUploadData(info.samplingData, count));
		#end
		if (handle.sampleBoundsLocation >= 0) configureCustomVertexAttribute(handle.sampleBoundsLocation, 4, 24, 0);
		if (handle.sampleScaleLocation >= 0) configureCustomVertexAttribute(handle.sampleScaleLocation, 2, 24, 16);
	}
	private static function buildSourceSamplingVertexShader(source:String, modern:Bool):String {
		var attribute = modern ? "in" : "attribute", varying = modern ? "out" : "varying";
		var declarations = attribute + " vec4 a_sampleBounds;\n" + attribute + " vec2 a_sampleScale;\n"
			+ varying + " vec4 v_sampleBounds;\n" + varying + " vec2 v_sampleScale;\n";
		source = StringTools.replace(source, "void main()", declarations + "void main()");
		return StringTools.replace(source, "v_texCoord = a_texCoord;", "v_texCoord = a_texCoord;\n\tv_sampleBounds = a_sampleBounds;\n\tv_sampleScale = a_sampleScale;");
	}
	private static function buildSourceSamplingFragmentShader(source:String, modern:Bool):String {
		var varying = modern ? "in" : "varying";
		source = StringTools.replace(source, "float sampleDistance(vec2 uv) {",
			varying + " vec4 v_sampleBounds;\n" + varying + " vec2 v_sampleScale;\n"
			+ "float sampleDistance(vec2 uv) {\n\tuv = clamp(uv, v_sampleBounds.xy, v_sampleBounds.zw);");
		return StringTools.replace(source, "v_texCoord - u_dfShadowOffset", "v_texCoord - u_dfShadowOffset * v_sampleScale");
	}
	private function getDistanceFieldProgram(mode:TextureBatchMode, distanceMode:String, multiChannel:Bool, textureCount:Int, sourceSampling:Bool = false):DistanceFieldProgramHandle
	{
		var key = getDistanceFieldCacheKey(mode, distanceMode, multiChannel, textureCount, sourceSampling);
		var handle = distanceFieldPrograms.get(key);
		if (handle != null) return handle;

		var resolvedTextureCount = mode == TextureBatchMode.MULTI_SAMPLER
			? SamplerProgramCapacity.resolve(textureCount, maxBatchTextureSlots) : textureCount < 1 ? 1 : textureCount;
		var vertexSource = mode == TextureBatchMode.TEXTURE_ARRAY ? buildArrayVertexShader()
			: mode == TextureBatchMode.MULTI_SAMPLER ? buildSelectorVertexShader() : VERTEX_SHADER;
		var fragmentSource = mode == TextureBatchMode.TEXTURE_ARRAY ? buildDistanceFieldTextureArrayFragmentShader(distanceMode, multiChannel)
			: mode == TextureBatchMode.MULTI_SAMPLER ? buildDistanceFieldMultiSamplerFragmentShader(resolvedTextureCount, distanceMode, multiChannel)
			: buildDistanceFieldSingleFragmentShader(distanceMode, multiChannel);
		if (sourceSampling) {
			var modern = mode == TextureBatchMode.TEXTURE_ARRAY && arrayShaderFlavor != ARRAY_SHADER_FLAVOR_LEGACY;
			vertexSource = buildSourceSamplingVertexShader(vertexSource, modern);
			fragmentSource = buildSourceSamplingFragmentShader(fragmentSource, modern);
		}
		var compiledProgram = buildProgram(vertexSource, fragmentSource);

		try
		{
			handle = new DistanceFieldProgramHandle(compiledProgram);
			handle.sourceSampling = sourceSampling;
			if (sourceSampling) {
				handle.sampleBoundsLocation = GL.getAttribLocation(compiledProgram, "a_sampleBounds");
				handle.sampleScaleLocation = GL.getAttribLocation(compiledProgram, "a_sampleScale");
			}
			handle.arraySamplerLocation = GL.getUniformLocation(compiledProgram, "u_textureArray");
			handle.colorLocation = GL.getAttribLocation(compiledProgram, "a_color");
			handle.dfAlphaLocation = GL.getUniformLocation(compiledProgram, "u_dfAlpha");
			handle.dfOuterAlphaEndLocation = GL.getUniformLocation(compiledProgram, "u_dfOuterAlphaEnd");
			handle.dfOuterAlphaStartLocation = GL.getUniformLocation(compiledProgram, "u_dfOuterAlphaStart");
			handle.dfOuterColorLocation = GL.getUniformLocation(compiledProgram, "u_dfOuterColor");
			handle.dfOuterThresholdLocation = GL.getUniformLocation(compiledProgram, "u_dfOuterThreshold");
			handle.dfScaleLocation = GL.getUniformLocation(compiledProgram, "u_dfScale");
			handle.dfShadowOffsetLocation = GL.getUniformLocation(compiledProgram, "u_dfShadowOffset");
			handle.dfSoftnessLocation = GL.getUniformLocation(compiledProgram, "u_dfSoftness");
			handle.dfThresholdLocation = GL.getUniformLocation(compiledProgram, "u_dfThreshold");
			handle.maskModeLocation = GL.getUniformLocation(compiledProgram, "u_maskMode");
			handle.positionLocation = GL.getAttribLocation(compiledProgram, "a_position");
			handle.samplerLocation = GL.getUniformLocation(compiledProgram, "u_texture");
			handle.selectorLocation = GL.getAttribLocation(compiledProgram, "a_textureIndex");
			handle.texCoordLocation = GL.getAttribLocation(compiledProgram, "a_texCoord");
			handle.texturePmaLocation = GL.getUniformLocation(compiledProgram, "u_texturePma");
			handle.viewSizeLocation = GL.getUniformLocation(compiledProgram, "u_viewSize");

			if (mode == TextureBatchMode.MULTI_SAMPLER)
			{
				for (index in 0...resolvedTextureCount)
				{
					handle.samplerLocations.push(GL.getUniformLocation(compiledProgram, "u_texture" + index));
					handle.texturePmaLocations.push(GL.getUniformLocation(compiledProgram, "u_texture" + index + "Pma"));
				}
			}
		}
		catch (error:Dynamic)
		{
			resources.deleteProgram(compiledProgram);
			throw error;
		}

		distanceFieldPrograms.set(key, handle);
		return handle;
	}

	private function getDistanceFieldCacheKey(mode:TextureBatchMode, distanceMode:String, multiChannel:Bool, textureCount:Int, sourceSampling:Bool):String
	{
		var count = mode == MULTI_SAMPLER ? SamplerProgramCapacity.resolve(textureCount, maxBatchTextureSlots) : textureCount;
		return RenderProgramKeyTools.getDistanceFieldProgramKey(mode, distanceMode, multiChannel, count, arrayShaderFlavor)
			+ (sourceSampling ? ":source-sampling" : "");
	}

	private function getShaderMaterialProgram(mode:TextureBatchMode, effect:ShaderEffect, format:VertexDataFormat, primaryTextureCount:Int, reservedTextureSlots:Int):ShaderMaterialProgramHandle
	{
		var resolvedEffect = effect != null ? effect : new ShaderEffect("gx.rendering.ShaderMaterial.default");
		var resolvedFormat = format != null ? format : VertexDataFormat.STANDARD;
		var resolvedPrimaryTextureCount = primaryTextureCount < 1 ? 1 : primaryTextureCount;
		var key = RenderProgramKeyTools.getShaderMaterialProgramKey(mode, resolvedEffect, resolvedFormat, resolvedPrimaryTextureCount, reservedTextureSlots,
			arrayShaderFlavor);
		var handle = shaderMaterialPrograms.get(key);
		if (handle != null) return handle;

		var fragmentSource = resolvedEffect.getFragmentSource();
		var compiledProgram = switch (mode)
		{
			case TextureBatchMode.MULTI_SAMPLER:
				buildProgram(buildShaderMaterialVertexShader(mode, resolvedEffect, resolvedFormat),
					buildShaderMaterialMultiSamplerFragmentShader(resolvedPrimaryTextureCount, fragmentSource));

			case TextureBatchMode.TEXTURE_ARRAY:
				buildProgram(buildShaderMaterialVertexShader(mode, resolvedEffect, resolvedFormat), buildShaderMaterialTextureArrayFragmentShader(fragmentSource));

			default:
				buildProgram(buildShaderMaterialVertexShader(mode, resolvedEffect, resolvedFormat), buildShaderMaterialSingleFragmentShader(fragmentSource));
		};

		try
		{
			handle = new ShaderMaterialProgramHandle(compiledProgram);
			handle.arraySamplerLocation = GL.getUniformLocation(compiledProgram, "u_textureArray");
			handle.colorLocation = GL.getAttribLocation(compiledProgram, "a_color");
			handle.maskModeLocation = GL.getUniformLocation(compiledProgram, "u_maskMode");
			handle.positionLocation = GL.getAttribLocation(compiledProgram, "a_position");
			handle.samplerLocation = GL.getUniformLocation(compiledProgram, "u_texture");
			handle.selectorLocation = GL.getAttribLocation(compiledProgram, "a_textureIndex");
			handle.texCoordLocation = GL.getAttribLocation(compiledProgram, "a_texCoord");
			handle.texturePmaLocation = GL.getUniformLocation(compiledProgram, "u_texturePma");
			handle.viewSizeLocation = GL.getUniformLocation(compiledProgram, "u_viewSize");

			if (mode == TextureBatchMode.MULTI_SAMPLER)
			{
				for (index in 0...resolvedPrimaryTextureCount)
				{
					handle.samplerLocations.push(GL.getUniformLocation(compiledProgram, "u_texture" + index));
					handle.texturePmaLocations.push(GL.getUniformLocation(compiledProgram, "u_texture" + index + "Pma"));
				}
			}
		}
		catch (error:Dynamic)
		{
			resources.deleteProgram(compiledProgram);
			throw error;
		}

		shaderMaterialPrograms.set(key, handle);
		return handle;
	}

	private function getFilterProgram(filter:FragmentFilter):FilterProgramHandle
	{
		var key = RenderProgramKeyTools.getFilterProgramKey(filter);
		var filterProgram = filterPrograms.get(key);
		if (filterProgram != null) return filterProgram;

		return createFilterProgram(key, filter.usesDefaultVertexShaderSource(), filter.getVertexShaderSource(), filter.getFragmentShaderSource());
	}

	private function createFilterProgram(key:String, useUnitQuadVertex:Bool, vertexSource:String, fragmentSource:String):FilterProgramHandle
	{
		var compiledProgram = buildProgram(useUnitQuadVertex ? FILTER_QUAD_VERTEX_SHADER : vertexSource, fragmentSource);
		var filterProgram:FilterProgramHandle = null;
		try
		{
			filterProgram = new FilterProgramHandle(compiledProgram);
			filterProgram.colorLocation = GL.getAttribLocation(compiledProgram, "a_color");
			filterProgram.colorUniformLocation = useUnitQuadVertex ? GL.getUniformLocation(compiledProgram, "u_color") : null;
			filterProgram.localRectLocation = useUnitQuadVertex ? GL.getUniformLocation(compiledProgram, "u_localRect") : null;
			filterProgram.modelXLocation = useUnitQuadVertex ? GL.getUniformLocation(compiledProgram, "u_modelX") : null;
			filterProgram.modelYLocation = useUnitQuadVertex ? GL.getUniformLocation(compiledProgram, "u_modelY") : null;
			filterProgram.positionLocation = GL.getAttribLocation(compiledProgram, "a_position");
			filterProgram.samplerLocation = GL.getUniformLocation(compiledProgram, "u_texture");
			filterProgram.texCoordLocation = GL.getAttribLocation(compiledProgram, "a_texCoord");
			filterProgram.texturePmaLocation = GL.getUniformLocation(compiledProgram, "u_texturePma");
			filterProgram.usesUnitQuadVertex = useUnitQuadVertex;
			filterProgram.uvRectLocation = useUnitQuadVertex ? GL.getUniformLocation(compiledProgram, "u_uvRect") : null;
			filterProgram.viewSizeLocation = GL.getUniformLocation(compiledProgram, "u_viewSize");
			if (useUnitQuadVertex)
			{
				filterProgram.positionLocation = GL.getAttribLocation(compiledProgram, "a_positionUnit");
				filterProgram.texCoordLocation = GL.getAttribLocation(compiledProgram, "a_texCoordUnit");
			}
		}
		catch (error:Dynamic)
		{
			resources.deleteProgram(compiledProgram);
			throw error;
		}

		filterPrograms.set(key, filterProgram);
		return filterProgram;
	}

	private inline function getCachedFilterLocation(filterProgram:FilterProgramHandle, name:String):GLUniformLocation
	{
		if (filterProgram.cachedLocations.exists(name))
		{
			return filterProgram.cachedLocations.get(name);
		}

		var location = GL.getUniformLocation(filterProgram.program, name);
		filterProgram.cachedLocations.set(name, location);
		return location;
	}

	private inline function getCachedShaderMaterialLocation(programHandle:ShaderMaterialProgramHandle, name:String):GLUniformLocation
	{
		if (programHandle.cachedLocations.exists(name))
		{
			return programHandle.cachedLocations.get(name);
		}

		var location = GL.getUniformLocation(programHandle.program, name);
		programHandle.cachedLocations.set(name, location);
		return location;
	}

	private inline function getCachedShaderMaterialAttributeLocation(programHandle:ShaderMaterialProgramHandle, name:String):Int
	{
		if (programHandle.cachedAttributeLocations.exists(name))
		{
			return programHandle.cachedAttributeLocations.get(name);
		}

		var location = GL.getAttribLocation(programHandle.program, name);
		programHandle.cachedAttributeLocations.set(name, location);
		return location;
	}

	private inline function intersectScissor(ax:Int, ay:Int, aw:Int, ah:Int, bx:Int, by:Int, bw:Int, bh:Int):ClipState
	{
		var left = ax > bx ? ax : bx;
		var top = ay > by ? ay : by;
		var right = (ax + aw) < (bx + bw) ? (ax + aw) : (bx + bw);
		var bottom = (ay + ah) < (by + bh) ? (ay + ah) : (by + bh);
		if (right <= left || bottom <= top)
		{
			return new ClipState(true, left, top, 0, 0);
		}

		return new ClipState(true, left, top, right - left, bottom - top);
	}

	private inline function isUniformLocationValid(location:GLUniformLocation):Bool
	{
		#if (js && html5)
		return location != null;
		#else
		return location >= 0;
		#end
	}

	private inline function restoreMainProgram():Void
	{
		useProgram(program);
		if (isUniformLocationValid(samplerLocation)) GL.uniform1i(samplerLocation, 0);
		if (isUniformLocationValid(texturedLocation)) GL.uniform1f(texturedLocation, 1.0);
		if (isUniformLocationValid(viewSizeLocation)) GL.uniform2f(viewSizeLocation, currentViewportWidth, currentViewportHeight);
		setMainMaskMode(currentMaskDrawMode);
		// Between two draws of a mask's shape the stencil stays as it is, to take the rest of the shape
		if (!currentMaskDrawMode) restoreStencilState(stencilReference);
		activeVertexBuffer = null;
		activeSelectorBuffer = null;
		activeSecondarySelectorBuffer = null;
		activeParticleInstanceBuffer = null;
		activeIndexBuffer = null;
	}

	private inline function restoreSharedBatchGeometryBindings():Void
	{
		if (program == null) return;
		if (vertexBuffer != null)
		{
			bindVertexBuffer(vertexBuffer);
		}
		if (indexBuffer != null)
		{
			bindIndexBuffer(indexBuffer);
		}
	}

	private inline function prepareStandaloneOffscreenState():Void
	{
		GL.disable(GL.CULL_FACE);
		GL.disable(GL.DEPTH_TEST);
		GL.enable(GL.BLEND);
		currentBlendMode = null;
		GL.disable(GL.SCISSOR_TEST);
		GL.disable(GL.STENCIL_TEST);
		setColorMask(true, true, true, true);
		restoreMainProgram();
	}

	private function useProgram(nextProgram:GLProgram):Void
	{
		if (currentProgramBinding == nextProgram)
		{
			#if (js && html5)
			var actualProgram:Dynamic = null;
			try
			{
				actualProgram = GL.getParameter(GL.CURRENT_PROGRAM);
			}
			catch (_:Dynamic) {}
			if (actualProgram == nextProgram) return;
			#else
			return;
			#end
		}

		GL.useProgram(nextProgram);
		currentProgramBinding = nextProgram;
	}

	private inline function setMainMaskMode(enabled:Bool):Void
	{
		currentMaskDrawMode = enabled;
		if (mainMaskMode == enabled || currentProgramBinding != program) return;
		mainMaskMode = enabled;
		if (isUniformLocationValid(maskModeLocation)) GL.uniform1f(maskModeLocation, enabled ? 1.0 : 0.0);
	}

	private inline function restoreStencilState(reference:Int):Void
	{
		stencilReference = reference;
		var enabled = reference > 0;
		if (!stencilRestoreStateDirty && currentStencilRestoreReference == reference && currentStencilRestoreEnabled == enabled) return;

		if (enabled)
		{
			GL.enable(GL.STENCIL_TEST);
			GL.stencilMask(0x00);
			GL.stencilFunc(GL.EQUAL, reference, 0xFF);
			GL.stencilOp(GL.KEEP, GL.KEEP, GL.KEEP);
		}
		else
		{
			GL.disable(GL.STENCIL_TEST);
			GL.stencilMask(0x00);
			GL.stencilOp(GL.KEEP, GL.KEEP, GL.KEEP);
		}

		currentStencilRestoreEnabled = enabled;
		currentStencilRestoreReference = reference;
		stencilRestoreStateDirty = false;
	}

	private inline function setScissorState(enabled:Bool, x:Int, y:Int, width:Int, height:Int):Void
	{
		var resolvedWidth = width >= 0 ? width : 0;
		var resolvedHeight = height >= 0 ? height : 0;
		var geometryChanged = currentScissorX != x || currentScissorY != y || currentScissorWidth != resolvedWidth || currentScissorHeight != resolvedHeight;
		var enabledChanged = currentScissorEnabled != enabled;
		if (!enabledChanged && (!enabled || !geometryChanged))
		{
			return;
		}

		var previousEnabled = currentScissorEnabled;
		currentScissorEnabled = enabled;
		currentScissorX = x;
		currentScissorY = y;
		currentScissorWidth = resolvedWidth;
		currentScissorHeight = resolvedHeight;

		if (enabled)
		{
			if (!previousEnabled) GL.enable(GL.SCISSOR_TEST);
			if (!previousEnabled || geometryChanged)
			{
				// Some drivers clip nothing at all by a box that is wholly left of the target or below it
				var left = x > 0 ? x : 0, bottom = y > 0 ? y : 0;
				var width = x + resolvedWidth - left, height = y + resolvedHeight - bottom;
				GL.scissor(left, bottom, width > 0 ? width : 0, height > 0 ? height : 0);
			}
		}
		else
		{
			if (previousEnabled) GL.disable(GL.SCISSOR_TEST);
		}
	}

	private inline function activateTextureUnit(unit:Int):Void
	{
		if (currentActiveTextureUnit == unit) return;
		GL.activeTexture(GL.TEXTURE0 + unit);
		currentActiveTextureUnit = unit;
	}

	private inline function ensureTextureUnitState(unit:Int):Void
	{
		while (currentBoundTextures.length <= unit)
		{
			currentBoundTextures.push(null);
			currentBoundTextureTargets.push(GL.TEXTURE_2D);
		}
	}

	private inline function setColorMask(red:Bool, green:Bool, blue:Bool, alpha:Bool):Void
	{
		if (!colorMaskDirty && currentColorMaskR == red && currentColorMaskG == green && currentColorMaskB == blue && currentColorMaskA == alpha)
		{
			return;
		}

		GL.colorMask(red, green, blue, alpha);
		currentColorMaskR = red;
		currentColorMaskG = green;
		currentColorMaskB = blue;
		currentColorMaskA = alpha;
		colorMaskDirty = false;
	}

	private function uploadVertexData(vertices:Float32Array, vertexCount:Int, vertexStride:Int):Void
	{
		var vertexFloatCount = vertexCount * vertexStride;
		var slot = geometryStreamIndex++;
		lastVertexUploadBytes = 0;
		uploadedVertexBuffer = uploadedSelectorBuffer = uploadedSecondarySelectorBuffer = null;
		geometryStream = null;
		if (slot < MAX_GEOMETRY_STREAMS)
		{
			while (slot >= geometryStreams.length) geometryStreams.push(new GeometryStreamHandle());
			var handle = geometryStreams[slot];
			uploadedVertexBuffer = uploadStream(handle, vertices, vertexFloatCount, true);
			if (uploadedVertexBuffer != null)
			{
				geometryStream = handle;
				return;
			}
		}
		lastVertexUploadBytes = vertexFloatCount * Float32Array.BYTES_PER_ELEMENT;
		uploadedVertexBuffer = vertexBuffer;
		ensureVertexCapacity(vertexFloatCount);
		bindVertexBuffer(vertexBuffer);

		#if (js && html5)
		var uploadVertices = vertexFloatCount == vertices.length ? vertices : vertices.subarray(0, vertexFloatCount);
		GL.bufferSubDataWEBGL(GL.ARRAY_BUFFER, 0, uploadVertices);
		#else
		if (!dynamicVertexBufferOrphaned)
		{
			GL.bufferData(GL.ARRAY_BUFFER, currentVertexCapacity * Float32Array.BYTES_PER_ELEMENT, cast null, GL.STREAM_DRAW);
			dynamicVertexBufferOrphaned = true;
		}
		var uploadVertices = resolveNativeFloatUploadData(vertices, vertexFloatCount);
		GL.bufferSubData(GL.ARRAY_BUFFER, 0, vertexFloatCount * Float32Array.BYTES_PER_ELEMENT, uploadVertices);
		#end
	}

	/**
		Sends what is not as it was in the stream's last frame, and returns its buffer, bound. Null where the streams hold as much
		as they may: it goes out whole then, through a buffer that every such batch shares.
	**/
	private function uploadStream(handle:GeometryStreamHandle, source:Float32Array, count:Int, vertices:Bool = false):GLBuffer
	{
		var stream = handle.stream, more = stream.capacityFor(count) - stream.capacityFor(0);
		if (streamedFloats + more > MAX_STREAMED_FLOATS) return null;
		try
		{
			var changed = stream.update(source, count);
			streamedFloats += more;
			if (handle.buffer == null)
			{
				handle.buffer = resources.createBuffer();
				if (handle.buffer == null) throw new RenderError('Could not allocate geometry stream buffer.');
			}
			if (vertices) bindVertexBuffer(handle.buffer);
			else bindArrayBuffer(handle.buffer);
			if (stream.storageChanged || changed == count)
			{
				#if (js && html5)
				GL.bufferDataWEBGL(GL.ARRAY_BUFFER, stream.data.byteLength, GL.DYNAMIC_DRAW);
				#else
				GL.bufferData(GL.ARRAY_BUFFER, stream.data.byteLength, cast null, GL.DYNAMIC_DRAW);
				#end
			}
			sendChanges(stream, source);
			lastVertexUploadBytes += changed * Float32Array.BYTES_PER_ELEMENT;
			return handle.buffer;
		}
		catch (error:Dynamic)
		{
			// update() has already changed the shadow. Force a full upload on retry,
			// even when the caller submits exactly the same source next frame.
			stream.invalidate();
			lastVertexUploadBytes = 0;
			throw error;
		}
	}

	/** Sends the ranges that changed to the buffer that is bound. **/
	private function sendChanges(stream:gx.rendering.GeometryStream, source:Float32Array):Void
	{
		for (range in 0...stream.ranges)
		{
			var start = stream.rangeStart(range), end = stream.rangeEnd(range), byteOffset = start * Float32Array.BYTES_PER_ELEMENT;
			#if (js && html5)
			GL.bufferSubDataWEBGL(GL.ARRAY_BUFFER, byteOffset, source.subarray(start, end));
			#else
			// Lime's pointer includes the view offset. No temporary array or native copy.
			GL.bufferSubData(GL.ARRAY_BUFFER, byteOffset, (end - start) * Float32Array.BYTES_PER_ELEMENT, DataPointer.fromArrayBufferView(source) + byteOffset);
			#end
		}
	}

	private function forgetGeometryStreams():Void
	{
		geometryStreams.resize(0);
		streamedFloats = 0;
		geometryStream = null;
		uploadedVertexBuffer = uploadedSelectorBuffer = uploadedSecondarySelectorBuffer = null;
	}

	private function uploadStandaloneVertexData(buffer:GLBuffer, vertices:Float32Array, vertexCount:Int, vertexStride:Int):Void
	{
		var vertexFloatCount = vertexCount * vertexStride;
		bindArrayBuffer(buffer);

		#if (js && html5)
		var uploadVertices = vertexFloatCount == vertices.length ? vertices : vertices.subarray(0, vertexFloatCount);
		GL.bufferSubDataWEBGL(GL.ARRAY_BUFFER, 0, uploadVertices);
		#else
		var uploadVertices = resolveNativeFloatUploadData(vertices, vertexFloatCount);
		GL.bufferSubData(GL.ARRAY_BUFFER, 0, vertexFloatCount * Float32Array.BYTES_PER_ELEMENT, uploadVertices);
		#end
	}

	private function uploadParticleInstanceData(instanceData:Float32Array, instanceCount:Int):Void
	{
		ensureParticleInstanceCapacity(instanceCount);
		bindParticleInstanceBuffer(particleInstanceBuffer);

		var instanceFloatCount = instanceCount * ParticleBatch.INSTANCE_FLOATS;
		if (profilingEnabled)
		{
			frameMetrics.vertexUploadBytes += instanceFloatCount * Float32Array.BYTES_PER_ELEMENT;
		}

		var uploadStartUs = profilingEnabled ? nowUs() : 0.0;
		#if (js && html5)
		var uploadData = instanceFloatCount == instanceData.length ? instanceData : instanceData.subarray(0, instanceFloatCount);
		GL.bufferSubDataWEBGL(GL.ARRAY_BUFFER, 0, uploadData);
		#else
		if (!dynamicParticleInstanceBufferOrphaned)
		{
			GL.bufferData(GL.ARRAY_BUFFER, currentParticleInstanceCapacity * ParticleBatch.INSTANCE_FLOATS * Float32Array.BYTES_PER_ELEMENT, cast null, GL.STREAM_DRAW);
			dynamicParticleInstanceBufferOrphaned = true;
		}
		var uploadData = resolveNativeFloatUploadData(instanceData, instanceFloatCount);
		GL.bufferSubData(GL.ARRAY_BUFFER, 0, instanceFloatCount * Float32Array.BYTES_PER_ELEMENT, uploadData);
		#end
		if (profilingEnabled)
		{
			frameMetrics.vertexUploadUs += nowUs() - uploadStartUs;
		}
	}

	private static inline function nowUs():Float
	{
		return TimeTools.nowMicroseconds();
	}

	private inline function writeFilteredVertex(vertices:Float32Array, offset:Int, transform:Matrix, localX:Float, localY:Float, u:Float, v:Float, colorValue:Float):Void
	{
		var stageX = transform.a * localX + transform.c * localY + transform.tx;
		var stageY = transform.b * localX + transform.d * localY + transform.ty;

		vertices[offset] = stageX;
		vertices[offset + 1] = stageY;
		vertices[offset + 2] = u;
		vertices[offset + 3] = v;
		vertices[offset + 4] = colorValue;
		vertices[offset + 5] = colorValue;
		vertices[offset + 6] = colorValue;
		vertices[offset + 7] = colorValue;
	}

	private inline function writeProjectedTexturedVertex(vertices:Float32Array, offset:Int, transform:Matrix, projection:Projection3D, localX:Float, localY:Float,
			u:Float, v:Float, colorValue:Float):Void
	{
		projection.writeProjectedPosition(vertices, offset, transform, localX, localY);
		vertices[offset + 2] = u;
		vertices[offset + 3] = v;
		vertices[offset + 4] = colorValue;
		vertices[offset + 5] = colorValue;
		vertices[offset + 6] = colorValue;
		vertices[offset + 7] = colorValue;
	}

	private inline function writeRawFilteredVertex(vertices:Float32Array, offset:Int, x:Float, y:Float, u:Float, v:Float, colorValue:Float):Void
	{
		vertices[offset] = x;
		vertices[offset + 1] = y;
		vertices[offset + 2] = u;
		vertices[offset + 3] = v;
		vertices[offset + 4] = colorValue;
		vertices[offset + 5] = colorValue;
		vertices[offset + 6] = colorValue;
		vertices[offset + 7] = colorValue;
	}

	private static inline var DIRECT_MESH_VERTEX_SHADER:String = "
attribute vec2 a_position;
attribute vec2 a_texCoord;
attribute vec4 a_color;
uniform vec2 u_viewSize;
uniform vec3 u_modelX;
uniform vec3 u_modelY;
varying vec2 v_texCoord;
varying vec4 v_color;
void main() {
	float stageX = dot(u_modelX, vec3(a_position, 1.0));
	float stageY = dot(u_modelY, vec3(a_position, 1.0));
	vec2 clip = vec2((stageX / u_viewSize.x) * 2.0 - 1.0, 1.0 - (stageY / u_viewSize.y) * 2.0);
	gl_Position = vec4(clip, 0.0, 1.0);
	v_texCoord = a_texCoord;
	v_color = a_color;
}";

	private static inline var DIRECT_MESH_FRAGMENT_SHADER:String = "
#ifdef GL_ES
precision mediump float;
#endif
varying vec2 v_texCoord;
varying vec4 v_color;
uniform sampler2D u_texture;
uniform float u_alpha;
uniform float u_textured;
uniform float u_texturePma;
uniform float u_maskMode;
void main() {
	vec4 vertexColor = vec4(v_color.rgb * v_color.a, v_color.a) * u_alpha;
	vec4 outputColor = vertexColor;
	if (u_textured > 0.5) {
		vec4 texColor = texture2D(u_texture, v_texCoord);
		texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);
		outputColor = texColor * vertexColor;
	}
	if (u_maskMode > 0.5 && outputColor.a <= 0.001) discard;
	gl_FragColor = outputColor;
}";

	private static inline var VERTEX_SHADER:String = "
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

private static inline var FRAGMENT_SHADER:String = "
#ifdef GL_ES
precision mediump float;
#endif
varying vec2 v_texCoord;
varying vec4 v_color;
uniform sampler2D u_texture;
uniform float u_textured;
uniform float u_texturePma;
uniform float u_maskMode;
void main() {
	vec4 outputColor = v_color;
	if (u_textured > 0.5) {
		vec4 texColor = texture2D(u_texture, v_texCoord);
		texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);
		outputColor = texColor * v_color;
	}
	if (u_maskMode > 0.5 && outputColor.a <= 0.001) discard;
	gl_FragColor = outputColor;
}";

	private static inline var SIMPLE_QUAD_VERTEX_SHADER:String = "
attribute vec2 a_positionUnit;
attribute vec2 a_texCoordUnit;
uniform vec2 u_viewSize;
uniform vec4 u_localRect;
uniform vec4 u_uvRect;
uniform vec3 u_modelX;
uniform vec3 u_modelY;
varying vec2 v_texCoord;
void main() {
	vec2 localPosition = vec2(
		u_localRect.x + a_positionUnit.x * u_localRect.z,
		u_localRect.y + a_positionUnit.y * u_localRect.w
	);
	float stageX = dot(u_modelX, vec3(localPosition, 1.0));
	float stageY = dot(u_modelY, vec3(localPosition, 1.0));
	vec2 clip = vec2((stageX / u_viewSize.x) * 2.0 - 1.0, 1.0 - (stageY / u_viewSize.y) * 2.0);
	gl_Position = vec4(clip, 0.0, 1.0);
	v_texCoord = u_uvRect.xy + a_texCoordUnit * u_uvRect.zw;
}";

	private static inline var SIMPLE_QUAD_FRAGMENT_SHADER:String = "
#ifdef GL_ES
precision mediump float;
#endif
varying vec2 v_texCoord;
uniform vec4 u_color;
uniform sampler2D u_texture;
uniform float u_textured;
uniform float u_texturePma;
uniform float u_maskMode;
void main() {
	vec4 outputColor = u_color;
	if (u_textured > 0.5) {
		vec4 texColor = texture2D(u_texture, v_texCoord);
		texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);
		outputColor = texColor * u_color;
	}
	if (u_maskMode > 0.5 && outputColor.a <= 0.001) discard;
	gl_FragColor = outputColor;
}";

	private static inline var VIDEO_YUV_FRAGMENT_SHADER:String = "
#ifdef GL_ES
precision mediump float;
#endif
varying vec2 v_texCoord;
uniform vec4 u_color;
uniform sampler2D u_textureY;
uniform sampler2D u_textureUV;
uniform vec4 u_yuvRed;
uniform vec4 u_yuvGreen;
uniform vec4 u_yuvBlue;
uniform float u_maskMode;
void main() {
	float sampleY = texture2D(u_textureY, v_texCoord).r;
	vec2 sampleUV = texture2D(u_textureUV, v_texCoord).rg;
	vec4 samples = vec4(sampleY, sampleUV, 1.0);
	float r = dot(u_yuvRed, samples);
	float g = dot(u_yuvGreen, samples);
	float b = dot(u_yuvBlue, samples);
	vec4 outputColor = vec4(r, g, b, 1.0) * u_color;
	if (u_maskMode > 0.5 && outputColor.a <= 0.001) discard;
	gl_FragColor = outputColor;
}";

	private static inline var FILTER_QUAD_VERTEX_SHADER:String = "
attribute vec2 a_positionUnit;
attribute vec2 a_texCoordUnit;
uniform vec2 u_viewSize;
uniform vec4 u_localRect;
uniform vec4 u_uvRect;
uniform vec3 u_modelX;
uniform vec3 u_modelY;
uniform vec4 u_color;
varying vec2 v_texCoord;
varying vec4 v_color;
void main() {
	vec2 localPosition = vec2(
		u_localRect.x + a_positionUnit.x * u_localRect.z,
		u_localRect.y + a_positionUnit.y * u_localRect.w
	);
	float stageX = dot(u_modelX, vec3(localPosition, 1.0));
	float stageY = dot(u_modelY, vec3(localPosition, 1.0));
	vec2 clip = vec2((stageX / u_viewSize.x) * 2.0 - 1.0, 1.0 - (stageY / u_viewSize.y) * 2.0);
	gl_Position = vec4(clip, 0.0, 1.0);
	v_texCoord = u_uvRect.xy + a_texCoordUnit * u_uvRect.zw;
	v_color = u_color;
}";
}

/** Non-owning context adapter; texture ownership transfers only at finish(). */
@:access(gx._internal.lime.rendering.GLRenderContext)
private class GLTextureUploadSession implements gx.rendering.ITextureUploadSession
{
	private var spec:gx.rendering.TextureUploadSpec;
	private var context:GLRenderContext;
	private var texture:Texture;
	private var handle:TextureHandle;
	private var generation:Int;
	private var rows:Int = 0;
	private var viewBytes:Bytes;
	private var view:UInt8Array;
	private var viewOffset:Int = -1;
	private var viewLength:Int = 0;
	public var uploadedRows(get, never):Int;
	private function get_uploadedRows():Int return rows;
	public var valid(get, never):Bool;
	private function get_valid():Bool return texture != null && !texture.data.disposed
		&& context.getTextureGeneration() == generation && context.textureHandles.get(texture.data) == handle
		&& texture.data.width == handle.width && texture.data.height == handle.height && texture.data.contentRevision == 0;
	public function new(context:GLRenderContext, texture:Texture, handle:TextureHandle, generation:Int, spec:gx.rendering.TextureUploadSpec)
	{
		this.spec = spec;
		this.context = context; this.texture = texture; this.handle = handle; this.generation = generation;
	}
	private function requireValid():Void
	{
		if (context.isFrameActive()) throw new StateError("Strip uploads must occur outside rendering.");
		if (!valid) throw new StateError("Strip upload session is closed or invalidated.");
	}
	public function uploadRows(bytes:Bytes, offset:Int, count:Int):Void
	{
		requireValid();
		var stride = spec.rowBytes;
		if (bytes == null || count <= 0 || count > spec.rowCount - rows || offset < 0 || count > Std.int(bytes.length / stride)
			|| offset > bytes.length - count * stride) throw new ArgumentError("Invalid strip upload range.");
		context.bindTexture0(cast handle.native); GL.pixelStorei(GL.UNPACK_ALIGNMENT, 1); context.drainGlErrors();
		// Reuse the buffer view for repeated strip ranges; it never copies the payload.
		if (viewBytes != bytes || viewOffset != offset || viewLength != count * stride)
		{
			viewBytes = bytes; viewOffset = offset; viewLength = count * stride;
			view = UInt8Array.fromBytes(bytes, offset, viewLength);
		}
		if (spec.isCompressed)
		{
			var y = rows * spec.blockHeight;
			var height = Std.int(Math.min(count * 1.0 * spec.blockHeight, handle.height - y));
			#if (js && html5)
			GL.compressedTexSubImage2DWEBGL(GL.TEXTURE_2D, 0, 0, y, handle.width, height, spec.internalFormat, view);
			#else
			GL.compressedTexSubImage2D(GL.TEXTURE_2D, 0, 0, y, handle.width, height, spec.internalFormat, count * stride, DataPointer.fromArrayBufferView(view));
			#end
		}
		else context.glTexSubImage2DCompat(GL.TEXTURE_2D, 0, 0, rows, handle.width, count, GL.RGBA, GL.UNSIGNED_BYTE, view);
		var error = GL.getError();
		if (error != GL.NO_ERROR) throw new RenderError("Strip upload failed: " + error);
		rows += count; context.textureUploadCount++;
	}
	public function finish():Texture
	{
		requireValid();
		if (rows != spec.rowCount) throw new StateError("Cannot publish an incomplete strip upload.");
		handle.uploadPending = false; handle.sourceRevision = texture.data.contentRevision;
		viewBytes = null; view = null;
		var result = texture; texture = null; return result;
	}
	public function cancel():Void
	{
		if (texture == null) return;
		if (context.isFrameActive()) throw new StateError("Cancel strip uploads outside rendering.");
		viewBytes = null; view = null;
		texture.dispose(); texture = null;
	}
}



