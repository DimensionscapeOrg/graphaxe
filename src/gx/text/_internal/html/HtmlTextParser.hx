package gx.text._internal.html;

import StringTools;
import haxe.ds.StringMap;
import gx.text.StyleSheet;
import gx.text.TextAlign;
import gx.text.RichTextFormat;
import gx.text.engine.TextFormattedSlice;
import gx.text.engine.TextInlineAttachment;
import gx.text.extensions.builtin.StrikethroughFormatExtension;
import gx.text._internal.html.HtmlTextStyleApplicationMode;

class HtmlTextParser {
	private static var __regexAlign:EReg = ~/align\s?=\s?("([^"]+)"|'([^']+)')/i;
	private static var __regexBreakTag:EReg = ~/<br\s*\/?>/gi;
	private static var __regexBlockIndent:EReg = ~/blockindent\s?=\s?("([^"]+)"|'([^']+)')/i;
	private static var __regexClass:EReg = ~/class\s?=\s?("([^"]+)"|'([^']+)')/i;
	private static var __regexColor:EReg = ~/color\s?=\s?("#([^"]+)"|'#([^']+)')/i;
	private static var __regexEntityApos:EReg = ~/&apos;/g;
	private static var __regexEntityNbsp:EReg = ~/&nbsp;/g;
	private static var __regexCharEntity:EReg = ~/&#(?:([0-9]+)|(x[0-9a-fA-F]+));/g;
	private static var __regexFace:EReg = ~/face\s?=\s?("([^"]+)"|'([^']+)')/i;
	private static var __regexHTMLTag:EReg = ~/<.*?>/g;
	private static var __regexHeight:EReg = ~/height\s?=\s?("([^"]+)"|'([^']+)')/i;
	private static var __regexHref:EReg = ~/href\s?=\s?("([^"]+)"|'([^']+)')/i;
	private static var __regexIndent:EReg = ~/ indent\s?=\s?("([^"]+)"|'([^']+)')/i;
	private static var __regexLeading:EReg = ~/leading\s?=\s?("([^"]+)"|'([^']+)')/i;
	private static var __regexLeftMargin:EReg = ~/leftmargin\s?=\s?("([^"]+)"|'([^']+)')/i;
	private static var __regexRightMargin:EReg = ~/rightmargin\s?=\s?("([^"]+)"|'([^']+)')/i;
	private static var __regexSize:EReg = ~/size\s?=\s?("([^"]+)"|'([^']+)')/i;
	private static var __regexSrc:EReg = ~/src\s?=\s?("([^"]+)"|'([^']+)')/i;
	private static var __regexTabStops:EReg = ~/tabstops\s?=\s?("([^"]+)"|'([^']+)')/i;
	private static var __regexTarget:EReg = ~/target\s?=\s?("([^"]+)"|'([^']+)')/i;
	private static var __regexVerticalAlign:EReg = ~/(?:valign|vertical-align)\s?=\s?("([^"]+)"|'([^']+)')/i;
	private static var __regexWidth:EReg = ~/width\s?=\s?("([^"]+)"|'([^']+)')/i;
	private static var __regexNumericValue:EReg = ~/-?[0-9]+(?:\.[0-9]+)?/;

	public static function parse(value:String, multiline:Bool, styleSheet:StyleSheet, baseFormat:RichTextFormat,
			styleApplicationMode:HtmlTextStyleApplicationMode = Full):HtmlTextParseResult {
		var htmlValue:String = value == null ? "" : value;
		var slices:Array<TextFormattedSlice> = [];
		var plainTextParts:Array<String> = [];
		var plainTextLength:Int = 0;
		var lastPlainTextCharCode:Int = -1;
		var resolvedBaseFormat:RichTextFormat = baseFormat == null ? RichTextFormat.defaultTextFormat.cloneResolved() : baseFormat.cloneResolved();
		var styleObjectCache:StringMap<Dynamic> = styleSheet == null ? null : new StringMap();
		var appendPlainText = function(text:String):Void {
			if (text == null || text.length == 0) {
				return;
			}

			plainTextParts.push(text);
			plainTextLength += text.length;
			lastPlainTextCharCode = text.charCodeAt(text.length - 1);
		};

		if (multiline) {
			htmlValue = __regexBreakTag.replace(htmlValue, "\n");
		} else {
			htmlValue = __regexBreakTag.replace(htmlValue, "");
		}

		htmlValue = __regexEntityNbsp.replace(htmlValue, String.fromCharCode(0x00A0));
		htmlValue = __regexCharEntity.map(htmlValue, function(ereg:EReg):String {
			var decimalStr:String = ereg.matched(1);
			var hexStr:String = ereg.matched(2);
			if (decimalStr != null) {
				var decimal:Null<Int> = Std.parseInt(decimalStr);
				if (decimal != null) {
					return String.fromCharCode(decimal);
				}
			}
			if (hexStr != null) {
				var hex:Null<Int> = Std.parseInt("0" + hexStr);
				if (hex != null) {
					return String.fromCharCode(hex);
				}
			}
			return ereg.matched(0);
		});

		var segments:Array<String> = htmlValue.split("<");
		if (segments.length == 1) {
			var textValue:String = __htmlUnescape(__regexHTMLTag.replace(htmlValue, ""));
			__appendSlice(slices, textValue, resolvedBaseFormat);
			return new HtmlTextParseResult(textValue, slices);
		}

		var formatStack:Array<RichTextFormat> = [resolvedBaseFormat.clone()];
		var tagStack:Array<String> = [];
		var noLineBreak:Bool = false;

		for (segment in segments) {
			if (segment == null || segment.length == 0) {
				continue;
			}

			var isClosingTag:Bool = segment.substr(0, 1) == "/";
			var tagEndIndex:Int = segment.indexOf(">");
			if (tagEndIndex == -1) {
				var fallbackText:String = __htmlUnescape(segment);
				appendPlainText(fallbackText);
				__appendSlice(slices, fallbackText, formatStack[formatStack.length - 1]);
				noLineBreak = false;
				continue;
			}

			var startIndex:Int = tagEndIndex + 1;
			var spaceIndex:Int = segment.indexOf(" ");
			var tagName:String = segment.substring(isClosingTag ? 1 : 0,
				spaceIndex > -1 && spaceIndex < tagEndIndex ? spaceIndex : tagEndIndex).toLowerCase();
			var format:RichTextFormat;

			if (isClosingTag) {
				if (tagStack.length == 0 || tagName != tagStack[tagStack.length - 1]) {
					continue;
				}

				var closedFormat:RichTextFormat = formatStack[formatStack.length - 1].clone();
				tagStack.pop();
				formatStack.pop();
				format = formatStack[formatStack.length - 1].clone();

				if ((tagName == "p" || tagName == "li") && multiline && plainTextLength > 0) {
					appendPlainText("\n");
					__appendSlice(slices, "\n", closedFormat);
					noLineBreak = true;
				}

				if (startIndex < segment.length) {
					var trailingText:String = __htmlUnescape(segment.substr(startIndex));
					appendPlainText(trailingText);
					__appendSlice(slices, trailingText, format);
					noLineBreak = false;
				}
				continue;
			}

			format = formatStack[formatStack.length - 1].clone();
			__applyStyleSheet(styleSheet, styleObjectCache, tagName, segment, format, styleApplicationMode);
			var isSelfContainedTag:Bool = false;

			switch (tagName) {
				case "a":
					if (__regexHref.match(segment)) {
						format.url = __getAttributeMatch(__regexHref);
					}
					if (__regexTarget.match(segment)) {
						format.target = __getAttributeMatch(__regexTarget);
					}
				case "p":
					if (multiline && plainTextLength > 0 && !noLineBreak && lastPlainTextCharCode != 10) {
						appendPlainText("\n");
						__appendSlice(slices, "\n", format);
					}
					if (__regexAlign.match(segment)) {
						format.align = __parseAlign(__getAttributeMatch(__regexAlign));
					}
				case "li":
					if (multiline && plainTextLength > 0 && !noLineBreak && lastPlainTextCharCode != 10) {
						appendPlainText("\n");
						__appendSlice(slices, "\n", format);
					}
					format.bullet = true;
				case "font":
					if (__regexFace.match(segment)) {
						format.font = __getAttributeMatch(__regexFace);
					}
					if (__regexColor.match(segment)) {
						var colorValue:Null<Int> = Std.parseInt("0x" + __getAttributeMatch(__regexColor));
						if (colorValue != null) {
							format.color = colorValue;
						}
					}
					if (__regexSize.match(segment)) {
						var sizeAttr:String = __getAttributeMatch(__regexSize);
						var firstChar:Int = sizeAttr.length > 0 ? sizeAttr.charCodeAt(0) : -1;
						if (firstChar == "+".code || firstChar == "-".code) {
							var parentFormat:RichTextFormat = formatStack.length >= 2 ? formatStack[formatStack.length - 2] : resolvedBaseFormat;
							var sizeDelta:Null<Int> = Std.parseInt(sizeAttr);
							if (sizeDelta != null) {
								format.size = (parentFormat.size == null ? resolvedBaseFormat.size : parentFormat.size) + sizeDelta;
							}
						} else {
							var parsedSize:Null<Int> = Std.parseInt(sizeAttr);
							if (parsedSize != null) {
								format.size = parsedSize;
							}
						}
					}
				case "b":
					format.bold = true;
				case "u":
					format.underline = true;
				case "s", "strike", "del":
					StrikethroughFormatExtension.setStrikethrough(format, true);
				case "i", "em":
					format.italic = true;
				case "img":
					isSelfContainedTag = true;
					var attachment:TextInlineAttachment = null;
					if (__regexSrc.match(segment)) {
						var requestedWidth:Null<Float> = __regexWidth.match(segment) ? __parseFloatValue(__getAttributeMatch(__regexWidth)) : null;
						var requestedHeight:Null<Float> = __regexHeight.match(segment) ? __parseFloatValue(__getAttributeMatch(__regexHeight)) : null;
						var verticalAlign:String = __regexVerticalAlign.match(segment) ? __getAttributeMatch(__regexVerticalAlign) : null;
						if (verticalAlign == null && __regexAlign.match(segment)) verticalAlign = __getAttributeMatch(__regexAlign);
						attachment = TextInlineAttachment.resolveImage(__getAttributeMatch(__regexSrc), requestedWidth, requestedHeight, verticalAlign);
					}
					if (attachment != null) {
						appendPlainText(TextInlineAttachment.OBJECT_REPLACEMENT_CHAR);
						__appendSlice(slices, TextInlineAttachment.OBJECT_REPLACEMENT_CHAR, format, attachment);
					}
				case "textformat":
					if (__regexBlockIndent.match(segment)) {
						format.blockIndent = __parseIntValue(__getAttributeMatch(__regexBlockIndent));
					}
					if (__regexIndent.match(segment)) {
						format.indent = __parseIntValue(__getAttributeMatch(__regexIndent));
					}
					if (__regexLeading.match(segment)) {
						format.leading = __parseIntValue(__getAttributeMatch(__regexLeading));
					}
					if (__regexLeftMargin.match(segment)) {
						format.leftMargin = __parseIntValue(__getAttributeMatch(__regexLeftMargin));
					}
					if (__regexRightMargin.match(segment)) {
						format.rightMargin = __parseIntValue(__getAttributeMatch(__regexRightMargin));
					}
					if (__regexTabStops.match(segment)) {
						var rawStops:String = __getAttributeMatch(__regexTabStops);
						var stopValues:Array<String> = rawStops.split(" ");
						var tabStops:Array<Int> = [];
						for (stopValue in stopValues) {
							var parsedStop:Null<Int> = __parseIntValue(stopValue);
							if (parsedStop != null) {
								tabStops.push(parsedStop);
							}
						}
						format.tabStops = tabStops;
					}
				default:
			}

			if (isSelfContainedTag) {
				if (startIndex < segment.length) {
					var inlineTrailingText:String = __htmlUnescape(segment.substring(startIndex));
					appendPlainText(inlineTrailingText);
					__appendSlice(slices, inlineTrailingText, format);
					noLineBreak = false;
				}
				continue;
			}

			formatStack.push(format);
			tagStack.push(tagName);

			if (startIndex < segment.length) {
				var subText:String = __htmlUnescape(segment.substring(startIndex));
				appendPlainText(subText);
				__appendSlice(slices, subText, format);
				noLineBreak = false;
			}
		}

		return new HtmlTextParseResult(plainTextParts.length > 0 ? plainTextParts.join("") : "", slices);
	}

	private static function __appendSlice(target:Array<TextFormattedSlice>, text:String, format:RichTextFormat, ?attachment:TextInlineAttachment):Void {
		var resolvedText:String = attachment != null ? TextInlineAttachment.OBJECT_REPLACEMENT_CHAR : text;
		if (resolvedText == null || resolvedText.length == 0) {
			return;
		}

		// Keep htmlText slices on the older resolved-format path that already matched the last known-good repo.
		// This avoids relying on the newer resolvedFormat fast-path for parser-produced formats.
		var resolvedFormat:RichTextFormat = format == null ? RichTextFormat.defaultTextFormat.cloneResolved() : format.cloneResolved();
		if (target.length > 0) {
			var previousSlice:TextFormattedSlice = target[target.length - 1];
			if (attachment == null && previousSlice.attachment == null && RichTextFormat.equals(previousSlice.format, resolvedFormat)) {
				previousSlice.text += resolvedText;
				return;
			}
		}

		target.push(new TextFormattedSlice(resolvedText, resolvedFormat, attachment));
	}

	private static function __applyStyleSheet(styleSheet:StyleSheet, styleObjectCache:StringMap<Dynamic>, tagName:String, segment:String, format:RichTextFormat,
			styleApplicationMode:HtmlTextStyleApplicationMode):Void {
		if (styleSheet == null) {
			return;
		}

		if (styleApplicationMode == LinkOnly) {
			if (tagName == "a") {
				__applyStyleObject(__getCachedStyleObject(styleSheet, styleObjectCache, "a:link"), format);
			}
			return;
		}

		if (__supportsGenericStyleSheetSelectors(tagName)) {
			__applyStyleObject(__getCachedStyleObject(styleSheet, styleObjectCache, tagName), format);
		}
		if (__supportsClassStyleSheetSelectors(tagName) && __regexClass.match(segment)) {
			var className:String = __getAttributeMatch(__regexClass).toLowerCase();
			__applyStyleObject(__getCachedStyleObject(styleSheet, styleObjectCache, "." + className), format);
		}
		if (tagName == "a") {
			__applyStyleObject(__getCachedStyleObject(styleSheet, styleObjectCache, "a:link"), format);
		}
	}

	private static function __getCachedStyleObject(styleSheet:StyleSheet, styleObjectCache:StringMap<Dynamic>, selector:String):Dynamic {
		if (styleSheet == null || selector == null) {
			return null;
		}

		if (styleObjectCache != null && styleObjectCache.exists(selector)) {
			return styleObjectCache.get(selector);
		}

		var styleObject:Dynamic = styleSheet.getStyle(selector);
		if (styleObjectCache != null) {
			styleObjectCache.set(selector, styleObject);
		}
		return styleObject;
	}

	private static inline function __supportsGenericStyleSheetSelectors(tagName:String):Bool {
		return tagName == "p" || tagName == "span" || tagName == "li";
	}

	private static inline function __supportsClassStyleSheetSelectors(tagName:String):Bool {
		return tagName == "p" || tagName == "span" || tagName == "li";
	}

	private static function __applyStyleObject(styleObject:Dynamic, format:RichTextFormat):Void {
		if (styleObject == null || format == null) {
			return;
		}

		var colorField:Dynamic = __getStyleField(styleObject, "color");
		if (colorField != null) {
			var colorValue:String = Std.string(colorField);
			var colorDigits:EReg = ~/[0-9A-Fa-f]+/;
			if (colorDigits.match(colorValue)) {
				var parsedColor:Null<Int> = Std.parseInt("0x" + colorDigits.matched(0));
				if (parsedColor != null) {
					format.color = parsedColor;
				}
			}
		}

		var fontFamilyField:Dynamic = __getStyleField(styleObject, "fontFamily", "font-family");
		if (fontFamilyField != null) {
			format.font = __parseFontFamily(Std.string(fontFamilyField));
		}

		var fontSizeField:Dynamic = __getStyleField(styleObject, "fontSize", "font-size");
		if (fontSizeField != null) {
			var parsedSize:Null<Int> = __parseIntValue(Std.string(fontSizeField));
			if (parsedSize != null) {
				format.size = parsedSize;
			}
		}

		var fontStyleField:Dynamic = __getStyleField(styleObject, "fontStyle", "font-style");
		if (fontStyleField != null) {
			switch (Std.string(fontStyleField).toLowerCase()) {
				case "normal":
					format.italic = false;
				case "italic":
					format.italic = true;
				default:
			}
		}

		var fontWeightField:Dynamic = __getStyleField(styleObject, "fontWeight", "font-weight");
		if (fontWeightField != null) {
			switch (Std.string(fontWeightField).toLowerCase()) {
				case "normal":
					format.bold = false;
				case "bold":
					format.bold = true;
				default:
			}
		}

		var kerningField:Dynamic = __getStyleField(styleObject, "kerning");
		if (kerningField != null) {
			switch (Std.string(kerningField).toLowerCase()) {
				case "true":
					format.kerning = true;
				case "false":
					format.kerning = false;
				default:
			}
		}

		var leadingField:Dynamic = __getStyleField(styleObject, "leading");
		if (leadingField != null) {
			var parsedLeading:Null<Int> = __parseIntValue(Std.string(leadingField));
			if (parsedLeading != null) {
				format.leading = parsedLeading;
			}
		}

		var letterSpacingField:Dynamic = __getStyleField(styleObject, "letterSpacing", "letter-spacing");
		if (letterSpacingField != null) {
			var parsedLetterSpacing:Null<Float> = __parseFloatValue(Std.string(letterSpacingField));
			if (parsedLetterSpacing != null) {
				format.letterSpacing = parsedLetterSpacing;
			}
		}

		var marginLeftField:Dynamic = __getStyleField(styleObject, "marginLeft", "margin-left");
		if (marginLeftField != null) {
			var parsedMarginLeft:Null<Int> = __parseIntValue(Std.string(marginLeftField));
			if (parsedMarginLeft != null) {
				format.leftMargin = parsedMarginLeft;
			}
		}

		var marginRightField:Dynamic = __getStyleField(styleObject, "marginRight", "margin-right");
		if (marginRightField != null) {
			var parsedMarginRight:Null<Int> = __parseIntValue(Std.string(marginRightField));
			if (parsedMarginRight != null) {
				format.rightMargin = parsedMarginRight;
			}
		}

		var textAlignField:Dynamic = __getStyleField(styleObject, "textAlign", "text-align");
		if (textAlignField != null) {
			format.align = __parseAlign(Std.string(textAlignField));
		}

		var textDecorationField:Dynamic = __getStyleField(styleObject, "textDecoration", "text-decoration");
		if (textDecorationField == null) {
			textDecorationField = __getStyleField(styleObject, "textDecorationLine", "text-decoration-line");
		}
		if (textDecorationField != null) {
			var textDecorationValue:String = Std.string(textDecorationField).toLowerCase();
			if (textDecorationValue.indexOf("none") != -1) {
				format.underline = false;
				StrikethroughFormatExtension.setStrikethrough(format, false);
			} else {
				var hasUnderline:Bool = textDecorationValue.indexOf("underline") != -1;
				var hasLineThrough:Bool = textDecorationValue.indexOf("line-through") != -1 || textDecorationValue.indexOf("linethrough") != -1;
				if (hasUnderline || hasLineThrough) {
					format.underline = hasUnderline;
					StrikethroughFormatExtension.setStrikethrough(format, hasLineThrough);
				}
			}
		}

		var textIndentField:Dynamic = __getStyleField(styleObject, "textIndent", "text-indent");
		if (textIndentField != null) {
			var parsedIndent:Null<Int> = __parseIntValue(Std.string(textIndentField));
			if (parsedIndent != null) {
				format.indent = parsedIndent;
			}
		}
	}

	private static inline function __getStyleField(styleObject:Dynamic, primaryName:String, ?secondaryName:String):Dynamic {
		if (Reflect.hasField(styleObject, primaryName)) {
			return Reflect.field(styleObject, primaryName);
		}

		if (secondaryName != null && Reflect.hasField(styleObject, secondaryName)) {
			return Reflect.field(styleObject, secondaryName);
		}

		return null;
	}

	private static function __parseAlign(value:String):Null<TextAlign> {
		if (value == null) {
			return null;
		}

		switch (StringTools.trim(value).toLowerCase()) {
			case "left":
				return LEFT;
			case "center":
				return CENTER;
			case "right":
				return RIGHT;
			case "justify":
				return JUSTIFY;
			default:
				return null;
		}
	}

	private static function __parseFontFamily(value:String):String {
		if (value == null) {
			return null;
		}

		var fontFamily:String = StringTools.trim(value);
		if (fontFamily.indexOf(",") > -1) {
			fontFamily = fontFamily.substr(0, fontFamily.indexOf(","));
		}
		fontFamily = StringTools.replace(fontFamily, "\"", "");
		fontFamily = StringTools.replace(fontFamily, "'", "");

		switch (fontFamily.toLowerCase()) {
			case "mono":
				return "_typewriter";
			case "sans-serif":
				return "_sans";
			case "serif":
				return "_serif";
			default:
				return fontFamily;
		}
	}

	private static function __parseIntValue(value:String):Null<Int> {
		if (value == null) {
			return null;
		}

		var trimmedValue:String = StringTools.trim(value);
		if (__regexNumericValue.match(trimmedValue)) {
			return Std.parseInt(__regexNumericValue.matched(0));
		}

		return null;
	}

	private static function __parseFloatValue(value:String):Null<Float> {
		if (value == null) {
			return null;
		}

		var trimmedValue:String = StringTools.trim(value);
		if (__regexNumericValue.match(trimmedValue)) {
			return Std.parseFloat(__regexNumericValue.matched(0));
		}

		return null;
	}

	private static function __getAttributeMatch(regex:EReg):String {
		return regex.matched(2) != null ? regex.matched(2) : regex.matched(3);
	}

	private static function __htmlUnescape(value:String):String {
		var unescapedValue:String = __regexEntityApos.replace(value, "'");
		return StringTools.htmlUnescape(unescapedValue);
	}
}
