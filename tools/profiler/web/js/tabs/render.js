// Render tab: the draw calls of one frame, why batches split, which textures they bind, and which display objects
// fed them. Draw detail is captured every 30th frame unless "Detail every frame" is on.

import { escapeHtml, formatCount } from "../format.js";

export const renderTab = {
	id: "render",
	title: "Draw calls",
	selectedDraw: 0,
	frameIndex: null,

	mount(pane) {
		pane.innerHTML = "<div class=\"toolbar\"><span class=\"frame-note\"></span><span class=\"muted toolbar-note\"></span></div>"
			+ "<div class=\"split\"><div class=\"scroll split-left\"><table class=\"grid draws\"></table></div><div class=\"scroll split-right draw-detail\"></div></div>";
		pane.querySelector("table").addEventListener("click", (event) => {
			const row = event.target.closest("tr[data-draw]");
			if (!row) return;
			this.selectedDraw = Number(row.dataset.draw);
			this.update(pane, this.context);
		});
		pane.querySelector(".toolbar").addEventListener("click", (event) => {
			const button = event.target.closest("[data-goto]");
			if (button) this.context.view.select(Number(button.dataset.goto), Number(button.dataset.goto));
		});
	},

	update(pane, context) {
		this.context = context;
		const { session, frames } = context;
		const table = pane.querySelector("table");
		const detail = pane.querySelector(".draw-detail");
		const note = pane.querySelector(".frame-note");
		const sub = pane.querySelector(".toolbar-note");
		const frame = session ? pickFrame(session, frames) : null;
		if (!frame) {
			note.textContent = "";
			sub.textContent = "";
			table.innerHTML = "<tbody><tr><td class=\"empty\">No draw-call detail yet. Detail is captured every 30th frame, or every frame with \"Detail every frame\" on.</td></tr></tbody>";
			detail.innerHTML = "";
			return;
		}
		if (frame.index !== this.frameIndex) {
			this.frameIndex = frame.index;
			this.selectedDraw = 0;
		}
		const inSelection = frames.some((entry) => entry.index === frame.index);
		note.innerHTML = "Frame <b>" + frame.index + "</b>" + (inSelection ? "" : " <button type=\"button\" class=\"link\" data-goto=\"" + frame.index
			+ "\">nearest frame with detail, select it</button>");
		const groups = frame.groups();
		const totalQuads = groups.reduce((sum, group) => sum + group.quadCount, 0) || 1;
		const splits = groups.filter((group) => group.splitReason).length;
		sub.textContent = groups.length + " draw calls | " + formatCount(totalQuads) + " quads | " + splits + " split" + (splits === 1 ? "" : "s");
		table.innerHTML = "<thead><tr><th class=\"num\">#</th><th>Kind</th><th>Batch</th><th>Blend</th><th class=\"num\">Quads</th><th class=\"num\">Textures</th><th>Split reason</th></tr></thead><tbody>"
			+ groups.map((group, position) => "<tr data-draw=\"" + position + "\" class=\"clickable" + (position === this.selectedDraw ? " active" : "") + "\">"
				+ "<td class=\"num\">" + group.drawIndex + "</td><td>" + escapeHtml(prettyKind(group.kind)) + "</td><td>" + escapeHtml(group.batchMode) + "</td>"
				+ "<td>" + escapeHtml(group.blendMode) + "</td>"
				+ "<td class=\"num\"><span class=\"meter warm\"><span style=\"width:" + (group.quadCount * 100 / totalQuads).toFixed(1) + "%\"></span></span>" + formatCount(group.quadCount) + "</td>"
				+ "<td class=\"num\">" + group.textureSlotCount + "/" + group.textureSlotCapacity + "</td>"
				+ "<td class=\"muted\">" + escapeHtml(group.splitReason || "") + "</td></tr>").join("") + "</tbody>";
		const group = groups[this.selectedDraw];
		detail.innerHTML = group ? groupDetail(group) : "";
	}
};

/** The last selected frame with draw detail, or the nearest one before it. */
function pickFrame(session, frames) {
	for (let index = frames.length - 1; index >= 0; index--) if (frames[index].hasDetail) return frames[index];
	const end = frames.length ? session.position(frames[frames.length - 1].index) : session.frames.length - 1;
	for (let position = Math.min(end, session.frames.length - 1); position >= 0; position--) {
		if (session.frames[position].hasDetail) return session.frames[position];
	}
	return null;
}

function prettyKind(kind) {
	return String(kind).replace(/_/g, " ").toLowerCase();
}

function groupDetail(group) {
	const facts = [
		["Material", group.material], ["Batch", group.batchMode], ["Blend", group.blendMode],
		["Vertices", formatCount(group.vertexCount)], ["Indices", formatCount(group.indexCount)],
		["Texture slots", group.textureSlotCount + " of " + group.textureSlotCapacity]
	];
	if (group.splitReason) facts.push(["Split because", group.splitReason]);
	let html = "<h3>Draw call " + group.drawIndex + " <span class=\"muted\">" + escapeHtml(prettyKind(group.kind)) + "</span></h3>"
		+ "<dl class=\"stat-grid\">" + facts.map((fact) => "<div><dt>" + fact[0] + "</dt><dd>" + escapeHtml(fact[1]) + "</dd></div>").join("") + "</dl>";
	if (group.detail) html += "<p class=\"muted note\">" + escapeHtml(group.detail) + "</p>";
	if (group.textureItems.length) {
		html += "<h4>Textures</h4><table class=\"grid compact\"><thead><tr><th>Texture</th><th>Kind</th><th class=\"num\">Size</th><th class=\"num\">Region</th></tr></thead><tbody>"
			+ group.textureItems.map((item) => "<tr><td>" + escapeHtml(item.label) + "</td><td>" + escapeHtml(item.renderTarget ? "render target" : prettyKind(item.kind))
				+ (item.layerCount ? " (" + item.layerCount + " layers)" : "") + "</td>"
				+ "<td class=\"num\">" + (item.width ? item.width + "×" + item.height : "-") + "</td>"
				+ "<td class=\"num\">" + (item.regionWidth != null ? item.regionWidth + "×" + item.regionHeight + (item.rotated ? " rotated" : "") : "-") + "</td></tr>").join("")
			+ "</tbody></table>";
	}
	if (group.sources.length) {
		html += "<h4>Display objects</h4><table class=\"grid compact\"><thead><tr><th>Object</th><th>Type</th><th class=\"num\">Quads</th><th class=\"num\">Submissions</th></tr></thead><tbody>"
			+ group.sources.slice().sort((a, b) => b.quads - a.quads).slice(0, 200).map((source) => "<tr><td title=\"" + escapeHtml(source.path.join(" / ")) + "\">"
				+ "<span class=\"path\">" + escapeHtml(source.path.slice(0, -1).join(" / ")) + (source.path.length > 1 ? " / " : "") + "</span>" + escapeHtml(source.path[source.path.length - 1]) + "</td>"
				+ "<td>" + escapeHtml(source.shortType) + "</td><td class=\"num\">" + formatCount(source.quads) + "</td><td class=\"num\">" + formatCount(source.submissions) + "</td></tr>").join("")
			+ "</tbody></table>";
	}
	return html;
}
