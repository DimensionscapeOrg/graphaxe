package gx.text.engine;

import gx.text.engine.TextSpan;
import gx.text.RichTextFormat;
import gx.text.engine.TextShapingSettings;

@:forward
abstract TextSegment(TextSegmentStruct) {
	public var lastRun(get, never):GlyphRun;
	public var firstRun(get, never):GlyphRun;

	private inline function get_lastRun():GlyphRun {
		if (this.runs.length > 0) {
			return this.runs[this.runs.length - 1];
		}

		return null;
	}

	private inline function get_firstRun():GlyphRun {
		if (this.runs.length > 0) {
			return this.runs[0];
		}

		return null;
	}

	public inline function remove(run:GlyphRun):Void {
		this.runs.remove(run);
	}

	public #if !debug inline #end function add(run:GlyphRun):Void {
		this.runs.push(run);

		this.length += run.length;
		run.parent = (cast this : TextSegment);
	}

	public #if !debug inline #end function insert(position:Int, run:GlyphRun):Void {
		this.runs.insert(position, run);
		this.length += run.length;
		run.parent = (cast this : TextSegment);
	}

	public inline function append(text:String, isSpace:Bool = false):GlyphRun {
		var run:GlyphRun = lastRun;
		run.chars += text;
		var n:Int = text.length;

		if (isSpace) {
			run.chars += " ";
			n++;
		}

		this.length += n;
		return run;
	}

	public inline function normalizeRuns():Void {
		var normalizedRuns:Array<GlyphRun> = [];

		for (i in 0...this.runs.length) {
			var run:GlyphRun = this.runs[i];
			if (run.length == 0) {
				continue;
			}

			var previousRun:GlyphRun = normalizedRuns.length > 0 ? normalizedRuns[normalizedRuns.length - 1] : null;
			if (previousRun != null && !previousRun.hasAttachment && !run.hasAttachment && !previousRun.isSpace && !previousRun.isNewline && !run.isSpace && !run.isNewline
				&& previousRun.direction == run.direction
				&& TextShapingSettings.equals(previousRun.shapingSettings, run.shapingSettings)
				&& RichTextFormat.equals(previousRun.format, run.format)) {
				previousRun.concat(run);
				continue;
			}

			run.parent = (cast this : TextSegment);
			normalizedRuns.push(run);
		}

		this.runs = normalizedRuns;
	}

	public inline function compactRuns():Void {
		var compactedRuns:Array<GlyphRun> = [];

		for (i in 0...this.runs.length) {
			var run:GlyphRun = this.runs[i];
			if (run.length == 0) {
				continue;
			}

			run.parent = (cast this : TextSegment);
			compactedRuns.push(run);
		}

		this.runs = compactedRuns;
	}

	public inline function replaceRunRange(startRunIndex:Int, removeCount:Int, replacementRuns:Array<GlyphRun>, lengthDelta:Int):Void {
		var existingRuns:Array<GlyphRun> = this.runs;
		var replacementCount:Int = replacementRuns == null ? 0 : replacementRuns.length;
		var newRuns:Array<GlyphRun> = [];

		for (i in 0...startRunIndex) {
			newRuns.push(existingRuns[i]);
		}

		for (i in 0...replacementCount) {
			var run:GlyphRun = replacementRuns[i];
			if (run == null || run.length == 0) {
				continue;
			}

			run.parent = (cast this : TextSegment);
			newRuns.push(run);
		}

		var tailStartIndex:Int = startRunIndex + removeCount;
		for (i in tailStartIndex...existingRuns.length) {
			newRuns.push(existingRuns[i]);
		}

		this.runs = newRuns;
		this.length += lengthDelta;
		this.lastSearchedRunIndex = -1;
	}

	public function normalizeAround(runIndex:Int):Void {
		if (this.runs.length <= 1) {
			return;
		}

		var startIndex:Int = runIndex;
		if (startIndex < 0) {
			startIndex = 0;
		}
		if (startIndex >= this.runs.length) {
			startIndex = this.runs.length - 1;
		}
		if (startIndex > 0) {
			startIndex--;
		}

		var i:Int = startIndex;
		while (i < this.runs.length - 1) {
			var current:GlyphRun = this.runs[i];
			var next:GlyphRun = this.runs[i + 1];

			if (current.length == 0) {
				this.runs.splice(i, 1);
				continue;
			}

			if (next.length == 0) {
				this.runs.splice(i + 1, 1);
				continue;
			}

			if (!current.hasAttachment && !next.hasAttachment && !current.isSpace && !current.isNewline && !next.isSpace && !next.isNewline
				&& current.direction == next.direction
				&& TextShapingSettings.equals(current.shapingSettings, next.shapingSettings)
				&& RichTextFormat.equals(current.format, next.format)) {
				current.concat(next);
				this.runs.splice(i + 1, 1);
				continue;
			}

			i++;
			if (i > runIndex + 1) {
				break;
			}
		}

		this.lastSearchedRunIndex = -1;
	}

	public inline function recalculateLength():Int {
		var totalLength:Int = 0;
		for (i in 0...this.runs.length) {
			var run:GlyphRun = this.runs[i];
			run.parent = (cast this : TextSegment);
			totalLength += run.length;
		}

		this.length = totalLength;
		return totalLength;
	}

	public inline function getGlyphRunByIndex(index:Int):GlyphRun {
		var runs = this.runs;
		var runsLength = runs.length;
		var localIndex = index - this.index;

		if (localIndex < 0 || runsLength == 0) {
			return null;
		}

		var runStartIndex = 0;
		var run:GlyphRun = null;

		for (i in 0...runsLength) {
			run = runs[i];
			var runEndIndex = runStartIndex + run.length;
			if (localIndex >= runStartIndex && localIndex < runEndIndex) {
				this.lastSearchedRunIndex = i;
				break;
			}
			runStartIndex = runEndIndex;
			run = null;
		}

		if (run != null) {
			return run;
		}

		if (localIndex == this.length) {
			var lastIndex = runsLength - 1;
			this.lastSearchedRunIndex = lastIndex;
			return runs[lastIndex];
		}

		return null;
	}

	public inline function new(index:Int, ?runs:Array<GlyphRun>) {
		this = new TextSegmentStruct(index, runs);
	}
}

final class TextSegmentStruct {
	public var index:Int;
	public var length:Int;
	public var runs:Array<GlyphRun>;
	public var parent:TextSpan;
	public var lastSearchedRunIndex:Int;

	public inline function new(index:Int, ?runs:Array<GlyphRun>) {
		this.index = index;
		this.length = 0;
		this.runs = (runs == null) ? [] : runs;
		this.parent = null;
		this.lastSearchedRunIndex = -1;
	}
}
