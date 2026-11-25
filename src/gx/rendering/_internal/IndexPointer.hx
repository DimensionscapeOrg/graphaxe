package gx.rendering._internal;

import lime.utils.UInt16Array;

/**
 * An array of vertex indices, for a loop that reads or writes many of them: see {@link FloatPointer}.
 */
@:dox(hide)
abstract IndexPointer(#if (cpp && !cppia && !debug) cpp.Pointer<cpp.UInt16> #else UInt16Array #end)
{
	public inline function new(array:UInt16Array)
	{
		#if (cpp && !cppia && !debug)
		this = cpp.Pointer.ofArray(array.buffer.getData()).add(array.byteOffset).reinterpret();
		#else
		this = array;
		#end
	}

	@:arrayAccess
	extern public inline function get(index:Int):Int
	{
		return this[index];
	}

	@:arrayAccess
	extern public inline function set(index:Int, value:Int):Int
	{
		this[index] = value;
		return value;
	}
}
