package gx.assets;

/** Optional capability; existing IAssetBackend implementations need not implement it. */
interface IAssetByteSourceBackend
{
	/** Resolves a runtime asset path and transfers ownership of an independent source to the caller. */
	function openByteSource(path:String, onComplete:IAssetByteSource->Void, onError:Dynamic->Void):Void;
}
