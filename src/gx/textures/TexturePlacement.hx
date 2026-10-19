package gx.textures;

/** Borrowed, immutable placement of a complete source payload in a packed page.
 * Source UVs and ownership do not change. The publisher must pin the page and retire
 * the placement before releasing it. GX applies no packing or scheduling policy.
 */
class TexturePlacement {
	public var source(default, null):TextureData;
	public var backing(default, null):Texture;
	public var offsetU(default, null):Float;
	public var offsetV(default, null):Float;
	public var scaleU(default, null):Float;
	public var scaleV(default, null):Float;
	public var valid(get, never):Bool;
	/** Full-size backing replacement, preserving texel-coordinate shader metrics. */
	public var identityUV(get, never):Bool;
	private inline function get_identityUV():Bool return offsetU==0 && offsetV==0 && scaleU==1 && scaleV==1;
	private var revision:Int;
	private var width:Int;
	private var height:Int;
	private var backingWidth:Int;
	private var backingHeight:Int;
	private var retired:Bool = false;
	private var invalidateScene:Void->Void;
	private var sourceFamily:TextureArrayFamily;
	private var sourceLayer:Int;
	private var requiresFamilyConsent:Bool;
	private var releaseFamily:TextureArrayFamily;
	private var releaseLayer:Int;
	private var payloadSource:TexturePayloadSnapshot;
	private var payloadBacking:TexturePayloadSnapshot;
	/** Prepares an unpublished placement for a payload in a caller-owned family that will be
	 * released by publishBatch. No producer permission is changed. Still invalid until release.
	 */
	public static function afterFamilyRelease(source:TextureData, backing:Texture, region:gx.math.Rectangle,
		family:TextureArrayFamily, ?invalidateScene:Void->Void):TexturePlacement {
		if(family==null || source==null || source.arrayFamily!=family)
			throw new gx.errors.ArgumentError("Expected the family being released.");
		return new TexturePlacement(source,backing,region,invalidateScene,family);
	}
	/** Validates every replacement and complete released-family membership before any mutation.
	 * Call outside rendering, pin all new backing, then retire old placements/backing after return.
	 * Families must be caller-owned; authored/producer families must not be passed as releases.
	 */
	public static function publishBatch(placements:Array<TexturePlacement>, ?releasedFamilies:Array<TextureArrayFamily>):Void {
		if(placements==null || placements.length==0)throw new gx.errors.ArgumentError("Empty placement publication.");
		var sources=new haxe.ds.ObjectMap<TextureData,TexturePlacement>();
		var releases=new haxe.ds.ObjectMap<TextureArrayFamily,Bool>();
		if(releasedFamilies!=null)for(family in releasedFamilies) {
			if(family==null || releases.exists(family))throw new gx.errors.ArgumentError("Invalid released family.");
			releases.set(family,true);
		}
		for(value in placements) {
			if(value==null || sources.exists(value.source) || !value.readyForRelease(releases))
				throw new gx.errors.ArgumentError("Invalid replacement generation.");
			sources.set(value.source,value);
		}
		// A backing cannot itself be replaced in this transaction: that would introduce
		// placement chains and make later publication fail after earlier sources changed.
		for(value in placements)if(sources.exists(value.backing.data))
			throw new gx.errors.ArgumentError("Replacement backing must be independent of batch sources.");
		for(family in releases.keys())for(i in 0...family.layerCount) {
			var data=family.getTextureDataAt(i);
			if(data!=null && (!sources.exists(data) || sources.get(data).releaseFamily!=family))
				throw new gx.errors.ArgumentError("Family release requires replacements for every live member.");
		}
		for(family in releases.keys())family.dispose();
		for(value in placements) { value.source.setPlacement(value); value.releaseFamily=null; }
	}
	private function readyForRelease(releases:haxe.ds.ObjectMap<TextureArrayFamily,Bool>):Bool {
		if(releaseFamily==null)return valid;
		return releases.exists(releaseFamily) && source.arrayFamily==releaseFamily && source.arrayFamilyLayer==releaseLayer
			&& releaseFamily.getTextureDataAt(releaseLayer)==source && commonValid();
	}
	public function new(source:TextureData, backing:Texture, region:gx.math.Rectangle, ?invalidateScene:Void->Void, ?releasedFamily:TextureArrayFamily) {
		if (source == null || source.disposed || (source.arrayFamily != null && !source.allowFamilyPlacement && source.arrayFamily!=releasedFamily) || backing == null || backing.data == null
			|| backing.data.disposed || backing.data == source || backing.data.placement != null || region == null
			|| source.isRenderTarget() || (!source.isCompressed() && source.usesMipMapping())
			|| backing.data.isRenderTarget() || (!backing.data.isCompressed() && backing.data.usesMipMapping())
			|| source.premultipliedAlpha != backing.data.premultipliedAlpha
			|| !Math.isFinite(region.x) || !Math.isFinite(region.y) || !Math.isFinite(region.width) || !Math.isFinite(region.height)
			|| region.width != source.width || region.height != source.height || region.x < 0 || region.y < 0
			|| region.right > backing.data.width || region.bottom > backing.data.height)
			throw new gx.errors.ArgumentError("Texture placement requires a live, same-alpha, unscaled complete payload region.");
		if (source.isCompressed() || backing.data.isCompressed() || source.uploadOnly || backing.data.uploadOnly) {
			if (source.isCompressed()!=backing.data.isCompressed() || region.x!=0 || region.y!=0
				|| !TexturePayloadSnapshot.canBorrow(source) || !TexturePayloadSnapshot.canBorrow(backing.data)
				|| TexturePayloadSnapshot.layoutKey(source)!=TexturePayloadSnapshot.layoutKey(backing.data))
				throw new gx.errors.ArgumentError("Compressed/source-backed placements require identical complete format/mip layouts; CPU atlas repacking is unsupported.");
			payloadSource=new TexturePayloadSnapshot(source); payloadBacking=new TexturePayloadSnapshot(backing.data);
		}
		this.source=source; this.backing=backing; revision=source.contentRevision; width=source.width; height=source.height;
		this.invalidateScene=invalidateScene;
		releaseFamily=releasedFamily;releaseLayer=source.arrayFamilyLayer;
		sourceFamily=releasedFamily!=null ? null : source.arrayFamily; sourceLayer=releasedFamily!=null ? -1 : source.arrayFamilyLayer;
		requiresFamilyConsent=releasedFamily==null && source.allowFamilyPlacement;
		backingWidth=backing.data.width; backingHeight=backing.data.height;
		offsetU=region.x/backing.data.width; offsetV=region.y/backing.data.height;
		scaleU=width/backing.data.width; scaleV=height/backing.data.height;
	}
	private inline function get_valid():Bool return commonValid()
		&& source.arrayFamily==sourceFamily && source.arrayFamilyLayer==sourceLayer
		&& (sourceFamily==null || source.allowFamilyPlacement)
		&& (!requiresFamilyConsent || source.allowFamilyPlacement);
	private inline function commonValid():Bool return !retired && !source.disposed && source.contentRevision==revision
		&& source.width==width && source.height==height && source.automaticBatching
		&& backing.data != null && !backing.data.disposed && backing.data.placement==null
		&& backing.data.width==backingWidth && backing.data.height==backingHeight
		&& !source.isRenderTarget() && (payloadSource!=null ? payloadSource.matches() && payloadBacking.matches() : !source.isCompressed() && !source.usesMipMapping())
		&& (source.options==null || (!source.options.repeat && !source.options.forcePotTexture && !source.options.optimizeForRenderToTexture))
		&& source.premultipliedAlpha==backing.data.premultipliedAlpha;
	/** Does not dispose the source or page. */
	public function retire():Void { retired=true; if (source.placement==this) source.setPlacement(null); }
	/** Pixel/permission changes must invalidate retained submissions even when refresh is deferred. */
	@:allow(gx.textures.TextureData)
	private function sourceChanged():Void { if(invalidateScene!=null)invalidateScene(); }
}
