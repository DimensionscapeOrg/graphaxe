package gx.ui;

/**
 * Interface implemented by skins that can respond to control measurement changes.
 */
interface IControlSkin
{
	/**
	 * Applies a new measured size to the skin.
	 *
	 * @param width Control width.
	 * @param height Control height.
	 */
	public function setSize(width:Float, height:Float):Void;
}
