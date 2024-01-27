package gx.events;

import gx.events._internal.ListenerCore;

/**
 * Modern Graphaxe event hub with both object-event dispatch and raw signal emission.
 *
 * Event-object listeners preserve the existing Graphaxe event model while raw
 * signals provide an allocation-light path for hot internal notifications.
 */
class EventEmitter
{
	private var eventCore:ListenerCore;
	private var signalCore:ListenerCore;

	public function new()
	{
		__initEventEmitter();
	}

	@:allow(gx.events.EventDispatcher)
	@:allow(gx.runtime.Window)
	private function __initEventEmitter():Void
	{
		if (eventCore == null) eventCore = new ListenerCore();
		else eventCore.clear();

		if (signalCore == null) signalCore = new ListenerCore();
		else signalCore.clear();
	}

	public function onEvent<T:Event>(type:EventType<T>, listener:T->Void):EventEmitter
	{
		addEventListener(type, listener);
		return this;
	}

	public function offEvent<T:Event>(type:EventType<T>, listener:T->Void):EventEmitter
	{
		removeEventListener(type, listener);
		return this;
	}

	public function onceEvent<T:Event>(type:EventType<T>, listener:T->Void):EventEmitter
	{
		if (type == null || listener == null) return this;

		var wrapper:T->Void = null;
		wrapper = function(event:T):Void
		{
			removeEventListener(type, wrapper);
			listener(event);
		};
		addEventListener(type, wrapper);
		return this;
	}

	public function prependEvent<T:Event>(type:EventType<T>, listener:T->Void):EventEmitter
	{
		eventCore.prepend(type, cast listener, true);
		return this;
	}

	public function addEventListener<T:Event>(type:EventType<T>, listener:T->Void):Void
	{
		eventCore.add(type, cast listener, true);
	}

	public function removeEventListener<T:Event>(type:EventType<T>, listener:T->Void):Void
	{
		eventCore.remove(type, cast listener);
	}

	public function removeEventListeners(?type:String):Void
	{
		eventCore.clear(type);
	}

	public function hasEventListener<T:Event>(type:EventType<T>):Bool
	{
		return eventCore.has(type);
	}

	public function dispatch<T:Event>(type:EventType<T>, data:Dynamic = null, bubbles:Bool = false):Bool
	{
		return dispatchEventWith(type, bubbles, data);
	}

	public function dispatchEvent(event:Event):Bool
	{
		if (event == null) return false;
		if (event.target == null) event.setTarget(this);

		if (!event.bubbles)
		{
			return __dispatchLocalEvent(event);
		}

		var dispatched = false;
		var current:EventEmitter = Std.isOfType(event.target, EventEmitter) ? cast event.target : this;
		while (current != null)
		{
			dispatched = current.__dispatchLocalEvent(event) || dispatched;
			if (event.get_stopsPropagation()) break;
			current = current.getEventParent();
		}

		return dispatched;
	}

	public function dispatchEventWith<T:Event>(type:EventType<T>, bubbles:Bool = false, data:Dynamic = null):Bool
	{
		return dispatchEvent(new Event(type, bubbles, data));
	}

	@:keep overload extern public inline function on<T:Event>(type:EventType<T>, listener:T->Void):EventEmitter
	{
		return onEvent(type, listener);
	}

	@:keep overload extern public inline function on(type:Signal0, listener:Void->Void):EventEmitter
	{
		return onSignal(type, listener);
	}

	@:keep overload extern public inline function on<T1>(type:Signal1<T1>, listener:T1->Void):EventEmitter
	{
		return onSignal(type, listener);
	}

	@:keep overload extern public inline function on<T1, T2>(type:Signal2<T1, T2>, listener:T1->T2->Void):EventEmitter
	{
		return onSignal(type, listener);
	}

	@:keep overload extern public inline function on<T1, T2, T3>(type:Signal3<T1, T2, T3>, listener:T1->T2->T3->Void):EventEmitter
	{
		return onSignal(type, listener);
	}

	@:keep overload extern public inline function on<T1, T2, T3, T4>(type:Signal4<T1, T2, T3, T4>, listener:T1->T2->T3->T4->Void):EventEmitter
	{
		return onSignal(type, listener);
	}

