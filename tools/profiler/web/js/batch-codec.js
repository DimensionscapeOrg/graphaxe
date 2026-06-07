// Decodes the compressed draw-call groups of a `render/frame` record (RenderBatchTelemetryCodec on the Haxe side).

export function decodeBatchGroups(payload) {
	if (!payload) return [];
	if (Array.isArray(payload.batchGroups) && payload.batchGroups.length) return payload.batchGroups;
	const compressed = payload.batchGroupsCompressed;
	if (!compressed || typeof compressed !== "object") return [];
	const strings = Array.isArray(compressed.s) ? compressed.s : [];
	const groups = Array.isArray(compressed.g) ? compressed.g : [];
	const result = [];
	for (const data of groups) {
		const group = decodeGroup(data, strings);
		if (group) result.push(group);
	}
	return result;
}

function decodeGroup(data, strings) {
	if (!Array.isArray(data) || data.length < 12) return null;
	const extended = data.length >= 16;
	const texturesIndex = extended ? 12 : 9;
	const detailIndex = extended ? 13 : 10;
	const sourcesIndex = extended ? 14 : 11;
	const textureItemsIndex = extended ? 15 : 12;
	const textures = stringArray(data[texturesIndex], strings);
	const sources = (Array.isArray(data[sourcesIndex]) ? data[sourcesIndex] : []).map((entry) => decodeSource(entry, strings)).filter(Boolean);
	const textureItems = (Array.isArray(data[textureItemsIndex]) ? data[textureItemsIndex] : []).map((entry) => decodeTexture(entry, strings)).filter(Boolean);
	return {
		drawIndex: num(data[0], 0),
		kind: str(strings, data[1]) || "unknown",
		batchMode: batchModeName(str(strings, data[2])),
		blendMode: str(strings, data[3]) || "UNKNOWN",
		quadCount: num(data[4], 0),
		vertexCount: num(data[5], 0),
		indexCount: num(data[6], 0),
		projected: !!num(data[7], 0),
		material: str(strings, data[8]) || "none",
		textureSlotCount: extended ? num(data[9], textures.length) : textures.length,
		textureSlotCapacity: extended ? num(data[10], textures.length) : textures.length,
		splitReason: extended ? str(strings, data[11]) : null,
		textures,
		textureItems: textureItems.length ? textureItems : textures.map((label) => ({ label, kind: "texture", width: 0, height: 0 })),
		detail: str(strings, data[detailIndex]),
		sources
	};
}

// Older traces wrote TextureBatchMode as its Int value.
const BATCH_MODES = ["SINGLE", "MULTI_SAMPLER", "TEXTURE_ARRAY", "MULTI_ARRAY_SAMPLER"];

function batchModeName(value) {
	if (value == null || value === "") return "DIRECT";
	return /^[0-9]+$/.test(value) && BATCH_MODES[Number(value)] ? BATCH_MODES[Number(value)] : value;
}

function decodeSource(data, strings) {
	if (!Array.isArray(data) || data.length < 10) return null;
	const extended = data.length >= 12;
	const label = str(strings, data[0]) || "unknown";
	const type = str(strings, data[1]) || "unknown";
	const path = stringArray(data[5], strings);
	if (!path.length) path.push(label);
	return {
		label,
		type,
		shortType: str(strings, data[2]) || type,
		name: str(strings, data[3]),
		depth: num(data[4], -1),
		path,
		submissions: num(data[extended ? 8 : 6], 0),
		quads: num(data[extended ? 9 : 7], 0),
		vertices: num(data[extended ? 10 : 8], 0),
		indices: num(data[extended ? 11 : 9], 0)
	};
}

function decodeTexture(data, strings) {
	if (!Array.isArray(data) || data.length < 13) return null;
	return {
		label: str(strings, data[0]) || "texture",
		kind: str(strings, data[1]) || "texture",
		width: num(data[2], 0),
		height: num(data[3], 0),
		regionWidth: nullable(data[6]),
		regionHeight: nullable(data[7]),
		rotated: !!num(data[8], 0),
		scale: nullable(data[9]),
		renderTarget: !!num(data[10], 0),
		arrayFamilyId: str(strings, data[11]),
		layerCount: num(data[12], 0)
	};
}

function stringArray(values, strings) {
	if (!Array.isArray(values)) return [];
	return values.map((index) => str(strings, index)).filter((value) => value != null && value.length);
}

function str(strings, index) {
	const value = Number(index);
	if (!Number.isInteger(value) || value < 0 || value >= strings.length) return null;
	return strings[value] == null ? null : String(strings[value]);
}

function num(value, fallback) {
	const number = Number(value);
	return Number.isFinite(number) ? number : fallback;
}

function nullable(value) {
	const number = Number(value);
	return Number.isFinite(number) ? number : null;
}
