package gx.ui;

import gx.display.Canvas;
import gx.display.DisplayObject;
import gx.math.Rectangle;
import gx.text.RichTextFormat;
import gx.text.TextFormat;
import gx.ui._internal.CheckIndicatorSkin;
import gx.ui._internal.PickerFieldSkin;
import gx.ui._internal.PickerItemSkin;
import gx.ui._internal.RadioIndicatorSkin;
import gx.ui._internal.VirtualControlSkin;
import gx.utils.Align;
import gx.utils.Color;
import gx.utils.Padding;

/**
 * Built-in reference theme used when no custom theme is installed.
 */
class DefaultTheme extends Theme
{
	private static inline final BUTTON_HEIGHT:Float = 34.0;
	private static inline final BUTTON_RADIUS:Float = 7.0;
	private static inline final BUTTON_WIDTH:Float = 92.0;

	/** Primary surface color. */
	public static inline final COLOR_SURFACE:Int = 0xFFFFFF;
	/** Alternate surface color. */
	public static inline final COLOR_SURFACE_ALT:Int = 0xF8F9FA;
	/** Hover and active surface color. */
	public static inline final COLOR_SURFACE_HOT:Int = 0xE8F0FE;
	/** Primary accent color. */
	public static inline final COLOR_ACCENT:Int = 0x1A73E8;
	/** Secondary accent color. */
	public static inline final COLOR_ACCENT_ALT:Int = 0x185ABC;
	/** Main text color. */
	public static inline final COLOR_TEXT:Int = 0x202124;
	/** Muted text color. */
	public static inline final COLOR_MUTED:Int = 0x5F6368;
	/** Border color. */
	public static inline final COLOR_BORDER:Int = 0xDADCE0;
	/** Selected surface tint. */
	public static inline final COLOR_SELECTION:Int = 0xD2E3FC;
	/** Stronger selected surface tint. */
	public static inline final COLOR_SELECTION_HOT:Int = 0xC2DBFF;

	public function new()
	{
		super();
		textureMode = ThemeTextureMode.ATLAS;
	}

	public override function buildTextureSkinSources():Array<ThemeSkinSource>
	{
		var result = super.buildTextureSkinSources();

		for (state in allStates())
		{
			var capturedState = state;
			result.push(new ThemeSkinSource(buttonEntry(state), function()
			{
				return createButtonSkin(capturedState, BUTTON_RADIUS);
			}));
			result.push(new ThemeSkinSource(flatSelectionEntry(state), function()
			{
				return createFlatSelectionSkin(capturedState);
			}));
			result.push(new ThemeSkinSource(tabEntry(state), function()
			{
				return createTabSkin(capturedState);
			}));
			result.push(new ThemeSkinSource(pickerFieldEntry(state), function()
			{
				return createPickerFieldSkin(capturedState);
			}));
			result.push(new ThemeSkinSource(textInputEntry(state), function()
			{
				return createTextInputSkin(capturedState);
			}));
			result.push(new ThemeSkinSource(textAreaEntry(state), function()
			{
				return createTextAreaSkin(capturedState);
			}));
			result.push(new ThemeSkinSource(pickerItemEntry(state), function()
			{
				return createPickerItemSkin(capturedState);
			}));
			result.push(new ThemeSkinSource(scrollThumbEntry(state), function()
			{
				return createScrollThumbSkin(capturedState);
			}));
			result.push(new ThemeSkinSource(checkIndicatorEntry(state), function()
			{
				return createCheckIndicatorSkin(capturedState);
			}));
			result.push(new ThemeSkinSource(radioIndicatorEntry(state), function()
			{
				return createRadioIndicatorSkin(capturedState);
			}));
			result.push(new ThemeSkinSource(sliderThumbEntry(state), function()
			{
				return createSliderThumbSkin(capturedState);
			}));
		}

		result.push(new ThemeSkinSource(progressTrackEntry(), function()
		{
			return createProgressTrackSkin();
		}));
		result.push(new ThemeSkinSource(progressFillEntry(), function()
		{
			return createProgressFillSkin();
		}));
		result.push(new ThemeSkinSource(scrollTrackEntry(), function()
		{
			return createScrollTrackSkin();
		}));
		result.push(new ThemeSkinSource(sliderTrackEntry(), function()
		{
			return createSliderTrackSkin();
		}));
		result.push(new ThemeSkinSource(sliderFillEntry(), function()
		{
			return createSliderFillSkin();
		}));
		result.push(new ThemeSkinSource(scrollContainerEntry(), function()
		{
			return createScrollContainerSkin();
		}));

		return result;
	}

