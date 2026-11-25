package gx.rendering._internal;

import lime.utils.Float32Array;

/**
 * An array of floats, for a loop that reads or writes many of them. On native targets Lime's array finds its bytes
 * again for every one, which takes longer than most loops do; this finds them once.
 *
 * Make it where the loop begins, from an array with something in it, and let it go when the loop ends: it doesn't
 * keep the array alive, or follow it if it is replaced. Nothing checks an index, but in a debug build, where this is
 * the array itself.
 */
@:dox(hide)
abstract FloatPointer(#if (cpp && !cppia && !debug) cpp.Pointer<cpp.Float32> #else Float32Array #end)
{
	public inline function new(array:Float32Array)
	{
		#if (cpp && !cppia && !debug)
		this = cpp.Pointer.ofArray(array.buffer.getData()).add(array.byteOffset).reinterpret();
		#else
		this = array;
		#end
	}

	@:arrayAccess
	extern public inline function get(index:Int):Float
	{
		return this[index];
	}

	@:arrayAccess
	extern public inline function set(index:Int, value:Float):Float
	{
		this[index] = value;
		return value;
	}
}
