package gx.rendering;

import lime.utils.Float32Array;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.math.Point;
import gx.math.Rectangle;
import gx.math.Vector3D;
import gx.rendering._internal.Projection3DLocal;

/**
 * Helper that projects 2D mesh vertices through Graphaxe's sprite-based 3D transform model.
 */
class Projection3D
{
	private static inline var MIN_FOCAL_DISTANCE:Float = 8.0;

	private var cachedFocalLength:Float = 480.0;
	private var cachedProjectionCenterX:Float = 0.0;
	private var cachedProjectionCenterY:Float = 0.0;
	private var cachedProjectedX:Float = 0.0;
	private var cachedProjectedY:Float = 0.0;
	private var hostTransform:Matrix;
	private var m00:Float = 1.0;
	private var m01:Float = 0.0;
	private var m02:Float = 0.0;
	private var m03:Float = 0.0;
	private var m10:Float = 0.0;
	private var m11:Float = 1.0;
	private var m12:Float = 0.0;
	private var m13:Float = 0.0;
	private var m20:Float = 0.0;
	private var m21:Float = 0.0;
	private var m22:Float = 1.0;
	private var m23:Float = 0.0;
	private var scratchLocal:Projection3DLocal;
	private var scratchBottomLeft:Point;
	private var scratchBottomRight:Point;
	private var scratchTopLeft:Point;
	private var scratchTopRight:Point;
	private var scratchCameraPosition:Vector3D;

	/** Creates an empty projection helper. */
	public function new()
	{
		hostTransform = new Matrix();
		scratchLocal = new Projection3DLocal();
		scratchTopLeft = new Point();
		scratchTopRight = new Point();
		scratchBottomRight = new Point();
		scratchBottomLeft = new Point();
		scratchCameraPosition = new Vector3D();
	}

	/**
	 * Configures the root projection from a top-level 3D sprite.
	 *
	 * @param sprite Root sprite that defines the 3D transform.
	 * @param sourceParentTransform Host transform that should wrap the projected output.
	 * @return This projection helper.
	 */
	public function configureRoot(sprite:Sprite, sourceParentTransform:Matrix):Projection3D
	{
		if (sourceParentTransform != null) hostTransform.copyFrom(sourceParentTransform);
		else hostTransform.identity();
		cachedFocalLength = sprite.focalLength;
		updateProjectionCenter(sprite);
		setFromSprite(sprite);
		return this;
	}

	/**
	 * Configures a nested projection relative to a parent 3D projection.
	 *
	 * @param sprite Nested sprite to project.
	 * @param parentProjection Parent projection helper.
	 * @param parentPlaneTransform Parent plane transform in 2D space.
	 * @return This projection helper.
	 */
	public function configureNested(sprite:Sprite, parentProjection:Projection3D, parentPlaneTransform:Matrix):Projection3D
	{
		hostTransform.copyFrom(parentProjection.hostTransform);
		cachedFocalLength = sprite.focalLength;
		cachedProjectionCenterX = parentProjection.cachedProjectionCenterX;
		cachedProjectionCenterY = parentProjection.cachedProjectionCenterY;

		var plane00 = parentPlaneTransform != null ? parentPlaneTransform.a : 1.0;
		var plane01 = parentPlaneTransform != null ? parentPlaneTransform.c : 0.0;
		var plane03 = parentPlaneTransform != null ? parentPlaneTransform.tx : 0.0;
		var plane10 = parentPlaneTransform != null ? parentPlaneTransform.b : 0.0;
		var plane11 = parentPlaneTransform != null ? parentPlaneTransform.d : 1.0;
		var plane13 = parentPlaneTransform != null ? parentPlaneTransform.ty : 0.0;

		var pm00 = parentProjection.m00 * plane00 + parentProjection.m01 * plane10;
		var pm01 = parentProjection.m00 * plane01 + parentProjection.m01 * plane11;
		var pm02 = parentProjection.m02;
		var pm03 = parentProjection.m00 * plane03 + parentProjection.m01 * plane13 + parentProjection.m03;
		var pm10 = parentProjection.m10 * plane00 + parentProjection.m11 * plane10;
		var pm11 = parentProjection.m10 * plane01 + parentProjection.m11 * plane11;
		var pm12 = parentProjection.m12;
		var pm13 = parentProjection.m10 * plane03 + parentProjection.m11 * plane13 + parentProjection.m13;
		var pm20 = parentProjection.m20 * plane00 + parentProjection.m21 * plane10;
		var pm21 = parentProjection.m20 * plane01 + parentProjection.m21 * plane11;
		var pm22 = parentProjection.m22;
		var pm23 = parentProjection.m20 * plane03 + parentProjection.m21 * plane13 + parentProjection.m23;

		var local = getLocalTransform(sprite);
		m00 = pm00 * local.m00 + pm01 * local.m10 + pm02 * local.m20;
		m01 = pm00 * local.m01 + pm01 * local.m11 + pm02 * local.m21;
		m02 = pm00 * local.m02 + pm01 * local.m12 + pm02 * local.m22;
		m03 = pm00 * local.m03 + pm01 * local.m13 + pm02 * local.m23 + pm03;
		m10 = pm10 * local.m00 + pm11 * local.m10 + pm12 * local.m20;
		m11 = pm10 * local.m01 + pm11 * local.m11 + pm12 * local.m21;
		m12 = pm10 * local.m02 + pm11 * local.m12 + pm12 * local.m22;
		m13 = pm10 * local.m03 + pm11 * local.m13 + pm12 * local.m23 + pm13;
		m20 = pm20 * local.m00 + pm21 * local.m10 + pm22 * local.m20;
		m21 = pm20 * local.m01 + pm21 * local.m11 + pm22 * local.m21;
		m22 = pm20 * local.m02 + pm21 * local.m12 + pm22 * local.m22;
		m23 = pm20 * local.m03 + pm21 * local.m13 + pm22 * local.m23 + pm23;
		return this;
	}

