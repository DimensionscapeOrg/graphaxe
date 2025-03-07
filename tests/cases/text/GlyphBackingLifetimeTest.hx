package cases.text;

import gx.display.BitmapData;
import gx.errors.StateError;
import gx.math.Rectangle;
import gx.text.FontAtlas;
import gx.text.FontAtlas.AtlasCollection;
import gx.text.FontAtlas.AtlasObject;
import gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer;
import gx.text.engine.TextShapingSettings;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import gx.textures._internal.TextureArrayLayerAllocator;
import utest.Assert;
import utest.Test;

@:access(gx.text.AtlasCollection)
@:access(gx.text.AtlasRasterBucket)
@:access(gx.text.AtlasObject)
@:access(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
class GlyphBackingLifetimeTest extends Test {
    function setup():Void { FontAtlas.clearIdleSharedGlyphTextures(); FontAtlas.maxIdleSharedGlyphBytes=0; }
    function teardown():Void { FontAtlas.clearIdleSharedGlyphTextures(); FontAtlas.maxIdleSharedGlyphBytes=8*1024*1024; }

    public function testCollectionRetirementKeepsLiveFamilyAndReleasesOwnedSource():Void {
        var collection=new AtlasCollection(), source=new BitmapData(254,254,true,0xFFFFFFFF);
        var set=collection._getOrCreateBucket(1000,0,1,new TextShapingSettings())._getOrCreatePageSet(256);
        var first=set.reserveGlyphSlot(source).atlas, second=set.reserveGlyphSlot(source).atlas;
        var cpuFirst=first.bitmapData, cpuSecond=second.bitmapData, family=first.arrayFamily;
        var a=new GraphaxeTextRenderer(100,30), b=new GraphaxeTextRenderer(100,30);
        var one=a._getTextureForTile(first,0), two=b._getTextureForTile(second,0), dataOne=one.data, dataTwo=two.data;
        Assert.isFalse(set.evictAtlas(first)); // Direct eviction obeys live pins too.
        collection.dispose(); collection.dispose();
        Assert.isTrue(first.isRetired); Assert.isTrue(second.isRetired);
        Assert.equals(0,cpuFirst.width); Assert.equals(0,cpuSecond.width);
        Assert.isNull(first.bitmapData); Assert.isNull(a._getTextureForTile(first,0));
        Assert.equals(family,dataOne.arrayFamily); Assert.equals(family,dataTwo.arrayFamily);
        Assert.equals(dataOne,family.getTextureDataAt(first.arrayLayer));
        a.disposeOwnedResources(); a.disposeOwnedResources();
        Assert.isTrue(dataOne.disposed); Assert.isFalse(dataTwo.disposed);
        Assert.equals(family,dataTwo.arrayFamily);
        b.disposeOwnedResources(); Assert.isTrue(dataTwo.disposed); Assert.equals(0,family.layerCount);
        source.dispose();
    }

    public function testIndependentIdleReuseAndDirtyRefreshDoNotPinCpuPages():Void {
        FontAtlas.maxIdleSharedGlyphBytes=4096;
        var bitmap=new BitmapData(32,32,true,0xFFFFFFFF), page=new AtlasObject(bitmap,null,null,-1);
        page.addRect(new Rectangle(0,0,12,12));
        var a=new GraphaxeTextRenderer(100,30), glyph=a._getTextureForTile(page,0), data=glyph.data, bytes=data.pixels;
        a.disposeOwnedResources(); Assert.isFalse(page.isPinned); Assert.isFalse(data.disposed);
        Assert.equals(4096,GraphaxeTextRenderer.sharedGlyphTextureStats().idleBytes);
        var before=GraphaxeTextRenderer.sharedGlyphTextureStats();
        bitmap.setPixel32(0,0,0xFF123456); page.markGlyphPixelsChanged(new Rectangle(0,0,1,1));
        var b=new GraphaxeTextRenderer(100,30), next=b._getTextureForTile(page,0);
        Assert.equals(glyph,next); Assert.equals(bytes,data.pixels); Assert.equals(0x12,data.pixels.get(0));
        Assert.isTrue(page.isPinned); Assert.equals(before.independentPacks,GraphaxeTextRenderer.sharedGlyphTextureStats().independentPacks);
        Assert.equals(before.independentReuses+1,GraphaxeTextRenderer.sharedGlyphTextureStats().independentReuses);
        Assert.equals(0,GraphaxeTextRenderer.sharedGlyphTextureStats().idleBytes);
        FontAtlas.clearIdleSharedGlyphTextures(); Assert.isFalse(data.disposed);
        b.disposeOwnedResources(); page.dispose(); Assert.isTrue(data.disposed);
        Assert.equals(0,GraphaxeTextRenderer.sharedGlyphTextureStats().idleBytes);
        Assert.equals(32,bitmap.width); // Manually supplied page bitmaps are borrowed by default.
        bitmap.dispose();
    }

    public function testIdleEvictionAndRetirementRecycleUniqueLayers():Void {
        FontAtlas.maxIdleSharedGlyphBytes=256*256*4;
        var collection=new AtlasCollection(), glyph=new BitmapData(254,254,true,0xFFFFFFFF);
        var set=collection._getOrCreateBucket(1000,0,1,new TextShapingSettings())._getOrCreatePageSet(256);
        var p=set.reserveGlyphSlot(glyph).atlas, q=set.reserveGlyphSlot(glyph).atlas;
        var a=new GraphaxeTextRenderer(100,30), b=new GraphaxeTextRenderer(100,30);
        var first=a._getTextureForTile(p,0).data, second=b._getTextureForTile(q,0).data;
        a.disposeOwnedResources(); b.disposeOwnedResources();
        Assert.isTrue(first.disposed); Assert.isFalse(second.disposed); Assert.isFalse(p.isPinned);
        var oldBitmap=p.bitmapData;
        Assert.isTrue(set.evictAtlas(p)); Assert.equals(0,oldBitmap.width);
        var r=set.reserveGlyphSlot(glyph).atlas;
        Assert.equals(p.arrayLayer,r.arrayLayer); Assert.notEquals(q.arrayLayer,r.arrayLayer);
        Assert.equals(256*256*4,GraphaxeTextRenderer.sharedGlyphTextureStats().idleBytes);
        collection.dispose(); Assert.isTrue(second.disposed);
        Assert.equals(0,GraphaxeTextRenderer.sharedGlyphTextureStats().idleBytes);
        glyph.dispose();
    }

    public function testTreeRetirementPreservesLeaseUntilLastField():Void {
        var tree=new TextureTree(null,new TextureTreeOptions(512,512,2,1,null,CPU,ADVANCED));
        var collection=new AtlasCollection(), glyph=new BitmapData(12,12,true,0xFFFFFFFF);
        var set=collection._getOrCreateBucket(1000,0,1,new TextShapingSettings())._getOrCreatePageSet(256);
        var p=set.reserveGlyphSlot(glyph).atlas; p.textureTree=tree;
        var a=new GraphaxeTextRenderer(100,30), texture=a._getTextureForTile(p,0), data=texture.data;
        var id=tree.getEntryIds()[0];
        collection.dispose(); Assert.isFalse(data.disposed); Assert.equals(1,tree.getEntry(id).retainCount);
        Assert.raises(function() tree.clear(),StateError);
        a.disposeOwnedResources(); Assert.equals(0,tree.textureCount); Assert.equals(0,tree.pageCount);
        tree.dispose(); glyph.dispose();
    }

    public function testAllocatorRetirementAndDuplicateReleaseCannotAliasLayers():Void {
        var allocator=new TextureArrayLayerAllocator('retirement-test');
        var a=allocator.allocate(), b=allocator.allocate();
        allocator.release(a); allocator.release(a); allocator.release(1000);
        Assert.equals(1,allocator.activeLayerCount);
        var c=allocator.allocate(), d=allocator.allocate();
        Assert.equals(a,c); Assert.notEquals(b,d); Assert.notEquals(c,d);
        var family=allocator.family; allocator.retire(); allocator.retire();
        Assert.equals(family,allocator.family); Assert.equals(3,allocator.activeLayerCount);
        Assert.raises(function() allocator.allocate(),StateError);
        allocator.release(b); allocator.release(c); Assert.notNull(allocator.family);
        allocator.release(d); Assert.isNull(allocator.family); Assert.equals(0,allocator.activeLayerCount);
        allocator.release(d); allocator.dispose(); Assert.raises(function() allocator.allocate(),StateError);
    }

    public function testStorageOracleAndNoCacheMode():Void {
        var result=support.GlyphStorageOracle.run();
        Assert.isTrue(result.passed); Assert.isTrue(result.checks > 0);
        Assert.equals(200,result.noCache.payloadCreations); Assert.equals(1,result.cached.payloadCreations);
        Assert.equals(199,result.cached.reuses);
    }
}
