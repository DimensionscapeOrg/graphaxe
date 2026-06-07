// Hotspots tab: hxcpp CPU samples over the selection, as a function list, a call tree, or a flame graph.
// Samples are 1 ms apart, so a range of frames gives meaningful numbers where one frame does not.

import { bindSort, sortableHead } from "../dock.js";
import { colorForFunction, escapeHtml, fitText, formatMsShort, percent, shortName } from "../format.js";
import { CanvasSurface, tooltip } from "../view.js";

const OUTSIDE_HAXE = "(outside haxe)";
// Innermost frames that mean the main loop is waiting for the next frame: idle, not work.
const IDLE_LEAVES = new Set(["lime._internal.backend.native.NativeApplication.exec"]);
const ROW = 18;

const COLUMNS = [
	{ key: "name", label: "Function" },
	{ key: "self", label: "Self", numeric: true },
	{ key: "total", label: "Total", numeric: true },
	{ key: "selfShare", label: "Self share", numeric: true }
];

export const hotspotsTab = {
	id: "hotspots",
	title: "Hotspots",
	mode: "functions",
	hideIdle: true,
	filter: "",
	sort: { key: "self", desc: true },
	expanded: new Set(),
	flameRoot: 0,

	badge(context) {
		return context.session && context.session.hasCpu ? "" : "off";
	},

	mount(pane) {
		pane.innerHTML = "<div class=\"toolbar\">"
			+ "<div class=\"segmented\"><button type=\"button\" data-mode=\"functions\">Functions</button><button type=\"button\" data-mode=\"tree\">Call tree</button><button type=\"button\" data-mode=\"flame\">Flame graph</button></div>"
			+ "<label class=\"check\"><input type=\"checkbox\" class=\"hide-idle\" checked> Hide idle</label>"
			+ "<input type=\"search\" class=\"filter\" placeholder=\"Filter functions\">"
			+ "<button type=\"button\" class=\"flame-reset\" hidden>Whole tree</button>"
			+ "<span class=\"muted toolbar-note\"></span></div>"
			+ "<div class=\"scroll hotspots-body\"><table class=\"grid\"></table><canvas class=\"flame\" hidden></canvas></div>";
		pane.querySelector(".segmented").addEventListener("click", (event) => {
			const button = event.target.closest("[data-mode]");
			if (!button) return;
			this.mode = button.dataset.mode;
			this.update(pane, this.context);
		});
		pane.querySelector(".hide-idle").addEventListener("change", (event) => {
			this.hideIdle = event.target.checked;
			this.update(pane, this.context);
		});
		pane.querySelector(".filter").addEventListener("input", (event) => {
			this.filter = event.target.value.trim().toLowerCase();
			this.update(pane, this.context);
		});
		pane.querySelector(".flame-reset").addEventListener("click", () => {
			this.flameRoot = 0;
			this.update(pane, this.context);
		});
		const table = pane.querySelector("table");
		bindSort(table, this.sort, () => this.update(pane, this.context));
		table.addEventListener("click", (event) => {
			const row = event.target.closest("tr[data-node]");
			if (!row || this.mode !== "tree") return;
			const node = Number(row.dataset.node);
			if (this.expanded.has(node)) this.expanded.delete(node);
			else this.expanded.add(node);
			this.update(pane, this.context);
		});
		const canvas = pane.querySelector("canvas");
		this.surface = new CanvasSurface(canvas, () => this.context && this.mode === "flame" && this.update(pane, this.context));
		canvas.addEventListener("mousemove", (event) => {
			const hit = this.flameHit(this.surface.local(event));
			if (!hit) return tooltip.hide();
			const session = this.context.session;
			tooltip.show(event, "<div class=\"tip-title\">" + escapeHtml(session.nodeName(hit.node)) + "</div><div class=\"tip-row\">total <b>"
				+ formatMsShort(hit.total * session.tickUs) + "</b> (" + percent(hit.total, this.lastTicks) + ")</div><div class=\"tip-row muted\">click to zoom in</div>");
		});
		canvas.addEventListener("mouseleave", () => tooltip.hide());
		canvas.addEventListener("click", (event) => {
			const hit = this.flameHit(this.surface.local(event));
			if (!hit) return;
			this.flameRoot = hit.node === this.flameRoot ? 0 : hit.node;
			this.update(pane, this.context);
		});
	},

	update(pane, context) {
		this.context = context;
		const { session, frames } = context;
		for (const button of pane.querySelectorAll("[data-mode]")) button.setAttribute("aria-pressed", String(button.dataset.mode === this.mode));
		const table = pane.querySelector("table");
		const canvas = pane.querySelector("canvas");
		const note = pane.querySelector(".toolbar-note");
		pane.querySelector(".filter").hidden = this.mode === "flame";
		pane.querySelector(".flame-reset").hidden = !(this.mode === "flame" && this.flameRoot);
		if (!session || !session.hasCpu) {
			table.hidden = false;
			canvas.hidden = true;
			table.innerHTML = "<tbody><tr><td class=\"empty\">No CPU samples. Build a native target with <code>graphaxe test windows --profiler-cpu</code> to sample the CPU.</td></tr></tbody>";
			note.textContent = "";
			return;
		}
		const data = aggregate(session, frames, this.hideIdle);
		this.lastTicks = data.ticks;
		note.textContent = data.frames + " frames | " + formatMsShort(data.ticks * session.tickUs) + " sampled" + (data.frames === 1 ? " | select more frames for steadier numbers" : "");
		if (this.mode === "flame") {
			table.hidden = true;
			canvas.hidden = false;
			this.drawFlame(session, data);
			return;
		}
		table.hidden = false;
		canvas.hidden = true;
		if (this.mode === "tree") table.innerHTML = this.treeHtml(session, data);
		else table.innerHTML = this.functionsHtml(session, data);
	},

	functionsHtml(session, data) {
		const byName = new Map();
		for (const [node, self] of data.self) {
			const leaf = session.nodeName(node);
			const row = byName.get(leaf) || { name: leaf, self: 0, total: 0 };
			row.self += self;
			byName.set(leaf, row);
			const seen = new Set();
			let current = node;
			let guard = 0;
			while (current > 0 && guard++ < 512) {
				const name = session.nodeName(current);
				if (!seen.has(name)) {
					seen.add(name);
					const entry = byName.get(name) || { name, self: 0, total: 0 };
					entry.total += self;
					byName.set(name, entry);
				}
				current = session.parentOf(current);
			}
		}
		let rows = [...byName.values()];
		if (this.filter) rows = rows.filter((row) => row.name.toLowerCase().indexOf(this.filter) >= 0);
		for (const row of rows) row.selfShare = data.ticks ? row.self / data.ticks : 0;
		const key = this.sort.key;
		rows.sort((a, b) => {
			const order = key === "name" ? a.name.localeCompare(b.name) : a[key] - b[key];
			return this.sort.desc ? -order : order;
		});
		const tick = session.tickUs;
		return sortableHead(COLUMNS, this.sort) + "<tbody>" + rows.slice(0, 300).map((row) => "<tr>"
			+ "<td title=\"" + escapeHtml(row.name) + "\"><span class=\"swatch\" style=\"background:" + colorForFunction(row.name, isIdle(row.name)) + "\"></span>" + escapeHtml(shortName(row.name))
			+ "<span class=\"qualifier\">" + escapeHtml(qualifier(row.name)) + "</span></td>"
			+ "<td class=\"num\">" + formatMsShort(row.self * tick) + "</td><td class=\"num\">" + formatMsShort(row.total * tick) + "</td>"
			+ "<td class=\"num\"><span class=\"meter warm\"><span style=\"width:" + (row.selfShare * 100).toFixed(1) + "%\"></span></span>" + percent(row.self, data.ticks) + "</td></tr>").join("") + "</tbody>";
	},

	treeHtml(session, data) {
		const children = childrenOf(session, data);
		const tick = session.tickUs;
		const rows = [];
		const visit = (node, depth) => {
			if (rows.length >= 600) return;
			const kids = children.get(node) || [];
			const open = this.expanded.has(node) || (depth === 0 && kids.length === 1 && !this.expanded.has(-node));
			const name = session.nodeName(node);
			const matches = !this.filter || name.toLowerCase().indexOf(this.filter) >= 0;
			if (matches || open) {
				rows.push("<tr data-node=\"" + node + "\" class=\"clickable\"><td style=\"padding-left:" + (8 + depth * 14) + "px\" title=\"" + escapeHtml(name) + "\">"
					+ "<span class=\"twisty\">" + (kids.length ? (open ? "▾" : "▸") : "") + "</span>" + escapeHtml(shortName(name)) + "<span class=\"qualifier\">" + escapeHtml(qualifier(name)) + "</span></td>"
					+ "<td class=\"num\">" + formatMsShort((data.total.get(node) || 0) * tick) + "</td>"
					+ "<td class=\"num\">" + formatMsShort((data.self.get(node) || 0) * tick) + "</td>"
					+ "<td class=\"num\"><span class=\"meter warm\"><span style=\"width:" + ((data.total.get(node) || 0) * 100 / Math.max(1, data.ticks)).toFixed(1) + "%\"></span></span>"
					+ percent(data.total.get(node) || 0, data.ticks) + "</td></tr>");
			}
			if (open) for (const kid of kids) visit(kid, depth + 1);
		};
		for (const root of children.get(0) || []) visit(root, 0);
		return "<thead><tr><th>Function</th><th class=\"num\">Total</th><th class=\"num\">Self</th><th class=\"num\">Total share</th></tr></thead><tbody>" + rows.join("") + "</tbody>";
	},

	drawFlame(session, data) {
		const children = childrenOf(session, data);
		const root = this.flameRoot && data.total.has(this.flameRoot) ? this.flameRoot : 0;
		const roots = root ? [root] : (children.get(0) || []);
		const rootTotal = roots.reduce((sum, node) => sum + (data.total.get(node) || 0), 0);
		const boxes = [];
		let maxDepth = 0;
		const width = Math.max(200, this.surface.canvas.parentElement.clientWidth - 16);
		const scale = rootTotal ? width / rootTotal : 0;
		const layout = (node, x, depth) => {
			const total = data.total.get(node) || 0;
			const w = total * scale;
			if (w < 0.5) return;
			boxes.push({ node, x, w, depth, total });
			maxDepth = Math.max(maxDepth, depth);
			let childX = x;
			for (const kid of children.get(node) || []) {
				layout(kid, childX, depth + 1);
				childX += (data.total.get(kid) || 0) * scale;
			}
		};
		let x = 0;
		for (const node of roots) {
			layout(node, x, 0);
			x += (data.total.get(node) || 0) * scale;
		}
		this.boxes = boxes;
		const canvas = this.surface.canvas;
		canvas.style.width = width + "px";
		canvas.style.height = ((maxDepth + 1) * ROW + 2) + "px";
		this.surface.measure(false);
		const context = this.surface.begin();
		context.font = "11px Inter, system-ui, sans-serif";
		context.textBaseline = "middle";
		for (const box of boxes) {
			const name = session.nodeName(box.node);
			context.fillStyle = colorForFunction(name, isIdle(name));
			context.fillRect(box.x, box.depth * ROW, Math.max(1, box.w - 1), ROW - 1);
			if (box.w > 36) {
				context.fillStyle = "#1a1206";
				context.fillText(fitText(context, shortName(name), box.w - 8), box.x + 4, box.depth * ROW + ROW / 2);
			}
		}
	},

	flameHit(point) {
		if (!this.boxes) return null;
		const depth = Math.floor(point.y / ROW);
		return this.boxes.find((box) => box.depth === depth && point.x >= box.x && point.x < box.x + box.w) || null;
	}
};

