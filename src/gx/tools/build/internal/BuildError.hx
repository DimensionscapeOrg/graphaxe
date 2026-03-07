package gx.tools.build.internal;

@:dox(hide)
class BuildError extends haxe.Exception
{
	public function new(message:String)
	{
		super(message);
	}
}
