package support;

import gx.display.BitmapData;
import gx.display.Quad;
import gx.display.Sprite;
import gx.math.Rectangle;
import gx.text.FontAtlas.AtlasCollection;
import gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer;
import gx.text.engine.TextShapingSettings;

/** Native GPU regression specimen: retire pages without changing the already-built mesh. */
@:access(gx.text.AtlasCollection)
@:access(gx.text.AtlasRasterBucket)
@:access(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
class GlyphBackingReview extends Sprite {
    var collection:AtlasCollection;
    var renderer:GraphaxeTextRenderer;
    var data:Array<gx.textures.TextureData>=[];
    var family:gx.textures.TextureArrayFamily;
    var retired:Bool=false;
    public function new() {
        super(); interactive=false;
        addChild(new Quad(752,110,0x07141D));
        collection=new AtlasCollection(); renderer=new GraphaxeTextRenderer(752,110);
        var set=collection._getOrCreateBucket(1000,0,1,new TextShapingSettings())._getOrCreatePageSet(256);
        var source=new BitmapData(254,254,true,0xFFFFFFFF);
        for (i in 0...2) {
            var page=set.reserveGlyphSlot(source).atlas;
            family=page.arrayFamily;
            for (y in 0...32) for (x in 0...32)
                page.bitmapData.setPixel32(x,y,((x >> 2)+(y >> 2))%2 == 0 ? (i == 0 ? 0xFF65E5B0 : 0xFFFFE199) : 0xFF163647);
            page.markGlyphPixelsChanged(new Rectangle(0,0,32,32));
            page.addRect(new Rectangle(0,0,32,32));
            var texture=renderer._getTextureForTile(page,1); data.push(texture.data);
            renderer._textMeshLayer.addGlyph(texture,16+i*112,16,2,2);
        }
        source.dispose(); addChild(renderer.view);
    }
    public function retire():Void { collection.dispose(); retired=true; }
    public function snapshot():Dynamic return {retired:retired,layers:family.layerCount,
        preserved:[for (payload in data) !payload.disposed && payload.arrayFamily == family]};
    override public function dispose():Void {
        collection.dispose(); renderer.disposeOwnedResources(); super.dispose();
    }
}
