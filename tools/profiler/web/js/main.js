// Graphaxe Profiler viewer: wires the store, the live connection and the panels together.

import { Store, legacySessionsToNdjson, serializeSession } from "./store.js";
import { LiveSource } from "./live.js";
import { ViewState, tooltip } from "./view.js";
import { FrameStrip } from "./strip.js";
import { Timeline } from "./timeline.js";
import { Inspector } from "./inspector.js";
import { Dock } from "./dock.js";
import { zonesTab } from "./tabs/zones.js";
import { hotspotsTab } from "./tabs/hotspots.js";
import { renderTab } from "./tabs/render.js";
import { memoryTab } from "./tabs/memory.js";
import { recordsTab, systemTab } from "./tabs/session.js";
import { escapeHtml, formatCount, formatMs } from "./format.js";

const store = new Store();
const view = new ViewState();
const live = new LiveSource(store);
const $ = (id) => document.getElementById(id);

const strip = new FrameStrip(view, $("strip"), $("minimap"));
const timeline = new Timeline(view, $("timeline"), $("timeline-scroll"));
const inspector = new Inspector(view, $("inspector"));
const tabs = [zonesTab, hotspotsTab, renderTab, memoryTab, recordsTab, systemTab];
const dock = new Dock(view, $("dock-tabs"), $("dock-body"), tabs);

restoreLayout();

let frameRequested = false;
function scheduleRender() {
	if (frameRequested) return;
	frameRequested = true;
	const run = () => {
		if (!frameRequested) return;
		frameRequested = false;
		renderAll();
	};
	requestAnimationFrame(run);
	// Browsers pause animation frames in hidden tabs; a timer keeps a background viewer current.
	setTimeout(run, 250);
}

store.addEventListener("change", () => {
	pickSession();
	scheduleRender();
});
view.addEventListener("change", scheduleRender);
live.addEventListener("change", scheduleRender);

function pickSession() {
	const sessions = store.sessions;
	if (!sessions.length) {
		view.setSession(null);
		return;
	}
	const current = view.session;
	const newestLive = [...sessions].reverse().find((session) => session.status === "live");
	// Follow a new live session when the one on screen has ended or is gone.
	if (!current || !sessions.includes(current) || (current.status !== "live" && newestLive && newestLive !== current && current.source === "live")) {
		view.setSession(newestLive || sessions[sessions.length - 1]);
	}
}

function renderAll() {
	const session = view.session;
	const frames = view.selectedFrames();
	renderHeader(session);
	strip.draw();
	timeline.draw();
	inspector.render();
	dock.render({ view, session, frames, visible: strip.windowFrames().frames, live });
	renderStatus(session, frames);
}

function renderHeader(session) {
	const select = $("session-select");
	const options = store.sessions.map((entry) => "<option value=\"" + entry.id + "\"" + (entry === session ? " selected" : "") + ">"
		+ escapeHtml(entry.title + " | " + entry.runtimeId + (entry.status === "live" ? " | live" : entry.status === "ended" ? " | ended" : " | file")) + "</option>").join("");
	if (select.dataset.options !== options) {
		select.innerHTML = options || "<option>No sessions</option>";
		select.dataset.options = options;
	}
	select.disabled = !store.sessions.length;

	const pill = $("live-pill");
	let state = "offline";
	let text = live.available ? "Companion offline" : "Offline viewer";
	if (live.available && live.connected) {
		if (live.paused) {
			state = "paused";
			text = "Paused";
		} else if (session && session.status === "live") {
			state = "live";
			text = "Live " + liveFps(session);
		} else {
			state = "ready";
			text = "Waiting for an app";
		}
	}
	pill.className = "pill " + state;
	pill.querySelector(".pill-text").textContent = text;
	$("pause-button").textContent = live.paused ? "Resume" : "Pause";
	$("pause-button").hidden = !live.available;
	$("follow-button").disabled = view.following;

	const control = live.control && live.control.live ? live.control : null;
	for (const [id, key] of [["opt-detail", "detailEveryFrame"], ["opt-cpu", "cpuSampling"], ["opt-alloc", "allocationTracking"]]) {
		const input = $(id);
		input.disabled = !control || (id === "opt-alloc" && control.allocationTrackingAvailable === false);
		input.checked = !!(control && control[key]);
		input.parentElement.classList.toggle("disabled", input.disabled);
	}
	$("opt-alloc").parentElement.title = control && control.allocationTrackingAvailable === false
		? "Needs a compiled profiler companion; this one runs on the Haxe interpreter."
		: "Experimental. Track allocations (apps built with --profiler-cpu).";
	for (const button of document.querySelectorAll("#strip-scale [data-scale]")) button.setAttribute("aria-pressed", String(button.dataset.scale === view.stripScale));
	$("save-button").disabled = !session;
	$("remove-button").disabled = !session;
}

