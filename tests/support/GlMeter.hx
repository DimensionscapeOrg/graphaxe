package support;

#if (js && html5)
import haxe.ds.ObjectMap;

/**
 * Counts what a WebGL context is really told, whatever the library calls it: draws, bytes of texture and of vertices
 * sent, and how much texture there is on the card. It sits between Lime and the browser, so a rewrite of what is above
 * can't change what a number here means.
 */
class GlMeter {
	public var draws(default, null):Int = 0;
	/** Triangles' corners drawn, copies of instances included. **/
	public var corners(default, null):Int = 0;
	public var textureUploads(default, null):Int = 0;
	public var textureBytes(default, null):Int = 0;
	/** The same since the beginning, which `reset` leaves alone. **/
	public var allTextureBytes(default, null):Int = 0;
	/** Bytes of vertices, indices and whatever else goes to buffers. **/
	public var bufferBytes(default, null):Int = 0;
	/** Bytes of texture there are now, without mip levels' rounding. **/
	public var textureMemory(get, never):Int;
	public var textures(get, never):Int;
	/** The most textures any draw since `reset` could read, told by the units it set. **/
	public var programs(default, null):Int = 0;

	final native:Dynamic;
	final levels = new ObjectMap<Dynamic, Map<String, Int>>();
	final bound = new Map<String, Dynamic>();
	var unit:Int = 0;

	public function new(native:Dynamic) {
		this.native = native;
		on("activeTexture", args -> unit = args[0]);
		on("bindTexture", args -> {
			bound.set(unit + ":" + args[0], args[1]);
			if (args[1] != null && !levels.exists(args[1])) levels.set(args[1], []);
		});
		on("deleteTexture", args -> if (args[0] != null) {
			levels.remove(args[0]);
			for (key => texture in bound) if (texture == args[0]) bound.remove(key);
		});
		on("texImage2D", args -> if (args.length >= 9) {
			var bytes = area(args[3], args[4]) * pixel(args[6], args[7]);
			hold(args[0], args[1], bytes);
			if (args[8] != null) sent(bytes);
		});
		on("texImage3D", args -> {
			var bytes = area(args[3], args[4], args[5]) * pixel(args[7], args[8]);
			hold(args[0], args[1], bytes);
			if (args[9] != null) sent(bytes);
		});
		on("texStorage2D", args -> for (level in 0...args[1]) hold(args[0], level, 4 * area(most(args[3] >> level), most(args[4] >> level))));
		on("texStorage3D", args -> for (level in 0...args[1]) hold(args[0], level, 4 * area(most(args[3] >> level), most(args[4] >> level), args[5])));
		on("texSubImage2D", args -> if (args.length >= 9 && args[8] != null) sent(area(args[4], args[5]) * pixel(args[6], args[7])));
		on("texSubImage3D", args -> if (args.length >= 11 && args[10] != null) sent(area(args[5], args[6], args[7]) * pixel(args[8], args[9])));
		on("compressedTexImage2D", args -> if (args[6] != null) {
			hold(args[0], args[1], args[6].byteLength);
			sent(args[6].byteLength);
		});
		on("compressedTexSubImage2D", args -> if (args[7] != null) sent(args[7].byteLength));
		on("compressedTexSubImage3D", args -> if (args[9] != null) sent(args[9].byteLength));
		on("bufferData", args -> if (args[1] != null && !Std.isOfType(args[1], Float)) bufferBytes += part(args, 3));
		on("bufferSubData", args -> if (args[2] != null) bufferBytes += part([args[0], args[2], args[2], args[3], args[4]], 3));
		on("drawArrays", args -> drawn(args[2], 1));
		on("drawElements", args -> drawn(args[1], 1));
		on("drawRangeElements", args -> drawn(args[3], 1));
		on("drawArraysInstanced", args -> drawn(args[2], args[3]));
		on("drawElementsInstanced", args -> drawn(args[1], args[4]));
		on("useProgram", _ -> programs++);
		// WebGL 1 has these apart
		instancing = native.getExtension("ANGLE_instanced_arrays");
		if (instancing != null) {
			on("drawArraysInstancedANGLE", args -> drawn(args[2], args[3]), instancing);
			on("drawElementsInstancedANGLE", args -> drawn(args[1], args[4]), instancing);
		}
	}

