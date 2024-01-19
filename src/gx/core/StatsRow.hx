package gx.core;

/** One single-line, formatted metric appended to StatsDisplay by an extension. */
class StatsRow {
	public var label(default, null):String;
	public var value:String;
	public function new(label:String, value:String = "-") {
		this.label = label;
		this.value = value;
	}
}
