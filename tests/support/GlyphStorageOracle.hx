package support;

import gx.display.BitmapData;
import gx.math.Rectangle;
import gx.text.FontAtlas;
import gx.text.FontAtlas.AtlasCollection;
import gx.text.FontAtlas.AtlasObject;
import gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer;
import gx.text.engine.TextShapingSettings;

/** Synthetic packing/lifetime probes, not a font-raster or GPU/frame benchmark. */
@:access(gx.text.AtlasCollection)
@:access(gx.text.AtlasRasterBucket)
@:access(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
class GlyphStorageOracle {
    static var checks:Int;
    static function check(value:Bool):Void {
        checks++; if (!value) throw 'Glyph storage check failed at '+checks;
    }
    public static function main():Void { trace(haxe.Json.stringify(run())); }
    public static function run():Dynamic {
        checks=0;
        var oldBudget=FontAtlas.maxIdleSharedGlyphBytes;
        FontAtlas.clearIdleSharedGlyphTextures();
        var profiles:Array<Dynamic>=[];
        var noCache:Dynamic=null, cached:Dynamic=null;
        try {
            FontAtlas.maxIdleSharedGlyphBytes=0;
            for (dimension in [12,24,40]) profiles.push(profile(dimension,1000));
            noCache=reopen(0,200);
            cached=reopen(256*256*4,200);
        } catch (error:Dynamic) {
            FontAtlas.clearIdleSharedGlyphTextures(); FontAtlas.maxIdleSharedGlyphBytes=oldBudget; throw error;
        }
        FontAtlas.clearIdleSharedGlyphTextures(); FontAtlas.maxIdleSharedGlyphBytes=oldBudget;
        return {passed:true,checks:checks,profiles:profiles,noCache:noCache,cached:cached};
    }
    static function profile(dimension:Int,count:Int):Dynamic {
        var collection=new AtlasCollection(), source=new BitmapData(dimension,dimension,true,0xFFFFFFFF);
        var set=collection._getOrCreateBucket(1000,0,1,new TextShapingSettings())._getOrCreatePageSet(256);
        var placements=[];
        for (i in 0...count) {
            var placement=set.reserveGlyphSlot(source);
            placement.atlas.bitmapData.copyPixels(source,source.rect,new gx.math.Point(placement.x,placement.y));
            placement.atlas.markGlyphPixelsChanged(new Rectangle(placement.x,placement.y,dimension,dimension));
            placements.push(placement);
        }
        var renderer=new GraphaxeTextRenderer(100,30), sourceBytes=0, payloadBytes=0;
        for (page in set.atlases) sourceBytes+=page.byteSize;
        for (placement in placements) {
            var texture=renderer._getTextureForTile(placement.atlas,placement.tileIndex);
            check(texture != null && texture.data.arrayFamily == placement.atlas.arrayFamily);
            var pixel=texture.toBitmapData(); check(pixel.getPixel32(0,0) == 0xFFFFFFFF); pixel.dispose();
        }
        for (entry in renderer._tilesetTextures) payloadBytes+=entry.baseTexture.data.pixels.length;
        var pages=set.atlases.length, family=set.atlases[0].arrayFamily;
        check(sourceBytes == payloadBytes); check(family.layerCount == pages);
        var result={glyphSize:dimension,glyphs:count,pageSize:256,pages:pages,occupiedPixels:count*dimension*dimension,
            pagePixels:pages*256*256,fillRatio:count*dimension*dimension/(pages*256*256),
            cpuSourceBytes:sourceBytes,cpuPayloadBytes:payloadBytes,
            arrayLayerBytes:family.layerCount*256*256*4,twoDimensionalPageBytes:sourceBytes};
        collection.dispose();
        for (entry in renderer._tilesetTextures) check(entry.baseTexture.data.arrayFamily == family && !entry.baseTexture.data.disposed);
        renderer.disposeOwnedResources(); check(family.layerCount == 0); source.dispose();
        return result;
    }
    static function reopen(budget:Int,count:Int):Dynamic {
        FontAtlas.maxIdleSharedGlyphBytes=budget;
        var bitmap=new BitmapData(256,256,true,0xFFFFFFFF), page=new AtlasObject(bitmap,null,null,-1);
        page.addRect(new Rectangle(0,0,12,12));
        var before=GraphaxeTextRenderer.sharedGlyphTextureStats(), firstData:gx.textures.TextureData=null;
        var start=haxe.Timer.stamp();
        for (i in 0...count) {
            var renderer=new GraphaxeTextRenderer(100,30), texture=renderer._getTextureForTile(page,0), data=texture.data;
            if (i == 0) firstData=data;
            if (budget > 0) check(data == firstData); else if (i > 0) check(data != firstData);
            renderer.disposeOwnedResources(); check(!page.isPinned);
            check(data.disposed == (budget == 0));
        }
        var elapsed=(haxe.Timer.stamp()-start)*1000;
        var after=GraphaxeTextRenderer.sharedGlyphTextureStats();
        var creations=after.independentPacks-before.independentPacks;
        var result={cycles:count,payloadCreations:creations,reuses:after.independentReuses-before.independentReuses,
            initialPixelCopyBytes:creations*256*256*4,idleBytes:after.idleBytes,elapsedMs:elapsed};
        page.dispose(); check(firstData.disposed); check(GraphaxeTextRenderer.sharedGlyphTextureStats().idleBytes == 0);
        bitmap.dispose(); return result;
    }
}
