package scenes;

import haxe.macro.Context;
import haxe.macro.Expr;

class Tidy {
	/** `tree.tidy()` where trees have that, and nothing where they don't yet. **/
	public static macro function a(tree:Expr):Expr
		return try {
			Context.typeof(macro $tree.tidy());
			macro if ($tree != null) $tree.tidy();
		} catch (_:Dynamic) macro {};
}
