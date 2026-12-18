package gx.display;

import lime.utils.Float32Array;
import gx.math.Rectangle;
import gx.textures.Texture;

/**
 * Textured quad with optional scale-9 and tiled mesh generation.
 */
class Image extends Quad
{
	private static inline var EPSILON:Float = 0.0001;

	/** Active image grid mode used to rebuild the underlying mesh geometry. */
	public var gridMode(get, set):GridMode;

	private var buildAlpha:Float = 1.0;
	private var buildColor:Int = 0xFFFFFF;
	private var buildIndexCount:Int = 0;
	private var buildVertexCount:Int = 0;
	private var gridModeValue:GridMode = GridMode.None;
	/** Counts what was asked of `ImageTools.loadAsync` for this image: only the last counts when it comes. */
	@:allow(gx.utils.ImageTools)
	private var asyncRequest:Int = 0;

	/**
	 * Creates an image from a texture.
	 *
	 * @param texture Texture to display.
	 * @param color Uniform vertex color multiplier in `0xRRGGBB` form.
	 */
	public function new(texture:Texture, color:Int = 0xFFFFFF)
	{
		super(texture.frameWidth, texture.frameHeight, color);
		this.texture = texture;
	}

	override private function get_texture():Texture
	{
		return material.texture;
	}

	override private function set_texture(value:Texture):Texture
	{
		if (material.texture == value) return value;
		material.texture = value;
		if (value == null)
		{
			__setSizeRaw(0.0, 0.0);
			clearTextureGeometry();
		}
		else
		{
			__setSizeRaw(value.frameWidth, value.frameHeight);
			updateTextureGeometry();
		}
		return value;
	}

	override private function __onTexturePlacementChanged():Void
	{
		if (material.texture != null) updateTextureGeometry();
	}

	override function set_width(value:Float):Float
	{
		if (width == value) return value;
		__setSizeRaw(value, height);
		updateTextureGeometry();
		return value;
	}

	override function set_height(value:Float):Float
	{
		if (height == value) return value;
		__setSizeRaw(width, value);
		updateTextureGeometry();
		return value;
	}

	private function get_gridMode():GridMode
	{
		return cloneGridMode(gridModeValue);
	}

	private function set_gridMode(value:GridMode):GridMode
	{
		gridModeValue = cloneGridMode(value != null ? value : GridMode.None);
		updateTextureGeometry();
		return cloneGridMode(gridModeValue);
	}

	@:allow(gx.utils.ImageTools)
	private inline function __getTileGridRaw():Rectangle
	{
		return switch (gridModeValue)
		{
			case Tile(tileGrid): tileGrid;
			default: null;
		};
	}

	@:allow(gx.utils.ImageTools)
	private inline function __setTileGridRaw(x:Float, y:Float, width:Float, height:Float):Void
	{
		var tileGrid = __getTileGridRaw();
		if (tileGrid == null)
		{
			gridModeValue = GridMode.Tile(new Rectangle(x, y, width, height));
			updateTextureGeometry();
			return;
		}

		if (tileGrid.x == x && tileGrid.y == y && tileGrid.width == width && tileGrid.height == height) return;

		tileGrid.x = x;
		tileGrid.y = y;
		tileGrid.width = width;
		tileGrid.height = height;
		updateTextureGeometry();
	}

	private function updateTextureGeometry():Void
	{
		var activeTexture = material.texture;
		if (activeTexture == null) return;

		switch (gridModeValue)
		{
			case None:
				applyTextureGeometry(activeTexture, width, height);

			case Scale9(grid):
				if (grid == null) applyTextureGeometry(activeTexture, width, height);
				else applyScale9Geometry(activeTexture, width, height, grid);

			case Scale9Tiled(grid, repeatCenterX, repeatCenterY):
				if (grid == null) applyTextureGeometry(activeTexture, width, height);
				else applyScale9TiledGeometry(activeTexture, width, height, grid, repeatCenterX, repeatCenterY);

			case Tile(tileGrid):
				if (tileGrid == null) applyTextureGeometry(activeTexture, width, height);
				else applyTileGridGeometry(activeTexture, width, height, tileGrid);
		}
	}

	@:dox(hide)
	@:allow(gx.text.BitmapFont)
	private function __restoreTextureAfterMaterialSync(texture:Texture):Void
	{
		material.texture = texture;
		if (texture == null)
		{
			__setSizeRaw(0.0, 0.0);
			clearTextureGeometry();
		}
		else
		{
			updateTextureGeometry();
		}
	}

