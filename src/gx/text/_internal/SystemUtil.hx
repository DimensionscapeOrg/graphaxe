package gx.text._internal;

import lime.app.Application;
import lime.graphics.OpenGLRenderContext;

class SystemUtil {
	public static var MAX_TEXTURE_SIZE(get, never):Int;

	private static var _maxTextureSize:Int = 0;

	private static function get_MAX_TEXTURE_SIZE():Int {
		if (_maxTextureSize > 0) {
			return _maxTextureSize;
		}

		var application:Application = Application.current;
		var gl:OpenGLRenderContext = application != null && application.window != null ? application.window.context.gl : null;
		if (gl != null) {
			_maxTextureSize = gl.getInteger(gl.MAX_TEXTURE_SIZE);
			if (_maxTextureSize > 0) {
				return _maxTextureSize;
			}
		}

		_maxTextureSize = 4096;
		return _maxTextureSize;
	}
}
