package gx.textures._internal;

import gx.math.Rectangle;
import haxe.io.Bytes;

/** Backend-neutral pixel/block-row plan with frozen membership and payloads. No scheduling policy. */
class TextureArrayPreparation {
	/** Maximum shared scratch supplied by an adapter for reloads, independent of image height. */
	public static inline var RELOAD_STAGING_BYTES:Int=65536;
	public var needsReloadBuffer(default,null):Bool=false;
	public var family(default,null):TextureArrayFamily;
	public var sources(default,null):Array<TextureData>=[];
	public var revisions(default,null):Array<Int>=[];
	/** Rows in the current mip: pixel rows for RGBA, block rows for compressed storage. */
	public var rows(default,null):Array<Int>=[];
	public var levels(default,null):Array<Int>=[];
	public var byteLength(default,null):Float;
	public var minimumRowBytes(default,null):Int=4;
	public var complete(get,never):Bool;
	/** Currently owned codec reservation, separate from the shared transfer buffer. */
	public var decoderReservedBytes(get,never):Int;
	private function get_decoderReservedBytes():Int return Std.isOfType(reader,ITextureRowReaderMemory)
		? (cast reader:ITextureRowReaderMemory).decoderReservedBytes : 0;
	private var snapshots:Array<TexturePayloadSnapshot>=[];
	private var width:Int;
	private var height:Int;
	private var pma:Bool;
	private var compressed:Bool;
	private var mipMapping:Bool;
	private var layer:Int=0;
	private var reader:ITextureRowReader;
	private var reloadBuffer:Bytes;
	private var copyRegion:TextureArrayPreparationRegion;
	private var disposed=false;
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
				throw new gx.errors.ArgumentError("Array preparation requires compatible retained payloads or bounded reload recipes.");
			sources.push(data);snapshots.push(snapshot);revisions.push(data!=null ? data.contentRevision : -1);
			rows.push(data==null ? height : 0);levels.push(0);
			if(snapshot!=null)minimumRowBytes=snapshot.specs[0].rowBytes;
			if(snapshot!=null && snapshot.rowSource!=null && data.uploadOnly)needsReloadBuffer=true;
		}
	}
	private function compatible(snapshot:TexturePayloadSnapshot):Bool {
		if(!compressed)return !mipMapping;
		var spec=snapshot.specs[0];
		return spec.family==family.compressedFamily && spec.internalFormat==family.compressedInternalFormat
			&& snapshot.specs.length==family.compressedMipLevelCount && snapshot.byteLength==family.compressedBytesPerLayer;
	}
	public function matches():Bool {
		if(disposed || family.width!=width || family.height!=height || family.premultipliedAlpha!=pma || family.mipMapping!=mipMapping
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
	/** Optional resident-copy selection supplies metadata only; borrowing/reload eligibility remains
	 * mandatory. The adapter must submit the copy before acknowledgement, or request CPU rows again.
	 */
	public function next(maxBytes:Int,?staging:Bytes,?deadline:Float,?canCopy:(TextureData,Int)->Bool):TextureArrayPreparationRegion {
		if(disposed)throw new gx.errors.StateError("Array preparation is closed.");
		if(deadline!=null && gx.utils.TimeTools.nowSeconds()>=deadline)return null;
		while(layer<rows.length && layerComplete(layer))layer++;
		if(layer>=rows.length)return null;
		var snapshot=snapshots[layer],spec=snapshot.specs[levels[layer]],row=rows[layer];
		if(!snapshot.matches())throw new gx.errors.StateError("Array source changed during preparation.");
		if(maxBytes<spec.rowBytes)return null;
		var count=Std.int(Math.min(spec.rowCount-row,Math.floor(maxBytes/spec.rowBytes)));
		copyRegion=null;
		if(canCopy!=null && canCopy(sources[layer],levels[layer])) {
			copyRegion={layer:layer,level:levels[layer],data:sources[layer],revision:revisions[layer],
				rect:new Rectangle(0,row*spec.blockHeight,spec.width,Math.min(count*spec.blockHeight,spec.height-row*spec.blockHeight)),
				bytes:null,byteOffset:0,byteLength:count*spec.rowBytes,blockRows:count,gpuCopy:true};
			return copyRegion;
		}
		var bytes=snapshot.bytes.length>0 ? snapshot.bytes[levels[layer]] : null,offset=row*spec.rowBytes;
		if(snapshot.rowSource!=null && sources[layer].uploadOnly) {
			if(staging==null || staging.length>RELOAD_STAGING_BYTES || staging.length<spec.rowBytes)return null;
			if(reader==null) {
				var opened=snapshot.rowSource.open();
				if(disposed){if(opened!=null)opened.close();throw new gx.errors.StateError("Array preparation cancelled during source open.");}
				if(opened==null)throw new gx.errors.StateError("Row source returned no reader.");
				reader=opened;
			}
			// Opening and metadata polling can each perform synchronous work. Preserve the
			// owned reader across a yield instead of reopening it at the next boundary.
			if(deadline!=null && gx.utils.TimeTools.nowSeconds()>=deadline)return null;
			var activeReader=reader,ready=activeReader.ready;
			if(disposed)throw new gx.errors.StateError("Array preparation cancelled during source preparation.");
			if(!ready){if(activeReader.error!=null)throw activeReader.error;return null;}
			if(deadline!=null && gx.utils.TimeTools.nowSeconds()>=deadline)return null;
			count=Std.int(Math.min(count,Math.floor(staging.length/spec.rowBytes)));
			if(Std.isOfType(reader,IAsyncTextureRowReader)) {
				count=(cast reader:IAsyncTextureRowReader).tryReadRows(row,count,staging);
				if(count==0)return null;
			} else reader.readRows(row,count,staging);
			reloadBuffer=staging;bytes=staging;offset=0;
			if(disposed || !snapshot.matches())throw new gx.errors.StateError("Array source changed during reload.");
		}
		return {layer:layer,level:levels[layer],data:sources[layer],revision:revisions[layer],
			rect:new Rectangle(0,row*spec.blockHeight,spec.width,Math.min(count*spec.blockHeight,spec.height-row*spec.blockHeight)),
			bytes:bytes,byteOffset:offset,byteLength:count*spec.rowBytes,blockRows:count};
	}
	/** Advance only after successful upload; every mip of every layer precedes publication. */
	public function acknowledge(region:TextureArrayPreparationRegion):Void {
		if(disposed || region==null || layer>=sources.length || layerComplete(layer)) throw new gx.errors.StateError("Invalid array preparation acknowledgement.");
		var snapshot=snapshots[layer],spec=snapshot.specs[levels[layer]],rect=region.rect;
		var reload=snapshot.rowSource!=null && sources[layer].uploadOnly;
		var copy=region.gpuCopy==true;
		if(!snapshot.matches() || region.layer!=layer || region.level!=levels[layer] || region.data!=sources[layer] || region.revision!=revisions[layer]
			|| (copy ? region!=copyRegion || region.bytes!=null || region.byteOffset!=0
				: region.bytes!=(reload ? reloadBuffer : snapshot.bytes[levels[layer]]) || region.byteOffset!=(reload ? 0 : rows[layer]*spec.rowBytes))
			|| region.blockRows<=0 || region.blockRows>spec.rowCount-rows[layer] || region.byteLength!=region.blockRows*spec.rowBytes
			|| rect==null || rect.x!=0 || rect.y!=rows[layer]*spec.blockHeight || rect.width!=spec.width
			|| rect.height!=Math.min(region.blockRows*spec.blockHeight,spec.height-rect.y))
			throw new gx.errors.StateError("Invalid array preparation acknowledgement.");
		rows[layer]+=region.blockRows;
		copyRegion=null;
		if(rows[layer]==snapshots[layer].specs[levels[layer]].rowCount) {
			if(reader!=null){reader.close();reader=null;}reloadBuffer=null;
			levels[layer]++;if(!layerComplete(layer))rows[layer]=0;
		}
	}
	/** Cancels owned input, including asynchronous late delivery, never the producer recipe. */
	public function dispose():Void {if(reader!=null)reader.close();reader=null;reloadBuffer=null;copyRegion=null;disposed=true;}
}
typedef TextureArrayPreparationRegion = {
	var layer:Int; var level:Int; var data:TextureData; var revision:Int; var rect:Rectangle;
	var bytes:Bytes; var byteOffset:Int; var byteLength:Int; var blockRows:Int;
	var ?gpuCopy:Bool;
};
