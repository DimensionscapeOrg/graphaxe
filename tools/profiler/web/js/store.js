// Sessions and frames. Every record the viewer reads, live or from a file, goes through `Store.ingestText`.
//
// A session is one runtime's run (one `runtime/session_start`). Its frames are kept in index order; each frame
// gathers everything recorded about it: render counters, zones, CPU samples, GC, heap and allocations.

import { decodeBatchGroups } from "./batch-codec.js";

export const MAX_FRAMES = 20000;
const MAX_LINES = 250000;
const MAX_LOG = 400;
const MAX_KEYS = 200000;

let nextSessionId = 1;

export class Session {
	constructor(runtimeId, source) {
		this.id = "s" + nextSessionId++;
		this.runtimeId = runtimeId || "runtime";
		this.source = source;
		this.status = source === "live" ? "live" : "loaded";
		this.title = "Session " + (nextSessionId - 1);
		this.startedAtMs = null;
		this.endedAtMs = null;
		this.capabilities = null;
		this.link = null;
		this.frames = [];
		this.frameMap = new Map();
		this.zoneNames = new Map();
		this.names = new Map();
		this.nodes = new Map();
		this.tickUs = 1000;
		this.lines = [];
		this.linesTrimmed = false;
		this.log = [];
		this.keys = new Set();
		this.version = 0;
		this.hasCpu = false;
		this.hasAllocations = false;
		/** What memory is made of, by frame: one `memory/report` every few hundred frames. */
		this.memoryReports = [];
	}

	/** The last memory report up to frame `index`, or the first there is after it. */
	memoryReport(index) {
		let found = null;
		for (const report of this.memoryReports) {
			if (found && report.frame > index) break;
			found = report;
		}
		return found;
	}

	get firstFrame() {
		return this.frames.length ? this.frames[0] : null;
	}

	get lastFrame() {
		return this.frames.length ? this.frames[this.frames.length - 1] : null;
	}

	frame(index) {
		return this.frameMap.get(index) || null;
	}

	/** Position of frame `index` in `frames`, or of the nearest frame after it. */
	position(index) {
		let low = 0;
		let high = this.frames.length;
		while (low < high) {
			const mid = (low + high) >> 1;
			if (this.frames[mid].index < index) low = mid + 1;
			else high = mid;
		}
		return low;
	}

	/** Frames with index in [from, to], inclusive. */
	range(from, to) {
		if (from > to) [from, to] = [to, from];
		const start = this.position(from);
		const end = this.position(to + 1);
		return this.frames.slice(start, end);
	}

	ensureFrame(index) {
		let frame = this.frameMap.get(index);
		if (frame) return frame;
		frame = new Frame(index);
		this.frameMap.set(index, frame);
		const last = this.lastFrame;
		if (!last || last.index < index) this.frames.push(frame);
		else this.frames.splice(this.position(index), 0, frame);
		if (this.frames.length > MAX_FRAMES) {
			for (const removed of this.frames.splice(0, this.frames.length - MAX_FRAMES)) this.frameMap.delete(removed.index);
		}
		return frame;
	}

	zoneName(id) {
		return this.zoneNames.get(id) || ("zone " + id);
	}

	functionName(nameId) {
		return this.names.get(nameId) || ("#" + nameId);
	}

	nodeName(nodeId) {
		const node = this.nodes.get(nodeId);
		return node ? this.functionName(node[1]) : ("node " + nodeId);
	}

	parentOf(nodeId) {
		const node = this.nodes.get(nodeId);
		return node ? node[0] : 0;
	}
}

export class Frame {
	constructor(index) {
		this.index = index;
		this.tsUs = null;
		this.durUs = null;
		this.drawCalls = 0;
		this.quads = 0;
		this.textureUploads = 0;
		this.drawnObjects = null;
		this.skippedObjects = null;
		this.gpuUs = null;
		this.renderer = null;
		this.update = null;
		this.heap = null;
		this.batchPayload = null;
		this.batchGroups = null;
		this.zones = null;
		this.zonesStartUs = null;
		this.zoneProblems = 0;
		this.cpu = null;
		this.gcUs = null;
		this.alloc = null;
		this.phases = null;
	}

	get hasDetail() {
		const payload = this.batchPayload;
		if (!payload) return false;
		if (Array.isArray(payload.batchGroups) && payload.batchGroups.length) return true;
		const compressed = payload.batchGroupsCompressed;
		return !!(compressed && Array.isArray(compressed.g) && compressed.g.length);
	}

	/** Draw-call groups, decoded on first use. */
	groups() {
		if (this.batchGroups == null) this.batchGroups = decodeBatchGroups(this.batchPayload);
		return this.batchGroups;
	}

	get startUs() {
		return this.tsUs != null && this.durUs != null ? this.tsUs - this.durUs : this.zonesStartUs;
	}

	get endUs() {
		return this.tsUs;
	}
}