	@:dox(hide)
	@:allow(gx.display.Animation)
	private function __applyFrameTexture(value:Texture, layout:Float32Array):Texture
	{
		var previousTexture = material.texture;
		var previousTextureLive = previousTexture != null && previousTexture.data != null && previousTexture.region != null;
		var preserveWidth = previousTextureLive && Math.abs(width - previousTexture.frameWidth) > 0.0001;
		var preserveHeight = previousTextureLive && Math.abs(height - previousTexture.frameHeight) > 0.0001;
		var nextWidth = preserveWidth ? width : (value != null ? value.frameWidth : 0.0);
		var nextHeight = preserveHeight ? height : (value != null ? value.frameHeight : 0.0);

		if (material.texture != value) material.texture = value;
		if (value == null)
		{
			__setSizeRaw(0.0, 0.0);
			clearTextureGeometry();
			return value;
		}

		__setSizeRaw(nextWidth, nextHeight);

		switch (gridModeValue)
		{
			case None:
				updateTextureGeometry();
			default:
				updateTextureGeometry();
		}

		return value;
	}

	private inline function clearTextureGeometry():Void
	{
		vertexData.setNumVertices(0);
		indexData.setNumIndices(0);
		setVertexDataChanged();
		setIndexDataChanged();
	}

	private inline function ensureQuadTopology():Void
	{
		vertexData.setNumVertices(4);
		indexData.setNumIndices(6);
		indexData.setIndex(0, 0);
		indexData.setIndex(1, 1);
		indexData.setIndex(2, 2);
		indexData.setIndex(3, 0);
		indexData.setIndex(4, 2);
		indexData.setIndex(5, 3);
	}

	private inline function applyTextureGeometry(activeTexture:Texture, width:Float, height:Float, ?layout:Float32Array):Void
	{
		ensureQuadTopology();

		var raw = vertexData.rawData;

		if (layout != null)
		{
			raw[0] = layout[0];
			raw[1] = layout[1];
			raw[2] = layout[2];
			raw[3] = layout[3];

			raw[8] = layout[4];
			raw[9] = layout[5];
			raw[10] = layout[6];
			raw[11] = layout[7];

			raw[16] = layout[8];
			raw[17] = layout[9];
			raw[18] = layout[10];
			raw[19] = layout[11];

			raw[24] = layout[12];
			raw[25] = layout[13];
			raw[26] = layout[14];
			raw[27] = layout[15];
			setVertexDataChanged();
			setIndexDataChanged();
			return;
		}

		var scaleX = activeTexture.frameWidth != 0.0 ? width / activeTexture.frameWidth : 1.0;
		var scaleY = activeTexture.frameHeight != 0.0 ? height / activeTexture.frameHeight : 1.0;
		var left = -activeTexture.frameX * scaleX;
		var top = -activeTexture.frameY * scaleY;
		var right = left + activeTexture.trimmedWidth * scaleX;
		var bottom = top + activeTexture.trimmedHeight * scaleY;

		var u1 = activeTexture.u1;
		var v1 = activeTexture.v1;
		var u2 = activeTexture.u2;
		var v2 = activeTexture.v2;

		if (activeTexture.rotated)
		{
			raw[0] = left;
			raw[1] = top;
			raw[2] = u2;
			raw[3] = v1;

			raw[8] = right;
			raw[9] = top;
			raw[10] = u2;
			raw[11] = v2;

			raw[16] = right;
			raw[17] = bottom;
			raw[18] = u1;
			raw[19] = v2;

			raw[24] = left;
			raw[25] = bottom;
			raw[26] = u1;
			raw[27] = v1;
		}
		else
		{
			raw[0] = left;
			raw[1] = top;
			raw[2] = u1;
			raw[3] = v1;

			raw[8] = right;
			raw[9] = top;
			raw[10] = u2;
			raw[11] = v1;

			raw[16] = right;
			raw[17] = bottom;
			raw[18] = u2;
			raw[19] = v2;

			raw[24] = left;
			raw[25] = bottom;
			raw[26] = u1;
			raw[27] = v2;
		}

		setVertexDataChanged();
		setIndexDataChanged();
	}

	private function applyScale9Geometry(activeTexture:Texture, width:Float, height:Float, grid:Rectangle):Void
	{
		applyScale9GridGeometry(activeTexture, width, height, grid, false, false);
	}

	private function applyScale9TiledGeometry(activeTexture:Texture, width:Float, height:Float, grid:Rectangle, repeatCenterX:Bool, repeatCenterY:Bool):Void
	{
		applyScale9GridGeometry(activeTexture, width, height, grid, repeatCenterX, repeatCenterY);
	}

