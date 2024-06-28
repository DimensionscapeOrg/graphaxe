package gx._internal.lime.rendering.vulkan;

import lime.graphics.vulkan.VKFramebuffer;
import lime.graphics.vulkan.VKImage;
import lime.graphics.vulkan.VKImageView;

/**
 * Vulkan color target exposed as a sampled Graphaxe render texture.
 */
@:dox(hide)
class VulkanRenderTargetResource
{
	public var framebuffer:VKFramebuffer;
	public var hasContents:Bool = false;
	public var height:Int;
	public var colorImage:VKImage;
	public var colorImageView:VKImageView;
	public var image:VKImage;
	public var imageView:VKImageView;
	public var depthStencilResource:VulkanDepthStencilResource;
	public var sampleCount:Int;
	public var textureResource:VulkanTextureResource;
	public var width:Int;

	public function new(image:VKImage, imageView:VKImageView, framebuffer:VKFramebuffer, width:Int, height:Int,
			?depthStencilResource:VulkanDepthStencilResource, sampleCount:Int = 1, ?colorImage:VKImage, ?colorImageView:VKImageView)
	{
		this.image = image;
		this.imageView = imageView;
		this.framebuffer = framebuffer;
		this.width = width;
		this.height = height;
		this.depthStencilResource = depthStencilResource;
		this.sampleCount = sampleCount > 1 ? sampleCount : 1;
		this.colorImage = colorImage != null ? colorImage : image;
		this.colorImageView = colorImageView != null ? colorImageView : imageView;
		textureResource = new VulkanTextureResource(image, imageView, false);
		textureResource.depthStencilResource = depthStencilResource;
	}

	public inline function matches(width:Int, height:Int, sampleCount:Int):Bool
	{
		return this.width == width && this.height == height && this.sampleCount == (sampleCount > 1 ? sampleCount : 1);
	}

	public function dispose():Void
	{
		if (framebuffer != null) framebuffer.dispose();
		framebuffer = null;
		if (textureResource != null) textureResource.dispose();
		textureResource = null;
		if (depthStencilResource != null) depthStencilResource.dispose();
		depthStencilResource = null;
		if (colorImageView != null && colorImageView != imageView) colorImageView.dispose();
		colorImageView = null;
		if (colorImage != null && colorImage != image) colorImage.dispose(true);
		colorImage = null;
		if (imageView != null) imageView.dispose();
		imageView = null;
		if (image != null) image.dispose(true);
		image = null;
		hasContents = false;
	}
}