/** Splits a frame's time into Graphaxe phases from its zones (microseconds). */
export function framePhases(session, frame) {
	if (frame.phases && frame.phases.durUs === frame.durUs && frame.phases.gcUs === frame.gcUs) return frame.phases;
	const phases = { update: 0, scene: 0, render: 0, telemetry: 0, gc: frame.gcUs || 0, idle: 0, durUs: frame.durUs, gcUs: frame.gcUs, known: false };
	if (frame.zones) {
		let renderTotal = 0;
		for (const zone of frame.zones) {
			const name = session.zoneName(zone[0]);
			if (zone[1] === 0 && name === "runtime.update") phases.update += zone[3];
			else if (zone[1] === 0 && name === "runtime.render") renderTotal += zone[3];
			else if (name === "runtime.render.scene") phases.scene += zone[3];
			else if (name === "runtime.render.telemetry") phases.telemetry += zone[3];
		}
		phases.render = Math.max(0, renderTotal - phases.scene - phases.telemetry);
		phases.known = phases.update > 0 || renderTotal > 0;
	}
	const busy = phases.update + phases.scene + phases.render + phases.telemetry + phases.gc;
	phases.idle = frame.durUs != null ? Math.max(0, frame.durUs - busy) : 0;
	frame.phases = phases;
	return phases;
}

export class Store extends EventTarget {
	constructor() {
		super();
		this.sessions = [];
		this.byRuntime = new Map();
		this.version = 0;
	}

	/** Reads NDJSON text. `source` is "live" or "file". */
	ingestText(text, source) {
		if (!text) return;
		let changed = false;
		for (const raw of String(text).split(/\r?\n/)) {
			const line = raw.trim();
			if (!line) continue;
			let record;
			try {
				record = JSON.parse(line);
			} catch (_error) {
				continue;
			}
			if (this.ingestRecord(record, source, line)) changed = true;
		}
		if (changed) this.changed();
	}

	ingestRecord(record, source, line) {
		if (!record || typeof record !== "object") return false;
		const stream = record.stream;
		const kind = record.kind;
		const runtimeId = record.runtimeId != null ? String(record.runtimeId) : "runtime";
		const payload = record.payload || {};
		let session;
		if (stream === "runtime" && kind === "session_start") {
			session = this.findSession(runtimeId, payload.startedAtMs, source);
			if (!session) {
				session = new Session(runtimeId, source);
				session.startedAtMs = Number(payload.startedAtMs) || null;
				this.sessions.push(session);
			}
			this.byRuntime.set(source + ":" + runtimeId, session);
		} else {
			session = this.byRuntime.get(source + ":" + runtimeId);
			if (!session) {
				// A trace that starts mid-session (or after a reset) still gets a session.
				session = new Session(runtimeId, source);
				this.sessions.push(session);
				this.byRuntime.set(source + ":" + runtimeId, session);
			}
		}
		const key = record.seq + ":" + record.tsUs + ":" + stream + ":" + kind;
		if (session.keys.has(key)) return false;
		if (session.keys.size > MAX_KEYS) session.keys.clear();
		session.keys.add(key);
		if (line) {
			if (session.lines.length >= MAX_LINES) {
				session.lines.splice(0, session.lines.length >> 2);
				session.linesTrimmed = true;
			}
			session.lines.push(line);
		}
		applyRecord(session, stream, kind, record, payload);
		session.version++;
		return true;
	}

	findSession(runtimeId, startedAtMs, source) {
		if (startedAtMs == null) return null;
		return this.sessions.find((session) => session.source === source && session.runtimeId === runtimeId
			&& session.startedAtMs === Number(startedAtMs)) || null;
	}

	/** Marks live sessions as ended when the companion says the runtime has gone. */
	endLiveSessions() {
		let changed = false;
		for (const session of this.sessions) {
			if (session.source === "live" && session.status === "live") {
				session.status = "ended";
				changed = true;
			}
		}
		if (changed) this.changed();
	}

	remove(session) {
		this.sessions = this.sessions.filter((entry) => entry !== session);
		for (const [key, value] of this.byRuntime) if (value === session) this.byRuntime.delete(key);
		this.changed();
	}

	clear() {
		this.sessions = [];
		this.byRuntime.clear();
		this.changed();
	}

	changed() {
		this.version++;
		this.dispatchEvent(new Event("change"));
	}
}

