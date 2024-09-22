package gx.display;

/**
 * Shared focus contract used by stage focus traversal.
 */
interface IFocusable
{
	/** `true` when the object currently owns stage focus. */
	public var isFocused(get, never):Bool;

	/**
	 * Reports whether the object is currently allowed to receive focus.
	 *
	 * @return `true` when the object participates in focus traversal and direct focus assignment.
	 */
	public function canReceiveFocus():Bool;
}
