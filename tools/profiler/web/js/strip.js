// Frame strip: one bar per frame, its height the frame time, stacked by Graphaxe phase. Drag to select frames,
// wheel to zoom, shift+wheel (or a horizontal wheel) to pan, double-click to follow the live session again.
// The minimap below shows the whole session and the part the strip shows.

import { framePhases } from "./store.js";
import { BUDGET_30_US, BUDGET_60_US, PHASE, clamp, formatCount, formatMs, formatMsShort, quantile } from "./format.js";
import { CanvasSurface, tooltip } from "./view.js";

const STACK = ["update", "scene", "render", "telemetry", "gc", "idle"];
const AXIS = 44;

export class FrameStrip {
	constructor(view, canvas, minimap) {
		this.view = view;
		this.surface = new CanvasSurface(canvas, () => this.draw());
		this.mini = new CanvasSurface(minimap, () => this.draw());
		this.drag = null;
		this.hover = null;
		this.layout = null;
		this.bind(canvas, minimap);
	}

	/** Frames shown, oldest first, and where the window starts in `session.frames`. */
	windowFrames() {
		const session = this.view.session;
		if (!session || !session.frames.length) return { frames: [], start: 0 };
		const end = this.view.stripEnd == null ? session.frames.length : clamp(session.position(this.view.stripEnd) + 1, 1, session.frames.length);
		const start = Math.max(0, end - this.view.stripCount);
		return { frames: session.frames.slice(start, end), start };
	}

	draw() {
		const context = this.surface.begin();
		const width = this.surface.width;
		const height = this.surface.height;
		const session = this.view.session;
		const { frames } = this.windowFrames();
		const plotWidth = width - AXIS;
		const slot = plotWidth / this.view.stripCount;
		const offset = AXIS + plotWidth - frames.length * slot;
		const work = this.view.stripScale === "work";
		const valueOf = (frame) => work ? busyOf(session, frame) : frame.durUs;
		const durations = frames.map(valueOf).filter((value) => value != null).sort((a, b) => a - b);
		const p98 = quantile(durations, 0.98) || (work ? 1000 : BUDGET_60_US);
		const maxUs = work ? Math.max(500, p98 * 1.25) : Math.max(BUDGET_30_US * 1.15, p98 * 1.2);
		const top = 6;
		const plotHeight = height - top - 2;
		const y = (us) => top + plotHeight - clamp(us / maxUs, 0, 1) * plotHeight;
		this.layout = { frames, slot, offset, maxUs };

		context.fillStyle = "#0b1422";
		context.fillRect(AXIS, 0, plotWidth, height);
		context.font = "10px Inter, system-ui, sans-serif";
		context.textBaseline = "middle";
		for (const [budget, label] of work ? [] : [[BUDGET_60_US, "16.7"], [BUDGET_30_US, "33.3"]]) {
			const lineY = Math.round(y(budget)) + 0.5;
			context.strokeStyle = budget === BUDGET_60_US ? "rgba(20,184,166,0.45)" : "rgba(249,115,22,0.45)";
			context.setLineDash([4, 4]);
			context.beginPath();
			context.moveTo(AXIS, lineY);
			context.lineTo(width, lineY);
			context.stroke();
			context.setLineDash([]);
			context.fillStyle = "#7b8ba1";
			context.fillText(label + " ms", 4, lineY);
		}
		context.fillStyle = "#56667d";
		context.fillText(formatMsShort(maxUs), 4, top + 4);

		const selection = this.drag ? this.drag : this.view.selection;
		const barWidth = Math.max(1, slot - (slot > 4 ? 1 : 0));
		frames.forEach((frame, position) => {
			const x = offset + position * slot;
			if (frame.durUs == null) return;
			const phases = framePhases(session, frame);
			if (!phases.known) {
				context.fillStyle = "#3b4d66";
				context.fillRect(x, y(frame.durUs), barWidth, top + plotHeight - y(frame.durUs));
			} else {
				let base = 0;
				for (const key of STACK) {
					if (work && key === "idle") continue;
					const value = phases[key];
					if (!value) continue;
					const y0 = y(base);
					const y1 = y(base + value);
					context.fillStyle = PHASE[key].color;
					context.fillRect(x, y1, barWidth, Math.max(1, y0 - y1));
					base += value;
				}
			}
			if (frame.durUs > BUDGET_30_US) {
				// A frame over the 30 fps budget is marked in both scales, even when its work was small.
				context.fillStyle = "#ef4444";
				context.fillRect(x, work ? top : y(frame.durUs) - 2, barWidth, work ? 3 : 2);
			}
			if (frame.hasDetail && slot >= 3) {
				context.fillStyle = "#f8fbff";
				context.fillRect(x + barWidth / 2 - 1, height - 3, 2, 2);
			}
		});

		if (selection) {
			const range = this.positionsOf(frames, selection.from, selection.to);
			if (range) {
				const x0 = offset + range[0] * slot;
				const x1 = offset + (range[1] + 1) * slot;
				context.fillStyle = "rgba(14,165,160,0.16)";
				context.fillRect(x0, 0, x1 - x0, height);
				context.strokeStyle = "#0ea5a0";
				context.strokeRect(Math.round(x0) + 0.5, 0.5, Math.max(1, Math.round(x1 - x0) - 1), height - 1);
			}
		}
		if (this.hover != null && frames[this.hover]) {
			context.fillStyle = "rgba(248,251,255,0.08)";
			context.fillRect(offset + this.hover * slot, 0, Math.max(1, slot), height);
		}
		this.drawMinimap();
	}