function applyRecord(session, stream, kind, record, payload) {
	const frameIndex = record.frame != null ? Number(record.frame) : null;
	if (stream === "runtime") {
		if (kind === "capabilities") session.capabilities = payload;
		else if (kind === "session_end") {
			session.status = "ended";
			session.endedAtMs = Number(payload.endedAtMs) || null;
		} else if (kind === "link") session.link = payload;
		else if (kind === "tables") {
			mergeZoneNames(session, payload.zoneNames);
			mergeNative(session, payload);
		}
		if (kind !== "tables") addLog(session, stream, kind, frameIndex, payload);
		return;
	}
	if (frameIndex == null || !Number.isFinite(frameIndex)) {
		addLog(session, stream, kind, null, payload);
		return;
	}
	if (stream === "render" && kind === "frame") {
		const frame = session.ensureFrame(frameIndex);
		frame.tsUs = Number(record.tsUs);
		frame.drawCalls = Number(payload.drawCalls) || 0;
		frame.quads = Number(payload.quads) || 0;
		frame.textureUploads = Number(payload.textureUploads) || 0;
		frame.drawnObjects = payload.drawnObjects != null ? Number(payload.drawnObjects) : null;
		frame.skippedObjects = payload.skippedObjects != null ? Number(payload.skippedObjects) : null;
		// The graphics card answers for a frame some frames later.
		for (const [index, us] of payload.gpuTimes || []) {
			const timed = session.frame(Number(index));
			if (timed) timed.gpuUs = Number(us);
		}
		frame.renderer = payload.rendererMetrics || null;
		frame.update = payload.updateMetrics || null;
		frame.heap = payload.heap || null;
		frame.batchPayload = payload;
		frame.batchGroups = null;
		linkDurations(session, frame);
		if (frame.hasDetail) addLog(session, stream, kind, frameIndex, { drawCalls: frame.drawCalls, quads: frame.quads, detail: true });
		return;
	}
	if (stream === "zones" && kind === "frame") {
		mergeZoneNames(session, payload.names);
		const frame = session.ensureFrame(frameIndex);
		frame.zones = Array.isArray(payload.zones) ? payload.zones : [];
		frame.zonesStartUs = Number(payload.frameStartTsUs);
		frame.zoneProblems = (Number(payload.mismatches) || 0) + (Number(payload.dropped) || 0);
		frame.phases = null;
		return;
	}
	if (stream === "cpu" && kind === "samples") {
		mergeNative(session, payload);
		const frame = session.ensureFrame(frameIndex);
		frame.cpu = Array.isArray(payload.weights) ? payload.weights : [];
		session.tickUs = Number(payload.tickUs) || session.tickUs;
		session.hasCpu = true;
		return;
	}
	if (stream === "memory" && kind === "report") {
		session.memoryReports.push({ frame: frameIndex, payload });
		return;
	}
	if (stream === "memory") {
		const frame = session.ensureFrame(frameIndex);
		if (kind === "gc") {
			frame.gcUs = Number(payload.gcTimeUs) || 0;
			frame.phases = null;
		} else if (kind === "allocations") {
			mergeNative(session, payload);
			frame.alloc = payload;
			session.hasAllocations = true;
		}
		return;
	}
	addLog(session, stream, kind, frameIndex, payload);
}

/** Frame time is the gap between two consecutive frame records. */
function linkDurations(session, frame) {
	const previous = session.frame(frame.index - 1);
	if (previous && previous.tsUs != null && frame.tsUs != null) frame.durUs = frame.tsUs - previous.tsUs;
	const next = session.frame(frame.index + 1);
	if (next && next.tsUs != null && frame.tsUs != null) {
		next.durUs = next.tsUs - frame.tsUs;
		next.phases = null;
	}
	frame.phases = null;
}

function mergeZoneNames(session, entries) {
	if (!Array.isArray(entries)) return;
	for (const entry of entries) {
		if (Array.isArray(entry) && entry.length >= 2) session.zoneNames.set(Number(entry[0]), String(entry[1]));
	}
}

function mergeNative(session, payload) {
	if (Array.isArray(payload.names)) {
		for (const entry of payload.names) {
			if (Array.isArray(entry) && entry.length >= 2) session.names.set(Number(entry[0]), String(entry[1]));
		}
	}
	if (Array.isArray(payload.nodes)) {
		for (const entry of payload.nodes) {
			if (Array.isArray(entry) && entry.length >= 3) session.nodes.set(Number(entry[0]), [Number(entry[1]), Number(entry[2])]);
		}
	}
}

function addLog(session, stream, kind, frame, payload) {
	session.log.push({ time: Date.now(), stream, kind, frame, payload });
	if (session.log.length > MAX_LOG) session.log.splice(0, session.log.length - MAX_LOG);
}

/** Saves a session as NDJSON, the same format as the live trace file, so it loads back the same way. */
export function serializeSession(session) {
	return session.lines.join("\n") + "\n";
}

/** Converts the old viewer's saved sessions (`gx-profiler-session` JSON) to NDJSON records. */
export function legacySessionsToNdjson(json) {
	const sessions = Array.isArray(json) ? json : Array.isArray(json.sessions) ? json.sessions : [];
	const lines = [];
	sessions.forEach((saved, index) => {
		const runtimeId = saved.runtimeId || ("legacy-" + (index + 1));
		const startedAtMs = saved.startedAtMs || Date.now() + index;
		lines.push(JSON.stringify({ v: 1, stream: "runtime", kind: "session_start", tsUs: saved.startedTsUs || 0, runtimeId, seq: 0, payload: { runtimeId, startedAtMs } }));
		if (saved.capabilities) lines.push(JSON.stringify({ v: 1, stream: "runtime", kind: "capabilities", tsUs: 0, runtimeId, seq: 1, payload: saved.capabilities }));
		(saved.frames || []).forEach((entry, position) => {
			lines.push(JSON.stringify({ v: 1, stream: "render", kind: "frame", tsUs: entry.tsUs, runtimeId, seq: position + 2, frame: entry.frame, payload: entry.payload || {} }));
		});
	});
	return lines.join("\n");
}
