package gx.motion;

import haxe.ds.IntMap;
import haxe.ds.ObjectMap;
import gx.errors.ArgumentError;
import gx.events.Event;
import gx.events.EventDispatcher;
import gx.motion._internal.MotionTask;
import gx.motion.tween.Tween;

/**
 * Time manager for tweens, delayed calls, and other {@link IAdvanceable} objects.
 */
class Juggler implements IAdvanceable
{
	private var advancing:Int = 0;
	private var needsCompaction:Bool = false;
	private var nextObjectID:Int = 1;
	private var activeObjectCount:Int = 0;
	private var objectIDs:ObjectMap<IAdvanceable, Int> = new ObjectMap();
	private var objectIndices:ObjectMap<IAdvanceable, Int> = new ObjectMap();
	private var idObjects:IntMap<IAdvanceable> = new IntMap();
	private var objects:Array<IAdvanceable> = [];
	/** Each object as a `MotionTask`, or `null`, at the same index: resolved on add so a frame does no type check. */
	private var tasks:Array<MotionTask> = [];

	/** Total time advanced through this juggler in seconds. */
	public var elapsedTime(default, null):Float = 0.0;
	/** Multiplier applied to all incoming time deltas. */
	public var timeScale:Float = 1.0;
	/** Returns `true` when no objects are currently managed. */
	public var isEmpty(get, never):Bool;

	/** Creates an empty juggler. */
	public function new() {}

	/**
	 * Adds an advanceable object to the juggler.
	 *
	 * @param object The object to add.
	 * @return A stable juggler id for the object, or `0` when it could not be added.
	 */
	public function add(object:IAdvanceable):Int
	{
		var objectID = addWithID(object, nextObjectID);
		if (objectID != 0) nextObjectID++;
		return objectID;
	}

	/**
	 * Returns `true` when the object is currently managed by this juggler.
	 *
	 * @param object The object to test.
	 * @return Whether the object is present.
	 */
	public function contains(object:IAdvanceable):Bool
	{
		return object != null && objectIndices.exists(object);
	}

	/**
	 * Returns the juggler id assigned to an object.
	 *
	 * @param object The object to query.
	 * @return The object id, or `0` when the object is not managed.
	 */
	public function getID(object:IAdvanceable):Int
	{
		if (object == null) return 0;
		var objectID:Null<Int> = objectIDs.get(object);
		return objectID != null ? objectID : 0;
	}

	/**
	 * Removes an object from the juggler.
	 *
	 * @param object The object to remove.
	 * @return The removed object id, or `0` when the object was not managed.
	 */
	public function remove(object:IAdvanceable):Int
	{
		if (object == null) return 0;

		var index:Null<Int> = objectIndices.get(object);
		var objectID:Null<Int> = objectIDs.get(object);
		if (index == null || objectID == null) return 0;

		unregisterObject(object, objectID);
		markCancelled(object);

		if (advancing > 0)
		{
			objects[index] = null;
			tasks[index] = null;
			needsCompaction = true;
		}
		else
		{
			removeAt(index);
		}

		notifyRemovedFromJuggler(object);
		return objectID;
	}

	/**
	 * Removes an object by its juggler id.
	 *
	 * @param objectID The id returned from {@link add}.
	 * @return The removed object id, or `0` when no matching object exists.
	 */
	public function removeByID(objectID:Int):Int
	{
		var object = idObjects.get(objectID);
		return object != null ? remove(object) : 0;
	}

	/** Removes all tweens targeting the supplied object. */
	public function removeTweens(target:Dynamic):Void
	{
		if (target == null || activeObjectCount == 0) return;

		var index = objects.length - 1;
		while (index >= 0)
		{
			var tween:Tween = Std.downcast(objects[index], Tween);
			if (tween != null && tween.target == target)
			{
				remove(tween);
			}

			index--;
		}
	}

	/** Removes all delayed calls using the supplied callback. */
	public function removeDelayedCalls(callback:Dynamic):Void
	{
		if (callback == null || activeObjectCount == 0) return;

		var index = objects.length - 1;
		while (index >= 0)
		{
			var delayedCall:DelayedCall = Std.downcast(objects[index], DelayedCall);
			if (delayedCall != null && delayedCall.callback == callback)
			{
				remove(delayedCall);
			}

			index--;
		}
	}

