package showcase.core;

import gx.display.DisplayObject;
import gx.math.Rectangle;
import gx.text.TextFieldAutoSize;
import gx.text.TextFormat;
import gx.textures.DynamicTextureAtlasBuildMode;
import gx.ui.Button;
import gx.ui.CheckBox;
import gx.ui.ControlState;
import gx.ui.DefaultTheme;
import gx.ui.DropDown;
import gx.ui.Label;
import gx.ui.List;
import gx.ui.ListItemRenderer;
import gx.ui.ProgressBar;
import gx.ui.RadioButton;
import gx.ui.RoundRectSkin;
import gx.ui.ScrollBar;
import gx.ui.ScrollContainer;
import gx.ui.Slider;
import gx.ui.TabBar;
import gx.ui.ThemeSkinSource;
import gx.ui.ThemeTextureMode;
import gx.ui._internal.CheckIndicatorSkin;
import gx.ui._internal.PickerFieldSkin;
import gx.ui._internal.PickerItemSkin;
import gx.ui._internal.RadioIndicatorSkin;
import gx.utils.Align;
import gx.utils.Padding;

class ShowcaseTheme extends DefaultTheme
{
	private static inline final BUTTON_HEIGHT:Float = 36.0;
	private static inline final BUTTON_RADIUS:Float = 10.0;
	private static inline final BUTTON_WIDTH:Float = 100.0;
	private static inline final UI_FONT:String = "_sans";

	public static inline final COLOR_SURFACE:Int = 0x0C1320;
	public static inline final COLOR_SURFACE_ALT:Int = 0x121C2C;
	public static inline final COLOR_SURFACE_HOT:Int = 0x1C2A40;
	public static inline final COLOR_ACCENT:Int = 0x70F0E1;
	public static inline final COLOR_ACCENT_ALT:Int = 0x7CCBFF;
	public static inline final COLOR_TEXT:Int = 0xF4FBFF;
	public static inline final COLOR_MUTED:Int = 0x90AEC4;
	public static inline final COLOR_BORDER:Int = 0x25435F;
	public static inline final COLOR_SURFACE_DEEP:Int = 0x08111B;
	public static inline final COLOR_SURFACE_RAISED:Int = 0x152333;
	public static inline final COLOR_SELECTION:Int = 0x163042;
	public static inline final COLOR_SELECTION_HOT:Int = 0x1D425B;

	public function new()
	{
		super();
		textureMode = ThemeTextureMode.ATLAS;
		atlasBuildMode = DynamicTextureAtlasBuildMode.CPU;
		textureAtlasPadding = 2;
	}

	public override function buildTextureSkinSources():Array<ThemeSkinSource>
	{
		var result = super.buildTextureSkinSources();

		for (state in allStates())
		{
			var capturedState = state;
			result.push(new ThemeSkinSource(showcaseButtonEntry(state), function()
			{
				return createButtonSkin(capturedState);
			}));
			result.push(new ThemeSkinSource(showcaseFlatEntry(state), function()
			{
				return createFlatSelectionSkin(capturedState);
			}));
			result.push(new ThemeSkinSource(showcaseCheckEntry(state), function()
			{
				return createCheckIndicatorSkin(capturedState);
			}));
			result.push(new ThemeSkinSource(showcaseRadioEntry(state), function()
			{
				return createRadioIndicatorSkin(capturedState);
			}));
			result.push(new ThemeSkinSource(showcaseScrollThumbEntry(state), function()
			{
				return createScrollThumbSkin(capturedState);
			}));
			result.push(new ThemeSkinSource(showcaseTabEntry(state), function()
			{
				return createTabSkin(capturedState);
			}));
			result.push(new ThemeSkinSource(showcasePickerFieldEntry(state), function()
			{
				return createPickerFieldSkin(capturedState);
			}));
			result.push(new ThemeSkinSource(showcasePickerItemEntry(state), function()
			{
				return createPickerItemSkin(capturedState);
			}));
			result.push(new ThemeSkinSource(showcaseSliderThumbEntry(state), function()
			{
				return createSliderThumbSkin(capturedState);
			}));
		}

		result.push(new ThemeSkinSource(showcaseScrollTrackEntry(), function()
		{
			return createScrollTrackSkin();
		}));
		result.push(new ThemeSkinSource(showcaseScrollContainerEntry(), function()
		{
			return createScrollContainerSkin();
		}));
		result.push(new ThemeSkinSource(showcaseProgressTrackEntry(), function()
		{
			return createProgressTrackSkin();
		}));
		result.push(new ThemeSkinSource(showcaseProgressFillEntry(), function()
		{
			return createProgressFillSkin();
		}));
		result.push(new ThemeSkinSource(showcaseSliderTrackEntry(), function()
		{
			return createSliderTrackSkin();
		}));
		result.push(new ThemeSkinSource(showcaseSliderFillEntry(), function()
		{
			return createSliderFillSkin();
		}));

		return result;
	}