	/**
	 * Projects a point through the active 3D transform.
	 *
	 * @param transform Optional local 2D transform applied before projection.
	 * @param x Local x-position.
	 * @param y Local y-position.
	 * @param out Destination point.
	 * @return Projected point in stage-oriented coordinates.
	 */
	public function projectPoint(transform:Matrix, x:Float, y:Float, out:Point):Point
	{
		computeProjectedPosition(transform, x, y);
		return out.setTo(cachedProjectedX, cachedProjectedY);
	}

	/**
	 * Projects a rectangle and returns the axis-aligned bounds of the projected corners.
	 *
	 * @param transform Optional local 2D transform applied before projection.
	 * @param rect Source rectangle.
	 * @param out Destination rectangle.
	 * @return Axis-aligned projected bounds.
	 */
	public function transformRectangle(transform:Matrix, rect:Rectangle, out:Rectangle):Rectangle
	{
		var topLeft = projectPoint(transform, rect.x, rect.y, scratchTopLeft);
		var topRight = projectPoint(transform, rect.right, rect.y, scratchTopRight);
		var bottomRight = projectPoint(transform, rect.right, rect.bottom, scratchBottomRight);
		var bottomLeft = projectPoint(transform, rect.x, rect.bottom, scratchBottomLeft);

		var minX = Math.min(Math.min(topLeft.x, topRight.x), Math.min(bottomRight.x, bottomLeft.x));
		var minY = Math.min(Math.min(topLeft.y, topRight.y), Math.min(bottomRight.y, bottomLeft.y));
		var maxX = Math.max(Math.max(topLeft.x, topRight.x), Math.max(bottomRight.x, bottomLeft.x));
		var maxY = Math.max(Math.max(topLeft.y, topRight.y), Math.max(bottomRight.y, bottomLeft.y));
		return out.setTo(minX, minY, maxX - minX, maxY - minY);
	}

	/**
	 * Returns whether the active projected orientation should be culled.
	 *
	 * @param mode Triangle-culling mode.
	 * @return `true` when the projected winding should be culled.
	 */
	public function shouldCull(mode:TriangleCulling):Bool
	{
		if (mode == TriangleCulling.NONE) return false;
		if (mode == TriangleCulling.BOTH) return true;

		var origin = projectPoint(null, 0.0, 0.0, scratchTopLeft);
		var xAxis = projectPoint(null, 1.0, 0.0, scratchTopRight);
		var yAxis = projectPoint(null, 0.0, 1.0, scratchBottomLeft);
		var xDeltaX = xAxis.x - origin.x;
		var xDeltaY = xAxis.y - origin.y;
		var yDeltaX = yAxis.x - origin.x;
		var yDeltaY = yAxis.y - origin.y;
		var signedArea = xDeltaX * yDeltaY - xDeltaY * yDeltaX;

		// Treat the area as degenerate only relative to the projected axis lengths,
		// so genuinely edge-on (but non-zero) geometry still resolves via the sign test.
		var xAxisLength = Math.sqrt(xDeltaX * xDeltaX + xDeltaY * xDeltaY);
		var yAxisLength = Math.sqrt(yDeltaX * yDeltaX + yDeltaY * yDeltaY);
		if (Math.abs(signedArea) <= 0.000001 * xAxisLength * yAxisLength) return true;
		return mode == TriangleCulling.BACK ? signedArea < 0.0 : signedArea > 0.0;
	}

