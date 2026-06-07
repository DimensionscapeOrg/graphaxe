// Formatting, colours and small numeric helpers shared by every view.

/** Phase colours used by the frame strip, the timeline and the inspector. */
export const PHASE = {
	update: { label: "Update", color: "#14b8a6" },
	scene: { label: "Scene", color: "#f97316" },
	render: { label: "Render other", color: "#fdba74" },
	telemetry: { label: "Profiler", color: "#8b8fd8" },
	gc: { label: "GC", color: "#ef4444" },
	idle: { label: "Idle / wait", color: "#24364f" }
};

export const BUDGET_60_US = 16667;
export const BUDGET_30_US = 33333;

export function formatMs(us, digits = 2) {
	if (us == null || !Number.isFinite(us)) return "-";
	return (us / 1000).toFixed(digits) + " ms";
}

export function formatMsShort(us) {
	if (us == null || !Number.isFinite(us)) return "-";
	const ms = us / 1000;
	if (ms >= 100) return ms.toFixed(0) + " ms";
	if (ms >= 10) return ms.toFixed(1) + " ms";
	if (ms >= 1) return ms.toFixed(2) + " ms";
	return (us).toFixed(0) + " µs";
}

export function formatBytes(value) {
	const units = ["B", "KB", "MB", "GB"];
	let amount = Number(value) || 0;
	const negative = amount < 0;
	amount = Math.abs(amount);
	let unit = 0;
	while (amount >= 1024 && unit < units.length - 1) {
		amount /= 1024;
		unit++;
	}
	return (negative ? "-" : "") + amount.toFixed(unit === 0 ? 0 : 1) + " " + units[unit];
}

export function formatCount(value) {
	if (value == null || !Number.isFinite(value)) return "-";
	if (Math.abs(value) >= 1e6) return (value / 1e6).toFixed(2) + "M";
	if (Math.abs(value) >= 1e4) return (value / 1e3).toFixed(1) + "k";
	return Number.isInteger(value) ? String(value) : value.toFixed(1);
}

export function percent(part, whole, digits = 1) {
	return whole > 0 ? (part * 100 / whole).toFixed(digits) + "%" : "-";
}

export function escapeHtml(value) {
	return String(value == null ? "" : value)
		.replace(/&/g, "&amp;")
		.replace(/</g, "&lt;")
		.replace(/>/g, "&gt;")
		.replace(/"/g, "&quot;");
}

/** Value at fraction `p` (0..1) of an ascending array. */
export function quantile(sorted, p) {
	if (!sorted.length) return null;
	const index = Math.min(sorted.length - 1, Math.max(0, Math.round(p * (sorted.length - 1))));
	return sorted[index];
}

export function summarize(values) {
	const sorted = values.filter((value) => Number.isFinite(value)).sort((a, b) => a - b);
	if (!sorted.length) return null;
	let total = 0;
	for (const value of sorted) total += value;
	return {
		count: sorted.length,
		total,
		avg: total / sorted.length,
		min: sorted[0],
		p50: quantile(sorted, 0.5),
		p95: quantile(sorted, 0.95),
		max: sorted[sorted.length - 1]
	};
}

const ZONE_HUES = [196, 262, 330, 48, 150, 222, 290, 82];

/** Graphaxe phases keep their phase colour; other zones get a stable colour from their name. */
export function colorForZone(name) {
	if (name.startsWith("runtime.update")) return name === "runtime.update" ? "#0f9488" : "#2dd4bf";
	if (name === "runtime.render.scene") return PHASE.scene.color;
	if (name === "runtime.render.telemetry") return PHASE.telemetry.color;
	if (name.startsWith("runtime.render")) return "#c2410c";
	return "hsl(" + ZONE_HUES[hash(name) % ZONE_HUES.length] + ", 55%, 58%)";
}

/** Warm palette for CPU frames, grey for idle time. */
export function colorForFunction(name, idle) {
	if (idle) return "#3d4f66";
	const h = hash(name);
	return "hsl(" + (18 + h % 34) + ", 78%, " + (52 + (h >> 6) % 14) + "%)";
}

export function hash(text) {
	let value = 0;
	for (let index = 0; index < text.length; index++) value = (value * 31 + text.charCodeAt(index)) | 0;
	return Math.abs(value);
}

export function clamp(value, min, max) {
	return value < min ? min : value > max ? max : value;
}

/** Fits `text` into `maxWidth` pixels with an ellipsis. */
export function fitText(context, text, maxWidth) {
	if (maxWidth <= 8) return "";
	if (context.measureText(text).width <= maxWidth) return text;
	let low = 0;
	let high = text.length;
	while (low < high) {
		const mid = (low + high + 1) >> 1;
		if (context.measureText(text.slice(0, mid) + "…").width <= maxWidth) low = mid;
		else high = mid - 1;
	}
	return low > 0 ? text.slice(0, low) + "…" : "";
}

/** Shortens a fully qualified Haxe name to its last two segments (`Painter.render`). */
export function shortName(name) {
	const parts = String(name).split(".");
	return parts.length > 2 ? parts.slice(-2).join(".") : name;
}
