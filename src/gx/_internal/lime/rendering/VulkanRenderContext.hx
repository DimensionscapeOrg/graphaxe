package gx._internal.lime.rendering;

import haxe.Int64;
import haxe.ds.IntMap;
import haxe.ds.ObjectMap;
import haxe.ds.StringMap;
import haxe.io.Bytes;
import lime.app.VSyncMode;
import lime.graphics.VulkanRenderContext as LimeVulkanRenderContext;
import lime.graphics.vulkan.VK;
import lime.graphics.vulkan.VKAcquireResult;
import lime.graphics.vulkan.VKCommandBuffer;
import lime.graphics.vulkan.VKCommandPool;
import lime.graphics.vulkan.VKDescriptorPool;
import lime.graphics.vulkan.VKDescriptorPoolSize;
import lime.graphics.vulkan.VKDescriptorSet;
import lime.graphics.vulkan.VKDescriptorSetLayout;
import lime.graphics.vulkan.VKDescriptorSetLayoutBinding;
import lime.graphics.vulkan.VKDevice;
import lime.graphics.vulkan.VKFence;
import lime.graphics.vulkan.VKFramebuffer;
import lime.graphics.vulkan.VKGraphicsPipelineInfo;
import lime.graphics.vulkan.VKImage;
import lime.graphics.vulkan.VKImageView;
import lime.graphics.vulkan.VKInstance;
import lime.graphics.vulkan.VKPipeline;
import lime.graphics.vulkan.VKPipelineLayout;
import lime.graphics.vulkan.VKPhysicalDevice;
import lime.graphics.vulkan.VKQueueFamilyInfo;
import lime.graphics.vulkan.VKRenderPass;
import lime.graphics.vulkan.VKSampler;
import lime.graphics.vulkan.VKSemaphore;
import lime.graphics.vulkan.VKShaderModule;
import lime.graphics.vulkan.VKSurface;
import lime.graphics.vulkan.VKSwapchain;
import lime.graphics.vulkan.VKVertexAttribute;
import lime.graphics.vulkan.VKVertexBinding;
import lime.graphics.vulkan.VKBuffer;
import lime.ui.Window as LimeWindow;
import lime.utils.Float32Array;
import lime.utils.UInt16Array;
import lime.utils.UInt8Array;
import gx.assets.PackedTextureVariantFamily;
import gx.display.BlendMode;
import gx.display.BitmapData;
import gx.display.Mesh;
import gx.display.MeshBatch;
import gx.errors.ArgumentError;
import gx.errors.RenderError;
import gx.filters.ColorMatrixFilter;
import gx.filters.CompositeFilter;
import gx.filters.FilterTextureInput;
import gx.filters.FilterUniform;
import gx.filters.FragmentFilter;
import gx.filters.FXAAFilter;
import gx.gpu.GPUBackend;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.particles.ParticleBatch;
import gx.rendering.BatchTextureInfo;
import gx.rendering.GraphicsProfile;
import gx.rendering.ClipPixels;
import gx.rendering.Material;
import gx.rendering.Projection3D;
import gx.rendering.RenderBatchKind;
import gx.rendering.RenderContext;
import gx.rendering.RenderDescriptorTools;
import gx.rendering.RenderPhaseMetrics;
import gx.rendering.RenderPlan;
import gx.rendering.RenderTarget;
import gx.rendering.SamplerState;
import gx.rendering.SDFMaterial;
import gx.rendering.ShaderDescriptor;
import gx.rendering.ShaderMaterial;
import gx.rendering.ShaderTextureInput;
import gx.rendering.ShaderUniform;
import gx.rendering.ShaderUniformType;
import gx.rendering.TextureHandle;
import gx.rendering.TextureBatchMode;
import gx.rendering.IndexData;
import gx.rendering.VertexDataAttribute;
import gx.rendering.VertexData;
import gx.rendering.VertexDataFormat;
import gx.rendering.VulkanShaderArtifact;
import gx.rendering.macros.VulkanFilterFragment;
import gx.runtime.Viewport;
import gx._internal.lime.rendering.vulkan.VulkanDepthStencilResource;
import gx._internal.lime.rendering.vulkan.VulkanPassState;
import gx._internal.lime.rendering.vulkan.VulkanRenderTargetResource;
import gx._internal.lime.rendering.vulkan.VulkanShaderAssets;
import gx._internal.lime.rendering.vulkan.VulkanTextureArrayResource;
import gx._internal.lime.rendering.vulkan.VulkanTextureResource;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureData;
import gx.textures._internal.TextureArrayUploadState.TextureArrayRegionUpdate;
import gx.textures.TextureSmoothing;
import gx.utils.Color;
import gx.utils.TimeTools;
import gx.video.Video;
import gx.video._internal.NativeVideoFrameMode;
import gx.video._internal.NativeVideoRenderPath;
import gx.video._internal.NativeVideoRenderSelector;

private typedef VulkanTextureCopyRegion = {
	var layer:Int;
	var x:Int;
	var y:Int;
	var width:Int;
	var height:Int;
	var offset:Int;
}

private typedef VulkanGeometryBytes =
{
	var vertexBytes:Bytes;
	var indexBytes:Bytes;
}

private typedef VulkanRetainedBatch =
{
	var blendMode:BlendMode;
	var descriptorSet:VKDescriptorSet;
	var indexBuffer:VKBuffer;
	var indexCount:Int;
	var pipeline:VKPipeline;
	var quadCount:Int;
	var resource:VulkanTextureResource;
	var samplerState:SamplerState;
	var texture:Texture;
	var textureHandle:TextureHandle;
	var texturePma:Bool;
	var vertexBuffer:VKBuffer;
}

class VulkanRenderContext implements RenderContext
{
	private static inline var FLOATS_PER_QUAD_VERTEX:Int = 8;
	private static inline var FLOATS_PER_MULTI_SAMPLER_VERTEX:Int = 9;
	private static inline var MAX_PARTICLE_FALLBACK_QUADS:Int = IndexData.MAX_QUADS;
	private static inline var QUAD_VERTEX_STRIDE_BYTES:Int = FLOATS_PER_QUAD_VERTEX * 4;
	private static inline var MULTI_SAMPLER_VERTEX_STRIDE_BYTES:Int = FLOATS_PER_MULTI_SAMPLER_VERTEX * 4;
	private static inline var PARTICLE_INSTANCE_STRIDE_BYTES:Int = ParticleBatch.INSTANCE_FLOATS * 4;
	private static inline var PARTICLE_PUSH_CONSTANT_BYTES:Int = 96;
	private static inline var PARTICLE_UNIT_VERTEX_STRIDE_BYTES:Int = 4 * 4;
	private static inline var PARTICLE_UNIT_VERTEX_BUFFER_BYTES:Int = PARTICLE_UNIT_VERTEX_STRIDE_BYTES * 4;
	private static inline var QUAD_VERTEX_BUFFER_BYTES:Int = QUAD_VERTEX_STRIDE_BYTES * 4;
	private static inline var QUAD_INDEX_BUFFER_BYTES:Int = 6 * 2;
	private static inline var VULKAN_BATCH_TEXTURE_SLOTS:Int = 16;
	private static inline var COLOR_MATRIX_UNIFORM_BYTES:Int = 96;
	private static inline var FILTER_UNIFORM_BYTES:Int = 384;
	private static inline var FILTER_BLUR_PASS:String = "blur-pass";
	private static inline var FILTER_COMPOSITE:String = "composite";
	private static inline var FILTER_GLOW_COMPOSITE:String = "glow-composite";
	private static inline var FILTER_SINGLE_PASS_BLUR:String = "single-pass-blur";
	private static inline var FILTER_SINGLE_PASS_GLOW:String = "single-pass-glow";
	private static inline var FILTER_SMAA_BLEND:String = "smaa-blend";
	private static inline var FILTER_SMAA_EDGE:String = "smaa-edge";
	private static inline var FILTER_SMAA_NEIGHBORHOOD:String = "smaa-neighborhood";
	private static inline var FILTER_SHOWCASE_GODRAY:String = "showcase-godray";
	private static inline var FILTER_SHOWCASE_GRAVITY:String = "showcase-gravity";
	private static inline var FILTER_SHOWCASE_SHOCKWAVE:String = "showcase-shockwave";
	private static inline var FILTER_SHOWCASE_WAVE:String = "showcase-wave";
	private static inline var FXAA_UNIFORM_BYTES:Int = 32;
	private static inline var SDF_UNIFORM_BYTES:Int = 64;
	private static inline var SDF_ARRAY_UNIFORM_BYTES:Int = 80;
	private static inline var SDF_MULTI_UNIFORM_BYTES:Int = 128;
	private static inline var SHADER_MATERIAL_MAX_TEXTURE_INPUTS:Int = 4;
	private static inline var SHADER_MATERIAL_SETS_A_POOL:Int = 512;
	private static inline var SHADER_MATERIAL_UNIFORM_BYTES:Int = 1024;
	private static inline var QUAD_PUSH_CONSTANT_BYTES:Int = 16;
	private static inline var MULTI_SAMPLER_PUSH_CONSTANT_BYTES:Int = 80;
	private static inline var TEXTURE_DESCRIPTOR_POOL_CAPACITY:Int = 4096;
	private static inline var MULTI_SAMPLER_DESCRIPTOR_SET_CAPACITY:Int = 512;
	private static inline var COLOR_MATRIX_DESCRIPTOR_SET_CAPACITY:Int = 256;
	private static inline var FILTER_DESCRIPTOR_SET_CAPACITY:Int = 512;
	private static inline var STENCIL_MODE_DISABLED:Int = 0;
	private static inline var STENCIL_MODE_TEST:Int = 1;
	private static inline var STENCIL_MODE_INCREMENT:Int = 2;
	private static inline var STENCIL_MODE_DECREMENT:Int = 3;
	private static inline var STENCIL_MODE_REPLACE_ONE:Int = 4;
	private static inline var STENCIL_MODE_CLEAR_ZERO:Int = 5;

	private var currentClearAlpha:Float = 0.0;
	private var currentClearColor:Int = 0x000000;
	private var currentColorWriteMask:Int = VK.COLOR_COMPONENT_RGBA_BITS;
	private var defaultSamplerState:SamplerState;
	private var contextGeneration:Int = 1;
	private var captureRetainedFrame:Bool = false;
	private var captureRetainedSupported:Bool = true;
	private var captureSceneRevision:Int = -1;
	private var currentDepthStencilResource:VulkanDepthStencilResource;
	private var currentFramebuffer:VKFramebuffer;
	private var currentImageIndex:Int = -1;
	/** While `drawTextureToTexture` draws: colors are taken as they are. */
	private var copiesTexels:Bool = false;
	/** The texture that is drawn onto now, where it isn't a render target. */
	private var drawnOntoImage:VKImage;
	private var currentMaskDrawMode:Bool = false;
	private var currentPassHeight:Int = 0;
	private var currentPassRenderPass:VKRenderPass;
	private var currentPassWidth:Int = 0;
	private var currentRenderTargetResource:VulkanRenderTargetResource;
	private var currentScissorEnabled:Bool = false;
	private var currentScissorHeight:Int = 0;
	private var currentScissorWidth:Int = 0;
	private var currentScissorX:Int = 0;
	private var currentScissorY:Int = 0;
	private var currentStencilMode:Int = STENCIL_MODE_DISABLED;
	private var currentStencilReference:Int = 0;
	private var currentViewport:Viewport;
	private var externalDrawStateStack:Array<VulkanPassState> = [];
	private var cachedPipelineStateColorWriteMask:Int = -1;
	private var cachedPipelineStateMaskDrawMode:Bool = false;
	private var cachedPipelineStatePrefix:String;
	private var cachedPipelineStateRenderPass:VKRenderPass;
	private var cachedPipelineStateStencilMode:Int = -1;
	private var cachedPipelineStateStencilReference:Int = -1;
	private var boundDescriptorLayout:VKPipelineLayout;
	private var boundDescriptorSet:VKDescriptorSet;
	private var boundIndexBuffer:VKBuffer;
	private var boundPipeline:VKPipeline;
	private var boundVertexBuffer:VKBuffer;
	private var boundVertexBufferOffsetBytes:Int = -1;
	private var lastQuadPushConstantsLayout:VKPipelineLayout;
	private var lastQuadPushConstantsMask:Bool = false;
	private var lastQuadPushConstantsPma:Float = -1.0;
	private var lastQuadPushConstantsValid:Bool = false;
	private var detectedGraphicsProfile:GraphicsProfile = GraphicsProfile.STANDARD;
	private var descriptorPool:VKDescriptorPool;
	private var descriptorSetLayout:VKDescriptorSetLayout;
	private var drawCallCount:Int = 0;
	private var debugDrawLimit:Int = -1;
	private var debugFrameDrawCount:Int = 0;
	private var deferredFrameTextureResources:Array<VulkanTextureResource>;
	private var deferredFrameTextureArrayResources:Array<VulkanTextureArrayResource>;
	private var deferredFrameRenderTargetResources:Array<VulkanRenderTargetResource>;
	private var deferredFrameUploadBuffers:Array<VKBuffer>;
	private var frameActive:Bool = false;
	private var frameFenceResetWithoutSubmit:Bool = false;
	private var frameShouldClear:Bool = true;
	private var frameMetrics:RenderPhaseMetrics;
	private var graphicsProfileSummary:String = "Vulkan bootstrap";
	private var inFlightFence:VKFence;
	private var imageAcquiredSemaphore:VKSemaphore;
	private var imageViews:Array<VKImageView>;
	private var instance:VKInstance;
	private var mainDepthStencilResource:VulkanDepthStencilResource;
	private var maxRenderTargetSamples:Int = 1;
	private var nativeWindow:LimeWindow;
	private var physicalDevice:VKPhysicalDevice;
	private var plan:RenderPlan;
	private var profilingEnabled:Bool = false;
	private var offscreenClearRenderPass:VKRenderPass;
	private var offscreenClearRenderPasses:IntMap<VKRenderPass>;
	private var offscreenLoadRenderPass:VKRenderPass;
	private var offscreenLoadRenderPasses:IntMap<VKRenderPass>;
	private var batchIndexBuffer:VKBuffer;
	private var batchIndexCapacityBytes:Int = 0;
	private var batchIndexOffsetBytes:Int = 0;
	private var batchIndexUploadBytes:Bytes;
	private var batchIndexUploadDirtyBytes:Int = 0;
	private var batchIndexWriteCursorBytes:Int = 0;
	private var batchVertexBuffer:VKBuffer;
	private var batchVertexCapacityBytes:Int = 0;
	private var batchVertexOffsetBytes:Int = 0;
	private var batchVertexUploadBytes:Bytes;
	private var batchVertexUploadDirtyBytes:Int = 0;
	private var batchVertexWriteCursorBytes:Int = 0;
	private var particleFallbackIndices:UInt16Array;
	private var particleFallbackIndexQuadCapacity:Int = 0;
	private var particleFallbackVertices:Float32Array;
	private var particleArrayFragmentShader:VKShaderModule;
	private var particleArrayPipelineLayout:VKPipelineLayout;
	private var particleArrayPipelines:StringMap<VKPipeline>;
	private var particleFragmentShader:VKShaderModule;
	private var particleIndexBuffer:VKBuffer;
	private var particleMultiFragmentShader:VKShaderModule;
	private var particleMultiVertexShader:VKShaderModule;
	private var particleMultiPipelineLayout:VKPipelineLayout;
	private var particleMultiPipelines:StringMap<VKPipeline>;
	private var particlePipelineLayout:VKPipelineLayout;
	private var particlePipelines:StringMap<VKPipeline>;
	private var particleUnitVertexBuffer:VKBuffer;
	private var particleVertexShader:VKShaderModule;
	private var videoQuadIndices:UInt16Array;
	private var videoQuadVertices:Float32Array;
	private var videoLinearSamplerState:SamplerState;
	private var videoNearestSamplerState:SamplerState;
	private var nativeVideoDirectYuvTargetSupported:Bool = true;
	private var nativeVideoGpuCompositionSupported:Bool = true;
	private var videoYuvDescriptorCursor:Int = 0;
	private var videoYuvDescriptorPool:VKDescriptorPool;
	private var videoYuvDescriptorSetLayout:VKDescriptorSetLayout;
	private var videoYuvDescriptorSets:Array<VKDescriptorSet>;
	private var videoYuvFragmentShader:VKShaderModule;
	private var videoYuvPipelineLayout:VKPipelineLayout;
	private var videoYuvPipelines:StringMap<VKPipeline>;
	private var clipStateStack:Array<ClipState>;
	private var multiSamplerDescriptorCursor:Int = 0;
	private var multiSamplerDescriptorPool:VKDescriptorPool;
	private var multiSamplerDescriptorSetLayout:VKDescriptorSetLayout;
	private var multiSamplerDescriptorSets:Array<VKDescriptorSet>;
	private var multiSamplerFragmentShader:VKShaderModule;
	private var multiSamplerPipelineLayout:VKPipelineLayout;
	private var multiSamplerPipelines:StringMap<VKPipeline>;
	private var multiSamplerVertexShader:VKShaderModule;
	private var textureArrayDescriptorCursor:Int = 0;
	private var textureArrayDescriptorPool:VKDescriptorPool;
	private var textureArrayDescriptorSetLayout:VKDescriptorSetLayout;
	private var textureArrayDescriptorSets:Array<VKDescriptorSet>;
	private var textureArrayFragmentShader:VKShaderModule;
	private var textureArrayPipelineLayout:VKPipelineLayout;
	private var textureArrayPipelines:StringMap<VKPipeline>;
	private var quadDescriptorSets:Array<VKDescriptorSet>;
	private var quadIndexBuffer:lime.graphics.vulkan.VKBuffer;
	private var quadMaskFragmentShader:VKShaderModule;
	private var quadPipelineLayout:VKPipelineLayout;
	private var quadPipelines:StringMap<VKPipeline>;
	private var quadVertexBuffer:lime.graphics.vulkan.VKBuffer;
	private var quadFragmentShader:VKShaderModule;
	private var quadVertexShader:VKShaderModule;
	private var colorMatrixDescriptorCursor:Int = 0;
	private var colorMatrixDescriptorPool:VKDescriptorPool;
	private var colorMatrixDescriptorSetLayout:VKDescriptorSetLayout;
	private var colorMatrixDescriptorSets:Array<VKDescriptorSet>;
	private var colorMatrixFragmentShader:VKShaderModule;
	private var colorMatrixMaskFragmentShader:VKShaderModule;
	private var colorMatrixPipelineLayout:VKPipelineLayout;
	private var colorMatrixPipelines:StringMap<VKPipeline>;
	private var colorMatrixUniformRingBuffer:VKBuffer;
	private var colorMatrixUniformRingDirtyBytes:Int = 0;
	private var colorMatrixUniformRingBytes:Bytes;
	private var colorMatrixUniformRingStride:Int = 0;
	private var colorMatrixUniformBuffers:Array<VKBuffer>;
	private var filterDescriptorCursor:Int = 0;
	private var filterDescriptorPool:VKDescriptorPool;
	private var filterDescriptorSetLayout:VKDescriptorSetLayout;
	private var filterDescriptorSets:Array<VKDescriptorSet>;
	private var filterFragmentShaders:StringMap<VKShaderModule>;
	private var filterPipelineLayout:VKPipelineLayout;
	private var filterPipelines:StringMap<VKPipeline>;
	private var filterUniformRingBuffer:VKBuffer;
	private var filterUniformRingDirtyBytes:Int = 0;
	private var filterUniformRingBytes:Bytes;
	private var filterUniformRingStride:Int = 0;
	private var filterUniformBuffers:Array<VKBuffer>;
	private var fxaaDescriptorCursor:Int = 0;
	private var fxaaDescriptorPool:VKDescriptorPool;
	private var fxaaDescriptorSetLayout:VKDescriptorSetLayout;
	private var fxaaDescriptorSets:Array<VKDescriptorSet>;
	private var fxaaFragmentShader:VKShaderModule;
	private var fxaaPipelineLayout:VKPipelineLayout;
	private var fxaaPipelines:StringMap<VKPipeline>;
	private var fxaaUniformBuffers:Array<VKBuffer>;
	private static final QUAD_CORNERS:Array<Int> = [0, 1, 2, 0, 2, 3];

	private var canonicalIndices:UInt16Array;
	private var sdfDescriptorCursor:Int = 0;
	private var sdfDescriptorPool:VKDescriptorPool;
	private var sdfDescriptorSetLayout:VKDescriptorSetLayout;
	private var sdfDescriptorSets:Array<VKDescriptorSet>;
	private var sdfFragmentShader:VKShaderModule;
	private var sdfTextureArrayDescriptorCursor:Int = 0;
	private var sdfTextureArrayDescriptorPool:VKDescriptorPool;
	private var sdfTextureArrayDescriptorSetLayout:VKDescriptorSetLayout;
	private var sdfTextureArrayDescriptorSets:Array<VKDescriptorSet>;
	private var sdfTextureArrayFragmentShader:VKShaderModule;
	private var sdfTextureArrayPipelineLayout:VKPipelineLayout;
	private var sdfTextureArrayPipelines:StringMap<VKPipeline>;
	private var sdfTextureArrayUniformBuffers:Array<VKBuffer>;
	private var sdfMultiSamplerDescriptorCursor:Int = 0;
	private var sdfMultiSamplerDescriptorPool:VKDescriptorPool;
	private var sdfMultiSamplerDescriptorSetLayout:VKDescriptorSetLayout;
	private var sdfMultiSamplerDescriptorSets:Array<VKDescriptorSet>;
	private var sdfMultiSamplerFragmentShader:VKShaderModule;
	private var sdfMultiSamplerPipelineLayout:VKPipelineLayout;
	private var sdfMultiSamplerPipelines:StringMap<VKPipeline>;
	private var sdfMultiSamplerUniformBuffers:Array<VKBuffer>;
	private var sdfPipelineLayout:VKPipelineLayout;
	private var sdfPipelines:StringMap<VKPipeline>;
	private var sdfUniformBuffers:Array<VKBuffer>;
	private var shaderMaterialDescriptorCursor:Int = 0;
	private var filtersWithoutProgram:StringMap<Bool> = new StringMap();
	private var shaderMaterialDescriptorPool:VKDescriptorPool;
	private var shaderMaterialFullPools:Array<VKDescriptorPool> = [];
	private var shaderMaterialDescriptorSetLayout:VKDescriptorSetLayout;
	private var shaderMaterialDescriptorSets:Array<VKDescriptorSet>;
	private var shaderMaterialFragmentShaders:StringMap<VKShaderModule>;
	private var shaderMaterialPipelineLayout:VKPipelineLayout;
	private var shaderMaterialPipelines:StringMap<VKPipeline>;
	private var shaderMaterialUniformBuffers:Array<VKBuffer>;
	private var submittedFramePending:Bool = false;
	private var queueFamily:VKQueueFamilyInfo;
	private var renderCommandBuffer:VKCommandBuffer;
	private var renderCommandPool:VKCommandPool;
	private var renderCompleteSemaphore:VKSemaphore;
	private var renderTargetStateStack:Array<VulkanPassState>;
	private var swapchainLoadRenderPass:VKRenderPass;
	private var swapchainRenderPass:VKRenderPass;
	private var renderedQuadCount:Int = 0;
	private var renderPlanLabel:String = "vulkan";
	private var rendererInfo:String = "";
	private var requestedGraphicsProfile:GraphicsProfile = GraphicsProfile.AUTO;
	private var resolvedGraphicsProfile:GraphicsProfile = GraphicsProfile.STANDARD;
	private var retainedBatches:Array<VulkanRetainedBatch>;
	private var retainedSceneRevision:Int = -1;
	private var stencilReference:Int = 0;
	private var mainCommandBuffer:VKCommandBuffer;
	private var offscreenCommandBuffer:VKCommandBuffer;
	private var offscreenFence:VKFence;
	private var offscreenSubmittedForNextMain:Bool = false;
	private var offscreenSubmittedPending:Bool = false;
	private var standaloneOffscreenFrameActive:Bool = false;
	private var surface:VKSurface;
	private var swapchain:VKSwapchain;
	private var swapchainFramebuffers:Array<VKFramebuffer>;
	private var textureArrayResources:ObjectMap<TextureArrayFamily, VulkanTextureArrayResource>;
	private var textureHandles:ObjectMap<TextureData, TextureHandle>;
	private var textureArraySupportReason:String = "enabled: Vulkan raw RGBA texture arrays";
	private var lastTexturePrepareFailure:String = "";
	private var textureUploadCount:Int = 0;
	private var vkContext:LimeVulkanRenderContext;
	private var vkDevice:VKDevice;

	public function new(nativeWindow:LimeWindow)
	{
		this.nativeWindow = nativeWindow;
		currentViewport = new Viewport();
		frameMetrics = new RenderPhaseMetrics();
		plan = new RenderPlan();
		retainedBatches = [];
		textureHandles = new ObjectMap();
		clipStateStack = [];
		defaultSamplerState = new SamplerState();
		quadDescriptorSets = [];
		quadPipelines = new StringMap();
		colorMatrixDescriptorSets = [];
		colorMatrixPipelines = new StringMap();
		colorMatrixUniformBuffers = [];
		filterDescriptorSets = [];
		filterFragmentShaders = new StringMap();
		filterPipelines = new StringMap();
		filterUniformBuffers = [];
		offscreenClearRenderPasses = new IntMap();
		offscreenLoadRenderPasses = new IntMap();
		deferredFrameTextureResources = [];
		deferredFrameTextureArrayResources = [];
		deferredFrameRenderTargetResources = [];
		deferredFrameUploadBuffers = [];
		videoQuadVertices = new Float32Array(4 * VertexData.ELEMENTS_PER_VERTEX);
		videoQuadIndices = new UInt16Array(6);
		videoQuadIndices[0] = 0;
		videoQuadIndices[1] = 1;
		videoQuadIndices[2] = 2;
		videoQuadIndices[3] = 0;
		videoQuadIndices[4] = 2;
		videoQuadIndices[5] = 3;
		videoLinearSamplerState = new SamplerState(TextureSmoothing.BILINEAR);
		videoNearestSamplerState = new SamplerState(TextureSmoothing.NONE);
		videoYuvDescriptorSets = [];
		videoYuvPipelines = new StringMap();
		multiSamplerDescriptorSets = [];
		multiSamplerPipelines = new StringMap();
		textureArrayDescriptorSets = [];
		textureArrayPipelines = new StringMap();
		particlePipelines = new StringMap();
		particleMultiPipelines = new StringMap();
		particleArrayPipelines = new StringMap();
		fxaaDescriptorSets = [];
		fxaaPipelines = new StringMap();
		fxaaUniformBuffers = [];
		sdfDescriptorSets = [];
		sdfPipelines = new StringMap();
		sdfUniformBuffers = [];
		sdfTextureArrayDescriptorSets = [];
		sdfTextureArrayPipelines = new StringMap();
		sdfTextureArrayUniformBuffers = [];
		sdfMultiSamplerDescriptorSets = [];
		sdfMultiSamplerPipelines = new StringMap();
		sdfMultiSamplerUniformBuffers = [];
		shaderMaterialDescriptorSets = [];
		shaderMaterialFragmentShaders = new StringMap();
		shaderMaterialPipelines = new StringMap();
		shaderMaterialUniformBuffers = [];
		imageViews = [];
		renderTargetStateStack = [];
		swapchainFramebuffers = [];
		textureArrayResources = new ObjectMap();
		debugDrawLimit = readDebugDrawLimit();
	}

	public function setProfilingEnabled(value:Bool):Void
	{
		profilingEnabled = value;
	}

	public function invalidate():Void
	{
		if (standaloneOffscreenFrameActive)
		{
			try
			{
				flushCommands();
			}
			catch (_:Dynamic) {}
		}
		disposeRenderer();
		externalDrawStateStack.resize(0);
		contextGeneration++;
		frameActive = false;
		frameFenceResetWithoutSubmit = false;
		standaloneOffscreenFrameActive = false;
		offscreenSubmittedForNextMain = false;
		offscreenSubmittedPending = false;
		submittedFramePending = false;
		currentFramebuffer = null;
		currentPassRenderPass = null;
		currentPassWidth = 0;
		currentPassHeight = 0;
		currentRenderTargetResource = null;
		currentDepthStencilResource = null;
		currentImageIndex = -1;
		resetScissorState();
		clipStateStack = [];
		renderTargetStateStack = [];
		resetMaskState();
		drawCallCount = 0;
		textureUploadCount = 0;
		resetDescriptorCursors();
		nativeVideoDirectYuvTargetSupported = true;
		nativeVideoGpuCompositionSupported = true;
		captureRetainedFrame = false;
		captureRetainedSupported = true;
		captureSceneRevision = -1;
		retainedSceneRevision = -1;
		frameMetrics.reset();
		plan.reset();
		rendererInfo = "";
		graphicsProfileSummary = "Vulkan bootstrap";
	}

	public function invalidateRenderStateCache():Void {}

	public inline function isFrameActive():Bool
	{
		return frameActive;
	}

	public function dispose():Void
	{
		invalidate();
		nativeWindow = null;
	}

	public function beginFrame(viewport:Viewport, hostTransform:Matrix, clearColor:Int, clearAlpha:Float, clear:Bool, ?target:RenderTarget):Void
	{
		ensureRenderer();
		if (target != null)
		{
			beginStandaloneOffscreenFrame(viewport, clearColor, clearAlpha, clear, target);
			return;
		}
		submitStandaloneOffscreenForMainFrame();
		externalDrawStateStack.resize(0);

		frameActive = true;
		drawCallCount = 0;
		debugFrameDrawCount = 0;
		renderedQuadCount = 0;
		if (!offscreenSubmittedForNextMain)
		{
			resetDescriptorCursors();
		}
		frameMetrics.reset();
		currentViewport.copyFrom(viewport);
		resetScissorState();
		clipStateStack = [];
		resetMaskState();
		currentClearColor = clearColor;
		currentClearAlpha = clearAlpha;
		frameShouldClear = clear;
		renderPlanLabel = target == null ? "main" : "target";
		plan.begin(viewport, renderPlanLabel);
		resetCommandBindingCache();
		var beginStartUs = profilingEnabled ? nowUs() : 0.0;
		try
		{
			beginSwapchainFrame();
		}
		catch (error:Dynamic)
		{
			resetFrameStateAfterFailure("beginSwapchainFrame", error);
			throw error;
		}
		if (profilingEnabled)
		{
			frameMetrics.frameBeginUs += nowUs() - beginStartUs;
		}
	}

	public function endFrame():Void
	{
		if (!frameActive) return;
		var endStartUs = profilingEnabled ? nowUs() : 0.0;
		if (standaloneOffscreenFrameActive)
		{
			try
			{
				endStandaloneOffscreenFrame();
			}
			catch (error:Dynamic)
			{
				resetFrameStateAfterFailure("endStandaloneOffscreenFrame", error);
				throw error;
			}
			if (profilingEnabled)
			{
				frameMetrics.frameEndUs += nowUs() - endStartUs;
			}
			return;
		}
		finalizeRetainedFrameCapture();
		try
		{
			flushFrameUploadBuffers();
			endSwapchainFrame();
			frameActive = false;
		}
		catch (error:Dynamic)
		{
			resetFrameStateAfterFailure("endSwapchainFrame", error);
			throw error;
		}
		if (profilingEnabled)
		{
			frameMetrics.frameEndUs += nowUs() - endStartUs;
		}
	}

	public function clearCurrentRenderTarget(clearColor:Int = 0, clearAlpha:Float = 0.0, includeDepthStencil:Bool = true, premultiplyColor:Bool = false):Void
	{
		markRetainedCaptureUnsupported();
		currentClearColor = clearColor;
		currentClearAlpha = clearAlpha;
		if (frameActive && renderCommandBuffer != null && currentFramebuffer != null && currentPassRenderPass != null)
		{
			var clearRed = colorChannel(clearColor, 16);
			var clearGreen = colorChannel(clearColor, 8);
			var clearBlue = colorChannel(clearColor, 0);
			if (premultiplyColor)
			{
				clearRed *= clearAlpha;
				clearGreen *= clearAlpha;
				clearBlue *= clearAlpha;
			}
			if (!renderCommandBuffer.clearAttachments(true, includeDepthStencil, includeDepthStencil, 0, 0, currentPassWidth, currentPassHeight,
				clearRed, clearGreen, clearBlue, clearAlpha))
			{
				throw new RenderError("Graphaxe Vulkan failed clearing the active render target: " + VK.getLastError());
			}
		}
		if (profilingEnabled) frameMetrics.renderTargetClearCount++;
	}

	public function beginExternalDraw(viewport:Viewport, interop:Bool = false):Void
	{
		if (viewport == null) return;
		if (!frameActive || renderCommandBuffer == null || currentFramebuffer == null)
		{
			throw new RenderError("Graphaxe Vulkan beginExternalDraw was called outside an active render pass.");
		}
		markRetainedCaptureUnsupported();
		var previous = new VulkanPassState(currentFramebuffer, currentPassRenderPass, currentPassWidth, currentPassHeight,
			currentRenderTargetResource, currentDepthStencilResource, currentViewport.clone(), currentScissorEnabled,
			currentScissorX, currentScissorY, currentScissorWidth, currentScissorHeight, currentMaskDrawMode,
			stencilReference, currentStencilMode, currentStencilReference, currentColorWriteMask, clipStateStack.length);
		externalDrawStateStack.push(previous);
		resetCommandBindingCache();
		currentViewport.copyFrom(viewport);
		// RenderView supplies a GL-style bottom-left viewport; Vulkan scissors use top-left pixels.
		currentViewport.y = currentPassHeight - viewport.y - viewport.height;
		applyCurrentViewport();
		var clip = new ClipState(true, Std.int(currentViewport.x), Std.int(currentViewport.y),
			Std.int(currentViewport.width), Std.int(currentViewport.height));
		if (previous.scissorEnabled)
		{
			clip = intersectScissor(clip.x, clip.y, clip.width, clip.height,
				previous.scissorX, previous.scissorY, previous.scissorWidth, previous.scissorHeight);
		}
		setScissorState(true, clip.x, clip.y, clip.width, clip.height, true);
	}

	public function endExternalDraw(interop:Bool = false):Void
	{
		resetCommandBindingCache();
		if (externalDrawStateStack.length == 0) return;
		var previous = externalDrawStateStack.pop();
		currentViewport.copyFrom(previous.viewport);
		applyCurrentViewport();
		setScissorState(previous.scissorEnabled, previous.scissorX, previous.scissorY,
			previous.scissorWidth, previous.scissorHeight, true);
		restoreSavedMaskState(previous);
	}

	public function beginMask():Void
	{
		markRetainedCaptureUnsupported();
		ensureActiveDepthStencil("beginMask");
		if (stencilReference == 0)
		{
			clearStencilBuffer(false);
		}
		setMainMaskMode(true);
		setColorWriteMask(0);
		currentStencilMode = STENCIL_MODE_INCREMENT;
		currentStencilReference = stencilReference;
	}

	public function activateMask():Void
	{
		markRetainedCaptureUnsupported();
		ensureActiveDepthStencil("activateMask");
		stencilReference++;
		setColorWriteMask(VK.COLOR_COMPONENT_RGBA_BITS);
		setMainMaskMode(false);
		restoreStencilState(stencilReference);
	}

	public function deactivateMask():Void
	{
		markRetainedCaptureUnsupported();
		ensureActiveDepthStencil("deactivateMask");
		if (stencilReference <= 0) return;
		setColorWriteMask(0);
		setMainMaskMode(true);
		currentStencilMode = STENCIL_MODE_DECREMENT;
		currentStencilReference = stencilReference;
	}

	public function endMask():Void
	{
		markRetainedCaptureUnsupported();
		setColorWriteMask(VK.COLOR_COMPONENT_RGBA_BITS);
		setMainMaskMode(false);
		if (stencilReference > 0)
		{
			stencilReference--;
		}
		restoreStencilState(stencilReference);
	}

	public function beginIsolatedMask():Void
	{
		markRetainedCaptureUnsupported();
		ensureActiveDepthStencil("beginIsolatedMask");
		clearStencilBuffer(true);
		setMainMaskMode(true);
		setColorWriteMask(0);
		stencilReference = 0;
		currentStencilMode = STENCIL_MODE_REPLACE_ONE;
		currentStencilReference = 1;
	}

	public function activateIsolatedMask():Void
	{
		markRetainedCaptureUnsupported();
		ensureActiveDepthStencil("activateIsolatedMask");
		stencilReference = 1;
		setColorWriteMask(VK.COLOR_COMPONENT_RGBA_BITS);
		setMainMaskMode(false);
		restoreStencilState(1);
	}

	public function endIsolatedMask():Void
	{
		markRetainedCaptureUnsupported();
		setColorWriteMask(VK.COLOR_COMPONENT_RGBA_BITS);
		setMainMaskMode(false);
		clearStencilBuffer(true);
		restoreStencilState(0);
	}

	public function canUseIsolatedMaskFastPath():Bool return stencilReference == 0;

	public function beginOffscreenPass(viewport:Viewport, clearColor:Int, clearAlpha:Float, clear:Bool, target:RenderTarget, interop:Bool = false):Void
	{
		markRetainedCaptureUnsupported();
		if (!frameActive)
		{
			beginStandaloneOffscreenFrame(viewport, clearColor, clearAlpha, clear, target);
			return;
		}
		if (standaloneOffscreenFrameActive && (currentFramebuffer == null || currentPassRenderPass == null))
		{
			beginStandaloneOffscreenPass(viewport, clearColor, clearAlpha, clear, target);
			return;
		}
		pushRenderTarget(target, viewport, clearColor, clearAlpha, clear);
	}

	public function switchOffscreenPass(viewport:Viewport, clearColor:Int, clearAlpha:Float, clear:Bool, target:RenderTarget, interop:Bool = false):Void
	{
		markRetainedCaptureUnsupported();
		if (!frameActive || renderCommandBuffer == null)
		{
			throw new RenderError("Graphaxe Vulkan switchOffscreenPass was called outside an active frame.");
		}
		if (standaloneOffscreenFrameActive && (currentFramebuffer == null || currentPassRenderPass == null))
		{
			beginStandaloneOffscreenPass(viewport, clearColor, clearAlpha, clear, target);
			return;
		}
		while (clipStateStack.length > 0)
		{
			popClipRect();
		}
		rebindRenderPass(target, viewport, clearColor, clearAlpha, clear);
	}

	public function endOffscreenPass(interop:Bool = false):Void
	{
		markRetainedCaptureUnsupported();
		// This one only. A RenderView that draws what is in it when it is met is in the middle of a frame, or of another target
		popRenderTarget();
	}

	public function pushRenderTarget(?target:RenderTarget, ?viewport:Viewport, clearColor:Int = 0, clearAlpha:Float = 0.0, clear:Bool = false):Void
	{
		markRetainedCaptureUnsupported();
		if (!frameActive || renderCommandBuffer == null)
		{
			throw new RenderError("Graphaxe Vulkan pushRenderTarget was called outside an active frame.");
		}
		if (standaloneOffscreenFrameActive && (currentFramebuffer == null || currentPassRenderPass == null))
		{
			beginStandaloneOffscreenPass(viewport, clearColor, clearAlpha, clear, target);
			return;
		}

		renderTargetStateStack.push(new VulkanPassState(
			currentFramebuffer,
			currentPassRenderPass,
			currentPassWidth,
			currentPassHeight,
			currentRenderTargetResource,
			currentDepthStencilResource,
			new Viewport(currentViewport.x, currentViewport.y, currentViewport.width, currentViewport.height, currentViewport.pixelRatio),
			currentScissorEnabled,
			currentScissorX,
			currentScissorY,
			currentScissorWidth,
			currentScissorHeight,
			currentMaskDrawMode,
			stencilReference,
			currentStencilMode,
			currentStencilReference,
			currentColorWriteMask,
			clipStateStack.length
		));
		rebindRenderPass(target, viewport, clearColor, clearAlpha, clear);
		resetMaskState();
	}

	public function popRenderTarget():Void
	{
		if (renderTargetStateStack.length == 0)
		{
			if (standaloneOffscreenFrameActive)
			{
				suspendStandaloneOffscreenPass();
			}
			return;
		}

		var previous = renderTargetStateStack.pop();
		while (clipStateStack.length > previous.clipDepth) popClipRect();
		endCurrentRenderPass();
		barrierRenderTargetForSampling(currentRenderTargetResource);
		if (drawnOntoImage != null)
		{
			barrierImageForSampling(drawnOntoImage);
			drawnOntoImage = null;
		}
		if (previous.framebuffer == null)
		{
			// Nothing was being drawn into
			suspendStandaloneOffscreenPass(false);
			return;
		}
		currentFramebuffer = previous.framebuffer;
		currentPassRenderPass = resolveResumeRenderPass(previous);
		currentPassWidth = previous.width;
		currentPassHeight = previous.height;
		currentRenderTargetResource = previous.renderTargetResource;
		currentDepthStencilResource = previous.depthStencilResource;
		currentViewport.copyFrom(previous.viewport);
		beginCurrentRenderPass(0x000000, 0.0, false);
		setScissorState(previous.scissorEnabled, previous.scissorX, previous.scissorY, previous.scissorWidth, previous.scissorHeight);
		restoreSavedMaskState(previous);
	}

	private function pushTextureRenderTarget(texture:Texture):Void
	{
		markRetainedCaptureUnsupported();
		if (!frameActive || renderCommandBuffer == null)
		{
			throw new RenderError("Graphaxe Vulkan drawTextureToTexture was called outside an active frame.");
		}
		if (texture == null || texture.data == null || texture.data.isCompressed())
		{
			throw new RenderError("Graphaxe Vulkan drawTextureToTexture requires an uncompressed destination texture.");
		}

		var textureHandle = prepareTexture(texture);
		if (textureHandle == null || textureHandle.native == null)
		{
			throw new RenderError("Graphaxe Vulkan drawTextureToTexture requires a live 2D destination texture handle.");
		}

		var resource:VulkanTextureResource = cast textureHandle.native;
		if (resource.framebuffer == null)
		{
			resource.depthStencilResource = createDepthStencilResource(texture.data.width, texture.data.height);
			if (resource.depthStencilResource == null)
			{
				throw new RenderError("Graphaxe Vulkan drawTextureToTexture could not allocate a destination depth/stencil target: " + VK.getLastError());
			}
			resource.framebuffer = vkDevice.createFramebuffer(getOffscreenLoadRenderPass(1), [resource.imageView, resource.depthStencilResource.imageView],
				texture.data.width, texture.data.height);
			if (resource.framebuffer == null || !resource.framebuffer.isValid())
			{
				throw new RenderError("Graphaxe Vulkan drawTextureToTexture could not allocate a destination framebuffer: " + VK.getLastError());
			}
		}

		renderTargetStateStack.push(new VulkanPassState(
			currentFramebuffer,
			currentPassRenderPass,
			currentPassWidth,
			currentPassHeight,
			currentRenderTargetResource,
			currentDepthStencilResource,
			new Viewport(currentViewport.x, currentViewport.y, currentViewport.width, currentViewport.height, currentViewport.pixelRatio),
			currentScissorEnabled,
			currentScissorX,
			currentScissorY,
			currentScissorWidth,
			currentScissorHeight,
			currentMaskDrawMode,
			stencilReference,
			currentStencilMode,
			currentStencilReference,
			currentColorWriteMask,
			clipStateStack.length
		));

		endCurrentRenderPass();
		currentFramebuffer = resource.framebuffer;
		currentPassRenderPass = getOffscreenLoadRenderPass(1);
		currentPassWidth = texture.data.width;
		currentPassHeight = texture.data.height;
		currentRenderTargetResource = null;
		drawnOntoImage = resource.image;
		currentDepthStencilResource = resource.depthStencilResource;
		currentViewport.setTo(0, 0, currentPassWidth, currentPassHeight, 1.0);
		beginCurrentRenderPass(0x000000, 0.0, false);
		resetMaskState();
	}

	public function pushClipRect(rect:Rectangle):Void
	{
		markRetainedCaptureUnsupported();
		if (!frameActive || renderCommandBuffer == null)
		{
			throw new RenderError("Graphaxe Vulkan pushClipRect was called outside an active frame.");
		}
		if (rect == null)
		{
			return;
		}

		var previousEnabled = currentScissorEnabled;
		var previousX = currentScissorX;
		var previousY = currentScissorY;
		var previousWidth = currentScissorWidth;
		var previousHeight = currentScissorHeight;
		clipStateStack.push(new ClipState(previousEnabled, previousX, previousY, previousWidth, previousHeight));

		var viewportX = Std.int(Math.floor(currentViewport.x));
		var viewportY = Std.int(Math.floor(currentViewport.y));
		var left = ClipPixels.left(rect), top = ClipPixels.top(rect);
		var nextX = viewportX + left;
		var nextY = viewportY + top;
		var nextWidth = ClipPixels.right(rect) - left;
		var nextHeight = ClipPixels.bottom(rect) - top;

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

	public function popClipRect():Void
	{
		if (clipStateStack.length == 0)
		{
			return;
		}

		var previous = clipStateStack.pop();
		setScissorState(previous.enabled, previous.x, previous.y, previous.width, previous.height);
	}

	public function drawTexturedQuad(transform:Matrix, width:Float, height:Float, alpha:Float, blendMode:BlendMode, texture:Texture, ?samplerState:SamplerState):Void
	{
		markRetainedCaptureUnsupported();
		if (shouldSkipDebugDraw("drawTexturedQuad", texture)) return;
		if (!frameActive || renderCommandBuffer == null)
		{
			throw new RenderError("Graphaxe Vulkan drawTexturedQuad was called outside an active frame.");
		}
		if (!canSampleTexture(texture))
		{
			recordUnsupportedDraw("drawTexturedQuad", RenderBatchKind.TEXTURED_QUAD, texture, blendMode, null, samplerState, 1);
			return;
		}
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		if (!BlendMode.isFixedFunction(resolvedBlendMode))
		{
			recordUnsupportedDraw("drawTexturedQuad", RenderBatchKind.TEXTURED_QUAD, texture, blendMode, null, samplerState, 1);
			return;
		}
		if (texture.rotated)
		{
			renderQuadGeometryWithUVs(transform, width, height, texture, samplerState, alpha, alpha, alpha, alpha, texture.u2, texture.v1, texture.u2,
				texture.v2, texture.u1, texture.v2, texture.u1, texture.v1, 0.0, 0.0, resolvedBlendMode);
		}
		else
		{
			renderQuadGeometry(transform, width, height, texture, samplerState, alpha, alpha, alpha, alpha, texture.u1, texture.v1, texture.u2,
				texture.v2, 0.0, 0.0, resolvedBlendMode);
		}
	}

	public function drawFilteredQuad(transform:Matrix, width:Float, height:Float, alpha:Float, blendMode:BlendMode, texture:Texture, filter:FragmentFilter):Void
	{
		markRetainedCaptureUnsupported();
		if (shouldSkipDebugDraw("drawFilteredQuad", texture)) return;
		if (width <= 0.0 || height <= 0.0) return;
		if (filter == null || Type.getClass(filter) == FragmentFilter)
		{
			drawTexturedQuad(transform, width, height, alpha, blendMode, texture != null ? texture : Texture.sharedWhitePixel());
			return;
		}
		var colorMatrix = Std.downcast(filter, ColorMatrixFilter);
		if (colorMatrix != null)
		{
			drawColorMatrixFilteredQuad(transform, width, height, alpha, blendMode, texture != null ? texture : Texture.sharedWhitePixel(), colorMatrix);
			return;
		}
		var fxaa = Std.downcast(filter, FXAAFilter);
		if (fxaa != null)
		{
			drawFxaaFilteredQuad(transform, width, height, alpha, blendMode, texture != null ? texture : Texture.sharedWhitePixel(), fxaa);
			return;
		}
		var knownFilterKind = resolveKnownFilterKind(filter);
		if (knownFilterKind != null)
		{
			drawKnownFilteredQuad(transform, width, height, alpha, blendMode, texture != null ? texture : Texture.sharedWhitePixel(), filter, knownFilterKind);
			return;
		}

		var artifact = filter.getVulkanShaderArtifact();
		if (artifact != null && artifact.fragmentSpirv != null && filter.usesDefaultVertexShaderSource())
		{
			drawProgramFilteredQuad(transform, width, height, alpha, blendMode, texture != null ? texture : Texture.sharedWhitePixel(), filter, artifact);
			return;
		}
		// Seen without its filter, which is said once and counted
		var programKey = filter.getProgramKey();
		if (!filtersWithoutProgram.exists(programKey))
		{
			filtersWithoutProgram.set(programKey, true);
			haxe.Log.trace("Graphaxe: " + Type.getClassName(Type.getClass(filter)) + " has no program for Vulkan, so what it is on is drawn without it.", null);
		}
		frameMetrics.unsupportedDrawCalls++;
		#if graphaxe_vulkan_strict_unsupported_draws
		unsupported("drawFilteredQuad", programKey);
		#end
		drawTexturedQuad(transform, width, height, alpha, blendMode, texture != null ? texture : Texture.sharedWhitePixel());
	}

	/** With the program the filter brings. Its coordinates are those of OpenGL, see `VulkanFilterFragment`. */
	private function drawProgramFilteredQuad(transform:Matrix, width:Float, height:Float, alpha:Float, blendMode:BlendMode, texture:Texture,
			filter:FragmentFilter, artifact:VulkanShaderArtifact):Void
	{
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		var inputs = filter.getTextureInputs();
		var inputTextures = [for (name in artifact.textureInputNames) {
			var found:Texture = null;
			if (inputs != null) for (input in inputs) if (input != null && input.name == name) found = input.texture;
			found != null ? found : Texture.sharedWhitePixel();
		}];
		var sampleable = BlendMode.isFixedFunction(resolvedBlendMode) && canSampleTexture(texture)
			&& inputTextures.length <= SHADER_MATERIAL_MAX_TEXTURE_INPUTS;
		for (input in inputTextures) if (!canSampleTexture(input)) sampleable = false;
		if (!sampleable)
		{
			recordUnsupportedDraw("drawFilteredQuad", RenderBatchKind.FILTERED_QUAD, texture, blendMode, null, null, 1, RenderDescriptorTools.describeFilter(filter));
			return;
		}
		if (isActiveRenderTargetTexture(texture)) throw new RenderError("Graphaxe Vulkan cannot sample the active render target in the same pass.");
		for (input in inputTextures)
		{
			if (isActiveRenderTargetTexture(input)) throw new RenderError("Graphaxe Vulkan cannot sample a secondary active render target in the same filter pass.");
		}

		var activePipeline = getProgramPipeline("filter:" + filter.getProgramKey(), artifact, gx.rendering.VertexDataFormat.STANDARD, resolvedBlendMode);
		var bytes = Bytes.alloc(SHADER_MATERIAL_UNIFORM_BYTES);
		bytes.setFloat(8, currentMaskDrawMode ? 1.0 : 0.0);
		bytes.setFloat(12, currentPassHeight);
		var values = filter.getUniforms();
		writeUniformLayout(bytes, artifact, schema ->
		{
			if (values != null) for (value in values) if (value != null && value.name == schema.name) return value.values;
			return filterProgramValue(schema.name, texture, artifact, inputs, inputTextures);
		});
		var textureHandle = prepareTexture(texture);
		if (textureHandle == null || textureHandle.native == null) throw new RenderError("Graphaxe Vulkan failed preparing a filter texture.");
		var descriptorSet = acquireProgramDescriptorSet(cast textureHandle.native, defaultSamplerState, bytes, texture, inputTextures, defaultSamplerState);
		if (descriptorSet == null) throw new RenderError("Graphaxe Vulkan failed allocating a filter descriptor set.");

		var shade = clampUnit(alpha);
		var offset = reserveFrameVertexBytes(QUAD_VERTEX_BUFFER_BYTES, "filter vertices");
		writeQuadVertexColor(batchVertexUploadBytes, 0, transform, 0.0, 0.0, texture.u1, texture.v1, shade, shade, shade, shade, offset);
		writeQuadVertexColor(batchVertexUploadBytes, 1, transform, width, 0.0, texture.u2, texture.v1, shade, shade, shade, shade, offset);
		writeQuadVertexColor(batchVertexUploadBytes, 2, transform, width, height, texture.u2, texture.v2, shade, shade, shade, shade, offset);
		writeQuadVertexColor(batchVertexUploadBytes, 3, transform, 0.0, height, texture.u1, texture.v2, shade, shade, shade, shade, offset);
		if (!bindPipelineCached(activePipeline)
			|| !bindDescriptorSetCached(shaderMaterialPipelineLayout, descriptorSet)
			|| !bindVertexBufferCached(batchVertexBuffer)
			|| !bindIndexBufferCached(quadIndexBuffer)
			|| !renderCommandBuffer.drawIndexed(6, 1, 0, Std.int(offset / QUAD_VERTEX_STRIDE_BYTES)))
		{
			throw new RenderError("Graphaxe Vulkan failed recording filter commands: " + VK.getLastError());
		}

		drawCallCount++;
		renderedQuadCount++;
		if (profilingEnabled)
		{
			frameMetrics.texturedQuadDrawCalls++;
			frameMetrics.textureBindCount += 1 + inputTextures.length;
		}
	}

	/** What the renderer gives a filter's program itself, or `null` if `name` is none of that. */
	private function filterProgramValue(name:String, texture:Texture, artifact:VulkanShaderArtifact, inputs:Array<FilterTextureInput>,
			inputTextures:Array<Texture>):Array<Float>
	{
		if (name == "u_texturePma") return [texture.data.premultipliedAlpha ? 1.0 : 0.0];
		if (name == "u_viewSize") return [currentViewport.width, currentViewport.height];
		if (StringTools.startsWith(name, VulkanFilterFragment.FLIP))
		{
			var sampler = name.substr(VulkanFilterFragment.FLIP.length), index = artifact.textureInputNames.indexOf(sampler);
			return [textureUsesGraphaxeRenderTargetV(index < 0 ? texture : inputTextures[index]) ? 1.0 : 0.0];
		}
		if (inputs != null) for (input in inputs) if (input != null && input.pmaUniformName == name && input.texture != null)
		{
			return [input.texture.data.premultipliedAlpha ? 1.0 : 0.0];
		}
		return null;
	}

	private function drawColorMatrixFilteredQuad(transform:Matrix, width:Float, height:Float, alpha:Float, blendMode:BlendMode, texture:Texture,
			filter:ColorMatrixFilter):Void
	{
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		if (!BlendMode.isFixedFunction(resolvedBlendMode) || !canSampleTexture(texture))
		{
			recordUnsupportedDraw("drawFilteredQuad", RenderBatchKind.FILTERED_QUAD, texture, blendMode, null, null, 1, RenderDescriptorTools.describeFilter(filter));
			return;
		}
		if (isActiveRenderTargetTexture(texture))
		{
			throw new RenderError("Graphaxe Vulkan cannot sample the active render target in the same pass.");
		}

		var activePipeline = getColorMatrixPipeline(resolvedBlendMode);
		var textureHandle = prepareTexture(texture);
		if (textureHandle == null || textureHandle.native == null)
		{
			throw new RenderError("Graphaxe Vulkan failed preparing a color-matrix filter texture.");
		}
		var resource:VulkanTextureResource = cast textureHandle.native;
		var descriptorSet = acquireColorMatrixDescriptorSet(resource, defaultSamplerState, filter, texture);
		if (descriptorSet == null)
		{
			throw new RenderError("Graphaxe Vulkan failed allocating a color-matrix filter descriptor set.");
		}

		var effectiveAlpha = clampUnit(alpha);
		var vTop = sampleVForTexture(texture, texture.v1);
		var vBottom = sampleVForTexture(texture, texture.v2);
		var drawVertexOffsetBytes = reserveFrameVertexBytes(QUAD_VERTEX_BUFFER_BYTES, "color-matrix filter vertices");
		writeQuadVertexColor(batchVertexUploadBytes, 0, transform, 0.0, 0.0, texture.u1, vTop, effectiveAlpha, effectiveAlpha, effectiveAlpha,
			effectiveAlpha, drawVertexOffsetBytes);
		writeQuadVertexColor(batchVertexUploadBytes, 1, transform, width, 0.0, texture.u2, vTop, effectiveAlpha, effectiveAlpha, effectiveAlpha,
			effectiveAlpha, drawVertexOffsetBytes);
		writeQuadVertexColor(batchVertexUploadBytes, 2, transform, width, height, texture.u2, vBottom, effectiveAlpha, effectiveAlpha, effectiveAlpha,
			effectiveAlpha, drawVertexOffsetBytes);
		writeQuadVertexColor(batchVertexUploadBytes, 3, transform, 0.0, height, texture.u1, vBottom, effectiveAlpha, effectiveAlpha, effectiveAlpha,
			effectiveAlpha, drawVertexOffsetBytes);

		if (!bindPipelineCached(activePipeline)
			|| !bindDescriptorSetCached(colorMatrixPipelineLayout, descriptorSet)
			|| !bindVertexBufferCached(batchVertexBuffer)
			|| !bindIndexBufferCached(quadIndexBuffer)
			|| !renderCommandBuffer.drawIndexed(6, 1, 0, Std.int(drawVertexOffsetBytes / QUAD_VERTEX_STRIDE_BYTES)))
		{
			throw new RenderError("Graphaxe Vulkan failed recording color-matrix filter commands: " + VK.getLastError());
		}

		drawCallCount++;
		renderedQuadCount++;
		if (profilingEnabled)
		{
			frameMetrics.texturedQuadDrawCalls++;
			frameMetrics.textureBindCount++;
		}
	}

	private function drawFxaaFilteredQuad(transform:Matrix, width:Float, height:Float, alpha:Float, blendMode:BlendMode, texture:Texture,
			filter:FXAAFilter):Void
	{
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		if (!BlendMode.isFixedFunction(resolvedBlendMode) || !canSampleTexture(texture))
		{
			recordUnsupportedDraw("drawFilteredQuad", RenderBatchKind.FILTERED_QUAD, texture, blendMode, null, null, 1, RenderDescriptorTools.describeFilter(filter));
			return;
		}
		if (isActiveRenderTargetTexture(texture))
		{
			throw new RenderError("Graphaxe Vulkan cannot sample the active render target in the same pass.");
		}

		var activePipeline = getFxaaPipeline(resolvedBlendMode);
		var textureHandle = prepareTexture(texture);
		if (textureHandle == null || textureHandle.native == null)
		{
			throw new RenderError("Graphaxe Vulkan failed preparing an FXAA filter texture.");
		}

		var resource:VulkanTextureResource = cast textureHandle.native;
		var descriptorSet = acquireFxaaDescriptorSet(resource, defaultSamplerState, filter, texture);
		if (descriptorSet == null)
		{
			throw new RenderError("Graphaxe Vulkan failed allocating an FXAA filter descriptor set.");
		}

		var effectiveAlpha = clampUnit(alpha);
		var vTop = sampleVForTexture(texture, texture.v1);
		var vBottom = sampleVForTexture(texture, texture.v2);
		var drawVertexOffsetBytes = reserveFrameVertexBytes(QUAD_VERTEX_BUFFER_BYTES, "FXAA filter vertices");
		writeQuadVertexColor(batchVertexUploadBytes, 0, transform, 0.0, 0.0, texture.u1, vTop, effectiveAlpha, effectiveAlpha, effectiveAlpha,
			effectiveAlpha, drawVertexOffsetBytes);
		writeQuadVertexColor(batchVertexUploadBytes, 1, transform, width, 0.0, texture.u2, vTop, effectiveAlpha, effectiveAlpha, effectiveAlpha,
			effectiveAlpha, drawVertexOffsetBytes);
		writeQuadVertexColor(batchVertexUploadBytes, 2, transform, width, height, texture.u2, vBottom, effectiveAlpha, effectiveAlpha, effectiveAlpha,
			effectiveAlpha, drawVertexOffsetBytes);
		writeQuadVertexColor(batchVertexUploadBytes, 3, transform, 0.0, height, texture.u1, vBottom, effectiveAlpha, effectiveAlpha, effectiveAlpha,
			effectiveAlpha, drawVertexOffsetBytes);

		if (!bindPipelineCached(activePipeline)
			|| !bindDescriptorSetCached(fxaaPipelineLayout, descriptorSet)
			|| !bindVertexBufferCached(batchVertexBuffer)
			|| !bindIndexBufferCached(quadIndexBuffer)
			|| !renderCommandBuffer.drawIndexed(6, 1, 0, Std.int(drawVertexOffsetBytes / QUAD_VERTEX_STRIDE_BYTES)))
		{
			throw new RenderError("Graphaxe Vulkan failed recording FXAA filter commands: " + VK.getLastError());
		}

		drawCallCount++;
		renderedQuadCount++;
		if (profilingEnabled)
		{
			frameMetrics.texturedQuadDrawCalls++;
			frameMetrics.textureBindCount++;
		}
	}

	private function drawKnownFilteredQuad(transform:Matrix, width:Float, height:Float, alpha:Float, blendMode:BlendMode, texture:Texture, filter:FragmentFilter,
			filterKind:String):Void
	{
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		if (!BlendMode.isFixedFunction(resolvedBlendMode) || !canSampleTexture(texture))
		{
			recordUnsupportedDraw("drawFilteredQuad", RenderBatchKind.FILTERED_QUAD, texture, blendMode, null, null, 1, RenderDescriptorTools.describeFilter(filter));
			return;
		}
		if (isActiveRenderTargetTexture(texture))
		{
			throw new RenderError("Graphaxe Vulkan cannot sample the active render target in the same pass.");
		}
		var inputTextures = resolveKnownFilterInputTextures(filter, filterKind);
		for (inputTexture in inputTextures)
		{
			if (!canSampleTexture(inputTexture))
			{
				recordUnsupportedDraw("drawFilteredQuad", RenderBatchKind.FILTERED_QUAD, texture, blendMode, null, null, 1,
					RenderDescriptorTools.describeFilter(filter));
				return;
			}
			if (isActiveRenderTargetTexture(inputTexture))
			{
				throw new RenderError("Graphaxe Vulkan cannot sample a secondary active render target in the same filter pass.");
			}
		}

		var activePipeline = getKnownFilterPipeline(filterKind, resolvedBlendMode);
		var textureHandle = prepareTexture(texture);
		if (textureHandle == null || textureHandle.native == null)
		{
			throw new RenderError("Graphaxe Vulkan failed preparing a `" + filterKind + "` filter texture.");
		}

		var resource:VulkanTextureResource = cast textureHandle.native;
		var descriptorSet = acquireKnownFilterDescriptorSet(resource, defaultSamplerState, filter, filterKind, texture, inputTextures);
		if (descriptorSet == null)
		{
			throw new RenderError("Graphaxe Vulkan failed allocating a `" + filterKind + "` filter descriptor set.");
		}

		var effectiveAlpha = clampUnit(alpha);
		var vTop = sampleVForTexture(texture, texture.v1);
		var vBottom = sampleVForTexture(texture, texture.v2);
		var drawVertexOffsetBytes = reserveFrameVertexBytes(QUAD_VERTEX_BUFFER_BYTES, "`" + filterKind + "` filter vertices");
		writeQuadVertexColor(batchVertexUploadBytes, 0, transform, 0.0, 0.0, texture.u1, vTop, effectiveAlpha, effectiveAlpha, effectiveAlpha,
			effectiveAlpha, drawVertexOffsetBytes);
		writeQuadVertexColor(batchVertexUploadBytes, 1, transform, width, 0.0, texture.u2, vTop, effectiveAlpha, effectiveAlpha, effectiveAlpha,
			effectiveAlpha, drawVertexOffsetBytes);
		writeQuadVertexColor(batchVertexUploadBytes, 2, transform, width, height, texture.u2, vBottom, effectiveAlpha, effectiveAlpha, effectiveAlpha,
			effectiveAlpha, drawVertexOffsetBytes);
		writeQuadVertexColor(batchVertexUploadBytes, 3, transform, 0.0, height, texture.u1, vBottom, effectiveAlpha, effectiveAlpha, effectiveAlpha,
			effectiveAlpha, drawVertexOffsetBytes);

		if (!bindPipelineCached(activePipeline)
			|| !bindDescriptorSetCached(filterPipelineLayout, descriptorSet)
			|| !bindVertexBufferCached(batchVertexBuffer)
			|| !bindIndexBufferCached(quadIndexBuffer)
			|| !renderCommandBuffer.drawIndexed(6, 1, 0, Std.int(drawVertexOffsetBytes / QUAD_VERTEX_STRIDE_BYTES)))
		{
			throw new RenderError("Graphaxe Vulkan failed recording `" + filterKind + "` filter commands: " + VK.getLastError());
		}

		drawCallCount++;
		renderedQuadCount++;
		if (profilingEnabled)
		{
			frameMetrics.texturedQuadDrawCalls++;
			frameMetrics.textureBindCount += 1 + inputTextures.length;
		}
	}

	public function drawMeshBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode, textureInfo:BatchTextureInfo,
			quadCount:Int, useCanonicalQuadIndices:Bool = false, ?samplerState:SamplerState, ?material:Material, materialScale:Float = 1.0):Void
	{
		if (shouldSkipDebugDraw("drawMeshBatch", textureInfo != null ? textureInfo.texture : (material != null ? material.texture : null))) return;
		if (vertexCount <= 0 || indexCount <= 0) return;
		resetCommandBindingCache();
		var resolvedTextureInfo = textureInfo != null ? textureInfo : BatchTextureInfo.single(material != null ? material.texture : null);
		var texture = resolvedTextureInfo.texture != null ? resolvedTextureInfo.texture : (material != null ? material.texture : null);
		var activeTexture = texture != null ? texture : Texture.sharedWhitePixel();
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		var sdfMaterial:SDFMaterial = material != null && material.isSdfMaterial() ? cast material : null;
		var shaderMaterial:ShaderMaterial = material != null && material.isShaderMaterial() ? cast material : null;
		// Those of plain quads are not filled in
		if (useCanonicalQuadIndices && (sdfMaterial != null || shaderMaterial != null)) indices = canonicalQuadIndices(indexCount);
		if (sdfMaterial != null)
		{
			markRetainedCaptureUnsupported();
			drawSdfMeshBatch(vertices, vertexCount, indices, indexCount, resolvedBlendMode, resolvedTextureInfo, texture, quadCount, sdfMaterial, samplerState,
				materialScale);
			return;
		}
		if (shaderMaterial != null)
		{
			markRetainedCaptureUnsupported();
			drawShaderMaterialMeshBatch(vertices, vertexCount, indices, indexCount, resolvedBlendMode, resolvedTextureInfo, texture, quadCount, shaderMaterial,
				samplerState);
			return;
		}
		if (!BlendMode.isFixedFunction(resolvedBlendMode)
			|| (resolvedTextureInfo.mode != TextureBatchMode.SINGLE
				&& resolvedTextureInfo.mode != TextureBatchMode.MULTI_SAMPLER
				&& resolvedTextureInfo.mode != TextureBatchMode.TEXTURE_ARRAY
				&& resolvedTextureInfo.mode != TextureBatchMode.MULTI_ARRAY_SAMPLER)
			|| (material != null && !material.supportsSingleFastPath())
			|| (resolvedTextureInfo.mode == TextureBatchMode.SINGLE && !canSampleTexture(activeTexture)))
		{
			recordUnsupportedDraw("drawMeshBatch", RenderBatchKind.MESH_BATCH, texture, blendMode, material, samplerState, quadCount > 0 ? quadCount : 1);
			return;
		}
		if (resolvedTextureInfo.mode == TextureBatchMode.MULTI_SAMPLER)
		{
			markRetainedCaptureUnsupported();
			drawMultiSamplerMeshBatch(vertices, vertexCount, indices, indexCount, resolvedBlendMode, resolvedTextureInfo, quadCount, samplerState, material,
				useCanonicalQuadIndices);
			return;
		}
		if (resolvedTextureInfo.mode == TextureBatchMode.TEXTURE_ARRAY)
		{
			markRetainedCaptureUnsupported();
			drawTextureArrayMeshBatch(vertices, vertexCount, indices, indexCount, resolvedBlendMode, resolvedTextureInfo, quadCount, samplerState, material,
				useCanonicalQuadIndices);
			return;
		}
		if (resolvedTextureInfo.mode == TextureBatchMode.MULTI_ARRAY_SAMPLER)
		{
			markRetainedCaptureUnsupported();
			drawMultiArraySamplerMeshBatch(vertices, vertexCount, indices, indexCount, resolvedBlendMode, resolvedTextureInfo, quadCount, samplerState,
				material, useCanonicalQuadIndices);
			return;
		}

		var activePipeline = getQuadPipeline(resolvedBlendMode);
		uploadMeshBatchGeometry(vertices, vertexCount, indices, indexCount, activeTexture, useCanonicalQuadIndices);

		var activeSamplerState = samplerState != null ? samplerState : (material != null ? material.samplerState : new SamplerState());
		var textureHandle = prepareTexture(activeTexture);
		if (textureHandle == null || textureHandle.native == null)
		{
			throw new RenderError("Graphaxe Vulkan failed preparing a mesh batch texture: " + describeLastTexturePrepareFailure(activeTexture));
		}

		var resource:VulkanTextureResource = cast textureHandle.native;
		var samplerKeyValue = samplerKey(activeSamplerState);
		if (!resource.hasSampler(samplerKeyValue))
		{
			var sampler = createSampler(activeSamplerState);
			if (sampler == null)
			{
				throw new RenderError("Graphaxe Vulkan failed creating a mesh batch sampler: " + VK.getLastError());
			}
			resource.setSampler(samplerKeyValue, sampler);
		}

		var descriptorSet = acquireTextureDescriptorSet(resource, activeSamplerState);
		if (descriptorSet == null)
		{
			throw new RenderError("Graphaxe Vulkan failed allocating a mesh batch descriptor set.");
		}

		if (captureRetainedFrame && captureRetainedSupported)
		{
			var retained = this.createRetainedBatch(vertices, vertexCount, indices, indexCount, resolvedBlendMode, activeTexture, quadCount, activeSamplerState,
				useCanonicalQuadIndices, activePipeline, textureHandle, resource, descriptorSet);
			if (retained != null) retainedBatches.push(retained);
			else markRetainedCaptureUnsupported();
		}

		if (!renderCommandBuffer.bindPipeline(activePipeline)
			|| !renderCommandBuffer.bindDescriptorSet(quadPipelineLayout, descriptorSet)
			|| !pushQuadConstants(activeTexture)
			|| !renderCommandBuffer.bindVertexBuffer(batchVertexBuffer, 0, Int64.ofInt(batchVertexOffsetBytes))
			|| !renderCommandBuffer.bindIndexBuffer(batchIndexBuffer, Int64.ofInt(batchIndexOffsetBytes))
			|| !renderCommandBuffer.drawIndexed(indexCount))
		{
			throw new RenderError("Graphaxe Vulkan failed recording mesh batch commands: " + VK.getLastError());
		}

		drawCallCount++;
		renderedQuadCount += quadCount > 0 ? quadCount : Std.int(indexCount / 6);
		if (profilingEnabled)
		{
			frameMetrics.meshBatchDrawCalls++;
			frameMetrics.singleTextureBatchDrawCalls++;
			frameMetrics.textureBindCount++;
		}
	}

	private function drawTextureArrayMeshBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode,
			textureInfo:BatchTextureInfo, quadCount:Int, ?samplerState:SamplerState, ?material:Material, useCanonicalQuadIndices:Bool = false):Void
	{
		var family = textureInfo != null ? textureInfo.arrayFamily : null;
		var unsupportedReason = textureArrayUnsupportedReason(family);
		if (unsupportedReason != null)
		{
			recordUnsupportedDraw("drawMeshBatch", RenderBatchKind.MESH_BATCH, null, blendMode, material, samplerState, quadCount > 0 ? quadCount : 1, null,
				unsupportedReason);
			return;
		}

		var resource = prepareTextureArrayFamilyResource(family);
		if (resource == null)
		{
			recordUnsupportedDraw("drawMeshBatch", RenderBatchKind.MESH_BATCH, null, blendMode, material, samplerState, quadCount > 0 ? quadCount : 1, null,
				lastTexturePrepareFailure);
			return;
		}

		var activePipeline = getTextureArrayPipeline(blendMode);
		uploadTextureArrayMeshBatchGeometry(vertices, vertexCount, indices, indexCount, textureInfo.selectorData, textureInfo.selectorCount, family.layerCount,
			useCanonicalQuadIndices);

		var activeSamplerState = samplerState != null ? samplerState : (material != null ? material.samplerState : new SamplerState());
		var descriptorSet = acquireTextureArrayDescriptorSet(resource, activeSamplerState);
		if (descriptorSet == null)
		{
			throw new RenderError("Graphaxe Vulkan failed allocating a texture-array mesh batch descriptor set.");
		}

		if (!renderCommandBuffer.bindPipeline(activePipeline)
			|| !renderCommandBuffer.bindDescriptorSet(textureArrayPipelineLayout, descriptorSet)
			|| !pushTextureArrayConstants(family)
			|| !renderCommandBuffer.bindVertexBuffer(batchVertexBuffer, 0, Int64.ofInt(batchVertexOffsetBytes))
			|| !renderCommandBuffer.bindIndexBuffer(batchIndexBuffer, Int64.ofInt(batchIndexOffsetBytes))
			|| !renderCommandBuffer.drawIndexed(indexCount))
		{
			throw new RenderError("Graphaxe Vulkan failed recording texture-array mesh batch commands: " + VK.getLastError());
		}

		drawCallCount++;
		renderedQuadCount += quadCount > 0 ? quadCount : Std.int(indexCount / 6);
		if (profilingEnabled)
		{
			frameMetrics.meshBatchDrawCalls++;
			frameMetrics.arrayTextureBatchDrawCalls++;
			frameMetrics.textureBindCount++;
		}
	}

	/** Draws what reads several arrays: a draw for each stretch of triangles that reads the same one, so what overlaps stays in its order. **/
	private function drawMultiArraySamplerMeshBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode,
			textureInfo:BatchTextureInfo, quadCount:Int, samplerState:SamplerState, material:Material, useCanonicalQuadIndices:Bool, ?sdf:SDFMaterial,
			materialScale:Float = 1.0):Void
	{
		var families = textureInfo.arrayFamilies, slotCount = families != null ? families.length : 0;
		if (slotCount == 0)
		{
			recordUnsupportedDraw("drawMeshBatch", RenderBatchKind.MESH_BATCH, null, blendMode, material, samplerState, quadCount > 0 ? quadCount : 1, null,
				"Vulkan multi-array batch received no texture-array families.");
			return;
		}

		var slotAt = (index:Int) -> resolveMultiSamplerSelector(textureInfo.selectorData, textureInfo.selectorCount,
			useCanonicalQuadIndices ? Std.int(index / 6) * 4 : indices[index], slotCount);
		var runSlots:Array<Int> = [], runStarts:Array<Int> = [], from = 0;
		while (from + 3 <= indexCount)
		{
			var slot = slotAt(from);
			if (runSlots.length == 0 || runSlots[runSlots.length - 1] != slot)
			{
				runSlots.push(slot);
				runStarts.push(from);
			}
			from += 3;
		}
		runStarts.push(from);

		// Every array is ready before the first draw: getting one ready can end the pass that is drawn in
		var resources:Array<VulkanTextureArrayResource> = [for (_ in 0...slotCount) null], maxLayers = 1, drawable = false;
		for (slot in 0...slotCount)
		{
			if (runSlots.indexOf(slot) < 0) continue;
			var family = families[slot], reason = textureArrayUnsupportedReason(family);
			if (reason == null)
			{
				resources[slot] = prepareTextureArrayFamilyResource(family);
				if (resources[slot] == null) reason = lastTexturePrepareFailure;
			}
			if (reason != null)
			{
				recordUnsupportedDraw("drawMeshBatch", RenderBatchKind.MESH_BATCH, null, blendMode, material, samplerState, 1, null, reason);
				continue;
			}
			drawable = true;
			if (family.layerCount > maxLayers) maxLayers = family.layerCount;
		}
		if (!drawable) return;

		var pipeline = sdf != null ? getSdfTextureArrayPipeline(blendMode) : getTextureArrayPipeline(blendMode);
		uploadTextureArrayMeshBatchGeometry(vertices, vertexCount, indices, indexCount, textureInfo.secondarySelectorData, textureInfo.secondarySelectorCount,
			maxLayers, useCanonicalQuadIndices);
		var sets:Array<VKDescriptorSet> = [for (slot in 0...slotCount)
		{
			var resource = resources[slot], sampler = textureInfo.samplerAt(slot, samplerState);
			if (resource == null) null;
			else
			{
				var set = sdf != null ? acquireSdfTextureArrayDescriptorSet(resource, resolveSdfSamplerState(sampler, sdf), sdf, materialScale, families[slot])
					: acquireTextureArrayDescriptorSet(resource, sampler != null ? sampler : (material != null ? material.samplerState : new SamplerState()));
				if (set == null) throw new RenderError("Graphaxe Vulkan failed allocating a multi-array mesh batch descriptor set.");
				set;
			}
		}];

		var recorded = renderCommandBuffer.bindPipeline(pipeline)
			&& renderCommandBuffer.bindVertexBuffer(batchVertexBuffer, 0, Int64.ofInt(batchVertexOffsetBytes))
			&& renderCommandBuffer.bindIndexBuffer(batchIndexBuffer, Int64.ofInt(batchIndexOffsetBytes));
		for (run in 0...runSlots.length)
		{
			var set = sets[runSlots[run]], count = runStarts[run + 1] - runStarts[run];
			if (set == null) continue;
			recorded = recorded
				&& renderCommandBuffer.bindDescriptorSet(sdf != null ? sdfTextureArrayPipelineLayout : textureArrayPipelineLayout, set)
				&& (sdf != null || pushTextureArrayConstants(families[runSlots[run]]))
				&& renderCommandBuffer.drawIndexed(count, 1, runStarts[run]);
			if (!recorded) throw new RenderError("Graphaxe Vulkan failed recording multi-array mesh batch commands: " + VK.getLastError());
			drawCallCount++;
			renderedQuadCount += Std.int(count / 6);
			if (profilingEnabled)
			{
				frameMetrics.meshBatchDrawCalls++;
				frameMetrics.arrayTextureBatchDrawCalls++;
				frameMetrics.textureBindCount++;
			}
		}
	}

	private function drawMultiSamplerMeshBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode,
			textureInfo:BatchTextureInfo, quadCount:Int, ?samplerState:SamplerState, ?material:Material, useCanonicalQuadIndices:Bool = false):Void
	{
		var textures = textureInfo != null ? textureInfo.textures : null;
		var activeTextureCount = getMultiSamplerTextureCount(textures);
		if (activeTextureCount <= 0 || activeTextureCount > VULKAN_BATCH_TEXTURE_SLOTS)
		{
			recordUnsupportedDraw("drawMeshBatch", RenderBatchKind.MESH_BATCH, firstMultiSamplerTexture(textures), blendMode, material, samplerState,
				quadCount > 0 ? quadCount : 1, null, "Vulkan multi-sampler mesh batch texture count `" + activeTextureCount + "` exceeds supported slots `"
					+ VULKAN_BATCH_TEXTURE_SLOTS + "`.");
			return;
		}

		for (index in 0...activeTextureCount)
		{
			var activeTexture = resolveMultiSamplerTexture(textures, index);
			if (!canSampleTexture(activeTexture))
			{
				recordUnsupportedDraw("drawMeshBatch", RenderBatchKind.MESH_BATCH, activeTexture, blendMode, material, samplerState,
					quadCount > 0 ? quadCount : 1);
				return;
			}
			if (isActiveRenderTargetTexture(activeTexture))
			{
				throw new RenderError("Graphaxe Vulkan cannot sample an active render target in the same multi-sampler mesh batch.");
			}
		}

		var activePipeline = getMultiSamplerPipeline(blendMode);
		uploadMultiSamplerMeshBatchGeometry(vertices, vertexCount, indices, indexCount, textures, textureInfo.selectorData, textureInfo.selectorCount,
			useCanonicalQuadIndices);

		var activeSamplerState = samplerState != null ? samplerState : (material != null ? material.samplerState : new SamplerState());
		var descriptorSet = acquireMultiSamplerDescriptorSet(textures, activeSamplerState, textureInfo.samplers);
		if (descriptorSet == null)
		{
			throw new RenderError("Graphaxe Vulkan failed allocating a multi-sampler mesh batch descriptor set.");
		}

		if (!renderCommandBuffer.bindPipeline(activePipeline)
			|| !renderCommandBuffer.bindDescriptorSet(multiSamplerPipelineLayout, descriptorSet)
			|| !pushMultiSamplerConstants(textures)
			|| !renderCommandBuffer.bindVertexBuffer(batchVertexBuffer, 0, Int64.ofInt(batchVertexOffsetBytes))
			|| !renderCommandBuffer.bindIndexBuffer(batchIndexBuffer, Int64.ofInt(batchIndexOffsetBytes))
			|| !renderCommandBuffer.drawIndexed(indexCount))
		{
			throw new RenderError("Graphaxe Vulkan failed recording multi-sampler mesh batch commands: " + VK.getLastError());
		}

		drawCallCount++;
		renderedQuadCount += quadCount > 0 ? quadCount : Std.int(indexCount / 6);
		if (profilingEnabled)
		{
			frameMetrics.meshBatchDrawCalls++;
			frameMetrics.multiTextureBatchDrawCalls++;
			frameMetrics.textureBindCount += activeTextureCount;
		}
	}

	private function drawShaderMaterialMeshBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode,
			textureInfo:BatchTextureInfo, texture:Texture, quadCount:Int, material:ShaderMaterial, ?samplerState:SamplerState):Void
	{
		if (textureInfo != null && textureInfo.mode == TextureBatchMode.MULTI_SAMPLER)
		{
			drawShaderMaterialMultiSamplerFallback(vertices, vertexCount, indices, indexCount, blendMode, textureInfo, material, samplerState);
			return;
		}

		var activeTexture = texture != null ? texture : Texture.sharedWhitePixel();
		var artifact = material != null && material.effect != null ? material.effect.getVulkanShaderArtifact() : null;
		var unsupportedReason = shaderMaterialUnsupportedReason(material, artifact, textureInfo, activeTexture, blendMode);
		if (unsupportedReason != null)
		{
			recordUnsupportedDraw("drawMeshBatch:ShaderMaterial", RenderBatchKind.MESH_BATCH, activeTexture, blendMode, material, samplerState,
				quadCount > 0 ? quadCount : 1, RenderDescriptorTools.describeMaterial(material, "gx.vulkan.shaderMaterial"), unsupportedReason);
			return;
		}
		if (isActiveRenderTargetTexture(activeTexture))
		{
			throw new RenderError("Graphaxe Vulkan cannot sample the active render target in the same pass.");
		}
		for (input in material.textureInputs)
		{
			if (input != null && isActiveRenderTargetTexture(input.texture))
			{
				throw new RenderError("Graphaxe Vulkan cannot sample an active render target ShaderMaterial input in the same pass.");
			}
		}

		var activePipeline = getShaderMaterialPipeline(material, artifact, blendMode);
		uploadShaderMaterialBatchGeometry(vertices, vertexCount, indices, indexCount, material.getVertexFormat(), activeTexture);

		var activeSamplerState = samplerState != null ? samplerState : (material.samplerState != null ? material.samplerState : new SamplerState());
		var textureHandle = prepareTexture(activeTexture);
		if (textureHandle == null || textureHandle.native == null)
		{
			throw new RenderError("Graphaxe Vulkan failed preparing a ShaderMaterial primary texture: " + describeLastTexturePrepareFailure(activeTexture));
		}

		var resource:VulkanTextureResource = cast textureHandle.native;
		var descriptorSet = acquireShaderMaterialDescriptorSet(resource, activeSamplerState, material, artifact, activeTexture);
		if (descriptorSet == null)
		{
			throw new RenderError("Graphaxe Vulkan failed allocating a ShaderMaterial descriptor set.");
		}

		if (!renderCommandBuffer.bindPipeline(activePipeline)
			|| !renderCommandBuffer.bindDescriptorSet(shaderMaterialPipelineLayout, descriptorSet)
			|| !renderCommandBuffer.bindVertexBuffer(batchVertexBuffer, 0, Int64.ofInt(batchVertexOffsetBytes))
			|| !renderCommandBuffer.bindIndexBuffer(batchIndexBuffer, Int64.ofInt(batchIndexOffsetBytes))
			|| !renderCommandBuffer.drawIndexed(indexCount))
		{
			throw new RenderError("Graphaxe Vulkan failed recording ShaderMaterial mesh batch commands: " + VK.getLastError());
		}

		drawCallCount++;
		renderedQuadCount += quadCount > 0 ? quadCount : Std.int(indexCount / 6);
		if (profilingEnabled)
		{
			frameMetrics.meshBatchDrawCalls++;
			frameMetrics.singleTextureBatchDrawCalls++;
			frameMetrics.textureBindCount += 1 + countShaderMaterialTextureInputs(material, artifact);
		}
	}

	private function drawShaderMaterialMultiSamplerFallback(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode,
			textureInfo:BatchTextureInfo, material:ShaderMaterial, ?samplerState:SamplerState):Void
	{
		var textures = textureInfo != null ? textureInfo.textures : null;
		var activeTextureCount = getMultiSamplerTextureCount(textures);
		if (activeTextureCount <= 0 || activeTextureCount > VULKAN_BATCH_TEXTURE_SLOTS)
		{
			recordUnsupportedDraw("drawMeshBatch:ShaderMaterial", RenderBatchKind.MESH_BATCH, firstMultiSamplerTexture(textures), blendMode, material,
				samplerState, 1, RenderDescriptorTools.describeMaterial(material, "gx.vulkan.shaderMaterial"),
				"ShaderMaterial multi-sampler fallback received unsupported texture count `" + activeTextureCount + "`.");
			return;
		}

		var format = material != null ? material.getVertexFormat() : VertexDataFormat.STANDARD;
		var stride = format != null ? format.stride : VertexData.ELEMENTS_PER_VERTEX;
		var selectors = textureInfo != null ? textureInfo.selectorData : null;
		var selectorCount = textureInfo != null ? textureInfo.selectorCount : 0;
		inline function slotOf(at:Int):Int return resolveMultiSamplerSelector(selectors, selectorCount, indices[at], activeTextureCount);
		// In the order they were added, as they may lie on each other: a draw for each run of triangles with one texture
		var start = 0;
		while (start < indexCount)
		{
			var slot = slotOf(start), end = start + 3;
			while (end < indexCount && slotOf(end) == slot) end += 3;
			if (end > indexCount) end = indexCount;
			var first:Int = indices[start], last:Int = first;
			for (at in start...end)
			{
				var vertex:Int = indices[at];
				if (vertex < first) first = vertex;
				if (vertex > last) last = vertex;
			}
			var runIndices = new UInt16Array(end - start);
			for (at in start...end) runIndices[at - start] = indices[at] - first;
			var activeTexture = resolveMultiSamplerTexture(textures, slot);
			drawShaderMaterialMeshBatch(vertices.subarray(first * stride, (last + 1) * stride), last + 1 - first, runIndices, end - start, blendMode,
				BatchTextureInfo.single(activeTexture), activeTexture, Std.int((end - start) / 6), material, samplerState);
			start = end;
		}
	}

	private function shaderMaterialUnsupportedReason(material:ShaderMaterial, artifact:VulkanShaderArtifact, textureInfo:BatchTextureInfo, activeTexture:Texture,
			blendMode:BlendMode):String
	{
		if (material == null) return "missing ShaderMaterial";
		var effectKey = material.effect != null ? material.effect.programKey : "null";
		if (artifact == null || artifact.fragmentSpirv == null)
		{
			return "ShaderMaterial `" + effectKey + "` has no Vulkan SPIR-V fragment artifact. Register a VulkanShaderArtifact or override getVulkanShaderArtifact().";
		}
		if (!canSubmitShaderMaterialVertexFormat(material, artifact))
		{
			return "ShaderMaterial `" + effectKey + "` uses vertex format `" + material.getVertexFormat().signature
				+ "` but the artifact does not provide a matching Vulkan vertex SPIR-V.";
		}
		if (!BlendMode.isFixedFunction(blendMode)) return "ShaderMaterial `" + effectKey + "` uses non-fixed-function blend mode `" + blendMode + "`.";
		if (textureInfo == null || textureInfo.mode != TextureBatchMode.SINGLE)
		{
			return "ShaderMaterial `" + effectKey + "` currently requires a single primary texture on Vulkan.";
		}
		if (!canSampleTexture(activeTexture)) return "ShaderMaterial `" + effectKey + "` primary texture is not sampleable by Vulkan.";
		var inputReason = shaderMaterialInputUnsupportedReason(material, artifact);
		return inputReason;
	}

	private inline function canSubmitShaderMaterialVertexFormat(material:ShaderMaterial, artifact:VulkanShaderArtifact):Bool
	{
		if (artifact == null || material == null) return false;
		if (artifact.usesDefaultVertexShader && artifact.vertexSpirv == null)
		{
			return material.getVertexFormat().isStandard();
		}
		return artifact.vertexSpirv != null;
	}

	private function canSampleShaderMaterialInputs(material:ShaderMaterial, artifact:VulkanShaderArtifact):Bool
	{
		return shaderMaterialInputUnsupportedReason(material, artifact) == null;
	}

	private function shaderMaterialInputUnsupportedReason(material:ShaderMaterial, artifact:VulkanShaderArtifact):String
	{
		var effectKey = material != null && material.effect != null ? material.effect.programKey : "null";
		if (artifact.textureInputNames.length > SHADER_MATERIAL_MAX_TEXTURE_INPUTS)
		{
			return "ShaderMaterial `" + effectKey + "` declares " + artifact.textureInputNames.length + " Vulkan texture inputs, max supported is "
				+ SHADER_MATERIAL_MAX_TEXTURE_INPUTS + ".";
		}
		for (name in artifact.textureInputNames)
		{
			var input = findShaderMaterialTextureInput(material, name);
			if (input == null || input.texture == null)
			{
				return "ShaderMaterial `" + effectKey + "` is missing Vulkan texture input `" + name + "`.";
			}
			if (!canSampleTexture(input.texture))
			{
				return "ShaderMaterial `" + effectKey + "` texture input `" + name + "` is not sampleable by Vulkan.";
			}
		}
		return null;
	}

	private function drawSdfMeshBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode,
			textureInfo:BatchTextureInfo, texture:Texture, quadCount:Int, material:SDFMaterial, ?samplerState:SamplerState, materialScale:Float = 1.0):Void
	{
		if (textureInfo != null && textureInfo.mode == TextureBatchMode.MULTI_SAMPLER)
		{
			drawSdfMultiSamplerMeshBatch(vertices, vertexCount, indices, indexCount, blendMode, textureInfo, quadCount, material, samplerState, materialScale);
			return;
		}
		if (textureInfo != null && textureInfo.mode == TextureBatchMode.TEXTURE_ARRAY)
		{
			drawSdfTextureArrayMeshBatch(vertices, vertexCount, indices, indexCount, blendMode, textureInfo, quadCount, material, samplerState, materialScale);
			return;
		}
		if (textureInfo != null && textureInfo.mode == TextureBatchMode.MULTI_ARRAY_SAMPLER)
		{
			drawMultiArraySamplerMeshBatch(vertices, vertexCount, indices, indexCount, blendMode, textureInfo, quadCount, samplerState, material, false, material,
				materialScale);
			return;
		}
		if (!BlendMode.isFixedFunction(blendMode)
			|| textureInfo == null
			|| textureInfo.mode != TextureBatchMode.SINGLE
			|| !canSampleTexture(texture))
		{
			recordUnsupportedDraw("drawMeshBatch", RenderBatchKind.MESH_BATCH, texture, blendMode, material, samplerState, quadCount > 0 ? quadCount : 1);
			return;
		}
		if (isActiveRenderTargetTexture(texture))
		{
			throw new RenderError("Graphaxe Vulkan cannot sample the active render target in the same pass.");
		}

		var activePipeline = getSdfPipeline(blendMode);
		uploadMeshBatchGeometry(vertices, vertexCount, indices, indexCount, texture);

		var activeSamplerState = resolveSdfSamplerState(samplerState, material);
		var textureHandle = prepareTexture(texture);
		if (textureHandle == null || textureHandle.native == null)
		{
			throw new RenderError("Graphaxe Vulkan failed preparing an SDF mesh batch texture.");
		}

		var resource:VulkanTextureResource = cast textureHandle.native;
		var descriptorSet = acquireSdfDescriptorSet(resource, activeSamplerState, material, materialScale, texture);
		if (descriptorSet == null)
		{
			throw new RenderError("Graphaxe Vulkan failed allocating an SDF mesh batch descriptor set.");
		}

		if (!renderCommandBuffer.bindPipeline(activePipeline)
			|| !renderCommandBuffer.bindDescriptorSet(sdfPipelineLayout, descriptorSet)
			|| !renderCommandBuffer.bindVertexBuffer(batchVertexBuffer, 0, Int64.ofInt(batchVertexOffsetBytes))
			|| !renderCommandBuffer.bindIndexBuffer(batchIndexBuffer, Int64.ofInt(batchIndexOffsetBytes))
			|| !renderCommandBuffer.drawIndexed(indexCount))
		{
			throw new RenderError("Graphaxe Vulkan failed recording SDF mesh batch commands: " + VK.getLastError());
		}

		drawCallCount++;
		renderedQuadCount += quadCount > 0 ? quadCount : Std.int(indexCount / 6);
		if (profilingEnabled)
		{
			frameMetrics.meshBatchDrawCalls++;
			frameMetrics.singleTextureBatchDrawCalls++;
			frameMetrics.textureBindCount++;
		}
	}

	private function drawSdfTextureArrayMeshBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode,
			textureInfo:BatchTextureInfo, quadCount:Int, material:SDFMaterial, ?samplerState:SamplerState, materialScale:Float = 1.0):Void
	{
		var family = textureInfo != null ? textureInfo.arrayFamily : null;
		var unsupportedReason = textureArrayUnsupportedReason(family);
		if (!BlendMode.isFixedFunction(blendMode) || unsupportedReason != null)
		{
			recordUnsupportedDraw("drawMeshBatch", RenderBatchKind.MESH_BATCH, material != null ? material.texture : null, blendMode, material, samplerState,
				quadCount > 0 ? quadCount : 1, null, unsupportedReason);
			return;
		}

		var resource = prepareTextureArrayFamilyResource(family);
		if (resource == null)
		{
			recordUnsupportedDraw("drawMeshBatch", RenderBatchKind.MESH_BATCH, material != null ? material.texture : null, blendMode, material, samplerState,
				quadCount > 0 ? quadCount : 1, null, lastTexturePrepareFailure);
			return;
		}

		var activePipeline = getSdfTextureArrayPipeline(blendMode);
		uploadTextureArrayMeshBatchGeometry(vertices, vertexCount, indices, indexCount, textureInfo.selectorData, textureInfo.selectorCount, family.layerCount);

		var activeSamplerState = resolveSdfSamplerState(samplerState, material);
		var descriptorSet = acquireSdfTextureArrayDescriptorSet(resource, activeSamplerState, material, materialScale, family);
		if (descriptorSet == null)
		{
			throw new RenderError("Graphaxe Vulkan failed allocating an SDF texture-array mesh batch descriptor set.");
		}

		if (!renderCommandBuffer.bindPipeline(activePipeline)
			|| !renderCommandBuffer.bindDescriptorSet(sdfTextureArrayPipelineLayout, descriptorSet)
			|| !renderCommandBuffer.bindVertexBuffer(batchVertexBuffer, 0, Int64.ofInt(batchVertexOffsetBytes))
			|| !renderCommandBuffer.bindIndexBuffer(batchIndexBuffer, Int64.ofInt(batchIndexOffsetBytes))
			|| !renderCommandBuffer.drawIndexed(indexCount))
		{
			throw new RenderError("Graphaxe Vulkan failed recording SDF texture-array mesh batch commands: " + VK.getLastError());
		}

		drawCallCount++;
		renderedQuadCount += quadCount > 0 ? quadCount : Std.int(indexCount / 6);
		if (profilingEnabled)
		{
			frameMetrics.meshBatchDrawCalls++;
			frameMetrics.arrayTextureBatchDrawCalls++;
			frameMetrics.textureBindCount++;
		}
	}

	private function drawSdfMultiSamplerMeshBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode,
			textureInfo:BatchTextureInfo, quadCount:Int, material:SDFMaterial, ?samplerState:SamplerState, materialScale:Float = 1.0):Void
	{
		var textures = textureInfo != null ? textureInfo.textures : null;
		var activeTextureCount = getMultiSamplerTextureCount(textures);
		if (!BlendMode.isFixedFunction(blendMode) || activeTextureCount <= 0 || activeTextureCount > VULKAN_BATCH_TEXTURE_SLOTS)
		{
			recordUnsupportedDraw("drawMeshBatch", RenderBatchKind.MESH_BATCH, firstMultiSamplerTexture(textures), blendMode, material, samplerState,
				quadCount > 0 ? quadCount : 1);
			return;
		}

		for (index in 0...activeTextureCount)
		{
			var activeTexture = resolveMultiSamplerTexture(textures, index);
			if (!canSampleTexture(activeTexture))
			{
				recordUnsupportedDraw("drawMeshBatch", RenderBatchKind.MESH_BATCH, activeTexture, blendMode, material, samplerState,
					quadCount > 0 ? quadCount : 1);
				return;
			}
			if (isActiveRenderTargetTexture(activeTexture))
			{
				throw new RenderError("Graphaxe Vulkan cannot sample an active render target in the same SDF multi-sampler mesh batch.");
			}
		}

		var activePipeline = getSdfMultiSamplerPipeline(blendMode);
		uploadMultiSamplerMeshBatchGeometry(vertices, vertexCount, indices, indexCount, textures, textureInfo.selectorData, textureInfo.selectorCount);

		var activeSamplerState = resolveSdfSamplerState(samplerState, material);
		var descriptorSet = acquireSdfMultiSamplerDescriptorSet(textures, activeSamplerState, material, materialScale);
		if (descriptorSet == null)
		{
			throw new RenderError("Graphaxe Vulkan failed allocating an SDF multi-sampler mesh batch descriptor set.");
		}

		if (!renderCommandBuffer.bindPipeline(activePipeline)
			|| !renderCommandBuffer.bindDescriptorSet(sdfMultiSamplerPipelineLayout, descriptorSet)
			|| !renderCommandBuffer.bindVertexBuffer(batchVertexBuffer, 0, Int64.ofInt(batchVertexOffsetBytes))
			|| !renderCommandBuffer.bindIndexBuffer(batchIndexBuffer, Int64.ofInt(batchIndexOffsetBytes))
			|| !renderCommandBuffer.drawIndexed(indexCount))
		{
			throw new RenderError("Graphaxe Vulkan failed recording SDF multi-sampler mesh batch commands: " + VK.getLastError());
		}

		drawCallCount++;
		renderedQuadCount += quadCount > 0 ? quadCount : Std.int(indexCount / 6);
		if (profilingEnabled)
		{
			frameMetrics.meshBatchDrawCalls++;
			frameMetrics.multiTextureBatchDrawCalls++;
			frameMetrics.textureBindCount += activeTextureCount;
		}
	}

	public function drawParticleBatch(instanceData:Float32Array, instanceCount:Int, blendMode:BlendMode, textureInfo:BatchTextureInfo, ?samplerState:SamplerState):Void
	{
		markRetainedCaptureUnsupported();
		if (shouldSkipDebugDraw("drawParticleBatch", textureInfo != null ? textureInfo.texture : null)) return;
		if (instanceData == null || instanceCount <= 0) return;
		if (!frameActive || renderCommandBuffer == null)
		{
			throw new RenderError("Graphaxe Vulkan drawParticleBatch was called outside an active frame.");
		}
		resetCommandBindingCache();

		var resolvedTextureInfo = textureInfo != null ? textureInfo : BatchTextureInfo.single(null);
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		if (!BlendMode.isFixedFunction(resolvedBlendMode))
		{
			recordUnsupportedDraw("drawParticleBatch", RenderBatchKind.PARTICLE_BATCH, resolvedTextureInfo.texture, resolvedBlendMode, null, samplerState,
				instanceCount);
			return;
		}

		switch (resolvedTextureInfo.mode)
		{
			case TextureBatchMode.SINGLE:
				var texture = resolvedTextureInfo.texture != null ? resolvedTextureInfo.texture : Texture.sharedWhitePixel();
				if (!canSampleTexture(texture))
				{
					recordUnsupportedDraw("drawParticleBatch", RenderBatchKind.PARTICLE_BATCH, texture, resolvedBlendMode, null, samplerState, instanceCount);
					return;
				}
				drawParticleSingleBatch(instanceData, instanceCount, resolvedBlendMode, texture, samplerState);

			case TextureBatchMode.MULTI_SAMPLER:
				var textures = resolvedTextureInfo.textures;
				if (textures == null || textures.length == 0)
				{
					recordUnsupportedDraw("drawParticleBatch", RenderBatchKind.PARTICLE_BATCH, null, resolvedBlendMode, null, samplerState, instanceCount);
					return;
				}

				for (texture in textures)
				{
					var activeTexture = texture != null ? texture : Texture.sharedWhitePixel();
					if (!canSampleTexture(activeTexture))
					{
						recordUnsupportedDraw("drawParticleBatch", RenderBatchKind.PARTICLE_BATCH, activeTexture, resolvedBlendMode, null, samplerState,
							instanceCount);
						return;
					}
				}

				drawParticleMultiSamplerBatch(instanceData, instanceCount, resolvedBlendMode, textures, samplerState);

			case TextureBatchMode.TEXTURE_ARRAY:
				if (textureArrayUnsupportedReason(resolvedTextureInfo.arrayFamily) != null)
				{
					recordUnsupportedDraw("drawParticleBatch", RenderBatchKind.PARTICLE_BATCH, resolvedTextureInfo.texture, resolvedBlendMode, null,
						samplerState, instanceCount, null, textureArrayUnsupportedReason(resolvedTextureInfo.arrayFamily));
					return;
				}
				drawParticleTextureArrayBatch(instanceData, instanceCount, resolvedBlendMode, resolvedTextureInfo.arrayFamily, samplerState);

			default:
				recordUnsupportedDraw("drawParticleBatch", RenderBatchKind.PARTICLE_BATCH, resolvedTextureInfo.texture, resolvedBlendMode, null, samplerState,
					instanceCount);
		}
	}

	private function drawParticleSingleBatch(instanceData:Float32Array, instanceCount:Int, blendMode:BlendMode, texture:Texture,
			samplerState:SamplerState):Void
	{
		var activeTexture = texture != null ? texture : Texture.sharedWhitePixel();
		var activeSamplerState = samplerState != null ? samplerState : new SamplerState();
		var activePipeline = getParticlePipeline(blendMode);
		var resource = prepareTextureResourceForSampler(activeTexture, activeSamplerState, "particle batch");
		if (resource == null) return;
		var descriptorSet = acquireTextureDescriptorSet(resource, activeSamplerState);
		if (descriptorSet == null)
		{
			throw new RenderError("Graphaxe Vulkan failed allocating a particle descriptor set.");
		}
		var instanceOffsetBytes = uploadParticleInstanceData(instanceData, instanceCount);

		if (!renderCommandBuffer.bindPipeline(activePipeline)
			|| !renderCommandBuffer.bindDescriptorSet(particlePipelineLayout, descriptorSet)
			|| !pushParticleSingleConstants(activeTexture)
			|| !renderCommandBuffer.bindVertexBuffer(particleUnitVertexBuffer, 0)
			|| !renderCommandBuffer.bindVertexBuffer(batchVertexBuffer, 1, Int64.ofInt(instanceOffsetBytes))
			|| !renderCommandBuffer.bindIndexBuffer(particleIndexBuffer)
			|| !renderCommandBuffer.drawIndexed(6, instanceCount))
		{
			throw new RenderError("Graphaxe Vulkan failed recording particle batch commands: " + VK.getLastError());
		}

		drawCallCount++;
		renderedQuadCount += instanceCount;
		if (profilingEnabled)
		{
			frameMetrics.meshBatchDrawCalls++;
			frameMetrics.singleTextureBatchDrawCalls++;
			frameMetrics.textureBindCount++;
		}
	}

	private function drawParticleMultiSamplerBatch(instanceData:Float32Array, instanceCount:Int, blendMode:BlendMode, textures:Array<Texture>,
			samplerState:SamplerState):Void
	{
		var activeTextureCount = getMultiSamplerTextureCount(textures);
		if (activeTextureCount <= 0 || activeTextureCount > VULKAN_BATCH_TEXTURE_SLOTS)
		{
			recordUnsupportedDraw("drawParticleBatch", RenderBatchKind.PARTICLE_BATCH, firstMultiSamplerTexture(textures), blendMode, null, samplerState,
				instanceCount, null, "Vulkan particle multi-sampler texture count `" + activeTextureCount + "` exceeds supported slots `"
					+ VULKAN_BATCH_TEXTURE_SLOTS + "`.");
			return;
		}

		var activeSamplerState = samplerState != null ? samplerState : new SamplerState();
		var activePipeline = getParticleMultiSamplerPipeline(blendMode);
		var descriptorSet = acquireMultiSamplerDescriptorSet(textures, activeSamplerState);
		if (descriptorSet == null)
		{
			throw new RenderError("Graphaxe Vulkan failed allocating a particle multi-sampler descriptor set.");
		}
		var instanceOffsetBytes = uploadParticleInstanceData(instanceData, instanceCount);

		if (!renderCommandBuffer.bindPipeline(activePipeline)
			|| !renderCommandBuffer.bindDescriptorSet(particleMultiPipelineLayout, descriptorSet)
			|| !pushParticleMultiSamplerConstants(textures)
			|| !renderCommandBuffer.bindVertexBuffer(particleUnitVertexBuffer, 0)
			|| !renderCommandBuffer.bindVertexBuffer(batchVertexBuffer, 1, Int64.ofInt(instanceOffsetBytes))
			|| !renderCommandBuffer.bindIndexBuffer(particleIndexBuffer)
			|| !renderCommandBuffer.drawIndexed(6, instanceCount))
		{
			throw new RenderError("Graphaxe Vulkan failed recording particle multi-sampler batch commands: " + VK.getLastError());
		}

		drawCallCount++;
		renderedQuadCount += instanceCount;
		if (profilingEnabled)
		{
			frameMetrics.meshBatchDrawCalls++;
			frameMetrics.multiTextureBatchDrawCalls++;
			frameMetrics.textureBindCount += activeTextureCount;
		}
	}

	private function drawParticleTextureArrayBatch(instanceData:Float32Array, instanceCount:Int, blendMode:BlendMode, family:TextureArrayFamily,
			samplerState:SamplerState):Void
	{
		var resource = prepareTextureArrayFamilyResource(family);
		if (resource == null)
		{
			recordUnsupportedDraw("drawParticleBatch", RenderBatchKind.PARTICLE_BATCH, null, blendMode, null, samplerState, instanceCount, null,
				lastTexturePrepareFailure);
			return;
		}

		var activeSamplerState = samplerState != null ? samplerState : new SamplerState();
		var activePipeline = getParticleTextureArrayPipeline(blendMode);
		var descriptorSet = acquireTextureArrayDescriptorSet(resource, activeSamplerState);
		if (descriptorSet == null)
		{
			throw new RenderError("Graphaxe Vulkan failed allocating a particle texture-array descriptor set.");
		}
		var instanceOffsetBytes = uploadParticleInstanceData(instanceData, instanceCount);

		if (!renderCommandBuffer.bindPipeline(activePipeline)
			|| !renderCommandBuffer.bindDescriptorSet(particleArrayPipelineLayout, descriptorSet)
			|| !pushParticleTextureArrayConstants(family)
			|| !renderCommandBuffer.bindVertexBuffer(particleUnitVertexBuffer, 0)
			|| !renderCommandBuffer.bindVertexBuffer(batchVertexBuffer, 1, Int64.ofInt(instanceOffsetBytes))
			|| !renderCommandBuffer.bindIndexBuffer(particleIndexBuffer)
			|| !renderCommandBuffer.drawIndexed(6, instanceCount))
		{
			throw new RenderError("Graphaxe Vulkan failed recording particle texture-array batch commands: " + VK.getLastError());
		}

		drawCallCount++;
		renderedQuadCount += instanceCount;
		if (profilingEnabled)
		{
			frameMetrics.meshBatchDrawCalls++;
			frameMetrics.arrayTextureBatchDrawCalls++;
			frameMetrics.textureBindCount++;
		}
	}

	private function drawParticleFallbackForTextureArray(instanceData:Float32Array, instanceCount:Int, blendMode:BlendMode, family:TextureArrayFamily,
			samplerState:SamplerState):Void
	{
		var chunkCapacity = instanceCount < MAX_PARTICLE_FALLBACK_QUADS ? instanceCount : MAX_PARTICLE_FALLBACK_QUADS;
		ensureParticleFallbackCapacity(chunkCapacity);
		var layerSelectors = new Float32Array(chunkCapacity * 4);

		var chunkCount = 0;
		for (instanceIndex in 0...instanceCount)
		{
			var instanceOffset = instanceIndex * ParticleBatch.INSTANCE_FLOATS;
			writeParticleFallbackQuad(instanceData, instanceOffset, chunkCount);
			var layer = resolveTextureArrayLayerSelector(null, 0, 0, family != null ? family.layerCount : 1);
			layer = Std.int(instanceData[instanceOffset + 7] + 0.5);
			if (layer < 0) layer = 0;
			if (family != null && layer >= family.layerCount) layer = family.layerCount - 1;
			var selectorOffset = chunkCount * 4;
			layerSelectors[selectorOffset] = layer;
			layerSelectors[selectorOffset + 1] = layer;
			layerSelectors[selectorOffset + 2] = layer;
			layerSelectors[selectorOffset + 3] = layer;
			chunkCount++;
			if (chunkCount == chunkCapacity)
			{
				flushParticleTextureArrayFallbackChunk(chunkCount, blendMode, family, samplerState, layerSelectors);
				chunkCount = 0;
			}
		}

		if (chunkCount > 0)
		{
			flushParticleTextureArrayFallbackChunk(chunkCount, blendMode, family, samplerState, layerSelectors);
		}
	}

	private function drawParticleFallbackForTexture(instanceData:Float32Array, instanceCount:Int, blendMode:BlendMode, texture:Texture,
			samplerState:SamplerState, selectorFilter:Int):Void
	{
		var chunkCapacity = instanceCount < MAX_PARTICLE_FALLBACK_QUADS ? instanceCount : MAX_PARTICLE_FALLBACK_QUADS;
		ensureParticleFallbackCapacity(chunkCapacity);

		var chunkCount = 0;
		for (instanceIndex in 0...instanceCount)
		{
			var instanceOffset = instanceIndex * ParticleBatch.INSTANCE_FLOATS;
			if (selectorFilter >= 0 && Std.int(instanceData[instanceOffset + 6]) != selectorFilter)
			{
				continue;
			}

			writeParticleFallbackQuad(instanceData, instanceOffset, chunkCount);
			chunkCount++;
			if (chunkCount == chunkCapacity)
			{
				flushParticleFallbackChunk(chunkCount, blendMode, texture, samplerState);
				chunkCount = 0;
			}
		}

		if (chunkCount > 0)
		{
			flushParticleFallbackChunk(chunkCount, blendMode, texture, samplerState);
		}
	}

	private function ensureParticleFallbackCapacity(quadCapacity:Int):Void
	{
		if (quadCapacity <= 0) quadCapacity = 1;
		var requiredVertexFloats = quadCapacity * 4 * VertexData.ELEMENTS_PER_VERTEX;
		if (particleFallbackVertices == null || particleFallbackVertices.length < requiredVertexFloats)
		{
			particleFallbackVertices = new Float32Array(requiredVertexFloats);
		}

		if (particleFallbackIndices == null || particleFallbackIndexQuadCapacity < quadCapacity)
		{
			particleFallbackIndices = new UInt16Array(quadCapacity * 6);
			for (quadIndex in 0...quadCapacity)
			{
				var vertexBase = quadIndex * 4;
				var indexBase = quadIndex * 6;
				particleFallbackIndices[indexBase] = vertexBase;
				particleFallbackIndices[indexBase + 1] = vertexBase + 1;
				particleFallbackIndices[indexBase + 2] = vertexBase + 2;
				particleFallbackIndices[indexBase + 3] = vertexBase + 2;
				particleFallbackIndices[indexBase + 4] = vertexBase + 3;
				particleFallbackIndices[indexBase + 5] = vertexBase;
			}
			particleFallbackIndexQuadCapacity = quadCapacity;
		}
	}

	private inline function writeParticleFallbackQuad(instanceData:Float32Array, instanceOffset:Int, quadIndex:Int):Void
	{
		var basisA = instanceData[instanceOffset];
		var basisB = instanceData[instanceOffset + 1];
		var basisC = instanceData[instanceOffset + 2];
		var basisD = instanceData[instanceOffset + 3];
		var translateX = instanceData[instanceOffset + 4];
		var translateY = instanceData[instanceOffset + 5];
		var localX = instanceData[instanceOffset + 8];
		var localY = instanceData[instanceOffset + 9];
		var localWidth = instanceData[instanceOffset + 10];
		var localHeight = instanceData[instanceOffset + 11];
		var u = instanceData[instanceOffset + 12];
		var v = instanceData[instanceOffset + 13];
		var du = instanceData[instanceOffset + 14];
		var dv = instanceData[instanceOffset + 15];
		var red = instanceData[instanceOffset + 16];
		var green = instanceData[instanceOffset + 17];
		var blue = instanceData[instanceOffset + 18];
		var alpha = instanceData[instanceOffset + 19];
		var vertexOffset = quadIndex * 4 * VertexData.ELEMENTS_PER_VERTEX;

		writeParticleFallbackVertex(vertexOffset, basisA, basisB, basisC, basisD, translateX, translateY, localX, localY, u, v, red, green, blue,
			alpha);
		writeParticleFallbackVertex(vertexOffset + VertexData.ELEMENTS_PER_VERTEX, basisA, basisB, basisC, basisD, translateX, translateY,
			localX + localWidth, localY, u + du, v, red, green, blue, alpha);
		writeParticleFallbackVertex(vertexOffset + VertexData.ELEMENTS_PER_VERTEX * 2, basisA, basisB, basisC, basisD, translateX, translateY,
			localX + localWidth, localY + localHeight, u + du, v + dv, red, green, blue, alpha);
		writeParticleFallbackVertex(vertexOffset + VertexData.ELEMENTS_PER_VERTEX * 3, basisA, basisB, basisC, basisD, translateX, translateY,
			localX, localY + localHeight, u, v + dv, red, green, blue, alpha);
	}

	private inline function writeParticleFallbackVertex(vertexOffset:Int, basisA:Float, basisB:Float, basisC:Float, basisD:Float, translateX:Float,
			translateY:Float, localX:Float, localY:Float, u:Float, v:Float, red:Float, green:Float, blue:Float, alpha:Float):Void
	{
		particleFallbackVertices[vertexOffset] = basisA * localX + basisC * localY + translateX;
		particleFallbackVertices[vertexOffset + 1] = basisB * localX + basisD * localY + translateY;
		particleFallbackVertices[vertexOffset + 2] = u;
		particleFallbackVertices[vertexOffset + 3] = v;
		particleFallbackVertices[vertexOffset + 4] = red;
		particleFallbackVertices[vertexOffset + 5] = green;
		particleFallbackVertices[vertexOffset + 6] = blue;
		particleFallbackVertices[vertexOffset + 7] = alpha;
	}

	private inline function flushParticleFallbackChunk(quadCount:Int, blendMode:BlendMode, texture:Texture, samplerState:SamplerState):Void
	{
		drawMeshBatch(particleFallbackVertices, quadCount * 4, particleFallbackIndices, quadCount * 6, blendMode, BatchTextureInfo.single(texture),
			quadCount, true, samplerState);
	}

	private inline function flushParticleTextureArrayFallbackChunk(quadCount:Int, blendMode:BlendMode, family:TextureArrayFamily, samplerState:SamplerState,
			layerSelectors:Float32Array):Void
	{
		drawMeshBatch(particleFallbackVertices, quadCount * 4, particleFallbackIndices, quadCount * 6, blendMode,
			BatchTextureInfo.textureArray(family, layerSelectors, quadCount * 4), quadCount, true, samplerState);
	}

	public function drawVideo(video:Video, transform:Matrix, alpha:Float, blendMode:BlendMode):Void
	{
		markRetainedCaptureUnsupported();
		if (video == null) return;

		var width = video.getLocalBoundsWidth();
		var height = video.getLocalBoundsHeight();
		if (width <= 0.0 || height <= 0.0) return;
		resetCommandBindingCache();

		#if (cpp || hl)
		if (drawNativeVideoPath(video, transform, null, width, height, alpha, blendMode))
		{
			return;
		}
		#end
	}

	public function drawProjectedVideo(video:Video, transform:Matrix, projection:Projection3D, alpha:Float, blendMode:BlendMode):Void
	{
		markRetainedCaptureUnsupported();
		if (video == null || projection == null)
		{
			drawVideo(video, transform, alpha, blendMode);
			return;
		}

		var width = video.getLocalBoundsWidth();
		var height = video.getLocalBoundsHeight();
		if (width <= 0.0 || height <= 0.0) return;
		resetCommandBindingCache();

		#if (cpp || hl)
		if (drawNativeVideoPath(video, transform, projection, width, height, alpha, blendMode))
		{
			return;
		}
		#else
		drawVideo(video, transform, alpha, blendMode);
		#end
	}

	#if (cpp || hl)
	private function drawNativeVideoPath(video:Video, transform:Matrix, projection:Projection3D, width:Float, height:Float, alpha:Float,
			blendMode:BlendMode):Bool
	{
		if (video == null || video.nativeVideo == null || video.nativeVideo.source == null) return false;

		var nativeVideo = video.nativeVideo;
		nativeVideo.__ensureContextGeneration(contextGeneration);
		transform = nativeVideo.__frameTransform(transform, width, height);
		if (nativeVideo.__getRotation() % 180 != 0) {var swap = width; width = height; height = swap;}

		var surfaceKind = nativeVideo.__getSurfaceKind();
		var renderPath = NativeVideoRenderSelector.resolvePreferredPath(surfaceKind, nativeVideoGpuCompositionSupported,
			nativeVideoDirectYuvTargetSupported);
		var allowFallback = NativeVideoRenderSelector.allowsFallback();
		while (renderPath != null)
		{
			switch (renderPath)
			{
				case NativeVideoRenderPath.DIRECT_YUV:
					if (BlendMode.isFixedFunction(blendMode))
					{
						try
						{
							releaseNativeVideoCpuTexture(video);
							if (drawNativeVideoYuv(video, transform, projection, width, height, alpha, blendMode))
							{
								return true;
							}
						}
						catch (error:Dynamic)
						{
							nativeVideoDirectYuvTargetSupported = false;
							bootLog("Vulkan native video direct YUV path failed: " + Std.string(error));
						}
					}

				case NativeVideoRenderPath.GPU_COMPOSITE:
					var texture:Texture = null;
					try
					{
						texture = composeNativeVideoTexture(video, nativeVideo, video.smoothing);
					}
					catch (error:Dynamic)
					{
						texture = null;
						nativeVideoGpuCompositionSupported = false;
						bootLog("Vulkan native video GPU composite path failed: " + Std.string(error));
					}
					if (drawNativeVideoTexture(texture, transform, projection, width, height, alpha, blendMode, video.smoothing))
					{
						return true;
					}

				case NativeVideoRenderPath.NATIVE_RGBA_TEXTURE:
					// The native backend's RGBA texture path is GL texture-id based. Vulkan keeps behavior
					// alive by using its own RGBA upload texture instead of exposing a misleading GL handle.
					if (drawNativeVideoTexture(prepareNativeVideoCpuTexture(video), transform, projection, width, height, alpha, blendMode,
						video.smoothing))
					{
						return true;
					}

				case NativeVideoRenderPath.CPU_UPLOAD:
					if (drawNativeVideoTexture(prepareNativeVideoCpuTexture(video), transform, projection, width, height, alpha, blendMode,
						video.smoothing))
					{
						return true;
					}
			}

			if (!allowFallback) return false;
			if (renderPath == NativeVideoRenderPath.GPU_COMPOSITE)
			{
				nativeVideoGpuCompositionSupported = false;
			}
			renderPath = NativeVideoRenderSelector.resolveFallbackPath(renderPath, surfaceKind, nativeVideoGpuCompositionSupported,
				nativeVideoDirectYuvTargetSupported);
		}

		return false;
	}

	private function drawNativeVideoTexture(texture:Texture, transform:Matrix, projection:Projection3D, width:Float, height:Float, alpha:Float,
			blendMode:BlendMode, smoothing:Bool):Bool
	{
		if (texture == null) return false;
		var samplerState = resolveVideoSamplerState(smoothing);
		if (projection != null)
		{
			drawProjectedTexturedQuad(texture, transform, projection, width, height, alpha, blendMode, samplerState);
		}
		else
		{
			drawTexturedQuad(transform, width, height, alpha, blendMode, texture, samplerState);
		}
		return true;
	}

	private function drawNativeVideoYuv(video:Video, transform:Matrix, projection:Projection3D, width:Float, height:Float, alpha:Float,
			blendMode:BlendMode):Bool
	{
		if (!BlendMode.isFixedFunction(blendMode)) return false;
		var planes = prepareNativeVideoYuvPlanes(video);
		if (planes == null || planes.y == null || planes.uv == null) return false;

		var activePipeline = getVideoYuvPipeline(blendMode);
		var activeSamplerState = resolveVideoSamplerState(video.smoothing);
		var descriptorSet = acquireVideoYuvDescriptorSet(planes.y, planes.uv, activeSamplerState);
		if (descriptorSet == null)
		{
			throw new RenderError("Graphaxe Vulkan failed allocating a video YUV descriptor set.");
		}

		writeVideoYuvQuadVertices(transform, projection, width, height, clampUnit(alpha));
		uploadMeshBatchGeometry(videoQuadVertices, 4, videoQuadIndices, 6);

		if (!renderCommandBuffer.bindPipeline(activePipeline)
			|| !renderCommandBuffer.bindDescriptorSet(videoYuvPipelineLayout, descriptorSet)
			|| !pushVideoYuvConstants()
			|| !renderCommandBuffer.bindVertexBuffer(batchVertexBuffer, 0, Int64.ofInt(batchVertexOffsetBytes))
			|| !renderCommandBuffer.bindIndexBuffer(batchIndexBuffer, Int64.ofInt(batchIndexOffsetBytes))
			|| !renderCommandBuffer.drawIndexed(6))
		{
			throw new RenderError("Graphaxe Vulkan failed recording video YUV commands: " + VK.getLastError());
		}

		drawCallCount++;
		renderedQuadCount++;
		if (profilingEnabled)
		{
			frameMetrics.texturedQuadDrawCalls++;
			frameMetrics.textureBindCount += 2;
		}
		return true;
	}

	private function prepareNativeVideoYuvPlanes(video:Video):VulkanVideoPlaneResources
	{
		if (video == null || video.nativeVideo == null || video.nativeVideo.source == null) return null;

		var nativeVideo = video.nativeVideo;
		var width = nativeVideo.__getFrameWidth();
		var height = nativeVideo.__getFrameHeight();
		if (width <= 0 || height <= 0 || (width & 1) != 0 || (height & 1) != 0) return null;

		nativeVideo.__ensureContextGeneration(contextGeneration);
		nativeVideo.__setFrameMode(NativeVideoFrameMode.CPU_YUV_UPLOAD);
		nativeVideo.__ensureFrameReadyForRender(contextGeneration);

		var yView:UInt8Array = cast nativeVideo.__getYFrameView();
		var uvView:UInt8Array = cast nativeVideo.__getUVFrameView();
		var requiredYLength = width * height;
		var requiredUVLength = width * Std.int(height / 2);
		if (yView == null || uvView == null || yView.length < requiredYLength || uvView.length < requiredUVLength)
		{
			return null;
		}

		var yResource:VulkanTextureResource = cast video.__nativeVulkanPlaneTextureY;
		var uvResource:VulkanTextureResource = cast video.__nativeVulkanPlaneTextureUV;
		var generationMismatch = video.__nativeVulkanPlaneGeneration != contextGeneration;
		var sizeMismatch = video.__nativeVulkanPlaneWidth != width || video.__nativeVulkanPlaneHeight != height;
		if (yResource == null || uvResource == null || generationMismatch || sizeMismatch)
		{
			releaseNativeVideoYuvPlanes(video);
			yResource = createVideoPlaneResource(width, height, VK.FORMAT_R8_UNORM, yView.toBytes(), "video Y");
			uvResource = createVideoPlaneResource(Std.int(width / 2), Std.int(height / 2), VK.FORMAT_R8G8_UNORM, uvView.toBytes(), "video UV");
			if (yResource == null || uvResource == null)
			{
				if (yResource != null) yResource.dispose();
				if (uvResource != null) uvResource.dispose();
				return null;
			}
			video.__nativeVulkanPlaneTextureY = yResource;
			video.__nativeVulkanPlaneTextureUV = uvResource;
			video.__nativeVulkanPlaneGeneration = contextGeneration;
			video.__nativeVulkanPlaneWidth = width;
			video.__nativeVulkanPlaneHeight = height;
			video.__nativeVulkanPlaneSerial = -1;
		}

		var frameSerial = nativeVideo.__getFrameSerial();
		if (video.__nativeVulkanPlaneSerial != frameSerial)
		{
			var yUpdated = updateVideoPlaneResource(yResource, width, height, yView.toBytes(), "video Y");
			var uvUpdated = updateVideoPlaneResource(uvResource, Std.int(width / 2), Std.int(height / 2), uvView.toBytes(), "video UV");
			if (!yUpdated || !uvUpdated) return null;
			video.__nativeVulkanPlaneSerial = frameSerial;
		}

		return new VulkanVideoPlaneResources(yResource, uvResource);
	}

	private function composeNativeVideoTexture(video:Video, nativeVideo:gx.video.NativeVideo, smoothing:Bool):Texture
	{
		if (video == null || nativeVideo == null || nativeVideo.source == null) return null;

		var width = nativeVideo.__getFrameWidth();
		var height = nativeVideo.__getFrameHeight();
		if (width <= 0 || height <= 0) return null;

		var planes = prepareNativeVideoYuvPlanes(video);
		if (planes == null || planes.y == null || planes.uv == null) return null;

		var texture = ensureNativeVideoOutputTexture(video, width, height);
		if (texture == null) return null;

		var frameSerial = nativeVideo.__getFrameSerial();
		if (video.__nativeVulkanOutputSerial == frameSerial && video.__nativeVulkanOutputPath == NativeVideoRenderPath.GPU_COMPOSITE)
		{
			return texture;
		}

		var pushed = false;
		try
		{
			pushTextureRenderTarget(texture);
			pushed = true;
			var identity = new Matrix();
			if (!drawNativeVideoYuv(video, identity, null, width, height, 1.0, BlendMode.NONE))
			{
				popRenderTarget();
				pushed = false;
				return null;
			}
			popRenderTarget();
			pushed = false;
		}
		catch (error:Dynamic)
		{
			if (pushed)
			{
				try
				{
					popRenderTarget();
				}
				catch (_:Dynamic) {}
			}
			throw error;
		}

		video.__nativeVulkanOutputSerial = frameSerial;
		video.__nativeVulkanOutputPath = NativeVideoRenderPath.GPU_COMPOSITE;
		return texture;
	}

	private function prepareNativeVideoCpuTexture(video:Video):Texture
	{
		if (video == null || video.nativeVideo == null || video.nativeVideo.source == null) return null;

		var nativeVideo = video.nativeVideo;
		var width = nativeVideo.__getFrameWidth();
		var height = nativeVideo.__getFrameHeight();
		if (width <= 0 || height <= 0) return null;

		nativeVideo.__ensureContextGeneration(contextGeneration);
		nativeVideo.__setFrameMode(NativeVideoFrameMode.CPU_UPLOAD);
		nativeVideo.__ensureFrameReadyForRender(contextGeneration);

		var rgbaView:UInt8Array = cast nativeVideo.__getRGBAFrameView();
		var requiredLength = width * height * 4;
		if (rgbaView == null || rgbaView.length < requiredLength) return null;

		var texture = ensureNativeVideoOutputTexture(video, width, height);
		if (texture == null || texture.data == null || texture.data.disposed) return null;

		var frameSerial = nativeVideo.__getFrameSerial();
		if (video.__nativeVulkanOutputSerial != frameSerial || video.__nativeVulkanOutputPath != NativeVideoRenderPath.CPU_UPLOAD)
		{
			texture.data.__replacePixels(width, height, rgbaView.toBytes(), false);
			video.__nativeVulkanOutputSerial = frameSerial;
			video.__nativeVulkanOutputPath = NativeVideoRenderPath.CPU_UPLOAD;
		}

		return texture;
	}

	private function ensureNativeVideoOutputTexture(video:Video, width:Int, height:Int):Texture
	{
		if (video == null || width <= 0 || height <= 0) return null;

		var texture = video.__nativeVulkanOutputTexture;
		var generationMismatch = video.__nativeVulkanOutputGeneration != contextGeneration;
		var sizeMismatch = video.__nativeVulkanOutputWidth != width || video.__nativeVulkanOutputHeight != height;
		if (texture == null || texture.data == null || texture.data.disposed || generationMismatch || sizeMismatch)
		{
			releaseNativeVideoCpuTexture(video);
			texture = Texture.fromPixels(width, height, Bytes.alloc(width * height * 4), false);
			video.__nativeVulkanOutputTexture = texture;
			video.__nativeVulkanOutputGeneration = contextGeneration;
			video.__nativeVulkanOutputWidth = width;
			video.__nativeVulkanOutputHeight = height;
			video.__nativeVulkanOutputSerial = -1;
			video.__nativeVulkanOutputPath = null;
		}

		return texture;
	}

	private function releaseNativeVideoCpuTexture(video:Video):Void
	{
		if (video == null) return;
		var texture = video.__nativeVulkanOutputTexture;
		if (texture != null)
		{
			texture.dispose();
		}
		video.__nativeVulkanOutputTexture = null;
		video.__nativeVulkanOutputGeneration = -1;
		video.__nativeVulkanOutputWidth = 0;
		video.__nativeVulkanOutputHeight = 0;
		video.__nativeVulkanOutputSerial = -1;
		video.__nativeVulkanOutputPath = null;
	}

	private function releaseNativeVideoYuvPlanes(video:Video):Void
	{
		if (video == null) return;
		var yResource:VulkanTextureResource = cast video.__nativeVulkanPlaneTextureY;
		var uvResource:VulkanTextureResource = cast video.__nativeVulkanPlaneTextureUV;
		if (yResource != null) yResource.dispose();
		if (uvResource != null) uvResource.dispose();
		video.__nativeVulkanPlaneTextureY = null;
		video.__nativeVulkanPlaneTextureUV = null;
		video.__nativeVulkanPlaneGeneration = -1;
		video.__nativeVulkanPlaneWidth = 0;
		video.__nativeVulkanPlaneHeight = 0;
		video.__nativeVulkanPlaneSerial = -1;
	}
	#end

	private inline function resolveVideoSamplerState(smoothing:Bool):SamplerState
	{
		return smoothing ? videoLinearSamplerState : videoNearestSamplerState;
	}

	private function drawProjectedTexturedQuad(texture:Texture, transform:Matrix, projection:Projection3D, width:Float, height:Float, alpha:Float,
			blendMode:BlendMode, samplerState:SamplerState):Void
	{
		var effectiveAlpha = clampUnit(alpha);
		var u1 = texture != null ? texture.u1 : 0.0;
		var v1 = texture != null ? texture.v1 : 0.0;
		var u2 = texture != null ? texture.u2 : 1.0;
		var v2 = texture != null ? texture.v2 : 1.0;

		writeProjectedVideoVertex(0, transform, projection, 0.0, 0.0, u1, v1, effectiveAlpha);
		writeProjectedVideoVertex(VertexData.ELEMENTS_PER_VERTEX, transform, projection, width, 0.0, u2, v1, effectiveAlpha);
		writeProjectedVideoVertex(VertexData.ELEMENTS_PER_VERTEX * 2, transform, projection, width, height, u2, v2, effectiveAlpha);
		writeProjectedVideoVertex(VertexData.ELEMENTS_PER_VERTEX * 3, transform, projection, 0.0, height, u1, v2, effectiveAlpha);

		drawMeshBatch(videoQuadVertices, 4, videoQuadIndices, 6, blendMode, BatchTextureInfo.single(texture), 1, true, samplerState);
	}

	private function writeVideoYuvQuadVertices(transform:Matrix, projection:Projection3D, width:Float, height:Float, alpha:Float):Void
	{
		writeVideoYuvVertex(0, transform, projection, 0.0, 0.0, 0.0, 0.0, alpha);
		writeVideoYuvVertex(VertexData.ELEMENTS_PER_VERTEX, transform, projection, width, 0.0, 1.0, 0.0, alpha);
		writeVideoYuvVertex(VertexData.ELEMENTS_PER_VERTEX * 2, transform, projection, width, height, 1.0, 1.0, alpha);
		writeVideoYuvVertex(VertexData.ELEMENTS_PER_VERTEX * 3, transform, projection, 0.0, height, 0.0, 1.0, alpha);
	}

	private inline function writeVideoYuvVertex(offset:Int, transform:Matrix, projection:Projection3D, x:Float, y:Float, u:Float, v:Float,
			alpha:Float):Void
	{
		if (projection != null)
		{
			projection.writeProjectedPosition(videoQuadVertices, offset, transform, x, y);
		}
		else
		{
			videoQuadVertices[offset] = transform.a * x + transform.c * y + transform.tx;
			videoQuadVertices[offset + 1] = transform.b * x + transform.d * y + transform.ty;
		}
		videoQuadVertices[offset + 2] = u;
		videoQuadVertices[offset + 3] = v;
		videoQuadVertices[offset + 4] = alpha;
		videoQuadVertices[offset + 5] = alpha;
		videoQuadVertices[offset + 6] = alpha;
		videoQuadVertices[offset + 7] = alpha;
	}

	private inline function writeProjectedVideoVertex(offset:Int, transform:Matrix, projection:Projection3D, x:Float, y:Float, u:Float, v:Float,
			alpha:Float):Void
	{
		projection.writeProjectedPosition(videoQuadVertices, offset, transform, x, y);
		videoQuadVertices[offset + 2] = u;
		videoQuadVertices[offset + 3] = v;
		videoQuadVertices[offset + 4] = alpha;
		videoQuadVertices[offset + 5] = alpha;
		videoQuadVertices[offset + 6] = alpha;
		videoQuadVertices[offset + 7] = alpha;
	}

	public function drawFastQuadMesh(mesh:Mesh, transform:Matrix, alpha:Float):Bool
	{
		markRetainedCaptureUnsupported();
		if (shouldSkipDebugDraw("drawFastQuadMesh", mesh != null && mesh.material != null ? mesh.material.texture : null)) return true;
		if (mesh == null || !mesh.supportsFastQuadRendering()) return false;
		if (mesh.material == null) return false;
		if (mesh.blendMode != BlendMode.NORMAL) return false;

		var raw = mesh.vertexData.rawData;
		var stride = 8;
		var left = raw[0];
		var top = raw[1];
		var width = raw[stride] - left;
		var height = raw[stride * 2 + 1] - top;
		var u1 = raw[2];
		var v1 = raw[3];
		var u2 = raw[stride + 2];
		var v2 = raw[stride + 3];
		var u3 = raw[stride * 2 + 2];
		var v3 = raw[stride * 2 + 3];
		var u4 = raw[stride * 3 + 2];
		var v4 = raw[stride * 3 + 3];
		var effectiveAlpha = clampUnit(alpha);
		var vertexAlpha = raw[7] * effectiveAlpha;
		var red = raw[4] * vertexAlpha;
		var green = raw[5] * vertexAlpha;
		var blue = raw[6] * vertexAlpha;
		var texture = mesh.material.texture != null ? mesh.material.texture : Texture.sharedWhitePixel();
		if (texture == null) return false;

		renderQuadGeometryWithUVs(transform, width, height, texture, mesh.material.samplerState, red, green, blue, vertexAlpha, u1, v1, u2, v2, u3,
			v3, u4, v4, left, top, mesh.__getRenderBlendMode());
		if (profilingEnabled) frameMetrics.fastQuadDrawCalls++;
		return true;
	}

	public function drawDirectMesh(mesh:Mesh, transform:Matrix, alpha:Float):Bool
	{
		if (shouldSkipDebugDraw("drawDirectMesh", mesh != null && mesh.material != null ? mesh.material.texture : null)) return true;
		if (mesh == null || mesh.vertexData == null || mesh.indexData == null || mesh.numVertices <= 0 || mesh.numIndices <= 0) return false;
		var material = mesh.material;
		if (material == null || !material.supportsSingleFastPath()) return false;

		var transformedVertices = new Float32Array(mesh.numVertices * VertexData.ELEMENTS_PER_VERTEX);
		material.copyVertexDataToRaw(mesh.vertexData, transformedVertices, 0, transform, clampUnit(alpha));
		drawMeshBatch(
			transformedVertices,
			mesh.numVertices,
			mesh.indexData.rawData,
			mesh.numIndices,
			mesh.__getRenderBlendMode(),
			BatchTextureInfo.single(material.texture),
			mesh.getQuadCountEstimate(),
			mesh.usesCanonicalQuadIndices(),
			material.samplerState,
			material
		);
		return true;
	}

	public function drawStandaloneMeshBatch(meshBatch:MeshBatch, transform:Matrix, alpha:Float):Bool
	{
		if (shouldSkipDebugDraw("drawStandaloneMeshBatch", meshBatch != null && meshBatch.material != null ? meshBatch.material.texture : null)) return true;
		if (meshBatch == null || meshBatch.vertexData == null || meshBatch.indexData == null || meshBatch.numVertices <= 0 || meshBatch.numIndices <= 0)
		{
			return false;
		}
		var material = meshBatch.material;
		if (material == null || !material.supportsSingleFastPath()) return false;

		var transformedVertices = new Float32Array(meshBatch.numVertices * VertexData.ELEMENTS_PER_VERTEX);
		material.copyVertexDataToRaw(meshBatch.vertexData, transformedVertices, 0, transform, clampUnit(alpha));
		drawMeshBatch(
			transformedVertices,
			meshBatch.numVertices,
			meshBatch.indexData.rawData,
			meshBatch.numIndices,
			meshBatch.__getRenderBlendMode(),
			BatchTextureInfo.single(material.texture),
			meshBatch.getQuadCountEstimate(),
			meshBatch.usesCanonicalQuadIndices(),
			material.samplerState,
			material
		);
		return true;
	}

	public function drawTextureToTexture(targetTexture:Texture, sourceTexture:Texture, x:Float = 0.0, y:Float = 0.0, ?samplerState:SamplerState):Void
	{
		markRetainedCaptureUnsupported();
		if (targetTexture == null || targetTexture.data == null)
		{
			throw new RenderError("Graphaxe Vulkan drawTextureToTexture requires a live destination texture.");
		}
		if (sourceTexture == null || sourceTexture.data == null)
		{
			throw new RenderError("Graphaxe Vulkan drawTextureToTexture requires a live source texture.");
		}
		if (sourceTexture.data == targetTexture.data)
		{
			throw new RenderError("Graphaxe Vulkan drawTextureToTexture cannot sample and write the same texture.");
		}
		if (targetTexture.data.isCompressed())
		{
			throw new RenderError("Graphaxe Vulkan drawTextureToTexture requires an uncompressed destination texture.");
		}

		// Between two frames it is a frame of its own
		var alone = !frameActive;
		if (alone) beginStandaloneOffscreenCommands();
		try
		{
			if (targetTexture.data.renderTarget != null)
			{
				var viewport = new Viewport(0, 0, targetTexture.data.width, targetTexture.data.height, 1.0);
				pushRenderTarget(targetTexture.data.renderTarget, viewport, 0x000000, 0.0, false);
			}
			else
			{
				pushTextureRenderTarget(targetTexture);
			}

			var scale = targetTexture.scale > 0.0 ? targetTexture.scale : 1.0;
			var transform = new Matrix(scale, 0.0, 0.0, scale, (x - sourceTexture.frameX) * scale, (y - sourceTexture.frameY) * scale);
			var width = sourceTexture.trimmedWidth, height = sourceTexture.trimmedHeight;
			// A copy: colors that aren't multiplied by their alpha stay so
			copiesTexels = true;
			if (sourceTexture.rotated)
			{
				renderQuadGeometryWithUVs(transform, width, height, sourceTexture, samplerState, 1.0, 1.0, 1.0, 1.0, sourceTexture.u2, sourceTexture.v1,
					sourceTexture.u2, sourceTexture.v2, sourceTexture.u1, sourceTexture.v2, sourceTexture.u1, sourceTexture.v1, 0.0, 0.0, BlendMode.NONE);
			}
			else
			{
				renderQuadGeometry(transform, width, height, sourceTexture, samplerState, 1.0, 1.0, 1.0, 1.0, sourceTexture.u1, sourceTexture.v1,
					sourceTexture.u2, sourceTexture.v2, 0.0, 0.0, BlendMode.NONE);
			}
			copiesTexels = false;
			popRenderTarget();
			if (targetTexture.data.renderTarget == null) noteWrittenOnTheCard(targetTexture.data);
			if (alone) endStandaloneOffscreenFrame(true);
		}
		catch (error:Dynamic)
		{
			copiesTexels = false;
			if (alone) resetFrameStateAfterFailure("drawTextureToTexture", error);
			throw error;
		}
	}

	/** What memory has of it is old now: the card's is the only one, until all of it is set again. */
	private function noteWrittenOnTheCard(data:TextureData):Void
	{
		data.pixels = null;
		data.__revision++;
		var handle = textureHandles.get(data);
		handle.sourceRevision = data.__revision;
		if (data.arrayFamily != null) invalidateTextureArrayFamily(data.arrayFamily);
		data.__registerContext(this, handle);
	}

	public function copyCurrentRenderTargetToTexture(texture:Texture, sourceRect:Rectangle, ?out:Rectangle):Rectangle
	{
		markRetainedCaptureUnsupported();
		ensureRenderer();
		if (!frameActive || renderCommandBuffer == null)
		{
			throw new RenderError("Graphaxe Vulkan copyCurrentRenderTargetToTexture was called outside an active frame.");
		}
		if (texture == null || texture.data == null || !texture.data.isRenderTarget())
		{
			throw new ArgumentError("copyCurrentRenderTargetToTexture requires a RenderTexture-backed Texture.");
		}
		if (sourceRect == null)
		{
			throw new ArgumentError("sourceRect must not be null.");
		}
		if (currentRenderTargetResource != null && texture.data.renderTarget.__nativeHandle == currentRenderTargetResource)
		{
			throw new RenderError("Graphaxe Vulkan copyCurrentRenderTargetToTexture cannot copy a render target into itself.");
		}
		var requestedX = Std.int(Math.floor(sourceRect.x));
		var requestedY = Std.int(Math.floor(sourceRect.y));
		var requestedWidth = Std.int(Math.ceil(sourceRect.width));
		var requestedHeight = Std.int(Math.ceil(sourceRect.height));
		if (requestedWidth < 1) requestedWidth = 1;
		if (requestedHeight < 1) requestedHeight = 1;

		if (out == null) out = new Rectangle();
		// As the fragments are counted in a filter, from the lowest row
		out.setTo(currentViewport.x + requestedX, currentPassHeight - (currentViewport.y + requestedY + requestedHeight), requestedWidth, requestedHeight);

		var clipLeft = requestedX < 0 ? 0 : requestedX;
		var clipTop = requestedY < 0 ? 0 : requestedY;
		var clipRight = requestedX + requestedWidth;
		var clipBottom = requestedY + requestedHeight;
		if (clipRight > currentViewport.width) clipRight = Std.int(currentViewport.width);
		if (clipBottom > currentViewport.height) clipBottom = Std.int(currentViewport.height);
		var copyWidth = clipRight - clipLeft;
		var copyHeight = clipBottom - clipTop;
		var copiesAny = copyWidth > 0 && copyHeight > 0;
		var destinationX = clipLeft - requestedX;
		var destinationY = clipTop - requestedY;
		var targetResource = ensureRenderTarget(texture.data.renderTarget);
		if (targetResource == null)
		{
			throw new RenderError("Graphaxe Vulkan failed preparing copy destination render target.");
		}

		var sourceImage:VKImage;
		var sourceOldLayout:Int;
		var sourceRestoreLayout:Int;
		var sourceRestoreRenderPass:VKRenderPass;
		if (currentRenderTargetResource != null)
		{
			sourceImage = currentRenderTargetResource.image;
			sourceOldLayout = VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
			sourceRestoreLayout = VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
			sourceRestoreRenderPass = getOffscreenLoadRenderPass(currentRenderTargetResource.sampleCount);
		}
		else
		{
			if (currentImageIndex < 0 || swapchain == null || swapchain.images == null || currentImageIndex >= swapchain.images.length)
			{
				throw new RenderError("Graphaxe Vulkan copyCurrentRenderTargetToTexture requires an active swapchain image.");
			}
			sourceImage = swapchain.images[currentImageIndex];
			sourceOldLayout = VK.IMAGE_LAYOUT_PRESENT_SRC_KHR;
			sourceRestoreLayout = VK.IMAGE_LAYOUT_PRESENT_SRC_KHR;
			sourceRestoreRenderPass = swapchainLoadRenderPass;
		}

		var restoreScissorEnabled = currentScissorEnabled;
		var restoreScissorX = currentScissorX;
		var restoreScissorY = currentScissorY;
		var restoreScissorWidth = currentScissorWidth;
		var restoreScissorHeight = currentScissorHeight;
		var targetOldLayout = targetResource.hasContents ? VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL : VK.IMAGE_LAYOUT_UNDEFINED;
		endCurrentRenderPass();
		var success = renderCommandBuffer.pipelineBarrierImage(sourceImage, sourceOldLayout, VK.IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
			VK.PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT, VK.PIPELINE_STAGE_TRANSFER_BIT, VK.ACCESS_COLOR_ATTACHMENT_WRITE_BIT,
			VK.ACCESS_TRANSFER_READ_BIT, VK.IMAGE_ASPECT_COLOR_BIT)
			&& renderCommandBuffer.pipelineBarrierImage(targetResource.image, targetOldLayout, VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
				VK.PIPELINE_STAGE_TOP_OF_PIPE_BIT, VK.PIPELINE_STAGE_TRANSFER_BIT, 0, VK.ACCESS_TRANSFER_WRITE_BIT,
				VK.IMAGE_ASPECT_COLOR_BIT)
			// The texture may be larger than what there is to copy, and have been used before
			&& (copiesAny && copyWidth == targetResource.width && copyHeight == targetResource.height
				|| renderCommandBuffer.clearColorImage(targetResource.image, VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 0.0, 0.0, 0.0, 0.0))
			&& (!copiesAny || renderCommandBuffer.blitImageRegion(sourceImage, targetResource.image, copyWidth, copyHeight, VK.IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
				VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, VK.FILTER_NEAREST, copyWidth, copyHeight, Std.int(currentViewport.x) + clipLeft,
				Std.int(currentViewport.y) + clipTop, 0, destinationX, destinationY, 0))
			&& renderCommandBuffer.pipelineBarrierImage(sourceImage, VK.IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, sourceRestoreLayout,
				VK.PIPELINE_STAGE_TRANSFER_BIT, VK.PIPELINE_STAGE_FRAGMENT_SHADER_BIT, VK.ACCESS_TRANSFER_READ_BIT, VK.ACCESS_SHADER_READ_BIT,
				VK.IMAGE_ASPECT_COLOR_BIT)
			&& renderCommandBuffer.pipelineBarrierImage(targetResource.image, VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,
				VK.PIPELINE_STAGE_TRANSFER_BIT, VK.PIPELINE_STAGE_FRAGMENT_SHADER_BIT, VK.ACCESS_TRANSFER_WRITE_BIT, VK.ACCESS_SHADER_READ_BIT,
				VK.IMAGE_ASPECT_COLOR_BIT);
		if (!success)
		{
			throw new RenderError("Graphaxe Vulkan failed copying the current render target to a texture: " + VK.getLastError());
		}
		targetResource.hasContents = true;
		currentPassRenderPass = sourceRestoreRenderPass;
		beginCurrentRenderPass(0x000000, 0.0, false);
		setScissorState(restoreScissorEnabled, restoreScissorX, restoreScissorY, restoreScissorWidth, restoreScissorHeight, true);
		return out;
	}

	public function captureRenderTarget(target:RenderTarget):BitmapData
	{
		ensureRenderer();
		if (target == null)
		{
			throw new ArgumentError("captureRenderTarget requires a render target.");
		}
		flushCommands();
		if (frameActive)
		{
			throw new RenderError("Graphaxe Vulkan captureRenderTarget cannot read back while a frame is actively recording.");
		}

		var resource = ensureRenderTarget(target);
		if (resource == null)
		{
			throw new RenderError("Graphaxe Vulkan failed preparing render target readback.");
		}
		return BitmapData.fromBytes(target.width, target.height, readbackImageBytes(resource.image, target.width, target.height,
			VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL), true,
			target.texture != null && target.texture.data != null ? target.texture.data.premultipliedAlpha : true);
	}

	public function captureTextureData(data:TextureData):BitmapData
	{
		ensureRenderer();
		if (data == null || data.disposed)
		{
			throw new ArgumentError("captureTextureData requires live texture data.");
		}
		flushCommands();
		if (data.isRenderTarget())
		{
			return captureRenderTarget(data.renderTarget);
		}
		if (frameActive)
		{
			throw new RenderError("Graphaxe Vulkan captureTextureData cannot read back while a frame is actively recording.");
		}
		if (data.isCompressed())
		{
			throw new RenderError("Graphaxe Vulkan captureTextureData currently requires an uncompressed 2D texture.");
		}

		var handle = prepareTextureData(data);
		if (handle == null || handle.native == null)
		{
			throw new RenderError("Graphaxe Vulkan failed preparing texture readback.");
		}
		var resource:VulkanTextureResource = cast handle.native;
		return BitmapData.fromBytes(data.width, data.height, readbackImageBytes(resource.image, data.width, data.height,
			VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL), true, data.premultipliedAlpha);
	}

	public function prepareTexture(texture:Texture):TextureHandle
	{
		if (texture == null || texture.data == null) return null;
		return prepareTextureData(texture.data);
	}

	private function prepareTextureData(data:TextureData):TextureHandle
	{
		lastTexturePrepareFailure = "";
		if (data == null)
		{
			setTexturePrepareFailure("prepareTextureData received null data", data);
			return null;
		}
		if (data.disposed)
		{
			setTexturePrepareFailure("prepareTextureData received disposed data", data);
			return null;
		}
		var handle = textureHandles.get(data);
		if (handle != null)
		{
			if (!handle.isRenderTarget && textureHandleNeedsRefresh(handle, data))
			{
				return refreshTextureHandle(handle, data);
			}
			return handle;
		}

		if (data.renderTarget != null)
		{
			var targetResource = ensureRenderTarget(data.renderTarget);
			if (targetResource == null)
			{
				setTexturePrepareFailure("render target resource could not be created", data);
				return null;
			}

			handle = new TextureHandle(targetResource.textureResource, data.width, data.height, false, true);
			handle.sourceRevision = data.__revision;
			textureHandles.set(data, handle);
			data.__registerContext(this, handle);
			return handle;
		}

		if (vkDevice == null || data.pixels == null || data.isCompressed())
		{
			var reason = vkDevice == null ? "missing Vulkan device" : (data.pixels == null ? "texture has no CPU pixels" : "compressed textures are not uploadable through the uncompressed path");
			setTexturePrepareFailure(reason, data);
			return null;
		}

		var resource = createTextureResource(data);
		if (resource == null)
		{
			if (lastTexturePrepareFailure == null || lastTexturePrepareFailure.length == 0)
			{
				setTexturePrepareFailure("createTextureResource returned null", data);
			}
			return null;
		}

		handle = new TextureHandle(resource, data.width, data.height, data.usesMipMapping(), false);
		handle.sourceRevision = data.__revision;
		textureHandles.set(data, handle);
		data.__registerContext(this, handle);
		textureUploadCount++;
		return handle;
	}

	private inline function textureHandleNeedsRefresh(handle:TextureHandle, data:TextureData):Bool
	{
		return handle.sourceRevision != data.__revision
			|| handle.width != data.width
			|| handle.height != data.height
			|| handle.hasMipMaps != data.usesMipMapping();
	}

	private function refreshTextureHandle(handle:TextureHandle, data:TextureData):TextureHandle
	{
		if (handle == null || data == null || data.disposed || data.renderTarget != null)
		{
			return handle;
		}
		if (vkDevice == null || data.pixels == null || data.isCompressed())
		{
			var reason = vkDevice == null ? "missing Vulkan device" : (data.pixels == null ? "texture refresh has no CPU pixels" : "compressed textures are not refreshable through the uncompressed path");
			setTexturePrepareFailure(reason, data);
			return null;
		}

		var oldResource:VulkanTextureResource = cast handle.native;
		if (oldResource != null && handle.width == data.width && handle.height == data.height && handle.hasMipMaps == data.usesMipMapping())
		{
			var dirty = !data.usesMipMapping() ? data.__dirtyPixelsSince(handle.sourceRevision) : null;
			if (updateTextureResource(oldResource, data, dirty))
			{
				if (dirty != null) {
					handle.regionalUploadCount++;
					handle.regionalUploadBytes += dirty.width * dirty.height * 4;
				}
				handle.sourceRevision = data.__revision;
				textureUploadCount++;
				return handle;
			}
			return null; // Do not retry after a possibly partial command recording.
		}

		var nextResource = createTextureResource(data);
		if (nextResource == null)
		{
			if (lastTexturePrepareFailure == null || lastTexturePrepareFailure.length == 0)
			{
				setTexturePrepareFailure("createTextureResource returned null while refreshing texture", data);
			}
			return null;
		}

		var refreshed = new TextureHandle(nextResource, data.width, data.height, data.usesMipMapping(), false);
		refreshed.sourceRevision = data.__revision;
		textureHandles.set(data, refreshed);
		data.__registerContext(this, refreshed);
		if (oldResource != null)
		{
			deferTextureResourceDisposal(oldResource);
		}
		textureUploadCount++;
		return refreshed;
	}

	private function setTexturePrepareFailure(reason:String, data:TextureData):Void
	{
		lastTexturePrepareFailure = reason + "; " + describeTextureDataForLog(data) + "; vkError=" + VK.getLastError();
		bootLog("texture prepare failed: " + lastTexturePrepareFailure);
	}

	private function describeLastTexturePrepareFailure(texture:Texture):String
	{
		var reason = lastTexturePrepareFailure != null && lastTexturePrepareFailure.length > 0 ? lastTexturePrepareFailure : "no texture failure detail";
		return reason + "; texture=" + describeTextureForLog(texture);
	}

	private function describeTextureForLog(texture:Texture):String
	{
		if (texture == null) return "null-texture";
		return "texture(native=" + texture.nativeWidth + "x" + texture.nativeHeight + ", region=" + texture.region.x + "," + texture.region.y + ","
			+ texture.region.width + "x" + texture.region.height + ", rotated=" + texture.rotated + ")";
	}

	private function describeTextureDataForLog(data:TextureData):String
	{
		if (data == null) return "data=null";
		var pixelLength = data.pixels != null ? data.pixels.length : -1;
		var expectedLength = data.width * data.height * 4;
		return "data=" + data.width + "x" + data.height + ", pixels=" + pixelLength + ", expectedRGBA=" + expectedLength + ", compressed="
			+ data.isCompressed() + ", renderTarget=" + (data.renderTarget != null) + ", disposed=" + data.disposed + ", premultiplied="
			+ data.premultipliedAlpha + ", mip=" + data.usesMipMapping() + ", revision=" + data.__revision;
	}

	public function releaseTextureData(data:TextureData):Void
	{
		if (data == null) return;
		// Release before unregistering: removing the final member otherwise has no context
		// left to invalidate its family. Keep in-flight array images alive until completion.
		if (data.arrayFamily != null)
		{
			var arrayResource = textureArrayResources.get(data.arrayFamily);
			// Its layer is empty then, and the others stay as they are
			if (arrayResource != null && !arrayResource.uploadState.forget(data))
			{
				textureArrayResources.remove(data.arrayFamily);
				deferTextureArrayResourceDisposal(arrayResource);
			}
		}
		var handle = textureHandles.get(data);
		if (handle != null)
		{
			if (data != null && data.renderTarget != null)
			{
				var targetResource:VulkanRenderTargetResource = cast data.renderTarget.__nativeHandle;
				if (targetResource != null) deferRenderTargetResourceDisposal(targetResource);
				data.renderTarget.__nativeHandle = null;
			}
			else
			{
				var resource:VulkanTextureResource = cast handle.native;
				if (resource != null) deferTextureResourceDisposal(resource);
			}
			textureHandles.remove(data);
		}
		if (data != null)
		{
			data.__unregisterContext(this, handle);
		}
	}
	public function invalidateTextureArrayFamily(family:TextureArrayFamily):Void
	{
		if (family == null || textureArrayResources == null) return;
		var resource = textureArrayResources.get(family);
		if (resource == null) return;
		// Keep stable images/descriptors. The source journal is read lazily at the next use.
		if (resource.uploadState.canPatch(family)) { resource.uploadDirty = true; return; }
		textureArrayResources.remove(family);
		deferTextureArrayResourceDisposal(resource);
	}
	public function releaseVideo(video:Video):Void
	{
		#if (cpp || hl)
		releaseNativeVideoCpuTexture(video);
		releaseNativeVideoYuvPlanes(video);
		#end
	}
	public function beginRetainedFrameCapture(sceneRevision:Int):Void
	{
		captureRetainedFrame = true;
		captureRetainedSupported = true;
		captureSceneRevision = sceneRevision;
		retainedSceneRevision = -1;
		this.clearRetainedBatches();
	}

	public function replayRetainedFrame(sceneRevision:Int):Void
	{
		if (!hasRetainedFrame(sceneRevision)) return;
		if (!frameActive || renderCommandBuffer == null)
		{
			throw new RenderError("Graphaxe Vulkan replayRetainedFrame was called outside an active frame.");
		}

		for (batch in retainedBatches)
		{
			if (!retainedBatchIsCurrent(batch))
			{
				this.clearRetainedBatches();
				return;
			}
			var activeTexture = batch.texture != null ? batch.texture : Texture.sharedWhitePixel();
			if (!bindPipelineCached(batch.pipeline)
				|| !bindDescriptorSetCached(quadPipelineLayout, batch.descriptorSet)
				|| !pushQuadConstantsCached(activeTexture)
				|| !bindVertexBufferCached(batch.vertexBuffer)
				|| !bindIndexBufferCached(batch.indexBuffer)
				|| !renderCommandBuffer.drawIndexed(batch.indexCount))
			{
				throw new RenderError("Graphaxe Vulkan failed replaying retained frame commands: " + VK.getLastError());
			}

			drawCallCount++;
			renderedQuadCount += batch.quadCount;
			if (profilingEnabled)
			{
				frameMetrics.retainedReplayDrawCalls++;
				frameMetrics.textureBindCount++;
			}
		}
	}

	public function hasRetainedFrame(sceneRevision:Int):Bool
	{
		if (retainedSceneRevision != sceneRevision || retainedBatches.length == 0) return false;
		for (batch in retainedBatches)
		{
			if (!retainedBatchIsCurrent(batch))
			{
				return false;
			}
		}
		return true;
	}

	private inline function retainedBatchIsCurrent(batch:VulkanRetainedBatch):Bool
	{
		if (batch == null || batch.vertexBuffer == null || batch.indexBuffer == null || batch.indexCount <= 0 || batch.pipeline == null
			|| batch.descriptorSet == null || batch.textureHandle == null || batch.resource == null)
		{
			return false;
		}
		var texture = batch.texture != null ? batch.texture : Texture.sharedWhitePixel();
		if (!canSampleTexture(texture) || texture.data == null)
		{
			return false;
		}
		var currentHandle = textureHandles != null ? textureHandles.get(texture.data) : null;
		if (currentHandle != batch.textureHandle || currentHandle.native != batch.resource)
		{
			return false;
		}
		return currentHandle.isRenderTarget || !textureHandleNeedsRefresh(currentHandle, texture.data);
	}
	public function flushCommands():Void
	{
		try
		{
			if (standaloneOffscreenFrameActive)
			{
				endStandaloneOffscreenFrame(true);
			}
			else
			{
				waitForPendingOffscreenSubmit("flushCommands");
			}
		}
		catch (error:Dynamic)
		{
			resetFrameStateAfterFailure("flushCommands", error);
			throw error;
		}
	}

	private inline function markRetainedCaptureUnsupported():Void
	{
		if (captureRetainedFrame) captureRetainedSupported = false;
	}

	private function finalizeRetainedFrameCapture():Void
	{
		if (!captureRetainedFrame) return;
		if (captureRetainedSupported && retainedBatches.length > 0)
		{
			retainedSceneRevision = captureSceneRevision;
		}
		else
		{
			this.clearRetainedBatches();
			retainedSceneRevision = -1;
		}
		captureRetainedFrame = false;
		captureRetainedSupported = true;
		captureSceneRevision = -1;
	}

	public function copyRenderPhaseMetrics(target:RenderPhaseMetrics):Void
	{
		if (target == null) return;
		target.copyFrom(frameMetrics);
	}

	public function getGPUBackend():GPUBackend
	{
		return GPUBackend.VULKAN;
	}

	public function getDetectedGraphicsProfile():GraphicsProfile
	{
		return detectedGraphicsProfile;
	}

	public function getResolvedGraphicsProfile():GraphicsProfile
	{
		return resolvedGraphicsProfile;
	}

	public function setGraphicsProfilePolicy(profile:GraphicsProfile, allowFallback:Bool):Void
	{
		requestedGraphicsProfile = profile != null ? profile : GraphicsProfile.AUTO;
		detectedGraphicsProfile = GraphicsProfile.STANDARD;
		resolvedGraphicsProfile = requestedGraphicsProfile == GraphicsProfile.AUTO ? detectedGraphicsProfile : requestedGraphicsProfile;
		if (!allowFallback && requestedGraphicsProfile != GraphicsProfile.AUTO && requestedGraphicsProfile != detectedGraphicsProfile)
		{
			resolvedGraphicsProfile = requestedGraphicsProfile;
		}
		graphicsProfileSummary = buildSummary();
	}

	public function getGraphicsProfileSummary():String
	{
		return graphicsProfileSummary;
	}

	public function getDrawCallCount():Int
	{
		return drawCallCount;
	}

	public function getRenderedQuadCount():Int
	{
		return renderedQuadCount;
	}

	public function getTextureUploadCount():Int
	{
		return textureUploadCount;
	}

	public function getVideoMemoryBytes():Float
	{
		// The texture totals are always kept; reporting them is off unless asked for (advanced_stats, or vram_stats on its own)
		#if (advanced_stats || vram_stats)
		return estimateVulkanVideoMemoryBytes();
		#else
		return -1.0;
		#end
	}

	private function estimateVulkanVideoMemoryBytes():Float
	{
		var total = 0.0;
		var seenRenderTargets = new ObjectMap<VulkanRenderTargetResource, Bool>();

		if (textureHandles != null)
		{
			for (data => handle in textureHandles)
			{
				if (data == null || handle == null) continue;
				if (data.renderTarget != null)
				{
					var targetResource:VulkanRenderTargetResource = cast data.renderTarget.__nativeHandle;
					if (targetResource != null && !seenRenderTargets.exists(targetResource))
					{
						total += estimateVulkanRenderTargetBytes(targetResource);
						seenRenderTargets.set(targetResource, true);
					}
				}
				else if (data.isCompressed() && data.compressed != null)
				{
					total += data.compressed.totalBytes;
				}
				else
				{
					total += estimateTextureBytes(handle.width, handle.height, handle.hasMipMaps);
				}
			}
		}

		if (textureArrayResources != null)
		{
			for (resource in textureArrayResources)
			{
				if (resource != null) total += estimateTextureArrayFamilyBytes(resource.family);
			}
		}

		return total;
	}

	private inline function estimateVulkanRenderTargetBytes(resource:VulkanRenderTargetResource):Float
	{
		if (resource == null) return 0.0;
		var sampleCount = resource.sampleCount > 1 ? resource.sampleCount : 1;
		var total = estimateTextureBytes(resource.width, resource.height, false);
		if (sampleCount > 1)
		{
			total += resource.width * resource.height * 4.0 * sampleCount;
		}
		if (resource.depthStencilResource != null)
		{
			total += estimateDepthStencilBytes(resource.width, resource.height, sampleCount);
		}
		return total;
	}

	private inline function estimateTextureBytes(width:Int, height:Int, usesMipMaps:Bool):Float
	{
		var bytes = width * height * 4.0;
		return usesMipMaps ? Math.ceil(bytes * 4.0 / 3.0) : bytes;
	}

	private inline function estimateTextureArrayFamilyBytes(family:TextureArrayFamily):Float
	{
		if (family == null) return 0.0;
		if (family.isCompressedFamily())
		{
			return family.compressedBytesPerLayer * family.layerCount;
		}
		return estimateTextureBytes(family.width, family.height, family.mipMapping) * family.layerCount;
	}

	private inline function estimateDepthStencilBytes(width:Int, height:Int, sampleCount:Int = 1):Float
	{
		var samples = sampleCount > 1 ? sampleCount : 1;
		return width * height * 4.0 * samples;
	}

	public function getMaxBatchTextureSlots():Int
	{
		return VULKAN_BATCH_TEXTURE_SLOTS;
	}

	public function getMaxRenderTargetSamples():Int
	{
		ensureRenderer();
		return maxRenderTargetSamples;
	}

	public function getProfileTextureSlotCap():Int
	{
		return VULKAN_BATCH_TEXTURE_SLOTS;
	}

	public function getReportedTextureSlots():Int
	{
		return VULKAN_BATCH_TEXTURE_SLOTS;
	}

	public function getMaxTextureSize():Int
	{
		return nativeWindow != null ? Std.int(Math.max(nativeWindow.width, nativeWindow.height)) : 0;
	}

	public function supportsTextureArrays():Bool
	{
		return true;
	}

	public function getTextureArraySupportReason():String
	{
		return textureArraySupportReason;
	}

	public function supportsParticleInstancing():Bool
	{
		return true;
	}

	public function supportsOpaqueNormalAdditiveBatching():Bool
	{
		return frameActive
			&& frameShouldClear
			&& currentClearAlpha >= 1.0
			&& !standaloneOffscreenFrameActive
			&& currentRenderTargetResource == null
			&& renderTargetStateStack.length == 0
			&& currentStencilMode == STENCIL_MODE_DISABLED
			&& currentColorWriteMask == VK.COLOR_COMPONENT_RGBA_BITS
			&& !currentMaskDrawMode;
	}

	public function supportsPackedTextureFamily(family:PackedTextureVariantFamily):Bool
	{
		return family == null || family == PackedTextureVariantFamily.RAW;
	}

	private function ensureRenderer():Void
	{
		if (swapchain != null) return;
		bootLog("ensureRenderer: begin");
		if (nativeWindow == null || nativeWindow.context == null || nativeWindow.context.vulkan == null)
		{
			bootLog("ensureRenderer: missing Lime Vulkan context");
			throw new RenderError("Graphaxe Vulkan renderer could not start because the Lime window does not expose a Vulkan context.");
		}

		vkContext = nativeWindow.context.vulkan;
		bootLog("ensureRenderer: create instance");
		instance = VK.createInstance(vkContext, "Graphaxe");
		bootLog("ensureRenderer: create instance result valid=" + (instance != null && instance.isValid()) + " error=" + VK.getLastError());
		if (instance == null || !instance.isValid())
		{
			throw new RenderError("Graphaxe Vulkan instance creation failed: " + VK.getLastError());
		}

		bootLog("ensureRenderer: create surface");
		surface = instance.createSurface();
		bootLog("ensureRenderer: create surface result valid=" + (surface != null && surface.isValid()) + " error=" + VK.getLastError());
		if (surface == null || !surface.isValid())
		{
			throw new RenderError("Graphaxe Vulkan surface creation failed.");
		}

		createLogicalDevice();

		bootLog("ensureRenderer: create command pool");
		renderCommandPool = vkDevice.createCommandPool(queueFamily);
		bootLog("ensureRenderer: allocate command buffers");
		mainCommandBuffer = renderCommandPool != null ? renderCommandPool.allocateCommandBuffer() : null;
		offscreenCommandBuffer = renderCommandPool != null ? renderCommandPool.allocateCommandBuffer() : null;
		renderCommandBuffer = mainCommandBuffer;
		bootLog("ensureRenderer: create frame semaphores/fence");
		imageAcquiredSemaphore = vkDevice.createSemaphore();
		renderCompleteSemaphore = vkDevice.createSemaphore();
		inFlightFence = vkDevice.createFence(true);
		offscreenFence = vkDevice.createFence(true);
		if (renderCommandPool == null || mainCommandBuffer == null || offscreenCommandBuffer == null || imageAcquiredSemaphore == null || renderCompleteSemaphore == null
			|| inFlightFence == null || offscreenFence == null)
		{
			throw new RenderError("Graphaxe Vulkan failed to allocate frame synchronization resources: " + VK.getLastError());
		}

		bootLog("ensureRenderer: recreate swapchain resources");
		recreateSwapchainResources();
		bootLog("ensureRenderer: ready");
		graphicsProfileSummary = buildSummary();
	}

	private function createLogicalDevice():Void
	{
		bootLog("createLogicalDevice: enumerate physical devices");
		var devices = instance.enumeratePhysicalDevices(surface);
		bootLog("createLogicalDevice: found " + (devices != null ? devices.length : 0) + " device(s)");
		if (devices == null || devices.length == 0)
		{
			throw new RenderError("Graphaxe Vulkan did not find a suitable physical device.");
		}

		var orderedDevices:Array<VKPhysicalDevice> = [];
		bootLog("createLogicalDevice: pick preferred physical device");
		var preferred = instance.pickPhysicalDevice(surface);
		bootLog("createLogicalDevice: preferred=" + (preferred != null ? preferred.name : "none"));
		if (preferred != null) orderedDevices.push(preferred);
		for (device in devices)
		{
			if (device != null && orderedDevices.indexOf(device) == -1)
			{
				orderedDevices.push(device);
			}
		}

		var failures:Array<String> = [];
		for (device in orderedDevices)
		{
			if (device == null) continue;
			bootLog("createLogicalDevice: inspect " + formatDeviceSummary(device));
			var candidateQueue = device.getQueueFamily(true, true);
			if (candidateQueue == null)
			{
				failures.push(formatDeviceSummary(device) + " has no graphics+present queue.");
				bootLog("createLogicalDevice: no graphics+present queue for " + device.name);
				continue;
			}

			bootLog("createLogicalDevice: create logical device for " + formatDeviceSummary(device, candidateQueue));
			var candidateDevice = device.createDevice(candidateQueue);
			bootLog("createLogicalDevice: logical device result " + formatDeviceSummary(device, candidateQueue, candidateDevice, VK.getLastError()));
			if (candidateDevice != null
				&& candidateDevice.isValid()
				&& candidateDevice.graphicsQueue != null
				&& candidateDevice.graphicsQueue.isValid())
			{
				physicalDevice = device;
				queueFamily = candidateQueue;
				vkDevice = candidateDevice;
				maxRenderTargetSamples = resolveMaxUsableRenderTargetSamples(device);
				bootLog("createLogicalDevice: selected " + formatDeviceSummary(device, candidateQueue, candidateDevice, VK.getLastError()));
				return;
			}

			failures.push(formatDeviceSummary(device, candidateQueue, candidateDevice, VK.getLastError()));
		}

		bootLog("createLogicalDevice: failed " + failures.join(" "));
		throw new RenderError("Graphaxe Vulkan logical device creation failed. " + failures.join(" "));
	}

	private static function bootLog(message:String):Void
	{
		#if (sys && (debug || graphaxe_vulkan_bootstrap_log))
		try
		{
			var output = sys.io.File.append("graphaxe-vulkan-bootstrap.log", false);
			output.writeString("[" + Date.now().toString() + "] " + message + "\n");
			output.close();
		}
		catch (_:Dynamic) {}
		#end
		#if debug
		trace("[vulkan] " + message);
		#end
	}

	private static function readDebugDrawLimit():Int
	{
		#if (sys && (debug || graphaxe_vulkan_bootstrap_log))
		var raw = Sys.getEnv("GRAPHAXE_VK_DRAW_LIMIT");
		if (raw != null && raw.length > 0)
		{
			var parsed = Std.parseInt(raw);
			if (parsed != null) return parsed;
		}
		#end
		return -1;
	}

	private function shouldSkipDebugDraw(label:String, ?texture:Texture):Bool
	{
		#if (sys && (debug || graphaxe_vulkan_bootstrap_log))
		debugFrameDrawCount++;
		var textureLabel = texture != null && texture.data != null
			? (" texture=" + texture.data.width + "x" + texture.data.height + (texture.data.renderTarget != null ? " renderTarget" : ""))
			: "";
		bootLog("draw#" + debugFrameDrawCount + " " + label + textureLabel);
		if (debugDrawLimit >= 0 && debugFrameDrawCount > debugDrawLimit)
		{
			return true;
		}
		#end
		return false;
	}

	private function formatDeviceSummary(device:VKPhysicalDevice, ?queue:VKQueueFamilyInfo, ?deviceHandle:VKDevice, ?lastError:String):String
	{
		var summary = "[device=" + (device != null ? device.name : "unknown");
		if (device != null)
		{
			summary += ", type=" + device.deviceTypeName;
			summary += ", api=" + device.apiVersionString;
			summary += ", vendor=0x" + StringTools.hex(device.vendorID, 4);
			summary += ", id=0x" + StringTools.hex(device.deviceID, 4);
		}
		if (queue != null)
		{
			summary += ", queue=" + queue.index;
			summary += ", graphics=" + queue.supportsGraphics;
			summary += ", present=" + queue.supportsPresent;
			summary += ", compute=" + queue.supportsCompute;
			summary += ", transfer=" + queue.supportsTransfer;
		}
		if (deviceHandle != null)
		{
			summary += ", deviceValid=" + deviceHandle.isValid();
			summary += ", queueValid=" + (deviceHandle.graphicsQueue != null && deviceHandle.graphicsQueue.isValid());
		}
		if (lastError != null && lastError.length > 0)
		{
			summary += ", limeError=" + lastError;
		}
		summary += "]";
		return summary;
	}

	private function resolveMaxUsableRenderTargetSamples(device:VKPhysicalDevice):Int
	{
		if (device == null) return 1;
		var maxSamples = device.getMaxUsableSampleCount(true, true);
		if (maxSamples >= VK.SAMPLE_COUNT_16_BIT) return 16;
		if (maxSamples >= VK.SAMPLE_COUNT_8_BIT) return 8;
		if (maxSamples >= VK.SAMPLE_COUNT_4_BIT) return 4;
		if (maxSamples >= VK.SAMPLE_COUNT_2_BIT) return 2;
		return 1;
	}

	private function resolveSupportedRenderTargetSamples(requested:Int):Int
	{
		if (requested <= 1 || physicalDevice == null) return 1;
		var capped = requested > maxRenderTargetSamples ? maxRenderTargetSamples : requested;
		for (sampleCount in [16, 8, 4, 2])
		{
			if (sampleCount <= capped && physicalDevice.supportsSampleCount(sampleCount, true, true))
			{
				return sampleCount;
			}
		}
		return 1;
	}

	private inline function disposeRenderer():Void
	{
		waitForDeviceIdle();
		submittedFramePending = false;
		frameFenceResetWithoutSubmit = false;
		disposeDeferredFrameUploads();
		this.clearRetainedBatches();
		for (data => handle in textureHandles)
		{
			if (handle != null)
			{
				if (data != null && data.renderTarget != null)
				{
					var targetResource:VulkanRenderTargetResource = cast data.renderTarget.__nativeHandle;
					if (targetResource != null) targetResource.dispose();
					data.renderTarget.__nativeHandle = null;
				}
				else
				{
					var resource:VulkanTextureResource = cast handle.native;
					if (resource != null) resource.dispose();
				}
			}
		}
		textureHandles = new ObjectMap();
		if (textureArrayResources != null)
		{
			for (resource in textureArrayResources)
			{
				if (resource != null) resource.dispose();
			}
		}
		textureArrayResources = new ObjectMap();
		disposeSwapchainResources();
		disposeOffscreenRenderPasses();
		if (offscreenFence != null) offscreenFence.dispose();
		offscreenFence = null;
		if (inFlightFence != null) inFlightFence.dispose();
		inFlightFence = null;
		if (renderCompleteSemaphore != null) renderCompleteSemaphore.dispose();
		renderCompleteSemaphore = null;
		if (imageAcquiredSemaphore != null) imageAcquiredSemaphore.dispose();
		imageAcquiredSemaphore = null;
		if (mainCommandBuffer != null) mainCommandBuffer.dispose();
		mainCommandBuffer = null;
		if (offscreenCommandBuffer != null) offscreenCommandBuffer.dispose();
		offscreenCommandBuffer = null;
		renderCommandBuffer = null;
		if (renderCommandPool != null) renderCommandPool.dispose();
		renderCommandPool = null;
		if (vkDevice != null) vkDevice.dispose();
		vkDevice = null;
		if (surface != null) surface.dispose();
		surface = null;
		if (instance != null) instance.dispose();
		instance = null;
		physicalDevice = null;
		queueFamily = null;
		maxRenderTargetSamples = 1;
		vkContext = null;
	}

	private function clearRetainedBatches():Void
	{
		if (retainedBatches == null)
		{
			retainedBatches = [];
			retainedSceneRevision = -1;
			return;
		}
		for (batch in retainedBatches)
		{
			if (batch == null) continue;
			if (batch.vertexBuffer != null) batch.vertexBuffer.dispose(true);
			if (batch.indexBuffer != null) batch.indexBuffer.dispose(true);
		}
		retainedBatches.resize(0);
		retainedSceneRevision = -1;
	}

	private function disposeDeferredFrameUploads():Void
	{
		if (deferredFrameUploadBuffers != null && deferredFrameUploadBuffers.length > 0)
		{
			for (buffer in deferredFrameUploadBuffers)
			{
				if (buffer != null) buffer.dispose(true);
			}
			deferredFrameUploadBuffers = [];
		}
		if (deferredFrameTextureResources != null && deferredFrameTextureResources.length > 0)
		{
			for (resource in deferredFrameTextureResources)
			{
				if (resource != null) resource.dispose();
			}
			deferredFrameTextureResources = [];
		}
		if (deferredFrameTextureArrayResources != null && deferredFrameTextureArrayResources.length > 0)
		{
			for (resource in deferredFrameTextureArrayResources)
			{
				if (resource != null) resource.dispose();
			}
			deferredFrameTextureArrayResources = [];
		}
		if (deferredFrameRenderTargetResources != null && deferredFrameRenderTargetResources.length > 0)
		{
			for (resource in deferredFrameRenderTargetResources)
			{
				if (resource != null) resource.dispose();
			}
			deferredFrameRenderTargetResources = [];
		}
	}

	private inline function shouldDeferGpuResourceDisposal():Bool
	{
		return frameActive || standaloneOffscreenFrameActive || submittedFramePending || frameFenceResetWithoutSubmit || offscreenSubmittedPending;
	}

	private inline function markFrameFenceWaitComplete():Void
	{
		submittedFramePending = false;
		frameFenceResetWithoutSubmit = false;
	}

	private function resetFrameFenceForSubmit(label:String):Void
	{
		if (inFlightFence == null)
		{
			throw new RenderError("Graphaxe Vulkan cannot submit " + label + " without a frame fence.");
		}
		if (!inFlightFence.reset())
		{
			throw new RenderError("Graphaxe Vulkan failed resetting the " + label + " fence: " + VK.getLastError());
		}
		frameFenceResetWithoutSubmit = true;
		submittedFramePending = false;
	}

	private inline function markFrameSubmitted():Void
	{
		submittedFramePending = true;
		frameFenceResetWithoutSubmit = false;
	}

	private function recoverUnsubmittedFrameFence(reason:String):Void
	{
		if (!frameFenceResetWithoutSubmit) return;
		bootLog("recover unsubmitted frame fence after " + reason + ": " + describeFrameLifetimeState());
		if (inFlightFence != null)
		{
			try
			{
				inFlightFence.dispose();
			}
			catch (_:Dynamic) {}
			inFlightFence = null;
		}
		if (vkDevice != null)
		{
			inFlightFence = vkDevice.createFence(true);
			if (inFlightFence == null)
			{
				bootLog("recover unsubmitted frame fence failed: " + VK.getLastError());
			}
		}
		frameFenceResetWithoutSubmit = false;
		submittedFramePending = false;
	}

	private function resetFrameStateAfterFailure(label:String, error:Dynamic):Void
	{
		externalDrawStateStack.resize(0);
		bootLog("reset frame state after " + label + ": " + Std.string(error) + " " + describeFrameLifetimeState());
		recoverUnsubmittedFrameFence(label);
		frameActive = false;
		drawnOntoImage = null;
		standaloneOffscreenFrameActive = false;
		offscreenSubmittedForNextMain = false;
		offscreenSubmittedPending = false;
		renderCommandBuffer = mainCommandBuffer;
		currentImageIndex = -1;
		currentFramebuffer = null;
		currentPassRenderPass = null;
		currentPassWidth = 0;
		currentPassHeight = 0;
		currentRenderTargetResource = null;
		currentDepthStencilResource = null;
		resetScissorState();
		clipStateStack = [];
		renderTargetStateStack = [];
		resetMaskState();
	}

	private function describeFrameLifetimeState():String
	{
		return "[frameActive=" + frameActive
			+ ", standalone=" + standaloneOffscreenFrameActive
			+ ", offscreenPending=" + offscreenSubmittedPending
			+ ", offscreenForNextMain=" + offscreenSubmittedForNextMain
			+ ", submittedPending=" + submittedFramePending
			+ ", resetWithoutSubmit=" + frameFenceResetWithoutSubmit
			+ ", deferredBuffers=" + (deferredFrameUploadBuffers != null ? deferredFrameUploadBuffers.length : 0)
			+ ", deferredTextures=" + (deferredFrameTextureResources != null ? deferredFrameTextureResources.length : 0)
			+ ", deferredTextureArrays=" + (deferredFrameTextureArrayResources != null ? deferredFrameTextureArrayResources.length : 0)
			+ ", deferredRenderTargets=" + (deferredFrameRenderTargetResources != null ? deferredFrameRenderTargetResources.length : 0)
			+ "]";
	}

	private function deferFrameBufferDisposal(buffer:VKBuffer):Void
	{
		if (buffer == null)
		{
			return;
		}
		if (shouldDeferGpuResourceDisposal())
		{
			deferredFrameUploadBuffers.push(buffer);
		}
		else
		{
			buffer.dispose(true);
		}
	}

	private function deferTextureResourceDisposal(resource:VulkanTextureResource):Void
	{
		if (resource == null)
		{
			return;
		}
		if (shouldDeferGpuResourceDisposal())
		{
			deferredFrameTextureResources.push(resource);
		}
		else
		{
			resource.dispose();
		}
	}

	private function deferTextureArrayResourceDisposal(resource:VulkanTextureArrayResource):Void
	{
		if (resource == null)
		{
			return;
		}
		if (shouldDeferGpuResourceDisposal())
		{
			deferredFrameTextureArrayResources.push(resource);
		}
		else
		{
			resource.dispose();
		}
	}

	private function deferRenderTargetResourceDisposal(resource:VulkanRenderTargetResource):Void
	{
		if (resource == null)
		{
			return;
		}
		if (shouldDeferGpuResourceDisposal())
		{
			deferredFrameRenderTargetResources.push(resource);
		}
		else
		{
			resource.dispose();
		}
	}

	private function resetFrameTextureDescriptorPool():Void
	{
		if (descriptorPool == null)
		{
			return;
		}

		var resetOk = descriptorPool.reset();
		if (!resetOk)
		{
			bootLog("texture descriptor pool reset failed; recreating pool: " + VK.getLastError());
			descriptorPool.dispose();
			descriptorPool = null;
		}
		clearTextureDescriptorCaches();
	}

	private function acquireTextureDescriptorSet(resource:VulkanTextureResource, samplerState:SamplerState):VKDescriptorSet
	{
		if (resource == null)
		{
			return null;
		}
		if (descriptorPool == null || descriptorSetLayout == null)
		{
			ensureQuadPipelineResources();
			if (descriptorPool == null || descriptorSetLayout == null)
			{
				return null;
			}
		}
		var descriptorSet = resource.getDescriptorSet(samplerState, descriptorPool, descriptorSetLayout);
		if (descriptorSet != null)
		{
			return descriptorSet;
		}

		resetFrameTextureDescriptorPool();
		if (descriptorPool == null)
		{
			ensureQuadPipelineResources();
		}
		if (descriptorPool == null || descriptorSetLayout == null)
		{
			return null;
		}
		return resource.getDescriptorSet(samplerState, descriptorPool, descriptorSetLayout);
	}

	private function clearTextureDescriptorCaches():Void
	{
		this.clearRetainedBatches();
		if (textureHandles == null)
		{
			return;
		}

		for (handle in textureHandles)
		{
			if (handle == null || handle.native == null)
			{
				continue;
			}
			var resource:VulkanTextureResource = cast handle.native;
			if (resource != null) resource.clearDescriptorSets();
		}
	}

	private function createTransientVertexBuffer(bytes:Bytes, operation:String):VKBuffer
	{
		var buffer = vkDevice.createVertexBuffer(Int64.ofInt(bytes.length), VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT);
		if (buffer == null || !buffer.upload(bytes))
		{
			if (buffer != null) buffer.dispose(true);
			throw new RenderError("Graphaxe Vulkan failed uploading " + operation + " vertices: " + VK.getLastError());
		}
		deferFrameBufferDisposal(buffer);
		return buffer;
	}

	private function createTransientIndexBuffer(bytes:Bytes, operation:String):VKBuffer
	{
		var buffer = vkDevice.createIndexBuffer(Int64.ofInt(bytes.length), VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT);
		if (buffer == null || !buffer.upload(bytes))
		{
			if (buffer != null) buffer.dispose(true);
			throw new RenderError("Graphaxe Vulkan failed uploading " + operation + " indices: " + VK.getLastError());
		}
		deferFrameBufferDisposal(buffer);
		return buffer;
	}

	private function disposeSwapchainResources():Void
	{
		disposeQuadPipeline();
		if (swapchainFramebuffers != null)
		{
			for (framebuffer in swapchainFramebuffers)
			{
				if (framebuffer != null) framebuffer.dispose();
			}
		}
		swapchainFramebuffers = [];

		if (imageViews != null)
		{
			for (imageView in imageViews)
			{
				if (imageView != null) imageView.dispose();
			}
		}
		imageViews = [];

		if (mainDepthStencilResource != null) mainDepthStencilResource.dispose();
		mainDepthStencilResource = null;

		if (swapchainRenderPass != null) swapchainRenderPass.dispose();
		swapchainRenderPass = null;
		if (swapchainLoadRenderPass != null) swapchainLoadRenderPass.dispose();
		swapchainLoadRenderPass = null;

		if (swapchain != null) swapchain.dispose();
		swapchain = null;
	}

	private function disposeOffscreenRenderPasses():Void
	{
		if (offscreenClearRenderPasses != null)
		{
			for (renderPass in offscreenClearRenderPasses)
			{
				if (renderPass != null) renderPass.dispose();
			}
		}
		if (offscreenLoadRenderPasses != null)
		{
			for (renderPass in offscreenLoadRenderPasses)
			{
				if (renderPass != null) renderPass.dispose();
			}
		}
		offscreenClearRenderPasses = new IntMap();
		offscreenLoadRenderPasses = new IntMap();
		offscreenClearRenderPass = null;
		offscreenLoadRenderPass = null;
	}

	private function getOffscreenClearRenderPass(sampleCount:Int):VKRenderPass
	{
		return getOffscreenRenderPass(sampleCount, true);
	}

	private function getOffscreenLoadRenderPass(sampleCount:Int):VKRenderPass
	{
		return getOffscreenRenderPass(sampleCount, false);
	}

	private function getOffscreenRenderPass(sampleCount:Int, clear:Bool):VKRenderPass
	{
		var resolvedSamples = resolveSupportedRenderTargetSamples(sampleCount);
		var passes = clear ? offscreenClearRenderPasses : offscreenLoadRenderPasses;
		var renderPass = passes.get(resolvedSamples);
		if (renderPass != null)
		{
			return renderPass;
		}

		var multisampled = resolvedSamples > 1;
		var colorLoadOp = clear ? VK.ATTACHMENT_LOAD_OP_CLEAR : VK.ATTACHMENT_LOAD_OP_LOAD;
		var colorInitialLayout = clear
			? VK.IMAGE_LAYOUT_UNDEFINED
			: (multisampled ? VK.IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL : VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
		var colorFinalLayout = multisampled ? VK.IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL : VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
		var depthInitialLayout = clear ? VK.IMAGE_LAYOUT_UNDEFINED : VK.IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL;
		var resolveFormat = multisampled ? VK.FORMAT_R8G8B8A8_UNORM : VK.FORMAT_UNDEFINED;
		var resolveInitialLayout = clear ? VK.IMAGE_LAYOUT_UNDEFINED : VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
		var resolveFinalLayout = VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;

		renderPass = vkDevice.createRenderPass(VK.FORMAT_R8G8B8A8_UNORM, depthStencilFormat(), resolvedSamples, colorLoadOp,
			VK.ATTACHMENT_STORE_OP_STORE, colorInitialLayout, colorFinalLayout, depthInitialLayout,
			VK.IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL, clear ? VK.ATTACHMENT_LOAD_OP_CLEAR : VK.ATTACHMENT_LOAD_OP_LOAD,
			VK.ATTACHMENT_STORE_OP_STORE, resolveFormat, VK.ATTACHMENT_LOAD_OP_DONT_CARE, VK.ATTACHMENT_STORE_OP_STORE,
			resolveInitialLayout, resolveFinalLayout);
		if (renderPass == null || !renderPass.isValid())
		{
			throw new RenderError("Graphaxe Vulkan offscreen " + (clear ? "clear" : "load") + " render pass creation failed for " + resolvedSamples
				+ "x MSAA: " + VK.getLastError());
		}

		passes.set(resolvedSamples, renderPass);
		if (resolvedSamples == 1)
		{
			if (clear) offscreenClearRenderPass = renderPass; else offscreenLoadRenderPass = renderPass;
		}
		return renderPass;
	}

	private function recreateSwapchainResources():Void
	{
		disposeSwapchainResources();
		if (vkDevice == null || surface == null)
		{
			throw new RenderError("Graphaxe Vulkan swapchain recreation was requested before device bootstrap completed.");
		}

		swapchain = vkDevice.createSwapchain(surface, nativeWindow.width, nativeWindow.height, resolveSwapchainPresentMode());
		if (swapchain == null || !swapchain.isValid() || swapchain.images == null || swapchain.images.length == 0)
		{
			throw new RenderError("Graphaxe Vulkan swapchain creation failed: " + VK.getLastError());
		}

		swapchainRenderPass = vkDevice.createRenderPass(swapchain.format, depthStencilFormat(), VK.SAMPLE_COUNT_1_BIT,
			VK.ATTACHMENT_LOAD_OP_CLEAR, VK.ATTACHMENT_STORE_OP_STORE, VK.IMAGE_LAYOUT_UNDEFINED, VK.IMAGE_LAYOUT_PRESENT_SRC_KHR,
			VK.IMAGE_LAYOUT_UNDEFINED, VK.IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL,
			VK.ATTACHMENT_LOAD_OP_CLEAR, VK.ATTACHMENT_STORE_OP_STORE);
		swapchainLoadRenderPass = vkDevice.createRenderPass(swapchain.format, depthStencilFormat(), VK.SAMPLE_COUNT_1_BIT,
			VK.ATTACHMENT_LOAD_OP_LOAD, VK.ATTACHMENT_STORE_OP_STORE, VK.IMAGE_LAYOUT_PRESENT_SRC_KHR, VK.IMAGE_LAYOUT_PRESENT_SRC_KHR,
			VK.IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL, VK.IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL,
			VK.ATTACHMENT_LOAD_OP_LOAD, VK.ATTACHMENT_STORE_OP_STORE);
		if (swapchainRenderPass == null || !swapchainRenderPass.isValid() || swapchainLoadRenderPass == null || !swapchainLoadRenderPass.isValid())
		{
			throw new RenderError("Graphaxe Vulkan render pass creation failed: " + VK.getLastError());
		}
		offscreenClearRenderPass = getOffscreenClearRenderPass(1);
		offscreenLoadRenderPass = getOffscreenLoadRenderPass(1);
		if (offscreenClearRenderPass == null || offscreenLoadRenderPass == null)
		{
			throw new RenderError("Graphaxe Vulkan offscreen render pass creation failed: " + VK.getLastError());
		}

		mainDepthStencilResource = createDepthStencilResource(swapchain.width, swapchain.height);
		if (mainDepthStencilResource == null)
		{
			throw new RenderError("Graphaxe Vulkan depth/stencil target creation failed: " + VK.getLastError());
		}

		imageViews = [];
		swapchainFramebuffers = [];
		for (image in swapchain.images)
		{
			var imageView = image.createView();
			if (imageView == null || !imageView.isValid())
			{
				throw new RenderError("Graphaxe Vulkan image view creation failed: " + VK.getLastError());
			}
			imageViews.push(imageView);

			var framebuffer = vkDevice.createFramebuffer(swapchainRenderPass, [imageView, mainDepthStencilResource.imageView], swapchain.width,
				swapchain.height);
			if (framebuffer == null || !framebuffer.isValid())
			{
				throw new RenderError("Graphaxe Vulkan framebuffer creation failed: " + VK.getLastError());
			}
			swapchainFramebuffers.push(framebuffer);
		}

		rendererInfo = physicalDeviceSummary();
	}

	private function beginStandaloneOffscreenFrame(viewport:Viewport, clearColor:Int, clearAlpha:Float, clear:Bool, target:RenderTarget):Void
	{
		ensureRenderer();
		if (standaloneOffscreenFrameActive)
		{
			if (currentFramebuffer != null && currentPassRenderPass != null)
			{
				suspendStandaloneOffscreenPass();
			}
			beginStandaloneOffscreenPass(viewport, clearColor, clearAlpha, clear, target);
			return;
		}
		if (frameActive)
		{
			pushRenderTarget(target, viewport, clearColor, clearAlpha, clear);
			return;
		}
		if (target == null)
		{
			throw new RenderError("Graphaxe Vulkan standalone offscreen frame requires a render target.");
		}
		beginStandaloneOffscreenCommands();
		currentViewport.copyFrom(viewport);
		currentClearColor = clearColor;
		currentClearAlpha = clearAlpha;
		frameShouldClear = clear;
		plan.begin(viewport, renderPlanLabel);
		beginStandaloneOffscreenPass(viewport, clearColor, clearAlpha, clear, target);
	}

	/** A frame that isn't for the screen, with nothing to draw into yet. */
	private function beginStandaloneOffscreenCommands():Void
	{
		ensureRenderer();
		if (vkDevice == null || offscreenCommandBuffer == null || offscreenFence == null || inFlightFence == null)
		{
			throw new RenderError("Graphaxe Vulkan standalone offscreen frame requested before renderer initialization completed.");
		}

		waitForPendingOffscreenSubmit("starting standalone offscreen frame");
		if (!inFlightFence.waitForever())
		{
			throw new RenderError("Graphaxe Vulkan failed waiting for standalone offscreen fence: " + VK.getLastError());
		}
		markFrameFenceWaitComplete();
		disposeDeferredFrameUploads();
		resetFrameUploadCursors();
		renderCommandBuffer = offscreenCommandBuffer;
		if (!renderCommandBuffer.reset())
		{
			throw new RenderError("Graphaxe Vulkan failed resetting standalone offscreen command buffer: " + VK.getLastError());
		}
		if (!renderCommandBuffer.begin(VK.COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT))
		{
			throw new RenderError("Graphaxe Vulkan failed beginning standalone offscreen command buffer: " + VK.getLastError());
		}

		frameActive = true;
		standaloneOffscreenFrameActive = true;
		externalDrawStateStack.resize(0);
		drawCallCount = 0;
		debugFrameDrawCount = 0;
		renderedQuadCount = 0;
		resetDescriptorCursors();
		frameMetrics.reset();
		currentImageIndex = -1;
		currentFramebuffer = null;
		currentPassRenderPass = null;
		currentRenderTargetResource = null;
		currentDepthStencilResource = null;
		resetScissorState();
		clipStateStack = [];
		renderTargetStateStack = [];
		resetMaskState();
		renderPlanLabel = "target";
	}

	private function beginStandaloneOffscreenPass(viewport:Viewport, clearColor:Int, clearAlpha:Float, clear:Bool, target:RenderTarget):Void
	{
		if (!standaloneOffscreenFrameActive || !frameActive || renderCommandBuffer == null)
		{
			throw new RenderError("Graphaxe Vulkan standalone offscreen pass was requested without an active standalone command buffer.");
		}
		if (target == null)
		{
			throw new RenderError("Graphaxe Vulkan standalone offscreen pass requires a render target.");
		}
		var resource = ensureRenderTarget(target);
		if (resource == null)
		{
			throw new RenderError("Graphaxe Vulkan failed preparing standalone offscreen render target: " + VK.getLastError());
		}
		currentImageIndex = -1;
		currentViewport.copyFrom(viewport);
		resetScissorState();
		clipStateStack = [];
		renderTargetStateStack = [];
		resetMaskState();
		currentClearColor = clearColor;
		currentClearAlpha = clearAlpha;
		frameShouldClear = clear;
		renderPlanLabel = "target";
		currentFramebuffer = resource.framebuffer;
		currentPassRenderPass = clear || !resource.hasContents ? getOffscreenClearRenderPass(resource.sampleCount) : getOffscreenLoadRenderPass(resource.sampleCount);
		currentPassWidth = target.width;
		currentPassHeight = target.height;
		currentRenderTargetResource = resource;
		currentDepthStencilResource = resource.depthStencilResource;
		beginCurrentRenderPass(clearColor, clearAlpha, clear || !resource.hasContents, renderTargetUsesPremultipliedClear(target));
	}

	private function suspendStandaloneOffscreenPass(endsPass:Bool = true):Void
	{
		if (!standaloneOffscreenFrameActive)
		{
			return;
		}
		var resource = currentRenderTargetResource;
		if (endsPass && currentFramebuffer != null && currentPassRenderPass != null)
		{
			endCurrentRenderPass();
			barrierRenderTargetForSampling(resource);
		}
		currentImageIndex = -1;
		currentFramebuffer = null;
		currentPassRenderPass = null;
		currentPassWidth = 0;
		currentPassHeight = 0;
		currentRenderTargetResource = null;
		currentDepthStencilResource = null;
		resetScissorState();
		clipStateStack = [];
		renderTargetStateStack = [];
		resetMaskState();
	}

	private function submitStandaloneOffscreenForMainFrame():Void
	{
		if (standaloneOffscreenFrameActive)
		{
			endStandaloneOffscreenFrame(false);
		}
	}

	private function waitForPendingOffscreenSubmit(label:String):Void
	{
		if (!offscreenSubmittedPending) return;
		if (offscreenFence == null || !offscreenFence.waitForever())
		{
			throw new RenderError("Graphaxe Vulkan failed waiting for offscreen submission before " + label + ": " + VK.getLastError());
		}
		offscreenSubmittedPending = false;
		offscreenSubmittedForNextMain = false;
	}

	private function resetOffscreenFenceForSubmit(label:String):Void
	{
		if (offscreenFence == null)
		{
			throw new RenderError("Graphaxe Vulkan cannot submit " + label + " without an offscreen fence.");
		}
		if (!offscreenFence.reset())
		{
			throw new RenderError("Graphaxe Vulkan failed resetting the " + label + " offscreen fence: " + VK.getLastError());
		}
		offscreenSubmittedPending = false;
	}

	private function endStandaloneOffscreenFrame(waitForCompletion:Bool = true):Void
	{
		if (!standaloneOffscreenFrameActive)
		{
			return;
		}
		var resource = currentRenderTargetResource;
		if (currentFramebuffer != null && currentPassRenderPass != null)
		{
			endCurrentRenderPass();
			barrierRenderTargetForSampling(resource);
		}
		flushFrameUploadBuffers();
		if (!renderCommandBuffer.end())
		{
			throw new RenderError("Graphaxe Vulkan failed ending standalone offscreen command buffer: " + VK.getLastError());
		}
		resetOffscreenFenceForSubmit("standalone offscreen");
		if (!vkDevice.graphicsQueue.submit(renderCommandBuffer, offscreenFence))
		{
			throw new RenderError("Graphaxe Vulkan failed submitting standalone offscreen command buffer: " + VK.getLastError());
		}
		offscreenSubmittedPending = true;
		offscreenSubmittedForNextMain = !waitForCompletion;
		if (waitForCompletion)
		{
			waitForPendingOffscreenSubmit("standalone offscreen submission");
			disposeDeferredFrameUploads();
		}

		frameActive = false;
		standaloneOffscreenFrameActive = false;
		renderCommandBuffer = mainCommandBuffer;
		currentImageIndex = -1;
		currentFramebuffer = null;
		currentPassRenderPass = null;
		currentPassWidth = 0;
		currentPassHeight = 0;
		currentRenderTargetResource = null;
		currentDepthStencilResource = null;
		resetScissorState();
		clipStateStack = [];
		renderTargetStateStack = [];
		resetMaskState();
		graphicsProfileSummary = buildSummary();
	}

	private function beginSwapchainFrame():Void
	{
		if (vkDevice == null || swapchain == null || renderCommandBuffer == null || inFlightFence == null)
		{
			return;
		}

		if (!inFlightFence.waitForever())
		{
			throw new RenderError("Graphaxe Vulkan failed waiting for the previous frame fence: " + VK.getLastError());
		}
		markFrameFenceWaitComplete();
		if (!offscreenSubmittedForNextMain)
		{
			disposeDeferredFrameUploads();
			resetFrameUploadCursors();
		}

		var acquire = swapchain.acquireNextImage(imageAcquiredSemaphore, null);
		if (!handleAcquireResult(acquire))
		{
			acquire = swapchain.acquireNextImage(imageAcquiredSemaphore, null);
			if (!handleAcquireResult(acquire))
			{
				throw new RenderError("Graphaxe Vulkan failed to acquire a swapchain image: " + VK.getLastError());
			}
		}

		currentImageIndex = acquire.imageIndex;
		currentFramebuffer = swapchainFramebuffers[currentImageIndex];
		currentPassRenderPass = frameShouldClear ? swapchainRenderPass : swapchainLoadRenderPass;
		currentPassWidth = swapchain.width;
		currentPassHeight = swapchain.height;
		currentRenderTargetResource = null;
		currentDepthStencilResource = mainDepthStencilResource;
		renderCommandBuffer = mainCommandBuffer;
		if (!renderCommandBuffer.reset())
		{
			throw new RenderError("Graphaxe Vulkan failed resetting the command buffer: " + VK.getLastError());
		}
		if (!renderCommandBuffer.begin(VK.COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT))
		{
			throw new RenderError("Graphaxe Vulkan failed beginning the command buffer: " + VK.getLastError());
		}
		beginCurrentRenderPass(currentClearColor, currentClearAlpha, frameShouldClear);
	}

	private function endSwapchainFrame():Void
	{
		if (vkDevice == null || swapchain == null || renderCommandBuffer == null || currentImageIndex < 0)
		{
			return;
		}

		if (!renderCommandBuffer.endRenderPass())
		{
			throw new RenderError("Graphaxe Vulkan failed ending the render pass: " + VK.getLastError());
		}
		if (!renderCommandBuffer.end())
		{
			throw new RenderError("Graphaxe Vulkan failed ending the command buffer: " + VK.getLastError());
		}
		bootLog("submit frame drawCount=" + debugFrameDrawCount + " deferredUploads=" + (deferredFrameUploadBuffers != null ? deferredFrameUploadBuffers.length : 0));
		resetFrameFenceForSubmit("swapchain frame");
		if (!vkDevice.graphicsQueue.submitSynced(renderCommandBuffer, imageAcquiredSemaphore, renderCompleteSemaphore, inFlightFence))
		{
			bootLog("submit frame failed: " + VK.getLastError());
			recoverUnsubmittedFrameFence("swapchain submit failure");
			throw new RenderError("Graphaxe Vulkan failed submitting the frame command buffer: " + VK.getLastError());
		}
		markFrameSubmitted();
		if (offscreenSubmittedForNextMain)
		{
			offscreenSubmittedForNextMain = false;
			offscreenSubmittedPending = false;
		}
		bootLog("submit frame ok");

		var presentResult = vkDevice.graphicsQueue.present(swapchain, currentImageIndex, renderCompleteSemaphore);
		if (presentResult == VK.ERROR_OUT_OF_DATE_KHR || presentResult == VK.SUBOPTIMAL_KHR)
		{
			waitForDeviceIdle();
			disposeDeferredFrameUploads();
			recreateSwapchainResources();
			currentImageIndex = -1;
			currentFramebuffer = null;
			currentPassRenderPass = null;
			currentPassWidth = 0;
			currentPassHeight = 0;
			currentRenderTargetResource = null;
			currentDepthStencilResource = null;
			return;
		}
		if (presentResult != VK.SUCCESS)
		{
			throw new RenderError("Graphaxe Vulkan failed presenting the swapchain image: " + presentResult);
		}

		currentImageIndex = -1;
		currentFramebuffer = null;
		currentPassRenderPass = null;
		currentPassWidth = 0;
		currentPassHeight = 0;
		currentRenderTargetResource = null;
		graphicsProfileSummary = buildSummary();
	}

	private function handleAcquireResult(acquire:VKAcquireResult):Bool
	{
		if (acquire == null)
		{
			return false;
		}
		if (acquire.result == VK.ERROR_OUT_OF_DATE_KHR || acquire.result == VK.SUBOPTIMAL_KHR)
		{
			waitForDeviceIdle();
			recreateSwapchainResources();
			return false;
		}
		return acquire.isSuccess() && acquire.imageIndex >= 0 && acquire.imageIndex < swapchainFramebuffers.length;
	}

	private function waitForDeviceIdle():Void
	{
		if (vkDevice != null)
		{
			vkDevice.waitIdle();
			submittedFramePending = false;
			recoverUnsubmittedFrameFence("device idle");
		}
	}

	private function resolveSwapchainPresentMode():Int
	{
		var mode = nativeWindow != null ? nativeWindow.vsyncMode : VSyncMode.OFF;
		return switch (mode)
		{
			case VSyncMode.OFF:
				VK.PRESENT_MODE_IMMEDIATE_KHR;
			case VSyncMode.ADAPTIVE:
				VK.PRESENT_MODE_FIFO_RELAXED_KHR;
			case VSyncMode.AUTO:
				VK.PRESENT_MODE_MAILBOX_KHR;
			case VSyncMode.ON:
				VK.PRESENT_MODE_FIFO_KHR;
			default:
				VK.PRESENT_MODE_FIFO_KHR;
		};
	}

	private function ensureQuadPipelineResources():Void
	{
		if (descriptorSetLayout == null)
		{
			descriptorSetLayout = vkDevice.createDescriptorSetLayout([
				new VKDescriptorSetLayoutBinding(0, VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK.SHADER_STAGE_FRAGMENT_BIT)
			]);
		}
		if (descriptorPool == null)
		{
			descriptorPool = vkDevice.createDescriptorPool(TEXTURE_DESCRIPTOR_POOL_CAPACITY, [
				new VKDescriptorPoolSize(VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, TEXTURE_DESCRIPTOR_POOL_CAPACITY)
			]);
		}
		if (quadPipelineLayout == null)
		{
			quadPipelineLayout = vkDevice.createPipelineLayout([descriptorSetLayout], VK.SHADER_STAGE_FRAGMENT_BIT, QUAD_PUSH_CONSTANT_BYTES);
		}
		if (quadVertexShader == null)
		{
			quadVertexShader = vkDevice.createShaderModule(VulkanShaderAssets.getTexturedQuadVertex());
		}
		if (quadFragmentShader == null)
		{
			quadFragmentShader = vkDevice.createShaderModule(VulkanShaderAssets.getTexturedQuadFragment());
		}
		if (quadMaskFragmentShader == null)
		{
			quadMaskFragmentShader = vkDevice.createShaderModule(VulkanShaderAssets.getTexturedQuadMaskFragment());
		}
		if (quadVertexBuffer == null)
		{
			quadVertexBuffer = vkDevice.createVertexBuffer(Int64.ofInt(QUAD_VERTEX_BUFFER_BYTES),
				VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT);
		}
		if (quadIndexBuffer == null)
		{
			quadIndexBuffer = vkDevice.createIndexBuffer(Int64.ofInt(QUAD_INDEX_BUFFER_BYTES),
				VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT, createQuadIndexBytes());
		}

		if (descriptorSetLayout == null || descriptorPool == null || quadPipelineLayout == null || quadVertexShader == null || quadFragmentShader == null
			|| quadMaskFragmentShader == null || quadVertexBuffer == null || quadIndexBuffer == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating textured quad pipeline resources: " + VK.getLastError());
		}
	}

	private function getQuadPipeline(blendMode:BlendMode):VKPipeline
	{
		ensureQuadPipelineResources();
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		var key = pipelineStateKey(resolvedBlendMode);
		var pipeline = quadPipelines.get(key);
		if (pipeline != null)
		{
			return pipeline;
		}

		var info = new VKGraphicsPipelineInfo();
		configureRenderPassSampleInfo(info);
		info.cullMode = VK.CULL_MODE_NONE;
		info.vertexBindings.push(new VKVertexBinding(0, QUAD_VERTEX_STRIDE_BYTES, VK.VERTEX_INPUT_RATE_VERTEX));
		info.vertexAttributes.push(new VKVertexAttribute(0, 0, VK.FORMAT_R32G32_SFLOAT, 0));
		info.vertexAttributes.push(new VKVertexAttribute(1, 0, VK.FORMAT_R32G32_SFLOAT, 8));
		info.vertexAttributes.push(new VKVertexAttribute(2, 0, VK.FORMAT_R32G32B32A32_SFLOAT, 16));
		configureBlendInfo(info, resolvedBlendMode);
		configureStencilInfo(info);

		var fragmentShader = currentMaskDrawMode ? quadMaskFragmentShader : quadFragmentShader;
		pipeline = vkDevice.createGraphicsPipeline(currentPassRenderPass, quadPipelineLayout, quadVertexShader, fragmentShader, info);
		if (pipeline == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating the textured quad pipeline for blend mode `" + resolvedBlendMode + "`: " + VK.getLastError());
		}
		quadPipelines.set(key, pipeline);
		return pipeline;
	}

	private function ensureMultiSamplerPipelineResources():Void
	{
		if (multiSamplerDescriptorSetLayout == null)
		{
			var bindings:Array<VKDescriptorSetLayoutBinding> = [];
			for (binding in 0...VULKAN_BATCH_TEXTURE_SLOTS)
			{
				bindings.push(new VKDescriptorSetLayoutBinding(binding, VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK.SHADER_STAGE_FRAGMENT_BIT));
			}
			multiSamplerDescriptorSetLayout = vkDevice.createDescriptorSetLayout(bindings);
		}
		if (multiSamplerDescriptorPool == null)
		{
			multiSamplerDescriptorPool = vkDevice.createDescriptorPool(MULTI_SAMPLER_DESCRIPTOR_SET_CAPACITY, [
				new VKDescriptorPoolSize(VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, MULTI_SAMPLER_DESCRIPTOR_SET_CAPACITY * VULKAN_BATCH_TEXTURE_SLOTS)
			]);
		}
		if (multiSamplerPipelineLayout == null)
		{
			multiSamplerPipelineLayout = vkDevice.createPipelineLayout([multiSamplerDescriptorSetLayout], VK.SHADER_STAGE_FRAGMENT_BIT,
				MULTI_SAMPLER_PUSH_CONSTANT_BYTES);
		}
		if (multiSamplerVertexShader == null)
		{
			multiSamplerVertexShader = vkDevice.createShaderModule(VulkanShaderAssets.getTexturedMultiVertex());
		}
		if (multiSamplerFragmentShader == null)
		{
			multiSamplerFragmentShader = vkDevice.createShaderModule(VulkanShaderAssets.getTexturedMultiFragment());
		}

		if (multiSamplerDescriptorSetLayout == null || multiSamplerDescriptorPool == null || multiSamplerPipelineLayout == null
			|| multiSamplerVertexShader == null || multiSamplerFragmentShader == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating multi-sampler pipeline resources: " + VK.getLastError());
		}
	}

	private function getMultiSamplerPipeline(blendMode:BlendMode):VKPipeline
	{
		ensureMultiSamplerPipelineResources();
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		var key = pipelineStateKey(resolvedBlendMode);
		var pipeline = multiSamplerPipelines.get(key);
		if (pipeline != null)
		{
			return pipeline;
		}

		var info = new VKGraphicsPipelineInfo();
		configureRenderPassSampleInfo(info);
		info.cullMode = VK.CULL_MODE_NONE;
		info.vertexBindings.push(new VKVertexBinding(0, MULTI_SAMPLER_VERTEX_STRIDE_BYTES, VK.VERTEX_INPUT_RATE_VERTEX));
		info.vertexAttributes.push(new VKVertexAttribute(0, 0, VK.FORMAT_R32G32_SFLOAT, 0));
		info.vertexAttributes.push(new VKVertexAttribute(1, 0, VK.FORMAT_R32G32_SFLOAT, 8));
		info.vertexAttributes.push(new VKVertexAttribute(2, 0, VK.FORMAT_R32G32B32A32_SFLOAT, 16));
		info.vertexAttributes.push(new VKVertexAttribute(3, 0, VK.FORMAT_R32_SFLOAT, 32));
		configureBlendInfo(info, resolvedBlendMode);
		configureStencilInfo(info);

		pipeline = vkDevice.createGraphicsPipeline(currentPassRenderPass, multiSamplerPipelineLayout, multiSamplerVertexShader, multiSamplerFragmentShader, info);
		if (pipeline == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating the multi-sampler pipeline for blend mode `" + resolvedBlendMode + "`: " + VK.getLastError());
		}
		multiSamplerPipelines.set(key, pipeline);
		return pipeline;
	}

	private function acquireMultiSamplerDescriptorSet(textures:Array<Texture>, samplerState:SamplerState, ?samplers:Array<SamplerState>):VKDescriptorSet
	{
		ensureMultiSamplerPipelineResources();
		var slot = multiSamplerDescriptorCursor++;
		while (multiSamplerDescriptorSets.length <= slot)
		{
			var descriptorSet = multiSamplerDescriptorPool.allocate(multiSamplerDescriptorSetLayout);
			if (descriptorSet == null) return null;
			multiSamplerDescriptorSets.push(descriptorSet);
		}

		var set = multiSamplerDescriptorSets[slot];
		var activeTextureCount = getMultiSamplerTextureCount(textures);
		for (binding in 0...VULKAN_BATCH_TEXTURE_SLOTS)
		{
			var index = binding < activeTextureCount ? binding : 0;
			var texture = resolveMultiSamplerTexture(textures, index);
			var sampler = samplers != null && index < samplers.length ? samplers[index] : samplerState;
			var resource = prepareTextureResourceForSampler(texture, sampler, "multi-sampler mesh batch");
			if (resource == null || !set.updateImage(binding, resource.imageView, resource.getSampler(samplerKey(sampler))))
			{
				throw new RenderError("Graphaxe Vulkan failed updating a multi-sampler descriptor set: " + VK.getLastError());
			}
		}
		return set;
	}

	private function ensureTextureArrayPipelineResources():Void
	{
		ensureMultiSamplerPipelineResources();
		if (textureArrayDescriptorSetLayout == null)
		{
			textureArrayDescriptorSetLayout = vkDevice.createDescriptorSetLayout([
				new VKDescriptorSetLayoutBinding(0, VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK.SHADER_STAGE_FRAGMENT_BIT)
			]);
		}
		if (textureArrayDescriptorPool == null)
		{
			textureArrayDescriptorPool = vkDevice.createDescriptorPool(MULTI_SAMPLER_DESCRIPTOR_SET_CAPACITY, [
				new VKDescriptorPoolSize(VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, MULTI_SAMPLER_DESCRIPTOR_SET_CAPACITY)
			]);
		}
		if (textureArrayPipelineLayout == null)
		{
			textureArrayPipelineLayout = vkDevice.createPipelineLayout([textureArrayDescriptorSetLayout], VK.SHADER_STAGE_FRAGMENT_BIT,
				QUAD_PUSH_CONSTANT_BYTES);
		}
		if (textureArrayFragmentShader == null)
		{
			textureArrayFragmentShader = vkDevice.createShaderModule(VulkanShaderAssets.getTexturedArrayFragment());
		}

		if (textureArrayDescriptorSetLayout == null || textureArrayDescriptorPool == null || textureArrayPipelineLayout == null
			|| textureArrayFragmentShader == null || multiSamplerVertexShader == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating texture-array pipeline resources: " + VK.getLastError());
		}
	}

	private function getTextureArrayPipeline(blendMode:BlendMode):VKPipeline
	{
		ensureTextureArrayPipelineResources();
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		var key = pipelineStateKey(resolvedBlendMode);
		var pipeline = textureArrayPipelines.get(key);
		if (pipeline != null)
		{
			return pipeline;
		}

		var info = new VKGraphicsPipelineInfo();
		configureRenderPassSampleInfo(info);
		info.cullMode = VK.CULL_MODE_NONE;
		info.vertexBindings.push(new VKVertexBinding(0, MULTI_SAMPLER_VERTEX_STRIDE_BYTES, VK.VERTEX_INPUT_RATE_VERTEX));
		info.vertexAttributes.push(new VKVertexAttribute(0, 0, VK.FORMAT_R32G32_SFLOAT, 0));
		info.vertexAttributes.push(new VKVertexAttribute(1, 0, VK.FORMAT_R32G32_SFLOAT, 8));
		info.vertexAttributes.push(new VKVertexAttribute(2, 0, VK.FORMAT_R32G32B32A32_SFLOAT, 16));
		info.vertexAttributes.push(new VKVertexAttribute(3, 0, VK.FORMAT_R32_SFLOAT, 32));
		configureBlendInfo(info, resolvedBlendMode);
		configureStencilInfo(info);

		pipeline = vkDevice.createGraphicsPipeline(currentPassRenderPass, textureArrayPipelineLayout, multiSamplerVertexShader, textureArrayFragmentShader,
			info);
		if (pipeline == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating the texture-array pipeline for blend mode `" + resolvedBlendMode + "`: "
				+ VK.getLastError());
		}
		textureArrayPipelines.set(key, pipeline);
		return pipeline;
	}

	private function acquireTextureArrayDescriptorSet(resource:VulkanTextureArrayResource, samplerState:SamplerState):VKDescriptorSet
	{
		ensureTextureArrayPipelineResources();
		if (resource == null) return null;

		var samplerKeyValue = samplerKey(samplerState);
		if (!resource.hasSampler(samplerKeyValue))
		{
			var sampler = createArraySampler(samplerState);
			if (sampler == null)
			{
				throw new RenderError("Graphaxe Vulkan failed creating a texture-array sampler: " + VK.getLastError());
			}
			resource.setSampler(samplerKeyValue, sampler);
		}

		var slot = textureArrayDescriptorCursor++;
		while (textureArrayDescriptorSets.length <= slot)
		{
			var descriptorSet = textureArrayDescriptorPool.allocate(textureArrayDescriptorSetLayout);
			if (descriptorSet == null) return null;
			textureArrayDescriptorSets.push(descriptorSet);
		}

		var set = textureArrayDescriptorSets[slot];
		if (!set.updateImage(0, resource.imageView, resource.getSampler(samplerKeyValue)))
		{
			throw new RenderError("Graphaxe Vulkan failed updating a texture-array descriptor set: " + VK.getLastError());
		}
		return set;
	}

	private function ensureParticleBaseResources():Void
	{
		if (particleUnitVertexBuffer == null)
		{
			particleUnitVertexBuffer = vkDevice.createVertexBuffer(Int64.ofInt(PARTICLE_UNIT_VERTEX_BUFFER_BYTES),
				VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT, createParticleUnitVertexBytes());
		}
		if (particleIndexBuffer == null)
		{
			particleIndexBuffer = vkDevice.createIndexBuffer(Int64.ofInt(QUAD_INDEX_BUFFER_BYTES),
				VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT, createQuadIndexBytes());
		}
		if (particleVertexShader == null)
		{
			particleVertexShader = vkDevice.createShaderModule(VulkanShaderAssets.getParticleVertex());
		}
		if (particleUnitVertexBuffer == null || particleIndexBuffer == null || particleVertexShader == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating particle pipeline resources: " + VK.getLastError());
		}
	}

	private function ensureParticlePipelineResources():Void
	{
		ensureQuadPipelineResources();
		ensureParticleBaseResources();
		if (particlePipelineLayout == null)
		{
			particlePipelineLayout = vkDevice.createPipelineLayout([descriptorSetLayout],
				VK.SHADER_STAGE_VERTEX_BIT | VK.SHADER_STAGE_FRAGMENT_BIT, PARTICLE_PUSH_CONSTANT_BYTES);
		}
		if (particleFragmentShader == null)
		{
			particleFragmentShader = vkDevice.createShaderModule(VulkanShaderAssets.getParticleFragment());
		}
		if (particlePipelineLayout == null || particleFragmentShader == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating particle single-texture pipeline resources: " + VK.getLastError());
		}
	}

	private function getParticlePipeline(blendMode:BlendMode):VKPipeline
	{
		ensureParticlePipelineResources();
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		var key = pipelineStateKey(resolvedBlendMode);
		var pipeline = particlePipelines.get(key);
		if (pipeline != null)
		{
			return pipeline;
		}

		var info = new VKGraphicsPipelineInfo();
		configureParticlePipelineInfo(info);
		configureBlendInfo(info, resolvedBlendMode);
		configureStencilInfo(info);

		pipeline = vkDevice.createGraphicsPipeline(currentPassRenderPass, particlePipelineLayout, particleVertexShader, particleFragmentShader, info);
		if (pipeline == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating the particle pipeline for blend mode `" + resolvedBlendMode + "`: " + VK.getLastError());
		}
		particlePipelines.set(key, pipeline);
		return pipeline;
	}

	private function ensureParticleMultiSamplerPipelineResources():Void
	{
		ensureMultiSamplerPipelineResources();
		ensureParticleBaseResources();
		if (particleMultiPipelineLayout == null)
		{
			particleMultiPipelineLayout = vkDevice.createPipelineLayout([multiSamplerDescriptorSetLayout],
				VK.SHADER_STAGE_VERTEX_BIT | VK.SHADER_STAGE_FRAGMENT_BIT, PARTICLE_PUSH_CONSTANT_BYTES);
		}
		if (particleMultiFragmentShader == null)
		{
			particleMultiFragmentShader = vkDevice.createShaderModule(VulkanShaderAssets.getParticleMultiFragment());
		}
		if (particleMultiVertexShader == null)
		{
			particleMultiVertexShader = vkDevice.createShaderModule(VulkanShaderAssets.getParticleMultiVertex());
		}
		if (particleMultiPipelineLayout == null || particleMultiFragmentShader == null || particleMultiVertexShader == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating particle multi-sampler pipeline resources: " + VK.getLastError());
		}
	}

	private function getParticleMultiSamplerPipeline(blendMode:BlendMode):VKPipeline
	{
		ensureParticleMultiSamplerPipelineResources();
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		var key = pipelineStateKey(resolvedBlendMode);
		var pipeline = particleMultiPipelines.get(key);
		if (pipeline != null)
		{
			return pipeline;
		}

		var info = new VKGraphicsPipelineInfo();
		configureParticlePipelineInfo(info);
		configureBlendInfo(info, resolvedBlendMode);
		configureStencilInfo(info);

		pipeline = vkDevice.createGraphicsPipeline(currentPassRenderPass, particleMultiPipelineLayout, particleMultiVertexShader, particleMultiFragmentShader,
			info);
		if (pipeline == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating the particle multi-sampler pipeline for blend mode `" + resolvedBlendMode + "`: "
				+ VK.getLastError());
		}
		particleMultiPipelines.set(key, pipeline);
		return pipeline;
	}

	private function ensureParticleTextureArrayPipelineResources():Void
	{
		ensureTextureArrayPipelineResources();
		ensureParticleBaseResources();
		if (particleArrayPipelineLayout == null)
		{
			particleArrayPipelineLayout = vkDevice.createPipelineLayout([textureArrayDescriptorSetLayout],
				VK.SHADER_STAGE_VERTEX_BIT | VK.SHADER_STAGE_FRAGMENT_BIT, PARTICLE_PUSH_CONSTANT_BYTES);
		}
		if (particleArrayFragmentShader == null)
		{
			particleArrayFragmentShader = vkDevice.createShaderModule(VulkanShaderAssets.getParticleArrayFragment());
		}
		if (particleArrayPipelineLayout == null || particleArrayFragmentShader == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating particle texture-array pipeline resources: " + VK.getLastError());
		}
	}

	private function getParticleTextureArrayPipeline(blendMode:BlendMode):VKPipeline
	{
		ensureParticleTextureArrayPipelineResources();
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		var key = pipelineStateKey(resolvedBlendMode);
		var pipeline = particleArrayPipelines.get(key);
		if (pipeline != null)
		{
			return pipeline;
		}

		var info = new VKGraphicsPipelineInfo();
		configureParticlePipelineInfo(info);
		configureBlendInfo(info, resolvedBlendMode);
		configureStencilInfo(info);

		pipeline = vkDevice.createGraphicsPipeline(currentPassRenderPass, particleArrayPipelineLayout, particleVertexShader, particleArrayFragmentShader,
			info);
		if (pipeline == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating the particle texture-array pipeline for blend mode `" + resolvedBlendMode + "`: "
				+ VK.getLastError());
		}
		particleArrayPipelines.set(key, pipeline);
		return pipeline;
	}

	private function configureParticlePipelineInfo(info:VKGraphicsPipelineInfo):Void
	{
		configureRenderPassSampleInfo(info);
		info.cullMode = VK.CULL_MODE_NONE;
		info.vertexBindings.push(new VKVertexBinding(0, PARTICLE_UNIT_VERTEX_STRIDE_BYTES, VK.VERTEX_INPUT_RATE_VERTEX));
		info.vertexBindings.push(new VKVertexBinding(1, PARTICLE_INSTANCE_STRIDE_BYTES, VK.VERTEX_INPUT_RATE_INSTANCE));
		info.vertexAttributes.push(new VKVertexAttribute(0, 0, VK.FORMAT_R32G32_SFLOAT, 0));
		info.vertexAttributes.push(new VKVertexAttribute(1, 0, VK.FORMAT_R32G32_SFLOAT, 8));
		info.vertexAttributes.push(new VKVertexAttribute(2, 1, VK.FORMAT_R32G32B32A32_SFLOAT, 0));
		info.vertexAttributes.push(new VKVertexAttribute(3, 1, VK.FORMAT_R32G32B32A32_SFLOAT, 16));
		info.vertexAttributes.push(new VKVertexAttribute(4, 1, VK.FORMAT_R32G32B32A32_SFLOAT, 32));
		info.vertexAttributes.push(new VKVertexAttribute(5, 1, VK.FORMAT_R32G32B32A32_SFLOAT, 48));
		info.vertexAttributes.push(new VKVertexAttribute(6, 1, VK.FORMAT_R32G32B32A32_SFLOAT, 64));
	}

	private function ensureVideoYuvPipelineResources():Void
	{
		ensureQuadPipelineResources();
		if (videoYuvDescriptorSetLayout == null)
		{
			videoYuvDescriptorSetLayout = vkDevice.createDescriptorSetLayout([
				new VKDescriptorSetLayoutBinding(0, VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK.SHADER_STAGE_FRAGMENT_BIT),
				new VKDescriptorSetLayoutBinding(1, VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK.SHADER_STAGE_FRAGMENT_BIT)
			]);
		}
		if (videoYuvDescriptorPool == null)
		{
			videoYuvDescriptorPool = vkDevice.createDescriptorPool(512, [
				new VKDescriptorPoolSize(VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, 1024)
			]);
		}
		if (videoYuvPipelineLayout == null)
		{
			videoYuvPipelineLayout = vkDevice.createPipelineLayout([videoYuvDescriptorSetLayout], VK.SHADER_STAGE_FRAGMENT_BIT,
				QUAD_PUSH_CONSTANT_BYTES);
		}
		if (videoYuvFragmentShader == null)
		{
			videoYuvFragmentShader = vkDevice.createShaderModule(VulkanShaderAssets.getVideoYuvFragment());
		}
		if (videoYuvDescriptorSetLayout == null || videoYuvDescriptorPool == null || videoYuvPipelineLayout == null || videoYuvFragmentShader == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating video YUV pipeline resources: " + VK.getLastError());
		}
	}

	private function getVideoYuvPipeline(blendMode:BlendMode):VKPipeline
	{
		ensureVideoYuvPipelineResources();
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		var key = pipelineStateKey(resolvedBlendMode);
		var pipeline = videoYuvPipelines.get(key);
		if (pipeline != null)
		{
			return pipeline;
		}

		var info = new VKGraphicsPipelineInfo();
		configureRenderPassSampleInfo(info);
		info.cullMode = VK.CULL_MODE_NONE;
		info.vertexBindings.push(new VKVertexBinding(0, QUAD_VERTEX_STRIDE_BYTES, VK.VERTEX_INPUT_RATE_VERTEX));
		info.vertexAttributes.push(new VKVertexAttribute(0, 0, VK.FORMAT_R32G32_SFLOAT, 0));
		info.vertexAttributes.push(new VKVertexAttribute(1, 0, VK.FORMAT_R32G32_SFLOAT, 8));
		info.vertexAttributes.push(new VKVertexAttribute(2, 0, VK.FORMAT_R32G32B32A32_SFLOAT, 16));
		configureBlendInfo(info, resolvedBlendMode);
		configureStencilInfo(info);

		pipeline = vkDevice.createGraphicsPipeline(currentPassRenderPass, videoYuvPipelineLayout, quadVertexShader, videoYuvFragmentShader, info);
		if (pipeline == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating the video YUV pipeline for blend mode `" + resolvedBlendMode + "`: " + VK.getLastError());
		}
		videoYuvPipelines.set(key, pipeline);
		return pipeline;
	}

	private function acquireVideoYuvDescriptorSet(yResource:VulkanTextureResource, uvResource:VulkanTextureResource, samplerState:SamplerState):VKDescriptorSet
	{
		ensureVideoYuvPipelineResources();
		if (yResource == null || uvResource == null) return null;

		var samplerKeyValue = samplerKey(samplerState);
		if (!yResource.hasSampler(samplerKeyValue))
		{
			var samplerY = createSampler(samplerState);
			if (samplerY == null)
			{
				throw new RenderError("Graphaxe Vulkan failed creating a video Y sampler: " + VK.getLastError());
			}
			yResource.setSampler(samplerKeyValue, samplerY);
		}
		if (!uvResource.hasSampler(samplerKeyValue))
		{
			var samplerUV = createSampler(samplerState);
			if (samplerUV == null)
			{
				throw new RenderError("Graphaxe Vulkan failed creating a video UV sampler: " + VK.getLastError());
			}
			uvResource.setSampler(samplerKeyValue, samplerUV);
		}

		var slot = videoYuvDescriptorCursor++;
		while (videoYuvDescriptorSets.length <= slot)
		{
			var descriptorSet = videoYuvDescriptorPool.allocate(videoYuvDescriptorSetLayout);
			if (descriptorSet == null)
			{
				return null;
			}
			videoYuvDescriptorSets.push(descriptorSet);
		}

		var set = videoYuvDescriptorSets[slot];
		if (!set.updateImage(0, yResource.imageView, yResource.getSampler(samplerKeyValue))
			|| !set.updateImage(1, uvResource.imageView, uvResource.getSampler(samplerKeyValue)))
		{
			throw new RenderError("Graphaxe Vulkan failed updating a video YUV descriptor set: " + VK.getLastError());
		}
		return set;
	}

	private function ensureColorMatrixPipelineResources():Void
	{
		ensureQuadPipelineResources();
		if (colorMatrixDescriptorSetLayout == null)
		{
			colorMatrixDescriptorSetLayout = vkDevice.createDescriptorSetLayout([
				new VKDescriptorSetLayoutBinding(0, VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK.SHADER_STAGE_FRAGMENT_BIT),
				new VKDescriptorSetLayoutBinding(1, VK.DESCRIPTOR_TYPE_UNIFORM_BUFFER, VK.SHADER_STAGE_FRAGMENT_BIT)
			]);
		}
		if (colorMatrixDescriptorPool == null)
		{
			colorMatrixDescriptorPool = vkDevice.createDescriptorPool(COLOR_MATRIX_DESCRIPTOR_SET_CAPACITY, [
				new VKDescriptorPoolSize(VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, COLOR_MATRIX_DESCRIPTOR_SET_CAPACITY),
				new VKDescriptorPoolSize(VK.DESCRIPTOR_TYPE_UNIFORM_BUFFER, COLOR_MATRIX_DESCRIPTOR_SET_CAPACITY)
			]);
		}
		if (colorMatrixPipelineLayout == null)
		{
			colorMatrixPipelineLayout = vkDevice.createPipelineLayout([colorMatrixDescriptorSetLayout]);
		}
		if (colorMatrixFragmentShader == null)
		{
			colorMatrixFragmentShader = vkDevice.createShaderModule(VulkanShaderAssets.getColorMatrixFragment());
		}
		if (colorMatrixMaskFragmentShader == null)
		{
			colorMatrixMaskFragmentShader = vkDevice.createShaderModule(VulkanShaderAssets.getColorMatrixMaskFragment());
		}
		if (colorMatrixUniformRingBuffer == null)
		{
			colorMatrixUniformRingStride = alignedUniformStride(COLOR_MATRIX_UNIFORM_BYTES);
			var capacityBytes = colorMatrixUniformRingStride * COLOR_MATRIX_DESCRIPTOR_SET_CAPACITY;
			colorMatrixUniformRingBuffer = vkDevice.createUniformBuffer(Int64.ofInt(capacityBytes),
				VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT);
			if (colorMatrixUniformRingBuffer != null)
			{
				if (!colorMatrixUniformRingBuffer.map(Int64.ofInt(0), Int64.ofInt(capacityBytes)))
				{
					throw new RenderError("Graphaxe Vulkan failed mapping color-matrix uniform ring: " + VK.getLastError());
				}
				colorMatrixUniformRingBytes = Bytes.alloc(capacityBytes);
			}
		}
		if (colorMatrixDescriptorSetLayout == null || colorMatrixDescriptorPool == null || colorMatrixPipelineLayout == null
			|| colorMatrixFragmentShader == null || colorMatrixMaskFragmentShader == null || colorMatrixUniformRingBuffer == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating color-matrix filter pipeline resources: " + VK.getLastError());
		}
	}

	private function getColorMatrixPipeline(blendMode:BlendMode):VKPipeline
	{
		ensureColorMatrixPipelineResources();
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		var key = pipelineStateKey(resolvedBlendMode);
		var pipeline = colorMatrixPipelines.get(key);
		if (pipeline != null)
		{
			return pipeline;
		}

		var info = new VKGraphicsPipelineInfo();
		configureRenderPassSampleInfo(info);
		info.cullMode = VK.CULL_MODE_NONE;
		info.vertexBindings.push(new VKVertexBinding(0, QUAD_VERTEX_STRIDE_BYTES, VK.VERTEX_INPUT_RATE_VERTEX));
		info.vertexAttributes.push(new VKVertexAttribute(0, 0, VK.FORMAT_R32G32_SFLOAT, 0));
		info.vertexAttributes.push(new VKVertexAttribute(1, 0, VK.FORMAT_R32G32_SFLOAT, 8));
		info.vertexAttributes.push(new VKVertexAttribute(2, 0, VK.FORMAT_R32G32B32A32_SFLOAT, 16));
		configureBlendInfo(info, resolvedBlendMode);
		configureStencilInfo(info);

		var fragmentShader = currentMaskDrawMode ? colorMatrixMaskFragmentShader : colorMatrixFragmentShader;
		pipeline = vkDevice.createGraphicsPipeline(currentPassRenderPass, colorMatrixPipelineLayout, quadVertexShader, fragmentShader, info);
		if (pipeline == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating the color-matrix filter pipeline for blend mode `" + resolvedBlendMode + "`: "
				+ VK.getLastError());
		}
		colorMatrixPipelines.set(key, pipeline);
		return pipeline;
	}

	private function acquireColorMatrixDescriptorSet(resource:VulkanTextureResource, samplerState:SamplerState, filter:ColorMatrixFilter,
			texture:Texture):VKDescriptorSet
	{
		ensureColorMatrixPipelineResources();
		var slot = colorMatrixDescriptorCursor++;
		while (colorMatrixDescriptorSets.length <= slot)
		{
			var descriptorSet = colorMatrixDescriptorPool.allocate(colorMatrixDescriptorSetLayout);
			if (descriptorSet == null)
			{
				return null;
			}
			colorMatrixDescriptorSets.push(descriptorSet);
		}

		var samplerKeyValue = samplerKey(samplerState);
		if (!resource.hasSampler(samplerKeyValue))
		{
			var sampler = createSampler(samplerState);
			if (sampler == null)
			{
				throw new RenderError("Graphaxe Vulkan failed creating a color-matrix filter sampler: " + VK.getLastError());
			}
			resource.setSampler(samplerKeyValue, sampler);
		}

		var set = colorMatrixDescriptorSets[slot];
		var sampler = resource.getSampler(samplerKeyValue);
		var uniformOffset = slot * colorMatrixUniformRingStride;
		writeColorMatrixUniformBytes(colorMatrixUniformRingBytes, uniformOffset, filter, texture);
		var uniformEnd = uniformOffset + COLOR_MATRIX_UNIFORM_BYTES;
		if (uniformEnd > colorMatrixUniformRingDirtyBytes) colorMatrixUniformRingDirtyBytes = uniformEnd;
		if (!set.updateImage(0, resource.imageView, sampler)
			|| !set.updateBuffer(1, colorMatrixUniformRingBuffer, COLOR_MATRIX_UNIFORM_BYTES, uniformOffset))
		{
			throw new RenderError("Graphaxe Vulkan failed updating a color-matrix filter descriptor set: " + VK.getLastError());
		}
		return set;
	}

	private function writeColorMatrixUniformBytes(bytes:Bytes, baseOffset:Int, filter:ColorMatrixFilter, texture:Texture):Void
	{
		for (row in 0...4)
		{
			for (column in 0...4)
			{
				var index = row * 4 + column;
				bytes.setFloat(baseOffset + index * 4, filterMatrixValue(filter.matrix, index, row == column ? 1.0 : 0.0));
			}
		}
		for (index in 0...4)
		{
			bytes.setFloat(baseOffset + 64 + index * 4, filterMatrixValue(filter.offset, index, 0.0));
		}
		bytes.setFloat(baseOffset + 80, texture != null && texture.data != null && texture.data.premultipliedAlpha ? 1.0 : 0.0);
		bytes.setFloat(baseOffset + 84, 0.0);
		bytes.setFloat(baseOffset + 88, 0.0);
		bytes.setFloat(baseOffset + 92, 0.0);
	}

	private static inline function filterMatrixValue(values:Array<Float>, index:Int, fallback:Float):Float
	{
		return values != null && index >= 0 && index < values.length ? values[index] : fallback;
	}

	private function ensureFxaaPipelineResources():Void
	{
		ensureQuadPipelineResources();
		if (fxaaDescriptorSetLayout == null)
		{
			fxaaDescriptorSetLayout = vkDevice.createDescriptorSetLayout([
				new VKDescriptorSetLayoutBinding(0, VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK.SHADER_STAGE_FRAGMENT_BIT),
				new VKDescriptorSetLayoutBinding(1, VK.DESCRIPTOR_TYPE_UNIFORM_BUFFER, VK.SHADER_STAGE_FRAGMENT_BIT)
			]);
		}
		if (fxaaDescriptorPool == null)
		{
			fxaaDescriptorPool = vkDevice.createDescriptorPool(256, [
				new VKDescriptorPoolSize(VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, 256),
				new VKDescriptorPoolSize(VK.DESCRIPTOR_TYPE_UNIFORM_BUFFER, 256)
			]);
		}
		if (fxaaPipelineLayout == null)
		{
			fxaaPipelineLayout = vkDevice.createPipelineLayout([fxaaDescriptorSetLayout]);
		}
		if (fxaaFragmentShader == null)
		{
			fxaaFragmentShader = vkDevice.createShaderModule(VulkanShaderAssets.getFxaaFragment());
		}
		if (fxaaDescriptorSetLayout == null || fxaaDescriptorPool == null || fxaaPipelineLayout == null || fxaaFragmentShader == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating FXAA filter pipeline resources: " + VK.getLastError());
		}
	}

	private function getFxaaPipeline(blendMode:BlendMode):VKPipeline
	{
		ensureFxaaPipelineResources();
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		var key = pipelineStateKey(resolvedBlendMode);
		var pipeline = fxaaPipelines.get(key);
		if (pipeline != null)
		{
			return pipeline;
		}

		var info = new VKGraphicsPipelineInfo();
		configureRenderPassSampleInfo(info);
		info.cullMode = VK.CULL_MODE_NONE;
		info.vertexBindings.push(new VKVertexBinding(0, QUAD_VERTEX_STRIDE_BYTES, VK.VERTEX_INPUT_RATE_VERTEX));
		info.vertexAttributes.push(new VKVertexAttribute(0, 0, VK.FORMAT_R32G32_SFLOAT, 0));
		info.vertexAttributes.push(new VKVertexAttribute(1, 0, VK.FORMAT_R32G32_SFLOAT, 8));
		info.vertexAttributes.push(new VKVertexAttribute(2, 0, VK.FORMAT_R32G32B32A32_SFLOAT, 16));
		configureBlendInfo(info, resolvedBlendMode);
		configureStencilInfo(info);

		pipeline = vkDevice.createGraphicsPipeline(currentPassRenderPass, fxaaPipelineLayout, quadVertexShader, fxaaFragmentShader, info);
		if (pipeline == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating the FXAA filter pipeline for blend mode `" + resolvedBlendMode + "`: "
				+ VK.getLastError());
		}
		fxaaPipelines.set(key, pipeline);
		return pipeline;
	}

	private function acquireFxaaDescriptorSet(resource:VulkanTextureResource, samplerState:SamplerState, filter:FXAAFilter, texture:Texture):VKDescriptorSet
	{
		ensureFxaaPipelineResources();
		var slot = fxaaDescriptorCursor++;
		while (fxaaDescriptorSets.length <= slot)
		{
			var descriptorSet = fxaaDescriptorPool.allocate(fxaaDescriptorSetLayout);
			var uniformBuffer = vkDevice.createUniformBuffer(Int64.ofInt(FXAA_UNIFORM_BYTES),
				VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT);
			if (descriptorSet == null || uniformBuffer == null)
			{
				if (uniformBuffer != null) uniformBuffer.dispose(true);
				return null;
			}
			fxaaDescriptorSets.push(descriptorSet);
			fxaaUniformBuffers.push(uniformBuffer);
		}

		var samplerKeyValue = samplerKey(samplerState);
		if (!resource.hasSampler(samplerKeyValue))
		{
			var sampler = createSampler(samplerState);
			if (sampler == null)
			{
				throw new RenderError("Graphaxe Vulkan failed creating an FXAA filter sampler: " + VK.getLastError());
			}
			resource.setSampler(samplerKeyValue, sampler);
		}

		var set = fxaaDescriptorSets[slot];
		var buffer = fxaaUniformBuffers[slot];
		var sampler = resource.getSampler(samplerKeyValue);
		if (!buffer.upload(createFxaaUniformBytes(filter, texture))
			|| !set.updateImage(0, resource.imageView, sampler)
			|| !set.updateBuffer(1, buffer, FXAA_UNIFORM_BYTES))
		{
			throw new RenderError("Graphaxe Vulkan failed updating an FXAA filter descriptor set: " + VK.getLastError());
		}
		return set;
	}

	private function createFxaaUniformBytes(filter:FXAAFilter, texture:Texture):Bytes
	{
		var uniforms = filter.getUniforms();
		var texelX = filterUniformValue(uniforms, "u_texelStep", 0, 1.0 / filter.getCacheWidth());
		var texelY = filterUniformValue(uniforms, "u_texelStep", 1, 1.0 / filter.getCacheHeight());
		var bytes = Bytes.alloc(FXAA_UNIFORM_BYTES);
		bytes.setFloat(0, texelX);
		bytes.setFloat(4, texelY);
		bytes.setFloat(8, texture != null && texture.data != null && texture.data.premultipliedAlpha ? 1.0 : 0.0);
		bytes.setFloat(12, currentMaskDrawMode ? 1.0 : 0.0);
		bytes.setFloat(16, filterUniformValue(uniforms, "u_edgeThreshold", 0, 0.125));
		bytes.setFloat(20, filterUniformValue(uniforms, "u_edgeThresholdMin", 0, 0.0312));
		bytes.setFloat(24, filterUniformValue(uniforms, "u_subpixelBlend", 0, 0.75));
		bytes.setFloat(28, filterUniformValue(uniforms, "u_spanMax", 0, 8.0));
		return bytes;
	}

	private static function filterUniformValue(uniforms:Array<FilterUniform>, name:String, index:Int, fallback:Float):Float
	{
		if (uniforms == null) return fallback;
		for (uniform in uniforms)
		{
			if (uniform != null && uniform.name == name && uniform.values != null && index >= 0 && index < uniform.values.length)
			{
				return uniform.values[index];
			}
		}
		return fallback;
	}

	private static function resolveKnownFilterKind(filter:FragmentFilter):String
	{
		if (filter == null) return null;
		var filterClass = Type.getClass(filter);
		var className = filterClass != null ? Type.getClassName(filterClass) : null;
		if (className == null) return null;
		if (className.indexOf("_BlurFilter.BlurPassFilter") >= 0)
		{
			return FILTER_BLUR_PASS;
		}
		if (className.indexOf("_BlurFilter.SinglePassBlurFilter") >= 0)
		{
			return FILTER_SINGLE_PASS_BLUR;
		}
		if (className.indexOf("_GlowFilter.GlowCompositePassFilter") >= 0)
		{
			return FILTER_GLOW_COMPOSITE;
		}
		if (className.indexOf("_GlowFilter.SinglePassGlowFilter") >= 0)
		{
			return FILTER_SINGLE_PASS_GLOW;
		}
		if (className.indexOf("_SMAAFilter.SMAABlendWeightPassFilter") >= 0)
		{
			return FILTER_SMAA_BLEND;
		}
		if (className.indexOf("_SMAAFilter.SMAAEdgePassFilter") >= 0)
		{
			return FILTER_SMAA_EDGE;
		}
		if (className.indexOf("_SMAAFilter.SMAANeighborhoodBlendPassFilter") >= 0)
		{
			return FILTER_SMAA_NEIGHBORHOOD;
		}
		if (className == "showcase.core.ShowcaseGodRayFilter")
		{
			return FILTER_SHOWCASE_GODRAY;
		}
		if (className == "showcase.core.ShowcaseGravityWellFilter")
		{
			return FILTER_SHOWCASE_GRAVITY;
		}
		if (className == "showcase.core.ShowcaseShockwaveFilter")
		{
			return FILTER_SHOWCASE_SHOCKWAVE;
		}
		if (className == "showcase.core.ShowcaseWaveFilter")
		{
			return FILTER_SHOWCASE_WAVE;
		}
		if (Std.downcast(filter, CompositeFilter) != null)
		{
			return FILTER_COMPOSITE;
		}
		return null;
	}

	private static function resolveKnownFilterInputTextures(filter:FragmentFilter, filterKind:String):Array<Texture>
	{
		var result:Array<Texture> = [];
		if (filter == null
			|| (filterKind != FILTER_GLOW_COMPOSITE && filterKind != FILTER_COMPOSITE && filterKind != FILTER_SMAA_NEIGHBORHOOD)) return result;
		var inputs = filter.getTextureInputs();
		if (inputs == null || inputs.length == 0) return result;
		for (input in inputs)
		{
			if (input != null && input.texture != null)
			{
				result.push(input.texture);
				if (result.length >= 3) break;
			}
		}
		return result;
	}

	private function ensureKnownFilterPipelineResources():Void
	{
		ensureQuadPipelineResources();
		if (filterDescriptorSetLayout == null)
		{
			filterDescriptorSetLayout = vkDevice.createDescriptorSetLayout([
				new VKDescriptorSetLayoutBinding(0, VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK.SHADER_STAGE_FRAGMENT_BIT),
				new VKDescriptorSetLayoutBinding(1, VK.DESCRIPTOR_TYPE_UNIFORM_BUFFER, VK.SHADER_STAGE_FRAGMENT_BIT),
				new VKDescriptorSetLayoutBinding(2, VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK.SHADER_STAGE_FRAGMENT_BIT),
				new VKDescriptorSetLayoutBinding(3, VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK.SHADER_STAGE_FRAGMENT_BIT),
				new VKDescriptorSetLayoutBinding(4, VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK.SHADER_STAGE_FRAGMENT_BIT)
			]);
		}
		if (filterDescriptorPool == null)
		{
			filterDescriptorPool = vkDevice.createDescriptorPool(FILTER_DESCRIPTOR_SET_CAPACITY, [
				new VKDescriptorPoolSize(VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, 2048),
				new VKDescriptorPoolSize(VK.DESCRIPTOR_TYPE_UNIFORM_BUFFER, FILTER_DESCRIPTOR_SET_CAPACITY)
			]);
		}
		if (filterPipelineLayout == null)
		{
			filterPipelineLayout = vkDevice.createPipelineLayout([filterDescriptorSetLayout]);
		}
		if (filterUniformRingBuffer == null)
		{
			filterUniformRingStride = alignedUniformStride(FILTER_UNIFORM_BYTES);
			var capacityBytes = filterUniformRingStride * FILTER_DESCRIPTOR_SET_CAPACITY;
			filterUniformRingBuffer = vkDevice.createUniformBuffer(Int64.ofInt(capacityBytes),
				VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT);
			if (filterUniformRingBuffer != null)
			{
				if (!filterUniformRingBuffer.map(Int64.ofInt(0), Int64.ofInt(capacityBytes)))
				{
					throw new RenderError("Graphaxe Vulkan failed mapping filter uniform ring: " + VK.getLastError());
				}
				filterUniformRingBytes = Bytes.alloc(capacityBytes);
			}
		}
		if (filterDescriptorSetLayout == null || filterDescriptorPool == null || filterPipelineLayout == null || filterUniformRingBuffer == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating known-filter pipeline resources: " + VK.getLastError());
		}
	}

	private function getKnownFilterPipeline(filterKind:String, blendMode:BlendMode):VKPipeline
	{
		ensureKnownFilterPipelineResources();
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		var key = filterKind + ":" + pipelineStateKey(resolvedBlendMode);
		var pipeline = filterPipelines.get(key);
		if (pipeline != null)
		{
			return pipeline;
		}

		var info = new VKGraphicsPipelineInfo();
		configureRenderPassSampleInfo(info);
		info.cullMode = VK.CULL_MODE_NONE;
		info.vertexBindings.push(new VKVertexBinding(0, QUAD_VERTEX_STRIDE_BYTES, VK.VERTEX_INPUT_RATE_VERTEX));
		info.vertexAttributes.push(new VKVertexAttribute(0, 0, VK.FORMAT_R32G32_SFLOAT, 0));
		info.vertexAttributes.push(new VKVertexAttribute(1, 0, VK.FORMAT_R32G32_SFLOAT, 8));
		info.vertexAttributes.push(new VKVertexAttribute(2, 0, VK.FORMAT_R32G32B32A32_SFLOAT, 16));
		configureBlendInfo(info, resolvedBlendMode);
		configureStencilInfo(info);

		pipeline = vkDevice.createGraphicsPipeline(currentPassRenderPass, filterPipelineLayout, quadVertexShader, getKnownFilterFragmentShader(filterKind),
			info);
		if (pipeline == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating the `" + filterKind + "` filter pipeline for blend mode `" + resolvedBlendMode + "`: "
				+ VK.getLastError());
		}
		filterPipelines.set(key, pipeline);
		return pipeline;
	}

	private function getKnownFilterFragmentShader(filterKind:String):VKShaderModule
	{
		var shader = filterFragmentShaders.get(filterKind);
		if (shader != null)
		{
			return shader;
		}

		var shaderBytes:Bytes = null;
		if (filterKind == FILTER_BLUR_PASS)
		{
			shaderBytes = VulkanShaderAssets.getFilterBlurPassFragment();
		}
		else if (filterKind == FILTER_SINGLE_PASS_BLUR)
		{
			shaderBytes = VulkanShaderAssets.getFilterSinglePassBlurFragment();
		}
		else if (filterKind == FILTER_COMPOSITE)
		{
			shaderBytes = VulkanShaderAssets.getFilterCompositeFragment();
		}
		else if (filterKind == FILTER_GLOW_COMPOSITE)
		{
			shaderBytes = VulkanShaderAssets.getFilterGlowCompositeFragment();
		}
		else if (filterKind == FILTER_SINGLE_PASS_GLOW)
		{
			shaderBytes = VulkanShaderAssets.getFilterSinglePassGlowFragment();
		}
		else if (filterKind == FILTER_SMAA_BLEND)
		{
			shaderBytes = VulkanShaderAssets.getFilterSmaaBlendFragment();
		}
		else if (filterKind == FILTER_SMAA_EDGE)
		{
			shaderBytes = VulkanShaderAssets.getFilterSmaaEdgeFragment();
		}
		else if (filterKind == FILTER_SMAA_NEIGHBORHOOD)
		{
			shaderBytes = VulkanShaderAssets.getFilterSmaaNeighborhoodFragment();
		}
		else if (filterKind == FILTER_SHOWCASE_GODRAY)
		{
			shaderBytes = VulkanShaderAssets.getFilterShowcaseGodRayFragment();
		}
		else if (filterKind == FILTER_SHOWCASE_GRAVITY)
		{
			shaderBytes = VulkanShaderAssets.getFilterShowcaseGravityFragment();
		}
		else if (filterKind == FILTER_SHOWCASE_SHOCKWAVE)
		{
			shaderBytes = VulkanShaderAssets.getFilterShowcaseShockwaveFragment();
		}
		else if (filterKind == FILTER_SHOWCASE_WAVE)
		{
			shaderBytes = VulkanShaderAssets.getFilterShowcaseWaveFragment();
		}
		if (shaderBytes == null)
		{
			throw new RenderError("Graphaxe Vulkan does not have a SPIR-V shader for filter kind `" + filterKind + "`.");
		}
		shader = vkDevice.createShaderModule(shaderBytes);
		if (shader == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating the `" + filterKind + "` filter shader module: " + VK.getLastError());
		}
		filterFragmentShaders.set(filterKind, shader);
		return shader;
	}

	private function acquireKnownFilterDescriptorSet(resource:VulkanTextureResource, samplerState:SamplerState, filter:FragmentFilter, filterKind:String,
			texture:Texture, inputTextures:Array<Texture>):VKDescriptorSet
	{
		ensureKnownFilterPipelineResources();
		var slot = filterDescriptorCursor++;
		while (filterDescriptorSets.length <= slot)
		{
			var descriptorSet = filterDescriptorPool.allocate(filterDescriptorSetLayout);
			if (descriptorSet == null)
			{
				return null;
			}
			filterDescriptorSets.push(descriptorSet);
		}

		var samplerKeyValue = samplerKey(samplerState);
		if (!resource.hasSampler(samplerKeyValue))
		{
			var sampler = createSampler(samplerState);
			if (sampler == null)
			{
				throw new RenderError("Graphaxe Vulkan failed creating a `" + filterKind + "` filter sampler: " + VK.getLastError());
			}
			resource.setSampler(samplerKeyValue, sampler);
		}

		var set = filterDescriptorSets[slot];
		var sampler = resource.getSampler(samplerKeyValue);
		var inputResources:Array<VulkanTextureResource> = [];
		var inputSamplers:Array<VKSampler> = [];
		for (index in 0...3)
		{
			var inputTexture = inputTextures != null && index < inputTextures.length ? inputTextures[index] : null;
			if (inputTexture == null)
			{
				inputResources.push(resource);
				inputSamplers.push(sampler);
				continue;
			}

			var inputHandle = prepareTexture(inputTexture);
			if (inputHandle == null || inputHandle.native == null)
			{
				throw new RenderError("Graphaxe Vulkan failed preparing a secondary `" + filterKind + "` filter texture.");
			}
			var inputResource:VulkanTextureResource = cast inputHandle.native;
			if (!inputResource.hasSampler(samplerKeyValue))
			{
				var inputSampler = createSampler(samplerState);
				if (inputSampler == null)
				{
					throw new RenderError("Graphaxe Vulkan failed creating a secondary `" + filterKind + "` filter sampler: " + VK.getLastError());
				}
				inputResource.setSampler(samplerKeyValue, inputSampler);
			}
			inputResources.push(inputResource);
			inputSamplers.push(inputResource.getSampler(samplerKeyValue));
		}
		var uniformOffset = slot * filterUniformRingStride;
		writeKnownFilterUniformBytes(filterUniformRingBytes, uniformOffset, filter, filterKind, texture, inputTextures);
		var uniformEnd = uniformOffset + FILTER_UNIFORM_BYTES;
		if (uniformEnd > filterUniformRingDirtyBytes) filterUniformRingDirtyBytes = uniformEnd;
		if (!set.updateImage(0, resource.imageView, sampler)
			|| !set.updateBuffer(1, filterUniformRingBuffer, FILTER_UNIFORM_BYTES, uniformOffset)
			|| !set.updateImage(2, inputResources[0].imageView, inputSamplers[0])
			|| !set.updateImage(3, inputResources[1].imageView, inputSamplers[1])
			|| !set.updateImage(4, inputResources[2].imageView, inputSamplers[2]))
		{
			throw new RenderError("Graphaxe Vulkan failed updating a `" + filterKind + "` filter descriptor set: " + VK.getLastError());
		}
		return set;
	}

	private function writeKnownFilterUniformBytes(bytes:Bytes, baseOffset:Int, filter:FragmentFilter, filterKind:String, texture:Texture,
			inputTextures:Array<Texture>):Void
	{
		var uniforms = filter != null ? filter.getUniforms() : null;
		bytes.setFloat(baseOffset, texture != null && texture.data != null && texture.data.premultipliedAlpha ? 1.0 : 0.0);
		bytes.setFloat(baseOffset + 4, currentMaskDrawMode ? 1.0 : 0.0);
		bytes.setFloat(baseOffset + 8, filterInputTexturePma(inputTextures, 0));
		bytes.setFloat(baseOffset + 12, filterInputTexturePma(inputTextures, 1));
		bytes.setFloat(baseOffset + 16, filterInputTexturePma(inputTextures, 2));
		if (filterKind == FILTER_BLUR_PASS)
		{
			bytes.setFloat(baseOffset + 16, filterUniformValue(uniforms, "u_offset1", 0, 0.0));
			bytes.setFloat(baseOffset + 20, filterUniformValue(uniforms, "u_offset1", 1, 0.0));
			bytes.setFloat(baseOffset + 24, filterUniformValue(uniforms, "u_offset2", 0, 0.0));
			bytes.setFloat(baseOffset + 28, filterUniformValue(uniforms, "u_offset2", 1, 0.0));
			bytes.setFloat(baseOffset + 32, filterUniformValue(uniforms, "u_weights", 0, 1.0));
			bytes.setFloat(baseOffset + 36, filterUniformValue(uniforms, "u_weights", 1, 0.0));
			bytes.setFloat(baseOffset + 40, filterUniformValue(uniforms, "u_weights", 2, 0.0));
		}
		else if (filterKind == FILTER_SINGLE_PASS_BLUR)
		{
			bytes.setFloat(baseOffset + 16, filterUniformValue(uniforms, "u_texelStep", 0, 0.0));
			bytes.setFloat(baseOffset + 20, filterUniformValue(uniforms, "u_texelStep", 1, 0.0));
		}
		else if (filterKind == FILTER_SINGLE_PASS_GLOW)
		{
			bytes.setFloat(baseOffset + 16, filterUniformValue(uniforms, "u_texelStep", 0, 0.0));
			bytes.setFloat(baseOffset + 20, filterUniformValue(uniforms, "u_texelStep", 1, 0.0));
			writeKnownFilterGlowUniforms(bytes, baseOffset, uniforms);
		}
		else if (filterKind == FILTER_GLOW_COMPOSITE)
		{
			writeKnownFilterGlowUniforms(bytes, baseOffset, uniforms);
		}
		else if (filterKind == FILTER_COMPOSITE)
		{
			writeKnownFilterCompositeUniforms(bytes, baseOffset, uniforms);
		}
		else if (filterKind == FILTER_SMAA_BLEND)
		{
			writeKnownFilterSmaaUniforms(bytes, baseOffset, uniforms, true);
		}
		else if (filterKind == FILTER_SMAA_EDGE || filterKind == FILTER_SMAA_NEIGHBORHOOD)
		{
			writeKnownFilterSmaaUniforms(bytes, baseOffset, uniforms, false);
		}
		else if (filterKind == FILTER_SHOWCASE_GODRAY)
		{
			bytes.setFloat(baseOffset + 16, filterUniformValue(uniforms, "u_center", 0, 0.5));
			bytes.setFloat(baseOffset + 20, filterUniformValue(uniforms, "u_center", 1, 0.5));
			bytes.setFloat(baseOffset + 24, filterUniformValue(uniforms, "u_time", 0, 0.0));
			bytes.setFloat(baseOffset + 28, filterUniformValue(uniforms, "u_strength", 0, 1.0));
		}
		else if (filterKind == FILTER_SHOWCASE_GRAVITY)
		{
			bytes.setFloat(baseOffset + 16, filterUniformValue(uniforms, "u_center", 0, 0.5));
			bytes.setFloat(baseOffset + 20, filterUniformValue(uniforms, "u_center", 1, 0.5));
			bytes.setFloat(baseOffset + 24, filterUniformValue(uniforms, "u_time", 0, 0.0));
			bytes.setFloat(baseOffset + 28, filterUniformValue(uniforms, "u_radius", 0, 0.38));
			bytes.setFloat(baseOffset + 32, filterUniformValue(uniforms, "u_strength", 0, 1.0));
		}
		else if (filterKind == FILTER_SHOWCASE_SHOCKWAVE)
		{
			bytes.setFloat(baseOffset + 16, filterUniformValue(uniforms, "u_center", 0, 0.5));
			bytes.setFloat(baseOffset + 20, filterUniformValue(uniforms, "u_center", 1, 0.5));
			bytes.setFloat(baseOffset + 24, filterUniformValue(uniforms, "u_radius", 0, 0.0));
			bytes.setFloat(baseOffset + 28, filterUniformValue(uniforms, "u_width", 0, 0.12));
			bytes.setFloat(baseOffset + 32, filterUniformValue(uniforms, "u_strength", 0, 0.0));
		}
		else if (filterKind == FILTER_SHOWCASE_WAVE)
		{
			bytes.setFloat(baseOffset + 16, filterUniformValue(uniforms, "u_time", 0, 0.0));
			bytes.setFloat(baseOffset + 20, filterUniformValue(uniforms, "u_strength", 0, 1.0));
		}
	}

	private static function writeKnownFilterGlowUniforms(bytes:Bytes, baseOffset:Int, uniforms:Array<FilterUniform>):Void
	{
		bytes.setFloat(baseOffset + 32, filterUniformValue(uniforms, "u_glowColor", 0, 1.0));
		bytes.setFloat(baseOffset + 36, filterUniformValue(uniforms, "u_glowColor", 1, 1.0));
		bytes.setFloat(baseOffset + 40, filterUniformValue(uniforms, "u_glowColor", 2, 1.0));
		bytes.setFloat(baseOffset + 44, filterUniformValue(uniforms, "u_glowColor", 3, 1.0));
		bytes.setFloat(baseOffset + 48, filterUniformValue(uniforms, "u_glowStrength", 0, 1.0));
	}

	private static function writeKnownFilterCompositeUniforms(bytes:Bytes, baseOffset:Int, uniforms:Array<FilterUniform>):Void
	{
		for (index in 0...4)
		{
			bytes.setFloat(baseOffset + 32 + index * 4, filterUniformValue(uniforms, "u_baseUvRect", index, index < 2 ? 0.0 : 1.0));
		}

		for (layer in 0...4)
		{
			var offset = baseOffset + 48 + layer * 64;
			bytes.setFloat(offset, filterUniformValue(uniforms, "u_layer" + layer + "Offset", 0, 0.0));
			bytes.setFloat(offset + 4, filterUniformValue(uniforms, "u_layer" + layer + "Offset", 1, 0.0));
			bytes.setFloat(offset + 8, filterUniformValue(uniforms, "u_layer" + layer + "Flags", 1, 0.0));
			bytes.setFloat(offset + 12, filterUniformValue(uniforms, "u_layer" + layer + "Flags", 0, layer == 0 ? 1.0 : 0.0));
			bytes.setFloat(offset + 16, filterUniformValue(uniforms, "u_layer" + layer + "Color", 0, 1.0));
			bytes.setFloat(offset + 20, filterUniformValue(uniforms, "u_layer" + layer + "Color", 1, 1.0));
			bytes.setFloat(offset + 24, filterUniformValue(uniforms, "u_layer" + layer + "Color", 2, 1.0));
			bytes.setFloat(offset + 28, filterUniformValue(uniforms, "u_layer" + layer + "Color", 3, 1.0));
			bytes.setFloat(offset + 32, filterUniformValue(uniforms, "u_layer" + layer + "UvRect", 0, 0.0));
			bytes.setFloat(offset + 36, filterUniformValue(uniforms, "u_layer" + layer + "UvRect", 1, 0.0));
			bytes.setFloat(offset + 40, filterUniformValue(uniforms, "u_layer" + layer + "UvRect", 2, 1.0));
			bytes.setFloat(offset + 44, filterUniformValue(uniforms, "u_layer" + layer + "UvRect", 3, 1.0));
			bytes.setFloat(offset + 48, filterUniformValue(uniforms, "u_layer" + layer + "Flags", 2, 0.0));
			bytes.setFloat(offset + 52, filterUniformValue(uniforms, "u_layer" + layer + "Flags", 3, 0.0));
		}
	}

	private static function writeKnownFilterSmaaUniforms(bytes:Bytes, baseOffset:Int, uniforms:Array<FilterUniform>, includeSearch:Bool):Void
	{
		bytes.setFloat(baseOffset + 16, filterUniformValue(uniforms, "u_texelStep", 0, 0.0));
		bytes.setFloat(baseOffset + 20, filterUniformValue(uniforms, "u_texelStep", 1, 0.0));
		if (includeSearch)
		{
			bytes.setFloat(baseOffset + 24, filterUniformValue(uniforms, "u_searchThreshold", 0, 0.05));
			bytes.setFloat(baseOffset + 28, filterUniformValue(uniforms, "u_spanScale", 0, 0.65));
			bytes.setFloat(baseOffset + 32, filterUniformValue(uniforms, "u_maxSearchSteps", 0, 8.0));
		}
		else
		{
			bytes.setFloat(baseOffset + 24, filterUniformValue(uniforms, "u_edgeThreshold", 0, 0.10));
			bytes.setFloat(baseOffset + 28, filterUniformValue(uniforms, "u_localContrastFactor", 0, 2.0));
		}
	}

	private static function filterInputTexturePma(inputTextures:Array<Texture>, index:Int):Float
	{
		if (inputTextures == null || index < 0 || index >= inputTextures.length) return 0.0;
		var texture = inputTextures[index];
		return texture != null && texture.data != null && texture.data.premultipliedAlpha ? 1.0 : 0.0;
	}

	private function ensureSdfPipelineResources():Void
	{
		ensureQuadPipelineResources();
		if (sdfDescriptorSetLayout == null)
		{
			sdfDescriptorSetLayout = vkDevice.createDescriptorSetLayout([
				new VKDescriptorSetLayoutBinding(0, VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK.SHADER_STAGE_FRAGMENT_BIT),
				new VKDescriptorSetLayoutBinding(1, VK.DESCRIPTOR_TYPE_UNIFORM_BUFFER, VK.SHADER_STAGE_FRAGMENT_BIT)
			]);
		}
		if (sdfDescriptorPool == null)
		{
			sdfDescriptorPool = vkDevice.createDescriptorPool(512, [
				new VKDescriptorPoolSize(VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, 512),
				new VKDescriptorPoolSize(VK.DESCRIPTOR_TYPE_UNIFORM_BUFFER, 512)
			]);
		}
		if (sdfPipelineLayout == null)
		{
			sdfPipelineLayout = vkDevice.createPipelineLayout([sdfDescriptorSetLayout]);
		}
		if (sdfFragmentShader == null)
		{
			sdfFragmentShader = vkDevice.createShaderModule(VulkanShaderAssets.getSdfFragment());
		}
		if (sdfDescriptorSetLayout == null || sdfDescriptorPool == null || sdfPipelineLayout == null || sdfFragmentShader == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating SDF pipeline resources: " + VK.getLastError());
		}
	}

	private function getSdfPipeline(blendMode:BlendMode):VKPipeline
	{
		ensureSdfPipelineResources();
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		var key = pipelineStateKey(resolvedBlendMode);
		var pipeline = sdfPipelines.get(key);
		if (pipeline != null)
		{
			return pipeline;
		}

		var info = new VKGraphicsPipelineInfo();
		configureRenderPassSampleInfo(info);
		info.cullMode = VK.CULL_MODE_NONE;
		info.vertexBindings.push(new VKVertexBinding(0, QUAD_VERTEX_STRIDE_BYTES, VK.VERTEX_INPUT_RATE_VERTEX));
		info.vertexAttributes.push(new VKVertexAttribute(0, 0, VK.FORMAT_R32G32_SFLOAT, 0));
		info.vertexAttributes.push(new VKVertexAttribute(1, 0, VK.FORMAT_R32G32_SFLOAT, 8));
		info.vertexAttributes.push(new VKVertexAttribute(2, 0, VK.FORMAT_R32G32B32A32_SFLOAT, 16));
		configureBlendInfo(info, resolvedBlendMode);
		configureStencilInfo(info);

		pipeline = vkDevice.createGraphicsPipeline(currentPassRenderPass, sdfPipelineLayout, quadVertexShader, sdfFragmentShader, info);
		if (pipeline == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating the SDF pipeline for blend mode `" + resolvedBlendMode + "`: " + VK.getLastError());
		}
		sdfPipelines.set(key, pipeline);
		return pipeline;
	}

	private function ensureSdfTextureArrayPipelineResources():Void
	{
		ensureTextureArrayPipelineResources();
		if (sdfTextureArrayDescriptorSetLayout == null)
		{
			sdfTextureArrayDescriptorSetLayout = vkDevice.createDescriptorSetLayout([
				new VKDescriptorSetLayoutBinding(0, VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK.SHADER_STAGE_FRAGMENT_BIT),
				new VKDescriptorSetLayoutBinding(1, VK.DESCRIPTOR_TYPE_UNIFORM_BUFFER, VK.SHADER_STAGE_FRAGMENT_BIT)
			]);
		}
		if (sdfTextureArrayDescriptorPool == null)
		{
			sdfTextureArrayDescriptorPool = vkDevice.createDescriptorPool(MULTI_SAMPLER_DESCRIPTOR_SET_CAPACITY, [
				new VKDescriptorPoolSize(VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, MULTI_SAMPLER_DESCRIPTOR_SET_CAPACITY),
				new VKDescriptorPoolSize(VK.DESCRIPTOR_TYPE_UNIFORM_BUFFER, MULTI_SAMPLER_DESCRIPTOR_SET_CAPACITY)
			]);
		}
		if (sdfTextureArrayPipelineLayout == null)
		{
			sdfTextureArrayPipelineLayout = vkDevice.createPipelineLayout([sdfTextureArrayDescriptorSetLayout]);
		}
		if (sdfTextureArrayFragmentShader == null)
		{
			sdfTextureArrayFragmentShader = vkDevice.createShaderModule(VulkanShaderAssets.getSdfArrayFragment());
		}
		if (sdfTextureArrayDescriptorSetLayout == null || sdfTextureArrayDescriptorPool == null || sdfTextureArrayPipelineLayout == null
			|| sdfTextureArrayFragmentShader == null || multiSamplerVertexShader == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating SDF texture-array pipeline resources: " + VK.getLastError());
		}
	}

	private function getSdfTextureArrayPipeline(blendMode:BlendMode):VKPipeline
	{
		ensureSdfTextureArrayPipelineResources();
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		var key = pipelineStateKey(resolvedBlendMode);
		var pipeline = sdfTextureArrayPipelines.get(key);
		if (pipeline != null)
		{
			return pipeline;
		}

		var info = new VKGraphicsPipelineInfo();
		configureRenderPassSampleInfo(info);
		info.cullMode = VK.CULL_MODE_NONE;
		info.vertexBindings.push(new VKVertexBinding(0, MULTI_SAMPLER_VERTEX_STRIDE_BYTES, VK.VERTEX_INPUT_RATE_VERTEX));
		info.vertexAttributes.push(new VKVertexAttribute(0, 0, VK.FORMAT_R32G32_SFLOAT, 0));
		info.vertexAttributes.push(new VKVertexAttribute(1, 0, VK.FORMAT_R32G32_SFLOAT, 8));
		info.vertexAttributes.push(new VKVertexAttribute(2, 0, VK.FORMAT_R32G32B32A32_SFLOAT, 16));
		info.vertexAttributes.push(new VKVertexAttribute(3, 0, VK.FORMAT_R32_SFLOAT, 32));
		configureBlendInfo(info, resolvedBlendMode);
		configureStencilInfo(info);

		pipeline = vkDevice.createGraphicsPipeline(currentPassRenderPass, sdfTextureArrayPipelineLayout, multiSamplerVertexShader,
			sdfTextureArrayFragmentShader, info);
		if (pipeline == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating the SDF texture-array pipeline for blend mode `" + resolvedBlendMode + "`: "
				+ VK.getLastError());
		}
		sdfTextureArrayPipelines.set(key, pipeline);
		return pipeline;
	}

	private function acquireSdfTextureArrayDescriptorSet(resource:VulkanTextureArrayResource, samplerState:SamplerState, material:SDFMaterial,
			materialScale:Float, family:TextureArrayFamily):VKDescriptorSet
	{
		ensureSdfTextureArrayPipelineResources();
		if (resource == null) return null;

		var samplerKeyValue = samplerKey(samplerState);
		if (!resource.hasSampler(samplerKeyValue))
		{
			var sampler = createArraySampler(samplerState);
			if (sampler == null)
			{
				throw new RenderError("Graphaxe Vulkan failed creating an SDF texture-array sampler: " + VK.getLastError());
			}
			resource.setSampler(samplerKeyValue, sampler);
		}

		var slot = sdfTextureArrayDescriptorCursor++;
		while (sdfTextureArrayDescriptorSets.length <= slot)
		{
			var descriptorSet = sdfTextureArrayDescriptorPool.allocate(sdfTextureArrayDescriptorSetLayout);
			var uniformBuffer = vkDevice.createUniformBuffer(Int64.ofInt(SDF_ARRAY_UNIFORM_BYTES),
				VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT);
			if (descriptorSet == null || uniformBuffer == null)
			{
				if (uniformBuffer != null) uniformBuffer.dispose(true);
				return null;
			}
			sdfTextureArrayDescriptorSets.push(descriptorSet);
			sdfTextureArrayUniformBuffers.push(uniformBuffer);
		}

		var set = sdfTextureArrayDescriptorSets[slot];
		var buffer = sdfTextureArrayUniformBuffers[slot];
		if (!buffer.upload(createSdfTextureArrayUniformBytes(material, materialScale, family))
			|| !set.updateImage(0, resource.imageView, resource.getSampler(samplerKeyValue))
			|| !set.updateBuffer(1, buffer, SDF_ARRAY_UNIFORM_BYTES))
		{
			throw new RenderError("Graphaxe Vulkan failed updating an SDF texture-array descriptor set: " + VK.getLastError());
		}
		return set;
	}

	private function ensureSdfMultiSamplerPipelineResources():Void
	{
		ensureMultiSamplerPipelineResources();
		if (sdfMultiSamplerDescriptorSetLayout == null)
		{
			var bindings:Array<VKDescriptorSetLayoutBinding> = [];
			for (binding in 0...VULKAN_BATCH_TEXTURE_SLOTS)
			{
				bindings.push(new VKDescriptorSetLayoutBinding(binding, VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK.SHADER_STAGE_FRAGMENT_BIT));
			}
			bindings.push(new VKDescriptorSetLayoutBinding(VULKAN_BATCH_TEXTURE_SLOTS, VK.DESCRIPTOR_TYPE_UNIFORM_BUFFER, VK.SHADER_STAGE_FRAGMENT_BIT));
			sdfMultiSamplerDescriptorSetLayout = vkDevice.createDescriptorSetLayout(bindings);
		}
		if (sdfMultiSamplerDescriptorPool == null)
		{
			sdfMultiSamplerDescriptorPool = vkDevice.createDescriptorPool(MULTI_SAMPLER_DESCRIPTOR_SET_CAPACITY, [
				new VKDescriptorPoolSize(VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, MULTI_SAMPLER_DESCRIPTOR_SET_CAPACITY * VULKAN_BATCH_TEXTURE_SLOTS),
				new VKDescriptorPoolSize(VK.DESCRIPTOR_TYPE_UNIFORM_BUFFER, MULTI_SAMPLER_DESCRIPTOR_SET_CAPACITY)
			]);
		}
		if (sdfMultiSamplerPipelineLayout == null)
		{
			sdfMultiSamplerPipelineLayout = vkDevice.createPipelineLayout([sdfMultiSamplerDescriptorSetLayout]);
		}
		if (sdfMultiSamplerFragmentShader == null)
		{
			sdfMultiSamplerFragmentShader = vkDevice.createShaderModule(VulkanShaderAssets.getSdfMultiFragment());
		}
		if (sdfMultiSamplerDescriptorSetLayout == null || sdfMultiSamplerDescriptorPool == null || sdfMultiSamplerPipelineLayout == null
			|| sdfMultiSamplerFragmentShader == null || multiSamplerVertexShader == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating SDF multi-sampler pipeline resources: " + VK.getLastError());
		}
	}

	private function getSdfMultiSamplerPipeline(blendMode:BlendMode):VKPipeline
	{
		ensureSdfMultiSamplerPipelineResources();
		var resolvedBlendMode = blendMode != null ? blendMode : BlendMode.NORMAL;
		var key = pipelineStateKey(resolvedBlendMode);
		var pipeline = sdfMultiSamplerPipelines.get(key);
		if (pipeline != null)
		{
			return pipeline;
		}

		var info = new VKGraphicsPipelineInfo();
		configureRenderPassSampleInfo(info);
		info.cullMode = VK.CULL_MODE_NONE;
		info.vertexBindings.push(new VKVertexBinding(0, MULTI_SAMPLER_VERTEX_STRIDE_BYTES, VK.VERTEX_INPUT_RATE_VERTEX));
		info.vertexAttributes.push(new VKVertexAttribute(0, 0, VK.FORMAT_R32G32_SFLOAT, 0));
		info.vertexAttributes.push(new VKVertexAttribute(1, 0, VK.FORMAT_R32G32_SFLOAT, 8));
		info.vertexAttributes.push(new VKVertexAttribute(2, 0, VK.FORMAT_R32G32B32A32_SFLOAT, 16));
		info.vertexAttributes.push(new VKVertexAttribute(3, 0, VK.FORMAT_R32_SFLOAT, 32));
		configureBlendInfo(info, resolvedBlendMode);
		configureStencilInfo(info);

		pipeline = vkDevice.createGraphicsPipeline(currentPassRenderPass, sdfMultiSamplerPipelineLayout, multiSamplerVertexShader, sdfMultiSamplerFragmentShader,
			info);
		if (pipeline == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating the SDF multi-sampler pipeline for blend mode `" + resolvedBlendMode + "`: "
				+ VK.getLastError());
		}
		sdfMultiSamplerPipelines.set(key, pipeline);
		return pipeline;
	}

	private function acquireSdfMultiSamplerDescriptorSet(textures:Array<Texture>, samplerState:SamplerState, material:SDFMaterial, materialScale:Float):VKDescriptorSet
	{
		ensureSdfMultiSamplerPipelineResources();
		var slot = sdfMultiSamplerDescriptorCursor++;
		while (sdfMultiSamplerDescriptorSets.length <= slot)
		{
			var descriptorSet = sdfMultiSamplerDescriptorPool.allocate(sdfMultiSamplerDescriptorSetLayout);
			var uniformBuffer = vkDevice.createUniformBuffer(Int64.ofInt(SDF_MULTI_UNIFORM_BYTES),
				VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT);
			if (descriptorSet == null || uniformBuffer == null)
			{
				if (uniformBuffer != null) uniformBuffer.dispose(true);
				return null;
			}
			sdfMultiSamplerDescriptorSets.push(descriptorSet);
			sdfMultiSamplerUniformBuffers.push(uniformBuffer);
		}

		var set = sdfMultiSamplerDescriptorSets[slot];
		var buffer = sdfMultiSamplerUniformBuffers[slot];
		var activeTextureCount = getMultiSamplerTextureCount(textures);
		for (binding in 0...VULKAN_BATCH_TEXTURE_SLOTS)
		{
			var texture = resolveMultiSamplerTexture(textures, binding < activeTextureCount ? binding : 0);
			var resource = prepareTextureResourceForSampler(texture, samplerState, "SDF multi-sampler mesh batch");
			if (resource == null || !set.updateImage(binding, resource.imageView, resource.getSampler(samplerKey(samplerState))))
			{
				throw new RenderError("Graphaxe Vulkan failed updating an SDF multi-sampler image descriptor: " + VK.getLastError());
			}
		}

		var referenceTexture = material != null && material.texture != null ? material.texture : resolveMultiSamplerTexture(textures, 0);
		if (!buffer.upload(createSdfMultiSamplerUniformBytes(material, materialScale, referenceTexture, textures))
			|| !set.updateBuffer(VULKAN_BATCH_TEXTURE_SLOTS, buffer, SDF_MULTI_UNIFORM_BYTES))
		{
			throw new RenderError("Graphaxe Vulkan failed updating an SDF multi-sampler uniform descriptor: " + VK.getLastError());
		}
		return set;
	}

	private function acquireSdfDescriptorSet(resource:VulkanTextureResource, samplerState:SamplerState, material:SDFMaterial, materialScale:Float,
			texture:Texture):VKDescriptorSet
	{
		ensureSdfPipelineResources();
		var slot = sdfDescriptorCursor++;
		while (sdfDescriptorSets.length <= slot)
		{
			var descriptorSet = sdfDescriptorPool.allocate(sdfDescriptorSetLayout);
			var uniformBuffer = vkDevice.createUniformBuffer(Int64.ofInt(SDF_UNIFORM_BYTES),
				VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT);
			if (descriptorSet == null || uniformBuffer == null)
			{
				if (uniformBuffer != null) uniformBuffer.dispose(true);
				return null;
			}
			sdfDescriptorSets.push(descriptorSet);
			sdfUniformBuffers.push(uniformBuffer);
		}

		var samplerKeyValue = samplerKey(samplerState);
		if (!resource.hasSampler(samplerKeyValue))
		{
			var sampler = createSampler(samplerState);
			if (sampler == null)
			{
				throw new RenderError("Graphaxe Vulkan failed creating an SDF sampler: " + VK.getLastError());
			}
			resource.setSampler(samplerKeyValue, sampler);
		}

		var set = sdfDescriptorSets[slot];
		var buffer = sdfUniformBuffers[slot];
		var sampler = resource.getSampler(samplerKeyValue);
		if (!buffer.upload(createSdfUniformBytes(material, materialScale, texture))
			|| !set.updateImage(0, resource.imageView, sampler)
			|| !set.updateBuffer(1, buffer, SDF_UNIFORM_BYTES))
		{
			throw new RenderError("Graphaxe Vulkan failed updating an SDF descriptor set: " + VK.getLastError());
		}
		return set;
	}

	private function createSdfUniformBytes(material:SDFMaterial, materialScale:Float, referenceTexture:Texture):Bytes
	{
		var safeScale = materialScale > 0.0001 ? materialScale : 0.0001;
		var shadowOffsetU = 0.0;
		var shadowOffsetV = 0.0;
		if (referenceTexture != null && referenceTexture.nativeWidth > 0 && referenceTexture.nativeHeight > 0)
		{
			shadowOffsetU = material.shadowOffsetX * referenceTexture.scale / referenceTexture.nativeWidth;
			shadowOffsetV = material.shadowOffsetY * referenceTexture.scale / referenceTexture.nativeHeight;
		}

		var bytes = Bytes.alloc(SDF_UNIFORM_BYTES);
		bytes.setFloat(0, material.threshold);
		bytes.setFloat(4, material.softness);
		bytes.setFloat(8, safeScale);
		bytes.setFloat(12, material.alpha);
		bytes.setFloat(16, material.outerThreshold);
		bytes.setFloat(20, material.outerAlphaStart);
		bytes.setFloat(24, material.outerAlphaEnd);
		bytes.setFloat(28, referenceTexture != null && referenceTexture.data != null && referenceTexture.data.premultipliedAlpha ? 1.0 : 0.0);
		bytes.setFloat(32, Color.getRed(material.outerColor) / 255.0);
		bytes.setFloat(36, Color.getGreen(material.outerColor) / 255.0);
		bytes.setFloat(40, Color.getBlue(material.outerColor) / 255.0);
		bytes.setFloat(44, shadowOffsetU);
		bytes.setFloat(48, shadowOffsetV);
		bytes.setFloat(52, sdfModeID(material.mode));
		bytes.setFloat(56, material.multiChannel ? 1.0 : 0.0);
		bytes.setFloat(60, currentMaskDrawMode ? 1.0 : 0.0);
		return bytes;
	}

	private function createSdfTextureArrayUniformBytes(material:SDFMaterial, materialScale:Float, family:TextureArrayFamily):Bytes
	{
		var referenceTexture = material != null ? material.texture : null;
		var base = createSdfUniformBytes(material, materialScale, referenceTexture);
		var bytes = Bytes.alloc(SDF_ARRAY_UNIFORM_BYTES);
		bytes.blit(0, base, 0, SDF_UNIFORM_BYTES);
		bytes.setFloat(28, family != null && family.premultipliedAlpha ? 1.0 : 0.0);
		bytes.setFloat(64, family != null ? family.layerCount : 1);
		bytes.setFloat(68, 0.0);
		bytes.setFloat(72, 0.0);
		bytes.setFloat(76, 0.0);
		return bytes;
	}

	private function createSdfMultiSamplerUniformBytes(material:SDFMaterial, materialScale:Float, referenceTexture:Texture, textures:Array<Texture>):Bytes
	{
		var base = createSdfUniformBytes(material, materialScale, referenceTexture);
		var bytes = Bytes.alloc(SDF_MULTI_UNIFORM_BYTES);
		bytes.blit(0, base, 0, SDF_UNIFORM_BYTES);
		var activeTextureCount = getMultiSamplerTextureCount(textures);
		for (slot in 0...VULKAN_BATCH_TEXTURE_SLOTS)
		{
			var texture = resolveMultiSamplerTexture(textures, slot < activeTextureCount ? slot : 0);
			bytes.setFloat(SDF_UNIFORM_BYTES + slot * 4, texturePmaValue(texture));
		}
		return bytes;
	}

	private function ensureShaderMaterialPipelineResources():Void
	{
		ensureQuadPipelineResources();
		if (shaderMaterialDescriptorSetLayout == null)
		{
			var bindings = [
				new VKDescriptorSetLayoutBinding(0, VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK.SHADER_STAGE_FRAGMENT_BIT),
				new VKDescriptorSetLayoutBinding(1, VK.DESCRIPTOR_TYPE_UNIFORM_BUFFER, VK.SHADER_STAGE_FRAGMENT_BIT)
			];
			for (index in 0...SHADER_MATERIAL_MAX_TEXTURE_INPUTS)
			{
				bindings.push(new VKDescriptorSetLayoutBinding(2 + index, VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK.SHADER_STAGE_FRAGMENT_BIT));
			}
			shaderMaterialDescriptorSetLayout = vkDevice.createDescriptorSetLayout(bindings);
		}
		if (shaderMaterialDescriptorPool == null)
		{
			shaderMaterialDescriptorPool = createShaderMaterialDescriptorPool();
		}
		if (shaderMaterialPipelineLayout == null)
		{
			shaderMaterialPipelineLayout = vkDevice.createPipelineLayout([shaderMaterialDescriptorSetLayout]);
		}
		if (shaderMaterialDescriptorSetLayout == null || shaderMaterialDescriptorPool == null || shaderMaterialPipelineLayout == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating ShaderMaterial pipeline resources: " + VK.getLastError());
		}
	}

	private function getShaderMaterialPipeline(material:ShaderMaterial, artifact:VulkanShaderArtifact, blendMode:BlendMode):VKPipeline
	{
		return getProgramPipeline(material != null && material.effect != null ? material.effect.programKey : "gx.rendering.ShaderMaterial.default", artifact,
			material != null ? material.getVertexFormat() : gx.rendering.VertexDataFormat.STANDARD, blendMode != null ? blendMode : BlendMode.NORMAL);
	}

	/** Of a shader material or a filter. */
	private function getProgramPipeline(programKey:String, artifact:VulkanShaderArtifact, vertexFormat:gx.rendering.VertexDataFormat,
			blendMode:BlendMode):VKPipeline
	{
		ensureShaderMaterialPipelineResources();
		var key = programKey + ":" + vertexFormat.signature + ":" + pipelineStateKey(blendMode);
		var pipeline = shaderMaterialPipelines.get(key);
		if (pipeline != null)
		{
			return pipeline;
		}

		var info = new VKGraphicsPipelineInfo();
		configureRenderPassSampleInfo(info);
		info.cullMode = VK.CULL_MODE_NONE;
		configureShaderMaterialVertexInput(info, vertexFormat);
		configureBlendInfo(info, blendMode);
		configureStencilInfo(info);

		pipeline = vkDevice.createGraphicsPipeline(currentPassRenderPass, shaderMaterialPipelineLayout,
			getShaderMaterialVertexShader(programKey, artifact),
			getShaderMaterialFragmentShader(programKey, artifact), info);
		if (pipeline == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating a pipeline for `" + programKey + "` with blend mode `" + blendMode + "`: "
				+ VK.getLastError());
		}
		shaderMaterialPipelines.set(key, pipeline);
		return pipeline;
	}

	private function configureShaderMaterialVertexInput(info:VKGraphicsPipelineInfo, format:gx.rendering.VertexDataFormat):Void
	{
		var resolvedFormat = format != null ? format : gx.rendering.VertexDataFormat.STANDARD;
		info.vertexBindings.push(new VKVertexBinding(0, resolvedFormat.stride * 4, VK.VERTEX_INPUT_RATE_VERTEX));
		var customLocation = 3;
		for (attribute in resolvedFormat.attributes)
		{
			if (attribute == null) continue;
			var location = shaderMaterialAttributeLocation(attribute, customLocation);
			if (!isStandardShaderMaterialAttribute(attribute)) customLocation++;
			info.vertexAttributes.push(new VKVertexAttribute(location, 0, shaderMaterialAttributeFormat(attribute), attribute.offset * 4));
		}
	}

	private static inline function isStandardShaderMaterialAttribute(attribute:VertexDataAttribute):Bool
	{
		return attribute.name == gx.rendering.VertexDataFormat.ATTRIBUTE_POSITION
			|| attribute.name == gx.rendering.VertexDataFormat.ATTRIBUTE_TEX_COORDS
			|| attribute.name == gx.rendering.VertexDataFormat.ATTRIBUTE_COLOR;
	}

	private static inline function shaderMaterialAttributeLocation(attribute:VertexDataAttribute, customLocation:Int):Int
	{
		return attribute.name == gx.rendering.VertexDataFormat.ATTRIBUTE_POSITION ? 0
			: (attribute.name == gx.rendering.VertexDataFormat.ATTRIBUTE_TEX_COORDS ? 1
				: (attribute.name == gx.rendering.VertexDataFormat.ATTRIBUTE_COLOR ? 2 : customLocation));
	}

	private static function shaderMaterialAttributeFormat(attribute:VertexDataAttribute):Int
	{
		return switch (attribute.size)
		{
			case 1: VK.FORMAT_R32_SFLOAT;
			case 2: VK.FORMAT_R32G32_SFLOAT;
			case 3: VK.FORMAT_R32G32B32_SFLOAT;
			case 4: VK.FORMAT_R32G32B32A32_SFLOAT;
			default: throw new RenderError("Graphaxe Vulkan ShaderMaterial attribute `" + attribute.name + "` has unsupported size " + attribute.size + ".");
		}
	}

	private function getShaderMaterialVertexShader(effectKey:String, artifact:VulkanShaderArtifact):VKShaderModule
	{
		if (artifact != null && artifact.vertexSpirv != null)
		{
			var key = effectKey + ":vertex";
			var shader = shaderMaterialFragmentShaders.get(key);
			if (shader != null)
			{
				return shader;
			}
			shader = vkDevice.createShaderModule(artifact.vertexSpirv);
			if (shader == null)
			{
				throw new RenderError("Graphaxe Vulkan failed creating ShaderMaterial vertex shader module `" + effectKey + "`: " + VK.getLastError());
			}
			shaderMaterialFragmentShaders.set(key, shader);
			return shader;
		}
		return quadVertexShader;
	}

	private function getShaderMaterialFragmentShader(effectKey:String, artifact:VulkanShaderArtifact):VKShaderModule
	{
		var shader = shaderMaterialFragmentShaders.get(effectKey);
		if (shader != null)
		{
			return shader;
		}
		if (artifact == null || artifact.fragmentSpirv == null)
		{
			throw new RenderError("Graphaxe Vulkan ShaderMaterial `" + effectKey + "` does not have a registered SPIR-V fragment artifact.");
		}
		shader = vkDevice.createShaderModule(artifact.fragmentSpirv);
		if (shader == null)
		{
			throw new RenderError("Graphaxe Vulkan failed creating ShaderMaterial shader module `" + effectKey + "`: " + VK.getLastError());
		}
		shaderMaterialFragmentShaders.set(effectKey, shader);
		return shader;
	}

	private function acquireShaderMaterialDescriptorSet(resource:VulkanTextureResource, samplerState:SamplerState, material:ShaderMaterial,
			artifact:VulkanShaderArtifact, primaryTexture:Texture):VKDescriptorSet
	{
		var inputs = [for (name in artifact.textureInputNames) {
			var input = findShaderMaterialTextureInput(material, name);
			input != null && input.texture != null ? input.texture : primaryTexture;
		}];
		return acquireProgramDescriptorSet(resource, samplerState, createShaderMaterialUniformBytes(material, artifact, primaryTexture), primaryTexture, inputs,
			new SamplerState());
	}

	/** For one draw of a shader material or a filter: its settings and its textures. */
	private function acquireProgramDescriptorSet(resource:VulkanTextureResource, samplerState:SamplerState, uniformBytes:Bytes, primaryTexture:Texture,
			inputs:Array<Texture>, inputSamplerState:SamplerState):VKDescriptorSet
	{
		ensureShaderMaterialPipelineResources();
		var slot = shaderMaterialDescriptorCursor++;
		while (shaderMaterialDescriptorSets.length <= slot)
		{
			// Each pool has room for so many
			if (shaderMaterialDescriptorSets.length > 0 && shaderMaterialDescriptorSets.length % SHADER_MATERIAL_SETS_A_POOL == 0)
			{
				shaderMaterialFullPools.push(shaderMaterialDescriptorPool);
				shaderMaterialDescriptorPool = createShaderMaterialDescriptorPool();
				if (shaderMaterialDescriptorPool == null) throw new RenderError("Graphaxe Vulkan failed creating a descriptor pool: " + VK.getLastError());
			}
			var descriptorSet = shaderMaterialDescriptorPool.allocate(shaderMaterialDescriptorSetLayout);
			var uniformBuffer = vkDevice.createUniformBuffer(Int64.ofInt(SHADER_MATERIAL_UNIFORM_BYTES),
				VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT);
			if (descriptorSet == null || uniformBuffer == null)
			{
				if (uniformBuffer != null) uniformBuffer.dispose(true);
				return null;
			}
			shaderMaterialDescriptorSets.push(descriptorSet);
			shaderMaterialUniformBuffers.push(uniformBuffer);
		}

		var set = shaderMaterialDescriptorSets[slot];
		var buffer = shaderMaterialUniformBuffers[slot];
		if (!buffer.upload(uniformBytes)
			|| !set.updateImage(0, resource.imageView, programSampler(resource, samplerState))
			|| !set.updateBuffer(1, buffer, SHADER_MATERIAL_UNIFORM_BYTES))
		{
			throw new RenderError("Graphaxe Vulkan failed updating the descriptors of a program: " + VK.getLastError());
		}
		for (index in 0...SHADER_MATERIAL_MAX_TEXTURE_INPUTS)
		{
			var inputHandle = prepareTexture(index < inputs.length ? inputs[index] : primaryTexture);
			if (inputHandle == null || inputHandle.native == null)
			{
				throw new RenderError("Graphaxe Vulkan failed preparing a texture input.");
			}
			var inputResource:VulkanTextureResource = cast inputHandle.native;
			if (!set.updateImage(2 + index, inputResource.imageView, programSampler(inputResource, inputSamplerState)))
			{
				throw new RenderError("Graphaxe Vulkan failed updating a texture input's descriptor: " + VK.getLastError());
			}
		}
		return set;
	}

	private function programSampler(resource:VulkanTextureResource, state:SamplerState):VKSampler
	{
		var key = samplerKey(state);
		if (!resource.hasSampler(key))
		{
			var sampler = createSampler(state);
			if (sampler == null) throw new RenderError("Graphaxe Vulkan failed creating a sampler: " + VK.getLastError());
			resource.setSampler(key, sampler);
		}
		return resource.getSampler(key);
	}

	private function createShaderMaterialDescriptorPool():VKDescriptorPool
	{
		return vkDevice.createDescriptorPool(SHADER_MATERIAL_SETS_A_POOL, [
			new VKDescriptorPoolSize(VK.DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, SHADER_MATERIAL_SETS_A_POOL * (1 + SHADER_MATERIAL_MAX_TEXTURE_INPUTS)),
			new VKDescriptorPoolSize(VK.DESCRIPTOR_TYPE_UNIFORM_BUFFER, SHADER_MATERIAL_SETS_A_POOL)
		]);
	}

	private function createShaderMaterialUniformBytes(material:ShaderMaterial, artifact:VulkanShaderArtifact, primaryTexture:Texture):Bytes
	{
		var bytes = Bytes.alloc(SHADER_MATERIAL_UNIFORM_BYTES);
		bytes.setFloat(0, primaryTexture != null && primaryTexture.data != null && primaryTexture.data.premultipliedAlpha ? 1.0 : 0.0);
		bytes.setFloat(4, material != null && material.usesPremultipliedVertexColor() ? 1.0 : 0.0);
		bytes.setFloat(8, currentMaskDrawMode ? 1.0 : 0.0);
		bytes.setFloat(12, 0.0);

		writeUniformLayout(bytes, artifact, schema ->
		{
			var uniform = findShaderMaterialUniform(material, schema.name);
			return uniform != null ? uniform.values : null;
		});
		return bytes;
	}

	/** What `valuesOf` gives for each uniform, or the layout's own values where it gives none. */
	private static function writeUniformLayout(bytes:Bytes, artifact:VulkanShaderArtifact, valuesOf:ShaderUniform->Array<Float>):Void
	{
		if (artifact == null || artifact.uniformLayout == null) return;
		var offset = 16;
		for (schema in artifact.uniformLayout)
		{
			if (schema == null) continue;
			offset = alignUniformOffset(offset, shaderUniformAlignment(schema.type));
			if (offset + shaderUniformSize(schema.type) > SHADER_MATERIAL_UNIFORM_BYTES)
			{
				throw new RenderError("Graphaxe Vulkan uniform block exceeds " + SHADER_MATERIAL_UNIFORM_BYTES + " bytes.");
			}
			var values = valuesOf(schema);
			writeShaderUniform(bytes, offset, schema.type, values != null ? values : schema.values);
			offset += shaderUniformSize(schema.type);
		}
	}

	private static function writeShaderUniform(bytes:Bytes, offset:Int, type:ShaderUniformType, values:Array<Float>):Void
	{
		switch (type)
		{
			case FLOAT1:
				bytes.setFloat(offset, shaderUniformValue(values, 0, 0.0));
			case FLOAT2:
				bytes.setFloat(offset, shaderUniformValue(values, 0, 0.0));
				bytes.setFloat(offset + 4, shaderUniformValue(values, 1, 0.0));
			case FLOAT4:
				for (index in 0...4)
				{
					bytes.setFloat(offset + index * 4, shaderUniformValue(values, index, index == 3 ? 1.0 : 0.0));
				}
			case MATRIX4:
				for (index in 0...16)
				{
					var identity = index % 5 == 0 ? 1.0 : 0.0;
					bytes.setFloat(offset + index * 4, shaderUniformValue(values, index, identity));
				}
		}
	}

	private static inline function shaderUniformValue(values:Array<Float>, index:Int, fallback:Float):Float
	{
		return values != null && index >= 0 && index < values.length ? values[index] : fallback;
	}

	private static inline function shaderUniformAlignment(type:ShaderUniformType):Int
	{
		return switch (type)
		{
			case FLOAT1: 4;
			case FLOAT2: 8;
			case FLOAT4, MATRIX4: 16;
		}
	}

	private static inline function shaderUniformSize(type:ShaderUniformType):Int
	{
		return switch (type)
		{
			case FLOAT1: 4;
			case FLOAT2: 8;
			case FLOAT4: 16;
			case MATRIX4: 64;
		}
	}

	private static inline function alignUniformOffset(offset:Int, alignment:Int):Int
	{
		var mask = alignment - 1;
		return (offset + mask) & ~mask;
	}

	private static function findShaderMaterialUniform(material:ShaderMaterial, name:String):ShaderUniform
	{
		if (material == null || material.uniforms == null || name == null) return null;
		for (uniform in material.uniforms)
		{
			if (uniform != null && uniform.name == name) return uniform;
		}
		return null;
	}

	private static function findShaderMaterialTextureInput(material:ShaderMaterial, name:String):ShaderTextureInput
	{
		if (material == null || material.textureInputs == null || name == null) return null;
		for (input in material.textureInputs)
		{
			if (input != null && input.name == name) return input;
		}
		return null;
	}

	private static function countShaderMaterialTextureInputs(material:ShaderMaterial, artifact:VulkanShaderArtifact):Int
	{
		if (artifact == null || artifact.textureInputNames == null) return 0;
		var count = 0;
		for (name in artifact.textureInputNames)
		{
			var input = findShaderMaterialTextureInput(material, name);
			if (input != null && input.texture != null) count++;
		}
		return count;
	}

	private static inline function sdfModeID(mode:String):Float
	{
		return mode == SDFMaterial.MODE_OUTLINE ? 1.0 : (mode == SDFMaterial.MODE_GLOW ? 2.0 : (mode == SDFMaterial.MODE_SHADOW ? 3.0 : 0.0));
	}

	private function configureBlendInfo(info:VKGraphicsPipelineInfo, mode:BlendMode):Void
	{
		switch (mode)
		{
			case BlendMode.NONE:
				info.blend = false;
			case BlendMode.ADD:
				applyUnifiedBlendInfo(info, VK.BLEND_FACTOR_ONE, VK.BLEND_FACTOR_ONE);
			case BlendMode.MULTIPLY:
				applyUnifiedBlendInfo(info, VK.BLEND_FACTOR_DST_COLOR, VK.BLEND_FACTOR_ONE_MINUS_SRC_ALPHA);
			case BlendMode.SCREEN:
				applyUnifiedBlendInfo(info, VK.BLEND_FACTOR_ONE, VK.BLEND_FACTOR_ONE_MINUS_SRC_COLOR);
			case BlendMode.ERASE:
				applyUnifiedBlendInfo(info, VK.BLEND_FACTOR_ZERO, VK.BLEND_FACTOR_ONE_MINUS_SRC_ALPHA);
			case BlendMode.MASK:
				applyUnifiedBlendInfo(info, VK.BLEND_FACTOR_ZERO, VK.BLEND_FACTOR_SRC_ALPHA);
			case BlendMode.BELOW:
				applyUnifiedBlendInfo(info, VK.BLEND_FACTOR_ONE_MINUS_DST_ALPHA, VK.BLEND_FACTOR_DST_ALPHA);
			case BlendMode.SUBTRACT:
				applySeparateBlendInfo(info, VK.BLEND_FACTOR_ONE, VK.BLEND_FACTOR_ONE, VK.BLEND_FACTOR_ONE, VK.BLEND_FACTOR_ONE_MINUS_SRC_ALPHA,
					VK.BLEND_OP_REVERSE_SUBTRACT, VK.BLEND_OP_ADD);
			case BlendMode.LIGHTEN:
				applySeparateBlendInfo(info, VK.BLEND_FACTOR_ONE, VK.BLEND_FACTOR_ONE, VK.BLEND_FACTOR_ONE, VK.BLEND_FACTOR_ONE_MINUS_SRC_ALPHA,
					VK.BLEND_OP_MAX, VK.BLEND_OP_ADD);
			case BlendMode.DARKEN:
				applySeparateBlendInfo(info, VK.BLEND_FACTOR_ONE, VK.BLEND_FACTOR_ONE, VK.BLEND_FACTOR_ONE, VK.BLEND_FACTOR_ONE_MINUS_SRC_ALPHA,
					VK.BLEND_OP_MIN, VK.BLEND_OP_ADD);
			default:
				applyUnifiedBlendInfo(info, VK.BLEND_FACTOR_ONE, VK.BLEND_FACTOR_ONE_MINUS_SRC_ALPHA);
		}
	}

	private inline function applyUnifiedBlendInfo(info:VKGraphicsPipelineInfo, sourceFactor:Int, destinationFactor:Int,
			colorEquation:Int = VK.BLEND_OP_ADD, alphaEquation:Int = VK.BLEND_OP_ADD):Void
	{
		info.blend = true;
		info.srcColorBlendFactor = sourceFactor;
		info.dstColorBlendFactor = destinationFactor;
		info.srcAlphaBlendFactor = sourceFactor;
		info.dstAlphaBlendFactor = destinationFactor;
		info.colorBlendOp = colorEquation;
		info.alphaBlendOp = alphaEquation;
	}

	private inline function applySeparateBlendInfo(info:VKGraphicsPipelineInfo, sourceRGB:Int, destinationRGB:Int, sourceAlpha:Int, destinationAlpha:Int,
			colorEquation:Int = VK.BLEND_OP_ADD, alphaEquation:Int = VK.BLEND_OP_ADD):Void
	{
		info.blend = true;
		info.srcColorBlendFactor = sourceRGB;
		info.dstColorBlendFactor = destinationRGB;
		info.srcAlphaBlendFactor = sourceAlpha;
		info.dstAlphaBlendFactor = destinationAlpha;
		info.colorBlendOp = colorEquation;
		info.alphaBlendOp = alphaEquation;
	}

	private inline function pipelineStateKey(blendMode:BlendMode):String
	{
		return pipelineStateKeyPrefix() + ":" + Std.string(blendMode);
	}

	private inline function pipelineStateKeyPrefix():String
	{
		if (cachedPipelineStatePrefix != null
			&& cachedPipelineStateRenderPass == currentPassRenderPass
			&& cachedPipelineStateStencilMode == currentStencilMode
			&& cachedPipelineStateStencilReference == currentStencilReference
			&& cachedPipelineStateColorWriteMask == currentColorWriteMask
			&& cachedPipelineStateMaskDrawMode == currentMaskDrawMode)
		{
			return cachedPipelineStatePrefix;
		}

		cachedPipelineStateRenderPass = currentPassRenderPass;
		cachedPipelineStateStencilMode = currentStencilMode;
		cachedPipelineStateStencilReference = currentStencilReference;
		cachedPipelineStateColorWriteMask = currentColorWriteMask;
		cachedPipelineStateMaskDrawMode = currentMaskDrawMode;
		cachedPipelineStatePrefix = Std.string(currentPassRenderPass != null ? currentPassRenderPass.get() : null)
			+ ":" + currentStencilMode
			+ ":" + currentStencilReference
			+ ":" + currentColorWriteMask
			+ ":" + (currentMaskDrawMode ? 1 : 0);
		return cachedPipelineStatePrefix;
	}

	private inline function configureRenderPassSampleInfo(info:VKGraphicsPipelineInfo):Void
	{
		info.rasterizationSamples = currentPassRenderPass != null ? currentPassRenderPass.samples : VK.SAMPLE_COUNT_1_BIT;
	}

	private function configureStencilInfo(info:VKGraphicsPipelineInfo):Void
	{
		info.colorWriteMask = currentColorWriteMask;
		switch (currentStencilMode)
		{
			case STENCIL_MODE_TEST:
				configureStencilFaces(info, VK.COMPARE_OP_EQUAL, currentStencilReference, 0x00, VK.STENCIL_OP_KEEP);
			case STENCIL_MODE_INCREMENT:
				configureStencilFaces(info, VK.COMPARE_OP_EQUAL, currentStencilReference, 0xFF, VK.STENCIL_OP_INCREMENT_AND_CLAMP);
			case STENCIL_MODE_DECREMENT:
				configureStencilFaces(info, VK.COMPARE_OP_EQUAL, currentStencilReference, 0xFF, VK.STENCIL_OP_DECREMENT_AND_CLAMP);
			case STENCIL_MODE_REPLACE_ONE:
				configureStencilFaces(info, VK.COMPARE_OP_ALWAYS, 1, 0xFF, VK.STENCIL_OP_REPLACE);
			case STENCIL_MODE_CLEAR_ZERO:
				configureStencilFaces(info, VK.COMPARE_OP_ALWAYS, 0, 0xFF, VK.STENCIL_OP_REPLACE);
			default:
				info.stencilTest = false;
		}
	}

	private inline function configureStencilFaces(info:VKGraphicsPipelineInfo, compareOp:Int, reference:Int, writeMask:Int, passOp:Int):Void
	{
		info.stencilTest = true;
		info.frontCompareOp = compareOp;
		info.frontReference = reference;
		info.frontCompareMask = 0xFF;
		info.frontWriteMask = writeMask;
		info.frontFailOp = VK.STENCIL_OP_KEEP;
		info.frontDepthFailOp = VK.STENCIL_OP_KEEP;
		info.frontPassOp = passOp;
		info.backCompareOp = compareOp;
		info.backReference = reference;
		info.backCompareMask = 0xFF;
		info.backWriteMask = writeMask;
		info.backFailOp = VK.STENCIL_OP_KEEP;
		info.backDepthFailOp = VK.STENCIL_OP_KEEP;
		info.backPassOp = passOp;
	}

	private inline function depthStencilFormat():Int
	{
		return VK.FORMAT_D24_UNORM_S8_UINT;
	}

	private function createDepthStencilResource(width:Int, height:Int, sampleCount:Int = 1):VulkanDepthStencilResource
	{
		var format = depthStencilFormat();
		var image = vkDevice.createImage(width, height, format,
			VK.IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT | VK.IMAGE_USAGE_TRANSFER_DST_BIT, 1, 1, 1, VK.IMAGE_TYPE_2D, VK.IMAGE_TILING_OPTIMAL,
			sampleCount > 1 ? sampleCount : 1);
		if (image == null || image.allocateMemory(VK.MEMORY_PROPERTY_DEVICE_LOCAL_BIT) == null)
		{
			if (image != null) image.dispose(true);
			return null;
		}

		var imageView = image.createView(format, VK.IMAGE_ASPECT_DEPTH_BIT | VK.IMAGE_ASPECT_STENCIL_BIT);
		if (imageView == null)
		{
			image.dispose(true);
			return null;
		}

		return new VulkanDepthStencilResource(image, imageView, width, height, format, sampleCount);
	}

	private function ensureRenderTarget(target:RenderTarget):VulkanRenderTargetResource
	{
		if (target == null)
		{
			return null;
		}

		var sampleCount = resolveSupportedRenderTargetSamples(target.sampleCount);
		var resource:VulkanRenderTargetResource = cast target.__nativeHandle;
		if (resource != null && resource.matches(target.width, target.height, sampleCount))
		{
			bindRenderTargetTextureHandle(target, resource);
			return resource;
		}
		if (resource != null)
		{
			target.__nativeHandle = null;
			deferRenderTargetResourceDisposal(resource);
		}

		var image = vkDevice.createImage(target.width, target.height, VK.FORMAT_R8G8B8A8_UNORM,
			VK.IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK.IMAGE_USAGE_SAMPLED_BIT | VK.IMAGE_USAGE_TRANSFER_SRC_BIT | VK.IMAGE_USAGE_TRANSFER_DST_BIT);
		if (image == null || image.allocateMemory(VK.MEMORY_PROPERTY_DEVICE_LOCAL_BIT) == null)
		{
			return null;
		}

		var imageView = image.createView(VK.FORMAT_R8G8B8A8_UNORM);
		if (imageView == null)
		{
			image.dispose(true);
			return null;
		}

		var colorImage:VKImage = image;
		var colorImageView:VKImageView = imageView;
		if (sampleCount > 1)
		{
			colorImage = vkDevice.createImage(target.width, target.height, VK.FORMAT_R8G8B8A8_UNORM, VK.IMAGE_USAGE_COLOR_ATTACHMENT_BIT,
				1, 1, 1, VK.IMAGE_TYPE_2D, VK.IMAGE_TILING_OPTIMAL, sampleCount);
			if (colorImage == null || colorImage.allocateMemory(VK.MEMORY_PROPERTY_DEVICE_LOCAL_BIT) == null)
			{
				if (colorImage != null) colorImage.dispose(true);
				imageView.dispose();
				image.dispose(true);
				return null;
			}
			colorImageView = colorImage.createView(VK.FORMAT_R8G8B8A8_UNORM);
			if (colorImageView == null)
			{
				colorImage.dispose(true);
				imageView.dispose();
				image.dispose(true);
				return null;
			}
		}

		var depthStencilResource = createDepthStencilResource(target.width, target.height, sampleCount);
		if (depthStencilResource == null)
		{
			if (colorImageView != imageView) colorImageView.dispose();
			if (colorImage != image) colorImage.dispose(true);
			imageView.dispose();
			image.dispose(true);
			return null;
		}

		var framebufferAttachments = sampleCount > 1 ? [colorImageView, depthStencilResource.imageView, imageView] : [imageView, depthStencilResource.imageView];
		var framebuffer = vkDevice.createFramebuffer(getOffscreenClearRenderPass(sampleCount), framebufferAttachments, target.width, target.height);
		if (framebuffer == null)
		{
			depthStencilResource.dispose();
			if (colorImageView != imageView) colorImageView.dispose();
			if (colorImage != image) colorImage.dispose(true);
			imageView.dispose();
			image.dispose(true);
			return null;
		}

		resource = new VulkanRenderTargetResource(image, imageView, framebuffer, target.width, target.height, depthStencilResource, sampleCount,
			colorImage, colorImageView);
		target.__nativeHandle = resource;
		bindRenderTargetTextureHandle(target, resource);
		return resource;
	}

	private function bindRenderTargetTextureHandle(target:RenderTarget, resource:VulkanRenderTargetResource):Void
	{
		if (target == null || target.texture == null || target.texture.data == null || resource == null)
		{
			return;
		}

		var data = target.texture.data;
		var handle = textureHandles.get(data);
		if (handle == null || handle.native != resource.textureResource)
		{
			handle = new TextureHandle(resource.textureResource, data.width, data.height, false, true);
			handle.sourceRevision = data.__revision;
			textureHandles.set(data, handle);
		}
		data.__registerContext(this, handle);
	}

	private function disposeQuadPipeline():Void
	{
		if (batchIndexBuffer != null) batchIndexBuffer.dispose(true);
		batchIndexBuffer = null;
		batchIndexCapacityBytes = 0;
		batchIndexOffsetBytes = 0;
		batchIndexUploadBytes = null;
		batchIndexUploadDirtyBytes = 0;
		batchIndexWriteCursorBytes = 0;
		if (batchVertexBuffer != null) batchVertexBuffer.dispose(true);
		batchVertexBuffer = null;
		batchVertexCapacityBytes = 0;
		batchVertexOffsetBytes = 0;
		batchVertexUploadBytes = null;
		batchVertexUploadDirtyBytes = 0;
		batchVertexWriteCursorBytes = 0;
		if (particlePipelines != null)
		{
			for (pipeline in particlePipelines)
			{
				if (pipeline != null) pipeline.dispose();
			}
		}
		particlePipelines = new StringMap();
		if (particleMultiPipelines != null)
		{
			for (pipeline in particleMultiPipelines)
			{
				if (pipeline != null) pipeline.dispose();
			}
		}
		particleMultiPipelines = new StringMap();
		if (particleArrayPipelines != null)
		{
			for (pipeline in particleArrayPipelines)
			{
				if (pipeline != null) pipeline.dispose();
			}
		}
		particleArrayPipelines = new StringMap();
		if (particleUnitVertexBuffer != null) particleUnitVertexBuffer.dispose(true);
		particleUnitVertexBuffer = null;
		if (particleIndexBuffer != null) particleIndexBuffer.dispose(true);
		particleIndexBuffer = null;
		if (particleFragmentShader != null) particleFragmentShader.dispose();
		particleFragmentShader = null;
		if (particleMultiFragmentShader != null) particleMultiFragmentShader.dispose();
		particleMultiFragmentShader = null;
		if (particleMultiVertexShader != null) particleMultiVertexShader.dispose();
		particleMultiVertexShader = null;
		if (particleArrayFragmentShader != null) particleArrayFragmentShader.dispose();
		particleArrayFragmentShader = null;
		if (particleVertexShader != null) particleVertexShader.dispose();
		particleVertexShader = null;
		if (particlePipelineLayout != null) particlePipelineLayout.dispose();
		particlePipelineLayout = null;
		if (particleMultiPipelineLayout != null) particleMultiPipelineLayout.dispose();
		particleMultiPipelineLayout = null;
		if (particleArrayPipelineLayout != null) particleArrayPipelineLayout.dispose();
		particleArrayPipelineLayout = null;
		if (quadPipelines != null)
		{
			for (pipeline in quadPipelines)
			{
				if (pipeline != null) pipeline.dispose();
			}
		}
		quadPipelines = new StringMap();
		if (quadIndexBuffer != null) quadIndexBuffer.dispose(true);
		quadIndexBuffer = null;
		if (quadVertexBuffer != null) quadVertexBuffer.dispose(true);
		quadVertexBuffer = null;
		if (quadFragmentShader != null) quadFragmentShader.dispose();
		quadFragmentShader = null;
		if (quadMaskFragmentShader != null) quadMaskFragmentShader.dispose();
		quadMaskFragmentShader = null;
		if (quadVertexShader != null) quadVertexShader.dispose();
		quadVertexShader = null;
		if (quadPipelineLayout != null) quadPipelineLayout.dispose();
		quadPipelineLayout = null;
		if (descriptorPool != null) descriptorPool.dispose();
		descriptorPool = null;
		clearTextureDescriptorCaches();
		if (descriptorSetLayout != null) descriptorSetLayout.dispose();
		descriptorSetLayout = null;
		quadDescriptorSets = [];
		if (multiSamplerPipelines != null)
		{
			for (pipeline in multiSamplerPipelines)
			{
				if (pipeline != null) pipeline.dispose();
			}
		}
		multiSamplerPipelines = new StringMap();
		multiSamplerDescriptorSets = [];
		if (multiSamplerFragmentShader != null) multiSamplerFragmentShader.dispose();
		multiSamplerFragmentShader = null;
		if (multiSamplerVertexShader != null) multiSamplerVertexShader.dispose();
		multiSamplerVertexShader = null;
		if (multiSamplerPipelineLayout != null) multiSamplerPipelineLayout.dispose();
		multiSamplerPipelineLayout = null;
		if (multiSamplerDescriptorPool != null) multiSamplerDescriptorPool.dispose();
		multiSamplerDescriptorPool = null;
		if (multiSamplerDescriptorSetLayout != null) multiSamplerDescriptorSetLayout.dispose();
		multiSamplerDescriptorSetLayout = null;
		multiSamplerDescriptorCursor = 0;
		if (textureArrayPipelines != null)
		{
			for (pipeline in textureArrayPipelines)
			{
				if (pipeline != null) pipeline.dispose();
			}
		}
		textureArrayPipelines = new StringMap();
		textureArrayDescriptorSets = [];
		if (textureArrayFragmentShader != null) textureArrayFragmentShader.dispose();
		textureArrayFragmentShader = null;
		if (textureArrayPipelineLayout != null) textureArrayPipelineLayout.dispose();
		textureArrayPipelineLayout = null;
		if (textureArrayDescriptorPool != null) textureArrayDescriptorPool.dispose();
		textureArrayDescriptorPool = null;
		if (textureArrayDescriptorSetLayout != null) textureArrayDescriptorSetLayout.dispose();
		textureArrayDescriptorSetLayout = null;
		textureArrayDescriptorCursor = 0;
		if (colorMatrixPipelines != null)
		{
			for (pipeline in colorMatrixPipelines)
			{
				if (pipeline != null) pipeline.dispose();
			}
		}
		colorMatrixPipelines = new StringMap();
		for (buffer in colorMatrixUniformBuffers)
		{
			if (buffer != null) buffer.dispose(true);
		}
		colorMatrixUniformBuffers = [];
		if (colorMatrixUniformRingBuffer != null) colorMatrixUniformRingBuffer.dispose(true);
		colorMatrixUniformRingBuffer = null;
		colorMatrixUniformRingBytes = null;
		colorMatrixUniformRingDirtyBytes = 0;
		colorMatrixUniformRingStride = 0;
		colorMatrixDescriptorSets = [];
		if (colorMatrixFragmentShader != null) colorMatrixFragmentShader.dispose();
		colorMatrixFragmentShader = null;
		if (colorMatrixMaskFragmentShader != null) colorMatrixMaskFragmentShader.dispose();
		colorMatrixMaskFragmentShader = null;
		if (colorMatrixPipelineLayout != null) colorMatrixPipelineLayout.dispose();
		colorMatrixPipelineLayout = null;
		if (colorMatrixDescriptorPool != null) colorMatrixDescriptorPool.dispose();
		colorMatrixDescriptorPool = null;
		if (colorMatrixDescriptorSetLayout != null) colorMatrixDescriptorSetLayout.dispose();
		colorMatrixDescriptorSetLayout = null;
		colorMatrixDescriptorCursor = 0;
		if (filterPipelines != null)
		{
			for (pipeline in filterPipelines)
			{
				if (pipeline != null) pipeline.dispose();
			}
		}
		filterPipelines = new StringMap();
		for (buffer in filterUniformBuffers)
		{
			if (buffer != null) buffer.dispose(true);
		}
		filterUniformBuffers = [];
		if (filterUniformRingBuffer != null) filterUniformRingBuffer.dispose(true);
		filterUniformRingBuffer = null;
		filterUniformRingBytes = null;
		filterUniformRingDirtyBytes = 0;
		filterUniformRingStride = 0;
		filterDescriptorSets = [];
		if (filterFragmentShaders != null)
		{
			for (shader in filterFragmentShaders)
			{
				if (shader != null) shader.dispose();
			}
		}
		filterFragmentShaders = new StringMap();
		if (filterPipelineLayout != null) filterPipelineLayout.dispose();
		filterPipelineLayout = null;
		if (filterDescriptorPool != null) filterDescriptorPool.dispose();
		filterDescriptorPool = null;
		if (filterDescriptorSetLayout != null) filterDescriptorSetLayout.dispose();
		filterDescriptorSetLayout = null;
		filterDescriptorCursor = 0;
		if (fxaaPipelines != null)
		{
			for (pipeline in fxaaPipelines)
			{
				if (pipeline != null) pipeline.dispose();
			}
		}
		fxaaPipelines = new StringMap();
		for (buffer in fxaaUniformBuffers)
		{
			if (buffer != null) buffer.dispose(true);
		}
		fxaaUniformBuffers = [];
		fxaaDescriptorSets = [];
		if (fxaaFragmentShader != null) fxaaFragmentShader.dispose();
		fxaaFragmentShader = null;
		if (fxaaPipelineLayout != null) fxaaPipelineLayout.dispose();
		fxaaPipelineLayout = null;
		if (fxaaDescriptorPool != null) fxaaDescriptorPool.dispose();
		fxaaDescriptorPool = null;
		if (fxaaDescriptorSetLayout != null) fxaaDescriptorSetLayout.dispose();
		fxaaDescriptorSetLayout = null;
		fxaaDescriptorCursor = 0;
		if (sdfPipelines != null)
		{
			for (pipeline in sdfPipelines)
			{
				if (pipeline != null) pipeline.dispose();
			}
		}
		sdfPipelines = new StringMap();
		for (buffer in sdfUniformBuffers)
		{
			if (buffer != null) buffer.dispose(true);
		}
		sdfUniformBuffers = [];
		sdfDescriptorSets = [];
		if (sdfFragmentShader != null) sdfFragmentShader.dispose();
		sdfFragmentShader = null;
		if (sdfPipelineLayout != null) sdfPipelineLayout.dispose();
		sdfPipelineLayout = null;
		if (sdfDescriptorPool != null) sdfDescriptorPool.dispose();
		sdfDescriptorPool = null;
		if (sdfDescriptorSetLayout != null) sdfDescriptorSetLayout.dispose();
		sdfDescriptorSetLayout = null;
		sdfDescriptorCursor = 0;
		if (sdfTextureArrayPipelines != null)
		{
			for (pipeline in sdfTextureArrayPipelines)
			{
				if (pipeline != null) pipeline.dispose();
			}
		}
		sdfTextureArrayPipelines = new StringMap();
		for (buffer in sdfTextureArrayUniformBuffers)
		{
			if (buffer != null) buffer.dispose(true);
		}
		sdfTextureArrayUniformBuffers = [];
		sdfTextureArrayDescriptorSets = [];
		if (sdfTextureArrayFragmentShader != null) sdfTextureArrayFragmentShader.dispose();
		sdfTextureArrayFragmentShader = null;
		if (sdfTextureArrayPipelineLayout != null) sdfTextureArrayPipelineLayout.dispose();
		sdfTextureArrayPipelineLayout = null;
		if (sdfTextureArrayDescriptorPool != null) sdfTextureArrayDescriptorPool.dispose();
		sdfTextureArrayDescriptorPool = null;
		if (sdfTextureArrayDescriptorSetLayout != null) sdfTextureArrayDescriptorSetLayout.dispose();
		sdfTextureArrayDescriptorSetLayout = null;
		sdfTextureArrayDescriptorCursor = 0;
		if (sdfMultiSamplerPipelines != null)
		{
			for (pipeline in sdfMultiSamplerPipelines)
			{
				if (pipeline != null) pipeline.dispose();
			}
		}
		sdfMultiSamplerPipelines = new StringMap();
		for (buffer in sdfMultiSamplerUniformBuffers)
		{
			if (buffer != null) buffer.dispose(true);
		}
		sdfMultiSamplerUniformBuffers = [];
		sdfMultiSamplerDescriptorSets = [];
		if (sdfMultiSamplerFragmentShader != null) sdfMultiSamplerFragmentShader.dispose();
		sdfMultiSamplerFragmentShader = null;
		if (sdfMultiSamplerPipelineLayout != null) sdfMultiSamplerPipelineLayout.dispose();
		sdfMultiSamplerPipelineLayout = null;
		if (sdfMultiSamplerDescriptorPool != null) sdfMultiSamplerDescriptorPool.dispose();
		sdfMultiSamplerDescriptorPool = null;
		if (sdfMultiSamplerDescriptorSetLayout != null) sdfMultiSamplerDescriptorSetLayout.dispose();
		sdfMultiSamplerDescriptorSetLayout = null;
		sdfMultiSamplerDescriptorCursor = 0;
		if (videoYuvPipelines != null)
		{
			for (pipeline in videoYuvPipelines)
			{
				if (pipeline != null) pipeline.dispose();
			}
		}
		videoYuvPipelines = new StringMap();
		videoYuvDescriptorSets = [];
		if (videoYuvFragmentShader != null) videoYuvFragmentShader.dispose();
		videoYuvFragmentShader = null;
		if (videoYuvPipelineLayout != null) videoYuvPipelineLayout.dispose();
		videoYuvPipelineLayout = null;
		if (videoYuvDescriptorPool != null) videoYuvDescriptorPool.dispose();
		videoYuvDescriptorPool = null;
		if (videoYuvDescriptorSetLayout != null) videoYuvDescriptorSetLayout.dispose();
		videoYuvDescriptorSetLayout = null;
		videoYuvDescriptorCursor = 0;
		if (shaderMaterialPipelines != null)
		{
			for (pipeline in shaderMaterialPipelines)
			{
				if (pipeline != null) pipeline.dispose();
			}
		}
		shaderMaterialPipelines = new StringMap();
		for (buffer in shaderMaterialUniformBuffers)
		{
			if (buffer != null) buffer.dispose(true);
		}
		shaderMaterialUniformBuffers = [];
		shaderMaterialDescriptorSets = [];
		if (shaderMaterialFragmentShaders != null)
		{
			for (shader in shaderMaterialFragmentShaders)
			{
				if (shader != null) shader.dispose();
			}
		}
		shaderMaterialFragmentShaders = new StringMap();
		if (shaderMaterialPipelineLayout != null) shaderMaterialPipelineLayout.dispose();
		shaderMaterialPipelineLayout = null;
		if (shaderMaterialDescriptorPool != null) shaderMaterialDescriptorPool.dispose();
		for (pool in shaderMaterialFullPools) pool.dispose();
		shaderMaterialFullPools = [];
		shaderMaterialDescriptorPool = null;
		if (shaderMaterialDescriptorSetLayout != null) shaderMaterialDescriptorSetLayout.dispose();
		shaderMaterialDescriptorSetLayout = null;
		shaderMaterialDescriptorCursor = 0;
	}

	private function createVideoPlaneResource(width:Int, height:Int, format:Int, pixels:Bytes, label:String):VulkanTextureResource
	{
		if (width <= 0 || height <= 0 || pixels == null || pixels.length <= 0) return null;

		var image = vkDevice.createImage(width, height, format, VK.IMAGE_USAGE_TRANSFER_DST_BIT | VK.IMAGE_USAGE_SAMPLED_BIT);
		if (image == null || image.allocateMemory(VK.MEMORY_PROPERTY_DEVICE_LOCAL_BIT) == null)
		{
			if (image != null) image.dispose(true);
			return null;
		}

		if (!uploadVideoPlaneBytes(image, width, height, pixels, VK.IMAGE_LAYOUT_UNDEFINED, label))
		{
			image.dispose(true);
			return null;
		}

		var imageView = image.createView(format);
		if (imageView == null)
		{
			image.dispose(true);
			return null;
		}

		return new VulkanTextureResource(image, imageView);
	}

	private function updateVideoPlaneResource(resource:VulkanTextureResource, width:Int, height:Int, pixels:Bytes, label:String):Bool
	{
		if (resource == null || resource.image == null || width <= 0 || height <= 0 || pixels == null || pixels.length <= 0) return false;
		return uploadVideoPlaneBytes(resource.image, width, height, pixels, VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, label);
	}

	private function uploadVideoPlaneBytes(image:VKImage, width:Int, height:Int, pixels:Bytes, oldLayout:Int, label:String):Bool
	{
		var staging = vkDevice.createStagingBuffer(Int64.ofInt(pixels.length), pixels);
		if (staging == null) return false;

		var success = false;
		if (frameActive && renderCommandBuffer != null)
		{
			var resumeRenderPass = currentPassRenderPass != null && currentFramebuffer != null;
			var savedRenderPass = currentPassRenderPass;
			var savedScissorEnabled = currentScissorEnabled;
			var savedScissorX = currentScissorX;
			var savedScissorY = currentScissorY;
			var savedScissorWidth = currentScissorWidth;
			var savedScissorHeight = currentScissorHeight;
			var savedMaskDrawMode = currentMaskDrawMode;
			var savedStencilReference = stencilReference;
			var savedStencilMode = currentStencilMode;
			var savedStencilPipelineReference = currentStencilReference;
			var savedColorWriteMask = currentColorWriteMask;
			if (resumeRenderPass)
			{
				endCurrentRenderPass();
				if (currentRenderTargetResource != null && savedRenderPass == getOffscreenClearRenderPass(currentRenderTargetResource.sampleCount))
				{
					currentPassRenderPass = getOffscreenLoadRenderPass(currentRenderTargetResource.sampleCount);
				}
				else if (currentRenderTargetResource == null && savedRenderPass == swapchainRenderPass)
				{
					currentPassRenderPass = swapchainLoadRenderPass;
				}
			}

			var sourceStage = oldLayout == VK.IMAGE_LAYOUT_UNDEFINED ? VK.PIPELINE_STAGE_TOP_OF_PIPE_BIT : VK.PIPELINE_STAGE_FRAGMENT_SHADER_BIT;
			var sourceAccess = oldLayout == VK.IMAGE_LAYOUT_UNDEFINED ? 0 : VK.ACCESS_SHADER_READ_BIT;
			success = renderCommandBuffer.pipelineBarrierImage(image, oldLayout, VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
				sourceStage, VK.PIPELINE_STAGE_TRANSFER_BIT, sourceAccess, VK.ACCESS_TRANSFER_WRITE_BIT, VK.IMAGE_ASPECT_COLOR_BIT)
				&& renderCommandBuffer.copyBufferToImage(staging, image, width, height)
				&& renderCommandBuffer.pipelineBarrierImage(image, VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,
					VK.PIPELINE_STAGE_TRANSFER_BIT, VK.PIPELINE_STAGE_FRAGMENT_SHADER_BIT, VK.ACCESS_TRANSFER_WRITE_BIT, VK.ACCESS_SHADER_READ_BIT,
					VK.IMAGE_ASPECT_COLOR_BIT);

			if (resumeRenderPass)
			{
				beginCurrentRenderPass(0x000000, 0.0, false);
				setScissorState(savedScissorEnabled, savedScissorX, savedScissorY, savedScissorWidth, savedScissorHeight);
				currentMaskDrawMode = savedMaskDrawMode;
				stencilReference = savedStencilReference;
				currentStencilMode = savedStencilMode;
				currentStencilReference = savedStencilPipelineReference;
				currentColorWriteMask = savedColorWriteMask;
			}
			if (success)
			{
				deferredFrameUploadBuffers.push(staging);
			}
			else
			{
				staging.dispose(true);
			}
		}
		else
		{
			success = submitImmediateCommands(function(uploadCommandBuffer:VKCommandBuffer):Bool
			{
				var sourceStage = oldLayout == VK.IMAGE_LAYOUT_UNDEFINED ? VK.PIPELINE_STAGE_TOP_OF_PIPE_BIT : VK.PIPELINE_STAGE_FRAGMENT_SHADER_BIT;
				var sourceAccess = oldLayout == VK.IMAGE_LAYOUT_UNDEFINED ? 0 : VK.ACCESS_SHADER_READ_BIT;
				return uploadCommandBuffer.pipelineBarrierImage(image, oldLayout, VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
					sourceStage, VK.PIPELINE_STAGE_TRANSFER_BIT, sourceAccess, VK.ACCESS_TRANSFER_WRITE_BIT, VK.IMAGE_ASPECT_COLOR_BIT)
					&& uploadCommandBuffer.copyBufferToImage(staging, image, width, height)
					&& uploadCommandBuffer.pipelineBarrierImage(image, VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,
						VK.PIPELINE_STAGE_TRANSFER_BIT, VK.PIPELINE_STAGE_FRAGMENT_SHADER_BIT, VK.ACCESS_TRANSFER_WRITE_BIT, VK.ACCESS_SHADER_READ_BIT,
						VK.IMAGE_ASPECT_COLOR_BIT);
			});
			staging.dispose(true);
		}

		if (!success && label != null)
		{
			bootLog("video plane upload failed for " + label + ": " + VK.getLastError());
		}
		return success;
	}

	private function createTextureResource(data:TextureData):VulkanTextureResource
	{
		var expectedByteLength = data.width * data.height * 4;
		if (data.width <= 0 || data.height <= 0)
		{
			setTexturePrepareFailure("texture dimensions must be positive before Vulkan upload", data);
			return null;
		}
		if (data.pixels == null)
		{
			setTexturePrepareFailure("texture upload requires CPU pixels", data);
			return null;
		}
		if (data.pixels.length < expectedByteLength)
		{
			setTexturePrepareFailure("texture pixel payload is smaller than width*height*RGBA", data);
			return null;
		}

		var image = vkDevice.createImage(data.width, data.height, VK.FORMAT_R8G8B8A8_UNORM,
			VK.IMAGE_USAGE_TRANSFER_SRC_BIT | VK.IMAGE_USAGE_TRANSFER_DST_BIT | VK.IMAGE_USAGE_SAMPLED_BIT | VK.IMAGE_USAGE_COLOR_ATTACHMENT_BIT);
		if (image == null || image.allocateMemory(VK.MEMORY_PROPERTY_DEVICE_LOCAL_BIT) == null)
		{
			setTexturePrepareFailure("createImage/allocateMemory failed", data);
			if (image != null) image.dispose(true);
			return null;
		}

		var staging = vkDevice.createStagingBuffer(Int64.ofInt(data.pixels.length), data.pixels);
		if (staging == null)
		{
			setTexturePrepareFailure("createStagingBuffer failed", data);
			image.dispose(true);
			return null;
		}

		var success = false;
		if (frameActive && renderCommandBuffer != null)
		{
			var resumeRenderPass = currentPassRenderPass != null && currentFramebuffer != null;
			var savedRenderPass = currentPassRenderPass;
			var savedScissorEnabled = currentScissorEnabled;
			var savedScissorX = currentScissorX;
			var savedScissorY = currentScissorY;
			var savedScissorWidth = currentScissorWidth;
			var savedScissorHeight = currentScissorHeight;
			var savedMaskDrawMode = currentMaskDrawMode;
			var savedStencilReference = stencilReference;
			var savedStencilMode = currentStencilMode;
			var savedStencilPipelineReference = currentStencilReference;
			var savedColorWriteMask = currentColorWriteMask;
			if (resumeRenderPass)
			{
				endCurrentRenderPass();
				if (currentRenderTargetResource != null && savedRenderPass == getOffscreenClearRenderPass(currentRenderTargetResource.sampleCount))
				{
					currentPassRenderPass = getOffscreenLoadRenderPass(currentRenderTargetResource.sampleCount);
				}
				else if (currentRenderTargetResource == null && savedRenderPass == swapchainRenderPass)
				{
					currentPassRenderPass = swapchainLoadRenderPass;
				}
			}

			success = renderCommandBuffer.pipelineBarrierImage(image, VK.IMAGE_LAYOUT_UNDEFINED, VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
				VK.PIPELINE_STAGE_TOP_OF_PIPE_BIT, VK.PIPELINE_STAGE_TRANSFER_BIT, 0, VK.ACCESS_TRANSFER_WRITE_BIT, VK.IMAGE_ASPECT_COLOR_BIT)
				&& renderCommandBuffer.copyBufferToImage(staging, image, data.width, data.height)
				&& renderCommandBuffer.pipelineBarrierImage(image, VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,
					VK.PIPELINE_STAGE_TRANSFER_BIT, VK.PIPELINE_STAGE_FRAGMENT_SHADER_BIT, VK.ACCESS_TRANSFER_WRITE_BIT, VK.ACCESS_SHADER_READ_BIT,
					VK.IMAGE_ASPECT_COLOR_BIT);
			if (!success)
			{
				setTexturePrepareFailure("frame command texture upload recording failed", data);
			}

			if (resumeRenderPass)
			{
				beginCurrentRenderPass(0x000000, 0.0, false);
				setScissorState(savedScissorEnabled, savedScissorX, savedScissorY, savedScissorWidth, savedScissorHeight);
				currentMaskDrawMode = savedMaskDrawMode;
				stencilReference = savedStencilReference;
				currentStencilMode = savedStencilMode;
				currentStencilReference = savedStencilPipelineReference;
				currentColorWriteMask = savedColorWriteMask;
			}
			if (success)
			{
				deferredFrameUploadBuffers.push(staging);
			}
		}
		else
		{
			success = submitImmediateCommands(function(uploadCommandBuffer:VKCommandBuffer):Bool
			{
				return uploadCommandBuffer.pipelineBarrierImage(image, VK.IMAGE_LAYOUT_UNDEFINED, VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
					VK.PIPELINE_STAGE_TOP_OF_PIPE_BIT, VK.PIPELINE_STAGE_TRANSFER_BIT, 0, VK.ACCESS_TRANSFER_WRITE_BIT, VK.IMAGE_ASPECT_COLOR_BIT)
					&& uploadCommandBuffer.copyBufferToImage(staging, image, data.width, data.height)
					&& uploadCommandBuffer.pipelineBarrierImage(image, VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,
						VK.PIPELINE_STAGE_TRANSFER_BIT, VK.PIPELINE_STAGE_FRAGMENT_SHADER_BIT, VK.ACCESS_TRANSFER_WRITE_BIT, VK.ACCESS_SHADER_READ_BIT,
						VK.IMAGE_ASPECT_COLOR_BIT);
			});
			staging.dispose(true);
			if (!success)
			{
				setTexturePrepareFailure("immediate texture upload command failed", data);
			}
		}
		if (!success)
		{
			if (frameActive && renderCommandBuffer != null)
			{
				staging.dispose(true);
			}
			image.dispose(true);
			return null;
		}

		var imageView = image.createView(VK.FORMAT_R8G8B8A8_UNORM);
		if (imageView == null)
		{
			setTexturePrepareFailure("createImageView failed", data);
			image.dispose(true);
			return null;
		}

		return new VulkanTextureResource(image, imageView);
	}

	private function prepareTextureArrayFamilyResource(family:TextureArrayFamily):VulkanTextureArrayResource
	{
		lastTexturePrepareFailure = "";
		var unsupportedReason = textureArrayUnsupportedReason(family);
		if (unsupportedReason != null)
		{
			setTextureArrayPrepareFailure(unsupportedReason, family);
			return null;
		}

		var existing = textureArrayResources.get(family);
		if (existing != null)
		{
			if (!existing.uploadDirty) return existing;
			var updates = existing.uploadState.pending(family);
			if (updates != null) {
				if (updates.length == 0) { existing.uploadDirty = false; return existing; }
				if (updateTextureArrayRegions(existing, updates)) return existing;
				return null; // A recording failure must not advance cursors or attempt another upload.
			}
			textureArrayResources.remove(family);
			deferTextureArrayResourceDisposal(existing);
		}

		var layerPixels = buildTextureArrayPixelBytes(family);
		if (layerPixels == null)
		{
			return null;
		}

		var image = vkDevice.createImage(family.width, family.height, VK.FORMAT_R8G8B8A8_UNORM,
			VK.IMAGE_USAGE_TRANSFER_SRC_BIT | VK.IMAGE_USAGE_TRANSFER_DST_BIT | VK.IMAGE_USAGE_SAMPLED_BIT,
			1, 1, family.layerCount, VK.IMAGE_TYPE_2D, VK.IMAGE_TILING_OPTIMAL, VK.SAMPLE_COUNT_1_BIT);
		if (image == null || image.allocateMemory(VK.MEMORY_PROPERTY_DEVICE_LOCAL_BIT) == null)
		{
			setTextureArrayPrepareFailure("createImage/allocateMemory failed", family);
			if (image != null) image.dispose(true);
			return null;
		}

		var staging = vkDevice.createStagingBuffer(Int64.ofInt(layerPixels.length), layerPixels);
		if (staging == null)
		{
			setTextureArrayPrepareFailure("createStagingBuffer failed", family);
			image.dispose(true);
			return null;
		}

		var success = uploadTextureArrayPixels(image, staging, family);
		if (!success)
		{
			setTextureArrayPrepareFailure("texture-array upload command failed", family);
			image.dispose(true);
			return null;
		}

		var imageView = image.createView(VK.FORMAT_R8G8B8A8_UNORM, VK.IMAGE_ASPECT_COLOR_BIT, VK.IMAGE_VIEW_TYPE_2D_ARRAY, 0, 1, 0, family.layerCount);
		if (imageView == null)
		{
			setTextureArrayPrepareFailure("createImageView failed", family);
			image.dispose(true);
			return null;
		}

		var resource = new VulkanTextureArrayResource(family, image, imageView);
		textureArrayResources.set(family, resource);
		for (layer in 0...family.layerCount)
		{
			var data = family.getTextureDataAt(layer);
			if (data != null) data.__registerContext(this);
		}
		textureUploadCount++;
		return resource;
	}

	private function buildTextureArrayPixelBytes(family:TextureArrayFamily):Bytes
	{
		var layerByteLength = family.width * family.height * 4;
		var bytes = Bytes.alloc(layerByteLength * family.layerCount);
		for (layer in 0...family.layerCount)
		{
			var data = family.getTextureDataAt(layer);
			if (data == null) continue;
			// Copied over on the card, in `recordTextureArrayUpload`
			if (writtenOnTheCard(data) != null) continue;
			if (data.disposed || data.pixels == null || data.pixels.length < layerByteLength)
			{
				setTextureArrayPrepareFailure("texture-array layer " + layer + " requires live CPU RGBA pixels", family);
				return null;
			}
			bytes.blit(layer * layerByteLength, data.pixels, 0, layerByteLength);
		}
		return bytes;
	}

	private function uploadTextureArrayPixels(image:VKImage, staging:VKBuffer, family:TextureArrayFamily):Bool
	{
		var layerByteLength = family.width * family.height * 4;
		var success = false;
		if (frameActive && renderCommandBuffer != null)
		{
			var resumeRenderPass = currentPassRenderPass != null && currentFramebuffer != null;
			var savedRenderPass = currentPassRenderPass;
			var savedScissorEnabled = currentScissorEnabled;
			var savedScissorX = currentScissorX;
			var savedScissorY = currentScissorY;
			var savedScissorWidth = currentScissorWidth;
			var savedScissorHeight = currentScissorHeight;
			var savedMaskDrawMode = currentMaskDrawMode;
			var savedStencilReference = stencilReference;
			var savedStencilMode = currentStencilMode;
			var savedStencilPipelineReference = currentStencilReference;
			var savedColorWriteMask = currentColorWriteMask;
			if (resumeRenderPass)
			{
				endCurrentRenderPass();
				if (currentRenderTargetResource != null && savedRenderPass == getOffscreenClearRenderPass(currentRenderTargetResource.sampleCount))
				{
					currentPassRenderPass = getOffscreenLoadRenderPass(currentRenderTargetResource.sampleCount);
				}
				else if (currentRenderTargetResource == null && savedRenderPass == swapchainRenderPass)
				{
					currentPassRenderPass = swapchainLoadRenderPass;
				}
			}

			success = recordTextureArrayUpload(renderCommandBuffer, image, staging, family, layerByteLength);

			if (resumeRenderPass)
			{
				beginCurrentRenderPass(0x000000, 0.0, false);
				setScissorState(savedScissorEnabled, savedScissorX, savedScissorY, savedScissorWidth, savedScissorHeight);
				currentMaskDrawMode = savedMaskDrawMode;
				stencilReference = savedStencilReference;
				currentStencilMode = savedStencilMode;
				currentStencilReference = savedStencilPipelineReference;
				currentColorWriteMask = savedColorWriteMask;
			}
			if (success)
			{
				deferredFrameUploadBuffers.push(staging);
			}
			else
			{
				staging.dispose(true);
			}
		}
		else
		{
			success = submitImmediateCommands(function(uploadCommandBuffer:VKCommandBuffer):Bool
			{
				return recordTextureArrayUpload(uploadCommandBuffer, image, staging, family, layerByteLength);
			});
			staging.dispose(true);
		}
		return success;
	}

	private function recordTextureArrayUpload(commandBuffer:VKCommandBuffer, image:VKImage, staging:VKBuffer, family:TextureArrayFamily,
			layerByteLength:Int):Bool
	{
		if (!commandBuffer.pipelineBarrierImage(image, VK.IMAGE_LAYOUT_UNDEFINED, VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
			VK.PIPELINE_STAGE_TOP_OF_PIPE_BIT, VK.PIPELINE_STAGE_TRANSFER_BIT, 0, VK.ACCESS_TRANSFER_WRITE_BIT, VK.IMAGE_ASPECT_COLOR_BIT, 0, 1, 0,
			family.layerCount))
		{
			return false;
		}
		for (layer in 0...family.layerCount)
		{
			if (!commandBuffer.copyBufferToImageRegion(staging, image, family.width, family.height, VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1,
				Int64.ofInt(layer * layerByteLength), 0, 0, 0, 0, 0, 0, layer, 1, VK.IMAGE_ASPECT_COLOR_BIT))
			{
				return false;
			}
		}
		for (layer in 0...family.layerCount)
		{
			var data = family.getTextureDataAt(layer), written = data != null ? writtenOnTheCard(data) : null;
			if (written == null) continue;
			if (!commandBuffer.pipelineBarrierImage(written.image, VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, VK.IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
				VK.PIPELINE_STAGE_ALL_COMMANDS_BIT, VK.PIPELINE_STAGE_TRANSFER_BIT, VK.ACCESS_COLOR_ATTACHMENT_WRITE_BIT, VK.ACCESS_TRANSFER_READ_BIT,
				VK.IMAGE_ASPECT_COLOR_BIT)
				// The layer was written once by now, from what is in no place
				|| !commandBuffer.pipelineBarrierImage(image, VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
					VK.PIPELINE_STAGE_TRANSFER_BIT, VK.PIPELINE_STAGE_TRANSFER_BIT, VK.ACCESS_TRANSFER_WRITE_BIT, VK.ACCESS_TRANSFER_WRITE_BIT,
					VK.IMAGE_ASPECT_COLOR_BIT, 0, 1, layer, 1)
				|| !commandBuffer.blitImageRegion(written.image, image, family.width, family.height, VK.IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
					VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, VK.FILTER_NEAREST, family.width, family.height, 0, 0, 0, 0, 0, 0, 1, 1, 0, 0, 0, layer)
				|| !commandBuffer.pipelineBarrierImage(written.image, VK.IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,
					VK.PIPELINE_STAGE_TRANSFER_BIT, VK.PIPELINE_STAGE_FRAGMENT_SHADER_BIT, VK.ACCESS_TRANSFER_READ_BIT, VK.ACCESS_SHADER_READ_BIT,
					VK.IMAGE_ASPECT_COLOR_BIT))
			{
				return false;
			}
		}
		return commandBuffer.pipelineBarrierImage(image, VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,
			VK.PIPELINE_STAGE_TRANSFER_BIT, VK.PIPELINE_STAGE_FRAGMENT_SHADER_BIT, VK.ACCESS_TRANSFER_WRITE_BIT, VK.ACCESS_SHADER_READ_BIT,
			VK.IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, family.layerCount);
	}

	private function textureArrayUnsupportedReason(family:TextureArrayFamily):String
	{
		if (vkDevice == null) return "Vulkan texture-array upload requires an initialized logical device.";
		if (family == null) return "Vulkan texture-array batch is missing a TextureArrayFamily.";
		if (family.width <= 0 || family.height <= 0 || family.layerCount <= 0)
		{
			return "TextureArrayFamily `" + family.id + "` has invalid dimensions or no layers.";
		}
		if (family.isCompressedFamily())
		{
			return "Vulkan texture arrays currently support raw RGBA layers only; family `" + family.id + "` is compressed.";
		}
		for (layer in 0...family.layerCount)
		{
			var data = family.getTextureDataAt(layer);
			if (data == null) continue;
			if (data.width != family.width || data.height != family.height)
			{
				return "TextureArrayFamily `" + family.id + "` layer " + layer + " does not match family dimensions.";
			}
			if (data.isCompressed())
			{
				return "TextureArrayFamily `" + family.id + "` layer " + layer + " is compressed.";
			}
			if (data.renderTarget != null)
			{
				return "Vulkan texture-array layer " + layer + " in family `" + family.id + "` is render-target backed; layer copy support is not enabled yet.";
			}
			if (data.pixels == null && writtenOnTheCard(data) == null)
			{
				return "Vulkan texture-array layer " + layer + " in family `" + family.id + "` has no CPU pixels.";
			}
		}
		return null;
	}

	private function setTextureArrayPrepareFailure(reason:String, family:TextureArrayFamily):Void
	{
		lastTexturePrepareFailure = reason + "; " + describeTextureArrayFamilyForLog(family) + "; vkError=" + VK.getLastError();
		bootLog("texture-array prepare failed: " + lastTexturePrepareFailure);
	}

	private function describeTextureArrayFamilyForLog(family:TextureArrayFamily):String
	{
		if (family == null) return "family=null";
		return "family=" + family.id + ", size=" + family.width + "x" + family.height + ", layers=" + family.layerCount + ", compressed="
			+ family.isCompressedFamily() + ", premultiplied=" + family.premultipliedAlpha + ", mip=" + family.mipMapping;
	}

	private function updateTextureArrayRegions(resource:VulkanTextureArrayResource, updates:Array<TextureArrayRegionUpdate>):Bool {
		var chunks:Array<Bytes>=[], regions:Array<VulkanTextureCopyRegion>=[], byteLength=0;
		for (update in updates) {
			var rect=update.rect, chunk=update.data.__pixelRegionBytes(rect);
			chunks.push(chunk);
			regions.push({layer:update.layer,x:Std.int(rect.x),y:Std.int(rect.y),width:Std.int(rect.width),height:Std.int(rect.height),offset:byteLength});
			byteLength+=chunk.length;
		}
		var bytes=chunks.length == 1 ? chunks[0] : Bytes.alloc(byteLength), offset=0;
		if (chunks.length > 1) for (chunk in chunks) { bytes.blit(offset,chunk,0,chunk.length); offset+=chunk.length; }
		if (!uploadTextureRegions(resource.image,bytes,regions)) {
			setTextureArrayPrepareFailure("regional texture-array upload failed",resource.family); return false;
		}
		resource.uploadState.acknowledge(updates);
		for (update in updates) update.data.__registerContext(this);
		resource.uploadDirty = false;
		resource.regionalUploadCount+=updates.length; resource.regionalUploadBytes+=byteLength;
		textureUploadCount++;
		return true;
	}

	private function updateTextureResource(resource:VulkanTextureResource, data:TextureData, ?dirty:Rectangle):Bool
	{
		var expectedByteLength = data.width * data.height * 4;
		if (resource == null || resource.image == null)
		{
			setTexturePrepareFailure("texture update requires a live image resource", data);
			return false;
		}
		if (data.width <= 0 || data.height <= 0)
		{
			setTexturePrepareFailure("texture dimensions must be positive before Vulkan update", data);
			return false;
		}
		if (data.pixels == null)
		{
			setTexturePrepareFailure("texture update requires CPU pixels", data);
			return false;
		}
		if (data.pixels.length < expectedByteLength)
		{
			setTexturePrepareFailure("texture update pixel payload is smaller than width*height*RGBA", data);
			return false;
		}

		var rect=dirty != null ? dirty : new Rectangle(0,0,data.width,data.height);
		var bytes=dirty != null ? data.__pixelRegionBytes(rect) : data.pixels;
		var success=uploadTextureRegions(resource.image,bytes,[{layer:0,x:Std.int(rect.x),y:Std.int(rect.y),
			width:Std.int(rect.width),height:Std.int(rect.height),offset:0}]);
		if (!success) setTexturePrepareFailure("texture region/full update failed",data);
		return success;
	}

	/** Shared 2D/array patch transport; staging survives recorded commands until their fence completes. */
	private function uploadTextureRegions(image:VKImage, bytes:Bytes, regions:Array<VulkanTextureCopyRegion>):Bool {
		var staging=vkDevice.createStagingBuffer(Int64.ofInt(bytes.length),bytes);
		if (staging == null) return false;

		var success = false;
		if (frameActive && renderCommandBuffer != null)
		{
			var resumeRenderPass = currentPassRenderPass != null && currentFramebuffer != null;
			var savedRenderPass = currentPassRenderPass;
			var savedScissorEnabled = currentScissorEnabled;
			var savedScissorX = currentScissorX;
			var savedScissorY = currentScissorY;
			var savedScissorWidth = currentScissorWidth;
			var savedScissorHeight = currentScissorHeight;
			var savedMaskDrawMode = currentMaskDrawMode;
			var savedStencilReference = stencilReference;
			var savedStencilMode = currentStencilMode;
			var savedStencilPipelineReference = currentStencilReference;
			var savedColorWriteMask = currentColorWriteMask;
			if (resumeRenderPass)
			{
				endCurrentRenderPass();
				if (currentRenderTargetResource != null && savedRenderPass == getOffscreenClearRenderPass(currentRenderTargetResource.sampleCount))
				{
					currentPassRenderPass = getOffscreenLoadRenderPass(currentRenderTargetResource.sampleCount);
				}
				else if (currentRenderTargetResource == null && savedRenderPass == swapchainRenderPass)
				{
					currentPassRenderPass = swapchainLoadRenderPass;
				}
			}

			// Even failed recording may reference this buffer. Never dispose it under active commands.
			deferredFrameUploadBuffers.push(staging);
			success = recordTextureRegionUpdates(renderCommandBuffer,image,staging,regions);

			if (resumeRenderPass)
			{
				beginCurrentRenderPass(0x000000, 0.0, false);
				setScissorState(savedScissorEnabled, savedScissorX, savedScissorY, savedScissorWidth, savedScissorHeight);
				currentMaskDrawMode = savedMaskDrawMode;
				stencilReference = savedStencilReference;
				currentStencilMode = savedStencilMode;
				currentStencilReference = savedStencilPipelineReference;
				currentColorWriteMask = savedColorWriteMask;
			}
		}
		else
		{
			success = submitImmediateCommands(function(uploadCommandBuffer:VKCommandBuffer):Bool
			{
				return recordTextureRegionUpdates(uploadCommandBuffer,image,staging,regions);
			});
			staging.dispose(true);
		}

		return success;
	}

	private function recordTextureRegionUpdates(commandBuffer:VKCommandBuffer, image:VKImage, staging:VKBuffer,
			regions:Array<VulkanTextureCopyRegion>):Bool {
		for (region in regions) {
			if (!commandBuffer.pipelineBarrierImage(image,VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
				VK.PIPELINE_STAGE_FRAGMENT_SHADER_BIT,VK.PIPELINE_STAGE_TRANSFER_BIT,VK.ACCESS_SHADER_READ_BIT,VK.ACCESS_TRANSFER_WRITE_BIT,
				VK.IMAGE_ASPECT_COLOR_BIT,0,1,region.layer,1)
				|| !commandBuffer.copyBufferToImageRegion(staging,image,region.width,region.height,VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,1,
					Int64.ofInt(region.offset),0,0,region.x,region.y,0,0,region.layer,1,VK.IMAGE_ASPECT_COLOR_BIT)
				|| !commandBuffer.pipelineBarrierImage(image,VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,
					VK.PIPELINE_STAGE_TRANSFER_BIT,VK.PIPELINE_STAGE_FRAGMENT_SHADER_BIT,VK.ACCESS_TRANSFER_WRITE_BIT,VK.ACCESS_SHADER_READ_BIT,
					VK.IMAGE_ASPECT_COLOR_BIT,0,1,region.layer,1)) return false;
		}
		return true;
	}

	private function readbackImageBytes(image:VKImage, width:Int, height:Int, sourceLayout:Int, restoreLayout:Int):Bytes
	{
		var byteLength = width * height * 4;
		var readbackBuffer = vkDevice.createBufferWithMemory(Int64.ofInt(byteLength), VK.BUFFER_USAGE_TRANSFER_DST_BIT,
			VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT | VK.MEMORY_PROPERTY_HOST_CACHED_BIT);
		if (readbackBuffer == null || readbackBuffer.memory == null)
		{
			throw new RenderError("Graphaxe Vulkan failed allocating readback buffer: " + VK.getLastError());
		}

		var success = submitImmediateCommands(function(commandBuffer:VKCommandBuffer):Bool
		{
			return commandBuffer.pipelineBarrierImage(image, sourceLayout, VK.IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
				VK.PIPELINE_STAGE_ALL_COMMANDS_BIT, VK.PIPELINE_STAGE_TRANSFER_BIT, VK.ACCESS_MEMORY_WRITE_BIT | VK.ACCESS_SHADER_READ_BIT,
				VK.ACCESS_TRANSFER_READ_BIT, VK.IMAGE_ASPECT_COLOR_BIT)
				&& commandBuffer.copyImageToBufferRegion(image, readbackBuffer, width, height, VK.IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL)
				&& commandBuffer.pipelineBarrierImage(image, VK.IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, restoreLayout, VK.PIPELINE_STAGE_TRANSFER_BIT,
					VK.PIPELINE_STAGE_FRAGMENT_SHADER_BIT, VK.ACCESS_TRANSFER_READ_BIT, VK.ACCESS_SHADER_READ_BIT, VK.IMAGE_ASPECT_COLOR_BIT);
		});
		if (!success)
		{
			readbackBuffer.dispose(true);
			throw new RenderError("Graphaxe Vulkan failed recording texture readback: " + VK.getLastError());
		}

		var bytes = Bytes.alloc(byteLength);
		if (!readbackBuffer.memory.download(bytes))
		{
			readbackBuffer.dispose(true);
			throw new RenderError("Graphaxe Vulkan failed downloading readback memory: " + VK.getLastError());
		}
		readbackBuffer.dispose(true);
		return bytes;
	}

	private function submitImmediateCommands(record:VKCommandBuffer->Bool):Bool
	{
		var fence = vkDevice.createFence(true);
		var commandPool = vkDevice.createCommandPool(queueFamily);
		var commandBuffer = commandPool != null ? commandPool.allocateCommandBuffer() : null;
		if (fence == null || commandPool == null || commandBuffer == null)
		{
			if (commandBuffer != null) commandBuffer.dispose();
			if (commandPool != null) commandPool.dispose();
			if (fence != null) fence.dispose();
			return false;
		}

		var success = fence.waitForever()
			&& fence.reset()
			&& commandBuffer.begin(VK.COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT)
			&& record(commandBuffer)
			&& commandBuffer.end()
			&& vkDevice.graphicsQueue.submit(commandBuffer, fence)
			&& fence.waitForever();

		commandBuffer.dispose();
		commandPool.dispose();
		fence.dispose();
		return success;
	}

	private function rebindRenderPass(target:RenderTarget, viewport:Viewport, clearColor:Int, clearAlpha:Float, clear:Bool):Void
	{
		endCurrentRenderPass();

		if (target != null)
		{
			var targetResource = ensureRenderTarget(target);
			if (targetResource == null)
			{
				throw new RenderError("Graphaxe Vulkan failed allocating an offscreen render target.");
			}
			currentFramebuffer = targetResource.framebuffer;
			currentPassRenderPass = (!clear && targetResource.hasContents)
				? getOffscreenLoadRenderPass(targetResource.sampleCount)
				: getOffscreenClearRenderPass(targetResource.sampleCount);
			currentPassWidth = target.width;
			currentPassHeight = target.height;
			currentRenderTargetResource = targetResource;
			currentDepthStencilResource = targetResource.depthStencilResource;
		}
		else
		{
			if (currentImageIndex < 0 || currentImageIndex >= swapchainFramebuffers.length)
			{
				throw new RenderError("Graphaxe Vulkan cannot rebind the main surface without an active swapchain image.");
			}
			currentFramebuffer = swapchainFramebuffers[currentImageIndex];
			currentPassRenderPass = clear ? swapchainRenderPass : swapchainLoadRenderPass;
			currentPassWidth = swapchain.width;
			currentPassHeight = swapchain.height;
			currentRenderTargetResource = null;
			currentDepthStencilResource = mainDepthStencilResource;
		}

		if (viewport != null)
		{
			currentViewport.copyFrom(viewport);
		}
		else
		{
			currentViewport.setTo(0, 0, currentPassWidth, currentPassHeight, 1.0);
		}

		beginCurrentRenderPass(clearColor, clearAlpha, clear, renderTargetUsesPremultipliedClear(target));
		resetMaskState();
	}

	private function resolveResumeRenderPass(state:VulkanPassState):VKRenderPass
	{
		if (state == null)
		{
			return null;
		}
		if (state.renderTargetResource == null && state.renderPass == swapchainRenderPass)
		{
			return swapchainLoadRenderPass;
		}
		if (state.renderTargetResource != null && state.renderPass == getOffscreenClearRenderPass(state.renderTargetResource.sampleCount))
		{
			return getOffscreenLoadRenderPass(state.renderTargetResource.sampleCount);
		}
		return state.renderPass;
	}

	private function beginCurrentRenderPass(clearColor:Int, clearAlpha:Float, clear:Bool, premultiplyClearColor:Bool = false):Void
	{
		if (currentPassRenderPass == null || currentFramebuffer == null)
		{
			throw new RenderError("Graphaxe Vulkan tried to begin a render pass without a framebuffer.");
		}

		var passAlpha = clear ? clearAlpha : 0.0;
		var passRed = clear ? colorChannel(clearColor, 16) : 0.0;
		var passGreen = clear ? colorChannel(clearColor, 8) : 0.0;
		var passBlue = clear ? colorChannel(clearColor, 0) : 0.0;
		if (clear && premultiplyClearColor)
		{
			passRed *= passAlpha;
			passGreen *= passAlpha;
			passBlue *= passAlpha;
		}
		if (!renderCommandBuffer.beginRenderPass(currentPassRenderPass, currentFramebuffer, currentPassWidth, currentPassHeight,
			passRed, passGreen, passBlue, passAlpha))
		{
			throw new RenderError("Graphaxe Vulkan failed beginning a render pass: " + VK.getLastError());
		}
		resetCommandBindingCache();
		applyCurrentViewport();
		setScissorState(false, 0, 0, 0, 0, true);
	}

	private function applyCurrentViewport():Void
	{
		// Vulkan's default viewport transform flips the GL-style/top-left coordinate space Graphaxe uses.
		// A negative viewport height preserves existing project coordinates without changing vertex math.
		if (!renderCommandBuffer.setViewport(currentViewport.x, currentViewport.y + currentViewport.height, currentViewport.width, -currentViewport.height))
		{
			throw new RenderError("Graphaxe Vulkan failed setting viewport state: " + VK.getLastError());
		}
	}

	private function barrierRenderTargetForSampling(resource:VulkanRenderTargetResource):Void
	{
		if (resource == null || resource.image == null || renderCommandBuffer == null)
		{
			return;
		}
		barrierImageForSampling(resource.image);
	}

	private function barrierImageForSampling(image:VKImage):Void
	{
		if (!renderCommandBuffer.pipelineBarrierImage(image, VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,
			VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, VK.PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT,
			VK.PIPELINE_STAGE_FRAGMENT_SHADER_BIT, VK.ACCESS_COLOR_ATTACHMENT_WRITE_BIT, VK.ACCESS_SHADER_READ_BIT,
			VK.IMAGE_ASPECT_COLOR_BIT))
		{
			throw new RenderError("Graphaxe Vulkan failed synchronizing an offscreen render target for sampling: " + VK.getLastError());
		}
	}

	private inline function resetScissorState():Void
	{
		currentScissorEnabled = false;
		currentScissorX = 0;
		currentScissorY = 0;
		currentScissorWidth = 0;
		currentScissorHeight = 0;
	}

	private inline function resetMaskState():Void
	{
		currentMaskDrawMode = false;
		currentColorWriteMask = VK.COLOR_COMPONENT_RGBA_BITS;
		stencilReference = 0;
		currentStencilMode = STENCIL_MODE_DISABLED;
		currentStencilReference = 0;
	}

	private inline function restoreSavedMaskState(state:VulkanPassState):Void
	{
		currentMaskDrawMode = state.maskDrawMode;
		currentColorWriteMask = state.colorWriteMask;
		stencilReference = state.stencilReference;
		currentStencilMode = state.stencilMode;
		currentStencilReference = state.stencilPipelineReference;
	}

	private inline function setMainMaskMode(value:Bool):Void
	{
		currentMaskDrawMode = value;
	}

	private inline function setColorWriteMask(value:Int):Void
	{
		currentColorWriteMask = value;
	}

	private inline function restoreStencilState(reference:Int):Void
	{
		stencilReference = reference;
		currentStencilReference = reference;
		currentStencilMode = reference > 0 ? STENCIL_MODE_TEST : STENCIL_MODE_DISABLED;
	}

	private function ensureActiveDepthStencil(operation:String):Void
	{
		if (!frameActive || renderCommandBuffer == null)
		{
			throw new RenderError("Graphaxe Vulkan " + operation + " was called outside an active frame.");
		}
		if (currentDepthStencilResource == null || currentDepthStencilResource.imageView == null)
		{
			throw new RenderError("Graphaxe Vulkan " + operation + " requires an active depth/stencil attachment.");
		}
	}

	private function clearStencilBuffer(activeScissorOnly:Bool):Void
	{
		ensureActiveDepthStencil(activeScissorOnly ? "clear isolated mask stencil" : "clear mask stencil");

		var clearX = 0;
		var clearY = 0;
		var clearWidth = currentPassWidth;
		var clearHeight = currentPassHeight;
		if (activeScissorOnly && currentScissorEnabled)
		{
			clearX = currentScissorX;
			clearY = currentScissorY;
			clearWidth = currentScissorWidth;
			clearHeight = currentScissorHeight;
		}
		if (clearWidth <= 0 || clearHeight <= 0)
		{
			return;
		}
		if (!renderCommandBuffer.clearAttachments(false, false, true, clearX, clearY, clearWidth, clearHeight, 0.0, 0.0, 0.0, 0.0, 1.0, 0))
		{
			throw new RenderError("Graphaxe Vulkan failed clearing the active stencil attachment: " + VK.getLastError());
		}
	}

	private inline function setScissorState(enabled:Bool, x:Int, y:Int, width:Int, height:Int, force:Bool = false):Void
	{
		var resolvedWidth = width >= 0 ? width : 0;
		var resolvedHeight = height >= 0 ? height : 0;
		var geometryChanged = currentScissorX != x || currentScissorY != y || currentScissorWidth != resolvedWidth || currentScissorHeight != resolvedHeight;
		var enabledChanged = currentScissorEnabled != enabled;
		if (!force && !enabledChanged && (!enabled || !geometryChanged))
		{
			return;
		}

		currentScissorEnabled = enabled;
		currentScissorX = x;
		currentScissorY = y;
		currentScissorWidth = resolvedWidth;
		currentScissorHeight = resolvedHeight;

		var commandX = enabled ? x : Std.int(currentViewport.x);
		var commandY = enabled ? y : Std.int(currentViewport.y);
		var commandWidth = enabled ? resolvedWidth : Std.int(currentViewport.width);
		var commandHeight = enabled ? resolvedHeight : Std.int(currentViewport.height);
		if (!renderCommandBuffer.setScissor(commandX, commandY, commandWidth, commandHeight))
		{
			throw new RenderError("Graphaxe Vulkan failed setting scissor state: " + VK.getLastError());
		}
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

	private inline function resetCommandBindingCache():Void
	{
		boundDescriptorLayout = null;
		boundDescriptorSet = null;
		boundIndexBuffer = null;
		boundPipeline = null;
		boundVertexBuffer = null;
		boundVertexBufferOffsetBytes = -1;
		lastQuadPushConstantsLayout = null;
		lastQuadPushConstantsMask = false;
		lastQuadPushConstantsPma = -1.0;
		lastQuadPushConstantsValid = false;
	}

	private inline function bindPipelineCached(pipeline:VKPipeline):Bool
	{
		if (pipeline == null) return false;
		if (boundPipeline == pipeline) return true;
		if (!renderCommandBuffer.bindPipeline(pipeline)) return false;
		boundPipeline = pipeline;
		return true;
	}

	private inline function bindDescriptorSetCached(layout:VKPipelineLayout, descriptorSet:VKDescriptorSet):Bool
	{
		if (layout == null || descriptorSet == null) return false;
		if (boundDescriptorLayout == layout && boundDescriptorSet == descriptorSet) return true;
		if (!renderCommandBuffer.bindDescriptorSet(layout, descriptorSet)) return false;
		boundDescriptorLayout = layout;
		boundDescriptorSet = descriptorSet;
		return true;
	}

	private inline function bindIndexBufferCached(buffer:VKBuffer):Bool
	{
		if (buffer == null) return false;
		if (boundIndexBuffer == buffer) return true;
		if (!renderCommandBuffer.bindIndexBuffer(buffer)) return false;
		boundIndexBuffer = buffer;
		return true;
	}

	private inline function bindVertexBufferCached(buffer:VKBuffer, offsetBytes:Int = 0):Bool
	{
		if (buffer == null) return false;
		if (boundVertexBuffer == buffer && boundVertexBufferOffsetBytes == offsetBytes) return true;
		if (!renderCommandBuffer.bindVertexBuffer(buffer, 0, Int64.ofInt(offsetBytes))) return false;
		boundVertexBuffer = buffer;
		boundVertexBufferOffsetBytes = offsetBytes;
		return true;
	}

	private function endCurrentRenderPass():Void
	{
		if (renderCommandBuffer == null || currentPassRenderPass == null || currentFramebuffer == null)
		{
			return;
		}
		if (!renderCommandBuffer.endRenderPass())
		{
			throw new RenderError("Graphaxe Vulkan failed ending a render pass: " + VK.getLastError());
		}
		if (currentRenderTargetResource != null)
		{
			currentRenderTargetResource.hasContents = true;
		}
		resetCommandBindingCache();
	}

	private function writeQuadVertex(bytes:Bytes, vertexIndex:Int, transform:Matrix, localX:Float, localY:Float, u:Float, v:Float, alpha:Float):Void
	{
		writeQuadVertexColor(bytes, vertexIndex, transform, localX, localY, u, v, 1.0, 1.0, 1.0, alpha);
	}

	private function writeQuadVertexColor(bytes:Bytes, vertexIndex:Int, transform:Matrix, localX:Float, localY:Float, u:Float, v:Float,
			red:Float, green:Float, blue:Float, alpha:Float, baseOffsetBytes:Int = 0):Void
	{
		var worldX = transform.a * localX + transform.c * localY + transform.tx;
		var worldY = transform.b * localX + transform.d * localY + transform.ty;
		var ndcX = currentViewport.width != 0 ? (worldX / currentViewport.width) * 2.0 - 1.0 : 0.0;
		var ndcY = currentViewport.height != 0 ? 1.0 - (worldY / currentViewport.height) * 2.0 : 0.0;
		var offset = baseOffsetBytes + vertexIndex * QUAD_VERTEX_STRIDE_BYTES;
		bytes.setFloat(offset, ndcX);
		bytes.setFloat(offset + 4, ndcY);
		bytes.setFloat(offset + 8, u);
		bytes.setFloat(offset + 12, v);
		bytes.setFloat(offset + 16, red);
		bytes.setFloat(offset + 20, green);
		bytes.setFloat(offset + 24, blue);
		bytes.setFloat(offset + 28, alpha);
	}

	private function renderQuadGeometry(transform:Matrix, width:Float, height:Float, texture:Texture, samplerState:SamplerState,
			red:Float, green:Float, blue:Float, alpha:Float, u1:Float, v1:Float, u2:Float, v2:Float, localLeft:Float = 0.0, localTop:Float = 0.0,
			blendMode:BlendMode = BlendMode.NORMAL):Void
	{
		renderQuadGeometryWithUVs(transform, width, height, texture, samplerState, red, green, blue, alpha, u1, v1, u2, v1, u2, v2, u1, v2,
			localLeft, localTop, blendMode);
	}

	private function renderQuadGeometryWithUVs(transform:Matrix, width:Float, height:Float, texture:Texture, samplerState:SamplerState,
			red:Float, green:Float, blue:Float, alpha:Float, u1:Float, v1:Float, u2:Float, v2:Float, u3:Float, v3:Float, u4:Float, v4:Float,
			localLeft:Float = 0.0, localTop:Float = 0.0, blendMode:BlendMode = BlendMode.NORMAL):Void
	{
		var activePipeline = getQuadPipeline(blendMode);

		var activeTexture = texture != null ? texture : Texture.sharedWhitePixel();
		if (isActiveRenderTargetTexture(activeTexture))
		{
			throw new RenderError("Graphaxe Vulkan cannot sample the active render target in the same pass.");
		}
		var activeSamplerState = samplerState != null ? samplerState : new SamplerState();
		var textureHandle = prepareTexture(activeTexture);
		if (textureHandle == null || textureHandle.native == null)
		{
			throw new RenderError("Graphaxe Vulkan failed preparing a textured quad resource.");
		}

		var resource:VulkanTextureResource = cast textureHandle.native;
		var samplerKeyValue = samplerKey(activeSamplerState);
		if (!resource.hasSampler(samplerKeyValue))
		{
			var sampler = createSampler(activeSamplerState);
			if (sampler == null)
			{
				throw new RenderError("Graphaxe Vulkan failed creating a texture sampler: " + VK.getLastError());
			}
			resource.setSampler(samplerKeyValue, sampler);
		}
		var descriptorSet = acquireTextureDescriptorSet(resource, activeSamplerState);
		if (descriptorSet == null)
		{
			throw new RenderError("Graphaxe Vulkan failed allocating a texture descriptor set.");
		}

		var sampleV1 = sampleVForTexture(activeTexture, v1);
		var sampleV2 = sampleVForTexture(activeTexture, v2);
		var sampleV3 = sampleVForTexture(activeTexture, v3);
		var sampleV4 = sampleVForTexture(activeTexture, v4);
		var drawVertexOffsetBytes = reserveFrameVertexBytes(QUAD_VERTEX_BUFFER_BYTES, "quad vertices");
		writeQuadVertexColor(batchVertexUploadBytes, 0, transform, localLeft, localTop, u1, sampleV1, red, green, blue, alpha, drawVertexOffsetBytes);
		writeQuadVertexColor(batchVertexUploadBytes, 1, transform, localLeft + width, localTop, u2, sampleV2, red, green, blue, alpha,
			drawVertexOffsetBytes);
		writeQuadVertexColor(batchVertexUploadBytes, 2, transform, localLeft + width, localTop + height, u3, sampleV3, red, green, blue, alpha,
			drawVertexOffsetBytes);
		writeQuadVertexColor(batchVertexUploadBytes, 3, transform, localLeft, localTop + height, u4, sampleV4, red, green, blue, alpha,
			drawVertexOffsetBytes);
		if (!bindPipelineCached(activePipeline)
			|| !bindDescriptorSetCached(quadPipelineLayout, descriptorSet)
			|| !pushQuadConstantsCached(activeTexture)
			|| !bindVertexBufferCached(batchVertexBuffer)
			|| !bindIndexBufferCached(quadIndexBuffer)
			|| !renderCommandBuffer.drawIndexed(6, 1, 0, Std.int(drawVertexOffsetBytes / QUAD_VERTEX_STRIDE_BYTES)))
		{
			throw new RenderError("Graphaxe Vulkan failed recording textured quad commands: " + VK.getLastError());
		}

		drawCallCount++;
		renderedQuadCount++;
		if (profilingEnabled)
		{
			frameMetrics.texturedQuadDrawCalls++;
			frameMetrics.textureBindCount++;
		}
	}

	private function uploadMeshBatchGeometry(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, ?texture:Texture,
			useCanonicalQuadIndices:Bool = false):Void
	{
		var geometry = buildMeshBatchGeometryBytes(vertices, vertexCount, indices, indexCount, texture, useCanonicalQuadIndices);
		batchVertexOffsetBytes = uploadFrameVertexBytes(geometry.vertexBytes, "mesh batch geometry vertices");
		batchIndexOffsetBytes = uploadFrameIndexBytes(geometry.indexBytes, "mesh batch geometry indices");
	}

	private function uploadParticleInstanceData(instanceData:Float32Array, instanceCount:Int):Int
	{
		var floatCount = instanceCount * ParticleBatch.INSTANCE_FLOATS;
		var byteCount = floatCount * 4;
		var bytes = Bytes.alloc(byteCount);
		for (index in 0...floatCount)
		{
			bytes.setFloat(index * 4, instanceData[index]);
		}
		return uploadFrameVertexBytes(bytes, "particle instance data");
	}

	private function buildMeshBatchGeometryBytes(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, ?texture:Texture,
			useCanonicalQuadIndices:Bool = false):VulkanGeometryBytes
	{
		var vertexBytes = Bytes.alloc(vertexCount * QUAD_VERTEX_STRIDE_BYTES);
		for (vertexID in 0...vertexCount)
		{
			var sourceOffset = vertexID * VertexData.ELEMENTS_PER_VERTEX;
			var x = vertices[sourceOffset];
			var y = vertices[sourceOffset + 1];
			var ndcX = currentViewport.width != 0 ? (x / currentViewport.width) * 2.0 - 1.0 : 0.0;
			var ndcY = currentViewport.height != 0 ? 1.0 - (y / currentViewport.height) * 2.0 : 0.0;
			var targetOffset = vertexID * QUAD_VERTEX_STRIDE_BYTES;
			vertexBytes.setFloat(targetOffset, ndcX);
			vertexBytes.setFloat(targetOffset + 4, ndcY);
			vertexBytes.setFloat(targetOffset + 8, vertices[sourceOffset + 2]);
			vertexBytes.setFloat(targetOffset + 12, sampleVForTexture(texture, vertices[sourceOffset + 3]));
			vertexBytes.setFloat(targetOffset + 16, vertices[sourceOffset + 4]);
			vertexBytes.setFloat(targetOffset + 20, vertices[sourceOffset + 5]);
			vertexBytes.setFloat(targetOffset + 24, vertices[sourceOffset + 6]);
			vertexBytes.setFloat(targetOffset + 28, vertices[sourceOffset + 7]);
		}

		var indexBytes = Bytes.alloc(indexCount * 2);
		if (useCanonicalQuadIndices)
		{
			writeCanonicalQuadIndexBytes(indexBytes, indexCount);
		}
		else
		{
			for (indexID in 0...indexCount)
			{
				indexBytes.setUInt16(indexID * 2, indices[indexID]);
			}
		}

		return {
			vertexBytes: vertexBytes,
			indexBytes: indexBytes
		};
	}

	private function createRetainedBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode,
			texture:Texture, quadCount:Int, samplerState:SamplerState, useCanonicalQuadIndices:Bool = false, pipeline:VKPipeline = null,
			textureHandle:TextureHandle = null, resource:VulkanTextureResource = null, descriptorSet:VKDescriptorSet = null):VulkanRetainedBatch
	{
		if (vkDevice == null || vertices == null || indices == null || vertexCount <= 0 || indexCount <= 0 || texture == null || pipeline == null
			|| textureHandle == null || resource == null || descriptorSet == null)
		{
			return null;
		}
		var geometry = buildMeshBatchGeometryBytes(vertices, vertexCount, indices, indexCount, texture, useCanonicalQuadIndices);
		var vertexBuffer = vkDevice.createVertexBuffer(Int64.ofInt(geometry.vertexBytes.length),
			VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT, geometry.vertexBytes);
		if (vertexBuffer == null)
		{
			return null;
		}
		var indexBuffer = vkDevice.createIndexBuffer(Int64.ofInt(geometry.indexBytes.length),
			VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT, geometry.indexBytes);
		if (indexBuffer == null)
		{
			vertexBuffer.dispose(true);
			return null;
		}

		return {
			blendMode: blendMode != null ? blendMode : BlendMode.NORMAL,
			descriptorSet: descriptorSet,
			indexBuffer: indexBuffer,
			indexCount: indexCount,
			pipeline: pipeline,
			quadCount: quadCount > 0 ? quadCount : Std.int(indexCount / 6),
			resource: resource,
			samplerState: samplerState != null ? samplerState.clone() : new SamplerState(),
			texture: texture,
			textureHandle: textureHandle,
			texturePma: texture.data != null ? texture.data.premultipliedAlpha : true,
			vertexBuffer: vertexBuffer
		};
	}

	private function uploadMultiSamplerMeshBatchGeometry(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, textures:Array<Texture>,
			selectors:Float32Array, selectorCount:Int, useCanonicalQuadIndices:Bool = false):Void
	{
		var activeTextureCount = getMultiSamplerTextureCount(textures);
		var vertexBytes = Bytes.alloc(vertexCount * MULTI_SAMPLER_VERTEX_STRIDE_BYTES);
		for (vertexID in 0...vertexCount)
		{
			var sourceOffset = vertexID * VertexData.ELEMENTS_PER_VERTEX;
			var textureSlot = resolveMultiSamplerSelector(selectors, selectorCount, vertexID, activeTextureCount);
			var texture = resolveMultiSamplerTexture(textures, textureSlot);
			var x = vertices[sourceOffset];
			var y = vertices[sourceOffset + 1];
			var ndcX = currentViewport.width != 0 ? (x / currentViewport.width) * 2.0 - 1.0 : 0.0;
			var ndcY = currentViewport.height != 0 ? 1.0 - (y / currentViewport.height) * 2.0 : 0.0;
			var targetOffset = vertexID * MULTI_SAMPLER_VERTEX_STRIDE_BYTES;
			vertexBytes.setFloat(targetOffset, ndcX);
			vertexBytes.setFloat(targetOffset + 4, ndcY);
			vertexBytes.setFloat(targetOffset + 8, vertices[sourceOffset + 2]);
			vertexBytes.setFloat(targetOffset + 12, sampleVForTexture(texture, vertices[sourceOffset + 3]));
			vertexBytes.setFloat(targetOffset + 16, vertices[sourceOffset + 4]);
			vertexBytes.setFloat(targetOffset + 20, vertices[sourceOffset + 5]);
			vertexBytes.setFloat(targetOffset + 24, vertices[sourceOffset + 6]);
			vertexBytes.setFloat(targetOffset + 28, vertices[sourceOffset + 7]);
			vertexBytes.setFloat(targetOffset + 32, textureSlot);
		}

		var indexBytes = Bytes.alloc(indexCount * 2);
		if (useCanonicalQuadIndices)
		{
			writeCanonicalQuadIndexBytes(indexBytes, indexCount);
		}
		else
		{
			for (indexID in 0...indexCount)
			{
				indexBytes.setUInt16(indexID * 2, indices[indexID]);
			}
		}

		batchVertexOffsetBytes = uploadFrameVertexBytes(vertexBytes, "multi-sampler mesh batch geometry vertices");
		batchIndexOffsetBytes = uploadFrameIndexBytes(indexBytes, "multi-sampler mesh batch geometry indices");
	}

	private function uploadTextureArrayMeshBatchGeometry(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int,
			layerSelectors:Float32Array, layerSelectorCount:Int, layerCount:Int, useCanonicalQuadIndices:Bool = false):Void
	{
		var vertexBytes = Bytes.alloc(vertexCount * MULTI_SAMPLER_VERTEX_STRIDE_BYTES);
		for (vertexID in 0...vertexCount)
		{
			var sourceOffset = vertexID * VertexData.ELEMENTS_PER_VERTEX;
			var x = vertices[sourceOffset];
			var y = vertices[sourceOffset + 1];
			var ndcX = currentViewport.width != 0 ? (x / currentViewport.width) * 2.0 - 1.0 : 0.0;
			var ndcY = currentViewport.height != 0 ? 1.0 - (y / currentViewport.height) * 2.0 : 0.0;
			var targetOffset = vertexID * MULTI_SAMPLER_VERTEX_STRIDE_BYTES;
			vertexBytes.setFloat(targetOffset, ndcX);
			vertexBytes.setFloat(targetOffset + 4, ndcY);
			vertexBytes.setFloat(targetOffset + 8, vertices[sourceOffset + 2]);
			vertexBytes.setFloat(targetOffset + 12, vertices[sourceOffset + 3]);
			vertexBytes.setFloat(targetOffset + 16, vertices[sourceOffset + 4]);
			vertexBytes.setFloat(targetOffset + 20, vertices[sourceOffset + 5]);
			vertexBytes.setFloat(targetOffset + 24, vertices[sourceOffset + 6]);
			vertexBytes.setFloat(targetOffset + 28, vertices[sourceOffset + 7]);
			vertexBytes.setFloat(targetOffset + 32, resolveTextureArrayLayerSelector(layerSelectors, layerSelectorCount, vertexID, layerCount));
		}

		var indexBytes = Bytes.alloc(indexCount * 2);
		if (useCanonicalQuadIndices)
		{
			writeCanonicalQuadIndexBytes(indexBytes, indexCount);
		}
		else
		{
			for (indexID in 0...indexCount)
			{
				indexBytes.setUInt16(indexID * 2, indices[indexID]);
			}
		}

		batchVertexOffsetBytes = uploadFrameVertexBytes(vertexBytes, "texture-array mesh batch geometry vertices");
		batchIndexOffsetBytes = uploadFrameIndexBytes(indexBytes, "texture-array mesh batch geometry indices");
	}

	private function uploadShaderMaterialBatchGeometry(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int,
			format:VertexDataFormat, ?texture:Texture):Void
	{
		var resolvedFormat = format != null ? format : gx.rendering.VertexDataFormat.STANDARD;
		var stride = resolvedFormat.stride;
		var position = resolvedFormat.requireAttribute(gx.rendering.VertexDataFormat.ATTRIBUTE_POSITION);
		var texCoords = resolvedFormat.getAttribute(VertexDataFormat.ATTRIBUTE_TEX_COORDS);

		var vertexBytes = Bytes.alloc(vertexCount * stride * 4);
		for (vertexID in 0...vertexCount)
		{
			var sourceOffset = vertexID * stride;
			var targetOffset = vertexID * stride * 4;
			for (component in 0...stride)
			{
				vertexBytes.setFloat(targetOffset + component * 4, vertices[sourceOffset + component]);
			}

			var x = vertices[sourceOffset + position.offset];
			var y = vertices[sourceOffset + position.offset + 1];
			var ndcX = currentViewport.width != 0 ? (x / currentViewport.width) * 2.0 - 1.0 : 0.0;
			var ndcY = currentViewport.height != 0 ? 1.0 - (y / currentViewport.height) * 2.0 : 0.0;
			vertexBytes.setFloat(targetOffset + position.offset * 4, ndcX);
			vertexBytes.setFloat(targetOffset + (position.offset + 1) * 4, ndcY);
			if (texCoords != null && texCoords.size >= 2)
			{
				var vOffset = texCoords.offset + 1;
				vertexBytes.setFloat(targetOffset + vOffset * 4, sampleVForTexture(texture, vertices[sourceOffset + vOffset]));
			}
		}

		var indexBytes = Bytes.alloc(indexCount * 2);
		for (indexID in 0...indexCount)
		{
			indexBytes.setUInt16(indexID * 2, indices[indexID]);
		}

		batchVertexOffsetBytes = uploadFrameVertexBytes(vertexBytes, "ShaderMaterial mesh batch geometry vertices");
		batchIndexOffsetBytes = uploadFrameIndexBytes(indexBytes, "ShaderMaterial mesh batch geometry indices");
	}

	private function uploadFrameVertexBytes(bytes:Bytes, operation:String):Int
	{
		if (bytes == null || bytes.length <= 0)
		{
			throw new RenderError("Graphaxe Vulkan cannot upload empty " + operation + ".");
		}
		var offsetBytes = reserveFrameVertexBytes(bytes.length, operation);
		batchVertexUploadBytes.blit(offsetBytes, bytes, 0, bytes.length);
		return offsetBytes;
	}

	private function reserveFrameVertexBytes(byteCount:Int, operation:String):Int
	{
		if (byteCount <= 0)
		{
			throw new RenderError("Graphaxe Vulkan cannot reserve empty " + operation + ".");
		}
		var offsetBytes = alignFrameUploadOffset(batchVertexWriteCursorBytes);
		var requiredEndBytes = offsetBytes + byteCount;
		if (batchVertexBuffer == null || batchVertexCapacityBytes < requiredEndBytes)
		{
			replaceFrameVertexBuffer(requiredEndBytes);
			offsetBytes = 0;
			requiredEndBytes = byteCount;
		}
		ensureFrameVertexUploadBytes(requiredEndBytes);
		if (requiredEndBytes > batchVertexUploadDirtyBytes) batchVertexUploadDirtyBytes = requiredEndBytes;
		batchVertexWriteCursorBytes = requiredEndBytes;
		return offsetBytes;
	}

	private function uploadFrameIndexBytes(bytes:Bytes, operation:String):Int
	{
		if (bytes == null || bytes.length <= 0)
		{
			throw new RenderError("Graphaxe Vulkan cannot upload empty " + operation + ".");
		}
		var offsetBytes = alignFrameUploadOffset(batchIndexWriteCursorBytes);
		var requiredEndBytes = offsetBytes + bytes.length;
		if (batchIndexBuffer == null || batchIndexCapacityBytes < requiredEndBytes)
		{
			replaceFrameIndexBuffer(requiredEndBytes);
			offsetBytes = 0;
			requiredEndBytes = bytes.length;
		}
		ensureFrameIndexUploadBytes(requiredEndBytes);
		batchIndexUploadBytes.blit(offsetBytes, bytes, 0, bytes.length);
		if (requiredEndBytes > batchIndexUploadDirtyBytes) batchIndexUploadDirtyBytes = requiredEndBytes;
		batchIndexWriteCursorBytes = requiredEndBytes;
		return offsetBytes;
	}

	private function replaceFrameVertexBuffer(requiredCapacityBytes:Int):Void
	{
		flushFrameVertexUploadBuffer();
		var nextCapacity = nextBufferCapacity(requiredCapacityBytes);
		var nextBuffer = vkDevice.createVertexBuffer(Int64.ofInt(nextCapacity),
			VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT);
		if (nextBuffer == null)
		{
			throw new RenderError("Graphaxe Vulkan failed allocating dynamic vertex upload buffer: " + VK.getLastError());
		}
		if (!nextBuffer.map(Int64.ofInt(0), Int64.ofInt(nextCapacity)))
		{
			nextBuffer.dispose(true);
			throw new RenderError("Graphaxe Vulkan failed mapping dynamic vertex upload buffer: " + VK.getLastError());
		}
		var previousBuffer = batchVertexBuffer;
		batchVertexBuffer = nextBuffer;
		batchVertexCapacityBytes = nextCapacity;
		batchVertexWriteCursorBytes = 0;
		batchVertexUploadBytes = Bytes.alloc(nextCapacity);
		batchVertexUploadDirtyBytes = 0;
		if (previousBuffer != null) deferFrameBufferDisposal(previousBuffer);
	}

	private function replaceFrameIndexBuffer(requiredCapacityBytes:Int):Void
	{
		flushFrameIndexUploadBuffer();
		var nextCapacity = nextBufferCapacity(requiredCapacityBytes);
		var nextBuffer = vkDevice.createIndexBuffer(Int64.ofInt(nextCapacity),
			VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT);
		if (nextBuffer == null)
		{
			throw new RenderError("Graphaxe Vulkan failed allocating dynamic index upload buffer: " + VK.getLastError());
		}
		if (!nextBuffer.map(Int64.ofInt(0), Int64.ofInt(nextCapacity)))
		{
			nextBuffer.dispose(true);
			throw new RenderError("Graphaxe Vulkan failed mapping dynamic index upload buffer: " + VK.getLastError());
		}
		var previousBuffer = batchIndexBuffer;
		batchIndexBuffer = nextBuffer;
		batchIndexCapacityBytes = nextCapacity;
		batchIndexWriteCursorBytes = 0;
		batchIndexUploadBytes = Bytes.alloc(nextCapacity);
		batchIndexUploadDirtyBytes = 0;
		if (previousBuffer != null) deferFrameBufferDisposal(previousBuffer);
	}

	private function ensureFrameVertexUploadBytes(requiredCapacityBytes:Int):Void
	{
		if (batchVertexUploadBytes == null || batchVertexUploadBytes.length < requiredCapacityBytes)
		{
			batchVertexUploadBytes = Bytes.alloc(nextBufferCapacity(requiredCapacityBytes));
		}
	}

	private function ensureFrameIndexUploadBytes(requiredCapacityBytes:Int):Void
	{
		if (batchIndexUploadBytes == null || batchIndexUploadBytes.length < requiredCapacityBytes)
		{
			batchIndexUploadBytes = Bytes.alloc(nextBufferCapacity(requiredCapacityBytes));
		}
	}

	private function flushFrameUploadBuffers():Void
	{
		flushFrameVertexUploadBuffer();
		flushFrameIndexUploadBuffer();
		flushColorMatrixUniformRing();
		flushFilterUniformRing();
	}

	private function flushFrameVertexUploadBuffer():Void
	{
		if (batchVertexUploadDirtyBytes <= 0) return;
		if (batchVertexBuffer == null || batchVertexUploadBytes == null
			|| !batchVertexBuffer.writeBytes(batchVertexUploadBytes, 0, batchVertexUploadDirtyBytes, Int64.ofInt(0)))
		{
			throw new RenderError("Graphaxe Vulkan failed uploading dynamic vertex buffer: " + VK.getLastError());
		}
		batchVertexUploadDirtyBytes = 0;
	}

	private function flushFrameIndexUploadBuffer():Void
	{
		if (batchIndexUploadDirtyBytes <= 0) return;
		if (batchIndexBuffer == null || batchIndexUploadBytes == null
			|| !batchIndexBuffer.writeBytes(batchIndexUploadBytes, 0, batchIndexUploadDirtyBytes, Int64.ofInt(0)))
		{
			throw new RenderError("Graphaxe Vulkan failed uploading dynamic index buffer: " + VK.getLastError());
		}
		batchIndexUploadDirtyBytes = 0;
	}

	private function flushColorMatrixUniformRing():Void
	{
		if (colorMatrixUniformRingDirtyBytes <= 0) return;
		if (colorMatrixUniformRingBuffer == null || colorMatrixUniformRingBytes == null
			|| !colorMatrixUniformRingBuffer.writeBytes(colorMatrixUniformRingBytes, 0, colorMatrixUniformRingDirtyBytes, Int64.ofInt(0)))
		{
			throw new RenderError("Graphaxe Vulkan failed uploading color-matrix uniform ring: " + VK.getLastError());
		}
		colorMatrixUniformRingDirtyBytes = 0;
	}

	private function flushFilterUniformRing():Void
	{
		if (filterUniformRingDirtyBytes <= 0) return;
		if (filterUniformRingBuffer == null || filterUniformRingBytes == null
			|| !filterUniformRingBuffer.writeBytes(filterUniformRingBytes, 0, filterUniformRingDirtyBytes, Int64.ofInt(0)))
		{
			throw new RenderError("Graphaxe Vulkan failed uploading filter uniform ring: " + VK.getLastError());
		}
		filterUniformRingDirtyBytes = 0;
	}

	private inline function resetFrameUploadCursors():Void
	{
		batchVertexWriteCursorBytes = 0;
		batchIndexWriteCursorBytes = 0;
		batchVertexOffsetBytes = 0;
		batchIndexOffsetBytes = 0;
		batchVertexUploadDirtyBytes = 0;
		batchIndexUploadDirtyBytes = 0;
		colorMatrixUniformRingDirtyBytes = 0;
		filterUniformRingDirtyBytes = 0;
	}

	private inline function resetDescriptorCursors():Void
	{
		colorMatrixDescriptorCursor = 0;
		filterDescriptorCursor = 0;
		fxaaDescriptorCursor = 0;
		sdfDescriptorCursor = 0;
		multiSamplerDescriptorCursor = 0;
		textureArrayDescriptorCursor = 0;
		sdfMultiSamplerDescriptorCursor = 0;
		sdfTextureArrayDescriptorCursor = 0;
		videoYuvDescriptorCursor = 0;
		shaderMaterialDescriptorCursor = 0;
	}

	/** A whole number of plain vertices, as quads are drawn by the number of their first one, whatever was written before them. */
	private static inline function alignFrameUploadOffset(offset:Int):Int
	{
		return (offset + QUAD_VERTEX_STRIDE_BYTES - 1) & ~(QUAD_VERTEX_STRIDE_BYTES - 1);
	}

	private inline function alignedUniformStride(byteCount:Int):Int
	{
		var alignment = uniformRingAlignment();
		var remainder = byteCount % alignment;
		return remainder == 0 ? byteCount : byteCount + (alignment - remainder);
	}

	private inline function uniformRingAlignment():Int
	{
		if (physicalDevice == null)
		{
			return 256;
		}
		var value = physicalDevice.minUniformBufferOffsetAlignment;
		if (value.high != 0 || value.low <= 0)
		{
			return 256;
		}
		return value.low;
	}

	private static function createQuadIndexBytes():Bytes
	{
		return createCanonicalQuadIndexBytes(6);
	}

	private static function createCanonicalQuadIndexBytes(indexCount:Int):Bytes
	{
		var indices = Bytes.alloc(indexCount * 2);
		writeCanonicalQuadIndexBytes(indices, indexCount);
		return indices;
	}

	private function canonicalQuadIndices(count:Int):UInt16Array
	{
		if (canonicalIndices == null || canonicalIndices.length < count)
		{
			var length = canonicalIndices != null ? canonicalIndices.length : 384;
			while (length < count) length *= 2;
			canonicalIndices = new UInt16Array(length);
			for (index in 0...length) canonicalIndices[index] = Std.int(index / 6) * 4 + QUAD_CORNERS[index % 6];
		}
		return canonicalIndices;
	}

	private static function writeCanonicalQuadIndexBytes(indices:Bytes, indexCount:Int):Void
	{
		var quadCount = Std.int(indexCount / 6);
		for (quadIndex in 0...quadCount)
		{
			var vertexOffset = quadIndex * 4;
			var indexOffset = quadIndex * 12;
			indices.setUInt16(indexOffset, vertexOffset);
			indices.setUInt16(indexOffset + 2, vertexOffset + 1);
			indices.setUInt16(indexOffset + 4, vertexOffset + 2);
			indices.setUInt16(indexOffset + 6, vertexOffset);
			indices.setUInt16(indexOffset + 8, vertexOffset + 2);
			indices.setUInt16(indexOffset + 10, vertexOffset + 3);
		}
	}

	private static function createParticleUnitVertexBytes():Bytes
	{
		var vertices = Bytes.alloc(PARTICLE_UNIT_VERTEX_BUFFER_BYTES);
		writeParticleUnitVertex(vertices, 0, 0.0, 0.0, 0.0, 0.0);
		writeParticleUnitVertex(vertices, 1, 1.0, 0.0, 1.0, 0.0);
		writeParticleUnitVertex(vertices, 2, 1.0, 1.0, 1.0, 1.0);
		writeParticleUnitVertex(vertices, 3, 0.0, 1.0, 0.0, 1.0);
		return vertices;
	}

	private static inline function writeParticleUnitVertex(bytes:Bytes, vertexIndex:Int, x:Float, y:Float, u:Float, v:Float):Void
	{
		var offset = vertexIndex * PARTICLE_UNIT_VERTEX_STRIDE_BYTES;
		bytes.setFloat(offset, x);
		bytes.setFloat(offset + 4, y);
		bytes.setFloat(offset + 8, u);
		bytes.setFloat(offset + 12, v);
	}

	private static inline function toU(texture:Texture, first:Bool, rotated:Bool):Float
	{
		return first ? texture.u1 : texture.u2;
	}

	private static inline function toV(texture:Texture, first:Bool, rotated:Bool):Float
	{
		return first ? texture.v1 : texture.v2;
	}

	private static inline function sampleVForTexture(texture:Texture, v:Float):Float
	{
		return textureUsesGraphaxeRenderTargetV(texture) ? 1.0 - v : v;
	}

	private static inline function textureUsesGraphaxeRenderTargetV(texture:Texture):Bool
	{
		return texture != null && texture.data != null && texture.data.renderTarget != null;
	}

	private static function samplerKey(state:SamplerState):String
	{
		return state != null ? state.getBatchKey() : "default";
	}

	private static function resolveSdfSamplerState(samplerState:SamplerState, material:SDFMaterial):SamplerState
	{
		var resolved = samplerState != null ? samplerState : (material != null ? material.samplerState : null);
		if (resolved == null || resolved.smoothingMode == SamplerState.MODE_NONE)
		{
			return new SamplerState(TextureSmoothing.BILINEAR, resolved != null && resolved.repeat);
		}
		return resolved;
	}

	private static function getMultiSamplerTextureCount(textures:Array<Texture>):Int
	{
		return textures != null ? textures.length : 0;
	}

	private static function resolveMultiSamplerTexture(textures:Array<Texture>, index:Int):Texture
	{
		if (textures != null && index >= 0 && index < textures.length && textures[index] != null)
		{
			return textures[index];
		}
		return Texture.sharedWhitePixel();
	}

	private static function firstMultiSamplerTexture(textures:Array<Texture>):Texture
	{
		return resolveMultiSamplerTexture(textures, 0);
	}

	private static function resolveMultiSamplerSelector(selectors:Float32Array, selectorCount:Int, vertexID:Int, activeTextureCount:Int):Int
	{
		var slot = selectors != null && vertexID >= 0 && vertexID < selectorCount ? Std.int(selectors[vertexID] + 0.5) : 0;
		var maxSlot = activeTextureCount > 0 ? activeTextureCount - 1 : 0;
		if (maxSlot >= VULKAN_BATCH_TEXTURE_SLOTS) maxSlot = VULKAN_BATCH_TEXTURE_SLOTS - 1;
		if (slot < 0) return 0;
		return slot > maxSlot ? maxSlot : slot;
	}

	private static function resolveTextureArrayLayerSelector(selectors:Float32Array, selectorCount:Int, vertexID:Int, layerCount:Int):Int
	{
		var layer = selectors != null && vertexID >= 0 && vertexID < selectorCount ? Std.int(selectors[vertexID] + 0.5) : 0;
		var maxLayer = layerCount > 0 ? layerCount - 1 : 0;
		if (layer < 0) return 0;
		return layer > maxLayer ? maxLayer : layer;
	}

	private static function texturePmaValue(texture:Texture):Float
	{
		return texture != null && texture.data != null && texture.data.premultipliedAlpha ? 1.0 : 0.0;
	}

	private function prepareTextureResourceForSampler(texture:Texture, samplerState:SamplerState, operation:String):VulkanTextureResource
	{
		var textureHandle = prepareTexture(texture);
		if (textureHandle == null || textureHandle.native == null)
		{
			throw new RenderError("Graphaxe Vulkan failed preparing a " + operation + " texture: " + describeLastTexturePrepareFailure(texture));
		}
		var resource:VulkanTextureResource = cast textureHandle.native;
		var samplerKeyValue = samplerKey(samplerState);
		if (!resource.hasSampler(samplerKeyValue))
		{
			var sampler = createSampler(samplerState);
			if (sampler == null)
			{
				throw new RenderError("Graphaxe Vulkan failed creating a " + operation + " sampler: " + VK.getLastError());
			}
			resource.setSampler(samplerKeyValue, sampler);
		}
		return resource;
	}

	private function pushQuadConstants(texture:Texture):Bool
	{
		var bytes = Bytes.alloc(QUAD_PUSH_CONSTANT_BYTES);
		bytes.setFloat(0, copiesTexels || texture != null && texture.data != null && texture.data.premultipliedAlpha ? 1.0 : 0.0);
		bytes.setFloat(4, currentMaskDrawMode ? 1.0 : 0.0);
		bytes.setFloat(8, 0.0);
		bytes.setFloat(12, 0.0);
		return renderCommandBuffer.pushConstants(quadPipelineLayout, VK.SHADER_STAGE_FRAGMENT_BIT, bytes);
	}

	private function pushQuadConstantsCached(texture:Texture):Bool
	{
		var pma = copiesTexels ? 1.0 : texturePmaValue(texture);
		var mask = currentMaskDrawMode;
		if (lastQuadPushConstantsValid && lastQuadPushConstantsLayout == quadPipelineLayout && lastQuadPushConstantsPma == pma
			&& lastQuadPushConstantsMask == mask)
		{
			return true;
		}
		if (!pushQuadConstants(texture)) return false;
		lastQuadPushConstantsLayout = quadPipelineLayout;
		lastQuadPushConstantsMask = mask;
		lastQuadPushConstantsPma = pma;
		lastQuadPushConstantsValid = true;
		return true;
	}

	private function pushMultiSamplerConstants(textures:Array<Texture>):Bool
	{
		var bytes = Bytes.alloc(MULTI_SAMPLER_PUSH_CONSTANT_BYTES);
		var activeTextureCount = getMultiSamplerTextureCount(textures);
		bytes.setFloat(0, currentMaskDrawMode ? 1.0 : 0.0);
		bytes.setFloat(4, activeTextureCount);
		bytes.setFloat(8, 0.0);
		bytes.setFloat(12, 0.0);
		for (slot in 0...VULKAN_BATCH_TEXTURE_SLOTS)
		{
			var texture = resolveMultiSamplerTexture(textures, slot < activeTextureCount ? slot : 0);
			bytes.setFloat(16 + slot * 4, texturePmaValue(texture));
		}
		return renderCommandBuffer.pushConstants(multiSamplerPipelineLayout, VK.SHADER_STAGE_FRAGMENT_BIT, bytes);
	}

	private function pushTextureArrayConstants(family:TextureArrayFamily):Bool
	{
		var bytes = Bytes.alloc(QUAD_PUSH_CONSTANT_BYTES);
		bytes.setFloat(0, family != null && family.premultipliedAlpha ? 1.0 : 0.0);
		bytes.setFloat(4, currentMaskDrawMode ? 1.0 : 0.0);
		bytes.setFloat(8, family != null ? family.layerCount : 1);
		bytes.setFloat(12, 0.0);
		return renderCommandBuffer.pushConstants(textureArrayPipelineLayout, VK.SHADER_STAGE_FRAGMENT_BIT, bytes);
	}

	private function pushParticleSingleConstants(texture:Texture):Bool
	{
		var bytes = createParticlePushConstants();
		bytes.setFloat(16, texturePmaValue(texture));
		bytes.setFloat(20, currentMaskDrawMode ? 1.0 : 0.0);
		bytes.setFloat(24, 1.0);
		bytes.setFloat(28, textureUsesGraphaxeRenderTargetV(texture) ? 1.0 : 0.0);
		return renderCommandBuffer.pushConstants(particlePipelineLayout, VK.SHADER_STAGE_VERTEX_BIT | VK.SHADER_STAGE_FRAGMENT_BIT, bytes);
	}

	private function pushParticleMultiSamplerConstants(textures:Array<Texture>):Bool
	{
		var bytes = createParticlePushConstants();
		var activeTextureCount = getMultiSamplerTextureCount(textures);
		bytes.setFloat(16, 0.0);
		bytes.setFloat(20, currentMaskDrawMode ? 1.0 : 0.0);
		bytes.setFloat(24, activeTextureCount);
		bytes.setFloat(28, textureUsesGraphaxeRenderTargetV(resolveMultiSamplerTexture(textures, 0)) ? 1.0 : 0.0);
		for (slot in 0...VULKAN_BATCH_TEXTURE_SLOTS)
		{
			var texture = resolveMultiSamplerTexture(textures, slot < activeTextureCount ? slot : 0);
			writeParticleTextureSlotConstants(bytes, slot, texture);
		}
		return renderCommandBuffer.pushConstants(particleMultiPipelineLayout, VK.SHADER_STAGE_VERTEX_BIT | VK.SHADER_STAGE_FRAGMENT_BIT, bytes);
	}

	private function pushParticleTextureArrayConstants(family:TextureArrayFamily):Bool
	{
		var bytes = createParticlePushConstants();
		bytes.setFloat(16, family != null && family.premultipliedAlpha ? 1.0 : 0.0);
		bytes.setFloat(20, currentMaskDrawMode ? 1.0 : 0.0);
		bytes.setFloat(24, family != null ? family.layerCount : 1);
		bytes.setFloat(28, 0.0);
		return renderCommandBuffer.pushConstants(particleArrayPipelineLayout, VK.SHADER_STAGE_VERTEX_BIT | VK.SHADER_STAGE_FRAGMENT_BIT, bytes);
	}

	private function createParticlePushConstants():Bytes
	{
		var bytes = Bytes.alloc(PARTICLE_PUSH_CONSTANT_BYTES);
		bytes.setFloat(0, currentViewport != null ? currentViewport.width : 0.0);
		bytes.setFloat(4, currentViewport != null ? currentViewport.height : 0.0);
		return bytes;
	}

	private static inline function writeParticleTextureSlotConstants(bytes:Bytes, slot:Int, texture:Texture):Void
	{
		bytes.setFloat(32 + slot * 4, texturePmaValue(texture));
	}

	private function pushVideoYuvConstants():Bool
	{
		var bytes = Bytes.alloc(QUAD_PUSH_CONSTANT_BYTES);
		bytes.setFloat(0, 0.0);
		bytes.setFloat(4, currentMaskDrawMode ? 1.0 : 0.0);
		bytes.setFloat(8, 0.0);
		bytes.setFloat(12, 0.0);
		return renderCommandBuffer.pushConstants(videoYuvPipelineLayout, VK.SHADER_STAGE_FRAGMENT_BIT, bytes);
	}

	private static inline function clampUnit(value:Float):Float
	{
		return value < 0.0 ? 0.0 : (value > 1.0 ? 1.0 : value);
	}

	private static inline function nextBufferCapacity(requiredBytes:Int):Int
	{
		var capacity = 256;
		while (capacity < requiredBytes) capacity <<= 1;
		return capacity;
	}

	private inline function canSampleTexture(texture:Texture):Bool
	{
		if (texture == null || texture.data == null || texture.data.isCompressed())
		{
			return false;
		}
		if (texture.data.renderTarget != null)
		{
			return true;
		}
		return texture.data.pixels != null || writtenOnTheCard(texture.data) != null;
	}

	/** What this has of a texture that was drawn onto, whose pixels are in no other place. */
	private function writtenOnTheCard(data:TextureData):VulkanTextureResource
	{
		if (data.pixels != null || data.renderTarget != null || textureHandles == null) return null;
		var handle = textureHandles.get(data);
		return handle != null && !textureHandleNeedsRefresh(handle, data) ? cast handle.native : null;
	}

	private inline function isActiveRenderTargetTexture(texture:Texture):Bool
	{
		return currentRenderTargetResource != null
			&& texture != null
			&& texture.data != null
			&& texture.data.renderTarget != null
			&& texture.data.renderTarget.__nativeHandle == currentRenderTargetResource;
	}

	private function createSampler(state:SamplerState):VKSampler
	{
		var filter = state != null && state.smoothingMode == SamplerState.MODE_NONE ? VK.FILTER_NEAREST : VK.FILTER_LINEAR;
		var mipmapMode = state != null && state.smoothingMode == SamplerState.MODE_NONE ? VK.SAMPLER_MIPMAP_MODE_NEAREST : VK.SAMPLER_MIPMAP_MODE_LINEAR;
		var addressMode = state != null && state.repeat ? VK.SAMPLER_ADDRESS_MODE_REPEAT : VK.SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE;
		return vkDevice.createSampler(filter, addressMode, mipmapMode);
	}

	private function createArraySampler(state:SamplerState):VKSampler
	{
		var filter = state != null && state.smoothingMode == SamplerState.MODE_NONE ? VK.FILTER_NEAREST : VK.FILTER_LINEAR;
		var mipmapMode = state != null && state.smoothingMode == SamplerState.MODE_NONE ? VK.SAMPLER_MIPMAP_MODE_NEAREST : VK.SAMPLER_MIPMAP_MODE_LINEAR;
		return vkDevice.createSampler(filter, VK.SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE, mipmapMode);
	}

	private function recordUnsupportedDraw(operation:String, kind:RenderBatchKind, texture:Texture, blendMode:BlendMode, ?material:Material,
			?samplerState:SamplerState, drawCount:Int = 1, ?descriptorOverride:ShaderDescriptor, ?unsupportedReason:String):Void
	{
		markRetainedCaptureUnsupported();
		drawCallCount++;
		switch (operation)
		{
			case "drawTexturedQuad":
				renderedQuadCount++;
				if (profilingEnabled) frameMetrics.texturedQuadDrawCalls++;
			case "drawMeshBatch", "drawMeshBatch:ShaderMaterial":
				if (profilingEnabled) frameMetrics.meshBatchDrawCalls++;
			case "drawFastQuadMesh":
				if (profilingEnabled) frameMetrics.fastQuadDrawCalls++;
			default:
		}
		if (profilingEnabled && texture != null)
		{
			frameMetrics.textureBindCount++;
			if (texture.data != null && texture.data.renderTarget != null)
			{
				frameMetrics.renderTargetTextureBindCount++;
			}
		}
		var resolvedMaterial = material;
		if (resolvedMaterial == null && texture != null)
		{
			resolvedMaterial = new Material(texture);
			if (samplerState != null) resolvedMaterial.samplerState.copyFrom(samplerState);
		}
		plan.add(new gx.rendering.RenderBatchPlan(
			kind,
			drawCount > 0 ? drawCount : 1,
			resolvedMaterial,
			texture,
			samplerState,
			descriptorOverride != null ? descriptorOverride : RenderDescriptorTools.describeMaterial(resolvedMaterial, "gx.vulkan." + kind),
			RenderDescriptorTools.describeTexture(texture, "gx.vulkan." + kind),
			blendMode
		));
		frameMetrics.unsupportedDrawCalls += drawCount > 0 ? drawCount : 1;
		frameMetrics.unsupportedDrawBatches++;
		#if graphaxe_vulkan_strict_unsupported_draws
		unsupported(operation, unsupportedReason);
		#end
	}

	private inline function unsupported(operation:String, ?reason:String):Void
	{
		var suffix = reason != null && reason.length > 0 ? " " + reason : "";
		throw new RenderError("Graphaxe Vulkan renderer bring-up does not yet implement `" + operation + "`." + suffix);
	}

	private function buildSummary():String
	{
		var summary = "resolved " + resolvedGraphicsProfile.getLabel() + " | detected " + detectedGraphicsProfile.getLabel() + " | backend vulkan";
		if (rendererInfo != null && rendererInfo.length > 0) summary += " | " + rendererInfo;
		return summary;
	}

	private function physicalDeviceSummary():String
	{
		if (physicalDevice == null)
		{
			return "";
		}
		return physicalDevice.name + " | api " + physicalDevice.apiVersionString + " | type " + physicalDevice.deviceTypeName + " | swapchain "
			+ swapchain.width + "x" + swapchain.height + " | present " + presentModeName(swapchain.presentMode);
	}

	private static inline function presentModeName(value:Int):String
	{
		return switch (value)
		{
			case VK.PRESENT_MODE_IMMEDIATE_KHR: "immediate";
			case VK.PRESENT_MODE_MAILBOX_KHR: "mailbox";
			case VK.PRESENT_MODE_FIFO_KHR: "fifo";
			case VK.PRESENT_MODE_FIFO_RELAXED_KHR: "fifo-relaxed";
			default: Std.string(value);
		};
	}

	private static inline function colorChannel(value:Int, shift:Int):Float
	{
		return ((value >> shift) & 0xFF) / 255.0;
	}

	private static inline function renderTargetUsesPremultipliedClear(target:RenderTarget):Bool
	{
		return target != null && target.texture != null && target.texture.data != null && target.texture.data.premultipliedAlpha;
	}

	private static inline function nowUs():Float
	{
		return TimeTools.nowMicroseconds();
	}
}

private class VulkanVideoPlaneResources
{
	public var y:VulkanTextureResource;
	public var uv:VulkanTextureResource;

	public function new(y:VulkanTextureResource, uv:VulkanTextureResource)
	{
		this.y = y;
		this.uv = uv;
	}
}
