// Inspector: what the selection means. A focused zone shows that zone across the selection; otherwise the
// selection's frame time, how it splits into Graphaxe phases, what the renderer did, and memory.

import { framePhases } from "./store.js";
import { PHASE, colorForZone, escapeHtml, formatBytes, formatCount, formatMs, percent, summarize } from "./format.js";

const PHASE_ORDER = ["update", "scene", "render", "telemetry", "gc", "idle"];

export class Inspector {
	constructor(view, element) {
		this.view = view;
		this.element = element;
		element.addEventListener("click", (event) => {
			const action = event.target.closest("[data-action]");
			if (!action) return;
			if (action.dataset.action === "clear-focus") this.view.setFocus(null);
			if (action.dataset.action === "highlight") {
				const name = action.dataset.name;
				this.view.highlightZone = this.view.highlightZone === name ? null : name;
				this.view.changed();
			}
		});
	}

	render() {
		const session = this.view.session;
		if (!session) {
			this.element.innerHTML = "<div class=\"empty\">No session yet.</div>";
			return;
		}
		const frames = this.view.selectedFrames().filter((frame) => frame.durUs != null);
		const focus = this.view.focus ? this.focusedZone(session) : null;
		this.element.innerHTML = (focus ? this.zoneCard(session, frames, focus) : this.selectionCard(session, frames)) + this.deviceCard(session);
	}

	focusedZone(session) {
		const frame = session.frame(this.view.focus.frameIndex);
		const zone = frame && frame.zones ? frame.zones[this.view.focus.position] : null;
		return zone ? { frame, zone, name: session.zoneName(zone[0]) } : null;
	}

	zoneCard(session, frames, focus) {
		const durations = [];
		for (const frame of frames) {
			if (!frame.zones) continue;
			for (const zone of frame.zones) if (zone[0] === focus.zone[0]) durations.push(zone[3]);
		}
		const stats = summarize(durations);
		const highlighted = this.view.highlightZone === focus.name;
		return "<section class=\"card\">"
			+ "<div class=\"card-kicker\">Zone</div>"
			+ "<h2 class=\"card-title\"><span class=\"swatch\" style=\"background:" + colorForZone(focus.name) + "\"></span>" + escapeHtml(focus.name) + "</h2>"
			+ "<div class=\"big\">" + formatMs(focus.zone[3], 3) + "</div>"
			+ "<div class=\"muted\">Frame " + focus.frame.index + " | depth " + focus.zone[1]
			+ (focus.frame.durUs ? " | " + percent(focus.zone[3], focus.frame.durUs) + " of the frame" : "") + "</div>"
			+ (stats ? "<h3>Across the selection</h3>" + statGrid([
				["Calls", formatCount(stats.count)], ["Total", formatMs(stats.total)],
				["Average", formatMs(stats.avg, 3)], ["Median", formatMs(stats.p50, 3)],
				["95th", formatMs(stats.p95, 3)], ["Max", formatMs(stats.max, 3)]
			]) : "")
			+ "<div class=\"card-actions\"><button type=\"button\" data-action=\"highlight\" data-name=\"" + escapeHtml(focus.name) + "\">"
			+ (highlighted ? "Stop highlighting" : "Highlight in timeline") + "</button>"
			+ "<button type=\"button\" data-action=\"clear-focus\">Back to selection</button></div>"
			+ "</section>";
	}