	/**
	 * Writes a projected position directly into a raw vertex buffer.
	 *
	 * @param target Destination raw vertex buffer.
	 * @param offset Float offset to write into.
	 * @param transform Optional local 2D transform applied before projection.
	 * @param localX Local x-position.
	 * @param localY Local y-position.
	 */
	public inline function writeProjectedPosition(target:Float32Array, offset:Int, transform:Matrix, localX:Float, localY:Float):Void
	{
		computeProjectedPosition(transform, localX, localY);
		target[offset] = cachedProjectedX;
		target[offset + 1] = cachedProjectedY;
	}

	private inline function computeProjectedPosition(transform:Matrix, localX:Float, localY:Float):Void
	{
		var transformedX = transform != null ? transform.a * localX + transform.c * localY + transform.tx : localX;
		var transformedY = transform != null ? transform.b * localX + transform.d * localY + transform.ty : localY;
		var worldX = m00 * transformedX + m01 * transformedY + m03;
		var worldY = m10 * transformedX + m11 * transformedY + m13;
		var worldZ = m20 * transformedX + m21 * transformedY + m23;
		var perspective = cachedFocalLength / Math.max(MIN_FOCAL_DISTANCE, cachedFocalLength - worldZ);
		var projectedX = cachedProjectionCenterX + (worldX - cachedProjectionCenterX) * perspective;
		var projectedY = cachedProjectionCenterY + (worldY - cachedProjectionCenterY) * perspective;

		cachedProjectedX = hostTransform.a * projectedX + hostTransform.c * projectedY + hostTransform.tx;
		cachedProjectedY = hostTransform.b * projectedX + hostTransform.d * projectedY + hostTransform.ty;
	}

	private inline function updateProjectionCenter(sprite:Sprite):Void
	{
		var stage = sprite != null ? sprite.stage : null;
		if (stage == null)
		{
			cachedProjectionCenterX = 0.0;
			cachedProjectionCenterY = 0.0;
			return;
		}

		var cameraSpace = sprite != null ? cast sprite.parent : null;
		var camera = stage.getCameraPosition(cameraSpace, scratchCameraPosition);
		cachedProjectionCenterX = camera.x;
		cachedProjectionCenterY = camera.y;
	}

	private inline function setFromSprite(sprite:Sprite):Void
	{
		var local = getLocalTransform(sprite);
		m00 = local.m00;
		m01 = local.m01;
		m02 = local.m02;
		m03 = local.m03;
		m10 = local.m10;
		m11 = local.m11;
		m12 = local.m12;
		m13 = local.m13;
		m20 = local.m20;
		m21 = local.m21;
		m22 = local.m22;
		m23 = local.m23;
	}

	private inline function getLocalTransform(sprite:Sprite):Projection3DLocal
	{
		var sinX = Math.sin(sprite.rotationX);
		var cosX = Math.cos(sprite.rotationX);
		var sinY = Math.sin(sprite.rotationY);
		var cosY = Math.cos(sprite.rotationY);
		var sinZ = Math.sin(sprite.rotationZ);
		var cosZ = Math.cos(sprite.rotationZ);
		var scaleX = sprite.scaleX;
		var scaleY = sprite.scaleY;
		var scaleZ = sprite.scaleZ;

		var local00 = scaleX * cosY * cosZ;
		var local10 = scaleX * cosY * sinZ;
		var local20 = -scaleX * sinY;

		var local01 = scaleY * (cosZ * sinX * sinY - sinZ * cosX);
		var local11 = scaleY * (sinZ * sinX * sinY + cosZ * cosX);
		var local21 = scaleY * (sinX * cosY);

		var local02 = scaleZ * (cosZ * cosX * sinY + sinZ * sinX);
		var local12 = scaleZ * (sinZ * cosX * sinY - cosZ * sinX);
		var local22 = scaleZ * (cosX * cosY);

		return scratchLocal.setTo(
			local00,
			local01,
			local02,
			sprite.x - (local00 * sprite.pivotX + local01 * sprite.pivotY + local02 * sprite.pivotZ),
			local10,
			local11,
			local12,
			sprite.y - (local10 * sprite.pivotX + local11 * sprite.pivotY + local12 * sprite.pivotZ),
			local20,
			local21,
			local22,
			sprite.z - (local20 * sprite.pivotX + local21 * sprite.pivotY + local22 * sprite.pivotZ)
		);
	}
}