	drawMinimap() {
		const context = this.mini.begin();
		const width = this.mini.width;
		const height = this.mini.height;
		const session = this.view.session;
		context.fillStyle = "#08101b";
		context.fillRect(0, 0, width, height);
		if (!session || !session.frames.length) return;
		const frames = session.frames;
		const columns = Math.max(1, width - AXIS);
		const perColumn = frames.length / columns;
		const work = this.view.stripScale === "work";
		let maxUs = work ? 500 : BUDGET_30_US;
		const peaks = new Float64Array(columns);
		const slowest = new Float64Array(columns);
		for (let column = 0; column < columns; column++) {
			const from = Math.floor(column * perColumn);
			const to = Math.max(from + 1, Math.floor((column + 1) * perColumn));
			let peak = 0;
			let longest = 0;
			for (let index = from; index < to && index < frames.length; index++) {
				const frame = frames[index];
				peak = Math.max(peak, (work ? busyOf(session, frame) : frame.durUs) || 0);
				longest = Math.max(longest, frame.durUs || 0);
			}
			peaks[column] = peak;
			slowest[column] = longest;
			maxUs = Math.max(maxUs, peak);
		}
		for (let column = 0; column < columns; column++) {
			if (!peaks[column]) continue;
			const h = Math.max(1, peaks[column] / maxUs * (height - 2));
			context.fillStyle = slowest[column] > BUDGET_30_US ? "#ef4444" : slowest[column] > BUDGET_60_US ? "#f59e0b" : "#1f8f86";
			context.fillRect(AXIS + column, height - h, 1, h);
		}
		const { frames: shown, start } = this.windowFrames();
		if (shown.length) {
			const x0 = AXIS + start / frames.length * columns;
			const x1 = AXIS + (start + shown.length) / frames.length * columns;
			context.strokeStyle = "rgba(248,251,255,0.7)";
			context.fillStyle = "rgba(248,251,255,0.08)";
			context.fillRect(x0, 0, Math.max(2, x1 - x0), height);
			context.strokeRect(Math.round(x0) + 0.5, 0.5, Math.max(2, Math.round(x1 - x0)), height - 1);
		}
		context.fillStyle = "#56667d";
		context.font = "10px Inter, system-ui, sans-serif";
		context.textBaseline = "middle";
		context.fillText(formatCount(frames.length), 4, height / 2);
	}

	positionsOf(frames, from, to) {
		if (!frames.length) return null;
		let first = -1;
		let last = -1;
		frames.forEach((frame, position) => {
			if (frame.index >= from && frame.index <= to) {
				if (first < 0) first = position;
				last = position;
			}
		});
		return first < 0 ? null : [first, last];
	}

	frameAt(x) {
		const layout = this.layout;
		if (!layout || !layout.frames.length) return null;
		const position = Math.floor((x - layout.offset) / layout.slot);
		if (position < 0 || position >= layout.frames.length) return null;
		return position;
	}

