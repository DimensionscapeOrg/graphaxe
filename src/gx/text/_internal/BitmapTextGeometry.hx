package gx.text._internal;

import gx.text.BitmapCharLocation;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;

/** Per-field retained geometry; arrangement remains authoritative for wrapping/alignment. */
class BitmapTextGeometry {
    var textures:Array<Texture> = [];
    var positions:Array<Float> = [];
    var textureShape:Array<Float> = [];
    var color:Int;
    var smoothing:TextureSmoothing;
    var scratch:GraphaxeTextMeshRenderer;
    public var retainedQuads(default, null):Int = 0;

    public function new() {}
    public function dispose():Void {
        textures.resize(0); positions.resize(0); textureShape.resize(0);
        if (scratch != null) scratch.dispose(); scratch = null;
    }
    public function invalidate():Void { textures.resize(0); positions.resize(0); textureShape.resize(0); retainedQuads=0; }
    function matches(locations:Array<BitmapCharLocation>, a:Int, b:Int):Bool {
        var location = locations[a];
        var texture=location.char.texture, offset=b*9;
        return texture == textures[b] && location.x == positions[b*3]
            && location.y == positions[b*3+1] && location.scale == positions[b*3+2]
            && texture.u1 == textureShape[offset] && texture.v1 == textureShape[offset+1]
            && texture.u2 == textureShape[offset+2] && texture.v2 == textureShape[offset+3]
            && texture.frameX == textureShape[offset+4] && texture.frameY == textureShape[offset+5]
            && texture.trimmedWidth == textureShape[offset+6] && texture.trimmedHeight == textureShape[offset+7]
            && (texture.rotated ? 1 : 0) == textureShape[offset+8];
    }
    public function compose(renderer:GraphaxeTextMeshRenderer, locations:Array<BitmapCharLocation>, color:Int, smoothing:TextureSmoothing):Void {
        var prefix = 0, suffix = 0, common = Std.int(Math.min(locations.length, textures.length));
        if (this.color == color && this.smoothing == smoothing && renderer.contentQuadCount == textures.length) {
            while (prefix < common && matches(locations,prefix,prefix)) prefix++;
            while (suffix < common-prefix && matches(locations,locations.length-1-suffix,textures.length-1-suffix)) suffix++;
        }
        if (suffix > 0) {
            if (scratch == null) scratch = new GraphaxeTextMeshRenderer();
            scratch.clear(); scratch.contentMaterial = renderer.contentMaterial;
            if (!renderer.copyContentTailTo(scratch,textures.length-suffix)) suffix = 0;
        }
        renderer.retainContentQuads(prefix);
        for (i in prefix...locations.length-suffix) {
            var location = locations[i];
            renderer.addGlyph(location.char.texture,location.x,location.y,location.scale,location.scale,color,1,smoothing);
        }
        if (suffix > 0 && !scratch.copyContentTailTo(renderer,0)) {
            // Material incompatibility never drops text.
            for (i in locations.length-suffix...locations.length) {
                var location = locations[i];
                renderer.addGlyph(location.char.texture,location.x,location.y,location.scale,location.scale,color,1,smoothing);
            }
            suffix = 0;
        }
        if (scratch != null) scratch.clear();
        retainedQuads = prefix+suffix;
        textures.resize(locations.length); positions.resize(locations.length*3); textureShape.resize(locations.length*9);
        for (i in 0...locations.length) {
            var location = locations[i]; textures[i] = location.char.texture;
            positions[i*3] = location.x; positions[i*3+1] = location.y; positions[i*3+2] = location.scale;
            var texture=location.char.texture, offset=i*9;
            textureShape[offset]=texture.u1; textureShape[offset+1]=texture.v1;
            textureShape[offset+2]=texture.u2; textureShape[offset+3]=texture.v2;
            textureShape[offset+4]=texture.frameX; textureShape[offset+5]=texture.frameY;
            textureShape[offset+6]=texture.trimmedWidth; textureShape[offset+7]=texture.trimmedHeight;
            textureShape[offset+8]=texture.rotated ? 1 : 0;
        }
        this.color = color; this.smoothing = smoothing;
    }
}
