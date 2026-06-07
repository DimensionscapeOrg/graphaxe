// Records and System tabs: the session's recent non-frame records, and what the app and device reported.

import { escapeHtml, formatCount } from "../format.js";

export const recordsTab = {
	id: "records",
	title: "Records",
	filter: "",

	mount(pane) {
		pane.innerHTML = "<div class=\"toolbar\"><input type=\"search\" class=\"filter\" placeholder=\"Filter by stream or kind\"><span class=\"muted toolbar-note\"></span></div>"
			+ "<div class=\"scroll\"><div class=\"records\"></div></div>";
		pane.querySelector(".filter").addEventListener("input", (event) => {
			this.filter = event.target.value.trim().toLowerCase();
			this.update(pane, this.context);
		});
	},

	update(pane, context) {
		this.context = context;
		const session = context.session;
		const list = pane.querySelector(".records");
		if (!session) {
			list.innerHTML = "";
			return;
		}
		const entries = session.log.filter((entry) => !this.filter || (entry.stream + "/" + entry.kind).indexOf(this.filter) >= 0).slice(-150).reverse();
		pane.querySelector(".toolbar-note").textContent = formatCount(session.lines.length) + " records in the session" + (session.linesTrimmed ? " (oldest trimmed)" : "");
		list.innerHTML = entries.map((entry) => "<details class=\"record\"><summary><span class=\"tag\">" + escapeHtml(entry.stream + "/" + entry.kind) + "</span>"
			+ (entry.frame != null ? "<span class=\"muted\">frame " + entry.frame + "</span>" : "") + "<span class=\"muted\">" + new Date(entry.time).toLocaleTimeString() + "</span></summary>"
			+ "<pre>" + escapeHtml(JSON.stringify(entry.payload, null, 2)) + "</pre></details>").join("") || "<p class=\"empty\">No records yet.</p>";
	}
};

export const systemTab = {
	id: "system",
	title: "System",

	mount(pane) {
		pane.innerHTML = "<div class=\"scroll system\"></div>";
	},

	update(pane, context) {
		const { session, live } = context;
		const host = pane.querySelector(".system");
		if (!session) {
			host.innerHTML = "<p class=\"empty\">No session.</p>";
			return;
		}
		const facts = [
			["Runtime", session.runtimeId],
			["Source", session.source === "live" ? "live capture" : "loaded file"],
			["Status", session.status],
			["Started", session.startedAtMs ? new Date(session.startedAtMs).toLocaleString() : "-"],
			["Frames kept", formatCount(session.frames.length)],
			["CPU samples", session.hasCpu ? "yes (" + session.tickUs / 1000 + " ms ticks)" : "no"]
		];
		if (session.link) {
			facts.push(["Link", session.link.transport + " | " + formatCount(session.link.reconnects) + " reconnects | " + formatCount(session.link.droppedRecords) + " records dropped"]);
		}
		if (live && live.control && live.control.live) {
			facts.push(["Companion", live.control.connectedApps + " app" + (live.control.connectedApps === 1 ? "" : "s") + " connected"]);
		}
		host.innerHTML = "<dl class=\"stat-grid wide\">" + facts.map((fact) => "<div><dt>" + fact[0] + "</dt><dd>" + escapeHtml(fact[1]) + "</dd></div>").join("") + "</dl>"
			+ (session.capabilities ? "<h4>Graphics capabilities</h4><dl class=\"stat-grid wide\">" + Object.keys(session.capabilities).map((key) => "<div><dt>"
				+ escapeHtml(key.replace(/([A-Z])/g, " $1").toLowerCase()) + "</dt><dd>" + escapeHtml(String(session.capabilities[key])) + "</dd></div>").join("") + "</dl>" : "");
	}
};
