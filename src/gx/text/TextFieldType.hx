package gx.text;

/**
 * Editing modes supported by `gx.text.RichTextField`.
 */
enum TextFieldType{
	/** Editable text that can receive focus, selection, and user input. */
    INPUT;
	/** Read-only text intended for runtime content updates. */
    DYNAMIC;
	/** Read-only text intended to stay fixed after setup. */
    STATIC;
}
