package cases.build;

import gx.build.BuildCondition;
import gx.build.BuildCondition.BuildToken;
import gx.build.Project;
import gx.build.ProjectSpec;
import gx.tools.build.internal.BuildError;
import gx.tools.build.internal.LimeXmlExporter;
import gx.tools.build.internal.ProjectCoercion;
import gx.tools.build.internal.ProjectProviderDiscovery.DiscoveredProjectProvider;
import gx.tools.build.internal.ProjectProviderDiscovery.ProjectProviderKind;
import gx.tools.build.internal.ProjectResolver;
import utest.Assert;
import utest.Test;

/** The pictures a project gives for single sizes of its icon. */
class IconSizeTest extends Test
{
	private static inline final PICTURE:String = "templates/ico/icon.png";

	private function iconsOf(spec:ProjectSpec):Array<Xml>
	{
		var provider = new DiscoveredProjectProvider(ProjectProviderKind.BUILD_FILE, "Main", "Graphaxe.hx", Sys.getCwd());
		var resolved = ProjectResolver.resolve(Sys.getCwd(), provider, spec);
		var xml = LimeXmlExporter.export(resolved, false, haxe.io.Path.join([Sys.getCwd(), ".aedifex/graphaxe/project.xml"]));
		return [for (icon in Xml.parse(xml).firstElement().elementsNamed("icon")) icon];
	}

	public function testSizesFollowTheIcon():Void
	{
		var icons = iconsOf(Project.named("Main")
			.icon(PICTURE)
			.iconSize(PICTURE, 16)
			.iconSize(PICTURE, 192, BuildCondition.when(BuildToken.HTML5))
			.done());
		Assert.equals(3, icons.length);
		Assert.isNull(icons[0].get("size"));
		Assert.equals("16", icons[1].get("size"));
		Assert.isNull(icons[1].get("if"));
		Assert.equals("192", icons[2].get("size"));
		Assert.equals("html5", icons[2].get("if"));
		// Written from the project file's folder, as the icon's own path is
		Assert.equals("../../" + PICTURE, icons[0].get("path"));
		Assert.equals(icons[0].get("path"), icons[1].get("path"));
	}

	public function testAProjectWithoutSizesHasOneIcon():Void
	{
		Assert.equals(1, iconsOf(Project.named("Main").icon(PICTURE).done()).length);
	}

	public function testAMissingPictureStopsTheBuild():Void
	{
		Assert.raises(() -> iconsOf(Project.named("Main").icon(PICTURE).iconSize("templates/ico/none.png", 16).done()), BuildError);
		Assert.raises(() -> iconsOf(Project.named("Main").icon(PICTURE).iconSize(PICTURE, 0).done()), BuildError);
	}

	public function testSizesAreReadFromData():Void
	{
		var spec = ProjectCoercion.fromDynamic({app: {mainClass: "Main", icon: PICTURE, iconSizes: [{path: PICTURE, size: 24}]}});
		Assert.equals("24", iconsOf(spec)[1].get("size"));
	}
}
