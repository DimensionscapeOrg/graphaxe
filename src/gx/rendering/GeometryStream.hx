package gx.rendering;

import gx.errors.RangeError;
import lime.utils.Float32Array;
#if js
import js.lib.Int32Array;
#end

/**
 * Reusable CPU shadow for a persistent GPU stream. Works on final, baked floats,
 * independently of meshes, fonts, materials, transforms or a rendering backend.
 * A submission may reorder/replace its sources: equality is of bytes destined
 * for this slot, never inferred from source identity or a stale mesh revision.
 *
 * What changed is told as a few ranges, so that two sprites moving at either end
 * of a batch don't send out everything between them.
 */
class GeometryStream {
    /** So many equal floats between two changes go out with them: another upload costs more than 2 KB more in one. */
    static inline var JOIN = 512;
    /** Changes past this many ranges go out as one, from the first of them to the last. */
    static inline var MAX_RANGES = 16;
    #if (cpp && !cppia && !scriptable)
    /** How many words are compared by one call before the changed one is looked for. */
    static inline var BLOCK = 256;
    #end

    public var data(default, null):Float32Array;
    public var length(default, null):Int = 0;
    /** The first float that changed, and the one after the last. */
    public var dirtyStart(default, null):Int = 0;
    public var dirtyEnd(default, null):Int = 0;
    /** How many ranges changed: see `rangeStart` and `rangeEnd`. */
    public var ranges(default, null):Int = 0;
    public var storageChanged(default, null):Bool = false;
    var valid:Bool = false;
    var edges:Array<Int> = [];
    #if js
    // The same bytes as whole numbers, which compare faster and exactly
    var words:Int32Array;
    var sourceWords:Int32Array;
    #end

    public function new() {}

    public function invalidate():Void {
        valid = false;
        #if js sourceWords = null; #end
    }

    /** How many floats it has room for once `count` are in it. */
    public function capacityFor(count:Int):Int {
        var capacity = data != null ? data.length : 0;
        if (count > capacity) {
            if (capacity == 0) capacity = 32;
            while (capacity < count) capacity *= 2;
        }
        return capacity;
    }

    public inline function rangeStart(range:Int):Int return edges[range * 2];

    public inline function rangeEnd(range:Int):Int return edges[range * 2 + 1];

    /**
     * Returns the float count requiring upload, which is that of the ranges. Consume before the next update.
     * Floats are compared bit for bit: a shader may tell -0 from +0, or one NaN from another.
     */
    public function update(source:Float32Array, count:Int):Int {
        if (source == null || count < 0 || count > source.length) throw new RangeError('Invalid geometry stream range.');
        storageChanged = data == null || count > data.length;
        if (storageChanged) {
            data = new Float32Array(capacityFor(count));
            #if js words = wordsOf(data); #end
            valid = false;
        }
        #if js if (sourceWords == null || !sameBytes(sourceWords, source)) sourceWords = wordsOf(source); #end
        ranges = 0;
        // On shrink there is no new suffix to upload. Unused storage is not drawn.
        var common = valid ? (count < length ? count : length) : 0;
        if (common > 0) findRanges(source, common);
        if (count > common) addRange(common, count);
        var changed = 0;
        for (range in 0...ranges) {
            var first = rangeStart(range), end = rangeEnd(range);
            copy(source, first, end);
            changed += end - first;
        }
        dirtyStart = ranges > 0 ? rangeStart(0) : count;
        dirtyEnd = ranges > 0 ? rangeEnd(ranges - 1) : count;
        length = count; valid = true;
        return changed;
    }

    /** Adds a range, or joins it to the last one if there is little between them or there are as many as may be. */
    inline function addRange(first:Int, end:Int):Void {
        if (ranges > 0 && (ranges == MAX_RANGES || first - rangeEnd(ranges - 1) < JOIN)) edges[ranges * 2 - 1] = end;
        else {
            edges[ranges * 2] = first;
            edges[ranges * 2 + 1] = end;
            ranges++;
        }
    }

