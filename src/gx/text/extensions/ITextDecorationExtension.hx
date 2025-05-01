package gx.text.extensions;

/**
 * Draws post-layout visuals such as underlines, highlights, strokes, or custom overlays.
 *
 * Decoration extensions do not reshape text or change line breaking. They only emit visual
 * commands after layout has already been produced.
 */
interface ITextDecorationExtension {
	/** Returns a stable id used in cache and invalidation signatures. */
	public function getId():String;
	/** Returns a signature that changes whenever the extension's visual output would change. */
	public function getVisualSignature():String;
	/** Emits draw commands for the currently visible portion of the field. */
	public function draw(context:TextDecorationContext):Void;
}
