package gx.motion.timeline;

/** What a track's key values are measured from. */
enum abstract TrackBase(String) from String to String
{
	/** The values are the property's values. */
	var ABSOLUTE = "absolute";
	/** The values are offsets from where the property was when the timeline was bound: an object's layout. */
	var BOUND = "bound";
	/** The values are offsets from where the property is when playback starts. */
	var PLAY = "play";
}