function isIdle(name) {
	return name === OUTSIDE_HAXE || IDLE_LEAVES.has(name);
}

function qualifier(name) {
	const parts = String(name).split(".");
	return parts.length > 2 ? " " + parts.slice(0, -2).join(".") : "";
}

/** Self ticks per leaf node and totals up the parent chains, over the selected frames. */
function aggregate(session, frames, hideIdle) {
	const self = new Map();
	const total = new Map();
	let ticks = 0;
	let count = 0;
	for (const frame of frames) {
		if (!frame.cpu) continue;
		count++;
		for (const pair of frame.cpu) {
			const node = Number(pair[0]);
			const weight = Number(pair[1]) || 0;
			if (hideIdle && isIdle(session.nodeName(node))) continue;
			self.set(node, (self.get(node) || 0) + weight);
			ticks += weight;
			let current = node;
			let guard = 0;
			while (current > 0 && guard++ < 512) {
				total.set(current, (total.get(current) || 0) + weight);
				current = session.parentOf(current);
			}
		}
	}
	return { self, total, ticks, frames: count };
}

function childrenOf(session, data) {
	const children = new Map();
	for (const node of data.total.keys()) {
		const parent = session.parentOf(node);
		if (!children.has(parent)) children.set(parent, []);
		children.get(parent).push(node);
	}
	for (const list of children.values()) list.sort((a, b) => (data.total.get(b) || 0) - (data.total.get(a) || 0));
	return children;
}