	selectionCard(session, frames) {
		if (!frames.length) return "<section class=\"card\"><div class=\"empty\">Waiting for frames…</div></section>";
		const first = frames[0];
		const last = frames[frames.length - 1];
		const title = frames.length === 1 ? "Frame " + first.index : "Frames " + first.index + " to " + last.index;
		const times = summarize(frames.map((frame) => frame.durUs));
		const totals = { update: 0, scene: 0, render: 0, telemetry: 0, gc: 0, idle: 0 };
		let known = 0;
		let wall = 0;
		let problems = 0;
		for (const frame of frames) {
			const phases = framePhases(session, frame);
			wall += frame.durUs;
			problems += frame.zoneProblems;
			if (!phases.known) continue;
			known++;
			for (const key of PHASE_ORDER) totals[key] += phases[key];
		}
		let html = "<section class=\"card\">"
			+ "<div class=\"card-kicker\">" + (this.view.selection ? "Selection" : "Latest frame") + "</div>"
			+ "<h2 class=\"card-title\">" + title + "</h2>"
			+ "<div class=\"big\">" + formatMs(times.avg) + (frames.length > 1 ? " <small>avg</small>" : "") + "</div>"
			+ "<div class=\"muted\">" + (1e6 / times.avg).toFixed(1) + " fps" + (frames.length > 1 ? " | " + frames.length + " frames, " + formatMs(wall, 1) + " total" : "") + "</div>";
		if (frames.length > 1) {
			html += statGrid([["Median", formatMs(times.p50)], ["95th", formatMs(times.p95)], ["Min", formatMs(times.min)], ["Max", formatMs(times.max)]]);
		}
		if (known) {
			const sum = PHASE_ORDER.reduce((value, key) => value + totals[key], 0) || 1;
			html += "<h3>Where the time went</h3><div class=\"phase-bar\">"
				+ PHASE_ORDER.filter((key) => totals[key] > 0).map((key) => "<span style=\"flex:" + totals[key] + ";background:" + PHASE[key].color + "\" title=\""
					+ PHASE[key].label + "\"></span>").join("") + "</div><table class=\"phase-table\">"
				+ PHASE_ORDER.filter((key) => totals[key] > 0).map((key) => "<tr><td><span class=\"swatch\" style=\"background:" + PHASE[key].color + "\"></span>"
					+ PHASE[key].label + "</td><td>" + formatMs(totals[key] / known) + "</td><td>" + percent(totals[key], sum) + "</td></tr>").join("")
				+ "</table>";
		} else {
			html += "<p class=\"muted note\">No zones in these frames, so the time cannot be split into phases.</p>";
		}
		if (problems) html += "<p class=\"warn note\">" + problems + " unbalanced or dropped zones in the selection.</p>";
		html += "</section>";

		const draws = summarize(frames.map((frame) => frame.drawCalls));
		const quads = summarize(frames.map((frame) => frame.quads));
		let uploads = 0;
		let binds = 0;
		let vertexBytes = 0;
		for (const frame of frames) {
			uploads += frame.textureUploads;
			if (frame.renderer) {
				binds += Number(frame.renderer.textureBindCount) || 0;
				vertexBytes += Number(frame.renderer.vertexUploadBytes) || 0;
			}
		}
		const average = frames.length > 1 ? " avg" : "";
		let gpu = summarize(frames.map((frame) => frame.gpuUs).filter((value) => value != null));
		// The newest frames' times aren't known yet.
		if (!gpu && !this.view.selection) gpu = summarize(session.frames.slice(-12).map((frame) => frame.gpuUs).filter((value) => value != null).slice(-1));
		const drawn = frames.filter((frame) => frame.drawnObjects != null);
		const rows = [];
		if (gpu) rows.push(["GPU time", formatMs(gpu.avg, 2) + average]);
		if (drawn.length) {
			rows.push(["Objects drawn", formatCount(drawn.reduce((sum, frame) => sum + frame.drawnObjects, 0) / drawn.length) + average]);
			rows.push(["Off screen, skipped", formatCount(drawn.reduce((sum, frame) => sum + frame.skippedObjects, 0) / drawn.length) + average]);
		}
		html += "<section class=\"card\"><div class=\"card-kicker\">Renderer</div>" + statGrid([
			...rows,
			["Draw calls", formatCount(draws.avg) + (frames.length > 1 ? " avg" : "")],
			["Quads", formatCount(quads.avg) + (frames.length > 1 ? " avg" : "")],
			["Texture binds", formatCount(binds / frames.length) + (frames.length > 1 ? " avg" : "")],
			["Vertex upload", formatBytes(vertexBytes / frames.length) + (frames.length > 1 ? " avg" : "")],
			["Texture uploads", formatCount(uploads)],
			["Draw detail", frames.filter((frame) => frame.hasDetail).length + " frames"]
		]) + "</section>";

		const heapFirst = heapOf(first);
		const heapLast = heapOf(last);
		const gc = frames.reduce((value, frame) => value + (frame.gcUs || 0), 0);
		if (heapLast != null || gc) {
			const rows = [];
			if (heapLast != null) rows.push(["Heap", formatBytes(heapLast)]);
			if (heapFirst != null && heapLast != null && frames.length > 1) rows.push(["Change", (heapLast >= heapFirst ? "+" : "") + formatBytes(heapLast - heapFirst)]);
			if (session.hasCpu) rows.push(["GC time", formatMs(gc, 3)]);
			html += "<section class=\"card\"><div class=\"card-kicker\">Memory</div>" + statGrid(rows) + "</section>";
		}
		return html;
	}

	deviceCard(session) {
		const caps = session.capabilities;
		if (!caps) return "";
		return "<section class=\"card compact\"><div class=\"card-kicker\">Device</div>" + statGrid([
			["Backend", caps.gpuBackend || "-"],
			["Profile", caps.resolvedGraphicsProfile || "-"],
			["Texture slots", caps.maxBatchTextureSlots != null ? String(caps.maxBatchTextureSlots) : "-"],
			["Texture arrays", caps.supportsTextureArrays ? "yes" : "no"]
		]) + "</section>";
	}
}

function heapOf(frame) {
	if (!frame || !frame.heap) return null;
	const value = frame.heap.currentBytes != null ? frame.heap.currentBytes : frame.heap.jsUsedBytes;
	return value != null ? Number(value) : null;
}

function statGrid(rows) {
	return "<dl class=\"stat-grid\">" + rows.map((row) => "<div><dt>" + row[0] + "</dt><dd>" + row[1] + "</dd></div>").join("") + "</dl>";
}