	public override function styleButton(button:Button):Void
	{
		button.textFormat = createTextFormat(13.0, Align.CENTER, Align.CENTER);
		button.padding.copyFrom(new Padding(12.0, 12.0, 8.0, 8.0));
		button.gap = 8.0;
		button.minWidth = BUTTON_WIDTH;
		button.minHeight = BUTTON_HEIGHT;
		button.contentAlign = Align.CENTER;
		button.iconPosition = Align.LEFT;
		button.alphaWhenDisabled = 0.6;
		button.scaleWhenDown = 1.0;
		button.scaleWhenOver = 1.0;
		button.skinFactory = function(state)
		{
			return createThemedButtonSkin(state, BUTTON_RADIUS);
		};
	}

	public override function styleLabel(label:Label):Void
	{
		label.textFormat = createTextFormat(13.0, Align.LEFT, Align.CENTER);
		label.autoSize = gx.text.TextFieldAutoSize.LEFT;
	}

	public override function styleTextInput(textInput:TextInput):Void
	{
		textInput.textFormat = createRichTextFormat(15, Align.LEFT);
		textInput.padding.copyFrom(new Padding(10.0, 10.0, 6.0, 6.0));
		textInput.minWidth = 160.0;
		textInput.minHeight = 36.0;
		textInput.textAlign = Align.LEFT;
		textInput.verticalAlign = Align.CENTER;
		textInput.alphaWhenDisabled = 0.62;
		textInput.skinFactory = function(state)
		{
			return createThemedTextInputSkin(state);
		};
	}

	public override function styleTextArea(textArea:TextArea):Void
	{
		textArea.textFormat = createRichTextFormat(15, Align.LEFT);
		textArea.padding.copyFrom(new Padding(10.0, 10.0, 8.0, 8.0));
		textArea.minWidth = 180.0;
		textArea.minHeight = 96.0;
		textArea.textAlign = Align.LEFT;
		textArea.alphaWhenDisabled = 0.62;
		textArea.scrollBarGap = 8.0;
		styleScrollBar(textArea.verticalScrollBar);
		textArea.verticalScrollBar.thickness = 12.0;
		textArea.verticalScrollBar.minLength = 64.0;
		textArea.verticalScrollBar.minThumbSize = 24.0;
		textArea.skinFactory = function(state)
		{
			return createThemedTextAreaSkin(state);
		};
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
			overlay.color = COLOR_TEXT;
			overlay.alpha = 0.08;
		}
		else if (selected)
		{
			overlay.color = COLOR_ACCENT;
			overlay.alpha = down ? 0.22 : (hovered ? 0.16 : 0.12);
		}
		else if (down)
		{
			overlay.color = COLOR_ACCENT;
			overlay.alpha = 0.12;
		}
		else if (hovered)
		{
			overlay.color = COLOR_ACCENT;
			overlay.alpha = 0.07;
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
		checkBox.minWidth = 140.0;
		checkBox.minHeight = 28.0;
		checkBox.padding.copyFrom(new Padding(6.0, 10.0, 6.0, 6.0));
		checkBox.gap = 10.0;
		checkBox.skinFactory = function(state)
		{
			return createThemedFlatSelectionSkin(state);
		};
		checkBox.indicatorFactory = function(state)
		{
			return createThemedCheckIndicatorSkin(state);
		};
	}

