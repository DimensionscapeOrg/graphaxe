package gx.ui;

import gx.display.Image;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;
import gx.utils.Align;

/**
 * Default renderer used by {@link List}.
 */
class ListItemRenderer<T> extends Button
{
	/** The item currently assigned to the renderer. */
	public var data(get, set):T;
	/** The row index currently assigned to the renderer. */
	public var index(get, set):Int;
	/** The owning list, when the renderer is in use. */
	public var owner(get, set):List<T>;

	private var dataValue:T;
	private var indexValue:Int = -1;
	private var ownerValue:List<T>;
	private var stateOverlay:Image;

	/** Creates a new list item renderer. */
	public function new(applyThemeNow:Bool = true)
	{
		super("", applyThemeNow);
		toggle = true;
		contentAlign = Align.LEFT;
		minWidth = 0.0;
		minHeight = 28.0;

		stateOverlay = new Image(Texture.sharedWhitePixel());
		stateOverlay.textureSmoothing = TextureSmoothing.NONE;
		stateOverlay.color = 0xFFFFFF;
		stateOverlay.interactive = false;
		stateOverlay.alpha = 0.0;
		addChild(stateOverlay);
		setChildIndex(stateOverlay, 1);
	}

	/** Recomputes the button label from the current owner and data item. */
	public function refreshData():Void
	{
		text = ownerValue != null ? ownerValue.itemToLabel(dataValue) : (dataValue != null ? Std.string(dataValue) : "");
	}

	/** @inheritDoc */
	@:dox(hide)
	public override function draw():Void
	{
		super.draw();

		// The theme's solid texture batches with its other skins, but only a renderer that uses a theme needs it:
		// asking an unapplied theme builds its whole skin atlas (the default theme's takes ~150 ms) for a white pixel.
		var theme = appliedThemeValue;
		var solidTexture = theme != null ? theme.getSolidTexture(runtime) : Texture.sharedWhitePixel();
		if (stateOverlay.texture != solidTexture)
		{
			stateOverlay.texture = solidTexture;
		}

		var state = controlState;
		var width = getActualWidth();
		var height = getActualHeight();

		stateOverlay.width = width;
		stateOverlay.height = height;
		if (theme != null) theme.styleListItemOverlay(stateOverlay, state);
		else stateOverlay.alpha = 0.0;
	}

	private function get_data():T
	{
		return dataValue;
	}

	private function set_data(value:T):T
	{
		dataValue = value;
		refreshData();
		return value;
	}

	private function get_index():Int
	{
		return indexValue;
	}

	private function set_index(value:Int):Int
	{
		indexValue = value;
		return value;
	}

	private function get_owner():List<T>
	{
		return ownerValue;
	}

	private function set_owner(value:List<T>):List<T>
	{
		ownerValue = value;
		// A new renderer gets its item after its owner, and a label function shouldn't be asked about no item.
		if (dataValue != null) refreshData();
		return value;
	}
}
