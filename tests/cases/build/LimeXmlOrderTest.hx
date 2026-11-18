package cases.build;

import gx.build.BuildCondition;
import gx.build.Define;
import gx.build.ProjectSpec.AppSpec;
import gx.build.ProjectSpec.LibrarySpec;
import gx.build.ProjectSpec.WindowSpec;
import gx.tools.build.internal.LimeXmlExporter;
import gx.tools.build.internal.ResolvedProject;
import utest.Assert;
import utest.Test;

/**
	Lime reads a project top to bottom, so a haxelib's include.xml sees only the defines written above it. While the
	exporter wrote the defines after the haxelibs, lime's `windows software-gl` section (Mesa copied beside the
	executable) never fired for a project that defined `software-gl`.
**/
class LimeXmlOrderTest extends Test
{
	public function testDefinesComeBeforeHaxelibs():Void
	{
		var project = new ResolvedProject();
		project.cwd = ".";
		var app = new AppSpec();
		app.title = "Order";
		app.file = "order";
		app.mainClass = "Main";
		project.app = app;
		var window:WindowSpec = {};
		project.window = window;
		var library = new LibrarySpec();
		library.name = "lime";
		project.libraries = [library];
		project.defines = [Define.named("software-gl", null, BuildCondition.when("windows"))];

		var xml = LimeXmlExporter.export(project, false);
		var define = xml.indexOf('<define name="software-gl"');
		var haxelib = xml.indexOf('<haxelib name="lime"');
		Assert.isTrue(define >= 0, "the define is written");
		Assert.isTrue(haxelib >= 0, "the haxelib is written");
		Assert.isTrue(define < haxelib, "the define comes before the haxelib that reads it");
	}
}
