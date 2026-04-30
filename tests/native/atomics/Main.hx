import haxe.atomic.AtomicBool;
import haxe.atomic.AtomicInt;

/** Runs against either the installed stdlib or Graphaxe's shadow. No Lime window required. */
class Main {
	static var checks = 0;
	#if cpp
	static var owners:Array<AtomicOwner>;
	#end

	static function main():Void {
		testOperations();
		#if cpp
		testManagedLifetime();
		testConcurrentAccess();
		#end
		#if sys
		Sys.println('Atomic regression checks passed: $checks');
		#else
		trace('Atomic regression checks passed: $checks');
		#end
	}

	static function equal(expected:Dynamic, actual:Dynamic, label:String):Void {
		checks++;
		if (expected != actual) throw '$label: expected $expected, got $actual';
	}

	static function testOperations():Void {
		var a = new AtomicInt(10);
		var alias = a;
		var independent = new AtomicInt(10);
		equal(10, a.load(), 'initial integer');
		equal(10, a.add(5), 'add returns old value');
		equal(15, a.sub(3), 'sub returns old value');
		equal(12, a.and(10), 'and returns old value');
		equal(8, a.or(3), 'or returns old value');
		equal(11, a.xor(7), 'xor returns old value');
		equal(12, a.compareExchange(11, 20), 'failed compare exchange');
		equal(12, a.load(), 'failed compare exchange retains value');
		equal(12, a.compareExchange(12, 20), 'successful compare exchange');
		equal(20, a.exchange(-9), 'exchange returns old value');
		equal(-9, alias.load(), 'aliases share storage');
		equal(10, independent.load(), 'separate instances do not alias');
		equal(-2147483648, a.store(-2147483648), 'store returns new value');
		equal(-2147483648, a.load(), 'signed minimum');
		equal(2147483647, a.store(2147483647), 'signed maximum');
		equal(2147483647, a.add(1), 'overflow add returns old value');
		equal(-2147483648, a.load(), '32-bit wrap');

		var b = new AtomicBool(false);
		var boolAlias = b;
		equal(false, b.load(), 'initial boolean');
		equal(false, b.compareExchange(true, true), 'failed boolean compare exchange');
		equal(false, b.compareExchange(false, true), 'successful boolean compare exchange');
		equal(true, boolAlias.load(), 'boolean alias');
		equal(true, b.exchange(false), 'boolean exchange returns old value');
		equal(true, b.store(true), 'boolean store returns new value');
		equal(true, b.load(), 'boolean store is visible');
	}

	#if cpp
	@:noInline
	static function makeOwners():Void {
		owners = [for (i in 0...2048) new AtomicOwner(i)];
	}

	@:noInline
	static function churn():Void {
		for (i in 0...30000) {
			var garbage = [i, i + 1, i + 2, i + 3];
			// Escape the allocation to prevent optimizer removal, not to retain it.
			if (garbage[3] != i + 3) throw 'allocation mismatch';
		}
	}

	static function testManagedLifetime():Void {
		makeOwners();
		for (round in 0...4) {
			churn();
			cpp.vm.Gc.run(true);
			cpp.vm.Gc.compact();
			for (i in 0...owners.length) {
				var owner = owners[i];
				equal(0x12340000 + i + round, owner.count.load(), 'GC integer $i/$round');
				equal(i % 2 == 0, owner.flag.load(), 'GC boolean $i/$round');
				owner.count.add(1);
			}
		}
		owners = null;
	}

	static function testConcurrentAccess():Void {
		var count = new AtomicInt(0);
		var claimed = new AtomicBool(false);
		var winners = new AtomicInt(0);
		var start = new sys.thread.Lock();
		var complete = new sys.thread.Lock();
		for (worker in 0...4) {
			sys.thread.Thread.create(function() {
				start.wait();
				if (!claimed.compareExchange(false, true)) winners.add(1);
				for (i in 0...50000) count.add(1);
				complete.release();
			});
		}
		for (worker in 0...4) start.release();
		for (worker in 0...4) equal(true, complete.wait(20), 'worker completed');
		equal(200000, count.load(), 'concurrent updates are not lost');
		equal(1, winners.load(), 'boolean CAS has one winner');
	}
	#end
}

#if cpp
private class AtomicOwner {
	public final count:AtomicInt;
	public final flag:AtomicBool;

	public function new(index:Int) {
		count = new AtomicInt(0x12340000 + index);
		flag = new AtomicBool(index % 2 == 0);
	}
}
#end
