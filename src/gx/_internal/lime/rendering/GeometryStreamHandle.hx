package gx._internal.lime.rendering;
import gx.rendering.GeometryStream;
import lime.graphics.opengl.GLBuffer;
@:dox(hide)
class GeometryStreamHandle {
    public var stream = new GeometryStream();
    public var buffer:GLBuffer;
    /** What goes with the vertices of a batch with several textures, once it had any. */
    public var selectors:GeometryStreamHandle;
    public var secondarySelectors:GeometryStreamHandle;
    public function new() {}

    /** Calls `with` for each buffer it holds. */
    public function eachBuffer(with:GLBuffer->Void):Void {
        if (buffer != null) with(buffer);
        if (selectors != null) selectors.eachBuffer(with);
        if (secondarySelectors != null) secondarySelectors.eachBuffer(with);
    }
}