	public override function styleButton(button:Button):Void
	{
		button.textFormat = createUITextFormat(13.0, COLOR_TEXT, Align.CENTER, Align.CENTER);
		button.padding.copyFrom(new Padding(14.0, 14.0, 9.0, 9.0));
		button.gap = 8.0;
		button.minWidth = BUTTON_WIDTH;
		button.minHeight = BUTTON_HEIGHT;
		button.alphaWhenDisabled = 0.45;
		button.scaleWhenDown = 0.985;
		button.scaleWhenOver = 1.0;
		button.skinFactory = function(state)
		{
			return createThemedShowcaseButtonSkin(state);
		};
	}

	public override function styleLabel(label:Label):Void
	{
		label.textFormat = createUITextFormat(13.0, COLOR_TEXT, Align.LEFT, Align.CENTER);
		label.autoSize = TextFieldAutoSize.LEFT;
	}

	public override function styleListItemOverlay(overlay:gx.display.Image, state:ControlState):Void
	{
		if (overlay == null) return;
		var disabled = state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED;
		var selected = ControlState.isSelected(state);
		var hovered = state == ControlState.OVER || state == ControlState.SELECTED_OVER;
		var down = state == ControlState.DOWN || state == ControlState.SELECTED_DOWN;

		if (disabled)
		{
			overlay.color = COLOR_SURFACE_DEEP;
			overlay.alpha = 0.18;
		}
		else if (selected)
		{
			overlay.color = COLOR_ACCENT;
			overlay.alpha = down ? 0.30 : (hovered ? 0.24 : 0.20);
		}
		else if (down)
		{
			overlay.color = COLOR_ACCENT_ALT;
			overlay.alpha = 0.18;
		}
		else if (hovered)
		{
			overlay.color = COLOR_ACCENT_ALT;
			overlay.alpha = 0.12;
		}
		else
		{
			overlay.alpha = 0.0;
		}
	}

	public override function styleCheckBox(checkBox:CheckBox):Void
	{
		styleButton(checkBox);
		checkBox.contentAlign = Align.LEFT;
		checkBox.minWidth = 160.0;
		checkBox.minHeight = 30.0;
		checkBox.padding.copyFrom(new Padding(8.0, 12.0, 8.0, 8.0));
		checkBox.gap = 10.0;
		checkBox.skinFactory = function(state)
		{
			return createThemedShowcaseFlatSkin(state);
		};
		checkBox.indicatorFactory = function(state)
		{
			return createThemedShowcaseCheckIndicator(state);
		};
	}

	public override function styleRadioButton(radioButton:RadioButton):Void
	{
		styleCheckBox(radioButton);
		radioButton.indicatorFactory = function(state)
		{
			return createThemedShowcaseRadioIndicator(state);
		};
	}

	public override function styleScrollBar(scrollBar:ScrollBar):Void
	{
		scrollBar.thickness = 14.0;
		scrollBar.minLength = 120.0;
		scrollBar.minThumbSize = 28.0;
		scrollBar.trackSkinFactory = function()
		{
			return createThemedShowcaseScrollTrackSkin();
		};
		scrollBar.thumbSkinStateFactory = function(state)
		{
			return createThemedShowcaseScrollThumbSkin(state);
		};
	}