	@:keep overload extern public inline function on<T1, T2, T3, T4, T5>(type:Signal5<T1, T2, T3, T4, T5>, listener:T1->T2->T3->T4->T5->Void):EventEmitter
	{
		return onSignal(type, listener);
	}

	public function onSignal(type:String, listener:Dynamic):EventEmitter
	{
		signalCore.add(type, listener, false);
		return this;
	}

	@:keep overload extern public inline function off<T:Event>(type:EventType<T>, listener:T->Void):EventEmitter
	{
		return offEvent(type, listener);
	}

	@:keep overload extern public inline function off(type:Signal0, listener:Void->Void):EventEmitter
	{
		return offSignal(type, listener);
	}

	@:keep overload extern public inline function off<T1>(type:Signal1<T1>, listener:T1->Void):EventEmitter
	{
		return offSignal(type, listener);
	}

	@:keep overload extern public inline function off<T1, T2>(type:Signal2<T1, T2>, listener:T1->T2->Void):EventEmitter
	{
		return offSignal(type, listener);
	}

	@:keep overload extern public inline function off<T1, T2, T3>(type:Signal3<T1, T2, T3>, listener:T1->T2->T3->Void):EventEmitter
	{
		return offSignal(type, listener);
	}

	@:keep overload extern public inline function off<T1, T2, T3, T4>(type:Signal4<T1, T2, T3, T4>, listener:T1->T2->T3->T4->Void):EventEmitter
	{
		return offSignal(type, listener);
	}

	@:keep overload extern public inline function off<T1, T2, T3, T4, T5>(type:Signal5<T1, T2, T3, T4, T5>, listener:T1->T2->T3->T4->T5->Void):EventEmitter
	{
		return offSignal(type, listener);
	}

	public function offSignal(type:String, listener:Dynamic):EventEmitter
	{
		signalCore.remove(type, listener);
		return this;
	}

	@:keep overload extern public inline function prepend<T:Event>(type:EventType<T>, listener:T->Void):EventEmitter
	{
		return prependEvent(type, listener);
	}

	@:keep overload extern public inline function prepend(type:Signal0, listener:Void->Void):EventEmitter
	{
		return prependSignal(type, listener);
	}

	@:keep overload extern public inline function prepend<T1>(type:Signal1<T1>, listener:T1->Void):EventEmitter
	{
		return prependSignal(type, listener);
	}

	@:keep overload extern public inline function prepend<T1, T2>(type:Signal2<T1, T2>, listener:T1->T2->Void):EventEmitter
	{
		return prependSignal(type, listener);
	}

	@:keep overload extern public inline function prepend<T1, T2, T3>(type:Signal3<T1, T2, T3>, listener:T1->T2->T3->Void):EventEmitter
	{
		return prependSignal(type, listener);
	}

	@:keep overload extern public inline function prepend<T1, T2, T3, T4>(type:Signal4<T1, T2, T3, T4>, listener:T1->T2->T3->T4->Void):EventEmitter
	{
		return prependSignal(type, listener);
	}

	@:keep overload extern public inline function prepend<T1, T2, T3, T4, T5>(type:Signal5<T1, T2, T3, T4, T5>, listener:T1->T2->T3->T4->T5->Void):EventEmitter
	{
		return prependSignal(type, listener);
	}

	public function prependSignal(type:String, listener:Dynamic):EventEmitter
	{
		signalCore.prepend(type, listener, false);
		return this;
	}

	@:keep overload extern public inline function once<T:Event>(type:EventType<T>, listener:T->Void):EventEmitter
	{
		return onceEvent(type, listener);
	}

	@:keep overload extern public inline function once(type:Signal0, listener:Void->Void):EventEmitter
	{
		if (type == null || listener == null) return this;
		var wrapper:Void->Void = null;
		wrapper = function():Void
		{
			offSignal(type, wrapper);
			listener();
		};
		return onSignal(type, wrapper);
	}

