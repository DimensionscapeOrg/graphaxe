package gx.textures._internal;

import gx.math.Rectangle;
import haxe.io.Bytes;

/** Backend-neutral pixel/block-row plan with frozen membership and CPU payloads. No scheduling policy. */
class TextureArrayPreparation {
	public var family(default,null):TextureArrayFamily;
	public var sources(default,null):Array<TextureData>=[];
	public var revisions(default,null):Array<Int>=[];
	/** Rows in the current mip: pixel rows for RGBA, block rows for compressed storage. */
	public var rows(default,null):Array<Int>=[];
	public var levels(default,null):Array<Int>=[];
	public var byteLength(default,null):Float;
	public var minimumRowBytes(default,null):Int=4;
	public var complete(get,never):Bool;
	private var snapshots:Array<TexturePayloadSnapshot>=[];
	private var width:Int;
	private var height:Int;
	private var pma:Bool;
	private var compressed:Bool;
	private var mipMapping:Bool;
	private var layer:Int=0;
	public function new(family:TextureArrayFamily) {
		if(family==null || family.width<=0 || family.height<=0 || family.layerCount<=0)
			throw new gx.errors.ArgumentError("Array preparation requires a frozen populated family.");
		this.family=family;width=family.width;height=family.height;pma=family.premultipliedAlpha;
		compressed=family.isCompressedFamily();mipMapping=family.mipMapping;
		byteLength=compressed ? family.compressedBytesPerLayer*1.0*family.layerCount : width*1.0*height*family.layerCount*4;
		for(i in 0...family.layerCount) {
			var data=family.getTextureDataAt(i),snapshot=data!=null ? new TexturePayloadSnapshot(data) : null;
			if(snapshot!=null && (data.width!=width || data.height!=height || data.premultipliedAlpha!=pma
				|| data.isCompressed()!=compressed || data.usesMipMapping()!=mipMapping || !compatible(snapshot)))
				throw new gx.errors.ArgumentError("Array preparation requires compatible complete CPU payloads.");
			sources.push(data);snapshots.push(snapshot);revisions.push(data!=null ? data.contentRevision : -1);
			rows.push(data==null ? height : 0);levels.push(0);
			if(snapshot!=null)minimumRowBytes=snapshot.specs[0].rowBytes;
		}
	}
	private function compatible(snapshot:TexturePayloadSnapshot):Bool {
		if(!compressed)return !mipMapping;
		var payload=snapshot.data.compressed;
		return payload.family==family.compressedFamily && payload.internalFormat==family.compressedInternalFormat
			&& snapshot.specs.length==family.compressedMipLevelCount && snapshot.byteLength==family.compressedBytesPerLayer;
	}
	public function matches():Bool {
		if(family.width!=width || family.height!=height || family.premultipliedAlpha!=pma || family.mipMapping!=mipMapping
			|| family.isCompressedFamily()!=compressed || family.layerCount!=sources.length)return false;
		for(i in 0...sources.length) {
			var data=sources[i];
			if(family.getTextureDataAt(i)!=data || (data!=null && (!snapshots[i].matches() || !compatible(snapshots[i])
				|| data.arrayFamily!=family || data.arrayFamilyLayer!=i)))return false;
		}
		return true;
	}
	public function layerComplete(index:Int):Bool return sources[index]==null || levels[index]>=snapshots[index].specs.length;
	private function get_complete():Bool { for(i in 0...sources.length)if(!layerComplete(i))return false;return true; }
	public function next(maxBytes:Int):TextureArrayPreparationRegion {
		while(layer<rows.length && layerComplete(layer))layer++;
		if(layer>=rows.length)return null;
		var snapshot=snapshots[layer],spec=snapshot.specs[levels[layer]],row=rows[layer];
		if(maxBytes<spec.rowBytes)return null;
		var count=Std.int(Math.min(spec.rowCount-row,Math.floor(maxBytes/spec.rowBytes)));
		return {layer:layer,level:levels[layer],data:sources[layer],revision:revisions[layer],
			rect:new Rectangle(0,row*spec.blockHeight,spec.width,Math.min(count*spec.blockHeight,spec.height-row*spec.blockHeight)),
			bytes:snapshot.bytes[levels[layer]],byteOffset:row*spec.rowBytes,byteLength:count*spec.rowBytes,blockRows:count};
	}
	/** Advance only after successful upload; every mip of every layer precedes publication. */
	public function acknowledge(region:TextureArrayPreparationRegion):Void {
		if(region==null || layer>=sources.length || layerComplete(layer)) throw new gx.errors.StateError("Invalid array preparation acknowledgement.");
		var snapshot=snapshots[layer],spec=snapshot.specs[levels[layer]],rect=region.rect;
		if(region.layer!=layer || region.level!=levels[layer] || region.data!=sources[layer] || region.revision!=revisions[layer]
			|| region.bytes!=snapshot.bytes[levels[layer]] || region.byteOffset!=rows[layer]*spec.rowBytes
			|| region.blockRows<=0 || region.blockRows>spec.rowCount-rows[layer] || region.byteLength!=region.blockRows*spec.rowBytes
			|| rect==null || rect.x!=0 || rect.y!=rows[layer]*spec.blockHeight || rect.width!=spec.width
			|| rect.height!=Math.min(region.blockRows*spec.blockHeight,spec.height-rect.y))
			throw new gx.errors.StateError("Invalid array preparation acknowledgement.");
		rows[layer]+=region.blockRows;
		if(rows[layer]==snapshots[layer].specs[levels[layer]].rowCount) {
			levels[layer]++;if(!layerComplete(layer))rows[layer]=0;
		}
	}
}
typedef TextureArrayPreparationRegion = {
	var layer:Int; var level:Int; var data:TextureData; var revision:Int; var rect:Rectangle;
	var bytes:Bytes; var byteOffset:Int; var byteLength:Int; var blockRows:Int;
};
