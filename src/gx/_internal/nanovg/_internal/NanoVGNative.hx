package gx._internal.nanovg._internal;

import haxe.io.BytesData;

#if (cpp && windows)
@:build(gx._internal.nanovg._internal.NanoVGBuildMacro.build())
@:headerCode('#include "NanoVGBridge.h"')
#end
class NanoVGNative
{
	public static inline var ANTIALIAS = 1 << 0;
	public static inline var STENCIL_STROKES = 1 << 1;
	public static inline var HOLE = 2;
	public static inline var IMAGE_REPEATX = 1 << 1;
	public static inline var IMAGE_REPEATY = 1 << 2;
	public static inline var IMAGE_FLIPY = 1 << 3;
	public static inline var IMAGE_PREMULTIPLIED = 1 << 4;
	public static inline var IMAGE_NEAREST = 1 << 5;
	public static inline var IMAGE_NODELETE = 1 << 16;

	public static inline function available():Bool
	{
		return #if (cpp && windows) true #else false #end;
	}

	public static function createGL3(flags:Int):NanoVGHandle
	{
		#if (cpp && windows)
		var handle:NanoVGHandle = untyped __cpp__("hx_nvg_create_gl3({0})", flags);
		return handle;
		#else
		return null;
		#end
	}

	public static function delete(handle:NanoVGHandle):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_delete({0})", handle);
		#end
	}

	/** Frees CPU state after context loss; never deletes old GL names. */
	public static function abandon(handle:NanoVGHandle):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_abandon({0})", handle);
		#end
	}

	public static function beginFrame(handle:NanoVGHandle, width:Float, height:Float, pixelRatio:Float):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_begin_frame({0}, {1}, {2}, {3})", handle, width, height, pixelRatio);
		#end
	}

	public static function endFrame(handle:NanoVGHandle):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_end_frame({0})", handle);
		#end
	}

	public static function beginPath(handle:NanoVGHandle):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_begin_path({0})", handle);
		#end
	}

	public static function moveTo(handle:NanoVGHandle, x:Float, y:Float):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_move_to({0}, {1}, {2})", handle, x, y);
		#end
	}

	public static function lineTo(handle:NanoVGHandle, x:Float, y:Float):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_line_to({0}, {1}, {2})", handle, x, y);
		#end
	}

	public static function bezierTo(handle:NanoVGHandle, c1x:Float, c1y:Float, c2x:Float, c2y:Float, x:Float, y:Float):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_bezier_to({0}, {1}, {2}, {3}, {4}, {5}, {6})", handle, c1x, c1y, c2x, c2y, x, y);
		#end
	}

	public static function quadTo(handle:NanoVGHandle, cx:Float, cy:Float, x:Float, y:Float):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_quad_to({0}, {1}, {2}, {3}, {4})", handle, cx, cy, x, y);
		#end
	}

	public static function closePath(handle:NanoVGHandle):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_close_path({0})", handle);
		#end
	}

	public static function pathWinding(handle:NanoVGHandle, dir:Int):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_path_winding({0}, {1})", handle, dir);
		#end
	}

	public static function rect(handle:NanoVGHandle, x:Float, y:Float, w:Float, h:Float):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_rect({0}, {1}, {2}, {3}, {4})", handle, x, y, w, h);
		#end
	}

	public static function roundedRect(handle:NanoVGHandle, x:Float, y:Float, w:Float, h:Float, r:Float):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_rounded_rect({0}, {1}, {2}, {3}, {4}, {5})", handle, x, y, w, h, r);
		#end
	}

	public static function roundedRectVarying(handle:NanoVGHandle, x:Float, y:Float, w:Float, h:Float, topLeft:Float, topRight:Float, bottomRight:Float,
			bottomLeft:Float):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_rounded_rect_varying({0}, {1}, {2}, {3}, {4}, {5}, {6}, {7}, {8})", handle, x, y, w, h, topLeft, topRight, bottomRight,
			bottomLeft);
		#end
	}

	public static function fillLinearGradient(handle:NanoVGHandle, sx:Float, sy:Float, ex:Float, ey:Float, r0:Int, g0:Int, b0:Int, a0:Int, r1:Int, g1:Int,
			b1:Int, a1:Int):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_fill_linear_gradient({0}, {1}, {2}, {3}, {4}, {5}, {6}, {7}, {8}, {9}, {10}, {11}, {12})", handle, sx, sy, ex, ey, r0, g0, b0,
			a0, r1, g1, b1, a1);
		#end
	}

	public static function fillRadialGradient(handle:NanoVGHandle, cx:Float, cy:Float, innerRadius:Float, outerRadius:Float, r0:Int, g0:Int, b0:Int, a0:Int,
			r1:Int, g1:Int, b1:Int, a1:Int):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_fill_radial_gradient({0}, {1}, {2}, {3}, {4}, {5}, {6}, {7}, {8}, {9}, {10}, {11}, {12})", handle, cx, cy, innerRadius,
			outerRadius, r0, g0, b0, a0, r1, g1, b1, a1);
		#end
	}

	public static function circle(handle:NanoVGHandle, cx:Float, cy:Float, r:Float):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_circle({0}, {1}, {2}, {3})", handle, cx, cy, r);
		#end
	}

	public static function ellipse(handle:NanoVGHandle, cx:Float, cy:Float, rx:Float, ry:Float):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_ellipse({0}, {1}, {2}, {3}, {4})", handle, cx, cy, rx, ry);
		#end
	}

	public static function drawImageRect(handle:NanoVGHandle, image:Int, x:Float, y:Float, width:Float, height:Float, alpha:Float):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_draw_image_rect({0}, {1}, {2}, {3}, {4}, {5}, {6})", handle, image, x, y, width, height, alpha);
		#end
	}

	public static function replayPath(handle:NanoVGHandle, commands:Array<Int>, values:Array<Float>):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_replay_path({0}, {1}, {2})", handle, commands, values);
		#end
	}

	public static function fillRGBA(handle:NanoVGHandle, r:Int, g:Int, b:Int, a:Int):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_fill_rgba({0}, {1}, {2}, {3}, {4})", handle, r, g, b, a);
		#end
	}

	public static function strokeRGBA(handle:NanoVGHandle, r:Int, g:Int, b:Int, a:Int):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_stroke_rgba({0}, {1}, {2}, {3}, {4})", handle, r, g, b, a);
		#end
	}

	public static function strokeWidth(handle:NanoVGHandle, value:Float):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_stroke_width({0}, {1})", handle, value);
		#end
	}

	public static function lineCap(handle:NanoVGHandle, cap:Int):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_line_cap({0}, {1})", handle, cap);
		#end
	}

	public static function lineJoin(handle:NanoVGHandle, join:Int):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_line_join({0}, {1})", handle, join);
		#end
	}

	public static function miterLimit(handle:NanoVGHandle, value:Float):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_miter_limit({0}, {1})", handle, value);
		#end
	}

	public static function fill(handle:NanoVGHandle):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_fill({0})", handle);
		#end
	}

	public static function stroke(handle:NanoVGHandle):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_stroke({0})", handle);
		#end
	}

	public static function save(handle:NanoVGHandle):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_save({0})", handle);
		#end
	}

	public static function restore(handle:NanoVGHandle):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_restore({0})", handle);
		#end
	}

	public static function resetTransform(handle:NanoVGHandle):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_reset_transform({0})", handle);
		#end
	}

	public static function transform(handle:NanoVGHandle, a:Float, b:Float, c:Float, d:Float, tx:Float, ty:Float):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_transform({0}, {1}, {2}, {3}, {4}, {5}, {6})", handle, a, b, c, d, tx, ty);
		#end
	}

	public static function globalAlpha(handle:NanoVGHandle, alpha:Float):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_global_alpha({0}, {1})", handle, alpha);
		#end
	}

	public static function createImageRGBA(handle:NanoVGHandle, width:Int, height:Int, flags:Int, data:BytesData):Int
	{
		#if (cpp && windows)
		return untyped __cpp__("hx_nvg_create_image_rgba({0}, {1}, {2}, {3}, {4})", handle, width, height, flags, data);
		#else
		return -1;
		#end
	}

	public static function createImageFromHandle(handle:NanoVGHandle, textureId:Int, width:Int, height:Int, flags:Int):Int
	{
		#if (cpp && windows)
		return untyped __cpp__("hx_nvg_create_image_from_handle({0}, {1}, {2}, {3}, {4})", handle, textureId, width, height, flags);
		#else
		return -1;
		#end
	}

	public static function deleteImage(handle:NanoVGHandle, image:Int):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_delete_image({0}, {1})", handle, image);
		#end
	}

	public static function fillImagePaint(handle:NanoVGHandle, image:Int, width:Float, height:Float, a:Float, b:Float, c:Float, d:Float, tx:Float,
		ty:Float, alpha:Float):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_fill_image_paint({0}, {1}, {2}, {3}, {4}, {5}, {6}, {7}, {8}, {9}, {10})", handle, image, width, height, a, b, c, d, tx, ty,
			alpha);
		#end
	}

	public static function strokeImagePaint(handle:NanoVGHandle, image:Int, width:Float, height:Float, a:Float, b:Float, c:Float, d:Float, tx:Float,
		ty:Float, alpha:Float):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_stroke_image_paint({0}, {1}, {2}, {3}, {4}, {5}, {6}, {7}, {8}, {9}, {10})", handle, image, width, height, a, b, c, d, tx,
			ty, alpha);
		#end
	}

	public static function createFont(handle:NanoVGHandle, name:String, path:String):Int
	{
		#if (cpp && windows)
		return untyped __cpp__("hx_nvg_create_font({0}, {1}, {2})", handle, name, path);
		#else
		return -1;
		#end
	}

	public static function fontFace(handle:NanoVGHandle, name:String):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_font_face({0}, {1})", handle, name);
		#end
	}

	public static function fontSize(handle:NanoVGHandle, size:Float):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_font_size({0}, {1})", handle, size);
		#end
	}

	public static function textAlign(handle:NanoVGHandle, align:Int):Void
	{
		#if (cpp && windows)
		untyped __cpp__("hx_nvg_text_align({0}, {1})", handle, align);
		#end
	}

	public static function text(handle:NanoVGHandle, x:Float, y:Float, value:String):Float
	{
		#if (cpp && windows)
		return untyped __cpp__("hx_nvg_text({0}, {1}, {2}, {3})", handle, x, y, value);
		#else
		return 0;
		#end
	}
}
