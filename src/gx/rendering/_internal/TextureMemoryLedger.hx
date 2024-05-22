package gx.rendering._internal;

import haxe.ds.ObjectMap;
import gx.rendering.TextureMemoryStats;

/** Allocation-time metadata, never a scan of mutable source definitions. */
@:dox(hide)
class TextureMemoryLedger {
	private var entries:ObjectMap<Dynamic,MemoryEntry>=new ObjectMap();
	private var stats=new TextureMemoryStats();
	public var totalBytes(get,never):Float;
	private inline function get_totalBytes():Float return stats.totalBytes;
	public function new() {}
	public function bytes(key:Dynamic):Float {
		var entry=key!=null ? entries.get(key) : null;return entry!=null ? entry.bytes : 0;
	}
	/** 0 sampled 2D, 1 array, 2 render target including attachments. */
	public function set(key:Dynamic,kind:Int,bytes:Float):Void {
		if(key==null || kind<0 || kind>2 || !Math.isFinite(bytes) || bytes<0)
			throw new gx.errors.ArgumentError("Invalid texture memory allocation.");
		var old=entries.get(key);
		if(old!=null && old.kind==kind && old.bytes==bytes)return;
		if(old!=null)remove(key);
		entries.set(key,{kind:kind,bytes:bytes});change(kind,bytes);
		stats.allocatedBytes+=bytes;
		stats.peakBytes=Math.max(stats.peakBytes,stats.totalBytes);
	}
	public function remove(key:Dynamic):Void {
		if(key==null)return;var old=entries.get(key);if(old==null)return;
		entries.remove(key);change(old.kind,-old.bytes);stats.releasedBytes+=old.bytes;
	}
	private function change(kind:Int,bytes:Float):Void {
		switch kind {case 0:stats.texture2DBytes+=bytes;case 1:stats.textureArrayBytes+=bytes;case 2:stats.renderTargetBytes+=bytes;}
		stats.totalBytes+=bytes;
	}
	public function invalidate():Void {
		stats.releasedBytes+=stats.totalBytes;
		stats.texture2DBytes=stats.textureArrayBytes=stats.renderTargetBytes=stats.totalBytes=0;
		stats.generation++;entries=new ObjectMap();
	}
	public function snapshot():TextureMemoryStats {
		var result=new TextureMemoryStats();
		result.texture2DBytes=stats.texture2DBytes;result.textureArrayBytes=stats.textureArrayBytes;
		result.renderTargetBytes=stats.renderTargetBytes;result.totalBytes=stats.totalBytes;
		result.peakBytes=stats.peakBytes;result.allocatedBytes=stats.allocatedBytes;
		result.releasedBytes=stats.releasedBytes;result.generation=stats.generation;return result;
	}
}
private typedef MemoryEntry={kind:Int,bytes:Float};
