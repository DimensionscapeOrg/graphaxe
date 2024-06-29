package gx._internal.lime.rendering.vulkan;

import haxe.io.Bytes;

/**
 * Compile-time embedded SPIR-V assets used by the Vulkan backend.
 */
@:dox(hide)
class VulkanShaderAssets
{
	private static var texturedQuadFragment:Bytes;
	private static var texturedQuadMaskFragment:Bytes;
	private static var texturedQuadVertex:Bytes;
	private static var texturedArrayFragment:Bytes;
	private static var texturedMultiFragment:Bytes;
	private static var texturedMultiVertex:Bytes;
	private static var colorMatrixFragment:Bytes;
	private static var colorMatrixMaskFragment:Bytes;
	private static var filterBlurPassFragment:Bytes;
	private static var filterCompositeFragment:Bytes;
	private static var filterGlowCompositeFragment:Bytes;
	private static var filterSinglePassGlowFragment:Bytes;
	private static var filterSinglePassBlurFragment:Bytes;
	private static var filterSmaaBlendFragment:Bytes;
	private static var filterSmaaEdgeFragment:Bytes;
	private static var filterSmaaNeighborhoodFragment:Bytes;
	private static var filterShowcaseGodRayFragment:Bytes;
	private static var filterShowcaseGravityFragment:Bytes;
	private static var filterShowcaseShockwaveFragment:Bytes;
	private static var filterShowcaseWaveFragment:Bytes;
	private static var fxaaFragment:Bytes;
	private static var particleArrayFragment:Bytes;
	private static var particleFragment:Bytes;
	private static var particleMultiFragment:Bytes;
	private static var particleMultiVertex:Bytes;
	private static var particleVertex:Bytes;
	private static var sdfFragment:Bytes;
	private static var sdfArrayFragment:Bytes;
	private static var sdfMultiFragment:Bytes;
	private static var videoYuvFragment:Bytes;

	public static function getTexturedQuadFragment():Bytes
	{
		if (texturedQuadFragment == null)
		{
			texturedQuadFragment = VulkanShaderAssetsMacro.embedBase64("textured_quad.frag.spv.b64");
		}
		return texturedQuadFragment;
	}

	public static function getTexturedQuadVertex():Bytes
	{
		if (texturedQuadVertex == null)
		{
			texturedQuadVertex = VulkanShaderAssetsMacro.embedBase64("textured_quad.vert.spv.b64");
		}
		return texturedQuadVertex;
	}

	public static function getTexturedQuadMaskFragment():Bytes
	{
		if (texturedQuadMaskFragment == null)
		{
			texturedQuadMaskFragment = VulkanShaderAssetsMacro.embedBase64("textured_quad_mask.frag.spv.b64");
		}
		return texturedQuadMaskFragment;
	}

	public static function getTexturedMultiFragment():Bytes
	{
		if (texturedMultiFragment == null)
		{
			texturedMultiFragment = VulkanShaderAssetsMacro.embedBase64("textured_multi.frag.spv.b64");
		}
		return texturedMultiFragment;
	}

	public static function getTexturedArrayFragment():Bytes
	{
		if (texturedArrayFragment == null)
		{
			texturedArrayFragment = VulkanShaderAssetsMacro.embedBase64("textured_array.frag.spv.b64");
		}
		return texturedArrayFragment;
	}

	public static function getTexturedMultiVertex():Bytes
	{
		if (texturedMultiVertex == null)
		{
			texturedMultiVertex = VulkanShaderAssetsMacro.embedBase64("textured_multi.vert.spv.b64");
		}
		return texturedMultiVertex;
	}

	public static function getColorMatrixFragment():Bytes
	{
		if (colorMatrixFragment == null)
		{
			colorMatrixFragment = VulkanShaderAssetsMacro.embedBase64("color_matrix.frag.spv.b64");
		}
		return colorMatrixFragment;
	}

	public static function getColorMatrixMaskFragment():Bytes
	{
		if (colorMatrixMaskFragment == null)
		{
			colorMatrixMaskFragment = VulkanShaderAssetsMacro.embedBase64("color_matrix_mask.frag.spv.b64");
		}
		return colorMatrixMaskFragment;
	}

	public static function getFxaaFragment():Bytes
	{
		if (fxaaFragment == null)
		{
			fxaaFragment = VulkanShaderAssetsMacro.embedBase64("fxaa.frag.spv.b64");
		}
		return fxaaFragment;
	}

	public static function getParticleVertex():Bytes
	{
		if (particleVertex == null)
		{
			particleVertex = VulkanShaderAssetsMacro.embedBase64("particle.vert.spv.b64");
		}
		return particleVertex;
	}

	public static function getParticleFragment():Bytes
	{
		if (particleFragment == null)
		{
			particleFragment = VulkanShaderAssetsMacro.embedBase64("particle.frag.spv.b64");
		}
		return particleFragment;
	}

	public static function getParticleMultiFragment():Bytes
	{
		if (particleMultiFragment == null)
		{
			particleMultiFragment = VulkanShaderAssetsMacro.embedBase64("particle_multi.frag.spv.b64");
		}
		return particleMultiFragment;
	}

	public static function getParticleMultiVertex():Bytes
	{
		if (particleMultiVertex == null)
		{
			particleMultiVertex = VulkanShaderAssetsMacro.embedBase64("particle_multi.vert.spv.b64");
		}
		return particleMultiVertex;
	}

