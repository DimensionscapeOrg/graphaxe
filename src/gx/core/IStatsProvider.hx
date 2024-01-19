package gx.core;

/** Optional stats source; no dependency on engine or detailed render telemetry. */
interface IStatsProvider {
	/** Called on activation changes. Detached/hidden/disposed panels release collection. */
	function setActive(active:Bool):Void;
	/** Sampled at the panel's normal half-second refresh, not every render submission. */
	function getRows():Array<StatsRow>;
}
