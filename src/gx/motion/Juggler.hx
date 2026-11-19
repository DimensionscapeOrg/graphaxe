package gx.motion;

import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.motion._internal.MotionTask;
import gx.motion.tween.Ease;
import gx.motion.tween.Tween;
import gx.motion.tween.Tweenable;
import gx.utils.Stack;

/**
 * Runs tweens, delayed calls and other {@link IAdvanceable} objects on one clock.
 *
 * Tasks run in the order they were added, so where two tweens write one property the later one wins. A tween or call
 * made here ({@link tween}, {@link delayCall}) is pooled: once it finishes or is removed the juggler takes it back,
 * so keep its {@link MotionHandle}, not the object, to stop it later. One made with `new` is never pooled.
 *
 * Adding, removing and finding a task hash nothing: each task keeps its place in the juggler, and its handle is a
 * slot and a generation.
 *
 * A juggler is itself advanceable, so a part of a screen owns one of its own, added to the screen's: the part's
 * tasks are then stopped together with `purge()`, paused or slowed with `timeScale`, and leave with the part when
 * its juggler is removed, with no numbering of groups.
 */
class Juggler implements IAdvanceable
{
	/** Total time advanced through this juggler in seconds, before `timeScale`. */
	public var elapsedTime(default, null):Float = 0.0;
	/** Multiplies every time delta this juggler advances by. */
	public var timeScale:Float = 1.0;
	/** `true` while nothing is running. */
	public var isEmpty(get, never):Bool;
	/** How many objects are running. */
	public var count(default, null):Int = 0;

	/** Everything running, in the order added; `null` where something was removed, until compacted. */
	private var objects:Array<IAdvanceable> = [];
	/** Each of `objects` as a `MotionTask`, or `null` for another kind of object: resolved on add. */
	private var tasks:Array<MotionTask> = [];
	/** How much of `objects` and `tasks` is in use. The arrays never shrink, so a juggler that churns reallocates nothing. */
	private var used:Int = 0;
	private var needsCompaction:Bool = false;
	private var advancing:Int = 0;

	/** Handle slots: the task in each, the slot's generation, and the free ones. */
	private var slots:Array<MotionTask> = [];
	private var generations:Array<Int> = [];
	/**
	 * Free slots, a ring reused oldest first, so a slot's generation comes round only after every other free slot
	 * has been used as often: reusing the last one freed, a screen starting one tween a frame would wrap one slot's
	 * generation in nine minutes and an old handle could stop someone else's tween. Never popped, since hxcpp shrinks
	 * an array a pop leaves under a quarter full.
	 */
	private var freeSlots:Array<Int> = [];
	private var freeHead:Int = 0;
	private var freeCount:Int = 0;

	/** Pooled tasks let go during an advance, recycled once it ends. */
	private var retired:Stack<MotionTask> = new Stack();

	/** Creates an empty juggler. */
	public function new() {}

	/**
	 * Starts running an object. Adding one already running does nothing.
	 *
	 * @param object The object.
	 * @throws ArgumentError When `object` is `null`.
	 * @throws StateError When it is a task another juggler is running.
	 */
	public function add(object:IAdvanceable):Void
	{
		if (object == null) throw new ArgumentError("object must not be null");

		var task:MotionTask = Std.downcast(object, MotionTask);
		if (task != null)
		{
			addTask(task);
			return;
		}

		if (indexOfObject(object) >= 0) return;
		append(object, null);
		count++;
	}

	/**
	 * Stops running an object. A pooled task goes back to its pool.
	 *
	 * @param object The object.
	 * @return `false` when this juggler wasn't running it.
	 */
	public function remove(object:IAdvanceable):Bool
	{
		if (object == null) return false;

		var task:MotionTask = Std.downcast(object, MotionTask);
		if (task != null)
		{
			if (task.juggler != this) return false;
			release(task, true);
			return true;
		}

		var index = indexOfObject(object);
		if (index < 0) return false;
		objects[index] = null;
		needsCompaction = true;
		count--;
		return true;
	}

