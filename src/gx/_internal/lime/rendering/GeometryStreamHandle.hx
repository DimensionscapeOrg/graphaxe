package gx._internal.lime.rendering;
import gx.rendering.GeometryStream;
import lime.graphics.opengl.GLBuffer;
@:dox(hide)
class GeometryStreamHandle {
    public var stream = new GeometryStream();
    public var buffer:GLBuffer;
    public function new() {}
}
