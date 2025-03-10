package cases.text;

import gx.display.BitmapData;
import gx.math.Rectangle;
import gx.text.FontAtlas.AtlasObject;
import gx.text.FontAtlas;
import gx.text.FontAtlas.AtlasCollection;
import gx.text._internal.TextTileset;
import gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer;
import gx.text.engine.TextShapingSettings;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureSmoothing;
import utest.Assert;
import utest.Test;

@:access(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
@:access(gx.text.AtlasCollection)
@:access(gx.text.AtlasRasterBucket)
class SharedGlyphTextureTest extends Test {
    var fields:Array<GraphaxeTextRenderer>;
    var pages:Array<AtlasObject>;
    var bitmaps:Array<BitmapData>;
    var families:Array<TextureArrayFamily>;
    function setup():Void {
        FontAtlas.clearIdleSharedGlyphTextures(); FontAtlas.maxIdleSharedGlyphBytes=0;
        fields=[]; pages=[]; bitmaps=[]; families=[];
    }
    function teardown():Void {
        for (field in fields) field.disposeOwnedResources();
        for (page in pages) page.dispose();
        for (bitmap in bitmaps) bitmap.dispose();
        for (family in families) family.dispose();
        FontAtlas.maxIdleSharedGlyphBytes=8*1024*1024;
    }
    function field():GraphaxeTextRenderer {
        var value = new GraphaxeTextRenderer(100,30); fields.push(value); return value;
    }
    function page():AtlasObject {
        var family = new TextureArrayFamily('test-font-'+families.length); families.push(family);
        var bitmap = new BitmapData(256,256,true,0xFFFFFFFF); bitmaps.push(bitmap);
        var value = new AtlasObject(bitmap,null,family,0); value.addRect(new Rectangle(0,0,12,12));
        pages.push(value); return value;
    }
    public function testFieldsShareOnePageAndKeepArrayMembership():Void {
        var p=page(), a=field(), b=field(), c=field();
        var ta=a._getTextureForTile(p,0), tb=b._getTextureForTile(p,0), tc=c._getTextureForTile(p,0);
        Assert.isTrue(ta == tb && tb == tc);
        Assert.isTrue(ta.data == tb.data && tb.data == tc.data);
		Assert.isTrue(ta.data.allowFamilyPlacement);
        Assert.equals(p.arrayFamily,ta.data.arrayFamily);
        Assert.isTrue(p.isPinned);
        Assert.equals(ta.data,p.arrayFamily.getTextureDataAt(0));
        b.disposeOwnedResources(); b.disposeOwnedResources();
        Assert.isFalse(ta.data.disposed);
        c.disposeOwnedResources(); Assert.isFalse(ta.data.disposed);
        var data=ta.data; a.disposeOwnedResources();
        Assert.isTrue(data.disposed);
        Assert.isFalse(p.isPinned);
        Assert.isNull(p.arrayFamily.getTextureDataAt(0));
        var next=field()._getTextureForTile(p,0);
        Assert.isFalse(next.data == data);
        Assert.equals(p.arrayFamily,next.data.arrayFamily);
    }
    public function testPageRevisionRefreshesOnceForAllFields():Void {
        var p=page(), a=field(), b=field();
        var ta=a._getTextureForTile(p,0), tb=b._getTextureForTile(p,0);
        @:privateAccess var initial=ta.data.__revision;
        p.bitmapData.setPixel32(0,0,0xFF112233); p.revision++;
        Assert.equals(ta,b._getTextureForTile(p,0));
        @:privateAccess Assert.equals(initial+1,ta.data.__revision);
        Assert.equals(ta,a._getTextureForTile(p,0));
        @:privateAccess Assert.equals(initial+1,tb.data.__revision);
        var copy=ta.data.pixels;
        Assert.equals(0x11,copy.get(0)); Assert.equals(0x22,copy.get(1)); Assert.equals(0x33,copy.get(2));
        Assert.equals(p.arrayFamily,ta.data.arrayFamily);
    }
    public function testTrackedWritesPatchIndependentPagesOnceWithoutReplacingPixels():Void {
        var p=page(), a=field(), b=field(), texture=a._getTextureForTile(p,0);
        b._getTextureForTile(p,0);
        var data=texture.data, bytes=data.pixels;
        @:privateAccess var first=data.__revision;
        p.bitmapData.setPixel32(1,2,0); p.markGlyphPixelsChanged(new Rectangle(1,2,1,1));
        p.bitmapData.setPixel32(2,3,0x804488CC); p.markGlyphPixelsChanged(new Rectangle(2,3,1,1));
        Assert.equals(texture,b._getTextureForTile(p,0));
        Assert.isTrue(bytes == data.pixels);
        @:privateAccess Assert.equals(first+1,data.__revision);
        @:privateAccess var dirty=data.__dirtyPixelsSince(first);
        Assert.notNull(dirty);
        if (dirty != null) {
            Assert.equals(1.0,dirty.x); Assert.equals(2.0,dirty.y);
            Assert.equals(2.0,dirty.width); Assert.equals(2.0,dirty.height);
            @:privateAccess var patch=data.__pixelRegionBytes(dirty);
            Assert.equals(16,patch.length);
            Assert.equals(p.bitmapData.getPixels(dirty).toHex(),patch.toHex());
        }
        Assert.equals(0,bytes.get((2*256+1)*4+3));
        Assert.equals(255,bytes.get(0)); Assert.equals(255,bytes.get(3));
        Assert.equals(texture,a._getTextureForTile(p,0));
        @:privateAccess Assert.equals(first+1,data.__revision);
        Assert.equals(p.arrayFamily,data.arrayFamily);
        @:privateAccess var second=data.__revision;
        p.bitmapData.setPixel32(4,5,0xFF112233); p.markGlyphPixelsChanged(new Rectangle(4,5,1,1));
        a._getTextureForTile(p,0);
        @:privateAccess var nextDirty=data.__dirtyPixelsSince(second);
        Assert.notNull(nextDirty);
        if (nextDirty != null) { @:privateAccess Assert.equals(4,data.__pixelRegionBytes(nextDirty).length); }
        @:privateAccess var accumulated=data.__dirtyPixelsSince(first);
        Assert.notNull(accumulated); if (accumulated != null) Assert.equals(4.0,accumulated.width);
    }
    public function testUntrackedAndExpiredIndependentUpdatesUseFullReplacement():Void {
        var p=page(), a=field(), texture=a._getTextureForTile(p,0), data=texture.data, original=data.pixels;
        @:privateAccess var first=data.__revision;
        p.bitmapData.setPixel32(0,0,0xFF123456); p.revision++;
        a._getTextureForTile(p,0);
        Assert.isFalse(original == data.pixels);
        @:privateAccess Assert.isNull(data.__dirtyPixelsSince(first));
        Assert.equals(0x12,data.pixels.get(0));
        var before=data.pixels;
        for (i in 0...70) {
            p.bitmapData.setPixel32(1,1,i); p.markGlyphPixelsChanged(new Rectangle(1,1,1,1));
        }
        a._getTextureForTile(p,0);
        Assert.isFalse(before == data.pixels);
        Assert.equals(p.bitmapData.getPixels(p.bitmapData.rect).toHex(),data.pixels.toHex());
    }
    public function testTrackedWritesAlsoPatchPlainTwoDimensionalFontTextures():Void {
        var bitmap=new BitmapData(32,32,true,0xFFFFFFFF); bitmaps.push(bitmap);
        var p=new AtlasObject(bitmap,null,null,-1); p.addRect(new Rectangle(0,0,12,12)); pages.push(p);
        var a=field(), texture=a._getTextureForTile(p,0), data=texture.data, bytes=data.pixels;
        @:privateAccess var first=data.__revision;
        bitmap.setPixel32(1,1,0); p.markGlyphPixelsChanged(new Rectangle(1,1,1,1));
        Assert.equals(texture,a._getTextureForTile(p,0)); Assert.isNull(data.arrayFamily);
        Assert.isTrue(bytes == data.pixels);
        @:privateAccess var dirty=data.__dirtyPixelsSince(first); Assert.notNull(dirty);
        if (dirty != null) { @:privateAccess Assert.equals(4,data.__pixelRegionBytes(dirty).length); }
        Assert.equals(0,bytes.get((1*32+1)*4+3));
    }
    public function testRetiredPageStaysAliveUntilItsLastUsingFieldReleases():Void {
        var p=page(), a=field(), b=field();
        var ta=a._getTextureForTile(p,0), tb=b._getTextureForTile(p,0);
        a._textMeshLayer.addGlyph(ta,0,0);
        p.dispose();
        b._purgeUnusedTilesetTextureEntries();
        a._purgeUnusedTilesetTextureEntries();
        Assert.isFalse(ta.data.disposed);
        Assert.isNull(a._getTextureForTile(p,0));
        var data=ta.data; a.clearTextTiles(); a._purgeUnusedTilesetTextureEntries();
        Assert.isTrue(data.disposed);
        Assert.isFalse(GraphaxeTextRenderer._sharedTilesetTextures.exists(p));
    }
    public function testDistinctPagesNeverAliasAndFilteringIsUnchanged():Void {
        var a=field(), first=page(), second=page();
        Assert.isFalse(a._getTextureForTile(first,0).data == a._getTextureForTile(second,0).data);
        Assert.equals(TextureSmoothing.NONE,a._textMeshLayer.contentSmoothing);
    }
    public function testChangingTextReleasesUnusedLivePagesWithoutEvictingAnotherField():Void {
        var p=page(), a=field(), b=field();
        var ta=a._getTextureForTile(p,0), tb=b._getTextureForTile(p,0);
        a._textMeshLayer.addGlyph(ta,0,0); b._textMeshLayer.addGlyph(tb,0,0);
        a.clearTextTiles(); a._purgeUnusedTilesetTextureEntries();
        Assert.isTrue(p.isPinned); Assert.isFalse(tb.data.disposed);
        Assert.isFalse(a._tilesetTextures.exists(p));
        Assert.isTrue(b._tilesetTextures.exists(p));
        var data=tb.data; b.clearTextTiles(); b._purgeUnusedTilesetTextureEntries();
        Assert.isTrue(data.disposed); Assert.isFalse(p.isPinned);
        Assert.isFalse(GraphaxeTextRenderer._sharedTilesetTextures.exists(p));
    }
    public function testResidentPageCannotBeEvictedUntilLiveGlyphsReleaseIt():Void {
        var collection=new AtlasCollection(), small=new BitmapData(12,12,true,0xFFFFFFFF), large=new BitmapData(254,254,true,0xFFFFFFFF);
        var set=collection._getOrCreateBucket(1000,0,1,new TextShapingSettings())._getOrCreatePageSet(256);
        var p=set.reserveGlyphSlot(small).atlas;
        var f=field(), texture=f._getTextureForTile(p,0); f._textMeshLayer.addGlyph(texture,0,0);
        set.reserveGlyphSlot(large);
        Assert.isFalse(p.isEvictable());
        f.clearTextTiles(); f._purgeUnusedTilesetTextureEntries();
        Assert.isTrue(p.isEvictable()); Assert.isTrue(set.evictAtlas(p));
        var next=set.reserveGlyphSlot(large).atlas;
        Assert.equals(p.arrayLayer,next.arrayLayer);
        Assert.notEquals(set.atlases[0].arrayLayer,next.arrayLayer);
        collection.dispose(); small.dispose(); large.dispose();
    }
    public function testReplacingGenericTilesetBitmapRefreshesTheSharedPayload():Void {
        var first=new BitmapData(16,16,true,0xFFFFFFFF), second=new BitmapData(16,16,true,0xFF123456);
        bitmaps.push(first); bitmaps.push(second);
        var tiles=new TextTileset(first,[new Rectangle(0,0,8,8)]), a=field(), b=field();
        var ta=a._getTextureForTile(tiles,0), tb=b._getTextureForTile(tiles,0);
        tiles.bitmapData=second;
        Assert.equals(ta,b._getTextureForTile(tiles,0));
        Assert.equals(0x12,ta.data.pixels.get(0));
        Assert.isTrue(ta.data == tb.data);
    }
    public function testSubpixelBucketsReserveDistinctLayersInTheirSharedFamily():Void {
        var collection=new AtlasCollection();
        var glyph=new BitmapData(12,12,true,0xFFFFFFFF);
        var settings=new TextShapingSettings();
        var a=collection._getOrCreateBucket(1000,0,2,settings)._getOrCreatePageSet(256);
        var b=collection._getOrCreateBucket(1000,1,2,settings)._getOrCreatePageSet(256);
        var pa=a.reserveGlyphSlot(glyph).atlas, pb=b.reserveGlyphSlot(glyph).atlas;
        var family=pa.arrayFamily;
        Assert.equals(family,pb.arrayFamily);
        Assert.notEquals(pa.arrayLayer,pb.arrayLayer);
        var f=field(); var ta=f._getTextureForTile(pa,0), tb=f._getTextureForTile(pb,0);
        Assert.equals(family,ta.data.arrayFamily); Assert.equals(family,tb.data.arrayFamily);
        collection.dispose(); glyph.dispose();
        Assert.equals(family,ta.data.arrayFamily); Assert.equals(family,tb.data.arrayFamily);
        f.disposeOwnedResources(); Assert.isTrue(ta.data == null || ta.data.disposed);
        Assert.equals(0,family.layerCount);
    }
}
