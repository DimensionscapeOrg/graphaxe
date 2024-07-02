package gx._internal.lime.rendering.vulkan;

import haxe.ds.StringMap;
import lime.graphics.vulkan.VKDescriptorPool;
import lime.graphics.vulkan.VKDescriptorSet;
import lime.graphics.vulkan.VKDescriptorSetLayout;
import lime.graphics.vulkan.VKFramebuffer;
import lime.graphics.vulkan.VKImage;
import lime.graphics.vulkan.VKImageView;
import lime.graphics.vulkan.VKSampler;
import gx.rendering.SamplerState;

/**
 * Vulkan sampled image plus cached sampler/descriptor bindings.
 */
@:dox(hide)
class VulkanTextureResource
{
	public var descriptorSets = new StringMap<VKDescriptorSet>();
	public var depthStencilResource:VulkanDepthStencilResource;
	public var framebuffer:VKFramebuffer;
	public var image:VKImage;
	public var imageView:VKImageView;
	public var ownsResources:Bool;
	public var samplers = new StringMap<VKSampler>();

	public function new(image:VKImage, imageView:VKImageView, ownsResources:Bool = true)
	{
		this.image = image;
		this.imageView = imageView;
		this.ownsResources = ownsResources;
	}

	public function getDescriptorSet(state:SamplerState, pool:VKDescriptorPool, layout:VKDescriptorSetLayout):VKDescriptorSet
	{
		var key = state != null ? state.getBatchKey() : "default";
		var descriptorSet = descriptorSets.get(key);
		if (descriptorSet != null) return descriptorSet;

		var sampler = samplers.get(key);
		if (sampler == null)
		{
			return null;
		}

		descriptorSet = pool.allocate(layout);
		if (descriptorSet == null || !descriptorSet.updateImage(0, imageView, sampler))
		{
			return null;
		}

		descriptorSets.set(key, descriptorSet);
		return descriptorSet;
	}

	public function setSampler(key:String, sampler:VKSampler):Void
	{
		samplers.set(key, sampler);
	}

	public function hasSampler(key:String):Bool
	{
		return samplers.exists(key);
	}

	public function getSampler(key:String):VKSampler
	{
		return samplers.get(key);
	}

	public function clearDescriptorSets():Void
	{
		descriptorSets = new StringMap();
	}

	public function dispose():Void
	{
		for (sampler in samplers)
		{
			if (sampler != null) sampler.dispose();
		}
		samplers = new StringMap();
		descriptorSets = new StringMap();
		if (framebuffer != null) framebuffer.dispose();
		framebuffer = null;
		if (depthStencilResource != null) depthStencilResource.dispose();
		depthStencilResource = null;
		if (ownsResources)
		{
			if (imageView != null) imageView.dispose();
			imageView = null;
			if (image != null) image.dispose(true);
			image = null;
		}
	}
}
