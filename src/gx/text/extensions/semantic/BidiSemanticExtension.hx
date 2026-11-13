package gx.text.extensions.semantic;

import gx.text.engine.TextDirectionMode;
import gx.text.engine.TextShapingSettings;
import gx.text.extensions.ITextSemanticExtension;

/**
 * Semantic extension that requests a specific paragraph direction during shaping.
 */
class BidiSemanticExtension implements ITextSemanticExtension {
	/** Requested shaping direction for the field. */
	public var directionMode(default, null):TextDirectionMode;

	/** Creates a bidi extension with the given direction mode. */
	public function new(directionMode:TextDirectionMode = AUTO) {
		this.directionMode = directionMode;
	}

	/** @inheritDoc */
	public function getId():String {
		return "bidi";
	}

	/** @inheritDoc */
	public function getShapeSignature():String {
		return Std.string(directionMode).toLowerCase();
	}

	/** @inheritDoc */
	public function applyShapingSettings(settings:TextShapingSettings):TextShapingSettings {
		var resolvedSettings:TextShapingSettings = TextShapingSettings.resolve(settings);
		if (resolvedSettings.directionMode == directionMode) {
			return resolvedSettings;
		}

		return new TextShapingSettings(
			resolvedSettings.antiAliasType,
			resolvedSettings.sharpness,
			resolvedSettings.thickness,
			directionMode,
			resolvedSettings.cacheShapes
		);
	}
}
