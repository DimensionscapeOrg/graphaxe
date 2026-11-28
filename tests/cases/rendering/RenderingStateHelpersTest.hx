package cases.rendering;

import gx.display.BlendMode;
import gx.gpu.GPUBackend;
import gx.rendering.AntialiasMode;
import gx.rendering.AntialiasModeTools;
import gx.rendering.BlendState;
import gx.rendering.DepthStencilState;
import gx.rendering.FXAAQuality;
import gx.rendering.FXAAQualityTools;
import gx.rendering.GraphicsProfile;
import gx.rendering.IndexData;
import gx.rendering.Material;
import gx.rendering.RenderPhaseMetrics;
import gx.rendering.RenderDescriptorTools;
import gx.rendering.RenderProgramKeyTools;
import gx.rendering.RenderState;
import gx.rendering.RenderStats;
import gx.rendering.SamplerState;
import gx.rendering.SDFMaterial;
import gx.rendering.ShaderEffect;
import gx.rendering.ShaderMaterial;
import gx.rendering.SMAAQuality;
import gx.rendering.SMAAQualityTools;
import gx.rendering.TextureBatchMode;
import gx.rendering.TriangleCulling;
import gx.rendering.VertexData;
import gx.rendering.VertexDataAttribute;
import gx.rendering.VertexDataFormat;
import gx.textures.TextureBatchMode as TextureAtlasBatchMode;
import gx.textures.TextureSmoothing;
import utest.Assert;
import utest.Test;

class RenderingStateHelpersTest extends Test
{
	private var previousDefaultTextureSmoothing:TextureSmoothing;

	public function setup():Void
	{
		previousDefaultTextureSmoothing = TextureSmoothing.defaultTextureSmoothing;
	}

	public function teardown():Void
	{
		TextureSmoothing.defaultTextureSmoothing = previousDefaultTextureSmoothing;
	}

