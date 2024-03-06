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
#error "This target does not support atomic operations."
#end

#if js
import js.lib.Atomics;
#elseif hl
#if (hl_ver < version("1.13.0") && !doc_gen)
#error "Atomic operations require HL 1.13+"
#end
import hl.Atomics;
#elseif (cpp || cppia)
private final class Data
{
	public var value:Int;

	public function new(value:Int)
	{
		this.value = value;
	}
}

private typedef AtomicIntData = Data;
#end

/**
	Atomic integer.
	(js) The Atomics and SharedArrayBuffer objects need to be available. Errors will be thrown if this is not the case.
**/
#if cppia
extern
#end
#if (cpp || cppia)
abstract AtomicInt(AtomicIntData)
{
	#if cppia
	public function new(value:Int):Void;

	public function add(b:Int):Int;

	public function sub(b:Int):Int;

	public function and(b:Int):Int;

	public function or(b:Int):Int;

	public function xor(b:Int):Int;

	public function compareExchange(expected:Int, replacement:Int):Int;

	public function exchange(value:Int):Int;

	public function load():Int;

	public function store(value:Int):Int;
	#else
	public #if !scriptable inline #end function new(value:Int)
	{
		this = new Data(value);
	}

	public #if !scriptable inline #end function add(b:Int):Int
	{
		return untyped __cpp__("_hx_atomic_add(&{0}, {1})", this.value, b);
	}

	public #if !scriptable inline #end function sub(b:Int):Int
	{
		return untyped __cpp__("_hx_atomic_sub(&{0}, {1})", this.value, b);
	}

	public #if !scriptable inline #end function and(b:Int):Int
	{
		return untyped __cpp__("_hx_atomic_and(&{0}, {1})", this.value, b);
	}

	public #if !scriptable inline #end function or(b:Int):Int
	{
		return untyped __cpp__("_hx_atomic_or(&{0}, {1})", this.value, b);
	}

	public #if !scriptable inline #end function xor(b:Int):Int
	{
		return untyped __cpp__("_hx_atomic_xor(&{0}, {1})", this.value, b);
	}

	public #if !scriptable inline #end function compareExchange(expected:Int, replacement:Int):Int
	{
		return untyped __cpp__("_hx_atomic_compare_exchange(&{0}, {1}, {2})", this.value, expected, replacement);
	}

	public #if !scriptable inline #end function exchange(value:Int):Int
	{
		return untyped __cpp__("_hx_atomic_exchange(&{0}, {1})", this.value, value);
	}

	public #if !scriptable inline #end function load():Int
	{
		return untyped __cpp__("_hx_atomic_load(&{0})", this.value);
	}

	public #if !scriptable inline #end function store(value:Int):Int
	{
		return untyped __cpp__("_hx_atomic_store(&{0}, {1})", this.value, value);
	}
	#end
}
#elseif js
abstract AtomicInt(js.lib.Int32Array)
{
	public inline function new(value:Int)
	{
		this = new js.lib.Int32Array(new js.lib.SharedArrayBuffer(js.lib.Int32Array.BYTES_PER_ELEMENT));
		this[0] = value;
	}

	private function asArray():js.lib.Int32Array
	{
		return this;
	}

	public inline function add(b:Int):Int
	{
		return Atomics.add(asArray(), 0, b);
	}

	public inline function sub(b:Int):Int
	{
		return Atomics.sub(asArray(), 0, b);
	}

	public inline function and(b:Int):Int
	{
		return Atomics.and(asArray(), 0, b);
	}

	public inline function or(b:Int):Int
	{
		return Atomics.or(asArray(), 0, b);
	}

	public inline function xor(b:Int):Int
	{
		return Atomics.xor(asArray(), 0, b);
	}

	public inline function compareExchange(expected:Int, replacement:Int):Int
	{
		return Atomics.compareExchange(asArray(), 0, expected, replacement);
	}

	public inline function exchange(value:Int):Int
	{
		return Atomics.exchange(asArray(), 0, value);
	}

	public inline function load():Int
	{
		return Atomics.load(asArray(), 0);
	}

	public inline function store(value:Int):Int
	{
		return Atomics.store(asArray(), 0, value);
	}
}
#elseif hl
abstract AtomicInt(hl.NativeArray<Int>)
{
	public inline function new(value:Int):Void
	{
		this = new hl.NativeArray(1);
		this[0] = value;
	}

	public inline function add(b:Int):Int
	{
		return Atomics.add32(this.getRef(), b);
	}

	public inline function sub(b:Int):Int
	{
		return Atomics.sub32(this.getRef(), b);
	}

	public inline function and(b:Int):Int
	{
		return Atomics.and32(this.getRef(), b);
	}

	public inline function or(b:Int):Int
	{
		return Atomics.or32(this.getRef(), b);
	}

	public inline function xor(b:Int):Int
	{
		return Atomics.xor32(this.getRef(), b);
	}

	public inline function compareExchange(expected:Int, replacement:Int):Int
	{
		return Atomics.compareExchange32(this.getRef(), expected, replacement);
	}

	public inline function exchange(value:Int):Int
	{
		return Atomics.exchange32(this.getRef(), value);
	}

	public inline function load():Int
	{
		return Atomics.load32(this.getRef());
	}

	public inline function store(value:Int):Int
	{
		return Atomics.store32(this.getRef(), value);
	}
}
#elseif java
import java.util.concurrent.atomic.AtomicInteger;

