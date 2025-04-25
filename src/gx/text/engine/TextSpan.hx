package gx.text.engine;

import gx.text.engine.TextSegment;
import gx.text.engine.GlyphRun;
import gx.text.RichTextFormat;

@:forward
abstract TextSpan(TextSpanStruct) {

    public var startIndex(get, never):Int;
    public var endIndex(get, never):Int;
    public var lastSegment(get, never):TextSegment;
    public var length(get, never):Int;

    private inline function get_length():Int{
        var totalLength:Int = 0;
        for (i in 0...this.segments.length) {
            totalLength += this.segments[i].length;
        }
        return totalLength;
    }

    private inline function get_lastSegment():TextSegment{
        if(this.segments.length > 0){
          return this.segments[this.segments.length - 1];
        }
        return null;
    }

    private inline function get_startIndex():Int{
        return this.index;
    }

    private inline function get_endIndex():Int{
        return this.index + length;
    }


	public inline function new(index:Int, format:RichTextFormat, ?segments:Array<TextSegment>) {
		this = new TextSpanStruct(index, format, segments);
	}

	public inline function containsIndex(index:Int, allowEnd:Bool = false):Bool {
		if (allowEnd) {
			return index >= startIndex && index <= endIndex;
		}

		return index >= startIndex && index < endIndex;
	}

    public function getSegmentByIndex(index:Int):TextSegment {
        var min:Int = 0;
        var max:Int = this.segments.length - 1;
    
        while (min <= max) {
            var mid:Int = Std.int((min + max) / 2);
            var segment:TextSegment = this.segments[mid];
            if (index >= segment.index && index < segment.index + segment.length) {
                return segment;
            } else if (index < segment.index) {
                max = mid - 1;
            } else {
                min = mid + 1;
            }
        }
    
        return null;
    }

	public function split(index:Int):TextSpan {
		if (index <= startIndex || index >= endIndex) {
			return null;
		}

		var leftSegments:Array<TextSegment> = [];
		var rightSegments:Array<TextSegment> = [];

		for (segment in this.segments) {
			var segmentStartIndex:Int = segment.index;
			var segmentEndIndex:Int = segmentStartIndex + segment.length;
			if (index <= segmentStartIndex) {
				rightSegments.push(segment);
				continue;
			}

			if (index >= segmentEndIndex) {
				leftSegments.push(segment);
				continue;
			}

			var splitSegments = _splitSegment(segment, index);
			if (splitSegments.left != null && splitSegments.left.length > 0) {
				leftSegments.push(splitSegments.left);
			}
			if (splitSegments.right != null && splitSegments.right.length > 0) {
				rightSegments.push(splitSegments.right);
			}
		}

		this.segments = leftSegments;
		var rightSpan:TextSpan = new TextSpan(index, this.format == null ? null : this.format.cloneResolved());
		rightSpan.segments = rightSegments;
		return rightSpan;
	}

    public inline function add(segment:TextSegment):TextSegment{
        segment.parent = (cast this:TextSpan);
        this.segments.push(segment);
        return segment;
    }

	private static function _splitSegment(segment:TextSegment, splitIndex:Int):{ left:Null<TextSegment>, right:Null<TextSegment> } {
		var leftRuns:Array<GlyphRun> = [];
		var rightRuns:Array<GlyphRun> = [];
		var localRunStartIndex:Int = 0;
		var localSplitIndex:Int = splitIndex - segment.index;

		for (run in segment.runs) {
			var runStartIndex:Int = localRunStartIndex;
			var runEndIndex:Int = runStartIndex + run.length;
			if (localSplitIndex <= runStartIndex) {
				rightRuns.push(run);
			} else if (localSplitIndex >= runEndIndex) {
				leftRuns.push(run);
			} else {
				var leftLength:Int = localSplitIndex - runStartIndex;
				var rightStart:Int = localSplitIndex - runStartIndex;
				if (leftLength > 0) {
					leftRuns.push(run.sliceShaped(0, leftLength));
				}
				if (rightStart < run.length) {
					rightRuns.push(run.sliceShaped(rightStart, run.length));
				}
			}

			localRunStartIndex = runEndIndex;
		}

		var leftSegment:TextSegment = leftRuns.length > 0 ? new TextSegment(segment.index, leftRuns) : null;
		if (leftSegment != null) {
			leftSegment.recalculateLength();
		}

		var rightSegment:TextSegment = rightRuns.length > 0 ? new TextSegment(splitIndex, rightRuns) : null;
		if (rightSegment != null) {
			rightSegment.recalculateLength();
		}

		return {
			left: leftSegment,
			right: rightSegment
		};
	}
}

final class TextSpanStruct {
	public var index:Int;
	public var segments:Array<TextSegment>;
	public var format:RichTextFormat;

	public function new(index:Int, format:RichTextFormat, ?segments:Array<TextSegment>) {
		this.index = index;
		this.segments = (segments == null) ? [] : segments;
		this.format = format;
	}
}
