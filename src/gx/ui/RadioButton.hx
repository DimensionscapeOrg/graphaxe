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

	private function get_group():ComponentGroup<RadioButton>
	{
		return groupValue;
	}

	private function set_group(value:ComponentGroup<RadioButton>):ComponentGroup<RadioButton>
	{
		if (groupValue == value) return value;
		if (groupValue != null) groupValue.removeItem(this);
		groupValue = value;
		if (groupValue != null) groupValue.addItem(this);
		return value;
	}
}
