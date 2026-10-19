package gx.textures;

import gx.assets.PackedTextureVariantFamily;
import gx.rendering.TextureUploadSpec;
import haxe.io.Bytes;

/** Frozen payload/layout metadata for explicit borrowing and staged uploads. No packing policy.
 * Compressed bytes are borrowed, never decoded or copied. In-place byte edits require a revision
 * notification, just like RGBA pixels; replacing level objects/buffers is detected independently.
 */
class TexturePayloadSnapshot {
	private static final astcDimensions = [4,4, 5,4, 5,5, 6,5, 6,6, 8,5, 8,6, 8,8, 10,5, 10,6, 10,8, 10,10, 12,10, 12,12];
	public var data(default,null):TextureData;
	public var revision(default,null):Int;
	public var key(default,null):String;
	public var byteLength(default,null):Int;
	public var specs(default,null):Array<TextureUploadSpec> = [];
	public var bytes(default,null):Array<Bytes> = [];
	private var compressed:CompressedTextureData;
	public var rowSource(default,null):ITextureRowSource;
	private var pma:Bool;
	private var levels:Array<CompressedTextureData.CompressedTextureLevel> = [];
	public function new(data:TextureData) {
		if (!canBorrow(data)) throw new gx.errors.ArgumentError("Payload borrowing requires retained pixels/blocks or a valid bounded reload recipe.");
		this.data=data; revision=data.contentRevision; key=layoutKey(data); byteLength=storageBytes(data); pma=data.premultipliedAlpha;
		compressed=data.compressed;
		rowSource=data.rowSource;
		if(data.uploadOnly)specs.push(data.uploadSpec);
		else if (compressed!=null) {
			for (level in compressed.levels) {
				levels.push(level); bytes.push(level.bytes);
				specs.push(new TextureUploadSpec(level.width,level.height,null,compressed.family,compressed.internalFormat));
			}
		} else { bytes.push(data.pixels); specs.push(new TextureUploadSpec(data.width,data.height)); }
	}
	public function matches():Bool {
		if (!canBorrow(data) || data.contentRevision!=revision || data.width!=specs[0].width || data.height!=specs[0].height
			|| data.premultipliedAlpha!=pma || data.compressed!=compressed || (compressed!=null && compressed.levels.length!=levels.length)) return false;
		if(rowSource!=null && data.uploadOnly)return data.rowSource==rowSource && data.uploadSpec==specs[0] && rowSource.valid;
		if (compressed==null) return data.pixels==bytes[0];
		for (i in 0...levels.length) if (compressed.levels[i]!=levels[i] || levels[i].bytes!=bytes[i]) return false;
		return true;
	}
	/** Reuse raw metadata for regional producer refreshes; compressed generations stay immutable. */
	public function refreshRaw():Void {
		if (compressed!=null || !canBorrow(data) || data.isCompressed() || data.uploadOnly || data.width!=specs[0].width
			|| data.height!=specs[0].height || data.premultipliedAlpha!=pma)
			throw new gx.errors.StateError("Raw payload refresh changed compatibility.");
		revision=data.contentRevision;bytes[0]=data.pixels;
	}
	/** Allocation-free validation; payload construction alone does not establish a supported layout. */
	public static function canBorrow(data:TextureData):Bool {
		if (data==null || data.disposed || data.isRenderTarget() || data.width<=0 || data.height<=0
			|| (data.options!=null && (data.options.repeat || data.options.forcePotTexture || data.options.optimizeForRenderToTexture))) return false;
		if(data.uploadOnly) {
			var spec=data.uploadSpec;
			return spec!=null && data.compressed==null && data.pixels==null && !data.usesMipMapping()
				&& data.rowSource!=null && data.rowSource.valid && data.rowSource.spec==spec && spec.width==data.width && spec.height==data.height
				&& spec.premultipliedAlpha==data.premultipliedAlpha;
		}
		if (!data.isCompressed()) return !data.usesMipMapping() && data.pixels!=null && data.pixels.length==data.width*1.0*data.height*4;
		var payload=data.compressed;
		if (payload==null || payload.width!=data.width || payload.height!=data.height || payload.levels.length==0) return false;
		var bw=4,bh=4;
		if (payload.family==PackedTextureVariantFamily.BC7) {
			if (payload.internalFormat!=0x8E8C && payload.internalFormat!=0x8E8D) return false;
		} else if (payload.family==PackedTextureVariantFamily.ASTC) {
			var index=payload.internalFormat>=0x93D0 ? payload.internalFormat-0x93D0 : payload.internalFormat-0x93B0;
			if (index<0 || index>13) return false;
			bw=astcDimensions[index*2]; bh=astcDimensions[index*2+1];
		} else return false;
		var w=data.width,h=data.height,total=0.0;
		for (i in 0...payload.levels.length) {
			var level=payload.levels[i],size=Math.ceil(w/bw)*1.0*Math.ceil(h/bh)*16;
			if (size>2147483647.0 || level==null || level.width!=w || level.height!=h || level.bytes==null || level.bytes.length!=size) return false;
			total+=size;
			if (total>2147483647.0 || (w==1 && h==1 && i+1<payload.levels.length)) return false;
			w=w>1 ? w>>1 : 1; h=h>1 ? h>>1 : 1;
		}
		return total==payload.totalBytes;
	}
	/** Call after canBorrow. Compatible compressed members retain identical format and mip layout. */
	public static function layoutKey(data:TextureData):String {
		var payload=data.compressed;
		return data.width+":"+data.height+":"+data.premultipliedAlpha+":"+
			(payload!=null ? payload.family+":"+payload.internalFormat+":"+payload.levels.length
			: data.uploadOnly && data.isCompressed() ? data.uploadSpec.family+":"+data.uploadSpec.internalFormat+":1" : "rgba8");
	}
	public static function storageBytes(data:TextureData):Int return data.compressed!=null ? data.compressed.totalBytes : data.uploadOnly ? data.uploadSpec.byteLength : Std.int(data.width*1.0*data.height*4);
	public static function firstRowBytes(data:TextureData):Int {
		if(data.uploadOnly)return data.uploadSpec.rowBytes;
		var payload=data.compressed;
		if (payload==null) return data.width*4;
		var bw=payload.family==PackedTextureVariantFamily.BC7 ? 4 : astcDimensions[(payload.internalFormat>=0x93D0 ? payload.internalFormat-0x93D0 : payload.internalFormat-0x93B0)*2];
		return Math.ceil(data.width/bw)*16;
	}
}
