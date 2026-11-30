package cases.text;

import gx.display.BitmapData;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.math.Rectangle;
import gx.text.Font;
import gx.text.FontAtlas;
import gx.text.FontAtlas.AtlasCollection;
import gx.text.FontAtlas.AtlasObject;
import gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer;
import gx.textures.Texture;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import gx.textures.TextureSmoothing;
import utest.Assert;
import utest.Test;

@:access(gx.text.AtlasObject)
@:access(gx.text.AtlasCollection)
@:access(gx.text.Font)
@:access(gx.text.FontAtlas)
@:access(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
@:access(gx.display.MeshBatch)
class GlyphTextureTreeTest extends Test {
	var tree:TextureTree;
	var pages:Array<AtlasObject>;
	var fields:Array<GraphaxeTextRenderer>;
	var sources:Array<BitmapData>;
	// html5 BitmapData lives in a premultiplied canvas: a half-transparent pixel can come back one step off per
	// channel after a copy. A stale or blended pixel would be far off.
	static inline final CHANNEL_TOLERANCE:Int = #if html5 1 #else 0 #end;
	static function assertSamePixel(expected:Int, actual:Int, ?pos:haxe.PosInfos):Void {
		var same = true;
		for (shift in [0, 8, 16, 24]) if (Std.int(Math.abs(((expected >>> shift) & 0xFF) - ((actual >>> shift) & 0xFF))) > CHANNEL_TOLERANCE) same = false;
		if (same) Assert.pass(null, pos) else Assert.equals(expected, actual, pos);
	}
	function setup():Void {
		FontAtlas.clearIdleSharedGlyphTextures(); FontAtlas.maxIdleSharedGlyphBytes = 0;
		tree = new TextureTree(null, new TextureTreeOptions(256,256,2,1,null,CPU,ADVANCED));
		pages=[]; fields=[]; sources=[];
		var sprite = bitmap(8,8,0xFF224466);
		tree.addBitmapData('sprite',sprite);
	}
	function teardown():Void {
		for (field in fields) field.disposeOwnedResources();
		for (page in pages) page.dispose();
		tree.dispose();
		for (source in sources) source.dispose();
		FontAtlas.maxIdleSharedGlyphBytes = 8 * 1024 * 1024;
	}
	function bitmap(w:Int,h:Int,color:Int):BitmapData {
		var b=new BitmapData(w,h,true,color); sources.push(b); return b;
	}
	function page(?destination:TextureTree):AtlasObject {
		var p=new AtlasObject(bitmap(32,32,0xFFFFFFFF),null,null,-1);
		p.addRect(new Rectangle(3,4,6,7)); p.addRect(new Rectangle(12,4,6,7));
		p.textureTree=destination!=null ? destination : tree; pages.push(p); return p;
	}
	function field():GraphaxeTextRenderer {
		var f=new GraphaxeTextRenderer(100,30); fields.push(f); return f;
	}
	function generatedId():String {
		for (id in tree.getEntryIds()) if (StringTools.startsWith(id,'__gx/glyph-page/')) return id;
		throw 'Missing glyph entry';
	}

	public function testGlyphsAndSpritesSharePayloadAndCompatibleBatch():Void {
		var p=page(), a=field(), b=field();
		var glyph=a._getTextureForTile(p,0), peer=b._getTextureForTile(p,0), sprite=tree.getTexture('sprite');
		Assert.equals(glyph,peer); Assert.equals(sprite.data,glyph.data);
		Assert.isFalse(glyph.data.allowFamilyPlacement); // Explicit user tree is not a producer-owned optimization source.
		Assert.equals(1,tree.pageCount); Assert.equals(2,tree.textureCount);
		Assert.equals(sprite.data.arrayFamily,glyph.data.arrayFamily);
		var base=tree.getTexture(generatedId());
		Assert.equals(base.region.x+3,glyph.region.x); Assert.equals(base.region.y+4,glyph.region.y);
		Assert.equals(6.0,glyph.width); Assert.equals(7.0,glyph.height);
		var art=new Image(sprite), text=new Image(glyph), batch=new MeshBatch();
		art.textureSmoothing=TextureSmoothing.NONE; text.textureSmoothing=TextureSmoothing.NONE;
		batch.addMeshAt(art); Assert.isTrue(batch.canAddMesh(text)); batch.addMeshAt(text);
		Assert.equals(0,batch.activePacketCount); Assert.equals(8,batch.numVertices);
		Assert.equals(TextureSmoothing.NONE,a._textMeshLayer.contentSmoothing);
		batch.dispose(); art.dispose(); text.dispose();
		var id=generatedId(); a.disposeOwnedResources(); Assert.isTrue(tree.hasTexture(id));
		b.disposeOwnedResources(); Assert.isFalse(tree.hasTexture(id));
		Assert.isFalse(sprite.data.disposed); Assert.isFalse(p.isPinned);
	}

	public function testRevisionUpdatesOnlyGlyphBlockWithoutMovingHandles():Void {
		var p=page(), a=field(), b=field();
		var glyph=a._getTextureForTile(p,0), peer=b._getTextureForTile(p,0);
		var data=glyph.data, region=glyph.region.clone(), revision=tree.contentRevision;
		p.bitmapData.fillRect(p.bitmapData.rect,0x00000000);
		p.bitmapData.setPixel32(3,4,0xFF123456); p.revision++;
		Assert.equals(glyph,b._getTextureForTile(p,0)); Assert.equals(revision+1,tree.contentRevision);
		Assert.equals(peer,a._getTextureForTile(p,0)); Assert.equals(revision+1,tree.contentRevision);
		Assert.equals(data,glyph.data); Assert.equals(region.x,glyph.region.x); Assert.equals(region.y,glyph.region.y);
		var pixels=glyph.toBitmapData(); Assert.equals(0xFF123456,pixels.getPixel32(0,0));
		Assert.equals(0,pixels.getPixel32(1,1)); pixels.dispose();
		var sprite=tree.getTexture('sprite').toBitmapData(); Assert.equals(0xFF224466,sprite.getPixel32(0,0)); sprite.dispose();
	}

	public function testRecycledGlyphBlocksReplaceTransparentPixelsAndPadding():Void {
		// Menu pages release their last field, then reuse the freed block for a different size/font.
		// Keep a neighbor alive so eviction cannot hide stale pixels by destroying the entire page.
		var sprite = tree.retain('sprite');
		for (cycle in 0...8) {
			var p = page(), a = field();
			p.bitmapData.fillRect(p.bitmapData.rect, cycle % 2 == 0 ? 0xFFAA3311 : 0x00000000);
			p.bitmapData.setPixel32(3,4,0x804488CC);
			var glyph = a._getTextureForTile(p,0);
			var pixels = glyph.toBitmapData();
			assertSamePixel(p.bitmapData.getPixel32(3,4), pixels.getPixel32(0,0));
			Assert.equals(p.bitmapData.getPixel32(4,5), pixels.getPixel32(1,1));
			pixels.dispose();
			var base = tree.getTexture(generatedId()), surface = base.data;
			var paddingTexture = Texture.fromTexture(base, new Rectangle(-1,-1,1,1));
			var padding = paddingTexture.toBitmapData();
			Assert.equals(p.bitmapData.getPixel32(0,0),padding.getPixel32(0,0)); padding.dispose(); paddingTexture.dispose();
			a.disposeOwnedResources(); Assert.isFalse(surface.disposed);
			Assert.equals(1,tree.textureCount);
		}
		var neighbor = sprite.texture.toBitmapData();
		Assert.equals(0xFF224466,neighbor.getPixel32(0,0)); neighbor.dispose(); sprite.release();
	}

	public function testIdlePagesReuseWithoutPinsAndRespectLiveLeases():Void {
		FontAtlas.maxIdleSharedGlyphBytes = 4096;
		var p=page(), a=field(), glyph=a._getTextureForTile(p,0), id=generatedId();
		var before=GraphaxeTextRenderer.sharedGlyphTextureStats();
		a.disposeOwnedResources();
		Assert.equals(0,tree.getEntry(id).retainCount); Assert.isFalse(p.isPinned);
		var b=field(), next=b._getTextureForTile(p,0);
		Assert.equals(glyph,next); Assert.isTrue(p.isPinned); Assert.equals(1,tree.getEntry(id).retainCount);
		var after=GraphaxeTextRenderer.sharedGlyphTextureStats();
		Assert.equals(before.packs,after.packs); Assert.equals(before.reuses+1,after.reuses);
		FontAtlas.clearIdleSharedGlyphTextures(); Assert.isTrue(tree.hasTexture(id));
		Assert.raises(function() tree.clear(),StateError);
		b.disposeOwnedResources(); Assert.isTrue(tree.hasTexture(id));
		FontAtlas.clearIdleSharedGlyphTextures(); Assert.isFalse(tree.hasTexture(id));
	}

	public function testIdleBudgetEvictsOldestNotLivePage():Void {
		FontAtlas.maxIdleSharedGlyphBytes=4096;
		var p=page(), q=page(), live=page(), a=field(), b=field(), c=field();
		a._getTextureForTile(p,0); b._getTextureForTile(q,0); var active=c._getTextureForTile(live,0);
		a.disposeOwnedResources(); b.disposeOwnedResources();
		Assert.isFalse(GraphaxeTextRenderer._sharedTilesetTextures.exists(p));
		Assert.isTrue(GraphaxeTextRenderer._sharedTilesetTextures.exists(q));
		Assert.isTrue(GraphaxeTextRenderer._sharedTilesetTextures.exists(live));
		Assert.equals(4096,GraphaxeTextRenderer.sharedGlyphTextureStats().idleBytes);
		FontAtlas.maxIdleSharedGlyphBytes=0;
		Assert.isFalse(GraphaxeTextRenderer._sharedTilesetTextures.exists(q)); Assert.isFalse(active.data.disposed);
		Assert.isTrue(live.isPinned);
	}

	public function testIdleTreeRemovalAndFontRetirementReleaseCache():Void {
		FontAtlas.maxIdleSharedGlyphBytes=4096;
		var p=page(), a=field(); a._getTextureForTile(p,0); a.disposeOwnedResources();
		Assert.isTrue(tree.evict(generatedId())); Assert.isFalse(GraphaxeTextRenderer._sharedTilesetTextures.exists(p));
		Assert.isFalse(tree.hasEventListener(gx.events.TextureTreeEvent.CHANGE));
		var b=field(); b._getTextureForTile(p,0); b.disposeOwnedResources();
		p.dispose(); Assert.equals(1,tree.textureCount); Assert.equals(0,GraphaxeTextRenderer.sharedGlyphTextureStats().idleBytes);
		var q=page(), c=field(); c._getTextureForTile(q,0); c.disposeOwnedResources();
		tree.clear(); Assert.isFalse(GraphaxeTextRenderer._sharedTilesetTextures.exists(q));
		Assert.equals(0,GraphaxeTextRenderer.sharedGlyphTextureStats().idlePages);
		Assert.isFalse(tree.hasEventListener(gx.events.TextureTreeEvent.CHANGE));
	}

	public function testDirtyBorderUpdatesReplaceExtrusionAndPreserveNeighbor():Void {
		var p=page(), a=field(); a._getTextureForTile(p,0);
		var id=generatedId(), base=tree.getTexture(id), source=bitmap(32,32,0xFFFFFFFF);
		source.setPixel32(0,0,0x804488CC);
		tree.updateBitmapDataRegion(id,source,new Rectangle(0,0,1,1));
		var edge=Texture.fromTexture(base,new Rectangle(-1,-1,2,2)), pixels=edge.toBitmapData();
		var expected=source.getPixel32(0,0);
		for (y in 0...2) for (x in 0...2) assertSamePixel(expected,pixels.getPixel32(x,y));
		pixels.dispose(); edge.dispose();
		source.setPixel32(0,0,0); tree.updateBitmapDataRegion(id,source,new Rectangle(0,0,1,1));
		edge=Texture.fromTexture(base,new Rectangle(-1,-1,2,2)); pixels=edge.toBitmapData();
		for (y in 0...2) for (x in 0...2) Assert.equals(0,pixels.getPixel32(x,y));
		pixels.dispose(); edge.dispose();
		pixels=tree.getTexture('sprite').toBitmapData(); Assert.equals(0xFF224466,pixels.getPixel32(0,0)); pixels.dispose();
	}

	public function testIdleHandlesRebaseAfterCompaction():Void {
		FontAtlas.maxIdleSharedGlyphBytes=8192;
		var filler=bitmap(48,48,0xFF778899); tree.addBitmapData('filler',filler);
		var p=page(), a=field(), original=a._getTextureForTile(p,0), id=generatedId();
		a.disposeOwnedResources(); Assert.isTrue(tree.evict('filler')); tree.compact();
		var base=tree.getTexture(id), b=field(), next=b._getTextureForTile(p,0);
		Assert.equals(base.region.x+3,next.region.x); Assert.equals(base.region.y+4,next.region.y);
		var pixels=next.toBitmapData(); Assert.equals(0xFFFFFFFF,pixels.getPixel32(0,0)); pixels.dispose();
		Assert.equals(1,tree.getEntry(id).retainCount);
	}

	public function testGlyphChangesCopyOnlyCoalescedDirtyRegion():Void {
		var p=page(), a=field(), glyph=a._getTextureForTile(p,0), before=GraphaxeTextRenderer.sharedGlyphTextureStats();
		p.bitmapData.setPixel32(3,4,0x00000000); p.markGlyphPixelsChanged(new Rectangle(3,4,1,1));
		p.bitmapData.setPixel32(4,5,0x80123456); p.markGlyphPixelsChanged(new Rectangle(4,5,1,1));
		Assert.equals(glyph,a._getTextureForTile(p,0));
		var after=GraphaxeTextRenderer.sharedGlyphTextureStats();
		Assert.equals(before.updatedPixels+4,after.updatedPixels); Assert.equals(before.updates+1,after.updates);
		var pixels=glyph.toBitmapData(); Assert.equals(0,pixels.getPixel32(0,0));
		Assert.equals(0x80123456,pixels.getPixel32(1,1)); Assert.equals(0xFFFFFFFF,pixels.getPixel32(2,2)); pixels.dispose();
		var data=glyph.data; @:privateAccess var revision=data.__revision;
		p.bitmapData.setPixel32(5,6,0xFF123456); p.markGlyphPixelsChanged(new Rectangle(5,6,1,1));
		a._getTextureForTile(p,0);
		@:privateAccess var dirty=data.__dirtyPixelsSince(revision);
		Assert.equals(1.0,dirty.width); Assert.equals(1.0,dirty.height);
	}

	public function testDirtyUpdatesValidateBeforeMutationAndKeepIndependentHistory():Void {
		var p=page(), a=field(), glyph=a._getTextureForTile(p,0), id=generatedId(), data=glyph.data;
		var source=bitmap(32,32,0x00000000);
		@:privateAccess var first=data.__revision;
		Assert.raises(function() tree.updateBitmapDataRegion(id,source,new Rectangle(-1,0,1,1)),ArgumentError);
		@:privateAccess Assert.equals(first,data.__revision);
		tree.updateBitmapDataRegion(id,source,new Rectangle(2,2,1,1));
		@:privateAccess var second=data.__revision;
		tree.updateBitmapDataRegion(id,source,new Rectangle(5,5,1,1));
		@:privateAccess var earlier=data.__dirtyPixelsSince(first);
		@:privateAccess var later=data.__dirtyPixelsSince(second);
		Assert.equals(4.0,earlier.width); Assert.equals(1.0,later.width);
		@:privateAccess Assert.equals(4.0,data.__dirtyPixelsSince(first).width);
		for (i in 0...600) tree.updateBitmapDataRegion(id,source,new Rectangle(2,2,1,1));
		@:privateAccess Assert.isTrue(data.__dirtyPixelsSince(first).width >= 4.0);
		@:privateAccess var latest=data.__revision;
		@:privateAccess data.__replacePixels(data.width,data.height,data.pixels,data.premultipliedAlpha);
		@:privateAccess Assert.isNull(data.__dirtyPixelsSince(latest));
	}

	public function testCoResidentPagesReleaseIndependentlyIncludingNonLeadingGlyphs():Void {
		var first=page(), second=page(), a=field();
		var one=a._getTextureForTile(first,0), two=a._getTextureForTile(second,1);
		Assert.equals(one.data,two.data);
		a._textMeshLayer.addGlyph(one,0,0); a._textMeshLayer.addGlyph(two,10,0);
		a._purgeUnusedTilesetTextureEntries(); Assert.equals(3,tree.textureCount);
		Assert.isTrue(first.isPinned); Assert.isTrue(second.isPinned);
		a._textMeshLayer.clear(); a._textMeshLayer.addGlyph(two,0,0); a._purgeUnusedTilesetTextureEntries();
		Assert.equals(2,tree.textureCount); Assert.isFalse(first.isPinned); Assert.isTrue(second.isPinned);
		Assert.isFalse(a._tilesetTextures.exists(first)); Assert.isTrue(a._tilesetTextures.exists(second));
		a.clearTextTiles(); a._purgeUnusedTilesetTextureEntries(); Assert.equals(1,tree.textureCount);
	}

	public function testLeaseGuardsDestructiveOperationsAtomically():Void {
		var p=page(), a=field(), glyph=a._getTextureForTile(p,0), id=generatedId();
		var revision=tree.layoutRevision, data=glyph.data;
		Assert.isFalse(tree.evict(id)); Assert.isFalse(tree.compact());
		Assert.raises(function() tree.clear(),StateError);
		Assert.raises(function() tree.clearManaged(),StateError);
		Assert.raises(function() tree.dispose(),StateError);
		Assert.equals(revision,tree.layoutRevision); Assert.isFalse(data.disposed);
		Assert.equals(2,tree.textureCount);
		Assert.isTrue(tree.evict('sprite',true)); Assert.equals(data,glyph.data);
		a.disposeOwnedResources(); Assert.equals(0,tree.textureCount); Assert.equals(0,tree.pageCount);
	}

	public function testGenericRetainReleaseAndUpdateValidation():Void {
		var first=tree.retain('sprite'), second=tree.retain('sprite');
		Assert.equals(2,first.entry.retainCount); first.release(); first.release();
		Assert.equals(1,second.entry.retainCount); Assert.isFalse(tree.evict('sprite'));
		Assert.raises(function() tree.updateBitmapData('sprite',bitmap(9,8,0xFFFFFFFF)),ArgumentError);
		var before=second.texture; tree.updateBitmapData('sprite',bitmap(8,8,0x00000000));
		Assert.equals(before,second.texture);
		var cleared=before.toBitmapData(); Assert.equals(0,cleared.getPixel32(0,0)); cleared.dispose();
		second.release(); Assert.isTrue(tree.evict('sprite')); Assert.isNull(first.texture);
	}

	public function testConfigurationIsExplicitAndNoOversizeFallbackLeaks():Void {
		var atlas=new FontAtlas(new Font()); atlas.setTextureTree(tree); Assert.equals(tree,atlas.textureTree);
		atlas._atlasMap.set(12,new AtlasCollection());
		Assert.raises(function() atlas.setTextureTree(null),StateError); atlas.dispose();
		var scaled=new TextureTree(null,new TextureTreeOptions(256,256,2,2));
		var fresh=new FontAtlas(new Font()); Assert.raises(function() fresh.setTextureTree(scaled),ArgumentError);
		fresh.dispose(); scaled.dispose();
		var fixed=new TextureTree(null,new TextureTreeOptions(256,256,2,1,null,CPU,STANDARD,FIXED));
		Assert.raises(function() fixed.validateBitmapUpdates(),StateError); fixed.dispose();
		var big=new AtlasObject(bitmap(256,256,0xFFFFFFFF),null,null,-1); big.textureTree=tree; pages.push(big);
		Assert.raises(function() field()._getTextureForTile(big,0),ArgumentError);
		Assert.equals(1,tree.textureCount); Assert.isFalse(big.isPinned);
	}

	public function testStandardModeAndPublicFontOptIn():Void {
		var standard=new TextureTree(null,new TextureTreeOptions(128,128,1,1,null,CPU,STANDARD));
		var font=new Font(); font._fontAtlas=new FontAtlas(font);
		font.glyphTextureTree=standard; Assert.equals(standard,font.glyphTextureTree);
		var p=page(standard), a=field(), glyph=a._getTextureForTile(p,0);
		Assert.isNull(glyph.data.arrayFamily); Assert.equals(1,standard.pageCount);
		Assert.equals(1,standard.textureCount); a.disposeOwnedResources();
		Assert.equals(0,standard.textureCount); Assert.equals(0,standard.pageCount);
		font._fontAtlas.dispose(); standard.dispose();
	}

	public function testFixedPageLeaseBlocksRemovalButNotUnrelatedManagedClear():Void {
		var hybrid=new TextureTree(null,new TextureTreeOptions(64,64,1,1,null,CPU,STANDARD,HYBRID));
		var root=Texture.fromBitmapData(bitmap(64,64,0xFFFFFFFF));
		hybrid.addTexturePage('fixed',root,null,false);
		hybrid.addBitmapData('managed',bitmap(8,8,0xFFFFFFFF));
		var lease=hybrid.retain('fixed');
		Assert.raises(function() hybrid.removePage('fixed'),StateError);
		Assert.raises(function() hybrid.clear(),StateError);
		hybrid.clearManaged(); Assert.equals(1,hybrid.pageCount); Assert.isFalse(root.data.disposed);
		lease.release(); hybrid.removePage('fixed'); Assert.isFalse(root.data.disposed);
		hybrid.dispose(); root.dispose();
	}
}
