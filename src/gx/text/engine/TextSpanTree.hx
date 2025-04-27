package gx.text.engine;

import gx.errors.RangeError;
import gx.text.engine.TextSpan;
import gx.text.engine.TextSegment;
import gx.text.RichTextFormat;

abstract TextSpanTree(Array<TextSpan>) {
	public var last(get, never):TextSpan;

	public var length(get, never):Int;

	private inline function get_length():Int {
		return this.length;
	}

	private inline function get_last():TextSpan {
		if (this.length > 0) {
			return this[this.length - 1];
		}

		return null;
	}

	public inline function new() {
		this = [];
	}

	public inline function clear():Void {
		this.splice(0, this.length);
	}

	public function reindex():Void {
		var spanStartIndex:Int = 0;

		for (i in 0...this.length) {
			var span:TextSpan = this[i];
			span.index = spanStartIndex;

			var segmentStartIndex:Int = spanStartIndex;
			for (j in 0...span.segments.length) {
				var segment:TextSegment = span.segments[j];
				segment.parent = span;
				segment.index = segmentStartIndex;
				segment.lastSearchedRunIndex = -1;
				segmentStartIndex += segment.recalculateLength();
			}

			spanStartIndex = segmentStartIndex;
		}
	}

	public inline function refreshMetadata():Void {
		if (this.length == 0) {
			return;
		}

		if (this.length == 1) {
			var span:TextSpan = this[0];
			span.index = 0;

			var segmentStartIndex:Int = 0;
			for (j in 0...span.segments.length) {
				var segment:TextSegment = span.segments[j];
				segment.parent = span;
				segment.index = segmentStartIndex;
				segment.lastSearchedRunIndex = -1;
				segmentStartIndex += segment.recalculateLength();
			}

			return;
		}

		reindex();
	}

	public function getSpanIndexByCharIndex(index:Int, allowEnd:Bool = false):Int {
		if (this.length == 0) {
			return -1;
		}

		for (i in 0...this.length) {
			var span:TextSpan = this[i];
			if (span.containsIndex(index, allowEnd)) {
				if (!allowEnd || index < span.endIndex || i == this.length - 1) {
					return i;
				}

				return i + 1;
			}

			if (index < span.startIndex) {
				return i;
			}
		}

		return allowEnd ? this.length : this.length - 1;
	}

	public inline function getSpanByCharIndex(index:Int, allowEnd:Bool = false):TextSpan {
		var spanIndex:Int = getSpanIndexByCharIndex(index, allowEnd);
		if (spanIndex < 0 || spanIndex >= this.length) {
			return null;
		}

		return this[spanIndex];
	}

	public function splitSpanAt(index:Int):Int {
		if (this.length == 0) {
			return -1;
		}

		if (index <= 0) {
			return 0;
		}

		var documentLength:Int = this[this.length - 1].endIndex;
		if (index >= documentLength) {
			return this.length;
		}

		for (i in 0...this.length) {
			var span:TextSpan = this[i];
			if (index == span.startIndex) {
				return i;
			}

			if (index == span.endIndex) {
				return i + 1;
			}

			if (span.containsIndex(index)) {
				var rightSpan:TextSpan = span.split(index);
				if (rightSpan != null) {
					this.insert(i + 1, rightSpan);
					refreshMetadata();
				}
				return i + 1;
			}
		}

		return this.length;
	}

	public function splitRangeBoundaries(startIndex:Int, endIndex:Int):{ startSpanIndex:Int, endSpanIndex:Int } {
		var resolvedStartIndex:Int = splitSpanAt(startIndex);
		var resolvedEndIndex:Int = splitSpanAt(endIndex);
		return {
			startSpanIndex: resolvedStartIndex,
			endSpanIndex: resolvedEndIndex
		};
	}

	public function mergeAdjacentEquivalentSpans():Void {
		if (this.length <= 1) {
			return;
		}

		var didMerge:Bool = false;
		var i:Int = 0;
		while (i < this.length - 1) {
			var left:TextSpan = this[i];
			var right:TextSpan = this[i + 1];
			if (!RichTextFormat.equals(left.format, right.format)) {
				i++;
				continue;
			}

			var mergedSegments:Array<TextSegment> = [];
			for (segment in left.segments) {
				mergedSegments.push(segment);
			}
			for (segment in right.segments) {
				mergedSegments.push(segment);
			}
			left.segments = mergedSegments;
			this.splice(i + 1, 1);
			didMerge = true;
		}

		if (didMerge) {
			refreshMetadata();
		}
	}

	public function removeEmptySpans(keepSingleRoot:Bool = true):Void {
		var i:Int = this.length - 1;
		while (i >= 0) {
			var span:TextSpan = this[i];
			if (span == null || span.length > 0) {
				i--;
				continue;
			}

			if (keepSingleRoot && this.length == 1) {
				if (span.segments.length == 0) {
					span.add(new TextSegment(0));
				}
				span.segments[0].runs = [];
				span.segments[0].length = 0;
				span.segments[0].index = 0;
				span.segments[0].lastSearchedRunIndex = -1;
				return;
			}

			this.splice(i, 1);
			i--;
		}

		if (this.length == 0 && keepSingleRoot) {
			var span:TextSpan = new TextSpan(0, RichTextFormat.defaultTextFormat.cloneResolved());
			span.add(new TextSegment(0));
			this.push(span);
		}

		refreshMetadata();
	}

	public function deleteGlyphsByRange(startIndex:Int, endIndex:Int):Void {
		if (startIndex < 0 || endIndex <= startIndex) {
			throw new RangeError("Invalid range for deleteGlyphsByRange: startIndex = " + startIndex + ", endIndex = " + endIndex);
		}

		var cumulativeIndex:Int = 0;

		for (i in 0...this.length) {
			var span:TextSpan = this[i];

			// Process every segment in this span whose absolute range
			// [segment.index, segment.index + segment.length) intersects the
			// deletion range [startIndex, endIndex). A deletion range can span
			// multiple segments, so we cannot rely on the single segment that
			// happens to contain startIndex. A segment beginning exactly at
			// endIndex (segment.index == endIndex) has nothing to delete and is
			// correctly skipped by the segmentStartIndex < endIndex guard.
			for (s in 0...span.segments.length) {
				var segment:TextSegment = span.segments[s];
				var segmentStartIndex:Int = segment.index;
				var segmentEndIndex:Int = segmentStartIndex + segment.length;

				if (segmentEndIndex <= startIndex || segmentStartIndex >= endIndex) {
					continue;
				}

				var runsToRemove:Array<Int> = [];
				var localIndex:Int = segment.index;

				for (j in 0...segment.runs.length) {
					var glyphRun:GlyphRun = segment.runs[j];
					var runStartIndex:Int = localIndex;
					var runEndIndex:Int = runStartIndex + glyphRun.length;

					if (runEndIndex <= startIndex) {
						localIndex = runEndIndex;
						continue;
					}

					if (runStartIndex >= endIndex) {
						break;
					}

					if (runStartIndex < startIndex && runEndIndex > endIndex) {
						//trace("deletion overlaps the middle of this run");
						// Case 1: Deletion range is fully within the run
						glyphRun.trim(startIndex - runStartIndex, endIndex - runStartIndex);
						break;
					} else if (runStartIndex < startIndex) {
						//trace("Deletion overlapsthe end of this run");
						// Case 2: Deletion overlaps the end of this run
						glyphRun.crop(0, startIndex - runStartIndex);
					} else if (runEndIndex > endIndex) {
						//trace("Deletion overlaps the start of this run");
						// Case 3: Deletion overlaps the start of this run

						glyphRun.crop(endIndex - runStartIndex, glyphRun.length);

						if (glyphRun.isNewline) {
							glyphRun.isNewline = false;
							// lets merge this run with the run behind it if one exists
							var prevRun:GlyphRun = segment.runs[j - 1];

							if (prevRun != null) {
								// TODO: if prevrun is null lets check for another segment!

								if (!prevRun.isSpace) {
									prevRun.concat(glyphRun);
									runsToRemove.push(j);
								}
							}
						}
					} else {
						//trace("Entire run is within the deletion range");
						// Case 4: Entire run is within the deletion range
						runsToRemove.push(j);
					}

					localIndex = runEndIndex;
				}

				// Remove flagged runs
				for (k in 0...runsToRemove.length) {
					segment.runs.splice(runsToRemove[k] - k, 1); // Adjust index as runs are removed
				}
				segment.normalizeRuns();
				segment.recalculateLength();
			}

			cumulativeIndex += span.length;

			if (cumulativeIndex > endIndex) {
				break;
			}
		}

		refreshMetadata();
	}

	/* public #if !debug inline #end function deleteGlyphsByRange(startIndex:Int, endIndex:Int):Void {
		var flaggedForDeletion:Array<GlyphRun>;

		if (startIndex < 0 || endIndex <= startIndex) {
			return; // Invalid range, no action needed
		}

		var cumulativeIndex:Int = 0; // Tracks the cumulative index across spans

		// Iterate through spans to identify and delete the affected glyphs
		for (i in 0...this.length) {
			var span:TextSpan = this[i];
			var segment:TextSegment = span.getSegmentByIndex(startIndex);

			if (segment != null) {
				var localCumulativeIndex:Int = cumulativeIndex;
				var runsToRemove:Array<Int> = []; // Tracks runs that need to be removed

				for (j in 0...segment.runs.length) {
					var glyphRun:GlyphRun = segment.runs[j];
					var runStartIndex:Int = localCumulativeIndex;
					var runEndIndex:Int = runStartIndex + glyphRun.length;

					if (runEndIndex <= startIndex) {
						// Skip runs before the deletion range
						localCumulativeIndex = runEndIndex;
						continue;
					}

					if (runStartIndex >= endIndex) {
						// Stop if we are past the deletion range
						break;
					}

					if (runStartIndex < startIndex && runEndIndex > endIndex) {
						// Case 1: Deletion range is fully within the run
						glyphRun.trim(startIndex - runStartIndex, endIndex - runStartIndex);
						break;
					} else if (runStartIndex < startIndex) {
						// Case 2: Deletion overlaps the end of this run
						var endsWithSpace:Bool = false;
						if (glyphRun.chars.charAt(glyphRun.chars.length) == " ") {
							endsWithSpace = true;
						}

						glyphRun.crop(0, startIndex - runStartIndex);

						var nextRunIndex:Int = j + 1;
						var nextRun:GlyphRun = segment.runs[nextRunIndex];

						if (nextRun != null) {
							// TODO: if nextRun is null lets check for another segment!
							glyphRun.concat(nextRun);
							runsToRemove.push(nextRunIndex);
						}

					} else if (runEndIndex > endIndex) {
						// Case 3: Deletion overlaps the start of this run

						glyphRun.crop(endIndex - runStartIndex, glyphRun.length);

						if (glyphRun.isNewline) {
							glyphRun.isNewline = false;
							// lets merge this run with the run behind it if one exists
							var prevRun:GlyphRun = segment.runs[j - 1];

							if (prevRun != null) {
								// TODO: if prevrun is null lets check for another segment!
								prevRun.concat(glyphRun);
								runsToRemove.push(j);
							}
						}
					} else {
						// Case 4: Entire run is within the deletion range
						runsToRemove.push(j);
					}

					// Update cumulative index for the next run
					localCumulativeIndex = runEndIndex;
				}

				// Remove all marked runs using a while loop (in reverse order)
				var removeIndex:Int = runsToRemove.length - 1;
				while (removeIndex >= 0) {
					segment.runs.splice(runsToRemove[removeIndex], 1);
					removeIndex--;
				}
			}

			// Update the global cumulative index
			cumulativeIndex += span.length;

			// Stop if we've already covered the deletion range
			if (cumulativeIndex > endIndex) {
				break;
			}
		}
	}*/
	public inline function getGlyphRunByIndex(index:Int):GlyphRun {
		var run:GlyphRun = null;
		for (i in 0...this.length) {
			var span:TextSpan = this[i];

			var segment:TextSegment = span.getSegmentByIndex(index);
			if (segment != null) {
				run = segment.getGlyphRunByIndex(index);
				break;
			}
		}

		return run;
	}

	public function getGlyphRunsByRange(startIndex:Int, endIndex:Int):Array<GlyphRun> {
		var runs:Array<GlyphRun> = [];
		var cumulativeIndex:Int = 0;

		// Iterate through all spans in the TextSegment
		for (i in 0...this.length) {
			var span:TextSpan = this[i];

			// Check if the span contains the range
				var segment:TextSegment = span.getSegmentByIndex(startIndex);
				if (segment != null) {
					var localCumulativeIndex:Int = segment.index;

				// Iterate through all GlyphRuns in the segment
				for (glyphRun in segment.runs) {
					var runStartIndex:Int = localCumulativeIndex;
					var runEndIndex:Int = runStartIndex + glyphRun.length;

					// Check if the run is within the specified range
					if (runEndIndex > startIndex && runStartIndex < endIndex) {
						runs.push(glyphRun);
					}

					// Stop if we go beyond the range
					if (runStartIndex >= endIndex) {
						return runs;
					}

					// Update cumulative index
					localCumulativeIndex += glyphRun.length;
				}
			}

			// Update the global cumulative index
			cumulativeIndex += span.length;

			// Stop if we've already processed the range
			if (cumulativeIndex > endIndex) {
				break;
			}
		}

		return runs;
	}

	public inline function getGlyphRuns():Array<GlyphRun> {
		var array:Array<GlyphRun> = [];
		for (i in 0...length) {
			var span:TextSpan = this[i];
			for (j in 0...span.segments.length) {
				var segment:TextSegment = span.segments[j];
				for (k in 0...segment.runs.length) {
					var run:GlyphRun = segment.runs[k];
					array.push(run);
				}
			}
		}

		return array;
	}

	public inline function add(span:TextSpan):TextSpan {
		this.push(span);
		return span;
	}

	public inline function get(index:Int):TextSpan {
		return this[index];
	}

	public inline function set(index:Int, span:TextSpan):TextSpan {
		return this[index] = span;
	}

	public inline function remove(index:Int):TextSpan {
		return this.splice(index, 1)[0];
	}
}
