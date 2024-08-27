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
    /** False requires the existing full path: incompatible storage, membership, or missing history. */
    public function canPatch(family:TextureArrayFamily):Bool {
        if (family == null || family.width != width || family.height != height || family.isCompressedFamily()
            || family.mipMapping != mipMapping || family.premultipliedAlpha != premultipliedAlpha
            || family.layerCount != sources.length) return false;
        for (layer in 0...sources.length) {
            var data=family.getTextureDataAt(layer);
            if (data != sources[layer]) return false;
            if (data == null) continue;
            if (data.disposed || data.arrayFamily != family || data.arrayFamilyLayer != layer
                || data.isCompressed() || data.isRenderTarget() || data.width != width || data.height != height
                || data.premultipliedAlpha != premultipliedAlpha || data.usesMipMapping() != mipMapping || data.pixels == null
                || data.pixels.length < width*height*4) return false;
            @:privateAccess if (data.__revision != revisions[layer]
                && (mipMapping || data.__dirtyPixelsSince(revisions[layer]) == null)) return false;
        }
        return true;
    }
    /** Call only after canPatch. Empty means no upload; null means a full upload is required. */
    public function pending(family:TextureArrayFamily):Array<TextureArrayRegionUpdate> {
        if (!canPatch(family)) return null;
        var result:Array<TextureArrayRegionUpdate>=[];
        for (layer in 0...sources.length) {
            var data=sources[layer];
            @:privateAccess if (data != null && data.__revision != revisions[layer])
                result.push({layer:layer,data:data,revision:data.__revision,rect:data.__dirtyPixelsSince(revisions[layer])});
        }
        return result;
    }
    /** Advance only the successfully recorded/submitted revisions, not later source revisions. */
    public function acknowledge(updates:Array<TextureArrayRegionUpdate>):Void {
        for (update in updates) revisions[update.layer]=update.revision;
    }
}

typedef TextureArrayRegionUpdate = {
    var layer:Int;
    var data:TextureData;
    var revision:Int;
    var rect:Rectangle;
}
