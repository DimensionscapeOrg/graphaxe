package gx.textures;

import gx.assets.IAssetByteSource;
import gx.rendering.TextureUploadSpec;
import gx.errors.StateError;
import haxe.io.Bytes;

/** Single selected KTX2 level, reopened through the caller's asset resolver. No filesystem policy.
 * Parsing is metadata-bounded and deferred until reader polling at the preparation boundary.
 */
class Ktx2TextureRowSource implements ITextureRowSource {
	public var spec(get,never):TextureUploadSpec;
	public var valid(get,never):Bool;
	private var description:TextureUploadSpec;
	private var current:Void->Bool;
	private var opener:(IAssetByteSource->Void,Dynamic->Void)->Void;
	private var level:Int;
	private var metadataBytes:Int;
	private function get_spec():TextureUploadSpec return description;
	private function get_valid():Bool return current();
	public function new(spec:TextureUploadSpec,level:Int,opener:(IAssetByteSource->Void,Dynamic->Void)->Void,
		current:Void->Bool,metadataBytes:Int=65536) {
		if(spec==null || level<0 || opener==null || current==null || metadataBytes<104)
			throw new gx.errors.ArgumentError("Invalid KTX2 row reload recipe.");
		description=spec;this.level=level;this.opener=opener;this.current=current;this.metadataBytes=metadataBytes;
	}
	public function open():ITextureRowReader {
		if(!valid)throw new StateError("Texture row source was revoked.");
		return new Ktx2RowReader(this,level,opener,metadataBytes);
	}
}

private class Ktx2RowReader implements ITextureRowReader {
	public var ready(get,never):Bool;
	public var error(get,never):Dynamic;
	private var owner:ITextureRowSource;
	private var source:IAssetByteSource;
	private var reader:Ktx2Reader;
	private var failure:Dynamic;
	private var closed=false;
	private var delivered=false;
	private var level:Int;
	private var metadataBytes:Int;
	public function new(owner:ITextureRowSource,level:Int,opener:(IAssetByteSource->Void,Dynamic->Void)->Void,metadataBytes:Int) {
		this.owner=owner;this.level=level;this.metadataBytes=metadataBytes;
		try opener(function(input) {
			if(closed || delivered || failure!=null || !owner.valid) {if(input!=null)input.close();return;}
			delivered=true;source=input;
			if(input==null)failure=new StateError("Row source returned no input.");
		},function(error) {if(!closed && !delivered)failure=error!=null ? error : new StateError("Row source open failed.");})
		catch(error:Dynamic){failure=error;close();}
	}
	private function get_error():Dynamic return failure;
	private function get_ready():Bool {
		if(closed || failure!=null)return false;
		if(!owner.valid){failure=new StateError("Texture row source was revoked.");close();return false;}
		if(source==null)return false;
		if(reader==null)try {
			if(!source.streaming)throw new StateError("Row reload requires a genuinely streaming input.");
			reader=new Ktx2Reader(source,metadataBytes);
			var info=reader.level(level),spec=owner.spec;
			if(info.width!=spec.width || info.height!=spec.height || reader.family!=spec.family || reader.internalFormat!=spec.internalFormat
				|| reader.premultipliedAlpha!=spec.premultipliedAlpha || info.byteLength!=spec.byteLength)
				throw new StateError("Reloaded KTX2 layout differs from the published source.");
		} catch(error:Dynamic){failure=error;close();return false;}
		return true;
	}
	public function readRows(row:Int,count:Int,destination:Bytes):Void {
		if(!ready)throw new StateError("Texture row reader is not ready.");
		try reader.readRows(level,row,count,destination) catch(error:Dynamic){failure=error;close();throw error;}
	}
	public function close():Void {
		if(closed)return;closed=true;reader=null;
		if(source!=null){var previous=source;source=null;previous.close();}
	}
}