    inline function findRanges(source:Float32Array, common:Int):Void {
        #if js
        var a = words, b = sourceWords;
        #elseif (cpp && !cppia && !scriptable)
        var a = wordsOf(data), b = wordsOf(source);
        #else
        var a = data, b = source;
        #end
        var at = 0;
        while ((at = firstDifference(a, b, at, common)) < common) {
            var end = at + 1;
            if (ranges == MAX_RANGES - 1) end = lastDifference(a, b, end, common);
            else {
                // Looked for from the far end of what would join it, so that where everything changes little is compared
                while (end < common) {
                    var next = lastDifference(a, b, end, end + JOIN < common ? end + JOIN : common);
                    if (next == end) break;
                    end = next;
                }
            }
            addRange(at, end);
            at = end;
        }
    }

    #if js
    static inline function wordsOf(floats:Float32Array):Int32Array {
        var view:js.lib.Float32Array = cast floats;
        return new Int32Array(view.buffer, view.byteOffset, view.length);
    }

    static inline function sameBytes(words:Int32Array, floats:Float32Array):Bool {
        var view:js.lib.Float32Array = cast floats;
        return words.buffer == view.buffer && words.byteOffset == view.byteOffset && words.length == view.length;
    }

    static function firstDifference(a:Int32Array, b:Int32Array, from:Int, to:Int):Int {
        var i = from;
        while (i < to && a[i] == b[i]) i++;
        return i;
    }

    /** One past the last that differs, or `from`. */
    static function lastDifference(a:Int32Array, b:Int32Array, from:Int, to:Int):Int {
        var i = to;
        while (i > from && a[i - 1] == b[i - 1]) i--;
        return i;
    }

    inline function copy(source:Float32Array, first:Int, end:Int):Void {
        // A view of its own is worth making for many
        if (end - first < 256) for (i in first...end) words[i] = sourceWords[i];
        else data.set(source.subarray(first, end), first);
    }
    #elseif (cpp && !cppia && !scriptable)
    static inline function wordsOf(floats:Float32Array):cpp.RawPointer<cpp.Int32>
        return cast cpp.Pointer.ofArray(floats.buffer.getData()).add(floats.byteOffset).raw;

    static function firstDifference(a:cpp.RawPointer<cpp.Int32>, b:cpp.RawPointer<cpp.Int32>, from:Int, to:Int):Int {
        var i = from;
        while (i + BLOCK <= to && untyped __cpp__('memcmp({0} + {2}, {1} + {2}, {3} * 4) == 0', a, b, i, BLOCK)) i += BLOCK;
        while (i < to && a[i] == b[i]) i++;
        return i;
    }

    /** One past the last that differs, or `from`. */
    static function lastDifference(a:cpp.RawPointer<cpp.Int32>, b:cpp.RawPointer<cpp.Int32>, from:Int, to:Int):Int {
        var i = to;
        while (i - BLOCK >= from && untyped __cpp__('memcmp({0} + {2}, {1} + {2}, {3} * 4) == 0', a, b, i - BLOCK, BLOCK)) i -= BLOCK;
        while (i > from && a[i - 1] == b[i - 1]) i--;
        return i;
    }

    function copy(source:Float32Array, first:Int, end:Int):Void {
        var to = wordsOf(data), from = wordsOf(source), count = end - first;
        untyped __cpp__('memcpy({0} + {2}, {1} + {2}, {3} * 4)', to, from, first, count);
    }
    #else
    static inline function same(a:Float32Array, b:Float32Array, i:Int):Bool
        return a.buffer.getInt32(a.byteOffset + i * 4) == b.buffer.getInt32(b.byteOffset + i * 4);

    static function firstDifference(a:Float32Array, b:Float32Array, from:Int, to:Int):Int {
        var i = from;
        while (i < to && same(a, b, i)) i++;
        return i;
    }

    /** One past the last that differs, or `from`. */
    static function lastDifference(a:Float32Array, b:Float32Array, from:Int, to:Int):Int {
        var i = to;
        while (i > from && same(a, b, i - 1)) i--;
        return i;
    }

    inline function copy(source:Float32Array, first:Int, end:Int):Void
        data.buffer.blit(data.byteOffset + first * 4, source.buffer, source.byteOffset + first * 4, (end - first) * 4);
    #end
}
