package showcase.core;

class ShowcaseCapabilities
{
	public var gpuView:Bool;
	public var multiwindow:Bool;
	public var packedBc7:Bool;
	public var particleInstancing:Bool;
	public var rendererLabel:String;
	public var textureArrays:Bool;
	public var video:Bool;
	public var graphicsSummary:String;
	public var graphicsProfileLabel:String;

	public function new(gpuView:Bool, textureArrays:Bool, particleInstancing:Bool, packedBc7:Bool, video:Bool, multiwindow:Bool, rendererLabel:String,
			graphicsProfileLabel:String, graphicsSummary:String)
	{
		this.gpuView = gpuView;
		this.textureArrays = textureArrays;
		this.particleInstancing = particleInstancing;
		this.packedBc7 = packedBc7;
		this.video = video;
		this.multiwindow = multiwindow;
		this.rendererLabel = rendererLabel;
		this.graphicsProfileLabel = graphicsProfileLabel;
		this.graphicsSummary = graphicsSummary;
	}
}