abstract AtomicInt(AtomicInteger) {
	public inline function new(value:Int) {
		this = new AtomicInteger(value);
	}

	private inline function cas_loop(value:Int, op:(a:Int, b:Int) -> Int):Int {
		var val;

		do {
			val = this.get();
		} while (!this.compareAndSet(val, op(val, value)));

		return val;
	}

	public inline function add(b:Int):Int {
		return this.getAndAdd(b);
	}

	public inline function sub(b:Int):Int {
		return this.getAndAdd(-b);
	}

	public inline function and(b:Int):Int {
		return cas_loop(b, (a:Int, b:Int) -> a & b);
	}

	public inline function or(b:Int):Int {
		return cas_loop(b, (a:Int, b:Int) -> a | b);
	}

	public inline function xor(b:Int):Int {
		return cas_loop(b, (a:Int, b:Int) -> a ^ b);
	}

	public inline function compareExchange(expected:Int, replacement:Int):Int {
		// Java's compareAndSet returns a boolean, so do a CAS loop to be able to return the original value without a potential race condition

		var original;
		var real_replacement;
		do {
			original = this.get();
			real_replacement = original == expected ? replacement : original;
		} while (!this.compareAndSet(original, real_replacement));
		return original;
	}

	public inline function exchange(value:Int):Int {
		return this.getAndSet(value);
	}

	public inline function load():Int {
		return this.get();
	}

	public inline function store(value:Int):Int {
		this.set(value);
		return value;
	}
}
#elseif cs
private class IntWrapper {
	public var value:Int;

	public function new(value:Int) {
		this.value = value;
	}
}

abstract AtomicInt(IntWrapper) {
	public inline function new(value:Int) {
		this = new IntWrapper(value);
	}

	private inline function cas_loop(value:Int, op:(a:Int, b:Int) -> Int):Int {
		var oldValue;
		var newValue;
		do {
			oldValue = load();
			newValue = op(oldValue, value);
		} while(compareExchange(oldValue, newValue) != oldValue);
		return oldValue;
	}

	public inline function add(b:Int):Int {
		return cas_loop(b, (a, b) -> a + b);
	}

	public inline function sub(b:Int):Int {
		return cas_loop(b, (a, b) -> a - b);
	}

	public inline function and(b:Int):Int {
		return cas_loop(b, (a, b) -> cast a & b);
	}

	public inline function or(b:Int):Int {
		return cas_loop(b, (a, b) -> cast a | b);
	}

	public inline function xor(b:Int):Int {
		return cas_loop(b, (a, b) -> cast a ^ b);
	}

	public inline function compareExchange(expected:Int, replacement:Int):Int {
		return cs.Syntax.code("System.Threading.Interlocked.CompareExchange(ref ({0}).value, {1}, {2})", this, replacement, expected);
	}

	public inline function exchange(value:Int):Int {
		return cs.Syntax.code("System.Threading.Interlocked.Exchange(ref ({0}).value, {1})", this, value);
	}

	public inline function load():Int {
		return this.value; // according to the CLI spec reads and writes are atomic
	}

	public inline function store(value:Int):Int {
		return this.value = value; // according to the CLI spec reads and writes are atomic
	}
}
#else
abstract AtomicInt
{
	public function new(value:Int):Void;
	public function add(b:Int):Int;
	public function sub(b:Int):Int;
	public function and(b:Int):Int;
	public function or(b:Int):Int;
	public function xor(b:Int):Int;
	public function compareExchange(expected:Int, replacement:Int):Int;
	public function exchange(value:Int):Int;
	public function load():Int;
	public function store(value:Int):Int;
}
#end
