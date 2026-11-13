package cases.display;

import gx.display.RenderView;
import gx.display.RenderViewMode;
import gx.display.ButtonState;
import gx.display.CacheMode;
import gx.display.FrameLabel;
import gx.display.GridMode;
import gx.display.ShapeGraphicsData;
import gx.display.ShapePathCommand;
import gx.display.TileFlags;
import gx.display.TileMapRenderMode;
import gx.math.Rectangle;
import gx.rendering.AntialiasMode;
import gx.rendering.AntialiasModeTools;
import gx.rendering.FXAAQuality;
import gx.rendering.SMAAQuality;
import utest.Assert;
import utest.Test;

@:access(gx.display.RenderView)
class DisplayValueObjectTest extends Test
{
	public function testCachedTilePacketsDoNotAliasReusedBuildDescriptors():Void
	{
		var source = gx.rendering.BatchTextureInfo.textureArray(new gx.textures.TextureArrayFamily("packet-test"), null, 0);
		var first = new gx.display.TileMapLayer.TileRenderPacket(source, new gx.rendering.SamplerState(), 1);
		for (i in 0...4) first.textureInfo.selectorData[i] = 2;
		var second = new gx.display.TileMapLayer.TileRenderPacket(source, new gx.rendering.SamplerState(), 2);
		for (i in 0...8) second.textureInfo.selectorData[i] = 3;
		Assert.isFalse(first.textureInfo == second.textureInfo);
		Assert.isFalse(first.textureInfo.selectorData == second.textureInfo.selectorData);
		Assert.equals(4, first.textureInfo.selectorCount);
		Assert.equals(2, first.textureInfo.selectorData[0]);
		source.mode = gx.rendering.TextureBatchMode.SINGLE;
		source.arrayFamily = null;
		Assert.equals(gx.rendering.TextureBatchMode.TEXTURE_ARRAY, first.textureInfo.mode);
		Assert.notNull(first.textureInfo.arrayFamily);
		second.reset(source, new gx.rendering.SamplerState(), 1);
		Assert.equals(gx.rendering.TextureBatchMode.SINGLE, second.textureInfo.mode);
		Assert.isNull(second.textureInfo.selectorData);
		Assert.equals(2, first.textureInfo.selectorData[3]);
		var selectors = first.textureInfo.selectorData;
		source.mode = gx.rendering.TextureBatchMode.TEXTURE_ARRAY;
		first.reset(source, new gx.rendering.SamplerState(), 1);
		Assert.isTrue(selectors == first.textureInfo.selectorData);
	}

	public function testDisplayEnumsAndFrameLabelsExposeStablePublicContracts():Void
	{
		var scaleGrid = new Rectangle(2.0, 3.0, 10.0, 12.0);
		var tileGrid = new Rectangle(0.0, 0.0, 16.0, 16.0);
		var scaleMode = GridMode.Scale9(scaleGrid);
		var scaleTiledMode = GridMode.Scale9Tiled(scaleGrid, true, false);
		var tileMode = GridMode.Tile(tileGrid);
		var label = new FrameLabel("intro", 3);

		Assert.equals("up", ButtonState.UP);
		Assert.equals("down", ButtonState.DOWN);
		Assert.equals("over", ButtonState.OVER);
		Assert.equals("disabled", ButtonState.DISABLED);
		Assert.isTrue(ButtonState.isValid(ButtonState.UP));
		Assert.isFalse(ButtonState.isValid(cast "pressed"));

		Assert.equals("none", CacheMode.NONE);
		Assert.equals("source", CacheMode.SOURCE);
		Assert.isTrue(CacheMode.isValid(CacheMode.NONE));
		Assert.isFalse(CacheMode.isValid(cast "bitmap"));

		Assert.equals("None", Type.enumConstructor(GridMode.None));
		Assert.equals("Scale9", Type.enumConstructor(scaleMode));
		Assert.equals("Scale9Tiled", Type.enumConstructor(scaleTiledMode));
		Assert.equals("Tile", Type.enumConstructor(tileMode));
		Assert.isTrue(switch (scaleMode)
		{
			case GridMode.Scale9(grid): grid == scaleGrid;
			default: false;
		});
		Assert.isTrue(switch (scaleTiledMode)
		{
			case GridMode.Scale9Tiled(grid, repeatCenterX, repeatCenterY):
				grid == scaleGrid && repeatCenterX && !repeatCenterY;
			default: false;
		});
		Assert.isTrue(switch (tileMode)
		{
			case GridMode.Tile(grid): grid == tileGrid;
			default: false;
		});

		Assert.equals(0, TileFlags.NONE);
		Assert.equals(1, TileFlags.FLIP_X);
		Assert.equals(2, TileFlags.FLIP_Y);
		Assert.equals(4, TileFlags.ROTATE_90);
		Assert.equals(8, TileFlags.ROTATE_180);
		Assert.equals(16, TileFlags.ROTATE_270);

		var normalizedRotation = TileFlags.normalize(TileFlags.FLIP_X | TileFlags.ROTATE_90 | TileFlags.ROTATE_180 | 64);
		Assert.isTrue(normalizedRotation.has(TileFlags.FLIP_X));
		Assert.isFalse(normalizedRotation.has(TileFlags.FLIP_Y));
		Assert.isFalse(normalizedRotation.has(TileFlags.ROTATE_90));
		Assert.isTrue(normalizedRotation.has(TileFlags.ROTATE_180));
		Assert.isFalse(normalizedRotation.has(TileFlags.ROTATE_270));

		Assert.equals("auto", TileMapRenderMode.AUTO);
		Assert.equals("direct", TileMapRenderMode.DIRECT);
		Assert.equals("shared", TileMapRenderMode.SHARED);

		Assert.equals("intro", label.name);
		Assert.equals(3, label.frame);
	}

