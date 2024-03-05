/*
 * Copyright (C)2005-2019 Haxe Foundation
 *
 * Permission is hereby granted, free of charge, to any person obtaining a
 * copy of this software and associated documentation files (the "Software"),
 * to deal in the Software without restriction, including without limitation
 * the rights to use, copy, modify, merge, publish, distribute, sublicense,
 * and/or sell copies of the Software, and to permit persons to whom the
 * Software is furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in
 * all copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
 * FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
 * DEALINGS IN THE SOFTWARE.
 */

package haxe.atomic;

// Graphaxe compatibility shadow; see docs/compatibility/atomic-shadow.md.

#if !(target.atomics || core_api)
#error "Atomic operations are not supported on this target!"
#end

/**
	Atomic boolean.
	(js) The Atomics and SharedArrayBuffer objects need to be available. Errors will be thrown if this is not the case.
**/
abstract AtomicBool(AtomicInt)
{
	private inline function toInt(v:Bool):Int
	{
		return v ? 1 : 0;
	}

	private inline function toBool(v:Int):Bool
	{
		return v == 1;
	}

	public inline function new(value:Bool):Void
	{
		this = new AtomicInt(toInt(value));
	}

	public inline function compareExchange(expected:Bool, replacement:Bool):Bool
	{
		return toBool(this.compareExchange(toInt(expected), toInt(replacement)));
	}

	public inline function exchange(value:Bool):Bool
	{
		return toBool(this.exchange(toInt(value)));
	}

	public inline function load():Bool
	{
		return toBool(this.load());
	}

	public inline function store(value:Bool):Bool
	{
		return toBool(this.store(toInt(value)));
	}
}
