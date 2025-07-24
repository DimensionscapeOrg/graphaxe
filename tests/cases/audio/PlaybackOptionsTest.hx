package cases.audio;

import gx.audio.AudioDistanceModel;
import gx.audio.PlaybackOptions;
import gx.audio.SoundTransform;
import utest.Assert;
import utest.Test;

class PlaybackOptionsTest extends Test
{
	public function testPlaybackOptionsFluentHelpersAndAliasesMutateExpectedFields():Void
	{
		var options = new PlaybackOptions();
		var transform = new SoundTransform(0.8, -0.25);

		Assert.isTrue(options.applyTransform(null) == options);
		Assert.isTrue(options.withVolume(0.5) == options);
		Assert.isTrue(options.withGain(0.75) == options);
		Assert.isTrue(options.withPan(0.2) == options);
		Assert.isTrue(options.withPitch(1.5) == options);
		Assert.isTrue(options.withLoops(2) == options);
		Assert.isTrue(options.from(1.25) == options);
		Assert.isTrue(options.at(4.0, 5.0, 6.0) == options);

		Assert.floatEquals(0.75, options.volume);
		Assert.floatEquals(0.75, options.gain);
		Assert.floatEquals(0.2, options.pan);
		Assert.floatEquals(1.5, options.pitch);
		Assert.equals(2, options.loops);
		Assert.floatEquals(1.25, options.startTime);
		Assert.isTrue(options.spatial);
		Assert.floatEquals(4.0, options.x);
		Assert.floatEquals(5.0, options.y);
		Assert.floatEquals(6.0, options.z);

		options.applyTransform(transform);
		Assert.floatEquals(0.8, options.volume);
		Assert.floatEquals(0.8, options.gain);
		Assert.floatEquals(-0.25, options.pan);

		options.loops = -3;
		Assert.equals(-1, options.loops);
	}

	public function testPlaybackOptionsCloneCopyAndResetStayIndependent():Void
	{
		var source = new PlaybackOptions();
		source.volume = 0.6;
		source.pan = -0.3;
		source.pitch = 1.2;
		source.loops = 4;
		source.maxDistance = 500.0;
		source.referenceDistance = 3.0;
		source.rolloffFactor = 0.5;
		source.spatial = true;
		source.startTime = 2.0;
		source.x = 7.0;
		source.y = 8.0;
		source.z = 9.0;

		var clone = source.clone();
		Assert.isTrue(clone != source);
		Assert.floatEquals(source.volume, clone.volume);
		Assert.floatEquals(source.pan, clone.pan);
		Assert.floatEquals(source.pitch, clone.pitch);
		Assert.equals(source.loops, clone.loops);
		Assert.floatEquals(source.maxDistance, clone.maxDistance);
		Assert.floatEquals(source.referenceDistance, clone.referenceDistance);
		Assert.floatEquals(source.rolloffFactor, clone.rolloffFactor);
		Assert.equals(source.spatial, clone.spatial);
		Assert.floatEquals(source.startTime, clone.startTime);
		Assert.floatEquals(source.x, clone.x);
		Assert.floatEquals(source.y, clone.y);
		Assert.floatEquals(source.z, clone.z);

		clone.volume = 0.1;
		clone.x = -2.0;
		Assert.floatEquals(0.6, source.volume);
		Assert.floatEquals(7.0, source.x);

		var copied = new PlaybackOptions().copyFrom(source);
		Assert.floatEquals(source.volume, copied.volume);
		Assert.floatEquals(source.pan, copied.pan);
		Assert.floatEquals(source.pitch, copied.pitch);
		Assert.equals(source.loops, copied.loops);
		Assert.floatEquals(source.maxDistance, copied.maxDistance);
		Assert.floatEquals(source.referenceDistance, copied.referenceDistance);
		Assert.floatEquals(source.rolloffFactor, copied.rolloffFactor);
		Assert.equals(source.spatial, copied.spatial);
		Assert.floatEquals(source.startTime, copied.startTime);
		Assert.floatEquals(source.x, copied.x);
		Assert.floatEquals(source.y, copied.y);
		Assert.floatEquals(source.z, copied.z);

		copied.copyFrom(null);
		Assert.isNull(copied.group);
		Assert.floatEquals(1.0, copied.volume);
		Assert.floatEquals(0.0, copied.pan);
		Assert.floatEquals(1.0, copied.pitch);
		Assert.equals(0, copied.loops);
		Assert.floatEquals(10000.0, copied.maxDistance);
		Assert.floatEquals(1.0, copied.referenceDistance);
		Assert.floatEquals(1.0, copied.rolloffFactor);
		Assert.isFalse(copied.spatial);
		Assert.floatEquals(0.0, copied.startTime);
		Assert.floatEquals(0.0, copied.x);
		Assert.floatEquals(0.0, copied.y);
		Assert.floatEquals(0.0, copied.z);
	}

	public function testSoundTransformCloneAndDistanceModelsStayStable():Void
	{
		var transform = new SoundTransform(0.25, -0.75);
		var clone = transform.clone();

		Assert.equals("none", AudioDistanceModel.NONE);
		Assert.equals("inverse", AudioDistanceModel.INVERSE);
		Assert.equals("inverseClamped", AudioDistanceModel.INVERSE_CLAMPED);
		Assert.equals("linear", AudioDistanceModel.LINEAR);
		Assert.equals("linearClamped", AudioDistanceModel.LINEAR_CLAMPED);
		Assert.equals("exponent", AudioDistanceModel.EXPONENT);
		Assert.equals("exponentClamped", AudioDistanceModel.EXPONENT_CLAMPED);

		Assert.isTrue(clone != transform);
		Assert.floatEquals(0.25, clone.volume);
		Assert.floatEquals(-0.75, clone.pan);

		clone.volume = 0.9;
		clone.pan = 0.4;
		Assert.floatEquals(0.25, transform.volume);
		Assert.floatEquals(-0.75, transform.pan);
	}
}
