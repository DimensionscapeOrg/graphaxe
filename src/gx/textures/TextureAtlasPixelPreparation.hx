package gx.textures;

import gx.math.Rectangle;

/** Incremental raw CPU packing into a reserved atlas entry. The entry is NOT ready for drawing
 * until complete. Keep the page unpublished while packing; source bytes are borrowed read-only.
 * No timers, threads or scheduling policy are imposed by GX.
 */
class TextureAtlasPixelPreparation {
	public var texture(default,null):Texture;
	public var complete(get,never):Bool;
	private var atlas:DynamicTextureAtlas;
	private var region:Rectangle;
	private var bytes:haxe.io.Bytes;
	private var row:Int=0;
	private var width:Int;
	private var height:Int;
	private var padding:Int;
	@:allow(gx.textures.DynamicTextureAtlas)
	private function new(atlas:DynamicTextureAtlas,texture:Texture,region:Rectangle,bytes:haxe.io.Bytes) {
		this.atlas=atlas;this.texture=texture;this.region=region;this.bytes=bytes;
		width=Std.int(region.width);height=Std.int(region.height);padding=atlas.options.padding;
	}
	private function get_complete():Bool return row==height+2*padding;
	/**
	 * Returns copied destination bytes (including extrusion). A sub-row budget makes no progress.
	 *
	 * @throws StateError If the entry was taken off the page before it was complete: something else may have its place now.
	 */
	public function advance(maxCopyBytes:Int):Int {
		if(maxCopyBytes<0)throw new gx.errors.ArgumentError("Atlas copy budget must be non-negative.");
		var stride=(width+2*padding)*4;
		if(complete)return 0;
		if(!@:privateAccess atlas.isPreparing(region))throw new gx.errors.StateError("The atlas entry was taken away before all of it was written.");
		if(maxCopyBytes<stride)return 0;
		var count=Std.int(Math.min(height+2*padding-row,Math.floor(maxCopyBytes/stride)));
		var upload=haxe.io.Bytes.alloc(count*stride);
		for(y in 0...count) {
			var sourceRow=Std.int(Math.max(0,Math.min(height-1,row+y-padding))),at=y*stride;
			upload.blit(at+padding*4,bytes,sourceRow*width*4,width*4);
			for(x in 0...padding) {
				upload.blit(at+x*4,bytes,sourceRow*width*4,4);
				upload.blit(at+(padding+width+x)*4,bytes,(sourceRow*width+width-1)*4,4);
			}
		}
		@:privateAccess atlas.writePreparedRows(Std.int(region.x)-padding,Std.int(region.y)-padding+row,width+2*padding,count,upload);
		row+=count;
		if(complete)@:privateAccess atlas.endPreparation(region);
		return upload.length;
	}
}
