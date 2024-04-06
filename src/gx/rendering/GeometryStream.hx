package gx.rendering;

import gx.errors.RangeError;
import lime.utils.Float32Array;

/**
 * Reusable CPU shadow for a persistent GPU stream. Works on final, baked floats,
 * independently of meshes, fonts, materials, transforms or a rendering backend.
 * A submission may reorder/replace its sources: equality is of bytes destined
 * for this slot, never inferred from source identity or a stale mesh revision.
 */
class GeometryStream {
    public var data(default, null):Float32Array;
    public var length(default, null):Int = 0;
    public var dirtyStart(default, null):Int = 0;
    public var dirtyEnd(default, null):Int = 0;
    public var storageChanged(default, null):Bool = false;
    var valid:Bool = false;

    public function new() {}
    public function invalidate():Void { valid = false; }
    static inline function same(a:Float,b:Float):Bool {
        // Custom shaders may distinguish -0 from +0. NaNs deliberately force
        // an upload; do not guess that their payloads are interchangeable.
        return a == b && (a != 0 || haxe.io.FPHelper.floatToI32(a) == haxe.io.FPHelper.floatToI32(b));
    }

    /** Returns the float count requiring upload. Consume before the next update. */
    public function update(source:Float32Array, count:Int):Int {
        if (source == null || count < 0 || count > source.length) throw new RangeError('Invalid geometry stream range.');
        storageChanged = data == null || count > data.length;
        if (storageChanged) {
            var capacity = data != null ? data.length : 32;
            while (capacity < count) capacity *= 2;
            data = new Float32Array(capacity);
            valid = false;
        }
        var first = 0;
        var end = count;
        if (valid) {
            var common = count < length ? count : length;
            while (first < common && same(data[first],source[first])) first++;
            if (count == length) while (end > first && same(data[end - 1],source[end - 1])) end--;
            // On shrink there is no new suffix to upload. Unused storage is not drawn.
            if (first == count) end = count;
        }
        for (i in first...end) data[i] = source[i];
        dirtyStart = first; dirtyEnd = end;
        length = count; valid = true;
        return end - first;
    }
}