	public override function styleScrollContainer(scrollContainer:ScrollContainer):Void
	{
		scrollContainer.backgroundSkinFactory = function()
		{
			return createThemedShowcaseScrollContainerSkin();
		};
	}

	public override function styleList(list:List<Dynamic>):Void
	{
		styleScrollContainer(list);
		list.itemHeight = 34.0;
		list.gap = 2.0;
		list.minWidth = 180.0;
		list.itemRendererFactory = function()
		{
			var item = new ListItemRenderer<Dynamic>();
			item.textFormat = createUITextFormat(13.0, COLOR_TEXT, Align.LEFT, Align.CENTER);
			item.padding.copyFrom(new Padding(10.0, 10.0, 8.0, 8.0));
			item.gap = 8.0;
			item.minHeight = 34.0;
			item.contentAlign = Align.LEFT;
			item.scaleWhenDown = 1.0;
			item.scaleWhenOver = 1.0;
			item.alphaWhenDisabled = 0.5;
			item.skinFactory = function(state)
			{
				return createThemedShowcasePickerItemSkin(state);
			};
			return item;
		};
	}

	public override function styleDropDown(dropDown:DropDown<Dynamic>):Void
	{
		dropDown.prompt = "Select";
		dropDown.maxVisibleItems = 6;
		dropDown.button.icon = null;
		dropDown.button.textFormat = createUITextFormat(13.0, COLOR_TEXT, Align.LEFT, Align.CENTER);
		dropDown.button.padding.copyFrom(new Padding(10.0, 32.0, 8.0, 8.0));
		dropDown.button.gap = 0.0;
		dropDown.button.minWidth = 180.0;
		dropDown.button.minHeight = 36.0;
		dropDown.button.contentAlign = Align.LEFT;
		dropDown.button.iconPosition = Align.RIGHT;
		dropDown.button.scaleWhenDown = 1.0;
		dropDown.button.scaleWhenOver = 1.0;
		dropDown.button.skinFactory = function(state)
		{
			return createThemedShowcasePickerFieldSkin(state);
		};
	}

	public override function styleTabBar(tabBar:TabBar<Dynamic>):Void
	{
		tabBar.gap = 6.0;
		tabBar.buttonFactory = function()
		{
			var button = new Button("", false);
			button.toggle = true;
			button.textFormat = createUITextFormat(13.0, COLOR_TEXT, Align.CENTER, Align.CENTER);
			button.minHeight = 34.0;
			button.minWidth = 92.0;
			button.skinFactory = function(state)
			{
				return createThemedShowcaseTabSkin(state);
			};
			return button;
		};
	}

	public override function styleProgressBar(progressBar:ProgressBar):Void
	{
		progressBar.thickness = 16.0;
		progressBar.minLength = 120.0;
		progressBar.trackSkinFactory = function()
		{
			return createThemedShowcaseProgressTrackSkin();
		};
		progressBar.fillSkinFactory = function()
		{
			return createThemedShowcaseProgressFillSkin();
		};
	}

	public override function styleSlider(slider:Slider):Void
	{
		slider.thickness = 8.0;
		slider.thumbSize = 18.0;
		slider.minLength = 160.0;
		slider.trackSkinFactory = function()
		{
			return createThemedShowcaseSliderTrackSkin();
		};
		slider.fillSkinFactory = function()
		{
			return createThemedShowcaseSliderFillSkin();
		};
		slider.thumbSkinStateFactory = function(state)
		{
			return createThemedShowcaseSliderThumbSkin(state);
		};
	}

	private function createThemedShowcaseButtonSkin(state:ControlState):DisplayObject
	{
		return createStretchSkin(
			showcaseButtonEntry(state),
			function()
			{
				return createButtonSkin(state);
			},
			new Rectangle(10.0, 10.0, 80.0, 16.0),
			BUTTON_WIDTH,
			BUTTON_HEIGHT
		);
	}

