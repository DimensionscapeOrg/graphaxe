package gx._internal.lime.rendering.vulkan;

import haxe.ds.StringMap;
import lime.graphics.vulkan.VKImage;
import lime.graphics.vulkan.VKImageView;
import lime.graphics.vulkan.VKSampler;
import gx.textures.TextureArrayFamily;

/**
 * Vulkan sampled 2D-array image plus cached sampler objects.
 */
@:dox(hide)
class VulkanTextureArrayResource
{
	public var family:TextureArrayFamily;
	public var image:VKImage;
	public var imageView:VKImageView;
	public var uploadState:gx.textures._internal.TextureArrayUploadState;
	public var regionalUploadCount:Int = 0;
	public var regionalUploadBytes:Float = 0;
	public var uploadDirty:Bool = false;
	public var samplers = new StringMap<VKSampler>();

	public function new(family:TextureArrayFamily, image:VKImage, imageView:VKImageView)
	{
		this.family = family;
		this.image = image;
		this.imageView = imageView;
		uploadState = new gx.textures._internal.TextureArrayUploadState(family);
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

	public function dispose():Void
	{
		for (sampler in samplers)
		{
			if (sampler != null) sampler.dispose();
		}
		samplers = new StringMap();
		if (imageView != null) imageView.dispose();
		imageView = null;
		if (image != null) image.dispose(true);
		image = null;
		family = null;
		uploadState = null;
	}
}
