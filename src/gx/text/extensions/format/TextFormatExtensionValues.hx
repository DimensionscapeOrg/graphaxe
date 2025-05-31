package gx.text.extensions.format;

@:dox(hide)
class TextFormatExtensionValues {
	private var _values:Array<Dynamic>;
	private var _nonNullValueCount:Int;
	private var _cacheKey:String;
	private var _cacheKeyDirty:Bool;

	public function new() {
		_values = null;
		_nonNullValueCount = 0;
		_cacheKey = "";
		_cacheKeyDirty = false;
	}

	public inline function isEmpty():Bool {
		return _nonNullValueCount <= 0;
	}

	public inline function getValue(key:TextFormatExtensionKey):Dynamic {
		if (key == null || _values == null || key.slot < 0 || key.slot >= _values.length) {
			return null;
		}

		return _values[key.slot];
	}

	public function setValue(key:TextFormatExtensionKey, value:Dynamic):Void {
		if (key == null) {
			return;
		}

		var previousValue:Dynamic = getValue(key);
		if (key.valuesEqual(previousValue, value)) {
			return;
		}

		var slot:Int = key.slot;
		if (value == null) {
			if (_values == null || slot < 0 || slot >= _values.length || _values[slot] == null) {
				return;
			}

			_values[slot] = null;
			_nonNullValueCount--;
			_trimTrailingNullValues();
			_cacheKeyDirty = true;
			return;
		}

		_ensureCapacity(slot + 1);
		if (_values[slot] == null) {
			_nonNullValueCount++;
		}
		_values[slot] = value;
		_cacheKeyDirty = true;
	}

	public function reduceSharedWith(comparison:TextFormatExtensionValues):Void {
		if (_values == null || _values.length == 0) {
			return;
		}

		var changed:Bool = false;
		for (slot in 0..._values.length) {
			var value:Dynamic = _values[slot];
			if (value == null) {
				continue;
			}

			var key:TextFormatExtensionKey = TextFormatExtensionKey.getKeyBySlot(slot);
			if (key == null) {
				continue;
			}

			var comparisonValue:Dynamic = comparison == null ? null : comparison.getValue(key);
			if (!key.valuesEqual(value, comparisonValue)) {
				_values[slot] = null;
				_nonNullValueCount--;
				changed = true;
			}
		}

		if (changed) {
			_trimTrailingNullValues();
			_cacheKeyDirty = true;
		}
	}

	public function getCacheKey():String {
		if (isEmpty()) {
			return "";
		}

		if (!_cacheKeyDirty) {
			return _cacheKey;
		}

		var parts:Array<String> = [];
		for (slot in 0..._values.length) {
			var value:Dynamic = _values[slot];
			if (value == null) {
				continue;
			}

			var key:TextFormatExtensionKey = TextFormatExtensionKey.getKeyBySlot(slot);
			if (key == null) {
				continue;
			}

			parts.push(key.id);
			parts.push(key.valueToCacheKey(value));
		}

		_cacheKey = parts.join("|");
		_cacheKeyDirty = false;
		return _cacheKey;
	}

	public static function cloneValues(source:TextFormatExtensionValues):TextFormatExtensionValues {
		if (source == null || source.isEmpty()) {
			return null;
		}

		var cloned:TextFormatExtensionValues = new TextFormatExtensionValues();
		var sourceValues:Array<Dynamic> = source._values;
		if (sourceValues == null || sourceValues.length == 0) {
			return null;
		}

		cloned._values = [];
		cloned._values.resize(sourceValues.length);
		for (slot in 0...sourceValues.length) {
			var value:Dynamic = sourceValues[slot];
			if (value == null) {
				continue;
			}

			var key:TextFormatExtensionKey = TextFormatExtensionKey.getKeyBySlot(slot);
			cloned._values[slot] = key == null ? value : key.cloneValue(value);
			cloned._nonNullValueCount++;
		}

		cloned._cacheKey = source._cacheKey;
		cloned._cacheKeyDirty = source._cacheKeyDirty;
		cloned._trimTrailingNullValues();
		return cloned.isEmpty() ? null : cloned;
	}

	public static function mergeValues(primary:TextFormatExtensionValues, fallback:TextFormatExtensionValues):TextFormatExtensionValues {
		if ((primary == null || primary.isEmpty()) && (fallback == null || fallback.isEmpty())) {
			return null;
		}

		var primaryLength:Int = primary != null && primary._values != null ? primary._values.length : 0;
		var fallbackLength:Int = fallback != null && fallback._values != null ? fallback._values.length : 0;
		var maxLength:Int = primaryLength > fallbackLength ? primaryLength : fallbackLength;
		var merged:TextFormatExtensionValues = new TextFormatExtensionValues();

		for (slot in 0...maxLength) {
			var key:TextFormatExtensionKey = TextFormatExtensionKey.getKeyBySlot(slot);
			if (key == null) {
				continue;
			}

			var primaryValue:Dynamic = primary == null ? null : primary.getValue(key);
			var fallbackValue:Dynamic = fallback == null ? null : fallback.getValue(key);
			var mergedValue:Dynamic = key.mergeValue(primaryValue, fallbackValue);
			if (mergedValue != null) {
				merged.setValue(key, mergedValue);
			}
		}

		return merged.isEmpty() ? null : merged;
	}

	public static function equals(left:TextFormatExtensionValues, right:TextFormatExtensionValues):Bool {
		if (left == right) {
			return true;
		}

		var leftIsEmpty:Bool = left == null || left.isEmpty();
		var rightIsEmpty:Bool = right == null || right.isEmpty();
		if (leftIsEmpty || rightIsEmpty) {
			return leftIsEmpty == rightIsEmpty;
		}

		if (left._nonNullValueCount != right._nonNullValueCount) {
			return false;
		}

		var maxLength:Int = left._values.length > right._values.length ? left._values.length : right._values.length;
		for (slot in 0...maxLength) {
			var key:TextFormatExtensionKey = TextFormatExtensionKey.getKeyBySlot(slot);
			if (key == null) {
				continue;
			}

			var leftValue:Dynamic = left.getValue(key);
			var rightValue:Dynamic = right.getValue(key);
			if (!key.valuesEqual(leftValue, rightValue)) {
				return false;
			}
		}

		return true;
	}

	private inline function _ensureCapacity(length:Int):Void {
		if (_values == null) {
			_values = [];
		}

		if (_values.length < length) {
			_values.resize(length);
		}
	}

	private function _trimTrailingNullValues():Void {
		if (_values == null) {
			_nonNullValueCount = 0;
			return;
		}

		var lastIndex:Int = _values.length - 1;
		while (lastIndex >= 0 && _values[lastIndex] == null) {
			lastIndex--;
		}

		if (lastIndex < 0) {
			_values = null;
			_nonNullValueCount = 0;
			_cacheKey = "";
			_cacheKeyDirty = false;
			return;
		}

		if (lastIndex + 1 < _values.length) {
			_values.resize(lastIndex + 1);
		}
	}
}
