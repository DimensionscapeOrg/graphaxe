package gx.events;

/** Raw signal token for zero-argument emits. */
abstract Signal0(String) from String to String
{
	public inline function new(value:String)
	{
		this = value;
	}
}
