package showcase.demo;

import gx.assets.AssetBundleRef;
import gx.display.Sprite;
import gx.math.Rectangle;
import gx.rendering.AntialiasMode;
import gx.rendering.AntialiasModeTools;
import gx.runtime.GraphaxeRuntime;
import gx.ui.Control;
import showcase.core.ShowcaseBundleOrchestrator;
import showcase.core.ShowcaseTelemetry;

class BaseShowcaseDemo implements ShowcaseDemo
{
	public var id(default, null):String;
	public var title(default, null):String;
	public var bundle(default, null):AssetBundleRef;
	public var root(default, null):Sprite;
	public var sceneRoot(default, null):Sprite;
	public var sceneAntialiasMode(get, set):AntialiasMode;
	public var hudRoot(default, null):Sprite;

	private var prepared:Bool = false;
	private var sceneAntialiasModeValue:AntialiasMode = AntialiasMode.OFF;
	public var runtime:GraphaxeRuntime;
	public var telemetry:ShowcaseTelemetry;

	public function new(runtime:GraphaxeRuntime, id:String, title:String, bundle:AssetBundleRef)
	{
		this.runtime = runtime;
		this.id = id;
		this.title = title;
		this.bundle = bundle;
		root = new Sprite();
		sceneRoot = new Sprite();
		hudRoot = new Sprite();
		root.addChild(sceneRoot);
		root.addChild(hudRoot);
		root.visible = false;
		hudRoot.visible = false;
		telemetry = new ShowcaseTelemetry();
	}

	public function activate():Void
	{
		root.visible = true;
		hudRoot.visible = true;
	}

	public function deactivate():Void
	{
		root.visible = false;
		hudRoot.visible = false;
	}

	public function dispose():Void
	{
		prepared = false;
		resetLayers();
	}

	public function getTelemetry():ShowcaseTelemetry
	{
		return telemetry;
	}

	public function prepare(orchestrator:ShowcaseBundleOrchestrator, onReady:Void->Void, onError:String->Void, onProgress:(Int, Int, Float) -> Void):Void
	{
		if (prepared)
		{
			if (onProgress != null) onProgress(1, 1, 1.0);
			if (onReady != null) onReady();
			return;
		}

		prepareRequiredBundles(orchestrator, getRequiredBundles(), 0, function()
		{
			preparePrimaryBundle(orchestrator, onReady, onError, onProgress);
		}, onError);
	}

	public function update(dt:Float):Void {}

	public function buildOnce():Void {}

	public function prepareAdditionalAssets(onComplete:Void->Void, onError:String->Void):Void
	{
		if (onComplete != null) onComplete();
	}

	public function getRequiredBundles():Array<AssetBundleRef>
	{
		return [];
	}

	public inline function applyShowcaseTheme<T:Control>(control:T):T
	{
		if (control != null && runtime != null && runtime.theme != null)
		{
			control.theme = runtime.theme;
			control.applyCurrentTheme();
		}
		return control;
	}

	public inline function setSceneBounds(width:Float, height:Float):Void
	{
		sceneRoot.clipRect = new Rectangle(0.0, 0.0, width, height);
	}

	public function resetLayers():Void
	{
		sceneRoot.removeChildren(0, -1, true);
		hudRoot.removeChildren(0, -1, true);
		if (!root.contains(sceneRoot))
		{
			root.addChildAt(sceneRoot, 0);
		}
		else if (root.getChildIndex(sceneRoot) != 0)
		{
			root.setChildIndex(sceneRoot, 0);
		}
		if (!root.contains(hudRoot))
		{
			root.addChild(hudRoot);
		}
		else if (root.getChildIndex(hudRoot) != root.numChildren - 1)
		{
			root.setChildIndex(hudRoot, root.numChildren - 1);
		}
	}

	private function preparePrimaryBundle(orchestrator:ShowcaseBundleOrchestrator, onReady:Void->Void, onError:String->Void,
			onProgress:(Int, Int, Float) -> Void):Void
	{
		if (!bundle.isValid())
		{
			prepareAdditionalAssets(function()
			{
				try
				{
					buildOnce();
					prepared = true;
					if (onProgress != null) onProgress(1, 1, 1.0);
					if (onReady != null) onReady();
				}
				catch (error:Dynamic)
				{
					if (onError != null) onError(Std.string(error));
				}
			}, onError);
			return;
		}

		orchestrator.prepare(bundle, onProgress, function()
		{
			prepareAdditionalAssets(function()
			{
				try
				{
					buildOnce();
					prepared = true;
					if (onReady != null) onReady();
				}
				catch (error:Dynamic)
				{
					if (onError != null) onError(Std.string(error));
				}
			}, onError);
		}, onError);
	}

	private function prepareRequiredBundles(orchestrator:ShowcaseBundleOrchestrator, bundles:Array<AssetBundleRef>, index:Int,
			onComplete:Void->Void, onError:String->Void):Void
	{
		if (bundles == null || index >= bundles.length)
		{
			if (onComplete != null) onComplete();
			return;
		}

		var requiredBundle = bundles[index];
		if (!requiredBundle.isValid() || (bundle.isValid() && requiredBundle.id == bundle.id))
		{
			prepareRequiredBundles(orchestrator, bundles, index + 1, onComplete, onError);
			return;
		}

		orchestrator.prepare(requiredBundle, null, function()
		{
			prepareRequiredBundles(orchestrator, bundles, index + 1, onComplete, onError);
		}, onError);
	}

	private inline function get_sceneAntialiasMode():AntialiasMode
	{
		return sceneAntialiasModeValue;
	}

	private function set_sceneAntialiasMode(value:AntialiasMode):AntialiasMode
	{
		sceneAntialiasModeValue = AntialiasModeTools.sanitize(value);
		return sceneAntialiasModeValue;
	}
}
