package gx.events;

/**
 * Typed event-name token used to infer listener event subclasses at compile time.
 *
 * This mirrors the OpenFL or Flash `EventType<T>` pattern while preserving the runtime string
 * event model used by Graphaxe.
 */
abstract EventType<T:Event>(String) from String to String
{
	public inline function new(value:String)
	{
		this = value;
	}
}
