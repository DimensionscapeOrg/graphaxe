package gx._internal.lime.rendering.vulkan;

import lime.graphics.vulkan.VKImage;
import lime.graphics.vulkan.VKImageView;

/**
 * Vulkan depth/stencil attachment paired with a color render target.
 */
@:dox(hide)
class VulkanDepthStencilResource
{
	public var format(default, null):Int;
	public var height(default, null):Int;
	public var image(default, null):VKImage;
	public var imageView(default, null):VKImageView;
	public var sampleCount(default, null):Int;
	public var width(default, null):Int;

	public function new(image:VKImage, imageView:VKImageView, width:Int, height:Int, format:Int, sampleCount:Int = 1)
	{
		this.image = image;
		this.imageView = imageView;
		this.width = width;
		this.height = height;
		this.format = format;
		this.sampleCount = sampleCount > 1 ? sampleCount : 1;
	}

	public inline function matches(width:Int, height:Int, format:Int, sampleCount:Int = 1):Bool
	{
		return this.width == width && this.height == height && this.format == format && this.sampleCount == (sampleCount > 1 ? sampleCount : 1);
	}

	public function dispose():Void
	{
		if (imageView != null) imageView.dispose();
		imageView = null;
		if (image != null) image.dispose(true);
		image = null;
	}
}
