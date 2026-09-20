package gx.ui;

/**
 * CheckBox variant that participates in a mutually exclusive selection group.
 */
class RadioButton extends CheckBox
{
	/** Optional component group that manages exclusive selection. */
	public var group(get, set):ComponentGroup<RadioButton>;

	private var groupValue:ComponentGroup<RadioButton>;

	/**
	 * Creates a radio button.
	 *
	 * @param text Initial label text.
	 */
	public function new(text:String = "")
	{
		super(text);
		toggle = true;
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		group = null;
		super.dispose();
	}

	private function get_group():ComponentGroup<RadioButton>
	{
		// The group can drop this button (removeItem, removeAll); it then no longer belongs to it.
		if (groupValue != null && !groupValue.hasItem(this)) groupValue = null;
		return groupValue;
	}

	private function set_group(value:ComponentGroup<RadioButton>):ComponentGroup<RadioButton>
	{
		var current = get_group();
		if (current == value) return value;
		if (current != null) current.removeItem(this);
		groupValue = value;
		if (groupValue != null) groupValue.addItem(this);
		return value;
	}
}
