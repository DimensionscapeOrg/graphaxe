package gx.textures._internal;

import gx.math.Rectangle;

/** Per-consumer snapshot; never consumes the source's update journal or changes packing policy. */
class TextureArrayUploadState {
    public var width(default,null):Int;
    public var height(default,null):Int;
    public var premultipliedAlpha(default,null):Bool;
    public var mipMapping(default,null):Bool;
    public var sources(default,null):Array<TextureData> = [];
    public var revisions(default,null):Array<Int> = [];

    public function new(family:TextureArrayFamily) {
        width=family.width; height=family.height; premultipliedAlpha=family.premultipliedAlpha;
        mipMapping=family.mipMapping;
        for (layer in 0...family.layerCount) {
            var data=family.getTextureDataAt(layer);
            sources.push(data); revisions.push(data != null ? @:privateAccess data.__revision : -1);
        }
    }
    /**
     * Whether the storage can be kept and only what changed be sent: some of a layer, or all of one that another texture
     * has now. False requires the existing full path: incompatible storage, or layers that can't be sent by themselves.
     */
    public function canPatch(family:TextureArrayFamily):Bool {
        if (family == null || family.width != width || family.height != height || family.isCompressedFamily()
            || family.mipMapping != mipMapping || family.premultipliedAlpha != premultipliedAlpha
            || family.layerCount != sources.length) return false;
        var live=false;
        for (layer in 0...sources.length) {
            var data=family.getTextureDataAt(layer);
            if (data == null) continue;
            live=true;
            if (data.disposed || data.arrayFamily != family || data.arrayFamilyLayer != layer
                || data.isCompressed() || data.isRenderTarget() || data.width != width || data.height != height
                || data.premultipliedAlpha != premultipliedAlpha || data.usesMipMapping() != mipMapping || data.pixels == null
                || data.pixels.length < width*height*4) return false;
            @:privateAccess if (mipMapping && (data != sources[layer] || data.__revision != revisions[layer])) return false;
        }
        return live;
    }
    /** Its layer is given up. @return Whether any other is still in use. */
    public function forget(data:TextureData):Bool {
        var live=false;
        for (layer in 0...sources.length) {
            if (sources[layer] == data) { sources[layer]=null; revisions[layer]=-1; }
            else if (sources[layer] != null && !sources[layer].disposed) live=true;
        }
        return live;
    }
    /** Call only after canPatch. Empty means no upload; null means a full upload is required. */
    public function pending(family:TextureArrayFamily):Array<TextureArrayRegionUpdate> {
        if (!canPatch(family)) return null;
        var result:Array<TextureArrayRegionUpdate>=[];
        for (layer in 0...sources.length) {
            var data=family.getTextureDataAt(layer);
            @:privateAccess if (data != null && (data != sources[layer] || data.__revision != revisions[layer])) {
                var dirty=data == sources[layer] ? data.__dirtyPixelsSince(revisions[layer]) : null;
                result.push({layer:layer,data:data,revision:data.__revision,rect:dirty != null ? dirty : new Rectangle(0,0,width,height)});
            }
        }
        return result;
    }
    /** Advance only the successfully recorded/submitted revisions, not later source revisions. */
    public function acknowledge(updates:Array<TextureArrayRegionUpdate>):Void {
        for (update in updates) { sources[update.layer]=update.data; revisions[update.layer]=update.revision; }
    }
}

typedef TextureArrayRegionUpdate = {
    var layer:Int;
    var data:TextureData;
    var revision:Int;
    var rect:Rectangle;
}
