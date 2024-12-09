package gx.motion.scheduler;

/**
 * Strongly-typed identifier for a scheduler time domain.
 */
abstract TimeDomainID(String) from String to String
{
	public inline function new(value:String)
	{
		this = value != null && value != "" ? value : "shared";
	}

	@:to
	public inline function toString():String
	{
		return this;
	}
}