function liveFps(session) {
	const frames = session.frames.slice(-60).filter((frame) => frame.durUs);
	if (!frames.length) return "";
	const average = frames.reduce((sum, frame) => sum + frame.durUs, 0) / frames.length;
	return "· " + (1e6 / average).toFixed(0) + " fps";
}

function renderStatus(session, frames) {
	const connection = !live.available ? "Opened without a companion: load a trace with Open."
		: !live.connected ? "Cannot reach the profiler companion."
		: live.control && live.control.live ? (live.control.connectedApps ? live.control.connectedApps + " app connected" : "No app connected")
		: "Companion without the live link";
	$("status-connection").textContent = connection;
	if (session && frames.length) {
		const total = frames.reduce((sum, frame) => sum + (frame.durUs || 0), 0);
		$("status-selection").textContent = (view.selection ? frames.length + " frames selected" : "Following the newest frame") + " · " + formatMs(total, 1);
	} else {
		$("status-selection").textContent = "";
	}
	$("status-session").textContent = session ? formatCount(session.frames.length) + " frames · " + formatCount(session.lines.length) + " records" : "";
}

// Header actions.
$("session-select").addEventListener("change", (event) => {
	const session = store.sessions.find((entry) => entry.id === event.target.value);
	if (session) view.setSession(session);
});
$("follow-button").addEventListener("click", () => view.follow());
$("strip-scale").addEventListener("click", (event) => {
	const button = event.target.closest("[data-scale]");
	if (!button) return;
	view.stripScale = button.dataset.scale;
	saveLayout();
	view.changed();
});
$("pause-button").addEventListener("click", () => live.setPaused(!live.paused));
$("opt-detail").addEventListener("change", (event) => live.setCapture("detail", event.target.checked));
$("opt-cpu").addEventListener("change", (event) => live.setCapture("cpu", event.target.checked));
$("opt-alloc").addEventListener("change", (event) => live.setCapture("alloc", event.target.checked));
$("open-button").addEventListener("click", () => $("file-input").click());
$("file-input").addEventListener("change", (event) => {
	for (const file of event.target.files) openFile(file);
	event.target.value = "";
});
$("save-button").addEventListener("click", () => {
	const session = view.session;
	if (!session) return;
	const blob = new Blob([serializeSession(session)], { type: "application/x-ndjson" });
	const link = document.createElement("a");
	link.href = URL.createObjectURL(blob);
	link.download = (session.runtimeId + "-" + new Date(session.startedAtMs || Date.now()).toISOString().replace(/[:.]/g, "-")) + ".gxtrace.ndjson";
	document.body.appendChild(link);
	link.click();
	link.remove();
	setTimeout(() => URL.revokeObjectURL(link.href), 1000);
});
$("remove-button").addEventListener("click", () => {
	if (view.session) store.remove(view.session);
});

function openFile(file) {
	const reader = new FileReader();
	reader.onload = () => {
		const text = String(reader.result || "");
		const trimmed = text.trimStart();
		if (trimmed.startsWith("{") && trimmed.indexOf("\n{") < 0) {
			try {
				const json = JSON.parse(trimmed);
				if (json && (json.format === "gx-profiler-session" || Array.isArray(json.sessions))) {
					store.ingestText(legacySessionsToNdjson(json), "file");
					selectNewest();
					return;
				}
			} catch (_error) {}
		}
		store.ingestText(text, "file");
		selectNewest();
	};
	reader.readAsText(file);
}

