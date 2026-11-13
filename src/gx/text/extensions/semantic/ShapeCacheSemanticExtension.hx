package gx.text.extensions.semantic;

import gx.text.engine.TextShapingSettings;
import gx.text.extensions.ITextSemanticExtension;

/** Controls complete-string shape caching for fields such as animated score counters. */
class ShapeCacheSemanticExtension implements ITextSemanticExtension {
	public var enabled(default, null):Bool;

	public function new(enabled:Bool) {
		this.enabled = enabled;
	}

	public function getId():String return "shape-cache";
	public function getShapeSignature():String return enabled ? "enabled" : "disabled";

	public function applyShapingSettings(settings:TextShapingSettings):TextShapingSettings {
		var resolved = TextShapingSettings.resolve(settings);
		return resolved.cacheShapes == enabled ? resolved : new TextShapingSettings(
			resolved.antiAliasType, resolved.sharpness, resolved.thickness, resolved.directionMode, enabled);
	}
}
