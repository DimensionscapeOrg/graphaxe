package gx.textures._internal;

import gx.math.Rectangle;

/** Frozen single-page row plan. No scheduling or residency policy. */
class TexturePixelPreparation {
	public var data(default,null):TextureData;
	public var revision(default,null):Int;
	public var rows(default,null):Int=0;
	public var complete(get,never):Bool;
	private var width:Int;
	private var height:Int;
	private var pixels:haxe.io.Bytes;
	private var pma:Bool;
	public function new(data:TextureData) {
		if(data==null || data.disposed || data.arrayFamily!=null || data.isRenderTarget() || data.isCompressed()
			|| data.usesMipMapping() || data.width<=0 || data.height<=0 || data.pixels==null || data.pixels.length!=data.width*data.height*4)
			throw new gx.errors.ArgumentError("Pixel preparation requires a frozen standalone CPU RGBA backing.");
		this.data=data;revision=data.contentRevision;width=data.width;height=data.height;pixels=data.pixels;pma=data.premultipliedAlpha;
	}
	public function matches():Bool return !data.disposed && data.arrayFamily==null && data.contentRevision==revision
		&& data.width==width && data.height==height && data.pixels==pixels && data.premultipliedAlpha==pma
		&& !data.isRenderTarget() && !data.isCompressed() && !data.usesMipMapping();
	private function get_complete():Bool return rows==height;
	public function next(maxBytes:Int):Rectangle {
		if(complete || maxBytes<width*4)return null;
		return new Rectangle(0,rows,width,Math.min(height-rows,Math.floor(maxBytes/(width*4))));
	}
	public function acknowledge(part:Rectangle):Void {
		if(part==null || part.x!=0 || part.y!=rows || part.width!=width || !Math.isFinite(part.height)
			|| part.height!=Std.int(part.height) || part.height<=0 || part.bottom>height)
			throw new gx.errors.StateError("Invalid pixel preparation acknowledgement.");
		rows+=Std.int(part.height);
	}
}
