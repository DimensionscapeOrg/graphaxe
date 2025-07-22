package cases.assets;

import gx.assets.AnyAssetRef;
import gx.assets.AssetBundleRef;
import gx.assets.AssetCacheHint;
import gx.assets.AssetCatalog;
import gx.assets.AssetCatalogBundle;
import gx.assets.AssetCatalogEntry;
import gx.assets.AssetCatalogNode;
import gx.assets.AssetKind;
import gx.assets.AssetRef;
import gx.assets.PackedTextureVariant;
import gx.assets.PackedTextureVariantFamily;
import utest.Assert;
import utest.Test;

class AssetCatalogTest extends Test
{
	public function testAssetCatalogNormalizesPathsAndResolvesEntriesBundlesAndChildren():Void
	{
		var button = new AssetCatalogEntry();
		button.id = 7;
		button.alias = "button";
		button.kind = AssetKind.TEXTURE;
		button.logicalPath = "\\ui\\button";
		button.runtimePath = "assets/ui/button.png";
		button.sourcePath = "source/ui/button.psd";
		button.textureVariants.push(new PackedTextureVariant(PackedTextureVariantFamily.BC7, "assets/ui/button.bc7"));

		var font = new AssetCatalogEntry();
		font.id = 8;
		font.kind = AssetKind.FONT;
		font.logicalPath = "/fonts/main/";
		font.runtimePath = "assets/fonts/main.ttf";
		font.residentId = 7;

		var root = new AssetCatalogNode();
		root.name = "";
		root.path = "/";
		root.children = ["/ui/", "fonts/"];

		var ui = new AssetCatalogNode();
		ui.name = "ui";
		ui.path = "/ui/";
		ui.entryId = 7;

		var fonts = new AssetCatalogNode();
		fonts.name = "fonts";
		fonts.path = "fonts/";
		fonts.children = ["/fonts/main/"];

		var mainFont = new AssetCatalogNode();
		mainFont.name = "main";
		mainFont.path = "/fonts/main/";
		mainFont.entryId = 8;

		var bundle = new AssetCatalogBundle();
		bundle.id = 2;
		bundle.name = "core";
		bundle.entryIds = [7, 8];

		var catalog = new AssetCatalog("game.assets", [button, font], [root, ui, fonts, mainFont], [bundle]);
		var buttonRef:AnyAssetRef = catalog.resolve("/ui/button/");
		var fontRef:AssetRef<Dynamic> = cast new AssetRef<Dynamic>(8);
		var bundleRef:AssetBundleRef = catalog.resolveBundle("core");

		Assert.equals("", AssetCatalog.normalizePath("/"));
		Assert.equals("fonts/main", AssetCatalog.normalizePath("\\fonts\\main\\"));
		Assert.equals("game.assets", catalog.packageName);

		Assert.equals("ui/button", button.logicalPath);
		Assert.equals("fonts/main", font.logicalPath);
		Assert.equals("", root.path);
		Assert.equals("ui", ui.path);
		Assert.equals("fonts", fonts.path);
		Assert.equals("fonts/main", mainFont.path);

		Assert.equals(button, catalog.entry("ui/button"));
		Assert.equals(font, catalog.entry("/fonts/main/"));
		Assert.isNull(catalog.entry("missing"));

		Assert.equals(bundle, catalog.bundle("core"));
		Assert.isNull(catalog.bundle("missing"));

		Assert.same(["ui", "fonts"], nodePaths(catalog.children("")));
		Assert.same(["fonts/main"], nodePaths(catalog.children("fonts")));
		Assert.same([], nodePaths(catalog.children("missing")));

		Assert.same([7], entryIds(catalog.entriesAt("")));
		Assert.same([7, 8], entryIds(catalog.entriesAt("", true)));
		Assert.same([8], entryIds(catalog.entriesAt("fonts", true)));
		Assert.same([], entryIds(catalog.entriesAt("missing", true)));

		Assert.isTrue(buttonRef.isValid());
		Assert.equals(7, buttonRef.id);
		Assert.equals(button, catalog.getEntry(buttonRef));
		Assert.equals(font, catalog.getEntry(fontRef));
		Assert.isNull(catalog.getEntry(cast -1));

		Assert.isTrue(bundleRef.isValid());
		Assert.equals(2, bundleRef.id);
		Assert.equals(bundle, catalog.getBundle(bundleRef));
		Assert.isNull(catalog.getBundle(cast -1));
	}

	public function testAssetEntryAndRefDefaultsStaySensible():Void
	{
		var entry = new AssetCatalogEntry();
		var node = new AssetCatalogNode();
		var bundle = new AssetCatalogBundle();
		var variant = new PackedTextureVariant(PackedTextureVariantFamily.ASTC, "textures/ui/button.astc");
		var validRef = new AssetRef<Dynamic>(3);
		var invalidRef = new AssetRef<Dynamic>(-1);
		var validBundle = new AssetBundleRef(4);
		var invalidBundle = new AssetBundleRef(-1);

		Assert.equals(AssetCacheHint.AUTO, entry.cacheHint);
		Assert.isNull(entry.decoderSource);
		Assert.equals(AssetKind.BYTES, entry.kind);
		Assert.equals(-1, entry.residentId);
		Assert.equals(0, entry.textureVariants.length);

		Assert.equals("", node.name);
		Assert.equals("", node.path);
		Assert.equals(-1, node.entryId);
		Assert.equals(0, node.children.length);

		Assert.equals("", bundle.name);
		Assert.equals(-1, bundle.id);
		Assert.equals(0, bundle.entryIds.length);

		Assert.equals(PackedTextureVariantFamily.ASTC, variant.family);
		Assert.equals("textures/ui/button.astc", variant.path);

		Assert.isTrue(validRef.isValid());
		Assert.equals(3, validRef.id);
		Assert.isFalse(invalidRef.isValid());
		Assert.equals(-1, invalidRef.id);

		Assert.isTrue(validBundle.isValid());
		Assert.equals(4, validBundle.id);
		Assert.isFalse(invalidBundle.isValid());
		Assert.equals(-1, invalidBundle.id);
	}

	private static function entryIds(entries:Array<AssetCatalogEntry>):Array<Int>
	{
		var result:Array<Int> = [];

		for (entry in entries)
		{
			result.push(entry.id);
		}

		return result;
	}

	private static function nodePaths(nodes:Array<AssetCatalogNode>):Array<String>
	{
		var result:Array<String> = [];

		for (node in nodes)
		{
			result.push(node.path);
		}

		return result;
	}
}
