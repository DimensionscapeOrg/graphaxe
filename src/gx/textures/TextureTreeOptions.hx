package gx.textures;

import gx.runtime.GraphaxeRuntime;

/**
 * Construction options for {@link TextureTree}.
 *
 * Keep one book per logical texture scale and page size. Every fixed page and every managed
 * dynamic-atlas page in a given book shares the same native page dimensions and texture scale.
 */
class TextureTreeOptions extends TextureBookOptions
{
	/** Whether oversized managed entries may fall back to standalone textures outside normal pages. */
	public var allowDirectOverflow:Bool;
	/** Page build strategy used when managed dynamic-atlas pages are created or updated. */
	public var buildMode:DynamicTextureAtlasBuildMode;
	/** Empty padding around each managed packed entry. */
	public var padding:Int;
	/** Alpha representation of managed CPU pages (not fixed pages). */
	public var premultipliedAlpha:Bool = false;
	/**
	 * How much of a page has to stay free on the others for `TextureTree.tidy` to empty one into them: half of one by default.
	 * With `0` there are as few pages as can be, and the next picture that comes may need the page again that has just gone.
	 */
	public var tidySpareRoom:Float = 0.5;
	/**
	 * For how many seconds nothing has to have come to the pages or left them before `TextureTree.tidy` begins to empty one: a
	 * second by default, so that it waits while someone walks through a world. With `0` it begins at once.
	 */
	public var tidyRestSeconds:Float = 1.0;
	/** Source-management policy that decides whether fixed, managed, or hybrid content is allowed. */
	public var policy:TextureTreePolicy;

	/**
	 * Creates a new texture-tree options bag.
	 */
	public function new(pageWidth:Int = 1024, pageHeight:Int = -1, padding:Int = 1, scale:Float = 1.0, ?familyId:String, buildMode:DynamicTextureAtlasBuildMode = CPU,
			mode:TextureBatchMode = STANDARD, policy:TextureTreePolicy = MANAGED, allowDirectOverflow:Bool = false)
	{
		super(pageWidth, pageHeight, scale, familyId, mode);
		if (padding < 0) throw new gx.errors.ArgumentError("TextureTreeOptions padding must be zero or greater.");
		this.padding = padding;
		this.buildMode = buildMode != null ? buildMode : DynamicTextureAtlasBuildMode.CPU;
		this.policy = policy != null ? policy : TextureTreePolicy.MANAGED;
		this.allowDirectOverflow = allowDirectOverflow;
	}

	/** @return A deep copy of this options bag. */
	public override function clone():TextureTreeOptions
	{
		var result = new TextureTreeOptions(pageWidth, pageHeight, padding, scale, familyId, buildMode, mode, policy, allowDirectOverflow);
		result.premultipliedAlpha=premultipliedAlpha; result.layersPerFamily=layersPerFamily;
		result.tidySpareRoom=tidySpareRoom; result.tidyRestSeconds=tidyRestSeconds; return result;
	}

	/** @return `true` when this policy accepts fixed atlas pages or full-page textures. */
	public inline function allowsFixedPages():Bool
	{
		return policy == TextureTreePolicy.FIXED || policy == TextureTreePolicy.HYBRID;
	}

	/** @return `true` when this policy accepts managed runtime-packed entries. */
	public inline function allowsManagedPages():Bool
	{
		return policy == TextureTreePolicy.MANAGED || policy == TextureTreePolicy.HYBRID;
	}

	/** Resolves the managed-page build path implied by the current mode and runtime. */
	public function resolveBuildMode(?runtime:GraphaxeRuntime):DynamicTextureAtlasBuildMode
	{
		return switch (resolveMode(runtime))
		{
			case ADVANCED:
				DynamicTextureAtlasBuildMode.CPU;

			default:
				buildMode != null ? buildMode : DynamicTextureAtlasBuildMode.CPU;
		}
	}
}
