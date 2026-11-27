package cases.build;

import gx.build.ProjectSpec.AppSpec;
import gx.build.ProjectSpec.WindowSpec;
import gx.build.WindowOrientation;
import gx.tools.build.internal.LimeXmlExporter;
import gx.tools.build.internal.ResolvedProject;
import utest.Assert;
import utest.Test;

/** The window settings that are written for Lime only when a project sets them. */
class LimeXmlWindowTest extends Test
{
	private function windowOf(window:WindowSpec):Xml
	{
		var project = new ResolvedProject();
		project.cwd = ".";
		var app = new AppSpec();
		app.title = "Window";
		app.file = "window";
		app.mainClass = "Main";
		project.app = app;
		project.window = window;
		return Xml.parse(LimeXmlExporter.export(project, false)).firstElement().elementsNamed("window").next();
	}

	public function testOrientationIsWrittenWhenItIsSet():Void
	{
		var window = new WindowSpec();
		Assert.isNull(windowOf(window).get("orientation"));
		window.orientation = WindowOrientation.LANDSCAPE;
		Assert.equals("landscape", windowOf(window).get("orientation"));
	}
}