function selectNewest() {
	const loaded = store.sessions.filter((session) => session.source === "file");
	if (loaded.length) view.setSession(loaded[loaded.length - 1]);
}

// Drop a trace file anywhere on the page.
window.addEventListener("dragover", (event) => event.preventDefault());
window.addEventListener("drop", (event) => {
	event.preventDefault();
	for (const file of event.dataTransfer.files) openFile(file);
});

// Keyboard.
window.addEventListener("keydown", (event) => {
	if (event.target.closest("input, select, textarea")) return;
	const session = view.session;
	const frames = view.selectedFrames();
	if (event.key === "ArrowLeft" || event.key === "ArrowRight") {
		if (!session || !frames.length) return;
		event.preventDefault();
		const step = event.key === "ArrowLeft" ? -1 : 1;
		const anchor = view.selection ? (step < 0 ? view.selection.from : view.selection.to) : frames[frames.length - 1].index;
		const position = Math.max(0, Math.min(session.frames.length - 1, session.position(anchor) + step));
		const target = session.frames[position].index;
		if (view.stripEnd == null) view.stripEnd = session.lastFrame.index;
		if (event.shiftKey && view.selection) view.select(Math.min(view.selection.from, target), Math.max(view.selection.to, target));
		else view.select(target, target);
	} else if (event.key === " ") {
		event.preventDefault();
		live.setPaused(!live.paused);
	} else if (event.key === "l" || event.key === "End") {
		view.follow();
	} else if (event.key === "f") {
		view.timeline = null;
		view.changed();
	} else if (event.key === "Escape") {
		view.focus = null;
		view.highlightZone = null;
		view.changed();
	} else if (/^[1-6]$/.test(event.key)) {
		view.setDockTab(tabs[Number(event.key) - 1].id);
	} else if (event.key === "?") {
		$("help").hidden = !$("help").hidden;
	}
});
$("help-button").addEventListener("click", () => {
	$("help").hidden = !$("help").hidden;
});
$("help").addEventListener("click", (event) => {
	if (event.target === $("help") || event.target.closest("[data-close]")) $("help").hidden = true;
});

// Dock splitter.
const splitter = $("splitter");
splitter.addEventListener("mousedown", (event) => {
	event.preventDefault();
	const startY = event.clientY;
	const start = $("dock").getBoundingClientRect().height;
	const move = (moveEvent) => setDockHeight(start - (moveEvent.clientY - startY));
	const up = () => {
		window.removeEventListener("mousemove", move);
		window.removeEventListener("mouseup", up);
		saveLayout();
	};
	window.addEventListener("mousemove", move);
	window.addEventListener("mouseup", up);
});

function setDockHeight(height) {
	const clamped = Math.max(120, Math.min(window.innerHeight - 260, height));
	document.documentElement.style.setProperty("--dock-height", clamped + "px");
}

function saveLayout() {
	try {
		localStorage.setItem("gx.profiler.layout", JSON.stringify({
			dock: $("dock").getBoundingClientRect().height,
			tab: view.dockTab,
			scale: view.stripScale
		}));
	} catch (_error) {}
}

function restoreLayout() {
	try {
		const saved = JSON.parse(localStorage.getItem("gx.profiler.layout") || "null");
		if (saved && saved.dock) setDockHeight(saved.dock);
		if (saved && saved.tab) view.dockTab = saved.tab;
		if (saved && (saved.scale === "work" || saved.scale === "frame")) view.stripScale = saved.scale;
	} catch (_error) {}
}
view.addEventListener("change", () => {
	if (view.dockTab !== restoreLayout.lastTab) {
		restoreLayout.lastTab = view.dockTab;
		saveLayout();
	}
});

window.addEventListener("blur", () => tooltip.hide());
// Handle for the browser console when debugging the viewer itself.
window.gxProfiler = { store, view, live };
live.start();
scheduleRender();
