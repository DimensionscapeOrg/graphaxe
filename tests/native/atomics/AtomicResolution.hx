import haxe.macro.Context;
import haxe.macro.Type;

/** Prevent a passing test from silently exercising a standard-library implementation. */
class AtomicResolution {
	public static function check(sourceRoot:String = 'src'):Void {
		for (name in ['AtomicInt', 'AtomicBool']) {
			var actual = switch (Context.getType('haxe.atomic.$name')) {
				case TAbstract(type, _): Context.getPosInfos(type.get().pos).file;
				default:
					Context.error('Expected an abstract for haxe.atomic.$name', Context.currentPos());
					'';
			};
			var expected = sys.FileSystem.fullPath('$sourceRoot/haxe/atomic/$name.hx').split('\\').join('/');
			actual = sys.FileSystem.fullPath(actual).split('\\').join('/');
			if (Sys.systemName() == 'Windows') {
				actual = actual.toLowerCase();
				expected = expected.toLowerCase();
			}
			if (actual != expected) Context.error('Atomic shadow not selected: $actual', Context.currentPos());
		}
	}
}