	public function testAntialiasAndFXAAHelpersNormalizeAndFormatConfig():Void
	{
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.OFF, AntialiasModeTools.sanitize(null)));
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.FXAA(FXAAQuality.MEDIUM), AntialiasModeTools.sanitize(AntialiasMode.FXAA(null))));
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.SMAA(SMAAQuality.MEDIUM), AntialiasModeTools.sanitize(AntialiasMode.SMAA(null))));
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.OFF, AntialiasModeTools.sanitize(AntialiasMode.MSAA(1))));
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.MSAA(2), AntialiasModeTools.sanitize(AntialiasMode.MSAA(2))));
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.MSAA(4), AntialiasModeTools.sanitize(AntialiasMode.MSAA(3))));
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.MSAA(8), AntialiasModeTools.sanitize(AntialiasMode.MSAA(7))));
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.MSAA(16), AntialiasModeTools.sanitize(AntialiasMode.MSAA(32))));

		Assert.isFalse(AntialiasModeTools.isEnabled(AntialiasMode.OFF));
		Assert.isTrue(AntialiasModeTools.isEnabled(AntialiasMode.FXAA(FXAAQuality.HIGH)));
		Assert.isTrue(AntialiasModeTools.isEnabled(AntialiasMode.SMAA(SMAAQuality.HIGH)));
		Assert.equals("FXAA High", AntialiasModeTools.getLabel(AntialiasMode.FXAA(FXAAQuality.HIGH)));
		Assert.equals("SMAA High", AntialiasModeTools.getLabel(AntialiasMode.SMAA(SMAAQuality.HIGH)));
		Assert.equals("MSAA 4x", AntialiasModeTools.getLabel(AntialiasMode.MSAA(3)));
		Assert.equals(FXAAQuality.MEDIUM, AntialiasModeTools.getFXAAQuality(AntialiasMode.OFF));
		Assert.equals(FXAAQuality.HIGH, AntialiasModeTools.getFXAAQuality(AntialiasMode.FXAA(FXAAQuality.HIGH)));
		Assert.equals(SMAAQuality.MEDIUM, AntialiasModeTools.getSMAAQuality(AntialiasMode.OFF));
		Assert.equals(SMAAQuality.ULTRA, AntialiasModeTools.getSMAAQuality(AntialiasMode.SMAA(SMAAQuality.ULTRA)));
		Assert.equals(0, AntialiasModeTools.getMSAASamples(AntialiasMode.FXAA(FXAAQuality.LOW)));
		Assert.equals(0, AntialiasModeTools.getMSAASamples(AntialiasMode.SMAA(SMAAQuality.LOW)));
		Assert.equals(8, AntialiasModeTools.getMSAASamples(AntialiasMode.MSAA(6)));
		Assert.equals("AntialiasMode.FXAA(FXAAQuality.ULTRA)", AntialiasModeTools.toCodeLiteral(AntialiasMode.FXAA(FXAAQuality.ULTRA)));
		Assert.equals("AntialiasMode.SMAA(SMAAQuality.ULTRA)", AntialiasModeTools.toCodeLiteral(AntialiasMode.SMAA(SMAAQuality.ULTRA)));
		Assert.equals("AntialiasMode.MSAA(16)", AntialiasModeTools.toCodeLiteral(AntialiasMode.MSAA(15)));

		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.OFF, AntialiasModeTools.coerceDynamic(" off ", AntialiasMode.FXAA(FXAAQuality.LOW))));
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.FXAA(FXAAQuality.MEDIUM), AntialiasModeTools.coerceDynamic("fxaa", null)));
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.FXAA(FXAAQuality.HIGH), AntialiasModeTools.coerceDynamic("fxaa:high", null)));
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.SMAA(SMAAQuality.MEDIUM), AntialiasModeTools.coerceDynamic("smaa", null)));
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.SMAA(SMAAQuality.HIGH), AntialiasModeTools.coerceDynamic("smaa:high", null)));
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.MSAA(8), AntialiasModeTools.coerceDynamic("msaa:8", null)));
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.MSAA(4), AntialiasModeTools.coerceDynamic({ type: "msaa", samples: 3 }, null)));
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.FXAA(FXAAQuality.ULTRA), AntialiasModeTools.coerceDynamic({ type: "fxaa", quality: "ultra" }, null)));
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.SMAA(SMAAQuality.ULTRA), AntialiasModeTools.coerceDynamic({ type: "smaa", quality: "ultra" }, null)));
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.OFF, AntialiasModeTools.coerceDynamic("mystery", null)));

		Assert.equals(FXAAQuality.MEDIUM, FXAAQualityTools.sanitize(null));
		Assert.equals("Low", FXAAQualityTools.getLabel(FXAAQuality.LOW));
		Assert.equals("FXAAQuality.HIGH", FXAAQualityTools.toCodeLiteral(FXAAQuality.HIGH));
		Assert.floatEquals(0.46, FXAAQualityTools.normalized(FXAAQuality.MEDIUM));
		Assert.equals(FXAAQuality.MEDIUM, FXAAQualityTools.coerceDynamic("default", FXAAQuality.LOW));
		Assert.equals(FXAAQuality.ULTRA, FXAAQualityTools.coerceDynamic("max", FXAAQuality.LOW));
		Assert.equals(FXAAQuality.LOW, FXAAQualityTools.coerceDynamic(4, FXAAQuality.ULTRA));
		Assert.equals(FXAAQuality.HIGH, FXAAQualityTools.coerceDynamic(12, FXAAQuality.LOW));
		Assert.equals(FXAAQuality.ULTRA, FXAAQualityTools.coerceDynamic(12.6, FXAAQuality.LOW));
		Assert.equals(FXAAQuality.LOW, FXAAQualityTools.coerceDynamic("mystery", FXAAQuality.LOW));

		Assert.equals(SMAAQuality.MEDIUM, SMAAQualityTools.sanitize(null));
		Assert.equals("Low", SMAAQualityTools.getLabel(SMAAQuality.LOW));
		Assert.equals("SMAAQuality.HIGH", SMAAQualityTools.toCodeLiteral(SMAAQuality.HIGH));
		Assert.floatEquals(0.46, SMAAQualityTools.normalized(SMAAQuality.MEDIUM));
		Assert.floatEquals(0.10, SMAAQualityTools.getEdgeThreshold(SMAAQuality.MEDIUM));
		Assert.equals(16, SMAAQualityTools.getMaxSearchSteps(SMAAQuality.HIGH));
		Assert.equals(SMAAQuality.MEDIUM, SMAAQualityTools.coerceDynamic("default", SMAAQuality.LOW));
		Assert.equals(SMAAQuality.ULTRA, SMAAQualityTools.coerceDynamic("max", SMAAQuality.LOW));
		Assert.equals(SMAAQuality.LOW, SMAAQualityTools.coerceDynamic(4, SMAAQuality.ULTRA));
		Assert.equals(SMAAQuality.HIGH, SMAAQualityTools.coerceDynamic(12, SMAAQuality.LOW));
		Assert.equals(SMAAQuality.ULTRA, SMAAQualityTools.coerceDynamic(12.6, SMAAQuality.LOW));
		Assert.equals(SMAAQuality.LOW, SMAAQualityTools.coerceDynamic("mystery", SMAAQuality.LOW));
	}

	public function testGraphicsProfilesExposePublicCapabilityContract():Void
	{
		Assert.equals("Auto", GraphicsProfile.AUTO.getLabel());
		Assert.equals("Baseline Constrained", GraphicsProfile.BASELINE_CONSTRAINED.getLabel());
		Assert.equals("Standard Extended", GraphicsProfile.STANDARD_EXTENDED.getLabel());

		Assert.equals(-1, GraphicsProfile.AUTO.getRank());
		Assert.equals(0, GraphicsProfile.BASELINE_CONSTRAINED.getRank());
		Assert.equals(3, GraphicsProfile.STANDARD.getRank());
		Assert.equals(5, GraphicsProfile.STANDARD_FULL.getRank());

		Assert.isFalse(GraphicsProfile.BASELINE.supportsTextureArrays());
		Assert.isTrue(GraphicsProfile.STANDARD.supportsTextureArrays());
		Assert.equals(2, GraphicsProfile.BASELINE_CONSTRAINED.getTextureSlotCap());
		Assert.equals(4, GraphicsProfile.BASELINE.getTextureSlotCap());
		Assert.equals(4, GraphicsProfile.STANDARD_CONSTRAINED.getTextureSlotCap());
		Assert.equals(8, GraphicsProfile.STANDARD.getTextureSlotCap());
		Assert.equals(16, GraphicsProfile.STANDARD_EXTENDED.getTextureSlotCap());
		Assert.equals(32, GraphicsProfile.STANDARD_FULL.getTextureSlotCap());

		Assert.equals(GraphicsProfile.STANDARD_CONSTRAINED, GraphicsProfile.resolveValidatedStandardTier(7));
		Assert.equals(GraphicsProfile.STANDARD, GraphicsProfile.resolveValidatedStandardTier(8));
		Assert.equals(GraphicsProfile.STANDARD_EXTENDED, GraphicsProfile.resolveValidatedStandardTier(16));
		Assert.equals(GraphicsProfile.STANDARD_FULL, GraphicsProfile.resolveValidatedStandardTier(40));

		Assert.isTrue(GraphicsProfile.STANDARD_FULL.canSatisfy(GraphicsProfile.STANDARD));
		Assert.isFalse(GraphicsProfile.BASELINE.canSatisfy(GraphicsProfile.STANDARD));
		Assert.isTrue(GraphicsProfile.BASELINE.canSatisfy(GraphicsProfile.AUTO));
		Assert.isTrue(GraphicsProfile.BASELINE.canSatisfy(null));
	}

	public function testSamplerStateTextureSmoothingAndRenderEnumsStayStable():Void
	{
		Assert.equals("unknown", GPUBackend.UNKNOWN);
		Assert.equals("opengl", GPUBackend.OPENGL);
		Assert.equals("vulkan", GPUBackend.VULKAN);
		Assert.equals("webgl", GPUBackend.WEBGL);
		Assert.equals(0, TextureBatchMode.SINGLE);
		Assert.equals(1, TextureBatchMode.MULTI_SAMPLER);
		Assert.equals(2, TextureBatchMode.TEXTURE_ARRAY);
		Assert.equals("STANDARD", Std.string(TextureAtlasBatchMode.STANDARD));
		Assert.equals("ADVANCED", Std.string(TextureAtlasBatchMode.ADVANCED));
		Assert.equals(0, TriangleCulling.NONE);
		Assert.equals(1, TriangleCulling.FRONT);
		Assert.equals(2, TriangleCulling.BACK);
		Assert.equals(3, TriangleCulling.BOTH);
		Assert.equals(3, TriangleCulling.FRONT_AND_BACK);

		Assert.isTrue(BlendMode.isValid(BlendMode.NORMAL));
		Assert.isFalse(BlendMode.isValid(cast "glow"));
		Assert.isTrue(BlendMode.requiresBackdrop(BlendMode.OVERLAY));
		Assert.isFalse(BlendMode.requiresBackdrop(BlendMode.ADD));
		Assert.isTrue(BlendMode.isAdvanced(BlendMode.COLOR_BURN));
		Assert.isTrue(BlendMode.isFixedFunction(BlendMode.SCREEN));
		Assert.isFalse(BlendMode.isFixedFunction(BlendMode.SOFTLIGHT));
		Assert.equals(BlendMode.NORMAL, BlendMode.toRenderMode(BlendMode.HARDLIGHT));
		Assert.equals(BlendMode.ADD, BlendMode.toRenderMode(BlendMode.ADD));
		Assert.equals(BlendMode.NORMAL, BlendMode.toRenderMode(null));

		TextureSmoothing.defaultTextureSmoothing = TextureSmoothing.TRILINEAR;
		Assert.isTrue(TextureSmoothing.isValid(TextureSmoothing.NONE));
		Assert.isFalse(TextureSmoothing.isValid(cast "sharp"));
		Assert.equals(TextureSmoothing.TRILINEAR, TextureSmoothing.resolve(cast "sharp"));
		TextureSmoothing.defaultTextureSmoothing = cast "sharp";
		Assert.equals(TextureSmoothing.BILINEAR, TextureSmoothing.defaultTextureSmoothing);

		var sampler = new SamplerState();
		Assert.equals(TextureSmoothing.BILINEAR, sampler.smoothing);
		Assert.equals(SamplerState.MODE_BILINEAR, sampler.smoothingMode);
		Assert.isFalse(sampler.repeat);
		Assert.equals("bilinear:clamp", sampler.getBatchKey());

		sampler.smoothing = TextureSmoothing.NONE;
		sampler.repeat = true;
		Assert.equals(SamplerState.MODE_NONE, sampler.smoothingMode);
		Assert.equals("none:repeat", sampler.getBatchKey());

		var copy = sampler.clone();
		Assert.isTrue(copy != sampler);
		Assert.equals(TextureSmoothing.NONE, copy.smoothing);
		Assert.equals(SamplerState.MODE_NONE, copy.smoothingMode);
		Assert.isTrue(copy.repeat);
		Assert.isTrue(copy.equals(sampler));

		var other = new SamplerState(TextureSmoothing.TRILINEAR);
		sampler.copyFrom(other);
		Assert.equals(TextureSmoothing.TRILINEAR, sampler.smoothing);
		Assert.equals(SamplerState.MODE_TRILINEAR, sampler.smoothingMode);
		Assert.isFalse(sampler.repeat);
		Assert.isFalse(copy.equals(sampler));

		var blendState = new BlendState(BlendMode.MULTIPLY);
		var depthStencilState = new DepthStencilState(true, true);
		Assert.equals(BlendMode.MULTIPLY, blendState.mode);
		Assert.isTrue(depthStencilState.depthTest);
		Assert.isTrue(depthStencilState.stencilTest);
	}

	public function testVertexFormatsAndRenderMetricsPreserveLayoutAndCounters():Void
	{
		var customAttribute = new VertexDataAttribute("weights", 8, 4);
		Assert.equals("weights", customAttribute.name);
		Assert.equals(8, customAttribute.offset);
		Assert.equals(4, customAttribute.size);
		Assert.equals("a_weights", customAttribute.getShaderAttributeName());
		Assert.equals("a_position", new VertexDataAttribute(VertexDataFormat.ATTRIBUTE_POSITION, 0, 2).getShaderAttributeName());
		Assert.equals("a_texCoord", new VertexDataAttribute(VertexDataFormat.ATTRIBUTE_TEX_COORDS, 2, 2).getShaderAttributeName());
		Assert.equals("a_color", new VertexDataAttribute(VertexDataFormat.ATTRIBUTE_COLOR, 4, 4).getShaderAttributeName());

		var format = VertexDataFormat.custom([
			new VertexDataAttribute(VertexDataFormat.ATTRIBUTE_POSITION, 0, 2),
			new VertexDataAttribute("weights", 2, 4),
			null
		], 6);
		var sameLayout = new VertexDataFormat([
			new VertexDataAttribute(VertexDataFormat.ATTRIBUTE_POSITION, 0, 2),
			new VertexDataAttribute("weights", 2, 4)
		], 6);

		Assert.equals(6, format.stride);
		Assert.equals("6|position:0:2|weights:2:4", format.signature);
		Assert.isTrue(format.getAttribute("weights") != null);
		Assert.isNull(format.getAttribute("missing"));
		Assert.isFalse(format.isStandard());
		Assert.isTrue(format.matches(sameLayout));
		Assert.equals("weights", format.requireAttribute("weights").name);

		var standard = VertexDataFormat.STANDARD;
		Assert.isTrue(standard.isStandard());
		Assert.equals(8, standard.stride);
		Assert.equals(VertexDataFormat.ATTRIBUTE_POSITION, standard.requireAttribute(VertexDataFormat.ATTRIBUTE_POSITION).name);
		Assert.equals(VertexDataFormat.ATTRIBUTE_TEX_COORDS, standard.requireAttribute(VertexDataFormat.ATTRIBUTE_TEX_COORDS).name);
		Assert.equals(VertexDataFormat.ATTRIBUTE_COLOR, standard.requireAttribute(VertexDataFormat.ATTRIBUTE_COLOR).name);

		var threw = false;
		try
		{
			format.requireAttribute("normal");
		}
		catch (error:Dynamic)
		{
			threw = Std.string(error).indexOf("missing required attribute 'normal'") >= 0;
		}
		Assert.isTrue(threw);

		var phaseA = new RenderPhaseMetrics();
		phaseA.batchSubmitUs = 1.5;
		phaseA.drawSubmitUs = 2.5;
		phaseA.fastQuadDrawCalls = 3;
		phaseA.framebufferSwitchCount = 4;
		phaseA.indexUploadBytes = 5;
		phaseA.indexUploadUs = 6;
		phaseA.meshBatchDrawCalls = 7;
		phaseA.multiBatchPrioritySplitCount = 8;
		phaseA.renderTargetClearCount = 9;
		phaseA.renderTargetTextureBindCount = 10;
		phaseA.retainedReplayDrawCalls = 11;
		phaseA.sceneBuildUs = 12;
		phaseA.singleTextureBatchDrawCalls = 13;
		phaseA.texturedQuadDrawCalls = 14;
		phaseA.textureBindCount = 15;
		phaseA.textureBindUs = 16;
		phaseA.textureResolveUs = 17;
		phaseA.multiTextureBatchDrawCalls = 18;
		phaseA.arrayTextureBatchDrawCalls = 19;
		phaseA.canonicalIndexBatches = 20;
		phaseA.vertexUploadBytes = 21;
		phaseA.vertexUploadUs = 22;

		var phaseB = new RenderPhaseMetrics();
		phaseB.copyFrom(phaseA);
		Assert.floatEquals(1.5, phaseB.batchSubmitUs);
		Assert.equals(19, phaseB.arrayTextureBatchDrawCalls);
		Assert.equals(20, phaseB.canonicalIndexBatches);
		Assert.floatEquals(22, phaseB.vertexUploadUs);

		var phaseC = new RenderPhaseMetrics();
		phaseC.addFrom(phaseA);
		phaseC.addFrom(phaseB);
		Assert.floatEquals(3.0, phaseC.batchSubmitUs);
		Assert.equals(6, phaseC.fastQuadDrawCalls);
		Assert.equals(38, phaseC.arrayTextureBatchDrawCalls);
		Assert.equals(44, phaseC.vertexUploadUs);

		phaseC.reset();
		Assert.floatEquals(0.0, phaseC.batchSubmitUs);
		Assert.equals(0, phaseC.fastQuadDrawCalls);
		Assert.equals(0, phaseC.arrayTextureBatchDrawCalls);
		Assert.floatEquals(0.0, phaseC.vertexUploadUs);

		var statsA = new RenderStats();
		statsA.drawCalls = 2;
		statsA.quads = 8;
		statsA.textureUploads = 1;
		statsA.drawnObjects = 30;
		statsA.skippedObjects = 7;
		statsA.rendererMetrics.copyFrom(phaseA);

		var statsB = new RenderStats();
		statsB.drawCalls = 3;
		statsB.quads = 5;
		statsB.textureUploads = 4;
		statsB.drawnObjects = 12;
		statsB.skippedObjects = 20;
		statsB.rendererMetrics.copyFrom(phaseB);

		statsA.addFrom(statsB);
		Assert.equals(5, statsA.drawCalls);
		Assert.equals(13, statsA.quads);
		Assert.equals(5, statsA.textureUploads);
		Assert.equals(42, statsA.drawnObjects);
		Assert.equals(27, statsA.skippedObjects);
		Assert.floatEquals(3.0, statsA.rendererMetrics.batchSubmitUs);
		Assert.equals(38, statsA.rendererMetrics.arrayTextureBatchDrawCalls);

		statsA.reset();
		Assert.equals(0, statsA.drawCalls);
		Assert.equals(0, statsA.quads);
		Assert.equals(0, statsA.textureUploads);
		Assert.equals(0, statsA.drawnObjects);
		Assert.equals(0, statsA.skippedObjects);
		Assert.floatEquals(0.0, statsA.rendererMetrics.batchSubmitUs);
		Assert.equals(0, statsA.rendererMetrics.arrayTextureBatchDrawCalls);
	}

	public function testRenderDescriptorToolsDescribeSharedMaterialsAndTexturePayloads():Void
	{
		var baseMaterial = new Material();
		var baseDescriptor = RenderDescriptorTools.describeMaterial(baseMaterial);
		Assert.equals("gx.rendering.Material.standard:8|position:0:2|texCoords:2:2|color:4:4", baseDescriptor.key);
		Assert.equals(VertexDataFormat.STANDARD.signature, baseDescriptor.vertexFormat.signature);
		Assert.isFalse(baseDescriptor.usesTexture);
		Assert.isTrue(baseDescriptor.usesVertexColor);

		var shaderEffect = new ShaderEffect("tests.shader.effect");
		var shaderMaterial = new ShaderMaterial(null, shaderEffect);
		var shaderDescriptor = RenderDescriptorTools.describeMaterial(shaderMaterial);
		Assert.equals("tests.shader.effect", shaderDescriptor.key);
		Assert.equals(shaderEffect.getFragmentSource(), shaderDescriptor.fragmentSource);
		Assert.equals("", shaderDescriptor.vertexSource);
		Assert.equals(VertexDataFormat.STANDARD.signature, shaderDescriptor.vertexFormat.signature);

		var sdfMaterial = new SDFMaterial();
		sdfMaterial.mode = SDFMaterial.MODE_GLOW;
		sdfMaterial.multiChannel = true;
		var sdfDescriptor = RenderDescriptorTools.describeMaterial(sdfMaterial);
		Assert.equals(RenderProgramKeyTools.getDistanceFieldProgramKey(TextureBatchMode.SINGLE, SDFMaterial.MODE_GLOW, true, 1, 0), sdfDescriptor.key);
		Assert.equals(VertexDataFormat.STANDARD.signature, sdfDescriptor.vertexFormat.signature);

		var filter = new gx.filters.FragmentFilter();
		var filterDescriptor = RenderDescriptorTools.describeFilter(filter);
		Assert.equals(RenderProgramKeyTools.getFilterProgramKey(filter), filterDescriptor.key);
		Assert.equals(filter.getFragmentShaderSource(), filterDescriptor.fragmentSource);
		Assert.equals("", filterDescriptor.vertexSource);

		var mipMappedData = new gx.textures.TextureData(64, 32, null, true, null, new gx.textures.TextureOptions(1.0, true, true));
		var mipMappedDescriptor = RenderDescriptorTools.describeTextureData(mipMappedData, "tests");
		Assert.equals(64, mipMappedDescriptor.width);
		Assert.equals(32, mipMappedDescriptor.height);
		Assert.isTrue(mipMappedDescriptor.hasMipMaps);
		Assert.isFalse(mipMappedDescriptor.isRenderTarget);
		Assert.equals(1, mipMappedDescriptor.layerCount);
		Assert.isTrue(mipMappedDescriptor.key.indexOf("tests:") == 0);

		var renderTargetData = new gx.textures.TextureData(128, 96, null, true, new gx.rendering.RenderTarget(128, 96, null));
		var renderTargetDescriptor = RenderDescriptorTools.describeTextureData(renderTargetData, "tests");
		Assert.isTrue(renderTargetDescriptor.isRenderTarget);
		Assert.equals(128, renderTargetDescriptor.width);
		Assert.equals(96, renderTargetDescriptor.height);
		Assert.isTrue(renderTargetDescriptor.key.indexOf("renderTarget:") == 0);

		Assert.equals("0:basic:0:1:2", RenderProgramKeyTools.getDistanceFieldProgramKey(TextureBatchMode.SINGLE, "basic", false, 1, 2));
		Assert.equals(
			"1:tests.shader.effect:8|position:0:2|texCoords:2:2|color:4:4:0:3:2:4",
			RenderProgramKeyTools.getShaderMaterialProgramKey(TextureBatchMode.MULTI_SAMPLER, shaderEffect, VertexDataFormat.STANDARD, 3, 2, 4)
		);
	}

	public function testIndexVertexAndRenderStateObjectsCopyAndValidateData():Void
	{
		var indexData = new IndexData(3);
		indexData.setIndex(0, 1);
		indexData.setIndex(1, 2);
		indexData.setIndex(2, 3);
		indexData.addTriangle(4, 5, 6);

		Assert.equals(6, indexData.numIndices);
		Assert.equals(1, indexData.getIndex(0));
		Assert.equals(6, indexData.getIndex(5));

		var indexClone = indexData.clone();
		Assert.isTrue(indexClone != indexData);
		Assert.equals(6, indexClone.numIndices);
		Assert.equals(5, indexClone.getIndex(4));

		var copiedIndices = new IndexData(1);
		indexData.copyTo(copiedIndices, 1, 10);
		Assert.equals(7, copiedIndices.numIndices);
		Assert.equals(11, copiedIndices.getIndex(1));
		Assert.equals(16, copiedIndices.getIndex(6));

		var shrunkIndices = new IndexData();
		shrunkIndices.setNumIndices(-4);
		Assert.equals(0, shrunkIndices.numIndices);
		shrunkIndices.ensureCapacity(5);
		Assert.isTrue(shrunkIndices.rawData.length >= 5);

		var vertices = new VertexData(2);
		vertices.setPosition(0, -2.0, 5.0);
		vertices.setTexCoords(0, 0.25, 0.75);
		vertices.setColor(0, 0x3366CC);
		vertices.setAlpha(0, 0.5);
		vertices.setPosition(1, 4.0, -1.0);
		vertices.setTexCoords(1, 1.0, 0.0);
		vertices.setFloat4(1, 4, 0.1, 0.2, 0.3, 0.4);

		Assert.equals(VertexData.ELEMENTS_PER_VERTEX, vertices.format.stride);
		Assert.equals(0, vertices.getIndexOffset(0));
		Assert.equals(VertexData.ELEMENTS_PER_VERTEX, vertices.getVertexOffset(1));
		Assert.floatEquals(0.5, vertices.getAlpha(0));

		var bounds = vertices.measureBounds();
		Assert.floatEquals(-2.0, bounds.x);
		Assert.floatEquals(-1.0, bounds.y);
		Assert.floatEquals(6.0, bounds.width);
		Assert.floatEquals(6.0, bounds.height);

		var vertexClone = vertices.clone();
		Assert.isTrue(vertexClone != vertices);
		Assert.floatEquals(vertices.rawData[0], vertexClone.rawData[0]);
		vertexClone.setPosition(0, 99.0, 99.0);
		Assert.floatEquals(-2.0, vertices.rawData[0]);

		var vertexTarget = new VertexData(0);
		vertices.copyTo(vertexTarget, 1);
		Assert.equals(3, vertexTarget.numVertices);
		Assert.floatEquals(-2.0, vertexTarget.rawData[8]);
		Assert.floatEquals(5.0, vertexTarget.rawData[9]);
		Assert.floatEquals(4.0, vertexTarget.rawData[16]);
		Assert.floatEquals(-1.0, vertexTarget.rawData[17]);

		var mismatchedFormat = VertexDataFormat.custom([
			new VertexDataAttribute(VertexDataFormat.ATTRIBUTE_POSITION, 0, 2)
		], 2);
		var mismatchedTarget = new VertexData(0, mismatchedFormat);
		var mismatchThrew = false;
		try
		{
			vertices.copyTo(mismatchedTarget);
		}
		catch (error:Dynamic)
		{
			mismatchThrew = Std.string(error).indexOf("matching vertex formats") >= 0;
		}
		Assert.isTrue(mismatchThrew);

		var invalidColorFormat = VertexDataFormat.custom([
			new VertexDataAttribute(VertexDataFormat.ATTRIBUTE_POSITION, 0, 2),
			new VertexDataAttribute(VertexDataFormat.ATTRIBUTE_COLOR, 2, 2)
		], 4);
		var invalidColorVertices = new VertexData(1, invalidColorFormat);
		var invalidColorThrew = false;
		try
		{
			invalidColorVertices.setAlpha(0, 1.0);
		}
		catch (error:Dynamic)
		{
			invalidColorThrew = Std.string(error).indexOf("RGBA floats") >= 0;
		}
		Assert.isTrue(invalidColorThrew);

		var renderStateA = new RenderState();
		renderStateA.alpha = 0.25;
		renderStateA.blendMode = BlendMode.SCREEN;
		renderStateA.modelviewMatrix.translate(5.0, 7.0);

		var renderStateB = new RenderState();
		renderStateB.copyFrom(renderStateA);
		Assert.floatEquals(0.25, renderStateB.alpha);
		Assert.equals(BlendMode.SCREEN, renderStateB.blendMode);
		Assert.floatEquals(5.0, renderStateB.modelviewMatrix.tx);
		Assert.floatEquals(7.0, renderStateB.modelviewMatrix.ty);

		renderStateB.modelviewMatrix.translate(1.0, 1.0);
		Assert.floatEquals(5.0, renderStateA.modelviewMatrix.tx);
		Assert.floatEquals(7.0, renderStateA.modelviewMatrix.ty);
	}
}
