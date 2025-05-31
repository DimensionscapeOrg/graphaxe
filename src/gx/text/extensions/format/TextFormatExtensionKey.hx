package gx.text.extensions.format;

import gx.errors.ArgumentError;
import haxe.ds.StringMap;

/**
 * Describes one custom typed value that can be attached to a `RichTextFormat`.
 *
 * Keys also declare whether their values affect layout, shaping, or visuals so the field can
 * invalidate only the work that actually needs to change.
 */
class TextFormatExtensionKey {
	private static var _registeredKeys:Array<TextFormatExtensionKey>;
	private static var _keysById:StringMap<TextFormatExtensionKey>;

	/** Stable extension id used in caches and documentation. */
	public var id(default, null):String;
	/** Dense slot index used by the internal sparse value store. */
	public var slot(default, null):Int;
	/** Whether changing this value can affect paragraph layout. */
	public var affectsLayout(default, null):Bool;
	/** Whether changing this value can affect shaping. */
	public var affectsShape(default, null):Bool;
	/** Whether changing this value can affect rendering only. */
	public var affectsVisual(default, null):Bool;

	/** Registers a new extension key. Ids must be unique across the process. */
	public function new(id:String, affectsLayout:Bool = false, affectsShape:Bool = false, affectsVisual:Bool = true) {
		var resolvedId:String = id == null ? "" : id;
		if (resolvedId.length == 0) {
			throw new ArgumentError("TextFormatExtensionKey id must not be empty.");
		}

		if (_registeredKeys == null) {
			_registeredKeys = [];
			_keysById = new StringMap();
		}

		if (_keysById.exists(resolvedId)) {
			throw new ArgumentError('Duplicate TextFormatExtensionKey id "${resolvedId}".');
		}

		this.id = resolvedId;
		this.slot = _registeredKeys.length;
		this.affectsLayout = affectsLayout;
		this.affectsShape = affectsShape;
		this.affectsVisual = affectsVisual;

		_registeredKeys.push(this);
		_keysById.set(resolvedId, this);
	}

	/** Clones a stored value before it is copied into another format instance. */
	public function cloneValue(value:Dynamic):Dynamic {
		return value;
	}

	/** Resolves the value that should be used when overlaying onto a fallback format. */
	public function mergeValue(value:Dynamic, fallback:Dynamic):Dynamic {
		return value != null ? cloneValue(value) : cloneValue(fallback);
	}

	/** Returns whether two stored values should be treated as equivalent. */
	public function valuesEqual(left:Dynamic, right:Dynamic):Bool {
		return left == right;
	}

	/** Converts the value into a compact cache key segment. */
	public function valueToCacheKey(value:Dynamic):String {
		return value == null ? "" : Std.string(value);
	}

	/** Returns the registered keys in slot order. */
	public static inline function getRegisteredKeys():Array<TextFormatExtensionKey> {
		return _registeredKeys;
	}

	/** Returns the key registered for the given storage slot, if any. */
	public static inline function getKeyBySlot(slot:Int):Null<TextFormatExtensionKey> {
		if (_registeredKeys == null || slot < 0 || slot >= _registeredKeys.length) {
			return null;
		}

		return _registeredKeys[slot];
	}
}
