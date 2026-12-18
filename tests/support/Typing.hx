package support;

import haxe.macro.Context;
import haxe.macro.Expr;

class Typing
{
	/** Whether the compiler takes `expression`, which is left out of the program. */
	public static macro function compiles(expression:Expr):Expr
	{
		try
		{
			Context.typeof(expression);
			return macro true;
		}
		catch (_:Dynamic)
		{
			return macro false;
		}
	}
}
