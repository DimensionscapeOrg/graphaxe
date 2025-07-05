package gx.audio;

/**
 * Hierarchical mixer group used to organize related voices.
 */
class AudioGroup
{
	/** Owning audio engine. */
	public var engine(default, null):AudioEngine;
	@:noCompletion @:dox(hide) public var effectiveVolume(get, never):Float;
	/** Alias for `volume`. */
	public var gain(get, set):Float;
	/** Whether this group mutes itself and all descendants. */
	public var muted(get, set):Bool;
	/** Debug-friendly group name. */
	public var name(default, null):String;
	/** Parent mixer group, or `null` for the master group. */
	public var parent(default, null):AudioGroup;
	/** Volume multiplier applied before parent groups. */
	public var volume(get, set):Float;

	private var mutedValue:Bool = false;
	private var volumeValue:Float = 1.0;

	@:allow(gx.audio.AudioEngine)
	private function new(engine:AudioEngine, name:String, parent:AudioGroup)
	{
		this.engine = engine;
		this.name = name;
		this.parent = parent;
	}

	/**
	 * Creates a child mixer group under this group.
	 *
	 * @param name The name of the new group.
	 * @return The created child group.
	 */
	public function createGroup(name:String):AudioGroup
	{
		return engine.createGroup(name, this);
	}

	function get_effectiveVolume():Float
	{
		if (mutedValue) return 0.0;
		if (parent == null) return volumeValue;
		return volumeValue * parent.effectiveVolume;
	}

	function get_gain():Float
	{
		return get_volume();
	}

	function set_gain(value:Float):Float
	{
		return set_volume(value);
	}

	function get_muted():Bool
	{
		return mutedValue;
	}

	function set_muted(value:Bool):Bool
	{
		mutedValue = value;
		engine.__notifyGroupChanged(this);
		return mutedValue;
	}

	function get_volume():Float
	{
		return volumeValue;
	}

	function set_volume(value:Float):Float
	{
		if (value < 0.0) value = 0.0;
		volumeValue = value;
		engine.__notifyGroupChanged(this);
		return volumeValue;
	}
}