	private function applyScale9GridGeometry(activeTexture:Texture, width:Float, height:Float, grid:Rectangle, repeatCenterX:Bool, repeatCenterY:Bool):Void
	{
		var frameWidth = activeTexture.frameWidth;
		var frameHeight = activeTexture.frameHeight;
		if (frameWidth <= 0.0 || frameHeight <= 0.0 || width <= 0.0 || height <= 0.0)
		{
			applyTextureGeometry(activeTexture, width, height);
			return;
		}

		var left = clampFloat(grid.x, 0.0, frameWidth);
		var right = clampFloat(grid.right, left, frameWidth);
		var top = clampFloat(grid.y, 0.0, frameHeight);
		var bottom = clampFloat(grid.bottom, top, frameHeight);

		var sourceX = activeTexture.frame != null ? -activeTexture.frame.x : 0.0;
		var sourceY = activeTexture.frame != null ? -activeTexture.frame.y : 0.0;
		var sourceWidth = activeTexture.trimmedWidth;
		var sourceHeight = activeTexture.trimmedHeight;
		if (sourceWidth <= 0.0 || sourceHeight <= 0.0)
		{
			applyTextureGeometry(activeTexture, width, height);
			return;
		}

		var sourceCols = [0.0, left, right, frameWidth];
		var sourceRows = [0.0, top, bottom, frameHeight];
		var targetCols = buildScale9TargetCuts(width, left, frameWidth - right);
		var targetRows = buildScale9TargetCuts(height, top, frameHeight - bottom);
		var sourceRight = sourceX + sourceWidth;
		var sourceBottom = sourceY + sourceHeight;

		beginGeometryBuild();

		for (row in 0...3)
		{
			var sourceTop = sourceRows[row];
			var sourceBottomEdge = sourceRows[row + 1];
			var visibleTop = Math.max(sourceTop, sourceY);
			var visibleBottom = Math.min(sourceBottomEdge, sourceBottom);
			if (visibleBottom <= visibleTop) continue;

			var targetTop = interpolateScale9Segment(targetRows[row], targetRows[row + 1], sourceTop, sourceBottomEdge, visibleTop);
			var targetBottom = interpolateScale9Segment(targetRows[row], targetRows[row + 1], sourceTop, sourceBottomEdge, visibleBottom);
			var localV1 = (visibleTop - sourceY) / sourceHeight;
			var localV2 = (visibleBottom - sourceY) / sourceHeight;

			for (col in 0...3)
			{
				var sourceLeft = sourceCols[col];
				var sourceRightEdge = sourceCols[col + 1];
				var visibleLeft = Math.max(sourceLeft, sourceX);
				var visibleRight = Math.min(sourceRightEdge, sourceRight);
				if (visibleRight <= visibleLeft) continue;

				var targetLeft = interpolateScale9Segment(targetCols[col], targetCols[col + 1], sourceLeft, sourceRightEdge, visibleLeft);
				var targetRight = interpolateScale9Segment(targetCols[col], targetCols[col + 1], sourceLeft, sourceRightEdge, visibleRight);
				var localU1 = (visibleLeft - sourceX) / sourceWidth;
				var localU2 = (visibleRight - sourceX) / sourceWidth;
				var cellWidth = targetRight - targetLeft;
				var cellHeight = targetBottom - targetTop;
				if (cellWidth <= 0.0 || cellHeight <= 0.0) continue;
				var tileHorizontally = repeatCenterX && col == 1;
				var tileVertically = repeatCenterY && row == 1;

				if (tileHorizontally || tileVertically)
				{
					appendRepeatedCellGeometry(
						activeTexture,
						targetLeft,
						targetTop,
						cellWidth,
						cellHeight,
						localU1,
						localV1,
						localU2,
						localV2,
						visibleRight - visibleLeft,
						visibleBottom - visibleTop,
						tileHorizontally,
						tileVertically
					);
				}
				else
				{
					appendQuadGeometry(activeTexture, targetLeft, targetTop, cellWidth, cellHeight, localU1, localV1, localU2, localV2);
				}
			}
		}

		finishGeometryBuild();
	}

	private static function buildScale9TargetCuts(total:Float, fixedStart:Float, fixedEnd:Float):Array<Float>
	{
		if (total <= 0.0)
		{
			return [0.0, 0.0, 0.0, 0.0];
		}

		var fixedTotal = fixedStart + fixedEnd;
		if (fixedTotal <= EPSILON)
		{
			return [0.0, 0.0, total, total];
		}

		if (total >= fixedTotal - EPSILON)
		{
			return [0.0, fixedStart, total - fixedEnd, total];
		}

		var scale = total / fixedTotal;
		var scaledStart = fixedStart * scale;
		var scaledEnd = fixedEnd * scale;
		return [0.0, scaledStart, total - scaledEnd, total];
	}

