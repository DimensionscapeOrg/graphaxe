package gx.textures._internal;

import gx.errors.ArgumentError;
import gx.errors.StateError;
import haxe.ds.IntMap;
import gx.textures.TextureArrayFamily;

class TextureArrayLayerAllocator {
	private static var _nextAnonymousFamilyId:Int = 0;

	public var family(default, null):TextureArrayFamily;

	private var _freeLayers:Array<Int>;
	private var _nextLayer:Int = 0;
	private var _allocated:IntMap<Bool> = new IntMap();
	public var activeLayerCount(default, null):Int = 0;
	public var retired(default, null):Bool = false;
	/** Whether a page more fits in the family without its storage being made anew. */
	public var hasRoom(get, never):Bool;

	/** Hands out the layers of a family of a set size, or with `capacity` 0 of one that grows. */
	public function new(familyId:String, capacity:Int = 0) {
		if (familyId == null || familyId.length == 0) {
			throw new ArgumentError("TextureArrayLayerAllocator family id must not be empty.");
		}

		family = new TextureArrayFamily(familyId, capacity);
		_freeLayers = [];
	}

	private function get_hasRoom():Bool return !retired && (family.capacity == 0 || activeLayerCount < family.capacity);

	public function allocate():Int {
		if (retired || family == null) throw new StateError("Cannot allocate from a retired texture-array allocator.");
		var layer:Int = _freeLayers.length > 0 ? _freeLayers.pop() : _nextLayer++;
		_allocated.set(layer, true);
		activeLayerCount++;
		return layer;
	}

	public function release(layer:Int):Void {
		if (!_allocated.remove(layer)) {
			return;
		}
		activeLayerCount--;
		if (retired) {
			if (activeLayerCount == 0) dispose();
		} else _freeLayers.push(layer);
	}

	/** Stop allocating, but retain family membership until existing reservations release. */
	public function retire():Void {
		retired = true;
		_freeLayers = [];
		if (activeLayerCount == 0) dispose();
	}

	public function dispose():Void {
		retired = true;
		if (family != null) {
			family.dispose();
			family = null;
		}
		_freeLayers = [];
		_nextLayer = 0;
		_allocated = new IntMap();
		activeLayerCount = 0;
	}

	public static function buildAnonymousFamilyId(prefix:String):String {
		if (prefix == null || prefix.length == 0) {
			throw new ArgumentError("TextureArrayLayerAllocator family prefix must not be empty.");
		}

		var familyId:Int = _nextAnonymousFamilyId++;
		return prefix + "-" + familyId;
	}
}
