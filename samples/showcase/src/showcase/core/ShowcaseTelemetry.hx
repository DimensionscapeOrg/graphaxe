package showcase.core;

class ShowcaseTelemetry
{
	public var headline:String;
	public var status:String;
	public var whyFast:String;
	public var proofPoints:Array<String>;

	public function new(headline:String = "", status:String = "", whyFast:String = "", ?proofPoints:Array<String>)
	{
		this.headline = headline;
		this.status = status;
		this.whyFast = whyFast;
		this.proofPoints = proofPoints != null ? proofPoints : [];
	}
}
