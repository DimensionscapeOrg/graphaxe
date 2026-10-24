package gx.text.engine;

import gx.errors.RangeError;
import gx.errors.StateError;
import gx.text.engine.TextSegment;
import gx.text.engine.TextInlineAttachment;
import lime.text.harfbuzz.HBDirection;
import lime.text.harfbuzz.HBGlyphInfo;
import lime.text.Glyph;
import lime.text.harfbuzz.HBGlyphPosition;
import lime.math.Vector2;
import gx.text.RichTextFormat;
import gx.text.CompiledFontAdvanceModel;
import gx.text.engine.TextShapingSettings;

@:access(gx.text.RichTextFormat)
@:access(gx.text.Font)
@:forward
abstract GlyphRun(GlyphRunStruct) {
	public var attachment(get, never):Null<TextInlineAttachment>;
	public var metrics(get, set):Array<HBGlyphPosition>;
	public var hasAttachment(get, never):Bool;
	public var length(get, never):Int;
	public var glyphLength(get, never):Int;
	public var glyphAdvances(get, never):Array<Float>;
	public var glyphXOffsets(get, never):Array<Float>;
	public var glyphYOffsets(get, never):Array<Float>;
	public var isSpace(get, never):Bool;
	public var version(get, never):Int;
	public var compiledWidth(get, never):Float;

	public function getIndex():Int {
		var localIndex:Int = 0;
		var parentRuns:Array<GlyphRun> = this.parent.runs;

		for (i in 0...parentRuns.length) {
			var run:GlyphRun = parentRuns[i];

			if ((cast this : GlyphRun) == run) {
				break;
			}

			localIndex += run.length;
		}
		return localIndex;
	}

	public function getLocalIndex():Int {
		return this.parent.runs.indexOf((cast this : GlyphRun));
	}

	private function _isSourceView():Bool {
		return this.sourceRun != null;
	}

	private function _clearSourceView():Void {
		this.sourceRun = null;
		this.sourceCharStart = 0;
		this.sourceCharEnd = 0;
		this.sourceGlyphStart = 0;
		this.sourceGlyphEnd = 0;
		this.sourceRawBaseX = 0.0;
		this.sourceCompiledBaseX = 0.0;
	}

	private function _clearBoundaryCaches():Void {
		this.charBoundaryGlyphOffsets = null;
		this.glyphBoundaryCharOffsets = null;
	}

	private function get_isSpace():Bool {
		if (this.isNewline || this.attachment != null || this.chars == null || this.chars.length == 0) {
			return false;
		}

		for (i in 0...this.chars.length) {
			if (this.chars.charCodeAt(i) != 32) {
				return false;
			}
		}

		return true;
	}

	private function get_length():Int {
		return this.chars.length;
	}

	private function get_attachment():Null<TextInlineAttachment> {
		return this.attachment;
	}

	private function get_hasAttachment():Bool {
		return this.attachment != null;
	}

	private function get_glyphLength():Int {
		if (_isSourceView()) {
			return this.sourceGlyphEnd - this.sourceGlyphStart;
		}

		return this.glyphs == null ? 0 : this.glyphs.length;
	}

	private function get_glyphAdvances():Array<Float> {
		if (_isSourceView()) {
			_materializeSourceView();
		}

		return this.glyphAdvances;
	}

	private function get_glyphXOffsets():Array<Float> {
		if (_isSourceView()) {
			_materializeSourceView();
		}

		return this.glyphXOffsets;
	}

	private function get_glyphYOffsets():Array<Float> {
		if (_isSourceView()) {
			_materializeSourceView();
		}

		return this.glyphYOffsets;
	}

	private function get_version():Int {
		return this.version;
	}

	private function get_compiledWidth():Float {
		return getCompiledXAtCharOffset(length);
	}

	private function set_metrics(value:Array<HBGlyphPosition>):Array<HBGlyphPosition> {
		if (_isSourceView()) {
			_clearSourceView();
		}

		this.metrics = value;
		_validateMetrics();
		return value;
	}

	private function get_metrics():Array<HBGlyphPosition> {
		if (_isSourceView()) {
			_materializeSourceView();
		}

		return this.metrics;
	}

	public function new(chars:String, format:RichTextFormat, glyphs:Array<Glyph>, metrics:Array<HBGlyphPosition>, ?info:Array<HBGlyphInfo>,
			isNewline:Bool = false, validate:Bool = true, ?shapingSettings:TextShapingSettings, ?attachment:TextInlineAttachment, ?direction:HBDirection) {
		this = new GlyphRunStruct(chars, format, glyphs, metrics, info, isNewline, shapingSettings, attachment, direction);

		if (validate) {
			_validateMetrics();
		}
	}

	public static function createInlineAttachment(attachment:TextInlineAttachment, format:RichTextFormat, ?shapingSettings:TextShapingSettings):GlyphRun {
		var run:GlyphRun = new GlyphRun(attachment == null ? "" : TextInlineAttachment.OBJECT_REPLACEMENT_CHAR, format, [], [], null, false, false, shapingSettings,
			attachment, TextShapingSettings.resolve(shapingSettings).resolveFallbackRunDirection());
		if (attachment != null) {
			run.applyCachedShape(attachment.width, [], [], [], [0.0, attachment.width], [0.0, attachment.width]);
		}
		return run;
	}

	public function split(offset:Int):GlyphRun {
		if (offset <= 0 || offset >= length) {
			throw new RangeError("Invalid split offset.");
		}
		var newRun:GlyphRun = copy(offset, length);
		crop(0, offset);
		return newRun;
	}

	public function crop(startIndex:Int, endIndex:Int):Void {
		if (startIndex < 0 || endIndex > length || startIndex >= endIndex) {
			throw new RangeError("Invalid crop range.");
		}

		if (this.attachment != null) {
			if (startIndex == 0 && endIndex == length) {
				return;
			}
			throw new StateError("Cannot crop a partial inline attachment run.");
		}

		_assign(TextShaper.shape(this.chars.substring(startIndex, endIndex), this.format, this.shapingSettings));
	}

	public function trim(startIndex:Int, endIndex:Int):Void {
		var right:GlyphRun = copy(endIndex, length);
		crop(0, startIndex);
		concat(right);
	}

	public function copy(startIndex:Int, endIndex:Int):GlyphRun {
		if (startIndex < 0 || endIndex > length || startIndex > endIndex) {
			throw new RangeError("Invalid copy range.");
		}

		if (this.attachment != null) {
			if (startIndex == 0 && endIndex == length) {
				return createInlineAttachment(this.attachment, this.format, this.shapingSettings);
			}
			throw new StateError("Cannot copy a partial inline attachment run.");
		}

		return TextShaper.shape(this.chars.substring(startIndex, endIndex), this.format, this.shapingSettings);
	}

	public function sliceShaped(startIndex:Int, endIndex:Int):GlyphRun {
		if (startIndex < 0 || endIndex > length || startIndex > endIndex) {
			throw new RangeError("Invalid slice range.");
		}

		if (this.attachment != null) {
			if (startIndex == 0 && endIndex == length) {
				return createInlineAttachment(this.attachment, this.format, this.shapingSettings);
			}
			throw new StateError("Cannot slice a partial inline attachment run.");
		}

		var viewSource:GlyphRun = cast this;
		var absoluteStartChar:Int = startIndex;
		var absoluteEndChar:Int = endIndex;
		var sourceStruct:GlyphRunStruct = cast viewSource;
		while (sourceStruct.sourceRun != null) {
			absoluteStartChar += sourceStruct.sourceCharStart;
			absoluteEndChar += sourceStruct.sourceCharStart;
			viewSource = sourceStruct.sourceRun;
			sourceStruct = cast viewSource;
		}

		var absoluteStartGlyph:Int = viewSource.getGlyphOffsetForCharOffset(absoluteStartChar);
		var absoluteEndGlyph:Int = viewSource.getGlyphOffsetForCharOffset(absoluteEndChar);
		var slicedRun:GlyphRun = new GlyphRun(
			this.chars.substring(startIndex, endIndex),
			this.format,
			[],
			[],
			null,
			this.isNewline && startIndex == 0 && endIndex == length,
			false,
			this.shapingSettings
		);
		var slicedStruct:GlyphRunStruct = cast slicedRun;
		slicedStruct.width = viewSource.getXAtCharOffset(absoluteEndChar) - viewSource.getXAtCharOffset(absoluteStartChar);
		slicedStruct.sourceRun = viewSource;
		slicedStruct.sourceCharStart = absoluteStartChar;
		slicedStruct.sourceCharEnd = absoluteEndChar;
		slicedStruct.sourceGlyphStart = absoluteStartGlyph;
		slicedStruct.sourceGlyphEnd = absoluteEndGlyph;
		slicedStruct.sourceRawBaseX = viewSource.getXAtCharOffset(absoluteStartChar);
		slicedStruct.sourceCompiledBaseX = viewSource.getCompiledXAtCharOffset(absoluteStartChar);
		slicedStruct.version++;

		return slicedRun;
	}

	public function concat(run:GlyphRun):Void {
		if (run == null) {
			throw new RangeError("Cannot concatenate a null run.");
		}
		if (this.attachment != null || run.attachment != null) {
			throw new StateError("Cannot concatenate inline attachment runs.");
		}
		if (run.isNewline) {
			throw new StateError("Can not concate a newline run");
		}
		_assign(TextShaper.shape(this.chars + run.chars, this.format, this.shapingSettings));
	}

	public function prefix(run:GlyphRun):Void {
		if (run == null) {
			throw new RangeError("Cannot prefix a null run.");
		}
		if (this.attachment != null || run.attachment != null) {
			throw new StateError("Cannot prefix inline attachment runs.");
		}
		if (run.isNewline) {
			throw new StateError("Cannot prefix a newline run");
		}
		_assign(TextShaper.shape(run.chars + this.chars, this.format, this.shapingSettings));
	}

	public function delete():Void {
		this.parent.remove(cast this);
	}

	public function getGlyphAt(index:Int):Glyph {
		if (index < 0 || index >= glyphLength) {
			throw new RangeError("Invalid glyph index.");
		}

		if (_isSourceView()) {
			return this.sourceRun.getGlyphAt(this.sourceGlyphStart + index);
		}

		return this.glyphs[index];
	}

	public function getGlyphAdvanceAt(index:Int):Float {
		if (index < 0 || index >= glyphLength) {
			return 0.0;
		}

		if (_isSourceView()) {
			return this.sourceRun.getGlyphAdvanceAt(this.sourceGlyphStart + index);
		}

		return this.glyphAdvances == null ? 0.0 : this.glyphAdvances[index];
	}

	public function getGlyphXOffsetAt(index:Int):Float {
		if (index < 0 || index >= glyphLength) {
			return 0.0;
		}

		if (_isSourceView()) {
			return this.sourceRun.getGlyphXOffsetAt(this.sourceGlyphStart + index);
		}

		return this.glyphXOffsets == null ? 0.0 : this.glyphXOffsets[index];
	}

	public function getGlyphYOffsetAt(index:Int):Float {
		if (index < 0 || index >= glyphLength) {
			return 0.0;
		}

		if (_isSourceView()) {
			return this.sourceRun.getGlyphYOffsetAt(this.sourceGlyphStart + index);
		}

		return this.glyphYOffsets == null ? 0.0 : this.glyphYOffsets[index];
	}

	public function applyCachedShape(width:Float, glyphAdvances:Array<Float>, glyphXOffsets:Array<Float>, glyphYOffsets:Array<Float>,
			charBoundaryPositions:Array<Float>, compiledCharBoundaryPositions:Array<Float>):Void {
		_clearSourceView();
		_clearBoundaryCaches();
		this.width = width;
		this.glyphAdvances = glyphAdvances;
		this.glyphXOffsets = glyphXOffsets;
		this.glyphYOffsets = glyphYOffsets;
		this.charBoundaryPositions = charBoundaryPositions;
		this.compiledCharBoundaryPositions = compiledCharBoundaryPositions;
		this.version++;
	}

	private function _validateMetrics():Void {
		if (this.metrics == null) {
			return;
		}

		_clearBoundaryCaches();
		_rebuildGlyphAdvances();
		this.width = 0;
		for (advance in this.glyphAdvances) {
			this.width += advance;
		}
		_rebuildRawCharBoundaryPositions();
		// Built on first use (getCompiledXAtCharOffset): only the compiled metrics model reads them, and building
		// them decomposes the whole font, which takes seconds for a large symbol or CJK font.
		this.compiledCharBoundaryPositions = null;
		this.version++;
	}

	public function validateWidth():Void {
		if (_isSourceView()) {
			_materializeSourceView();
		}

		_clearBoundaryCaches();
		if (this.glyphAdvances == null || (this.metrics != null && this.glyphAdvances.length != this.metrics.length)) {
			_rebuildGlyphAdvances();
		}

		this.width = 0;
		for (advance in this.glyphAdvances) {
			this.width += advance;
		}
		_rebuildRawCharBoundaryPositions();
		// Built on first use (getCompiledXAtCharOffset): only the compiled metrics model reads them, and building
		// them decomposes the whole font, which takes seconds for a large symbol or CJK font.
		this.compiledCharBoundaryPositions = null;
		this.version++;
	}

	public function getGlyphOffsetForCharOffset(charOffset:Int):Int {
		var clampedOffset:Int = _clampCharOffset(charOffset);
		if (clampedOffset <= 0) {
			return 0;
		}

		if (clampedOffset >= length) {
			return glyphLength;
		}

		if (_isSourceView()) {
			return this.sourceRun.getGlyphOffsetForCharOffset(this.sourceCharStart + clampedOffset) - this.sourceGlyphStart;
		}

		_ensureBoundaryGlyphOffsets();
		return this.charBoundaryGlyphOffsets[clampedOffset];
	}

	public function getCharOffsetForGlyphBoundary(glyphOffset:Int):Int {
		if (glyphOffset <= 0) {
			return 0;
		}

		if (glyphOffset >= glyphLength) {
			return length;
		}

		if (_isSourceView()) {
			return this.sourceRun.getCharOffsetForGlyphBoundary(this.sourceGlyphStart + glyphOffset) - this.sourceCharStart;
		}

		_ensureBoundaryGlyphOffsets();
		return this.glyphBoundaryCharOffsets[glyphOffset];
	}

	public function getXAtCharOffset(charOffset:Int):Float {
		var clampedOffset:Int = _clampCharOffset(charOffset);
		if (_isSourceView()) {
			return this.sourceRun.getXAtCharOffset(this.sourceCharStart + clampedOffset) - this.sourceRawBaseX;
		}

		_ensureRawCharBoundaryPositions();
		return this.charBoundaryPositions[clampedOffset];
	}

	public function getCompiledXAtCharOffset(charOffset:Int):Float {
		var clampedOffset:Int = _clampCharOffset(charOffset);
		if (_isSourceView()) {
			return this.sourceRun.getCompiledXAtCharOffset(this.sourceCharStart + clampedOffset) - this.sourceCompiledBaseX;
		}

		_ensureCompiledCharBoundaryPositions();
		return this.compiledCharBoundaryPositions[clampedOffset];
	}

	public function getCharWidthAt(charOffset:Int):Float {
		var clampedOffset:Int = _clampCharOffset(charOffset);
		if (clampedOffset >= length) {
			return 0.0;
		}

		return getXAtCharOffset(clampedOffset + 1) - getXAtCharOffset(clampedOffset);
	}

	public function getCompiledCharWidthAt(charOffset:Int):Float {
		var clampedOffset:Int = _clampCharOffset(charOffset);
		if (clampedOffset >= length) {
			return 0.0;
		}

		return getCompiledXAtCharOffset(clampedOffset + 1) - getCompiledXAtCharOffset(clampedOffset);
	}

	public function getCharOffsetAtX(x:Float, nearest:Bool = false):Int {
		if (length == 0) {
			return 0;
		}

		if (x <= 0) {
			return 0;
		}

		if (x >= this.width) {
			return length;
		}

		for (i in 0...length) {
			var startX:Float = getXAtCharOffset(i);
			var endX:Float = getXAtCharOffset(i + 1);
			if (x < endX || i == length - 1) {
				if (nearest) {
					var midpoint:Float = startX + ((endX - startX) / 2);
					return x <= midpoint ? i : i + 1;
				}

				return i;
			}
		}

		return length;
	}

	private function _assign(run:GlyphRun):Void {
		var runStruct:GlyphRunStruct = cast run;
		this.chars = run.chars;
		this.attachment = runStruct.attachment;
		this.format = run.format;
		this.isNewline = run.isNewline;
		this.width = run.width;
		this.glyphs = runStruct.glyphs;
		this.metrics = runStruct.metrics;
		this.info = runStruct.info;
		this.glyphAdvances = runStruct.glyphAdvances;
		this.glyphXOffsets = runStruct.glyphXOffsets;
		this.glyphYOffsets = runStruct.glyphYOffsets;
		this.charBoundaryPositions = runStruct.charBoundaryPositions;
		this.compiledCharBoundaryPositions = runStruct.compiledCharBoundaryPositions;
		this.charBoundaryGlyphOffsets = runStruct.charBoundaryGlyphOffsets;
		this.glyphBoundaryCharOffsets = runStruct.glyphBoundaryCharOffsets;
		this.sourceRun = runStruct.sourceRun;
		this.sourceCharStart = runStruct.sourceCharStart;
		this.sourceCharEnd = runStruct.sourceCharEnd;
		this.sourceGlyphStart = runStruct.sourceGlyphStart;
		this.sourceGlyphEnd = runStruct.sourceGlyphEnd;
		this.sourceRawBaseX = runStruct.sourceRawBaseX;
		this.sourceCompiledBaseX = runStruct.sourceCompiledBaseX;
		this.direction = runStruct.direction;
		this.version++;
	}

	private function _cloneInfo(source:HBGlyphInfo, clusterOffset:Int):HBGlyphInfo {
		var cloned:HBGlyphInfo = new HBGlyphInfo();
		cloned.codepoint = source.codepoint;
		cloned.mask = source.mask;
		cloned.cluster = source.cluster - clusterOffset;
		if (cloned.cluster < 0) {
			cloned.cluster = 0;
		}
		return cloned;
	}

	private function _clampCharOffset(value:Int):Int {
		if (value < 0) {
			return 0;
		}

		if (value > length) {
			return length;
		}

		return value;
	}

	private function _getGlyphMetricAt(index:Int):HBGlyphPosition {
		if (index < 0 || index >= glyphLength) {
			return null;
		}

		if (_isSourceView()) {
			return this.sourceRun._getGlyphMetricAt(this.sourceGlyphStart + index);
		}

		return this.metrics == null ? null : this.metrics[index];
	}

	private function _getGlyphInfoAt(index:Int):HBGlyphInfo {
		if (index < 0 || index >= glyphLength) {
			return null;
		}

		if (_isSourceView()) {
			return this.sourceRun._getGlyphInfoAt(this.sourceGlyphStart + index);
		}

		return this.info == null ? null : this.info[index];
	}

	private function _getGlyphClusterFromInfo(index:Int):Int {
		if (this.info == null || index < 0 || index >= this.info.length || this.info[index] == null) {
			return index > length ? length : index;
		}

		return _clampCharOffset(this.info[index].cluster);
	}

	private function _getGlyphCluster(index:Int):Int {
		if (_isSourceView()) {
			return this.sourceRun.getCharOffsetForGlyphBoundary(this.sourceGlyphStart + index) - this.sourceCharStart;
		}

		return _getGlyphClusterFromInfo(index);
	}

	private function _ensureBoundaryGlyphOffsets():Void {
		if (this.charBoundaryGlyphOffsets != null
			&& this.charBoundaryGlyphOffsets.length == length + 1
			&& this.glyphBoundaryCharOffsets != null
			&& this.glyphBoundaryCharOffsets.length == glyphLength + 1) {
			return;
		}

		var charToGlyph:Array<Int> = [];
		var glyphToChar:Array<Int> = [];
		var glyphCount:Int = glyphLength;

		if (glyphCount == 0) {
			for (i in 0...length + 1) {
				charToGlyph.push(0);
			}
			glyphToChar.push(0);
			this.charBoundaryGlyphOffsets = charToGlyph;
			this.glyphBoundaryCharOffsets = glyphToChar;
			return;
		}

		if (this.info == null || this.info.length != glyphCount) {
			for (i in 0...length + 1) {
				charToGlyph.push(i > glyphCount ? glyphCount : i);
			}
			for (i in 0...glyphCount + 1) {
				glyphToChar.push(i > length ? length : i);
			}
			this.charBoundaryGlyphOffsets = charToGlyph;
			this.glyphBoundaryCharOffsets = glyphToChar;
			return;
		}

		var glyphOffset:Int = 0;
		for (boundary in 0...length + 1) {
			while (glyphOffset < glyphCount && _getGlyphClusterFromInfo(glyphOffset) < boundary) {
				glyphOffset++;
			}
			charToGlyph.push(glyphOffset);
		}

		glyphToChar.push(0);
		for (i in 1...glyphCount) {
			glyphToChar.push(_getGlyphClusterFromInfo(i));
		}
		glyphToChar.push(length);

		this.charBoundaryGlyphOffsets = charToGlyph;
		this.glyphBoundaryCharOffsets = glyphToChar;
	}

	private function _ensureRawCharBoundaryPositions():Void {
		if (_isSourceView()) {
			_materializeSourceView();
		}

		if (this.charBoundaryPositions == null || this.charBoundaryPositions.length != length + 1) {
			_rebuildRawCharBoundaryPositions();
		}
	}

	private function _ensureCompiledCharBoundaryPositions():Void {
		if (_isSourceView()) {
			_materializeSourceView();
		}

		if (this.compiledCharBoundaryPositions == null || this.compiledCharBoundaryPositions.length != length + 1) {
			_rebuildCompiledCharBoundaryPositions();
		}
	}

	private function _materializeSourceView():Void {
		if (!_isSourceView()) {
			return;
		}

		var localGlyphs:Array<Glyph> = [];
		var localMetrics:Array<HBGlyphPosition> = [];
		var localInfo:Array<HBGlyphInfo> = [];
		var localAdvances:Array<Float> = [];
		var localXOffsets:Array<Float> = [];
		var localYOffsets:Array<Float> = [];
		var rawBoundaries:Array<Float> = [0.0];
		var compiledBoundaries:Array<Float> = [0.0];
		var clusterOffset:Int = this.sourceCharStart;

		for (i in 0...glyphLength) {
			localGlyphs.push(getGlyphAt(i));

			var metric:HBGlyphPosition = _getGlyphMetricAt(i);
			if (metric != null) {
				localMetrics.push(metric);
			}

			var infoEntry:HBGlyphInfo = _getGlyphInfoAt(i);
			if (infoEntry != null) {
				localInfo.push(_cloneInfo(infoEntry, clusterOffset));
			}

			localAdvances.push(getGlyphAdvanceAt(i));
			localXOffsets.push(getGlyphXOffsetAt(i));
			localYOffsets.push(getGlyphYOffsetAt(i));
		}

		for (i in 1...length + 1) {
			rawBoundaries.push(getXAtCharOffset(i));
			compiledBoundaries.push(getCompiledXAtCharOffset(i));
		}

		this.glyphs = localGlyphs;
		this.metrics = localMetrics.length == 0 ? null : localMetrics;
		this.info = localInfo.length == 0 ? null : localInfo;
		this.glyphAdvances = localAdvances;
		this.glyphXOffsets = localXOffsets;
		this.glyphYOffsets = localYOffsets;
		this.charBoundaryPositions = rawBoundaries;
		this.compiledCharBoundaryPositions = compiledBoundaries;
		this.width = rawBoundaries[rawBoundaries.length - 1];
		_clearBoundaryCaches();
		_clearSourceView();
		this.version++;
	}

	private function _rebuildGlyphAdvances():Void {
		this.glyphAdvances = [];
		this.glyphXOffsets = [];
		this.glyphYOffsets = [];
		if (this.metrics == null) {
			return;
		}

		for (metric in this.metrics) {
			this.glyphAdvances.push(metric.xAdvance / 64.0);
			this.glyphXOffsets.push(metric.xOffset / 64.0);
			this.glyphYOffsets.push(metric.yOffset / 64.0);
		}

		_applyLogicalKerningCorrection();
		_applyLetterSpacingCorrection();
	}

	private function _applyLogicalKerningCorrection():Void {
		#if (js && html5)
		// HTML5 shaping already accounts for browser kerning in Html5TextShaper.
		// Do not re-enter the HarfBuzz/native kerning correction path here.
		return;
		#end

		if (this.format == null || this.format.kerning != true) {
			return;
		}

		if (this.isNewline || this.chars == null || this.chars.length < 2 || glyphLength < 2) {
			return;
		}

		if (_isSourceView()) {
			_materializeSourceView();
		}

		if (this.info == null || this.info.length != glyphLength) {
			return;
		}

		for (glyphIndex in 0...glyphLength) {
			if (_getGlyphCluster(glyphIndex) != glyphIndex) {
				return;
			}
		}

		var hbFont = @:privateAccess this.format.__font.ensureHarfbuzzFontSize(this.format.__resolvedSize, this.shapingSettings);
		if (hbFont == null) {
			return;
		}

		for (i in 1...glyphLength) {
			var kerning:Vector2 = hbFont.getGlyphKerningForDirection(0, getGlyphAt(i - 1), getGlyphAt(i), this.direction);
			if (kerning != null) {
				this.glyphAdvances[i - 1] -= kerning.x / 64.0;
			}
		}
	}

	private function _applyLetterSpacingCorrection():Void {
		if (this.format == null || this.format.letterSpacing == null || Math.abs(this.format.letterSpacing) <= 0.0001) {
			return;
		}

		if (this.isNewline || this.chars == null || this.chars.length < 2 || glyphLength <= 0) {
			return;
		}

		if (_isSourceView()) {
			_materializeSourceView();
		}

		_ensureBoundaryGlyphOffsets();
		var spacing:Float = this.format.letterSpacing;
		for (boundary in 1...length + 1) {
			var glyphOffset:Int = this.charBoundaryGlyphOffsets[boundary];
			var previousGlyphOffset:Int = this.charBoundaryGlyphOffsets[boundary - 1];
			if (glyphOffset <= 0 || glyphOffset > glyphLength || glyphOffset == previousGlyphOffset) {
				continue;
			}

			this.glyphAdvances[glyphOffset - 1] += spacing;
		}
	}

	private function _rebuildRawCharBoundaryPositions():Void {
		var boundaries:Array<Float> = [];
		boundaries.push(0.0);

		if (length == 0) {
			this.charBoundaryPositions = boundaries;
			return;
		}

		if (this.isNewline) {
			for (i in 0...length) {
				boundaries.push(0.0);
			}
			this.charBoundaryPositions = boundaries;
			return;
		}

		if (_isSourceView()) {
			for (i in 1...length + 1) {
				boundaries.push(getXAtCharOffset(i));
			}
			this.charBoundaryPositions = boundaries;
			return;
		}

		var glyphCount:Int = glyphLength;
		if (glyphCount == 0 || this.glyphAdvances == null || this.glyphAdvances.length == 0) {
			for (i in 0...length) {
				boundaries.push(0.0);
			}
			this.charBoundaryPositions = boundaries;
			return;
		}

		if (this.info == null || this.info.length != glyphCount) {
			var sequentialX:Float = 0.0;
			for (i in 0...length) {
				if (i < this.glyphAdvances.length) {
					sequentialX += this.glyphAdvances[i];
				}
				boundaries.push(sequentialX);
			}
			this.charBoundaryPositions = boundaries;
			return;
		}

		if (this.direction == HBDirection.RTL) {
			// In an RTL run the shaped glyph buffer is in visual order, so clusters
			// descend as the glyph index ascends (glyph 0 is the visual-left/last char,
			// the final glyph carries cluster 0). Walk the buffer from the high index
			// downward so clusters are visited in ascending logical order, mirroring the
			// LTR accumulation below. This yields the same leading-edge, logical-order,
			// monotonically increasing boundary positions the consumers expect.
			var glyphIndex:Int = glyphCount - 1;
			var currentX:Float = 0.0;
			for (boundary in 1...length + 1) {
				while (glyphIndex >= 0 && _getGlyphCluster(glyphIndex) < boundary) {
					currentX += this.glyphAdvances[glyphIndex];
					glyphIndex--;
				}
				boundaries.push(currentX);
			}

			this.charBoundaryPositions = boundaries;
			return;
		}

		var glyphIndex:Int = 0;
		var currentX:Float = 0.0;
		for (boundary in 1...length + 1) {
			while (glyphIndex < glyphCount && _getGlyphCluster(glyphIndex) < boundary) {
				currentX += this.glyphAdvances[glyphIndex];
				glyphIndex++;
			}
			boundaries.push(currentX);
		}

		this.charBoundaryPositions = boundaries;
	}

	private function _rebuildCompiledCharBoundaryPositions():Void {
		if (_isSourceView()) {
			var boundaries:Array<Float> = [0.0];
			for (i in 1...length + 1) {
				boundaries.push(getCompiledXAtCharOffset(i));
			}
			this.compiledCharBoundaryPositions = boundaries;
			return;
		}

		_ensureRawCharBoundaryPositions();
		this.compiledCharBoundaryPositions = CompiledFontAdvanceModel.buildCompiledCharBoundaryPositions(this.format, this.chars, this.charBoundaryPositions, this.isNewline,
			this.shapingSettings);
	}
}

