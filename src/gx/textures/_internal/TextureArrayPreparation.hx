package gx.textures._internal;

import gx.math.Rectangle;

/** Backend-neutral row plan with immutable membership/revision snapshots. No scheduling policy. */
class TextureArrayPreparation {
	public var family(default,null):TextureArrayFamily;
	public var sources(default,null):Array<TextureData>=[];
	public var revisions(default,null):Array<Int>=[];
	public var rows(default,null):Array<Int>=[];
	public var complete(get,never):Bool;
	private var width:Int;
	private var height:Int;
	private var pma:Bool;
	private var layer:Int=0;
	public function new(family:TextureArrayFamily) {
		if(family==null || family.width<=0 || family.height<=0 || family.layerCount<=0 || family.isCompressedFamily() || family.mipMapping)
			throw new gx.errors.ArgumentError("Array preparation requires a frozen raw unmipmapped family.");
		this.family=family;width=family.width;height=family.height;pma=family.premultipliedAlpha;
		for(i in 0...family.layerCount) {
			var data=family.getTextureDataAt(i);
			if(data!=null && (data.disposed || data.isRenderTarget() || data.isCompressed() || data.usesMipMapping()
				|| data.pixels==null || data.pixels.length!=width*height*4 || data.width!=width || data.height!=height || data.premultipliedAlpha!=pma))
				throw new gx.errors.ArgumentError("Array preparation requires live same-sized CPU RGBA members.");
			sources.push(data);revisions.push(data!=null ? data.contentRevision : -1);rows.push(data==null ? height : 0);
		}
	}
	public function matches():Bool {
		if(family.width!=width || family.height!=height || family.premultipliedAlpha!=pma || family.mipMapping || family.layerCount!=sources.length)return false;
		for(i in 0...sources.length) {
			var data=sources[i];
			if(family.getTextureDataAt(i)!=data || (data!=null && (data.disposed || data.contentRevision!=revisions[i]
				|| data.width!=width || data.height!=height || data.premultipliedAlpha!=pma || data.pixels==null || data.pixels.length!=width*height*4
				|| data.arrayFamily!=family || data.arrayFamilyLayer!=i || data.isRenderTarget() || data.isCompressed() || data.usesMipMapping())))return false;
		}
		return true;
	}
	private function get_complete():Bool { for(row in rows)if(row<height)return false;return true; }
	public function next(maxBytes:Int):TextureArrayPreparationRegion {
		while(layer<rows.length && rows[layer]>=height)layer++;
		if(layer>=rows.length || maxBytes<width*4)return null;
		var count=Std.int(Math.min(height-rows[layer],Math.floor(maxBytes/(width*4))));
		return {layer:layer,data:sources[layer],revision:revisions[layer],rect:new Rectangle(0,rows[layer],width,count)};
	}
	/** Advance only after the upload succeeded; never hide a failed or skipped region. */
	public function acknowledge(region:TextureArrayPreparationRegion):Void {
		if(region==null || region.layer!=layer || region.data!=sources[layer] || region.revision!=revisions[layer]
			|| region.rect.y!=rows[layer] || region.rect.x!=0 || region.rect.width!=width || !Math.isFinite(region.rect.height)
			|| region.rect.height!=Std.int(region.rect.height) || region.rect.height<=0 || region.rect.bottom>height)
			throw new gx.errors.StateError("Invalid array preparation acknowledgement.");
		rows[layer]+=Std.int(region.rect.height);
	}
}
typedef TextureArrayPreparationRegion = {layer:Int,data:TextureData,revision:Int,rect:Rectangle};