	@:keep overload extern public inline function once<T1>(type:Signal1<T1>, listener:T1->Void):EventEmitter
	{
		if (type == null || listener == null) return this;
		var wrapper:T1->Void = null;
		wrapper = function(a:T1):Void
		{
			offSignal(type, wrapper);
			listener(a);
		};
		return onSignal(type, wrapper);
	}

	@:keep overload extern public inline function once<T1, T2>(type:Signal2<T1, T2>, listener:T1->T2->Void):EventEmitter
	{
		if (type == null || listener == null) return this;
		var wrapper:T1->T2->Void = null;
		wrapper = function(a:T1, b:T2):Void
		{
			offSignal(type, wrapper);
			listener(a, b);
		};
		return onSignal(type, wrapper);
	}

	@:keep overload extern public inline function once<T1, T2, T3>(type:Signal3<T1, T2, T3>, listener:T1->T2->T3->Void):EventEmitter
	{
		if (type == null || listener == null) return this;
		var wrapper:T1->T2->T3->Void = null;
		wrapper = function(a:T1, b:T2, c:T3):Void
		{
			offSignal(type, wrapper);
			listener(a, b, c);
		};
		return onSignal(type, wrapper);
	}

	@:keep overload extern public inline function once<T1, T2, T3, T4>(type:Signal4<T1, T2, T3, T4>, listener:T1->T2->T3->T4->Void):EventEmitter
	{
		if (type == null || listener == null) return this;
		var wrapper:T1->T2->T3->T4->Void = null;
		wrapper = function(a:T1, b:T2, c:T3, d:T4):Void
		{
			offSignal(type, wrapper);
			listener(a, b, c, d);
		};
		return onSignal(type, wrapper);
	}

	@:keep overload extern public inline function once<T1, T2, T3, T4, T5>(type:Signal5<T1, T2, T3, T4, T5>, listener:T1->T2->T3->T4->T5->Void):EventEmitter
	{
		if (type == null || listener == null) return this;
		var wrapper:T1->T2->T3->T4->T5->Void = null;
		wrapper = function(a:T1, b:T2, c:T3, d:T4, e:T5):Void
		{
			offSignal(type, wrapper);
			listener(a, b, c, d, e);
		};
		return onSignal(type, wrapper);
	}

	public function removeSignalListeners(?type:String):Void
	{
		signalCore.clear(type);
	}

	public function removeAllListeners():Void
	{
		removeEventListeners();
		removeSignalListeners();
	}

	public function hasSignalListener(type:String):Bool
	{
		return signalCore.has(type);
	}

	@:keep overload extern public inline function emit(type:Signal0):Bool
	{
		return signalCore.dispatch0(type);
	}

	@:keep overload extern public inline function emit<T1>(type:Signal1<T1>, a:T1):Bool
	{
		return signalCore.dispatch1(type, a);
	}

	@:keep overload extern public inline function emit<T1, T2>(type:Signal2<T1, T2>, a:T1, b:T2):Bool
	{
		return signalCore.dispatch2(type, a, b);
	}

	@:keep overload extern public inline function emit<T1, T2, T3>(type:Signal3<T1, T2, T3>, a:T1, b:T2, c:T3):Bool
	{
		return signalCore.dispatch3(type, a, b, c);
	}

	@:keep overload extern public inline function emit<T1, T2, T3, T4>(type:Signal4<T1, T2, T3, T4>, a:T1, b:T2, c:T3, d:T4):Bool
	{
		return signalCore.dispatch4(type, a, b, c, d);
	}

	@:keep overload extern public inline function emit<T1, T2, T3, T4, T5>(type:Signal5<T1, T2, T3, T4, T5>, a:T1, b:T2, c:T3, d:T4, e:T5):Bool
	{
		return signalCore.dispatch5(type, a, b, c, d, e);
	}

	public function emitUntyped(type:String, ...args:Dynamic):Bool
	{
		return signalCore.dispatchUntyped(type, this, args);
	}

	public function getEventParent():EventEmitter
	{
		return null;
	}

	@:allow(gx.events.EventDispatcher)
	private function __dispatchLocalEvent(event:Event):Bool
	{
		return eventCore.dispatchEvent(event.type, event, this);
	}
}
