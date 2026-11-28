package gx.ui;

import gx.display.BitmapData;
import gx.display.DisplayObject;
import gx.display.Image;
import gx.math.Rectangle;
import gx.runtime.GraphaxeRuntime;
import gx.textures.TextureTreeOptions;
import gx.textures.DynamicTextureAtlasBuildMode;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;
import gx.ui._internal.ThemeTextureCache;

/**
 * Base theme used to style Graphaxe UI controls.
 */
class Theme
{
	/** Standard entry name for a theme-owned white solid pixel. */
	public static inline final SOLID_TEXTURE_ENTRY:String = "solid/white";
	/** Minimum atlas padding used for generated theme skin textures. */
	public static inline final MIN_TEXTURE_ATLAS_PADDING:Int = 2;
	/** Process-wide current theme used by controls that opt into automatic theming. */
	public static var current(get, set):Theme;

	private static var currentValue:Theme = null;

	/** Upload strategy used when atlas-backed theme skins are generated. Defaults to CPU; GPU is experimental. */
	public var atlasBuildMode(get, set):DynamicTextureAtlasBuildMode;
	/** Padding/extrusion used when generated theme skins are packed into atlases. */
	public var textureAtlasPadding(get, set):Int;
	/** Generated skin texture mode used by atlas-backed or paged-atlas-backed themes. */
	public var textureMode(get, set):ThemeTextureMode;
	/** Construction options used when {@link textureMode} is `PAGED_ATLAS`. */
	public var textureTreeOptions(get, set):TextureTreeOptions;

	/** Creates a theme. */
	public function new()
	{
		textureCache = new ThemeTextureCache(this);
	}

	private var textureCache:ThemeTextureCache;
	private var textureCacheRevision:Int = 0;
	private var atlasBuildModeValue:DynamicTextureAtlasBuildMode = DynamicTextureAtlasBuildMode.CPU;
	private var textureAtlasPaddingValue:Int = MIN_TEXTURE_ATLAS_PADDING;
	private var textureModeValue:ThemeTextureMode = ThemeTextureMode.ATLAS;
	private var textureTreeOptionsValue:TextureTreeOptions = new TextureTreeOptions();

	/**
	 * Applies the theme to a control and dispatches to the most specific styling hook.
	 *
	 * @param control Control to style.
	 */
	public function apply(control:Control):Void
	{
		styleControl(control);

		if (Std.isOfType(control, RadioButton)) styleRadioButton(cast control);
		else if (Std.isOfType(control, CheckBox)) styleCheckBox(cast control);
		else if (Std.isOfType(control, DropDown)) styleDropDown(cast control);
		else if (Std.isOfType(control, TabBar)) styleTabBar(cast control);
		else if (Std.isOfType(control, List)) styleList(cast control);
		else if (Std.isOfType(control, Slider)) styleSlider(cast control);
		else if (Std.isOfType(control, ProgressBar)) styleProgressBar(cast control);
		else if (Std.isOfType(control, ScrollBar)) styleScrollBar(cast control);
		else if (Std.isOfType(control, ScrollContainer)) styleScrollContainer(cast control);
		else if (Std.isOfType(control, TextArea)) styleTextArea(cast control);
		else if (Std.isOfType(control, TextInput)) styleTextInput(cast control);
		else if (Std.isOfType(control, Label)) styleLabel(cast control);
		else if (Std.isOfType(control, ListItemRenderer)) styleListItem(cast control);
		else if (Std.isOfType(control, Button)) styleButton(cast control);
		else if (Std.isOfType(control, VirtualButton)) styleVirtualButton(cast control);
		else if (Std.isOfType(control, VirtualDPad)) styleVirtualDPad(cast control);
		else if (Std.isOfType(control, VirtualStick)) styleVirtualStick(cast control);

		if (control.styleName != null) styleVariant(control, control.styleName);
	}