	private static inline function clampFloat(value:Float, minimum:Float, maximum:Float):Float
	{
		return Math.max(minimum, Math.min(maximum, value));
	}

	private static function interpolateScale9Segment(targetStart:Float, targetEnd:Float, sourceStart:Float, sourceEnd:Float, value:Float):Float
	{
		var span = sourceEnd - sourceStart;
		if (Math.abs(span) <= EPSILON) return targetStart;
		return targetStart + (targetEnd - targetStart) * ((value - sourceStart) / span);
	}

	private function applyTileGridGeometry(activeTexture:Texture, width:Float, height:Float, tileGrid:Rectangle):Void
	{
		var frameWidth = activeTexture.frameWidth;
		var frameHeight = activeTexture.frameHeight;
		if (frameWidth <= 0.0 || frameHeight <= 0.0 || width <= 0.0 || height <= 0.0)
		{
			applyTextureGeometry(activeTexture, width, height);
			return;
		}

		// Tile mode defines the repeated tile in local image space. The image width/height set the
		// filled area, but should not implicitly scale the repeat size; callers can still scale the
		// whole display object through normal transforms when they want that behavior.
		var tileFrameWidth = tileGrid.width > 0.0 ? tileGrid.width : frameWidth;
		var tileFrameHeight = tileGrid.height > 0.0 ? tileGrid.height : frameHeight;
		if (tileFrameWidth <= 0.0 || tileFrameHeight <= 0.0)
		{
			applyTextureGeometry(activeTexture, width, height);
			return;
		}

		var tileWidth = activeTexture.trimmedWidth * (tileFrameWidth / frameWidth);
		var tileHeight = activeTexture.trimmedHeight * (tileFrameHeight / frameHeight);
		var tileX = activeTexture.frame != null ? -activeTexture.frame.x * (tileFrameWidth / frameWidth) : 0.0;
		var tileY = activeTexture.frame != null ? -activeTexture.frame.y * (tileFrameHeight / frameHeight) : 0.0;
		var modX = tileGrid.x % tileFrameWidth;
		var modY = tileGrid.y % tileFrameHeight;

		if (modX < 0.0) modX += tileFrameWidth;
		if (modY < 0.0) modY += tileFrameHeight;

		var startX = modX + tileX;
		var startY = modY + tileY;

		if (startX > tileFrameWidth - tileWidth) startX -= tileFrameWidth;
		if (startY > tileFrameHeight - tileHeight) startY -= tileFrameHeight;

		beginGeometryBuild();

		var currentY = startY;
		while (currentY < height - EPSILON)
		{
			var currentX = startX;
			while (currentX < width - EPSILON)
			{
				var left = currentX < 0.0 ? 0.0 : currentX;
				var top = currentY < 0.0 ? 0.0 : currentY;
				var right = currentX + tileWidth > width ? width : currentX + tileWidth;
				var bottom = currentY + tileHeight > height ? height : currentY + tileHeight;

				appendQuadGeometry(
					activeTexture,
					left,
					top,
					right - left,
					bottom - top,
					(left - currentX) / tileWidth,
					(top - currentY) / tileHeight,
					(right - currentX) / tileWidth,
					(bottom - currentY) / tileHeight
				);

				currentX += tileFrameWidth;
			}

			currentY += tileFrameHeight;
		}

		finishGeometryBuild();
	}

	private inline function beginGeometryBuild():Void
	{
		buildVertexCount = 0;
		buildIndexCount = 0;
		buildColor = color;
		buildAlpha = vertexData.numVertices > 0 ? vertexData.getAlpha(0) : 1.0;
	}

	private inline function finishGeometryBuild():Void
	{
		vertexData.setNumVertices(buildVertexCount);
		indexData.setNumIndices(buildIndexCount);
		setVertexDataChanged();
		setIndexDataChanged();
	}