	/** Returns `true` when any tween currently targets the supplied object. */
	public function containsTweens(target:Dynamic):Bool
	{
		if (target == null || activeObjectCount == 0) return false;

		for (object in objects)
		{
			var tween:Tween = Std.downcast(object, Tween);
			if (tween != null && tween.target == target) return true;
		}

		return false;
	}

	/** Returns `true` when any delayed call uses the supplied callback. */
	public function containsDelayedCalls(callback:Dynamic):Bool
	{
		if (callback == null || activeObjectCount == 0) return false;

		for (object in objects)
		{
			var delayedCall:DelayedCall = Std.downcast(object, DelayedCall);
			if (delayedCall != null && delayedCall.callback == callback) return true;
		}

		return false;
	}

	/** Removes every managed object from the juggler. */
	public function purge():Void
	{
		for (index in 0...objects.length)
		{
			var object = objects[index];
			if (object == null) continue;

			var objectID:Null<Int> = objectIDs.get(object);
			if (objectID == null) continue;

			unregisterObject(object, objectID);
			markCancelled(object);
			if (advancing > 0)
			{
				objects[index] = null;
				tasks[index] = null;
				needsCompaction = true;
			}

			notifyRemovedFromJuggler(object);
		}

		if (advancing == 0)
		{
			objects.resize(0);
			tasks.resize(0);
		}
	}

	/**
	 * Creates and schedules a one-shot delayed callback.
	 *
	 * @param callback Callback to invoke.
	 * @param delay Delay in seconds.
	 * @param args Optional callback arguments.
	 * @return The scheduled delayed call.
	 * @throws ArgumentError When `callback` is `null`.
	 */
	public function delayCall(callback:Dynamic, delay:Float, ?args:Array<Dynamic>):DelayedCall
	{
		if (callback == null) throw new ArgumentError("callback must not be null");

		var delayedCall = DelayedCall.fromPool(callback, delay, args);
		add(delayedCall);
		return delayedCall;
	}

	/**
	 * Creates and schedules a repeating delayed callback.
	 *
	 * @param callback Callback to invoke.
	 * @param interval Interval in seconds.
	 * @param repeatCount Number of repeats, or `0` for infinite repetition.
	 * @param args Optional callback arguments.
	 * @return The scheduled delayed call.
	 * @throws ArgumentError When `callback` is `null`.
	 */
	public function repeatCall(callback:Dynamic, interval:Float, repeatCount:Int = 0, ?args:Array<Dynamic>):DelayedCall
	{
		if (callback == null) throw new ArgumentError("callback must not be null");

		var delayedCall = DelayedCall.fromPool(callback, interval, args);
		delayedCall.repeatCount = repeatCount;
		add(delayedCall);
		return delayedCall;
	}

	/** Alias for {@link delayCall}. */
	public inline function timeout(callback:Dynamic, delay:Float, ?args:Array<Dynamic>):DelayedCall
	{
		return delayCall(callback, delay, args);
	}

	/** Alias for {@link repeatCall}. */
	public inline function interval(callback:Dynamic, interval:Float, repeatCount:Int = 0, ?args:Array<Dynamic>):DelayedCall
	{
		return repeatCall(callback, interval, repeatCount, args);
	}

	/** Alias for {@link repeatCall}. */
	public inline function every(callback:Dynamic, interval:Float, repeatCount:Int = 0, ?args:Array<Dynamic>):DelayedCall
	{
		return repeatCall(callback, interval, repeatCount, args);
	}

	/**
	 * Creates and schedules a tween.
	 *
	 * @param target The tween target.
	 * @param duration Tween duration in seconds.
	 * @param transition Transition name or easing function.
	 * @return The scheduled tween.
	 * @throws ArgumentError When `target` is `null`.
	 */
	public function animate(target:Dynamic, duration:Float, ?transition:Dynamic):Tween
	{
		if (target == null) throw new ArgumentError("target must not be null");

		var tween = Tween.fromPool(target, duration, transition);
		add(tween);
		return tween;
	}