	public override function styleRadioButton(radioButton:RadioButton):Void
	{
		styleCheckBox(radioButton);
		radioButton.indicatorFactory = function(state)
		{
			return createThemedRadioIndicatorSkin(state);
		};
	}

	public override function styleProgressBar(progressBar:ProgressBar):Void
	{
		progressBar.thickness = 16.0;
		progressBar.minLength = 120.0;
		progressBar.trackSkinFactory = function()
		{
			return createThemedProgressTrackSkin();
		};
		progressBar.fillSkinFactory = function()
		{
			return createThemedProgressFillSkin();
		};
	}

	public override function styleSlider(slider:Slider):Void
	{
		slider.thickness = 6.0;
		slider.thumbSize = 20.0;
		slider.minLength = 160.0;
		slider.trackSkinFactory = function()
		{
			return createThemedSliderTrackSkin();
		};
		slider.fillSkinFactory = function()
		{
			return createThemedSliderFillSkin();
		};
		slider.thumbSkinStateFactory = function(state)
		{
			return createThemedSliderThumbSkin(state);
		};
	}

	public override function styleScrollBar(scrollBar:ScrollBar):Void
	{
		scrollBar.thickness = 14.0;
		scrollBar.minLength = 120.0;
		scrollBar.minThumbSize = 28.0;
		scrollBar.trackSkinFactory = function()
		{
			return createThemedScrollTrackSkin();
		};
		scrollBar.thumbSkinStateFactory = function(state)
		{
			return createThemedScrollThumbSkin(state);
		};
	}

	public override function styleScrollContainer(scrollContainer:ScrollContainer):Void
	{
		scrollContainer.backgroundSkinFactory = function()
		{
			return createThemedScrollContainerSkin();
		};
	}

	public override function styleList(list:List<Dynamic>):Void
	{
		styleScrollContainer(list);
		list.itemHeight = 34.0;
		list.gap = 1.0;
		list.minWidth = 180.0;
		list.itemRendererFactory = function()
		{
			return new ListItemRenderer<Dynamic>();
		};
	}

	public override function styleListItem(item:ListItemRenderer<Dynamic>):Void
	{
		item.textFormat = createTextFormat(13.0, Align.LEFT, Align.CENTER);
		item.padding.copyFrom(new Padding(10.0, 10.0, 8.0, 8.0));
		item.gap = 8.0;
		item.minWidth = 0.0;
		item.minHeight = 34.0;
		item.contentAlign = Align.LEFT;
		item.iconPosition = Align.LEFT;
		item.scaleWhenDown = 1.0;
		item.scaleWhenOver = 1.0;
		item.alphaWhenDisabled = 0.65;
		item.skinFactory = function(state)
		{
			return createThemedPickerItemSkin(state);
		};
	}

