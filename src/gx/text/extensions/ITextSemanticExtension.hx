package gx.text.extensions;

import gx.text.engine.TextShapingSettings;

/**
 * Adjusts shaping behavior before text is shaped and laid out.
 *
 * Semantic extensions are intentionally narrow. They currently influence shaping settings,
 * but they are not a general-purpose hook for custom caret, hit testing, or editing logic.
 */
interface ITextSemanticExtension {
	/** Returns a stable id used in cache and invalidation signatures. */
	public function getId():String;
	/** Returns a signature that changes whenever shaping behavior changes. */
	public function getShapeSignature():String;
	/** Returns the shaping settings that should be used for the affected field. */
	public function applyShapingSettings(settings:TextShapingSettings):TextShapingSettings;
}