	/**
	 * Creates, schedules, and configures a tween.
	 *
	 * @param target The tween target.
	 * @param duration Tween duration in seconds.
	 * @param properties Property/configuration object.
	 * @param transition Transition name or easing function.
	 * @return The scheduled tween.
	 * @throws ArgumentError When `target` is `null`.
	 */
	public function tween(target:Dynamic, duration:Float, properties:Dynamic, ?transition:Dynamic):Tween
	{
		if (target == null) throw new ArgumentError("target must not be null");

		var tween = animate(target, duration, transition);
		return tween.configure(properties);
	}

	/** Alias for {@link tween}. */
	public inline function to(target:Dynamic, duration:Float, properties:Dynamic, ?transition:Dynamic):Tween
	{
		return tween(target, duration, properties, transition);
	}

	/**
	 * Creates a tween that starts from the supplied values.
	 *
	 * @param target The tween target.
	 * @param duration Tween duration in seconds.
	 * @param properties Starting property values.
	 * @param transition Transition name or easing function.
	 * @return The scheduled tween.
	 * @throws ArgumentError When `target` is `null`.
	 */
	public function from(target:Dynamic, duration:Float, properties:Dynamic, ?transition:Dynamic):Tween
	{
		if (target == null) throw new ArgumentError("target must not be null");

		var tween = animate(target, duration, transition);
		return tween.startAt(properties);
	}

	/** Stops and removes all tweens targeting the supplied object. */
	public function stopTweens(target:Dynamic, complete:Bool = false):Void
	{
		if (target == null || activeObjectCount == 0) return;

		var index = objects.length - 1;
		while (index >= 0)
		{
			var tween:Tween = Std.downcast(objects[index], Tween);
			if (tween != null && tween.target == target)
			{
				if (complete) tween.stop(true);
				else remove(tween);
			}

			index--;
		}
	}

	/** Alias for {@link stopTweens}. */
	public inline function killTweens(target:Dynamic, complete:Bool = false):Void
	{
		stopTweens(target, complete);
	}

	/** Pauses all tweens targeting the supplied object. */
	public function pauseTweens(target:Dynamic):Void
	{
		if (target == null || activeObjectCount == 0) return;

		for (object in objects)
		{
			var tween:Tween = Std.downcast(object, Tween);
			if (tween != null && tween.target == target)
			{
				tween.pause();
			}
		}
	}

	/** Resumes all tweens targeting the supplied object. */
	public function resumeTweens(target:Dynamic):Void
	{
		if (target == null || activeObjectCount == 0) return;

		for (object in objects)
		{
			var tween:Tween = Std.downcast(object, Tween);
			if (tween != null && tween.target == target)
			{
				tween.resume();
			}
		}
	}

	/**
	 * Advances all managed objects by a time delta.
	 *
	 * @param time Seconds to advance.
	 */
	public function advanceTime(time:Float):Void
	{
		elapsedTime += time;
		time *= timeScale;

		if (activeObjectCount == 0 || time == 0.0) return;

		advancing++;

		try
		{
			for (index in 0...objects.length)
			{
				var object = objects[index];
				if (object == null) continue;

				var motionTask = tasks[index];
				if (motionTask != null)
				{
					if (!motionTask.__advanceManaged(time))
					{
						completeManagedObject(index, object, motionTask);
					}
				}
				else
				{
					object.advanceTime(time);
				}
			}
		}
		catch (error:Dynamic)
		{
			advancing--;
			if (advancing == 0 && needsCompaction) compactObjects();
			throw error;
		}

		advancing--;
		if (advancing == 0 && needsCompaction) compactObjects();
	}

	private function get_isEmpty():Bool
	{
		return activeObjectCount == 0;
	}