	/** Base control styling hook. */
	public function styleControl(control:Control):Void {}
	/** Named style applied after the control's normal style hooks. */
	public function styleVariant(control:Control, styleName:String):Void {}
	/** Button styling hook. */
	public function styleButton(button:Button):Void {}
	/** CheckBox styling hook. */
	public function styleCheckBox(checkBox:CheckBox):Void {}
	/** RadioButton styling hook. */
	public function styleRadioButton(radioButton:RadioButton):Void {}
	/** ProgressBar styling hook. */
	public function styleProgressBar(progressBar:ProgressBar):Void {}
	/** Slider styling hook. */
	public function styleSlider(slider:Slider):Void {}
	/** ScrollBar styling hook. */
	public function styleScrollBar(scrollBar:ScrollBar):Void {}
	/** ScrollContainer styling hook. */
	public function styleScrollContainer(scrollContainer:ScrollContainer):Void {}
	/** TextArea styling hook. */
	public function styleTextArea(textArea:TextArea):Void {}
	/** TextInput styling hook. */
	public function styleTextInput(textInput:TextInput):Void {}
	/** List styling hook. */
	public function styleList(list:List<Dynamic>):Void {}
	/** DropDown styling hook. */
	public function styleDropDown(dropDown:DropDown<Dynamic>):Void {}
	/** Label styling hook. */
	public function styleLabel(label:Label):Void {}
	/** On-screen game button styling hook. */
	public function styleVirtualButton(button:VirtualButton):Void {}
	/** On-screen D-pad styling hook. */
	public function styleVirtualDPad(dpad:VirtualDPad):Void {}
	/** On-screen stick styling hook. */
	public function styleVirtualStick(stick:VirtualStick):Void {}
	/** Styling hook for a list's rows. A theme that has none of its own styles them as buttons. */
	public function styleListItem(item:ListItemRenderer<Dynamic>):Void
	{
		styleButton(item);
	}
	/** List-item overlay styling hook. */
	public function styleListItemOverlay(overlay:Image, state:ControlState):Void
	{
		if (overlay == null) return;
		var disabled = state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED;
		var selected = ControlState.isSelected(state);
		var hovered = state == ControlState.OVER || state == ControlState.SELECTED_OVER;
		var down = state == ControlState.DOWN || state == ControlState.SELECTED_DOWN;

		if (disabled)
		{
			overlay.color = 0x202124;
			overlay.alpha = 0.08;
		}
		else if (selected)
		{
			overlay.color = 0x1A73E8;
			overlay.alpha = down ? 0.24 : (hovered ? 0.18 : 0.14);
		}
		else if (down)
		{
			overlay.color = 0x1A73E8;
			overlay.alpha = 0.14;
		}
		else if (hovered)
		{
			overlay.color = 0x1A73E8;
			overlay.alpha = 0.08;
		}
		else
		{
			overlay.alpha = 0.0;
		}
	}
	/** TabBar styling hook. */
	public function styleTabBar(tabBar:TabBar<Dynamic>):Void {}

	/**
	 * Returns the raster sources that should be packed into the theme's generated skin texture set.
	 *
	 * Custom themes can override this to publish atlas-backed or paged-atlas-backed skins without
	 * inventing a second rendering path.
	 */
	public function buildTextureSkinSources():Array<ThemeSkinSource>
	{
		return [
			// Keep the utility white pixel local to the theme batching domain, but
			// inject it as exact bitmap data instead of HTML5 canvas capture.
			ThemeSkinSource.fromBitmapData(SOLID_TEXTURE_ENTRY, function()
			{
				return new BitmapData(1, 1, true, 0xFFFFFFFF);
			})
		];
	}

	/**
	 * Invalidates any generated theme atlas-cache content so it will rebuild on next use.
	 */
	public function invalidateTextureCache():Void
	{
		if (textureCache != null)
		{
			textureCache.invalidate();
		}
		textureCacheRevision++;
	}

	/**
	 * Creates a theme-managed square skin that resolves from the active generated texture cache.
	 */
	public function createSquareSkin(entry:String, fallbackFactory:Void->DisplayObject, defaultSize:Float):DisplayObject
	{
		return textureCache.createSquareSkin(entry, fallbackFactory, defaultSize);
	}