	/** `true` while this juggler runs the object. */
	public function contains(object:IAdvanceable):Bool
	{
		if (object == null) return false;
		var task:MotionTask = Std.downcast(object, MotionTask);
		return task != null ? task.juggler == this : indexOfObject(object) >= 0;
	}

	/**
	 * A juggler of its own for a part of whatever this one runs, added here: its tasks stop together with `purge()`,
	 * pause or slow with its `timeScale`, and leave with it when it is removed.
	 *
	 * @return The new juggler, running inside this one.
	 */
	public function child():Juggler
	{
		var juggler = new Juggler();
		add(juggler);
		return juggler;
	}

	/**
	 * Starts a tween. Give it its properties: `juggler.tween(card, 0.5, Ease.QUAD_OUT).animate(ALPHA, 1).moveTo(200, 80)`.
	 *
	 * @param target What it animates; `null` for a tween that only gives its `progress` to `onUpdate`.
	 * @param duration Seconds.
	 * @param ease The curve.
	 * @return The tween, pooled: keep its `handle` to stop it later.
	 */
	public function tween(target:Tweenable, duration:Float, ease:Ease = Ease.LINEAR):Tween
	{
		var tween = Tween.fromPool(target, duration, ease);
		addTask(tween);
		return tween;
	}

	/**
	 * Calls `callback` once after `delay` seconds.
	 *
	 * @param callback What to call.
	 * @param delay Seconds.
	 * @return The call, pooled: keep its `handle` to stop it later.
	 */
	public function delayCall(callback:Void->Void, delay:Float):DelayedCall
	{
		if (callback == null) throw new ArgumentError("callback must not be null");
		var call = DelayedCall.fromPool(callback, delay, 1);
		addTask(call);
		return call;
	}

	/**
	 * Calls `callback` every `interval` seconds.
	 *
	 * @param callback What to call.
	 * @param interval Seconds between calls.
	 * @param repeatCount How many calls; `0` for ever.
	 * @return The call, pooled: keep its `handle` to stop it later.
	 */
	public function repeatCall(callback:Void->Void, interval:Float, repeatCount:Int = 0):DelayedCall
	{
		if (callback == null) throw new ArgumentError("callback must not be null");
		var call = DelayedCall.fromPool(callback, interval, repeatCount);
		addTask(call);
		return call;
	}

	/** The task a handle names, or `null` once it has gone. */
	public function find(handle:MotionHandle):MotionTask
	{
		if (handle == MotionHandle.NONE) return null;
		var slot = handle.slot;
		if (slot >= slots.length || generations[slot] != handle.generation) return null;
		return slots[slot];
	}

	/** `true` while the task a handle names is running. */
	public inline function isActive(handle:MotionHandle):Bool
	{
		return find(handle) != null;
	}

	/**
	 * Stops the task a handle names. A stale handle stops nothing.
	 *
	 * @param handle The task's handle.
	 * @return `MotionHandle.NONE`, to clear the field the handle was kept in: `fade = juggler.stop(fade)`.
	 */
	public function stop(handle:MotionHandle):MotionHandle
	{
		var task = find(handle);
		if (task != null) release(task, true);
		return MotionHandle.NONE;
	}

	/** Stops every tween animating `target`. */
	public function removeTweens(target:Tweenable):Void
	{
		if (target == null) return;
		for (index in 0...used)
		{
			var task = tasks[index];
			if (task != null && task.__target() == target) release(task, true);
		}
	}

	/** `true` while a tween animates `target`. */
	public function containsTweens(target:Tweenable):Bool
	{
		if (target == null) return false;
		for (index in 0...used)
		{
			var task = tasks[index];
			if (task != null && task.__target() == target) return true;
		}
		return false;
	}

	/** Stops everything. */
	public function purge():Void
	{
		for (index in 0...used)
		{
			var task = tasks[index];
			if (task != null) release(task, true);
			else if (objects[index] != null)
			{
				objects[index] = null;
				count--;
			}
		}
		needsCompaction = true;
		if (advancing == 0) compact();
	}