	private function addWithID(object:IAdvanceable, objectID:Int):Int
	{
		if (object == null || objectID <= 0 || objectIndices.exists(object) || idObjects.exists(objectID)) return 0;

		var tween:Tween = Std.downcast(object, Tween);
		if (tween != null && tween.overwriteTargetTweens)
		{
			removeTweens(tween.target);
		}

		var motionTask:MotionTask = Std.downcast(object, MotionTask);
		if (motionTask != null) motionTask.cancelled = false;

		objectIndices.set(object, objects.length);
		objectIDs.set(object, objectID);
		idObjects.set(objectID, object);
		objects.push(object);
		tasks.push(motionTask);
		activeObjectCount++;
		attachRemoveListener(object);
		return objectID;
	}

	private inline function attachRemoveListener(object:IAdvanceable):Void
	{
		if (Std.downcast(object, MotionTask) != null) return;

		var dispatcher:EventDispatcher = Std.isOfType(object, EventDispatcher) ? cast object : null;
		if (dispatcher != null)
		{
			dispatcher.addEventListener(Event.REMOVE_FROM_JUGGLER, onRemoveRequested);
		}
	}

	private inline function detachRemoveListener(object:IAdvanceable):Void
	{
		if (Std.downcast(object, MotionTask) != null) return;

		var dispatcher:EventDispatcher = Std.isOfType(object, EventDispatcher) ? cast object : null;
		if (dispatcher != null)
		{
			dispatcher.removeEventListener(Event.REMOVE_FROM_JUGGLER, onRemoveRequested);
		}
	}

	private inline function unregisterObject(object:IAdvanceable, objectID:Int):Void
	{
		objectIndices.remove(object);
		objectIDs.remove(object);
		idObjects.remove(objectID);
		detachRemoveListener(object);
		activeObjectCount--;
	}

	private inline function markCancelled(object:IAdvanceable):Void
	{
		var motionTask:MotionTask = Std.downcast(object, MotionTask);
		if (motionTask != null) motionTask.cancelled = true;
	}

	private inline function removeAt(index:Int):Void
	{
		var lastIndex = objects.length - 1;
		if (index < 0 || index > lastIndex) return;

		if (index != lastIndex)
		{
			var lastObject = objects[lastIndex];
			objects[index] = lastObject;
			tasks[index] = tasks[lastIndex];
			if (lastObject != null) objectIndices.set(lastObject, index);
		}

		objects.pop();
		tasks.pop();
	}

	private inline function compactObjects():Void
	{
		var writeIndex = 0;
		var readIndex = 0;
		var objectCount = objects.length;
		while (readIndex < objectCount)
		{
			var object = objects[readIndex++];
			if (object == null) continue;
			if (writeIndex != readIndex - 1)
			{
				objects[writeIndex] = object;
				tasks[writeIndex] = tasks[readIndex - 1];
			}
			objectIndices.set(object, writeIndex);
			writeIndex++;
		}

		objects.resize(writeIndex);
		tasks.resize(writeIndex);
		needsCompaction = false;
	}

	private inline function notifyRemovedFromJuggler(object:IAdvanceable):Void
	{
		var dispatcher:EventDispatcher = Std.isOfType(object, EventDispatcher) ? cast object : null;
		if (dispatcher != null)
		{
			dispatcher.dispatchEventWith(Event.REMOVED_FROM_JUGGLER);
		}
	}

	private inline function chainNextTweenIfReady(object:IAdvanceable, objectID:Int):Void
	{
		var tween:Tween = Std.downcast(object, Tween);
		if (tween != null && tween.isComplete && tween.nextTween != null)
		{
			addWithID(tween.nextTween, objectID);
		}
	}

	private function completeManagedObject(index:Int, object:IAdvanceable, motionTask:MotionTask):Void
	{
		var objectID:Null<Int> = objectIDs.get(object);
		if (objectID == null) return;

		unregisterObject(object, objectID);
		objects[index] = null;
		tasks[index] = null;
		needsCompaction = true;
		notifyRemovedFromJuggler(object);
		chainNextTweenIfReady(object, objectID);
		motionTask.__recycleManaged();
	}

	private function onRemoveRequested(event:Event):Void
	{
		var object:IAdvanceable = cast event.target;
		var objectID = remove(object);
		if (objectID != 0)
		{
			chainNextTweenIfReady(object, objectID);
		}
	}
}