	/**
	 * Creates a theme-managed stretch skin that resolves from the active generated texture cache.
	 */
	public function createStretchSkin(entry:String, fallbackFactory:Void->DisplayObject, ?grid:Rectangle, defaultWidth:Float = 0.0, defaultHeight:Float = 0.0):DisplayObject
	{
		return textureCache.createStretchSkin(entry, fallbackFactory, grid, defaultWidth, defaultHeight);
	}

	/**
	 * Resolves a generated theme skin texture by entry name.
	 */
	public function getSkinTexture(entry:String, ?runtime:GraphaxeRuntime):Texture
	{
		return textureCache.requireTexture(runtime, entry);
	}

	/**
	 * Returns a theme-owned solid texture, typically a white pixel from the theme atlas.
	 *
	 * Themes that do not provide atlas-backed solids fall back to the shared engine white pixel.
	 */
	public function getSolidTexture(?runtime:GraphaxeRuntime):Texture
	{
		if (runtime != null)
		{
			try
			{
				var texture = getSkinTexture(SOLID_TEXTURE_ENTRY, runtime);
				if (texture != null) return texture;
			}
			catch (_:Dynamic) {}
		}

		return Texture.sharedWhitePixel();
	}

	/**
	 * Creates a solid-color image using the theme's preferred solid texture source.
	 */
	public function createSolidImage(width:Float, height:Float, color:Int, alpha:Float = 1.0, ?runtime:GraphaxeRuntime):Image
	{
		var image = new Image(getSolidTexture(runtime));
		image.textureSmoothing = TextureSmoothing.NONE;
		image.width = width;
		image.height = height;
		image.color = color;
		image.alpha = alpha;
		image.interactive = false;
		return image;
	}

	private static function get_current():Theme
	{
		if (currentValue == null) currentValue = new DefaultTheme();
		return currentValue;
	}

	private static function set_current(value:Theme):Theme
	{
		currentValue = value != null ? value : new DefaultTheme();
		return currentValue;
	}

	private function get_atlasBuildMode():DynamicTextureAtlasBuildMode
	{
		return atlasBuildModeValue;
	}

	private function set_atlasBuildMode(value:DynamicTextureAtlasBuildMode):DynamicTextureAtlasBuildMode
	{
		var next = value != null ? value : DynamicTextureAtlasBuildMode.CPU;
		if (atlasBuildModeValue == next) return next;
		atlasBuildModeValue = next;
		invalidateTextureCache();
		return next;
	}

	private function get_textureMode():ThemeTextureMode
	{
		return textureModeValue;
	}

	private function set_textureMode(value:ThemeTextureMode):ThemeTextureMode
	{
		var next = value != null ? value : ThemeTextureMode.ATLAS;
		if (textureModeValue == next) return next;
		textureModeValue = next;
		invalidateTextureCache();
		return next;
	}

	private function get_textureAtlasPadding():Int
	{
		return textureAtlasPaddingValue;
	}

	private function set_textureAtlasPadding(value:Int):Int
	{
		var next = value < MIN_TEXTURE_ATLAS_PADDING ? MIN_TEXTURE_ATLAS_PADDING : value;
		if (textureAtlasPaddingValue == next) return next;
		textureAtlasPaddingValue = next;
		invalidateTextureCache();
		return next;
	}

	private function get_textureTreeOptions():TextureTreeOptions
	{
		return textureTreeOptionsValue != null ? textureTreeOptionsValue.clone() : new TextureTreeOptions();
	}

	private function set_textureTreeOptions(value:TextureTreeOptions):TextureTreeOptions
	{
		textureTreeOptionsValue = value != null ? value.clone() : new TextureTreeOptions();
		invalidateTextureCache();
		return value;
	}

	@:dox(hide)
	@:allow(gx.ui._internal.ThemeTextureCache)
	@:allow(gx.ui._internal.ThemeTextureSkin)
	private inline function __getTextureCache():ThemeTextureCache
	{
		return textureCache;
	}

	@:dox(hide)
	@:allow(gx.ui._internal.ThemeTextureCache)
	@:allow(gx.ui._internal.ThemeTextureSkin)
	private inline function __getTextureCacheRevision():Int
	{
		return textureCacheRevision;
	}
}