	public static function getParticleArrayFragment():Bytes
	{
		if (particleArrayFragment == null)
		{
			particleArrayFragment = VulkanShaderAssetsMacro.embedBase64("particle_array.frag.spv.b64");
		}
		return particleArrayFragment;
	}

	public static function getFilterBlurPassFragment():Bytes
	{
		if (filterBlurPassFragment == null)
		{
			filterBlurPassFragment = VulkanShaderAssetsMacro.embedBase64("filter_blur_pass.frag.spv.b64");
		}
		return filterBlurPassFragment;
	}

	public static function getFilterCompositeFragment():Bytes
	{
		if (filterCompositeFragment == null)
		{
			filterCompositeFragment = VulkanShaderAssetsMacro.embedBase64("filter_composite.frag.spv.b64");
		}
		return filterCompositeFragment;
	}

	public static function getFilterGlowCompositeFragment():Bytes
	{
		if (filterGlowCompositeFragment == null)
		{
			filterGlowCompositeFragment = VulkanShaderAssetsMacro.embedBase64("filter_glow_composite.frag.spv.b64");
		}
		return filterGlowCompositeFragment;
	}

	public static function getFilterSinglePassGlowFragment():Bytes
	{
		if (filterSinglePassGlowFragment == null)
		{
			filterSinglePassGlowFragment = VulkanShaderAssetsMacro.embedBase64("filter_single_pass_glow.frag.spv.b64");
		}
		return filterSinglePassGlowFragment;
	}

	public static function getFilterSinglePassBlurFragment():Bytes
	{
		if (filterSinglePassBlurFragment == null)
		{
			filterSinglePassBlurFragment = VulkanShaderAssetsMacro.embedBase64("filter_single_pass_blur.frag.spv.b64");
		}
		return filterSinglePassBlurFragment;
	}

	public static function getFilterSmaaBlendFragment():Bytes
	{
		if (filterSmaaBlendFragment == null)
		{
			filterSmaaBlendFragment = VulkanShaderAssetsMacro.embedBase64("filter_smaa_blend.frag.spv.b64");
		}
		return filterSmaaBlendFragment;
	}

	public static function getFilterSmaaEdgeFragment():Bytes
	{
		if (filterSmaaEdgeFragment == null)
		{
			filterSmaaEdgeFragment = VulkanShaderAssetsMacro.embedBase64("filter_smaa_edge.frag.spv.b64");
		}
		return filterSmaaEdgeFragment;
	}

	public static function getFilterSmaaNeighborhoodFragment():Bytes
	{
		if (filterSmaaNeighborhoodFragment == null)
		{
			filterSmaaNeighborhoodFragment = VulkanShaderAssetsMacro.embedBase64("filter_smaa_neighborhood.frag.spv.b64");
		}
		return filterSmaaNeighborhoodFragment;
	}

	public static function getFilterShowcaseGodRayFragment():Bytes
	{
		if (filterShowcaseGodRayFragment == null)
		{
			filterShowcaseGodRayFragment = VulkanShaderAssetsMacro.embedBase64("filter_showcase_godray.frag.spv.b64");
		}
		return filterShowcaseGodRayFragment;
	}

	public static function getFilterShowcaseGravityFragment():Bytes
	{
		if (filterShowcaseGravityFragment == null)
		{
			filterShowcaseGravityFragment = VulkanShaderAssetsMacro.embedBase64("filter_showcase_gravity.frag.spv.b64");
		}
		return filterShowcaseGravityFragment;
	}

	public static function getFilterShowcaseShockwaveFragment():Bytes
	{
		if (filterShowcaseShockwaveFragment == null)
		{
			filterShowcaseShockwaveFragment = VulkanShaderAssetsMacro.embedBase64("filter_showcase_shockwave.frag.spv.b64");
		}
		return filterShowcaseShockwaveFragment;
	}

	public static function getFilterShowcaseWaveFragment():Bytes
	{
		if (filterShowcaseWaveFragment == null)
		{
			filterShowcaseWaveFragment = VulkanShaderAssetsMacro.embedBase64("filter_showcase_wave.frag.spv.b64");
		}
		return filterShowcaseWaveFragment;
	}

	public static function getSdfFragment():Bytes
	{
		if (sdfFragment == null)
		{
			sdfFragment = VulkanShaderAssetsMacro.embedBase64("sdf.frag.spv.b64");
		}
		return sdfFragment;
	}

	public static function getSdfArrayFragment():Bytes
	{
		if (sdfArrayFragment == null)
		{
			sdfArrayFragment = VulkanShaderAssetsMacro.embedBase64("sdf_array.frag.spv.b64");
		}
		return sdfArrayFragment;
	}

	public static function getSdfMultiFragment():Bytes
	{
		if (sdfMultiFragment == null)
		{
			sdfMultiFragment = VulkanShaderAssetsMacro.embedBase64("sdf_multi.frag.spv.b64");
		}
		return sdfMultiFragment;
	}

	public static function getVideoYuvFragment():Bytes
	{
		if (videoYuvFragment == null)
		{
			videoYuvFragment = VulkanShaderAssetsMacro.embedBase64("video_yuv.frag.spv.b64");
		}
		return videoYuvFragment;
	}
}