	public override function styleDropDown(dropDown:DropDown<Dynamic>):Void
	{
		dropDown.prompt = "Select...";
		dropDown.maxVisibleItems = 6;
		dropDown.button.icon = null;
		dropDown.button.textFormat = createTextFormat(13.0, Align.LEFT, Align.CENTER);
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
			return createThemedPickerFieldSkin(state);
		};
	}

	public override function styleTabBar(tabBar:TabBar<Dynamic>):Void
	{
		tabBar.gap = 6.0;
		tabBar.buttonFactory = function()
		{
			var button = new Button("", false);
			button.toggle = true;
			button.textFormat = createTextFormat(13.0, Align.CENTER, Align.CENTER);
			button.minHeight = 34.0;
			button.minWidth = 84.0;
			button.scaleWhenDown = 1.0;
			button.scaleWhenOver = 1.0;
			button.skinFactory = function(state)
			{
				return createThemedTabSkin(state);
			};
			return button;
		};
	}

	public override function styleVirtualButton(button:VirtualButton):Void
	{
		button.alphaWhenDisabled = 0.4;
		button.skinFactory = function(state)
		{
			var down = state == ControlState.DOWN || state == ControlState.SELECTED_DOWN;
			return VirtualControlSkin.disc(VirtualButton.DEFAULT_SIZE, down ? COLOR_ACCENT : COLOR_TEXT, down ? 0.55 : 0.3, COLOR_SURFACE,
				down ? 0.9 : 0.55);
		};
	}

	public override function styleVirtualDPad(dpad:VirtualDPad):Void
	{
		dpad.alphaWhenDisabled = 0.4;
		dpad.skinFactory = function(direction)
		{
			return VirtualControlSkin.dpadSkin(VirtualDPad.DEFAULT_SIZE, direction, COLOR_TEXT, 0.3, COLOR_SURFACE, 0.55, COLOR_SURFACE, COLOR_ACCENT);
		};
	}

	public override function styleVirtualStick(stick:VirtualStick):Void
	{
		stick.alphaWhenDisabled = 0.4;
		stick.knobSize = 64.0;
		stick.baseSkinFactory = function()
		{
			return VirtualControlSkin.disc(VirtualStick.DEFAULT_SIZE, COLOR_TEXT, 0.25, COLOR_SURFACE, 0.5);
		};
		stick.knobSkinFactory = function(state)
		{
			var down = state == ControlState.DOWN || state == ControlState.SELECTED_DOWN;
			return VirtualControlSkin.disc(64.0, down ? COLOR_ACCENT : COLOR_SURFACE, down ? 0.75 : 0.6, COLOR_SURFACE, 0.9);
		};
	}

	private function createThemedButtonSkin(state:ControlState, radius:Float = BUTTON_RADIUS):DisplayObject
	{
		if (radius == BUTTON_RADIUS)
		{
			return createStretchSkin(
				buttonEntry(state),
				function()
				{
					return createButtonSkin(state, radius);
				},
				new Rectangle(7.0, 7.0, 78.0, 20.0),
				BUTTON_WIDTH,
				BUTTON_HEIGHT
			);
		}
		return createButtonSkin(state, radius);
	}

	private function createThemedCheckIndicatorSkin(state:ControlState):DisplayObject
	{
		return createSquareSkin(
			checkIndicatorEntry(state),
			function()
			{
				return createCheckIndicatorSkin(state);
			},
			18.0
		);
	}

	private function createThemedFlatSelectionSkin(state:ControlState):DisplayObject
	{
		return createStretchSkin(
			flatSelectionEntry(state),
			function()
			{
				return createFlatSelectionSkin(state);
			},
			new Rectangle(8.0, 8.0, 124.0, 12.0),
			140.0,
			28.0
		);
	}

	private function createThemedPickerFieldSkin(state:ControlState):DisplayObject
	{
		return createStretchSkin(
			pickerFieldEntry(state),
			function()
			{
				return createPickerFieldSkin(state);
			},
			new Rectangle(1.0, 1.0, 150.0, 34.0),
			180.0,
			36.0
		);
	}

	private function createThemedTextInputSkin(state:ControlState):DisplayObject
	{
		return createStretchSkin(
			textInputEntry(state),
			function()
			{
				return createTextInputSkin(state);
			},
			new Rectangle(6.0, 6.0, 148.0, 24.0),
			160.0,
			36.0
		);
	}

	private function createThemedTextAreaSkin(state:ControlState):DisplayObject
	{
		return createStretchSkin(
			textAreaEntry(state),
			function()
			{
				return createTextAreaSkin(state);
			},
			new Rectangle(6.0, 6.0, 168.0, 84.0),
			180.0,
			96.0
		);
	}

	private function createThemedPickerItemSkin(state:ControlState):DisplayObject
	{
		return createStretchSkin(
			pickerItemEntry(state),
			function()
			{
				return createPickerItemSkin(state);
			},
			new Rectangle(4.0, 1.0, 175.0, 32.0),
			180.0,
			34.0
		);
	}

	private function createThemedRadioIndicatorSkin(state:ControlState):DisplayObject
	{
		return createSquareSkin(
			radioIndicatorEntry(state),
			function()
			{
				return createRadioIndicatorSkin(state);
			},
			18.0
		);
	}

	private function createThemedProgressTrackSkin():DisplayObject
	{
		return createStretchSkin(
			progressTrackEntry(),
			function()
			{
				return createProgressTrackSkin();
			},
			new Rectangle(8.0, 7.0, 104.0, 2.0),
			120.0,
			16.0
		);
	}

	private function createThemedProgressFillSkin():DisplayObject
	{
		return createStretchSkin(
			progressFillEntry(),
			function()
			{
				return createProgressFillSkin();
			},
			new Rectangle(8.0, 7.0, 56.0, 2.0),
			72.0,
			16.0
		);
	}

	private function createThemedScrollContainerSkin():DisplayObject
	{
		return createStretchSkin(
			scrollContainerEntry(),
			function()
			{
				return createScrollContainerSkin();
			},
			new Rectangle(10.0, 10.0, 140.0, 100.0),
			160.0,
			120.0
		);
	}

	private function createThemedScrollThumbSkin(state:ControlState):DisplayObject
	{
		return createStretchSkin(
			scrollThumbEntry(state),
			function()
			{
				return createScrollThumbSkin(state);
			},
			new Rectangle(6.0, 6.0, 2.0, 28.0),
			14.0,
			40.0
		);
	}

	private function createThemedScrollTrackSkin():DisplayObject
	{
		return createStretchSkin(
			scrollTrackEntry(),
			function()
			{
				return createScrollTrackSkin();
			},
			new Rectangle(6.0, 6.0, 2.0, 108.0),
			14.0,
			120.0
		);
	}

	private function createThemedSliderTrackSkin():DisplayObject
	{
		return createStretchSkin(
			sliderTrackEntry(),
			function()
			{
				return createSliderTrackSkin();
			},
			new Rectangle(3.0, 2.0, 154.0, 2.0),
			160.0,
			6.0
		);
	}

	private function createThemedSliderFillSkin():DisplayObject
	{
		return createStretchSkin(
			sliderFillEntry(),
			function()
			{
				return createSliderFillSkin();
			},
			new Rectangle(3.0, 2.0, 78.0, 2.0),
			84.0,
			6.0
		);
	}

	private function createThemedSliderThumbSkin(state:ControlState):DisplayObject
	{
		return createSquareSkin(
			sliderThumbEntry(state),
			function()
			{
				return createSliderThumbSkin(state);
			},
			20.0
		);
	}

	private function createThemedTabSkin(state:ControlState):DisplayObject
	{
		return createStretchSkin(
			tabEntry(state),
			function()
			{
				return createTabSkin(state);
			},
			new Rectangle(8.0, 8.0, 68.0, 18.0),
			84.0,
			34.0
		);
	}

	/** Utility skin factory for standard push buttons. */
	public static function createButtonSkin(state:ControlState, radius:Float = BUTTON_RADIUS):RoundRectSkin
	{
		var selected = ControlState.isSelected(state);
		var disabled = state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED;
		var hovered = state == ControlState.OVER || state == ControlState.SELECTED_OVER;
		var down = state == ControlState.DOWN || state == ControlState.SELECTED_DOWN;
		var fill = disabled
			? 0xF1F3F4
			: selected
				? (down ? COLOR_SELECTION_HOT : COLOR_SELECTION)
				: (down ? 0xE2ECFB : (hovered ? 0xF6F9FE : COLOR_SURFACE));
		var border = disabled ? COLOR_BORDER : (selected ? 0x8AB4F8 : (down ? 0xAECBFA : COLOR_BORDER));
		var skin = new RoundRectSkin(BUTTON_WIDTH, BUTTON_HEIGHT, fill, disabled ? 0.86 : 1.0, radius);
		skin.borderColor = border;
		skin.borderThickness = 1.0;
		skin.borderAlpha = disabled ? 0.75 : 1.0;
		return skin;
	}

	private static function createCheckIndicatorSkin(state:ControlState):CheckIndicatorSkin
	{
		return new CheckIndicatorSkin(
			ControlState.isSelected(state),
			state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED,
			COLOR_ACCENT,
			COLOR_SURFACE,
			COLOR_BORDER
		);
	}

	private static function createFlatSelectionSkin(state:ControlState):RoundRectSkin
	{
		var skin = new RoundRectSkin(140.0, 28.0, COLOR_SURFACE_HOT, 0.0, 8.0);
		if (state == ControlState.OVER || state == ControlState.SELECTED_OVER)
		{
			skin.fillAlpha = 0.22;
		}
		else if (state == ControlState.DOWN || state == ControlState.SELECTED_DOWN)
		{
			skin.fillAlpha = 0.32;
		}
		else if (state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED)
		{
			skin.fillAlpha = 0.1;
		}
		return skin;
	}

	private static function createTabSkin(state:ControlState):RoundRectSkin
	{
		var selected = ControlState.isSelected(state);
		var hovered = state == ControlState.OVER || state == ControlState.SELECTED_OVER;
		var down = state == ControlState.DOWN || state == ControlState.SELECTED_DOWN;
		var fill = selected ? (down ? COLOR_SELECTION_HOT : COLOR_SELECTION) : (down ? 0xEEF3FD : (hovered ? COLOR_SURFACE_ALT : COLOR_SURFACE));
		var skin = new RoundRectSkin(84.0, 34.0, fill, 1.0, 8.0);
		skin.borderColor = selected ? 0xAECBFA : COLOR_BORDER;
		skin.borderThickness = 1.0;
		skin.borderAlpha = 1.0;
		return skin;
	}

	private static function createPickerFieldSkin(state:ControlState):PickerFieldSkin
	{
		var disabled = state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED;
		var hovered = state == ControlState.OVER || state == ControlState.SELECTED_OVER;
		var down = state == ControlState.DOWN || state == ControlState.SELECTED_DOWN;
		var fill = disabled ? 0xF1F3F4 : (down ? 0xF1F6FF : (hovered ? 0xFBFCFE : COLOR_SURFACE));
		var gutter = disabled ? 0xECEFF1 : (down ? 0xE8F0FE : COLOR_SURFACE_ALT);
		var border = disabled ? COLOR_BORDER : (hovered || down ? 0xAECBFA : COLOR_BORDER);
		return new PickerFieldSkin(180.0, 36.0, fill, 1.0, border, disabled ? 0.78 : 1.0, gutter, 1.0, COLOR_BORDER, 1.0, 28.0, 1.0,
			disabled ? COLOR_MUTED : COLOR_MUTED, disabled ? 0.6 : 1.0);
	}

	private static function createTextInputSkin(state:ControlState):RoundRectSkin
	{
		var disabled = state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED;
		var focused = ControlState.isSelected(state);
		var hovered = state == ControlState.OVER || state == ControlState.SELECTED_OVER;
		var fill = disabled ? 0xF1F3F4 : (focused ? 0xFFFFFF : (hovered ? 0xFBFCFE : COLOR_SURFACE));
		var border = disabled ? COLOR_BORDER : (focused ? COLOR_ACCENT : (hovered ? 0xAECBFA : COLOR_BORDER));
		var skin = new RoundRectSkin(160.0, 36.0, fill, disabled ? 0.86 : 1.0, 6.0);
		skin.borderColor = border;
		skin.borderThickness = focused ? 1.5 : 1.0;
		skin.borderAlpha = disabled ? 0.7 : 1.0;
		return skin;
	}

	private static function createTextAreaSkin(state:ControlState):RoundRectSkin
	{
		var disabled = state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED;
		var focused = ControlState.isSelected(state);
		var hovered = state == ControlState.OVER || state == ControlState.SELECTED_OVER;
		var fill = disabled ? 0xF1F3F4 : (focused ? 0xFFFFFF : (hovered ? 0xFBFCFE : COLOR_SURFACE));
		var border = disabled ? COLOR_BORDER : (focused ? COLOR_ACCENT : (hovered ? 0xAECBFA : COLOR_BORDER));
		var skin = new RoundRectSkin(180.0, 96.0, fill, disabled ? 0.86 : 1.0, 6.0);
		skin.borderColor = border;
		skin.borderThickness = focused ? 1.5 : 1.0;
		skin.borderAlpha = disabled ? 0.7 : 1.0;
		return skin;
	}

	private static function createPickerItemSkin(state:ControlState):PickerItemSkin
	{
		var selected = ControlState.isSelected(state);
		var disabled = state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED;
		var hovered = state == ControlState.OVER || state == ControlState.SELECTED_OVER;
		var down = state == ControlState.DOWN || state == ControlState.SELECTED_DOWN;
		var fill = disabled ? 0xF8F9FA : (selected ? (down ? COLOR_SELECTION_HOT : COLOR_SELECTION) : (down ? 0xEEF3FD : (hovered ? COLOR_SURFACE_ALT : COLOR_SURFACE)));
		var border = disabled ? 0xEEF1F3 : (selected ? 0xAECBFA : COLOR_BORDER);
		var accentAlpha = selected ? 1.0 : 0.0;
		return new PickerItemSkin(180.0, 34.0, fill, disabled ? 0.82 : 1.0, border, disabled ? 0.6 : 1.0, COLOR_ACCENT, accentAlpha, 3.0);
	}

	private static function createRadioIndicatorSkin(state:ControlState):RadioIndicatorSkin
	{
		return new RadioIndicatorSkin(
			ControlState.isSelected(state),
			state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED,
			COLOR_ACCENT,
			COLOR_SURFACE,
			COLOR_BORDER
		);
	}

	private static function createScrollContainerSkin():RoundRectSkin
	{
		var skin = new RoundRectSkin(160.0, 120.0, COLOR_SURFACE, 1.0, 10.0);
		skin.borderColor = COLOR_BORDER;
		skin.borderThickness = 1.0;
		skin.borderAlpha = 1.0;
		return skin;
	}

	private static function createScrollThumbSkin(state:ControlState):RoundRectSkin
	{
		var disabled = state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED;
		var hovered = state == ControlState.OVER || state == ControlState.SELECTED_OVER;
		var down = state == ControlState.DOWN || state == ControlState.SELECTED_DOWN;
		var fill = disabled ? 0xE8EAED : (down ? 0xBBD3F8 : (hovered ? 0xD2E3FC : 0xDADCE0));
		var skin = new RoundRectSkin(14.0, 40.0, fill, 1.0, 7.0);
		skin.borderColor = disabled ? COLOR_BORDER : (down || hovered ? 0x8AB4F8 : 0xC6CCD2);
		skin.borderThickness = 1.0;
		skin.borderAlpha = disabled ? 0.55 : 1.0;
		return skin;
	}

	private static function createScrollTrackSkin():RoundRectSkin
	{
		var skin = new RoundRectSkin(14.0, 120.0, 0xF1F3F4, 1.0, 7.0);
		skin.borderColor = 0xE0E3E7;
		skin.borderThickness = 1.0;
		skin.borderAlpha = 1.0;
		return skin;
	}

	public static function createProgressTrackSkin():RoundRectSkin
	{
		var skin = new RoundRectSkin(120.0, 16.0, 0xF1F3F4, 1.0, 8.0);
		skin.borderColor = COLOR_BORDER;
		skin.borderThickness = 1.0;
		skin.borderAlpha = 1.0;
		return skin;
	}

	public static function createProgressFillSkin():RoundRectSkin
	{
		var skin = new RoundRectSkin(72.0, 16.0, COLOR_ACCENT, 1.0, 8.0);
		skin.borderColor = COLOR_ACCENT_ALT;
		skin.borderThickness = 1.0;
		skin.borderAlpha = 0.75;
		return skin;
	}

	public static function createSliderTrackSkin():RoundRectSkin
	{
		var skin = new RoundRectSkin(160.0, 6.0, 0xE8EAED, 1.0, 3.0);
		skin.borderColor = 0xDADCE0;
		skin.borderThickness = 1.0;
		skin.borderAlpha = 1.0;
		return skin;
	}

	public static function createSliderFillSkin():RoundRectSkin
	{
		var skin = new RoundRectSkin(84.0, 6.0, COLOR_ACCENT, 1.0, 3.0);
		skin.borderColor = COLOR_ACCENT_ALT;
		skin.borderThickness = 1.0;
		skin.borderAlpha = 0.75;
		return skin;
	}

	public static function createSliderThumbSkin(state:ControlState):RoundRectSkin
	{
		var disabled = state == ControlState.DISABLED || state == ControlState.SELECTED_DISABLED;
		var hovered = state == ControlState.OVER || state == ControlState.SELECTED_OVER;
		var down = state == ControlState.DOWN || state == ControlState.SELECTED_DOWN;
		var fill = disabled ? 0xF1F3F4 : (down ? 0xE8F0FE : COLOR_SURFACE);
		var skin = new RoundRectSkin(20.0, 20.0, fill, 1.0, 10.0);
		skin.borderColor = disabled ? COLOR_BORDER : (hovered || down ? COLOR_ACCENT : 0xC6CCD2);
		skin.borderThickness = 1.0;
		skin.borderAlpha = 1.0;
		return skin;
	}

	private static inline function buttonEntry(state:ControlState):String
	{
		return "button/" + Std.string(state);
	}

	private static inline function checkIndicatorEntry(state:ControlState):String
	{
		return "checkIndicator/" + Std.string(state);
	}

	private static inline function flatSelectionEntry(state:ControlState):String
	{
		return "flatSelection/" + Std.string(state);
	}

	private static inline function pickerFieldEntry(state:ControlState):String
	{
		return "pickerField/" + Std.string(state);
	}

	private static inline function textInputEntry(state:ControlState):String
	{
		return "textInput/" + Std.string(state);
	}

	private static inline function textAreaEntry(state:ControlState):String
	{
		return "textArea/" + Std.string(state);
	}

	private static inline function pickerItemEntry(state:ControlState):String
	{
		return "pickerItem/" + Std.string(state);
	}

	private static inline function progressFillEntry():String
	{
		return "progressFill/up";
	}

	private static inline function progressTrackEntry():String
	{
		return "progressTrack/up";
	}

	private static inline function radioIndicatorEntry(state:ControlState):String
	{
		return "radioIndicator/" + Std.string(state);
	}

	private static inline function scrollContainerEntry():String
	{
		return "scrollContainer/up";
	}

	private static inline function scrollThumbEntry(state:ControlState):String
	{
		return "scrollThumb/" + Std.string(state);
	}

	private static inline function scrollTrackEntry():String
	{
		return "scrollTrack/up";
	}

	private static inline function sliderFillEntry():String
	{
		return "sliderFill/up";
	}

	private static inline function sliderThumbEntry(state:ControlState):String
	{
		return "sliderThumb/" + Std.string(state);
	}

	private static inline function sliderTrackEntry():String
	{
		return "sliderTrack/up";
	}

	private static inline function tabEntry(state:ControlState):String
	{
		return "tab/" + Std.string(state);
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

	private static inline function createTextFormat(size:Float, horizontalAlign:Align, verticalAlign:Align):TextFormat
	{
		return new TextFormat("_sans", size, COLOR_TEXT, horizontalAlign, verticalAlign);
	}

	private static inline function createRichTextFormat(size:Int, horizontalAlign:Align):RichTextFormat
	{
		var format = new RichTextFormat("_sans", size, COLOR_TEXT);
		format.horizontalAlign = horizontalAlign;
		format.verticalAlign = Align.CENTER;
		format.leading = 0;
		return format;
	}
}