	/** Starts the counts over. What is on the card is still there. **/
	public function reset():Void draws = corners = textureUploads = textureBytes = bufferBytes = programs = 0;

	/** After a lost context, nothing is on the card. **/
	public function lost():Void {
		for (texture in [for (texture in levels.keys()) texture]) levels.remove(texture);
		bound.clear();
	}

	/** Puts the context back as it was. **/
	public function dispose():Void for (one in replaced) js.Syntax.code("delete {0}[{1}]", one.of, one.name);

	final instancing:Dynamic;
	final replaced:Array<{of:Dynamic, name:String}> = [];

	function on(name:String, note:Array<Dynamic>->Void, ?of:Dynamic):Void {
		if (of == null) of = native;
		var original:Dynamic = Reflect.field(of, name);
		if (original == null) return;
		replaced.push({of: of, name: name});
		Reflect.setField(of, name, Reflect.makeVarArgs((args:Array<Dynamic>) -> {
			note(args);
			return Reflect.callMethod(of, original, args);
		}));
	}

	function hold(target:Int, level:Int, bytes:Int):Void {
		// The faces of a cube are bound as one, and there are none here
		var texture = bound.get(unit + ":" + target);
		if (texture != null) levels.get(texture).set(target + ":" + level, bytes);
	}

	function sent(bytes:Int):Void {
		textureUploads++;
		textureBytes += bytes;
		allTextureBytes += bytes;
	}

	function drawn(count:Int, instances:Int):Void {
		draws++;
		corners += count * instances;
	}

	function get_textureMemory():Int {
		var all = 0;
		for (texture in levels) for (bytes in texture) all += bytes;
		return all;
	}

	/** The bytes of each texture there is, for a test to say when there are too many. **/
	public function sizes():Array<Int> return [for (texture in levels) {
		var all = 0;
		for (bytes in texture) all += bytes;
		all;
	}];

	function get_textures():Int return Lambda.count([for (texture in levels) if (texture.iterator().hasNext()) texture]);

	/** `texImage2D` and its like take a view, and perhaps where in it to begin and how many of it to take. **/
	static function part(args:Array<Dynamic>, offset:Int):Int {
		var view:Dynamic = args[1], size:Int = view.BYTES_PER_ELEMENT != null ? view.BYTES_PER_ELEMENT : 1, from:Int = args[offset] != null ? args[offset] : 0;
		var count:Int = args[offset + 1] != null && args[offset + 1] != 0 ? args[offset + 1] : Std.int(view.byteLength / size) - from;
		return count * size;
	}

	static function pixel(format:Int, type:Int):Int {
		// Bytes, but for the few kinds of number that aren't
		var size = switch (type) {
			case 0x1406 | 0x1404 | 0x1405: 4;
			case 0x140B | 0x1402 | 0x1403: 2;
			default: 1;
		}
		return size * switch (format) {
			case 0x1906 | 0x1909 | 0x1903 | 0x1902: 1;
			case 0x190A | 0x8227: 2;
			case 0x1907: 3;
			default: 4;
		}
	}

	static inline function area(width:Int, height:Int, depth:Int = 1):Int return width * height * depth;

	static inline function most(size:Int):Int return size > 0 ? size : 1;
}
#else
/** Lime calls the driver itself outside a browser, and nothing can sit between them: these stay 0. **/
class GlMeter {
	public final draws = 0;
	public final corners = 0;
	public final textureUploads = 0;
	public final textureBytes = 0;
	public final allTextureBytes = 0;
	public final bufferBytes = 0;
	public final textureMemory = 0;
	public final textures = 0;

	public function new(_:Dynamic) {}

	public function reset():Void {}

	public function lost():Void {}

	public function dispose():Void {}
}
#end