	private function createThemedShowcaseFlatSkin(state:ControlState):DisplayObject
	{
		return createStretchSkin(
			showcaseFlatEntry(state),
			function()
			{
				return createFlatSelectionSkin(state);
			},
			new Rectangle(9.0, 9.0, 142.0, 12.0),
			160.0,
			30.0
		);
	}

	private function createThemedShowcaseCheckIndicator(state:ControlState):DisplayObject
	{
		return createSquareSkin(
			showcaseCheckEntry(state),
			function()
			{
				return createCheckIndicatorSkin(state);
			},
			18.0
		);
	}

	private function createThemedShowcaseRadioIndicator(state:ControlState):DisplayObject
	{
		return createSquareSkin(
			showcaseRadioEntry(state),
			function()
			{
				return createRadioIndicatorSkin(state);
			},
			18.0
		);
	}

	private function createThemedShowcaseScrollTrackSkin():DisplayObject
	{
		return createStretchSkin(
			showcaseScrollTrackEntry(),
			function()
			{
				return createScrollTrackSkin();
			},
			new Rectangle(6.0, 6.0, 2.0, 108.0),
			14.0,
			120.0
		);
	}

	private function createThemedShowcaseScrollThumbSkin(state:ControlState):DisplayObject
	{
		return createStretchSkin(
			showcaseScrollThumbEntry(state),
			function()
			{
				return createScrollThumbSkin(state);
			},
			new Rectangle(6.0, 6.0, 2.0, 28.0),
			14.0,
			40.0
		);
	}

	private function createThemedShowcaseScrollContainerSkin():DisplayObject
	{
		return createStretchSkin(
			showcaseScrollContainerEntry(),
			function()
			{
				return createScrollContainerSkin();
			},
			new Rectangle(12.0, 12.0, 136.0, 96.0),
			160.0,
			120.0
		);
	}

	private function createThemedShowcaseTabSkin(state:ControlState):DisplayObject
	{
		return createStretchSkin(
			showcaseTabEntry(state),
			function()
			{
				return createTabSkin(state);
			},
			new Rectangle(10.0, 10.0, 72.0, 14.0),
			92.0,
			34.0
		);
	}

	private function createThemedShowcasePickerFieldSkin(state:ControlState):DisplayObject
	{
		return createStretchSkin(
			showcasePickerFieldEntry(state),
			function()
			{
				return createPickerFieldSkin(state);
			},
			new Rectangle(1.0, 1.0, 150.0, 34.0),
			180.0,
			36.0
		);
	}

	private function createThemedShowcasePickerItemSkin(state:ControlState):DisplayObject
	{
		return createStretchSkin(
			showcasePickerItemEntry(state),
			function()
			{
				return createPickerItemSkin(state);
			},
			new Rectangle(4.0, 1.0, 175.0, 32.0),
			180.0,
			34.0
		);
	}

	private function createThemedShowcaseProgressTrackSkin():DisplayObject
	{
		return createStretchSkin(
			showcaseProgressTrackEntry(),
			function()
			{
				return createProgressTrackSkin();
			},
			new Rectangle(8.0, 7.0, 104.0, 2.0),
			120.0,
			16.0
		);
	}

	private function createThemedShowcaseProgressFillSkin():DisplayObject
	{
		return createStretchSkin(
			showcaseProgressFillEntry(),
			function()
			{
				return createProgressFillSkin();
			},
			new Rectangle(8.0, 7.0, 56.0, 2.0),
			72.0,
			16.0
		);
	}

	private function createThemedShowcaseSliderTrackSkin():DisplayObject
	{
		return createStretchSkin(
			showcaseSliderTrackEntry(),
			function()
			{
				return createSliderTrackSkin();
			},
			new Rectangle(4.0, 3.0, 152.0, 2.0),
			160.0,
			8.0
		);
	}