final class GlyphRunStruct {
	public var width:Float;
	public var chars:String;
	public var attachment:Null<TextInlineAttachment>;
	public var format:RichTextFormat;
	public var glyphs:Array<Glyph>;
	public var info:Array<HBGlyphInfo>;
	public var metrics:Array<HBGlyphPosition>;
	public var isNewline:Bool;
	public var glyphAdvances:Array<Float>;
	public var glyphXOffsets:Array<Float>;
	public var glyphYOffsets:Array<Float>;
	public var charBoundaryPositions:Array<Float>;
	public var compiledCharBoundaryPositions:Array<Float>;
	public var parent:TextSegment;
	public var version:Int;
	public var sourceRun:GlyphRun;
	public var sourceCharStart:Int;
	public var sourceCharEnd:Int;
	public var sourceGlyphStart:Int;
	public var sourceGlyphEnd:Int;
	public var sourceRawBaseX:Float;
	public var sourceCompiledBaseX:Float;
	public var charBoundaryGlyphOffsets:Array<Int>;
	public var glyphBoundaryCharOffsets:Array<Int>;
	public var shapingSettings:TextShapingSettings;
	public var direction:HBDirection;

	public function new(chars:String, format:RichTextFormat, glyphs:Array<Glyph>, metrics:Array<HBGlyphPosition>, info:Array<HBGlyphInfo>, isNewline:Bool,
			?shapingSettings:TextShapingSettings, ?attachment:TextInlineAttachment, ?direction:HBDirection) {
		this.width = 0.0;
		this.chars = chars;
		this.attachment = attachment;
		this.format = format;
		this.glyphs = glyphs;
		this.info = info;
		this.metrics = metrics;
		this.isNewline = isNewline;
		this.glyphAdvances = null;
		this.glyphXOffsets = null;
		this.glyphYOffsets = null;
		this.charBoundaryPositions = null;
		this.compiledCharBoundaryPositions = null;
		this.parent = null;
		this.version = 0;
		this.sourceRun = null;
		this.sourceCharStart = 0;
		this.sourceCharEnd = 0;
		this.sourceGlyphStart = 0;
		this.sourceGlyphEnd = 0;
		this.sourceRawBaseX = 0.0;
		this.sourceCompiledBaseX = 0.0;
		this.charBoundaryGlyphOffsets = null;
		this.glyphBoundaryCharOffsets = null;
		this.shapingSettings = TextShapingSettings.resolve(shapingSettings);
		this.direction = direction == null ? this.shapingSettings.resolveFallbackRunDirection() : direction;
	}
}
