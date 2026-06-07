// Connection to the profiler companion that serves this page: reads the live trace, keeps the viewer lease alive,
// and sends capture options to the profiled app.
//
// Companion API: GET /api/native/poll?cursor&viewerId[&fresh=1] -> {data, cursor, viewerId, sessionActive, ...}
//                GET /api/native/heartbeat, /api/native/status, /api/control/status, /api/control/capture?detail&cpu&alloc

const POLL_MS = 120;
const STATUS_MS = 1000;
const HEARTBEAT_MS = 5000;

export class LiveSource extends EventTarget {
	constructor(store) {
		super();
		this.store = store;
		this.available = location.protocol === "http:" || location.protocol === "https:";
		this.viewerId = null;
		this.cursor = 0;
		this.inFlight = false;
		this.paused = false;
		this.connected = false;
		this.status = null;
		this.control = null;
		this.receivedChars = 0;
		this.timers = [];
	}

	start() {
		if (!this.available) return;
		this.poll(true);
		this.timers.push(setInterval(() => this.poll(false), POLL_MS));
		this.timers.push(setInterval(() => this.refreshStatus(), STATUS_MS));
		this.timers.push(setInterval(() => this.heartbeat(), HEARTBEAT_MS));
		this.refreshStatus();
	}

	setPaused(value) {
		this.paused = value;
		this.emit();
	}

	async poll(fresh) {
		if (this.inFlight || this.paused) return;
		this.inFlight = true;
		const query = ["cursor=" + this.cursor, "t=" + Date.now()];
		if (this.viewerId) query.push("viewerId=" + encodeURIComponent(this.viewerId));
		else if (fresh) query.push("fresh=1");
		try {
			const payload = await getJson("/api/native/poll?" + query.join("&"));
			const previous = this.cursor;
			this.connected = true;
			this.status = payload;
			if (payload.viewerId) this.viewerId = payload.viewerId;
			if (typeof payload.cursor === "number") this.cursor = payload.cursor;
			if (payload.data) {
				this.receivedChars += payload.data.length;
				this.store.ingestText(payload.data, "live");
			}
			if (!payload.sessionActive) this.store.endLiveSessions();
			this.inFlight = false;
			// Keep reading while there is a backlog.
			if (payload.data && payload.data.length && this.cursor > previous) setTimeout(() => this.poll(false), 0);
		} catch (_error) {
			this.inFlight = false;
			this.connected = false;
		}
		this.emit();
	}

	async refreshStatus() {
		try {
			this.control = await getJson("/api/control/status?t=" + Date.now());
		} catch (_error) {
			this.control = null;
		}
		this.emit();
	}

	async heartbeat() {
		if (!this.viewerId) return;
		try {
			await getJson("/api/native/heartbeat?viewerId=" + encodeURIComponent(this.viewerId) + "&cursor=" + this.cursor + "&t=" + Date.now());
		} catch (_error) {}
	}

	/** Changes one capture option in every connected app: "detail", "cpu" or "alloc". */
	async setCapture(option, enabled) {
		try {
			this.control = await getJson("/api/control/capture?" + option + "=" + (enabled ? 1 : 0) + "&t=" + Date.now());
		} catch (_error) {}
		this.emit();
	}

	emit() {
		this.dispatchEvent(new Event("change"));
	}
}

async function getJson(url) {
	const response = await fetch(url, { cache: "no-store" });
	if (!response.ok) throw new Error(url + " returned " + response.status);
	return response.json();
}