	private function createThemedShowcaseSliderFillSkin():DisplayObject
	{
		return createStretchSkin(
			showcaseSliderFillEntry(),
			function()
			{
				return createSliderFillSkin();
			},
			new Rectangle(4.0, 3.0, 80.0, 2.0),
			88.0,
			8.0
		);
	}

	private function createThemedShowcaseSliderThumbSkin(state:ControlState):DisplayObject
	{
		return createSquareSkin(
			showcaseSliderThumbEntry(state),
			function()
			{
				return createSliderThumbSkin(state);
			},
			18.0
		);
	}

	private static function createButtonSkin(state:ControlState):RoundRectSkin
	{
		var selected = ControlState.isSelected(state);
		var disabled = state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED;
		var hovered = state == ControlState.OVER || state == ControlState.SELECTED_OVER;
		var down = state == ControlState.DOWN || state == ControlState.SELECTED_DOWN;
		var fill = disabled
			? COLOR_SURFACE
			: (selected ? (down ? 0x20496B : 0x183D5C) : (down ? 0x173852 : (hovered ? 0x142D45 : 0x102234)));
		var skin = new RoundRectSkin(BUTTON_WIDTH, BUTTON_HEIGHT, fill, disabled ? 0.64 : 1.0, BUTTON_RADIUS);
		skin.borderColor = selected ? COLOR_ACCENT : (hovered || down ? 0x61A7D8 : 0x345B79);
		skin.borderThickness = 1.0;
		skin.borderAlpha = selected ? 1.0 : 0.92;
		return skin;
	}

	private static function createFlatSelectionSkin(state:ControlState):RoundRectSkin
	{
		var skin = new RoundRectSkin(160.0, 30.0, COLOR_SELECTION, 0.0, 9.0);
		if (state == ControlState.OVER || state == ControlState.SELECTED_OVER)
		{
			skin.fillAlpha = 0.24;
		}
		else if (state == ControlState.DOWN || state == ControlState.SELECTED_DOWN)
		{
			skin.fillAlpha = 0.34;
		}
		else if (state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED)
		{
			skin.fillAlpha = 0.08;
		}
		return skin;
	}

	private static function createCheckIndicatorSkin(state:ControlState):CheckIndicatorSkin
	{
		return new CheckIndicatorSkin(
			ControlState.isSelected(state),
			state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED,
			COLOR_ACCENT,
			COLOR_SURFACE_ALT,
			COLOR_BORDER
		);
	}

	private static function createRadioIndicatorSkin(state:ControlState):RadioIndicatorSkin
	{
		return new RadioIndicatorSkin(
			ControlState.isSelected(state),
			state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED,
			COLOR_ACCENT_ALT,
			COLOR_SURFACE_ALT,
			COLOR_BORDER
		);
	}

	private static function createScrollTrackSkin():RoundRectSkin
	{
		var skin = new RoundRectSkin(14.0, 120.0, COLOR_SURFACE_DEEP, 0.98, 7.0);
		skin.borderColor = COLOR_BORDER;
		skin.borderThickness = 1.0;
		skin.borderAlpha = 0.9;
		return skin;
	}

	private static function createScrollThumbSkin(state:ControlState):RoundRectSkin
	{
		var hovered = state == ControlState.OVER || state == ControlState.SELECTED_OVER;
		var down = state == ControlState.DOWN || state == ControlState.SELECTED_DOWN;
		var fill = down ? 0x74E9FF : (hovered ? 0x315F84 : 0x1D3A52);
		var skin = new RoundRectSkin(14.0, 40.0, fill, 1.0, 7.0);
		skin.borderColor = down ? COLOR_ACCENT_ALT : COLOR_ACCENT;
		skin.borderThickness = 1.0;
		skin.borderAlpha = 0.95;
		return skin;
	}

	private static function createScrollContainerSkin():RoundRectSkin
	{
		var skin = new RoundRectSkin(160.0, 120.0, COLOR_SURFACE, 0.98, 12.0);
		skin.borderColor = COLOR_BORDER;
		skin.borderThickness = 1.0;
		skin.borderAlpha = 1.0;
		return skin;
	}

