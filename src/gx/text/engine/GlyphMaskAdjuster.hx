package gx.text.engine;

import lime.utils.UInt8Array;

final class GlyphMaskAdjuster {
	public static function applyToRgbaAlpha(pixelData:UInt8Array, width:Int, height:Int, ?shapingSettings:TextShapingSettings):Bool {
		var resolvedShapingSettings:TextShapingSettings = TextShapingSettings.resolve(shapingSettings);
		if (pixelData == null || width <= 0 || height <= 0) {
			return false;
		}

		var pixelCount:Int = width * height;
		if (pixelCount <= 0) {
			return false;
		}

		var alphaValues:Array<Float> = [];
		alphaValues.resize(pixelCount);
		for (pixelIndex in 0...pixelCount) {
			alphaValues[pixelIndex] = pixelData[(pixelIndex * 4) + 3] / 255.0;
		}

		var thicknessChanged:Bool = _applyThickness(alphaValues, width, height, resolvedShapingSettings);
		var sharpnessChanged:Bool = _applySharpness(alphaValues, resolvedShapingSettings);
		if (!thicknessChanged && !sharpnessChanged) {
			return false;
		}

		var hasChanges:Bool = false;
		for (pixelIndex in 0...pixelCount) {
			var alphaOffset:Int = (pixelIndex * 4) + 3;
			var adjustedAlpha:Int = Std.int(Math.round(_clamp01(alphaValues[pixelIndex]) * 255.0));
			if (pixelData[alphaOffset] != adjustedAlpha) {
				pixelData[alphaOffset] = adjustedAlpha;
				hasChanges = true;
			}
		}

		return hasChanges;
	}

	private static function _applyThickness(alphaValues:Array<Float>, width:Int, height:Int, shapingSettings:TextShapingSettings):Bool {
		var thickness:Float = shapingSettings != null ? shapingSettings.thickness : 0.0;
		if (Math.abs(thickness) <= 0.0001) {
			return false;
		}

		var normalizedThickness:Float = Math.abs(thickness) / 200.0;
		if (normalizedThickness <= 0.0001) {
			return false;
		}

		var passes:Int = normalizedThickness >= 0.66 ? 2 : 1;
		var perPassStrength:Float = 0.28 + (normalizedThickness * 0.52);
		if (passes > 1) {
			perPassStrength = 1.0 - Math.pow(1.0 - perPassStrength, 1.0 / passes);
		}

		var thicken:Bool = thickness > 0.0;
		var hasChanges:Bool = false;

		for (passIndex in 0...passes) {
			var source:Array<Float> = alphaValues.copy();
			for (y in 0...height) {
				var minY:Int = y > 0 ? y - 1 : y;
				var maxY:Int = y + 1 < height ? y + 1 : y;

				for (x in 0...width) {
					var index:Int = (y * width) + x;
					var current:Float = source[index];
					var target:Float = current;
					var minX:Int = x > 0 ? x - 1 : x;
					var maxX:Int = x + 1 < width ? x + 1 : x;

					for (sampleY in minY...maxY + 1) {
						var rowOffset:Int = sampleY * width;
						for (sampleX in minX...maxX + 1) {
							var neighbor:Float = source[rowOffset + sampleX];
							if (thicken) {
								if (neighbor > target) {
									target = neighbor;
								}
							} else if (neighbor < target) {
								target = neighbor;
							}
						}
					}

					if (Math.abs(target - current) <= 0.0001) {
						continue;
					}

					var adjusted:Float = current + ((target - current) * perPassStrength);
					adjusted = _clamp01(adjusted);
					if (Math.abs(adjusted - current) > 0.0001) {
						alphaValues[index] = adjusted;
						hasChanges = true;
					}
				}
			}
		}

		return hasChanges;
	}

	private static function _applySharpness(alphaValues:Array<Float>, shapingSettings:TextShapingSettings):Bool {
		var sharpness:Float = shapingSettings != null ? shapingSettings.sharpness : 0.0;
		if (Math.abs(sharpness) <= 0.0001) {
			return false;
		}

		var normalizedSharpness:Float = sharpness / 400.0;
		if (Math.abs(normalizedSharpness) <= 0.0001) {
			return false;
		}

		var exponent:Float = 1.0 + (Math.abs(normalizedSharpness) * 2.4);
		if (normalizedSharpness < 0.0) {
			exponent = 1.0 / exponent;
		}

		var hasChanges:Bool = false;
		for (pixelIndex in 0...alphaValues.length) {
			var current:Float = alphaValues[pixelIndex];
			if (current <= 0.0 || current >= 1.0) {
				continue;
			}

			var adjusted:Float = _applySymmetricPowerCurve(current, exponent);
			if (Math.abs(adjusted - current) > 0.0001) {
				alphaValues[pixelIndex] = adjusted;
				hasChanges = true;
			}
		}

		return hasChanges;
	}

	private static inline function _applySymmetricPowerCurve(value:Float, exponent:Float):Float {
		var clampedValue:Float = _clamp01(value);
		if (clampedValue <= 0.5) {
			return 0.5 * Math.pow(clampedValue * 2.0, exponent);
		}

		return 1.0 - (0.5 * Math.pow((1.0 - clampedValue) * 2.0, exponent));
	}

	private static inline function _clamp01(value:Float):Float {
		if (value <= 0.0) {
			return 0.0;
		}
		if (value >= 1.0) {
			return 1.0;
		}
		return value;
	}
}
