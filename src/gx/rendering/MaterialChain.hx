package gx.rendering;

import gx.display.BlendMode;
import gx.display.Image;
import gx.errors.ArgumentError;
import gx.errors.NotSupportedError;
import gx.runtime.GraphaxeRuntime;
import gx.textures.RenderTexture;
import gx.textures.Texture;

/**
 * Opt-in multipass image-space material pipeline backed by render textures.
 *
 * This keeps the normal single-material mesh path untouched while allowing callers to chain
 * standard-format materials over a captured texture.
 */
class MaterialChain
{
	/** Ordered pass templates applied to the source texture. */
	public var passes(default, null):Array<Material>;
	/** Number of configured passes. */
	public var numPasses(get, never):Int;

	private var helperImages:Array<Image>;
	private var scratchA:RenderTexture;
	private var scratchB:RenderTexture;
	private var scratchRuntime:GraphaxeRuntime;
	private var scratchWidth:Float = -1.0;
	private var scratchHeight:Float = -1.0;

	public function new(?passes:Array<Material>)
	{
		this.passes = [];
		helperImages = [];
		if (passes != null)
		{
			for (pass in passes)
			{
				addPass(pass);
			}
		}
	}

	public function addPass(material:Material):MaterialChain
	{
		validatePass(material);
		passes.push(material);
		return this;
	}

	public function insertPass(index:Int, material:Material):MaterialChain
	{
		validatePass(material);
		if (index < 0) index = 0;
		if (index > passes.length) index = passes.length;
		passes.insert(index, material);
		return this;
	}

	public function removePass(material:Material):Bool
	{
		var index = passes.indexOf(material);
		if (index < 0) return false;
		passes.splice(index, 1);
		return true;
	}

	public function removePassAt(index:Int):Material
	{
		if (index < 0 || index >= passes.length) return null;
		return passes.splice(index, 1)[0];
	}

	public function clearPasses():Void
	{
		passes.resize(0);
	}

	/**
	 * Renders the source texture through the configured material passes into the target texture.
	 *
	 * Passes are evaluated in order. Zero passes performs a simple blit into the target.
	 */
	public function render(runtime:GraphaxeRuntime, source:Texture, target:RenderTexture, width:Float = -1.0, height:Float = -1.0, clearColor:Int = 0x000000,
			clearAlpha:Float = 0.0):Void
	{
		if (runtime == null || source == null || target == null) return;

		var resolvedWidth = width > 0.0 ? width : source.frameWidth;
		var resolvedHeight = height > 0.0 ? height : source.frameHeight;
		if (resolvedWidth <= 0.0 || resolvedHeight <= 0.0) return;

		if (passes.length <= 1)
		{
			var helper = prepareHelper(0, passes.length == 1 ? passes[0] : null, source, resolvedWidth, resolvedHeight);
			target.draw(helper, null, 1.0, true, clearColor, clearAlpha);
			return;
		}

		ensureScratchTextures(runtime, resolvedWidth, resolvedHeight);

		var currentTexture:Texture = source;
		for (index in 0...passes.length)
		{
			var pass = passes[index];
			var destination = index == passes.length - 1 ? target : (index % 2 == 0 ? scratchA : scratchB);
			var helper = prepareHelper(index, pass, currentTexture, resolvedWidth, resolvedHeight);
			destination.draw(helper, null, 1.0, true, index == passes.length - 1 ? clearColor : 0x000000, index == passes.length - 1 ? clearAlpha : 0.0);
			currentTexture = destination;
		}
	}

	public function dispose():Void
	{
		if (scratchA != null)
		{
			scratchA.dispose();
			scratchA = null;
		}
		if (scratchB != null)
		{
			scratchB.dispose();
			scratchB = null;
		}
		helperImages.resize(0);
		scratchRuntime = null;
		scratchWidth = -1.0;
		scratchHeight = -1.0;
	}

	private inline function get_numPasses():Int
	{
		return passes.length;
	}

	private function prepareHelper(index:Int, template:Material, source:Texture, width:Float, height:Float):Image
	{
		var helper:Image = index < helperImages.length ? helperImages[index] : null;
		if (helper == null)
		{
			helper = new Image(source);
			helper.blendMode = BlendMode.NORMAL;
			helperImages[index] = helper;
		}

		var resolvedTemplate = template != null ? template : new Material();
		if (helper.material == null || !helper.material.hasSameMaterialType(resolvedTemplate))
		{
			helper.material = resolvedTemplate.clone();
		}
		else
		{
			helper.material.copyFrom(resolvedTemplate);
		}

		helper.texture = source;
		helper.width = width;
		helper.height = height;
		helper.x = 0.0;
		helper.y = 0.0;
		helper.alpha = 1.0;
		helper.color = 0xFFFFFF;
		helper.filter = null;
		return helper;
	}

	private function ensureScratchTextures(runtime:GraphaxeRuntime, width:Float, height:Float):Void
	{
		var needsResize = scratchRuntime != runtime || scratchA == null || scratchB == null || scratchWidth != width || scratchHeight != height;
		if (!needsResize) return;

		disposeScratchTextures();
		scratchRuntime = runtime;
		scratchWidth = width;
		scratchHeight = height;
		scratchA = runtime.createRenderTexture(width, height, true, true, 1.0);
		scratchB = runtime.createRenderTexture(width, height, true, true, 1.0);
	}

	private function disposeScratchTextures():Void
	{
		if (scratchA != null)
		{
			scratchA.dispose();
			scratchA = null;
		}
		if (scratchB != null)
		{
			scratchB.dispose();
			scratchB = null;
		}
	}

	private static function validatePass(material:Material):Void
	{
		if (material == null) throw new ArgumentError("MaterialChain does not accept null passes.");
		if (!material.getVertexFormat().isStandard())
		{
			throw new NotSupportedError("MaterialChain only supports standard-format image-space materials.");
		}
	}
}
