package gx._internal.lime.audio;

import lime.media.AudioContextType;
import lime.media.AudioBuffer;
import lime.media.AudioManager;
#if (lime_cffi && lime_openal)
import lime.media.openal.AL;
import lime.media.openal.ALC;
#end

#if (lime_cffi && lime_openal)
@:access(lime.media.AudioBuffer)
#end
class LimeOpenALAudioTools
{
	public static inline function supportsDeviceRecovery():Bool
	{
		return #if (lime_cffi && lime_openal && !(js && html5)) true #else false #end;
	}

	public static function resetDeviceContext():Bool
	{
		#if (lime_cffi && lime_openal && !(js && html5))
		try
		{
			AudioManager.shutdown();
			AudioManager.init();
			return AudioManager.context != null;
		}
		catch (_:Dynamic)
		{
			return false;
		}
		#else
		return false;
		#end
	}

	public static function hasRecoverableFailure():Bool
	{
		#if (lime_cffi && lime_openal && !(js && html5))
		try
		{
			var context = AudioManager.context;
			if (context == null || context.type != AudioContextType.OPENAL || context.openal == null) return true;

			var alc = context.openal;
			var currentContext = alc.getCurrentContext();
			if (currentContext == null) return true;

			var device = alc.getContextsDevice(currentContext);
			if (device == null) return true;

			var deviceError = ALC.getError(device);
			if (deviceError != ALC.NO_ERROR) return true;

			var alError = AL.getError();
			return alError != AL.NO_ERROR;
		}
		catch (_:Dynamic)
		{
			return true;
		}
		#else
		return false;
		#end
	}

	public static function invalidateBufferHandle(buffer:AudioBuffer):Void
	{
		#if (lime_cffi && lime_openal)
		if (buffer != null)
		{
			buffer.__srcBuffer = null;
		}
		#end
	}
}