	/**
	 * Advances everything running by a time delta. Something added meanwhile first runs on the next advance.
	 *
	 * @param time Seconds.
	 */
	public function advanceTime(time:Float):Void
	{
		elapsedTime += time;
		time *= timeScale;
		if (needsCompaction && advancing == 0) compact();
		if (count == 0 || time == 0.0) return;

		var length = used;
		advancing++;
		try
		{
			for (index in 0...length)
			{
				var task = tasks[index];
				if (task != null)
				{
					if (!task.__advanceManaged(time) && task.juggler == this) finish(task);
				}
				else
				{
					var object = objects[index];
					if (object != null) object.advanceTime(time);
				}
			}
		}
		catch (error:Dynamic)
		{
			endAdvance();
			throw error;
		}
		endAdvance();
	}

	/** Ends a task from inside it: `finished` starts what is chained after it, as a natural end does. */
	@:allow(gx.motion)
	private function __end(task:MotionTask, finished:Bool):Void
	{
		if (task.juggler != this) return;
		if (finished) finish(task);
		else release(task, true);
	}

	private function get_isEmpty():Bool
	{
		return count == 0;
	}

	private function addTask(task:MotionTask):Void
	{
		if (task.juggler == this) return;
		if (task.juggler != null) throw new StateError("The task is already running in another juggler");

		if (task.__overwrites()) removeTweens(task.__target());

		var slot:Int;
		if (freeCount > 0)
		{
			slot = freeSlots[freeHead];
			freeHead = (freeHead + 1) % freeSlots.length;
			freeCount--;
		}
		else
		{
			slot = slots.length;
			if (slot > MotionHandle.SLOT_MASK) throw new StateError("A juggler runs at most " + (MotionHandle.SLOT_MASK + 1) + " tasks");
			slots.push(null);
			generations.push(1);
			// The ring is empty here, so it can grow without unwrapping
			freeHead = 0;
			freeSlots.push(0);
		}

		slots[slot] = task;
		task.juggler = this;
		task.slot = slot;
		task.generation = generations[slot];
		task.index = used;
		task.cancelled = false;
		append(task, task);
		count++;
	}

	/** Lets go of a task, removed (`cancelled`) or finished. */
	private function release(task:MotionTask, cancelled:Bool):Void
	{
		var slot = task.slot;
		slots[slot] = null;
		var generation = generations[slot] + 1;
		generations[slot] = generation > MotionHandle.GENERATION_MAX ? 1 : generation;
		// The ring holds every slot there is, so it never fills: a new slot is made only when none is free
		freeSlots[(freeHead + freeCount) % freeSlots.length] = slot;
		freeCount++;

		objects[task.index] = null;
		tasks[task.index] = null;
		needsCompaction = true;
		count--;

		task.juggler = null;
		task.index = -1;
		task.slot = -1;
		task.cancelled = cancelled;

		if (advancing > 0) retired.push(task);
		else task.__recycleManaged();
	}

	private function finish(task:MotionTask):Void
	{
		var next = task.__next();
		release(task, false);
		if (next != null && next.juggler == null) addTask(next);
	}

	private function endAdvance():Void
	{
		advancing--;
		if (advancing > 0) return;
		if (needsCompaction) compact();
		while (!retired.isEmpty) retired.pop().__recycleManaged();
	}

	private function compact():Void
	{
		var write = 0;
		for (read in 0...used)
		{
			var object = objects[read];
			if (object == null) continue;
			var task = tasks[read];
			if (write != read)
			{
				objects[write] = object;
				tasks[write] = task;
			}
			if (task != null) task.index = write;
			write++;
		}
		for (index in write...used)
		{
			objects[index] = null;
			tasks[index] = null;
		}
		used = write;
		needsCompaction = false;
	}

	private function indexOfObject(object:IAdvanceable):Int
	{
		for (index in 0...used) if (objects[index] == object) return index;
		return -1;
	}

	private inline function append(object:IAdvanceable, task:MotionTask):Void
	{
		if (used < objects.length)
		{
			objects[used] = object;
			tasks[used] = task;
		}
		else
		{
			objects.push(object);
			tasks.push(task);
		}
		used++;
	}
}