	bind(canvas, minimap) {
		canvas.addEventListener("mousedown", (event) => {
			if (event.button !== 0) return;
			const position = this.frameAt(this.surface.local(event).x);
			if (position == null) return;
			const index = this.layout.frames[position].index;
			this.drag = { from: index, to: index, anchor: index };
			this.draw();
		});
		window.addEventListener("mousemove", (event) => {
			if (!this.drag) return;
			const position = this.frameAt(this.surface.local(event).x);
			if (position == null) return;
			const index = this.layout.frames[position].index;
			this.drag = { from: Math.min(this.drag.anchor, index), to: Math.max(this.drag.anchor, index), anchor: this.drag.anchor };
			this.draw();
		});
		window.addEventListener("mouseup", () => {
			if (!this.drag) return;
			const { from, to } = this.drag;
			this.drag = null;
			// Selecting freezes the strip where it is, so the selection does not scroll away.
			if (this.view.stripEnd == null && this.layout.frames.length) this.view.stripEnd = this.layout.frames[this.layout.frames.length - 1].index;
			this.view.select(from, to);
		});
		canvas.addEventListener("mousemove", (event) => {
			const position = this.frameAt(this.surface.local(event).x);
			if (position !== this.hover) {
				this.hover = position;
				this.draw();
			}
			if (position == null) {
				tooltip.hide();
				return;
			}
			tooltip.show(event, this.describe(this.layout.frames[position]));
		});
		canvas.addEventListener("mouseleave", () => {
			this.hover = null;
			tooltip.hide();
			this.draw();
		});
		canvas.addEventListener("dblclick", () => this.view.follow());
		canvas.addEventListener("wheel", (event) => {
			event.preventDefault();
			const session = this.view.session;
			if (!session || !session.frames.length) return;
			const horizontal = event.shiftKey || Math.abs(event.deltaX) > Math.abs(event.deltaY);
			const { frames, start } = this.windowFrames();
			if (horizontal) {
				const delta = Math.round((event.deltaX || event.deltaY) / 20 * Math.max(1, this.view.stripCount / 60));
				const endPosition = clamp(start + frames.length - 1 + delta, 0, session.frames.length - 1);
				this.view.stripEnd = endPosition >= session.frames.length - 1 && this.view.selection == null ? null : session.frames[endPosition].index;
			} else {
				const factor = event.deltaY > 0 ? 1.2 : 1 / 1.2;
				const anchor = this.frameAt(this.surface.local(event).x);
				const count = clamp(Math.round(this.view.stripCount * factor), 20, 6000);
				if (this.view.stripEnd != null && anchor != null) {
					// Keep the frame under the cursor where it is.
					const cursorPosition = start + anchor;
					const fraction = anchor / Math.max(1, frames.length);
					const endPosition = clamp(Math.round(cursorPosition + (1 - fraction) * count), 0, session.frames.length - 1);
					this.view.stripEnd = session.frames[endPosition].index;
				}
				this.view.stripCount = count;
			}
			this.view.changed();
		}, { passive: false });

		const seek = (event) => {
			const session = this.view.session;
			if (!session || !session.frames.length) return;
			const x = this.mini.local(event).x - AXIS;
			const columns = Math.max(1, this.mini.width - AXIS);
			const center = clamp(Math.round(x / columns * session.frames.length), 0, session.frames.length - 1);
			const endPosition = clamp(center + (this.view.stripCount >> 1), 0, session.frames.length - 1);
			this.view.stripEnd = endPosition >= session.frames.length - 1 && this.view.selection == null ? null : session.frames[endPosition].index;
			this.view.changed();
		};
		let seeking = false;
		minimap.addEventListener("mousedown", (event) => {
			seeking = true;
			seek(event);
		});
		window.addEventListener("mousemove", (event) => {
			if (seeking) seek(event);
		});
		window.addEventListener("mouseup", () => {
			seeking = false;
		});
	}

	describe(frame) {
		const session = this.view.session;
		const phases = framePhases(session, frame);
		const rows = [];
		if (phases.known) {
			for (const key of STACK) {
				if (!phases[key]) continue;
				rows.push("<div class=\"tip-row\"><span class=\"swatch\" style=\"background:" + PHASE[key].color + "\"></span>"
					+ PHASE[key].label + "<b>" + formatMs(phases[key]) + "</b></div>");
			}
		}
		const fps = frame.durUs ? (1e6 / frame.durUs).toFixed(0) + " fps" : "";
		return "<div class=\"tip-title\">Frame " + frame.index + " <span>" + formatMs(frame.durUs) + " " + fps + "</span></div>"
			+ rows.join("")
			+ "<div class=\"tip-row muted\">" + frame.drawCalls + " draw calls, " + formatCount(frame.quads) + " quads"
			+ (frame.textureUploads ? ", " + frame.textureUploads + " uploads" : "") + (frame.hasDetail ? ", draw detail" : "") + "</div>";
	}
}

/** Time a frame spent working: its duration without the idle wait (or the whole frame without zones). */
function busyOf(session, frame) {
	if (frame.durUs == null) return null;
	const phases = framePhases(session, frame);
	return phases.known ? frame.durUs - phases.idle : frame.durUs;
}