	private static function createTabSkin(state:ControlState):RoundRectSkin
	{
		var selected = ControlState.isSelected(state);
		var hovered = state == ControlState.OVER || state == ControlState.SELECTED_OVER;
		var down = state == ControlState.DOWN || state == ControlState.SELECTED_DOWN;
		var fill = selected ? 0x1C405F : (down ? 0x173349 : (hovered ? 0x13283C : 0x0F1D2D));
		var skin = new RoundRectSkin(92.0, 34.0, fill, 1.0, 10.0);
		skin.borderColor = selected ? COLOR_ACCENT : 0x355C79;
		skin.borderThickness = 1.0;
		skin.borderAlpha = 1.0;
		return skin;
	}

	private static function createPickerFieldSkin(state:ControlState):PickerFieldSkin
	{
		var disabled = state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED;
		var hovered = state == ControlState.OVER || state == ControlState.SELECTED_OVER;
		var down = state == ControlState.DOWN || state == ControlState.SELECTED_DOWN;
		var fill = disabled ? COLOR_SURFACE : (down ? 0x132D42 : (hovered ? 0x142537 : COLOR_SURFACE_ALT));
		var gutter = disabled ? COLOR_SURFACE_DEEP : (down ? 0x1A3549 : 0x102133);
		var border = disabled ? COLOR_BORDER : (hovered || down ? COLOR_ACCENT : 0x2D4E69);
		return new PickerFieldSkin(180.0, 36.0, fill, disabled ? 0.66 : 1.0, border, disabled ? 0.68 : 1.0, gutter, 1.0, border, 0.95, 30.0, 1.0,
			0xD9FBFF, disabled ? 0.55 : 0.92);
	}

	private static function createPickerItemSkin(state:ControlState):PickerItemSkin
	{
		var selected = ControlState.isSelected(state);
		var disabled = state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED;
		var hovered = state == ControlState.OVER || state == ControlState.SELECTED_OVER;
		var down = state == ControlState.DOWN || state == ControlState.SELECTED_DOWN;
		var fill = disabled
			? COLOR_SURFACE
			: (selected ? (down ? COLOR_SELECTION_HOT : COLOR_SELECTION) : (down ? COLOR_SURFACE_HOT : (hovered ? COLOR_SURFACE_RAISED : COLOR_SURFACE_ALT)));
		var border = disabled ? COLOR_SURFACE_RAISED : (selected ? COLOR_ACCENT : COLOR_BORDER);
		var accentAlpha = selected ? 1.0 : (hovered ? 0.42 : 0.0);
		return new PickerItemSkin(180.0, 34.0, fill, disabled ? 0.7 : 1.0, border, disabled ? 0.4 : 0.82, COLOR_ACCENT, accentAlpha, 3.0);
	}

	private static function createProgressTrackSkin():RoundRectSkin
	{
		var skin = new RoundRectSkin(120.0, 16.0, 0x08131F, 1.0, 8.0);
		skin.borderColor = COLOR_BORDER;
		skin.borderThickness = 1.0;
		skin.borderAlpha = 1.0;
		return skin;
	}

	private static function createProgressFillSkin():RoundRectSkin
	{
		var skin = new RoundRectSkin(72.0, 16.0, COLOR_ACCENT, 1.0, 8.0);
		skin.borderColor = COLOR_ACCENT_ALT;
		skin.borderThickness = 1.0;
		skin.borderAlpha = 0.78;
		return skin;
	}

	private static function createSliderTrackSkin():RoundRectSkin
	{
		var skin = new RoundRectSkin(160.0, 8.0, 0x08131F, 1.0, 4.0);
		skin.borderColor = COLOR_BORDER;
		skin.borderThickness = 1.0;
		skin.borderAlpha = 1.0;
		return skin;
	}

