// Memory tab: heap size across the selection with GC time per frame, and allocations by type and call stack
// when the app tracks them.

import { escapeHtml, formatBytes, formatCount, formatMs } from "../format.js";
import { CanvasSurface, tooltip } from "../view.js";

const SERIES = [
	["processBytes", "Process (private)", "#f59e0b"],
	["gpuTextureBytes", "GPU textures", "#a855f7"],
	["gpuRenderTargetBytes", "of which render targets", "#c084fc"],
	["currentBytes", "In use", "#38bdf8"],
	["usageBytes", "Live after GC", "#14b8a6"],
	["reservedBytes", "Reserved", "#64748b"],
	["jsUsedBytes", "JS used", "#38bdf8"],
	["jsTotalBytes", "JS total", "#64748b"]
];

export const memoryTab = {
	id: "memory",
	title: "Memory",
	expanded: new Set(),

	mount(pane) {
		pane.innerHTML = "<div class=\"toolbar\"><span class=\"legend\"></span><span class=\"muted toolbar-note\"></span></div>"
			+ "<div class=\"scroll\"><canvas class=\"heap-chart\"></canvas><div class=\"memory-kinds\"></div><div class=\"allocations\"></div></div>";
		const canvas = pane.querySelector("canvas");
		this.surface = new CanvasSurface(canvas, () => this.context && this.update(pane, this.context));
		canvas.addEventListener("mousemove", (event) => {
			if (!this.points || !this.points.length) return;
			const x = this.surface.local(event).x;
			const point = this.points.reduce((best, entry) => Math.abs(entry.x - x) < Math.abs(best.x - x) ? entry : best, this.points[0]);
			tooltip.show(event, "<div class=\"tip-title\">Frame " + point.frame.index + "</div>"
				+ point.values.map((value) => "<div class=\"tip-row\"><span class=\"swatch\" style=\"background:" + value[2] + "\"></span>" + value[1] + "<b>" + formatBytes(value[0]) + "</b></div>").join("")
				+ (point.frame.gcUs ? "<div class=\"tip-row\">GC <b>" + formatMs(point.frame.gcUs, 3) + "</b></div>" : ""));
		});
		canvas.addEventListener("mouseleave", () => tooltip.hide());
		pane.querySelector(".allocations").addEventListener("click", (event) => {
			const row = event.target.closest("tr[data-type]");
			if (!row) return;
			const type = row.dataset.type;
			if (this.expanded.has(type)) this.expanded.delete(type);
			else this.expanded.add(type);
			this.update(pane, this.context);
		});
	},

	update(pane, context) {
		this.context = context;
		const { session, frames, visible } = context;
		const chartFrames = frames.length > 1 ? frames : visible;
		const series = SERIES.filter((entry) => chartFrames.some((frame) => frame.heap && frame.heap[entry[0]] != null));
		pane.querySelector(".legend").innerHTML = series.map((entry) => "<span><span class=\"swatch\" style=\"background:" + entry[2] + "\"></span>" + entry[1] + "</span>").join("")
			+ (session && session.hasCpu ? "<span><span class=\"swatch\" style=\"background:#ef4444\"></span>GC time</span>" : "");
		const gc = frames.reduce((sum, frame) => sum + (frame.gcUs || 0), 0);
		pane.querySelector(".toolbar-note").textContent = session && session.hasCpu ? "GC " + formatMs(gc, 3) + " in the selection" : "";
		this.drawChart(chartFrames, series);
		const last = frames.length ? frames[frames.length - 1] : session && session.lastFrame;
		const report = session && last ? session.memoryReport(last.index) : null;
		pane.querySelector(".memory-kinds").innerHTML = report ? this.kindsHtml(report) : "";
		pane.querySelector(".allocations").innerHTML = session ? this.allocationsHtml(session, frames) : "";
	},

	drawChart(frames, series) {
		const surface = this.surface;
		surface.canvas.style.height = "150px";
		surface.measure(false);
		const context = surface.begin();
		const width = surface.width;
		const height = surface.height;
		const chartHeight = height - 34;
		this.points = [];
		context.fillStyle = "#0b1422";
		context.fillRect(0, 0, width, height);
		if (!series.length) {
			context.fillStyle = "#56667d";
			context.font = "12px Inter, system-ui, sans-serif";
			context.fillText("No heap figures. hxcpp builds and Chromium browsers report heap size.", 12, 24);
			return;
		}
		let max = 1;
		for (const frame of frames) for (const entry of series) if (frame.heap && frame.heap[entry[0]] != null) max = Math.max(max, Number(frame.heap[entry[0]]));
		const step = frames.length > 1 ? (width - 60) / (frames.length - 1) : 0;
		const x = (position) => 50 + position * step;
		for (const entry of series) {
			context.strokeStyle = entry[2];
			context.lineWidth = 1.5;
			context.beginPath();
			let started = false;
			frames.forEach((frame, position) => {
				if (!frame.heap || frame.heap[entry[0]] == null) return;
				const y = 8 + chartHeight - 8 - Number(frame.heap[entry[0]]) / max * (chartHeight - 12);
				if (started) context.lineTo(x(position), y);
				else context.moveTo(x(position), y);
				started = true;
			});
			context.stroke();
		}
		let maxGc = 1;
		for (const frame of frames) maxGc = Math.max(maxGc, frame.gcUs || 0);
		frames.forEach((frame, position) => {
			this.points.push({ x: x(position), frame, values: series.filter((entry) => frame.heap && frame.heap[entry[0]] != null).map((entry) => [Number(frame.heap[entry[0]]), entry[1], entry[2]]) });
			if (!frame.gcUs) return;
			const h = Math.max(2, frame.gcUs / maxGc * 26);
			context.fillStyle = "#ef4444";
			context.fillRect(x(position) - 1, height - h - 2, 2, h);
		});
		context.fillStyle = "#7b8ba1";
		context.font = "10px Inter, system-ui, sans-serif";
		context.fillText(formatBytes(max), 4, 12);
		context.fillText("GC", 4, height - 10);
	},

	/** What memory is made of, from the app's last report of it. */
	kindsHtml(report) {
		const { total, kinds, graphics, textures, blocks, blockCount, blockBytes } = report.payload;
		const largest = Math.max(1, ...kinds.map((kind) => kind.bytes), ...graphics.map((kind) => kind.bytes));
		// Each kind, and under it what is part of it
		const ordered = (list) => list.filter((kind) => !kind.inside).flatMap((kind) => [kind, ...list.filter((part) => part.inside === kind.name)]);
		const row = (kind) => "<tr" + (kind.inside ? " class=\"inside\"" : "") + "><td>" + escapeHtml(kind.name)
			+ (kind.count != null ? " <span class=\"muted\">" + formatCount(kind.count) + "</span>" : "") + "</td><td class=\"num\">" + formatBytes(kind.bytes)
			+ "</td><td class=\"share\"><span class=\"meter\"><span style=\"width:" + (100 * kind.bytes / largest).toFixed(1) + "%\"></span></span></td></tr>"
			+ (kind.largest ? "<tr class=\"inside muted\"><td colspan=\"3\">Largest: " + kind.largest.map((entry) => escapeHtml(entry[0]) + " " + formatBytes(entry[1])).join(", ") + "</td></tr>" : "");
		let html = "<h4>What memory is made of <span class=\"muted\">at frame " + report.frame + (total != null ? ", " + formatBytes(total) + " in all" : "") + "</span></h4>"
			+ "<table class=\"grid memory-table\"><tbody>" + ordered(kinds).map(row).join("")
			+ (graphics.length ? "<tr><th colspan=\"3\">On the graphics card</th></tr>" + ordered(graphics).map(row).join("") : "") + "</tbody></table>";
		if (textures && textures.length) {
			html += "<h4>Largest textures</h4><table class=\"grid memory-table\"><tbody><tr><th>Texture</th><th class=\"num\">On the card</th><th class=\"num\">Kept in memory</th></tr>"
				+ textures.map(([name, width, height, bytes, kept]) => "<tr><td>" + escapeHtml(name) + " " + width + " × " + height + "</td><td class=\"num\">" + formatBytes(bytes) + "</td><td class=\"num\">"
					+ (kept ? formatBytes(kept) : "") + "</td></tr>").join("") + "</tbody></table>";
		}
		if (blocks && blocks.length) {
			html += "<h4>Largest blocks of memory</h4><p class=\"muted note\">" + formatCount(blockCount) + " of a megabyte or more, " + formatBytes(blockBytes) + " in all. A block is often one file or picture: its size says which. "
				+ blocks.map((bytes) => formatBytes(bytes)).join(", ") + (blockCount > blocks.length ? "…" : "") + "</p>";
		}
		return html;
	},

	allocationsHtml(session, frames) {
		const byType = new Map();
		let any = false;
		let truncated = 0;
		let allocatedCount = 0;
		let allocatedBytes = 0;
		let freedCount = 0;
		let freedBytes = 0;
		let live = null;
		let sizesKnown = true;
		for (const frame of frames) {
			if (!frame.alloc) continue;
			any = true;
			truncated += Number(frame.alloc.truncated) || 0;
			freedCount += Number(frame.alloc.freedCount) || 0;
			freedBytes += Number(frame.alloc.freedBytes) || 0;
			// -1 means the companion stopped following live objects (too many to keep): freed sizes are unknown.
			const following = Number(frame.alloc.liveCount) >= 0;
			if (!following) sizesKnown = false;
			live = following ? frame.alloc : null;
			for (const row of frame.alloc.rows || []) {
				const name = session.functionName(Number(row[0]));
				const entry = byType.get(name) || { name, count: 0, bytes: 0, stacks: new Map() };
				entry.count += Number(row[2]) || 0;
				entry.bytes += Number(row[3]) || 0;
				allocatedCount += Number(row[2]) || 0;
				allocatedBytes += Number(row[3]) || 0;
				const stack = entry.stacks.get(row[1]) || { count: 0, bytes: 0 };
				stack.count += Number(row[2]) || 0;
				stack.bytes += Number(row[3]) || 0;
				entry.stacks.set(row[1], stack);
				byType.set(name, entry);
			}
		}
		if (!any) {
			return session.hasCpu ? "<p class=\"muted note\">No allocations in the selection. Turn on Allocations in the top bar; it needs the compiled profiler companion (see the profiler chapter of the book).</p>" : "";
		}
		const rows = [...byType.values()].sort((a, b) => b.bytes - a.bytes).slice(0, 150);
		let html = "<h4>Allocations" + (truncated ? " <span class=\"warn\">(" + formatCount(truncated) + " values cut)</span>" : "") + "</h4>"
			+ "<p class=\"muted note\">Allocated " + formatCount(allocatedCount) + " (" + formatBytes(allocatedBytes) + "), freed "
			+ formatCount(freedCount) + (sizesKnown ? " (" + formatBytes(freedBytes) + ")" : "")
			+ (live ? "; tracked objects still live at the end: " + formatCount(Number(live.liveCount)) + " (" + formatBytes(Number(live.liveBytes)) + ")" : "")
			+ ".</p>"
			+ "<table class=\"grid\"><thead><tr><th>Type, then allocating stack</th><th class=\"num\">Count</th><th class=\"num\">Bytes</th></tr></thead><tbody>";
		for (const row of rows) {
			const open = this.expanded.has(row.name);
			html += "<tr class=\"clickable\" data-type=\"" + escapeHtml(row.name) + "\"><td><span class=\"twisty\">" + (open ? "▾" : "▸") + "</span>" + escapeHtml(row.name)
				+ "</td><td class=\"num\">" + formatCount(row.count) + "</td><td class=\"num\">" + formatBytes(row.bytes) + "</td></tr>";
			if (!open) continue;
			for (const [node, stack] of [...row.stacks.entries()].sort((a, b) => b[1].bytes - a[1].bytes).slice(0, 25)) {
				const path = [];
				let current = Number(node);
				let guard = 0;
				while (current > 0 && guard++ < 512) {
					path.push(session.nodeName(current));
					current = session.parentOf(current);
				}
				html += "<tr><td class=\"stack\" title=\"" + escapeHtml(path.join("\n")) + "\">" + escapeHtml(path.slice(0, 4).join(" ← ") + (path.length > 4 ? " ← …" : ""))
					+ "</td><td class=\"num\">" + formatCount(stack.count) + "</td><td class=\"num\">" + formatBytes(stack.bytes) + "</td></tr>";
			}
		}
		return html + "</tbody></table>";
	}
};
