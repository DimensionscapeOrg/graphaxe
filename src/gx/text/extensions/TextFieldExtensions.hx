package gx.text.extensions;

/**
 * Bundles semantic and decoration extensions that should be applied to a field.
 *
 * Assign an instance to `RichTextField.extensions` or `RichTextField.defaultExtensions`.
 */
class TextFieldExtensions {
	/** Optional semantic extension that can alter shaping behavior for the field. */
	public var semantic(default, null):Null<ITextSemanticExtension>;
	/** Decoration extensions that emit extra visuals after layout. */
	public var decorations(default, null):Array<ITextDecorationExtension>;
	/** `true` when a semantic extension is present. */
	public var hasSemantic(default, null):Bool;
	/** `true` when one or more decoration extensions are present. */
	public var hasDecorations(default, null):Bool;
	/** Cached semantic signature used to detect shaping-affecting changes. */
	public var semanticSignature(default, null):String;
	/** Cached visual signature used to detect draw-only changes. */
	public var visualSignature(default, null):String;
	/** Combined bundle signature used for fast equality checks. */
	public var bundleSignature(default, null):String;

	/** Creates a new extension bundle for a field. */
	public function new(?semantic:Null<ITextSemanticExtension>, ?decorations:Array<ITextDecorationExtension>) {
		this.semantic = semantic;
		this.decorations = [];
		if (decorations != null) {
			for (extension in decorations) {
				if (extension != null) {
					this.decorations.push(extension);
				}
			}
		}

		hasSemantic = this.semantic != null;
		hasDecorations = this.decorations.length > 0;
		semanticSignature = hasSemantic ? this.semantic.getShapeSignature() : "";
		var visualSignatureParts:Array<String> = [];
		for (extension in this.decorations) {
			visualSignatureParts.push(extension.getId() + ":" + extension.getVisualSignature());
		}
		visualSignature = visualSignatureParts.join("|");

		var signatureParts:Array<String> = [];
		if (hasSemantic) {
			signatureParts.push("semantic:" + this.semantic.getId() + ":" + semanticSignature);
		}
		for (extension in this.decorations) {
			signatureParts.push("decoration:" + extension.getId() + ":" + extension.getVisualSignature());
		}
		bundleSignature = signatureParts.join("|");
	}
}
