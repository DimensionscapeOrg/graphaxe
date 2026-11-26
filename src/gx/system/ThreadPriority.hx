package gx.system;

/**
	How the operating system weighs a thread against other programs' threads when every processor is busy.

	A game's main loop wakes each frame, does a few milliseconds of work and sleeps again. While another program keeps
	every processor busy at normal priority (a build, a video encode), a main thread at normal priority waits its turn
	each time it wakes, and frames come late or are dropped. Measured with a game on a 32-thread machine, every
	thread kept busy by other programs: with its main thread at `NORMAL`, up to 24 of every 300 frames came more than
	20 ms apart, with waits of 250 ms; at `HIGHEST`, at most 1 did, and none was dropped. Only the thread that runs the
	frames is raised; loaders and other workers stay as they are.

	Only Windows desktop builds can set it; elsewhere it is `NORMAL` and setting it does nothing.
**/
enum abstract ThreadPriority(String) from String to String
{
	/** Weighed as other programs' threads are. **/
	var NORMAL = "normal";

	/** One step ahead of other programs' threads at normal priority. **/
	var ABOVE_NORMAL = "aboveNormal";

	/**
		Two steps ahead of other programs' threads at normal priority, and behind the system's own urgent work: Graphaxe
		sets it for the thread that runs the frames on Windows (`graphaxe_normal_priority` leaves it `NORMAL`). A thread
		that sleeps most of each frame, as a game's main loop does, leaves the rest of the time to the others.
	**/
	var HIGHEST = "highest";

	/** Behind other programs' threads at normal priority, as for work in the background. **/
	var BELOW_NORMAL = "belowNormal";
}