	private static function createSliderFillSkin():RoundRectSkin
	{
		var skin = new RoundRectSkin(88.0, 8.0, COLOR_ACCENT, 1.0, 4.0);
		skin.borderColor = COLOR_ACCENT_ALT;
		skin.borderThickness = 1.0;
		skin.borderAlpha = 0.72;
		return skin;
	}

	private static function createSliderThumbSkin(state:ControlState):RoundRectSkin
	{
		var disabled = state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED;
		var hovered = state == ControlState.OVER || state == ControlState.SELECTED_OVER;
		var down = state == ControlState.DOWN || state == ControlState.SELECTED_DOWN;
		var fill = disabled ? COLOR_SURFACE : (down ? 0xD8FEFF : (hovered ? 0xA8FFF2 : 0xEAFBFF));
		var border = disabled ? COLOR_BORDER : (down ? COLOR_ACCENT_ALT : COLOR_ACCENT);
		var skin = new RoundRectSkin(18.0, 18.0, fill, disabled ? 0.72 : 1.0, 9.0);
		skin.borderColor = border;
		skin.borderThickness = 1.0;
		skin.borderAlpha = 1.0;
		return skin;
	}

	private static inline function showcaseButtonEntry(state:ControlState):String
	{
		return "showcase/button/" + stateKey(state);
	}

	private static inline function showcaseFlatEntry(state:ControlState):String
	{
		return "showcase/flat-selection/" + stateKey(state);
	}

	private static inline function showcaseCheckEntry(state:ControlState):String
	{
		return "showcase/check-indicator/" + stateKey(state);
	}

	private static inline function showcaseRadioEntry(state:ControlState):String
	{
		return "showcase/radio-indicator/" + stateKey(state);
	}

	private static inline function showcaseScrollTrackEntry():String
	{
		return "showcase/scroll-track";
	}

	private static inline function showcaseScrollThumbEntry(state:ControlState):String
	{
		return "showcase/scroll-thumb/" + stateKey(state);
	}

	private static inline function showcaseScrollContainerEntry():String
	{
		return "showcase/scroll-container";
	}

	private static inline function showcaseTabEntry(state:ControlState):String
	{
		return "showcase/tab/" + stateKey(state);
	}

	private static inline function showcasePickerFieldEntry(state:ControlState):String
	{
		return "showcase/picker-field/" + stateKey(state);
	}

	private static inline function showcasePickerItemEntry(state:ControlState):String
	{
		return "showcase/picker-item/" + stateKey(state);
	}

	private static inline function showcaseProgressTrackEntry():String
	{
		return "showcase/progress-track";
	}

	private static inline function showcaseProgressFillEntry():String
	{
		return "showcase/progress-fill";
	}

	private static inline function showcaseSliderTrackEntry():String
	{
		return "showcase/slider-track";
	}

	private static inline function showcaseSliderFillEntry():String
	{
		return "showcase/slider-fill";
	}

	private static inline function showcaseSliderThumbEntry(state:ControlState):String
	{
		return "showcase/slider-thumb/" + stateKey(state);
	}

	private static inline function createUITextFormat(size:Float, color:Int, horizontalAlign:String, verticalAlign:String):TextFormat
	{
		return new TextFormat(UI_FONT, size, color, horizontalAlign, verticalAlign);
	}

	private static function allStates():Array<ControlState>
	{
		return [
			ControlState.UP,
			ControlState.OVER,
			ControlState.DOWN,
			ControlState.DISABLED,
			ControlState.SELECTED_UP,
			ControlState.SELECTED_OVER,
			ControlState.SELECTED_DOWN,
			ControlState.SELECTED_DISABLED
		];
	}

	private static inline function stateKey(state:ControlState):String
	{
		return switch (state)
		{
			case UP: "up";
			case OVER: "over";
			case DOWN: "down";
			case DISABLED: "disabled";
			case SELECTED_UP: "selected-up";
			case SELECTED_OVER: "selected-over";
			case SELECTED_DOWN: "selected-down";
			case SELECTED_DISABLED: "selected-disabled";
			case _: Std.string(state);
		}
	}
}