	private function appendQuadGeometry(texture:Texture, x:Float, y:Float, width:Float, height:Float, u1:Float, v1:Float, u2:Float, v2:Float):Void
	{
		if (width <= 0.0 || height <= 0.0) return;

		vertexData.ensureCapacity(buildVertexCount + 4);
		indexData.ensureCapacity(buildIndexCount + 6);

		var vertexID = buildVertexCount;
		vertexData.setNumVertices(buildVertexCount + 4);
		indexData.setNumIndices(buildIndexCount + 6);

		vertexData.setPosition(vertexID, x, y);
		writeNormalizedTexCoords(texture, vertexID, u1, v1);
		vertexData.setColor(vertexID, buildColor);
		vertexData.setAlpha(vertexID, buildAlpha);

		vertexData.setPosition(vertexID + 1, x + width, y);
		writeNormalizedTexCoords(texture, vertexID + 1, u2, v1);
		vertexData.setColor(vertexID + 1, buildColor);
		vertexData.setAlpha(vertexID + 1, buildAlpha);

		vertexData.setPosition(vertexID + 2, x + width, y + height);
		writeNormalizedTexCoords(texture, vertexID + 2, u2, v2);
		vertexData.setColor(vertexID + 2, buildColor);
		vertexData.setAlpha(vertexID + 2, buildAlpha);

		vertexData.setPosition(vertexID + 3, x, y + height);
		writeNormalizedTexCoords(texture, vertexID + 3, u1, v2);
		vertexData.setColor(vertexID + 3, buildColor);
		vertexData.setAlpha(vertexID + 3, buildAlpha);

		indexData.setIndex(buildIndexCount, vertexID);
		indexData.setIndex(buildIndexCount + 1, vertexID + 1);
		indexData.setIndex(buildIndexCount + 2, vertexID + 2);
		indexData.setIndex(buildIndexCount + 3, vertexID);
		indexData.setIndex(buildIndexCount + 4, vertexID + 2);
		indexData.setIndex(buildIndexCount + 5, vertexID + 3);

		buildVertexCount += 4;
		buildIndexCount += 6;
	}

	private function appendRepeatedCellGeometry(texture:Texture, x:Float, y:Float, width:Float, height:Float, u1:Float, v1:Float, u2:Float, v2:Float, tileWidth:Float,
		tileHeight:Float, repeatX:Bool, repeatY:Bool):Void
	{
		var resolvedTileWidth = repeatX ? tileWidth : width;
		var resolvedTileHeight = repeatY ? tileHeight : height;
		if (resolvedTileWidth <= EPSILON || resolvedTileHeight <= EPSILON)
		{
			appendQuadGeometry(texture, x, y, width, height, u1, v1, u2, v2);
			return;
		}

		var maxX = x + width;
		var maxY = y + height;
		var uSpan = u2 - u1;
		var vSpan = v2 - v1;
		var currentY = y;

		while (currentY < maxY - EPSILON)
		{
			var quadHeight = repeatY ? Math.min(resolvedTileHeight, maxY - currentY) : (maxY - currentY);
			var quadV2 = repeatY ? (v1 + (vSpan * (quadHeight / resolvedTileHeight))) : v2;
			var currentX = x;

			while (currentX < maxX - EPSILON)
			{
				var quadWidth = repeatX ? Math.min(resolvedTileWidth, maxX - currentX) : (maxX - currentX);
				var quadU2 = repeatX ? (u1 + (uSpan * (quadWidth / resolvedTileWidth))) : u2;
				appendQuadGeometry(texture, currentX, currentY, quadWidth, quadHeight, u1, v1, quadU2, quadV2);

				if (!repeatX) break;
				currentX += resolvedTileWidth;
			}

			if (!repeatY) break;
			currentY += resolvedTileHeight;
		}
	}

	private inline function writeNormalizedTexCoords(texture:Texture, vertexID:Int, localU:Float, localV:Float):Void
	{
		var u:Float;
		var v:Float;

		if (texture.rotated)
		{
			u = texture.u2 + (texture.u1 - texture.u2) * localV;
			v = texture.v1 + (texture.v2 - texture.v1) * localU;
		}
		else
		{
			u = texture.u1 + (texture.u2 - texture.u1) * localU;
			v = texture.v1 + (texture.v2 - texture.v1) * localV;
		}

		vertexData.setTexCoords(vertexID, u, v);
	}

	private static function cloneGridMode(mode:GridMode):GridMode
	{
		return switch (mode)
		{
			case null, None: GridMode.None;
			case Scale9(grid): GridMode.Scale9(grid != null ? grid.clone() : null);
			case Scale9Tiled(grid, repeatCenterX, repeatCenterY):
				GridMode.Scale9Tiled(grid != null ? grid.clone() : null, repeatCenterX, repeatCenterY);
			case Tile(tileGrid): GridMode.Tile(tileGrid != null ? tileGrid.clone() : null);
		}
	}
}