	public function testShapeGraphicsCommandsPreserveDeclarativePayloads():Void
	{
		var move = ShapePathCommand.MoveTo(1.5, 2.5);
		var line = ShapePathCommand.LineTo(3.0, 4.0);
		var curve = ShapePathCommand.CurveTo(5.0, 6.0, 7.0, 8.0);
		var path = ShapeGraphicsData.Path([move, line, curve]);
		var fill = ShapeGraphicsData.SolidFill(0x336699, 0.75);

		Assert.equals("MoveTo", Type.enumConstructor(move));
		Assert.equals("LineTo", Type.enumConstructor(line));
		Assert.equals("CurveTo", Type.enumConstructor(curve));
		Assert.equals("Path", Type.enumConstructor(path));
		Assert.equals("SolidFill", Type.enumConstructor(fill));
		Assert.equals("EndFill", Type.enumConstructor(ShapeGraphicsData.EndFill));

		Assert.isTrue(switch (move)
		{
			case ShapePathCommand.MoveTo(x, y): x == 1.5 && y == 2.5;
			default: false;
		});
		Assert.isTrue(switch (line)
		{
			case ShapePathCommand.LineTo(x, y): x == 3.0 && y == 4.0;
			default: false;
		});
		Assert.isTrue(switch (curve)
		{
			case ShapePathCommand.CurveTo(controlX, controlY, anchorX, anchorY):
				controlX == 5.0 && controlY == 6.0 && anchorX == 7.0 && anchorY == 8.0;
			default: false;
		});
		Assert.isTrue(switch (fill)
		{
			case ShapeGraphicsData.SolidFill(color, alpha): color == 0x336699 && alpha == 0.75;
			default: false;
		});
		Assert.isTrue(switch (path)
		{
			case ShapeGraphicsData.Path(commands):
				commands.length == 3
				&& Type.enumConstructor(commands[0]) == "MoveTo"
				&& Type.enumConstructor(commands[1]) == "LineTo"
				&& Type.enumConstructor(commands[2]) == "CurveTo";
			default: false;
		});
	}

	public function testRenderViewModesAndPerViewAntialiasStateNormalizeCleanly():Void
	{
		var view = new RenderView(80.0, 48.0);

		Assert.equals(RenderViewMode.OFFSCREEN, view.renderViewMode);
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.OFF, view.antialiasMode));

		view.renderViewMode = RenderViewMode.DIRECT;
		Assert.isTrue(view.__wantsDirectRender());

		view.antialiasMode = AntialiasMode.FXAA(cast null);
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.FXAA(FXAAQuality.MEDIUM), view.antialiasMode));
		Assert.isFalse(view.__wantsDirectRender());

		view.antialiasMode = AntialiasMode.SMAA(SMAAQuality.ULTRA);
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.SMAA(SMAAQuality.ULTRA), view.antialiasMode));
		Assert.isFalse(view.__wantsDirectRender());

		view.antialiasMode = AntialiasMode.MSAA(1);
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.OFF, view.antialiasMode));
		Assert.isTrue(view.__wantsDirectRender());

		view.renderViewMode = null;
		Assert.equals(RenderViewMode.OFFSCREEN, view.renderViewMode);
	}
}
