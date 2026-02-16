package showcase.demo;

import gx.assets.AssetBundleRef;
import gx.display.Sprite;
import gx.rendering.AntialiasMode;
import showcase.core.ShowcaseBundleOrchestrator;
import showcase.core.ShowcaseTelemetry;

interface ShowcaseDemo
{
	var id(default, null):String;
	var title(default, null):String;
	var bundle(default, null):AssetBundleRef;
	var root(default, null):Sprite;
	var sceneRoot(default, null):Sprite;
	var sceneAntialiasMode(get, set):AntialiasMode;
	var hudRoot(default, null):Sprite;

	function prepare(orchestrator:ShowcaseBundleOrchestrator, onReady:Void->Void, onError:String->Void, onProgress:(Int, Int, Float) -> Void):Void;
	function activate():Void;
	function deactivate():Void;
	function dispose():Void;
	function getRequiredBundles():Array<AssetBundleRef>;
	function getTelemetry():ShowcaseTelemetry;
	function update(dt:Float):Void;
}
