package support;

import gx.text.TextField;
import gx.text.TextFormat;
import gx.text.TextFieldAutoSize;

/** Initialized-native-app oracle, without a test-runner event loop or bootstrap dependency. */
@:access(gx.text.TextField)
@:access(gx.text._internal.renderer.TilemapTextRenderer)
@:access(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
class TextIncrementalOracle {
	var assertions:Int=0;
	var failures:Array<String>=[];
	var label:String='initial';
	function new() {}
	function check(value:Bool, message:String):Void {
		assertions++; if (!value && failures.length < 20) failures.push(label+': '+message);
	}
	function near(expected:Float,actual:Float,message:String):Void { check(Math.abs(expected-actual) < 0.0001,message+' expected '+expected+' actual '+actual); }
	public static function run():Dynamic {
		var oracle=new TextIncrementalOracle();
		var field:TextField=null;
		var samples:Array<Dynamic>=[];
		try {
			field=new TextField(180,220,'unchanged first line\nchanged middle\nunchanged last',new TextFormat('Arial',18,0x66AACC,'left','top'));
			field.format.underline=true; field.border=true;
			var first=field._sharedTextLayout.lineBoxes[0], firstRun=field._sharedTextEngine.spanTree.last.lastSegment.runs[0];
			field.text='unchanged first line\nchanged center\nunchanged last';
			oracle.check(first == field._sharedTextLayout.lineBoxes[0],'retained line identity');
			oracle.check(firstRun == field._sharedTextEngine.spanTree.last.lastSegment.runs[0],'retained shaping identity');
			oracle.check(field._sharedTextRenderer._renderer._lastReusedLineCount > 0,'retained glyph prefix');
			oracle.check(field._sharedTextRenderer._renderer._lastReusedSuffixLineCount > 0,'retained glyph suffix');
			oracle.compareFresh(field);
			var previousTail=field._sharedTextLayout.lineBoxes[field._sharedTextLayout.lineBoxes.length-1];
			var oldY=previousTail.y, oldBaseline=previousTail.baselineY;
			field.text='unchanged first line\nchanged center\n\nunchanged last';
			var nextTail=field._sharedTextLayout.lineBoxes[field._sharedTextLayout.lineBoxes.length-1];
			oracle.check(field._sharedTextRenderer._renderer._lastReusedSuffixLineCount > 0,'relocated glyph suffix: line '+(previousTail == nextTail)+' y '+(nextTail.y-oldY)+' baseline '+(nextTail.baselineY-oldBaseline));
			oracle.label='relocated suffix'; oracle.compareFresh(field);
			var values=['unchanged first line\nchanged center!\nunchanged last','unchanged first line\n\nchanged center\nunchanged last',
				'unchanged first line\nchangedcenter\nunchanged last','unchanged first line\nchangedcenter\nunchanged last\n',
				'unchanged first line\nchangedcenter\nunchanged last\nΩЖλ fi ffi AVATAR e\u0301 שלום مرحبا',
				'unchanged first line\nchangedcenter\nunchanged last\nΩЖλ ffi fi AVATAR e\u0301 שלום مرحبا',
				'\n','\n\n','','AVATAR','AVATARS','a\nb','a\nx\nb','a\nb','a\n','a'];
			for (index in 0...values.length) { oracle.label='case '+index; field.text=values[index]; oracle.compareFresh(field); }
			field.text='stable heading\nold beginning\nsame middle\nold ending\nstable tail';
			field.text='stable heading\nnew beginning\nsame middle\nnew ending\nstable tail';
			oracle.label='multiple changed paragraphs'; oracle.compareFresh(field);
			field.text='first stable\nsecond changing';
			field.format.color=0xFFEEAA; field.text='first stable\nsecond changed'; oracle.label='color then text'; oracle.compareFresh(field);
			// Deterministic edits cross paragraph boundaries, repeated text, clusters and newlines.
			field.text='first stable\nsecond paragraph\nthird paragraph';
			var seed=1701;
			var inserts=['A',' ','\n','Ω','fi','e\u0301','x\ny','','\n\n','tail'];
			for (iteration in 0...100) {
				seed=(seed*1103515245+12345)&0x7FFFFFFF; var start=seed%(field.text.length+1);
				seed=(seed*1103515245+12345)&0x7FFFFFFF; var removed=seed%4;
				var end=Std.int(Math.min(field.text.length,start+removed));
				field.text=field.text.substring(0,start)+inserts[iteration%inserts.length]+field.text.substring(end);
				oracle.label='edit '+iteration; oracle.compareFresh(field);
			}
			for (align in ['left','center','right']) {
				field.format.horizontalAlign=align; field.autoSize=cast align;
				field.text='alpha\nbeta'; field.text='alpha\nbeta extended'; oracle.label='auto '+align; oracle.compareFresh(field);
			}
			field.autoSize=TextFieldAutoSize.NONE; field.width=640; field.height=1800;
			field.format.horizontalAlign='left'; field.format.verticalAlign='top'; field.format.underline=true;
			var rows=[for (i in 0...64) 'Row '+i+' / AVATAR fi ffi stable glyphs'];
			var documents:Array<String>=[];
			for (variant in 0...2) { var copy=rows.copy(); copy[32]='Row 32 / varying '+(variant == 0 ? 'Alpha' : 'Omega'); documents.push(copy.join('\n')); }
			field.text=documents[0]; field.text=documents[1];
			oracle.label='long suffix'; oracle.check(field._sharedTextRenderer._renderer._lastReusedSuffixLineCount == 31,'31 suffix lines reused');
			oracle.compareFresh(field);
			var batch=field._sharedTextRenderer._renderer._textMeshLayer.primaryContentBatch, data=batch.vertexData;
			function measure(reuse:Bool):Float {
				var start=haxe.Timer.stamp();
				for (i in 0...128) {
					if (!reuse) field._sharedTextRenderer._renderer._invalidateLineGeometry();
					field.text=documents[i%2];
				}
				return (haxe.Timer.stamp()-start)*1000000/128;
			}
			measure(false); measure(true);
			for (pair in 0...7) {
				var retained:Float, emission:Float;
				if (pair%2 == 0) { retained=measure(true); emission=measure(false); }
				else { emission=measure(false); retained=measure(true); }
				samples.push({retainedMicroseconds:retained,fullEmissionMicroseconds:emission});
			}
			field.text=documents[0];
			oracle.check(data == field._sharedTextRenderer._renderer._textMeshLayer.primaryContentBatch.vertexData,'long edit retains vertex storage');
		} catch (error:Dynamic) { oracle.failures.push(oracle.label+': '+Std.string(error)); }
		if (field != null) field.dispose();
		return {success:oracle.failures.length == 0,assertions:oracle.assertions,details:oracle.failures,samples:samples};
	}
	function compareFresh(field:TextField):Void {
		var fresh=new TextField(field.width,field.height,field.text,field.format.clone());
		try {
			fresh.autoSize=field.autoSize; fresh.wordWrap=field.wordWrap; fresh.border=field.border;
			near(fresh.textBounds.x,field.textBounds.x,'bounds x'); near(fresh.textBounds.y,field.textBounds.y,'bounds y');
			near(fresh.textBounds.width,field.textBounds.width,'bounds width'); near(fresh.textBounds.height,field.textBounds.height,'bounds height');
			if (field.text != '') {
				check(fresh.numLines == field.numLines,'line count');
				for (i in 0...fresh.numLines) {
					var expected=fresh._sharedTextLayout.lineBoxes[i], actual=field._sharedTextLayout.lineBoxes[i];
					check(expected.text == actual.text,'line text '+i); check(expected.startIndex == actual.startIndex,'line start '+i);
					near(expected.width,actual.width,'line width '+i); near(expected.baselineY,actual.baselineY,'baseline '+i);
				}
				var actual=field._sharedTextRenderer._renderer._textMeshLayer.primaryContentBatch;
				var expected=fresh._sharedTextRenderer._renderer._textMeshLayer.primaryContentBatch;
				check((expected == null || expected.numVertices == 0) == (actual == null || actual.numVertices == 0),'empty geometry');
				if (expected != null && actual != null) {
					check(expected.numVertices == actual.numVertices,'vertex count');
					for (i in 0...expected.vertexData.numVertices*expected.vertexData.format.stride)
						near(expected.vertexData.rawData[i],actual.vertexData.rawData[i],'vertex attribute '+i);
				}
			}
		} catch (error:Dynamic) { fresh.dispose(); throw error; }
		fresh.dispose();
	}
}
