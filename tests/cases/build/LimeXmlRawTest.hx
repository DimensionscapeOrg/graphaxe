package cases.build;

import gx.build.BuildCondition;
import gx.build.ProjectSpec.AppSpec;
import gx.build.ProjectSpec.WindowSpec;
import gx.tools.build.internal.LimeXmlExporter;
import gx.tools.build.internal.ResolvedProject;
import utest.Assert;
import utest.Test;

/**
	Raw XML added under a condition (`.when("html5", target -> target.rawXml(...))`) is for that target alone. The
	exporter dropped the condition, so a window made to fill a web page opened 0 by 0 on Windows too.
**/
class LimeXmlRawTest extends Test
{
	function export(raw:Array<ResolvedRawXmlLine>):String
	{
		var project = new ResolvedProject();
		project.cwd = ".";
		var app = new AppSpec();
		app.title = "Raw";
		app.file = "raw";
		app.mainClass = "Main";
		project.app = app;
		var window:WindowSpec = {};
		project.window = window;
		project.rawXmlLines = raw;
		return LimeXmlExporter.export(project, false);
	}

	/** The section round the `n`th element named `name`, or null when there is none. **/
	function sectionOf(xml:String, name:String):Null<Xml>
	{
		var found:Null<Xml> = null;
		for (section in Xml.parse(xml).firstElement().elementsNamed("section"))
			for (element in section.elementsNamed(name))
				found = section;
		return found;
	}

	public function testAConditionIsKept():Void
	{
		var section = sectionOf(export([new ResolvedRawXmlLine('<raw-when />', BuildCondition.when("html5"))]), "raw-when");
		Assert.notNull(section, "the element is in a section");
		Assert.equals("html5", section.get("if"));

		var section = sectionOf(export([new ResolvedRawXmlLine('<raw-unless />', BuildCondition.unless("html5"))]), "raw-unless");
		Assert.notNull(section, "and one that is for every other target");
		Assert.equals("html5", section.get("unless"));
	}

	public function testWithoutAConditionItIsWrittenAsItIs():Void
	{
		var xml = export([new ResolvedRawXmlLine('<raw-always />')]);
		Assert.isNull(sectionOf(xml, "raw-always"));
		Assert.isTrue(Xml.parse(xml).firstElement().elementsNamed("raw-always").hasNext());
	}

	public function testAnElementWrittenOverSeveralLinesStaysWhole():Void
	{
		var html5 = BuildCondition.when("html5");
		var xml = export([
			new ResolvedRawXmlLine('<raw-open>', html5), new ResolvedRawXmlLine('<raw-inner />', html5), new ResolvedRawXmlLine('</raw-open>', html5),
			new ResolvedRawXmlLine('<raw-other />', BuildCondition.when("windows"))
		]);
		Assert.equals("html5", sectionOf(xml, "raw-open").get("if"));
		Assert.equals("windows", sectionOf(xml, "raw-other").get("if"));
	}
}
