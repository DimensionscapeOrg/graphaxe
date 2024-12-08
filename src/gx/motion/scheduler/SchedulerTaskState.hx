package gx.motion.scheduler;

/**
 * Lifecycle state for a scheduler-owned sequence task.
 */
enum abstract SchedulerTaskState(String) from String to String
{
	var PENDING = "pending";
	var RUNNING = "running";
	var COMPLETED = "completed";
	var CANCELED = "canceled";
}
