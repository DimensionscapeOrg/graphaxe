(function () {
	"use strict";

	const MAX_LOG_ENTRIES = 160;
	const MAX_VISIBLE_FRAME_POINTS = 180;
	const MAX_SESSION_FRAMES = 12000;
	const SESSION_EXPORT_VERSION = 1;
	const TRACE_POLL_INTERVAL_MS = 150;
	const STATUS_POLL_INTERVAL_MS = 250;
	const HEARTBEAT_INTERVAL_MS = 5000;
	const DATE_TIME_FORMATTER = createDateTimeFormatter();

	const state = {
		traceApi: resolveInitialTraceApi(),
		statusApi: resolveInitialStatusApi(),
		traceTimer: 0,
		statusTimer: 0,
		heartbeatTimer: 0,
		tracePollInFlight: false,
		nativeViewerId: null,
		nativeCursor: 0,
		captureMode: "idle",
		connectionText: "Idle",
		connectionKind: "offline",
		recordKeys: new Set(),
		sessions: [],
		sessionsById: new Map(),
		selectedSessionId: null,
		nextSessionOrdinal: 1,
		serverStatus: null,
		activeSessionIdByLiveKey: new Map(),
		lastSessionIdByLiveKey: new Map(),
		activeSessionIdByRuntime: new Map(),
		lastSessionIdByRuntime: new Map()
	};

	const chartState = {
		dragging: false,
		startFrame: null,
		endFrame: null,
		visibleFrames: []
	};

	const liveStatus = document.getElementById("live-status");
	const pauseButton = document.getElementById("pause-button");
	const resumeButton = document.getElementById("resume-button");
	const stopButton = document.getElementById("stop-button");
	const saveButton = document.getElementById("save-button");
	const loadButton = document.getElementById("load-button");
	const removeButton = document.getElementById("remove-button");
	const clearButton = document.getElementById("clear-button");
	const sessionFileInput = document.getElementById("session-file-input");
	const sessionTitle = document.getElementById("session-title");
	const sessionSubtitle = document.getElementById("session-subtitle");
	const sessionState = document.getElementById("session-state");
	const sessionSource = document.getElementById("session-source");
	const sessionRecords = document.getElementById("session-records");
	const sessionCount = document.getElementById("session-count");
	const sessionList = document.getElementById("session-list");
	const frameIndex = document.getElementById("frame-index");
	const frameDraws = document.getElementById("frame-draws");
	const graphicsProfile = document.getElementById("graphics-profile");
	const graphicsBackend = document.getElementById("graphics-backend");
	const batchModeMix = document.getElementById("batch-mode-mix");
	const batchBinds = document.getElementById("batch-binds");
	const frameWindowNote = document.getElementById("frame-window-note");
	const chartSessionNote = document.getElementById("chart-session-note");
	const chartBackButton = document.getElementById("chart-back-button");
	const chartForwardButton = document.getElementById("chart-forward-button");
	const chartJumpInput = document.getElementById("chart-jump-input");
	const chartJumpButton = document.getElementById("chart-jump-button");
	const chartLiveButton = document.getElementById("chart-live-button");
	const capabilitiesView = document.getElementById("capabilities-view");
	const frameView = document.getElementById("frame-view");
	const drawGroupSummary = document.getElementById("draw-group-summary");
	const drawGroupList = document.getElementById("draw-group-list");
	const selectedGroupTitle = document.getElementById("selected-group-title");
	const selectedGroupMeta = document.getElementById("selected-group-meta");
	const groupBoundaryList = document.getElementById("group-boundary-list");
	const groupTextureList = document.getElementById("group-texture-list");
	const groupSourceTree = document.getElementById("group-source-tree");
	const selectedGroupView = document.getElementById("selected-group-view");
	const logCount = document.getElementById("log-count");
	const recordLog = document.getElementById("record-log");
	const chartCanvas = document.getElementById("frame-chart");
	const chartContext = chartCanvas.getContext("2d");

	pauseButton.addEventListener("click", function () { pauseCapture(); });
	resumeButton.addEventListener("click", function () { resumeCapture(); });
	stopButton.addEventListener("click", function () { stopCapture(); });
	saveButton.addEventListener("click", function () { saveSelectedSession(); });
	loadButton.addEventListener("click", function () { sessionFileInput.click(); });
	removeButton.addEventListener("click", function () { removeSelectedSession(); });
	clearButton.addEventListener("click", function () { clearAllSessions(); });
	sessionFileInput.addEventListener("change", function (event) {
		const file = event.target.files && event.target.files[0];
		if (file) loadSessionFile(file);
		sessionFileInput.value = "";
	});
	sessionList.addEventListener("click", function (event) {
		const target = event.target && event.target.closest ? event.target.closest("[data-session-id]") : null;
		if (!target) return;
		selectSession(target.getAttribute("data-session-id"));
	});
	drawGroupList.addEventListener("click", function (event) {
		const target = event.target && event.target.closest ? event.target.closest("[data-draw-index]") : null;
		const session = getSelectedSession();
		if (!target || !session) return;
		const drawIndex = Number(target.getAttribute("data-draw-index"));
		const drawFrame = Number(target.getAttribute("data-frame"));
		if (!Number.isFinite(drawIndex)) return;
		if (Number.isFinite(drawFrame)) {
			lockFrameWindowToCurrentView(session);
			session.selectedFrameStart = drawFrame;
			session.selectedFrameEnd = drawFrame;
			updateSelectedFrameSnapshot(session);
		}
		session.selectedDrawFrame = Number.isFinite(drawFrame) ? drawFrame : null;
		session.selectedDrawIndex = drawIndex;
		render();
	});
	chartCanvas.addEventListener("mousedown", handleChartPointerDown);
	chartCanvas.addEventListener("mousemove", handleChartPointerMove);
	window.addEventListener("mouseup", handleChartPointerUp);
	chartCanvas.addEventListener("mouseleave", handleChartPointerLeave);
	chartCanvas.addEventListener("dblclick", function () {
		const session = getSelectedSession();
		if (!session) return;
		session.selectedFrameStart = null;
		session.selectedFrameEnd = null;
		session.selectedFrameSnapshot = null;
		session.selectedDrawFrame = null;
		session.selectedDrawIndex = null;
		followLatestFrames();
		render();
	});
	chartBackButton.addEventListener("click", function () { stepFrameWindow(-1); });
	chartForwardButton.addEventListener("click", function () { stepFrameWindow(1); });
	chartJumpButton.addEventListener("click", function () { jumpToFrame(); });
	chartJumpInput.addEventListener("keydown", function (event) {
		if (event.key === "Enter") {
			event.preventDefault();
			jumpToFrame();
		}
	});
	chartLiveButton.addEventListener("click", function () { followLatestFrames(); render(); });
	window.addEventListener("dragover", function (event) {
		event.preventDefault();
		document.body.classList.add("drop-target");
	});
	window.addEventListener("dragleave", function () { document.body.classList.remove("drop-target"); });
	window.addEventListener("drop", function (event) {
		event.preventDefault();
		document.body.classList.remove("drop-target");
		const file = event.dataTransfer && event.dataTransfer.files && event.dataTransfer.files[0];
		if (file) loadSessionFile(file);
	});

	render();
	if (state.traceApi) startWaitingForActiveSession();
	else setStatus("Idle", "offline");

	function startWaitingForActiveSession() {
		if (!state.traceApi) {
			setStatus("No live source available", "offline");
			render();
			return;
		}

		finalizeOpenLiveSessions("stopped");
		stopNativePolling();
		stopHeartbeat();
		state.nativeViewerId = null;
		state.nativeCursor = 0;
		state.captureMode = "ready";
		setStatus("Ready", "ready");
		startStatusPolling();
		pollNativeTrace(true);
		state.traceTimer = window.setInterval(function () { pollNativeTrace(false); }, TRACE_POLL_INTERVAL_MS);
		startHeartbeat();
		render();
	}

	function pauseCapture() {
		if (!state.traceTimer) return;
		stopNativePolling();
		state.captureMode = "paused";
		updateLiveSessionStatuses("paused");
		setStatus("Capture paused", "offline");
		render();
	}

	function resumeCapture() {
		if (!state.traceApi || state.traceTimer) return;
		const hasOpenLiveSession = getOpenLiveSessionIds().length > 0;
		state.captureMode = hasOpenLiveSession ? "active" : "ready";
		updateLiveSessionStatuses(hasOpenLiveSession ? "active" : "ready");
		setStatus(hasOpenLiveSession ? "Capturing session" : "Ready", hasOpenLiveSession ? "live" : "ready");
		startStatusPolling();
		pollNativeTrace(false);
		state.traceTimer = window.setInterval(function () { pollNativeTrace(false); }, TRACE_POLL_INTERVAL_MS);
		startHeartbeat();
		render();
	}

	function stopCapture() {
		finalizeOpenLiveSessions("stopped", Date.now());
		stopNativePolling();
		stopStatusPolling();
		stopHeartbeat();
		state.captureMode = "stopped";
		setStatus("Capture stopped", "offline");
		render();
	}

	function stopNativePolling() {
		if (state.traceTimer) {
			window.clearInterval(state.traceTimer);
			state.traceTimer = 0;
		}
		state.tracePollInFlight = false;
	}

	function startStatusPolling() {
		stopStatusPolling();
		if (!state.statusApi) return;
		refreshNativeStatus();
		state.statusTimer = window.setInterval(refreshNativeStatus, STATUS_POLL_INTERVAL_MS);
	}

	function stopStatusPolling() {
		if (state.statusTimer) {
			window.clearInterval(state.statusTimer);
			state.statusTimer = 0;
		}
	}

	function startHeartbeat() {
		stopHeartbeat();
		if (!state.traceApi) return;
		state.heartbeatTimer = window.setInterval(sendHeartbeat, HEARTBEAT_INTERVAL_MS);
	}

	function stopHeartbeat() {
		if (state.heartbeatTimer) {
			window.clearInterval(state.heartbeatTimer);
			state.heartbeatTimer = 0;
		}
	}

	function sendHeartbeat() {
		if (!state.traceApi || !state.nativeViewerId) return;
		const separator = state.traceApi.indexOf("?") >= 0 ? "&" : "?";
		const heartbeatUrl = state.traceApi.replace("/poll", "/heartbeat");
		const query = ["viewerId=" + encodeURIComponent(state.nativeViewerId), "t=" + Date.now()];
		fetch(heartbeatUrl + separator + query.join("&"), { cache: "no-store" }).then(function (response) {
			if (!response.ok) throw new Error("Profiler heartbeat failed");
			return response.json();
		}).then(function (payload) {
			if (payload && payload.viewerId) state.nativeViewerId = payload.viewerId;
		}).catch(function () {});
	}

	function refreshNativeStatus() {
		if (!state.statusApi) return;
		const separator = state.statusApi.indexOf("?") >= 0 ? "&" : "?";
		const query = ["t=" + Date.now()];
		if (state.nativeViewerId) query.push("viewerId=" + encodeURIComponent(state.nativeViewerId));
		fetch(state.statusApi + separator + query.join("&"), { cache: "no-store" }).then(function (response) {
			if (!response.ok) throw new Error("Profiler status failed");
			return response.json();
		}).then(function (payload) {
			if (!payload) return;
			state.serverStatus = payload;
			if (payload.viewerId) state.nativeViewerId = payload.viewerId;
			if (state.captureMode === "paused" || state.captureMode === "stopped") {
				render();
				return;
			}
			if (payload.sessionActive) {
				if (getOpenLiveSessionIds().length > 0) {
					state.captureMode = "active";
					setStatus("Capturing session", "live");
				} else {
					state.captureMode = "ready";
					setStatus("Ready", "ready");
				}
			} else {
				if (getOpenLiveSessionIds().length > 0) finalizeOpenLiveSessions("completed", Date.now());
				state.captureMode = "ready";
				setStatus("Ready", "ready");
			}
			render();
		}).catch(function () {
			state.serverStatus = null;
			if (state.captureMode !== "paused" && state.captureMode !== "stopped") {
				setStatus("Profiler connection unavailable", "offline");
			}
			render();
		});
	}

	function pollNativeTrace(fresh) {
		if (!state.traceApi || state.tracePollInFlight) return;
		state.tracePollInFlight = true;
		const separator = state.traceApi.indexOf("?") >= 0 ? "&" : "?";
		const query = ["cursor=" + encodeURIComponent(String(state.nativeCursor || 0)), "t=" + Date.now()];
		if (state.nativeViewerId) query.push("viewerId=" + encodeURIComponent(state.nativeViewerId));
		if (!state.nativeViewerId && fresh) query.push("fresh=1");
		const previousCursor = state.nativeCursor;

		fetch(state.traceApi + separator + query.join("&"), { cache: "no-store" }).then(function (response) {
			if (!response.ok) throw new Error("Profiler server returned " + response.status);
			return response.json();
		}).then(function (payload) {
			if (!payload) return;
			state.serverStatus = payload;
			if (payload.viewerId) state.nativeViewerId = payload.viewerId;
			if (typeof payload.cursor === "number") state.nativeCursor = payload.cursor;
			if (payload.data) ingestNdjsonText(payload.data, "live", payload.sessionKey || null);
			if (!payload.sessionActive && getOpenLiveSessionIds().length > 0) {
				finalizeOpenLiveSessions("completed", Date.now());
			}

			if (state.captureMode !== "paused" && state.captureMode !== "stopped") {
				const hasOpenSession = getOpenLiveSessionIds().length > 0;
				if (hasOpenSession) {
					state.captureMode = "active";
					setStatus("Capturing session", "live");
				} else {
					state.captureMode = "ready";
					setStatus("Ready", "ready");
				}
			}

			render();
			const shouldDrain = !!(payload.data && payload.data.length) && typeof payload.cursor === "number" && payload.cursor > previousCursor && state.captureMode !== "paused" && state.captureMode !== "stopped";
			state.tracePollInFlight = false;
			if (shouldDrain) window.setTimeout(function () { pollNativeTrace(false); }, 0);
		}).catch(function () {
			state.tracePollInFlight = false;
			if (state.captureMode !== "paused" && state.captureMode !== "stopped") {
				setStatus("Profiler connection unavailable", "offline");
			}
			render();
		});
	}

	function ingestNdjsonText(text, sourceType, liveSessionKey) {
		const lines = String(text || "").split(/\r?\n/);
		for (let index = 0; index < lines.length; index += 1) {
			const trimmed = lines[index].trim();
			if (!trimmed) continue;
			try {
				ingestRecord(JSON.parse(trimmed), sourceType || "loaded", liveSessionKey || null);
			} catch (_error) {}
		}
		render();
	}

	function ingestRecord(record, sourceType, liveSessionKey) {
		if (!record || typeof record !== "object") return;
		const recordKey = buildRecordKey(record, sourceType, liveSessionKey);
		if (state.recordKeys.has(recordKey)) return;
		state.recordKeys.add(recordKey);

		const session = resolveSessionForRecord(record, sourceType, liveSessionKey || null);
		if (!session) return;

		session.records += 1;
		if (record.tsUs != null) {
			session.lastRecordTsUs = record.tsUs;
			if (session.startedTsUs == null) session.startedTsUs = record.tsUs;
		}

		const stream = record.stream || "unknown";
		const kind = record.kind || "record";
		if (stream === "render" && kind === "frame") {
			record.payload = normalizeFramePayload(record.payload || {});
		}
		appendSessionLog(session, stream, kind, record.payload || {});

		if (stream === "runtime" && kind === "session_start") {
			session.status = "active";
			if (record.payload && Number.isFinite(Number(record.payload.startedAtMs))) {
				session.startedAtMs = Number(record.payload.startedAtMs);
			}
			session.startedTsUs = record.tsUs != null ? record.tsUs : session.startedTsUs;
			return;
		}

		if (stream === "runtime" && kind === "session_end") {
			if (record.payload && Number.isFinite(Number(record.payload.endedAtMs))) {
				session.endedAtMs = Number(record.payload.endedAtMs);
			}
			session.endedTsUs = record.tsUs != null ? record.tsUs : session.lastRecordTsUs;
			if (session.status !== "stopped") session.status = "completed";
			if (session.liveSessionKey) state.activeSessionIdByLiveKey.delete(session.liveSessionKey);
			if (session.runtimeId) state.activeSessionIdByRuntime.delete(session.runtimeId);
			if (!getOpenLiveSessionIds().length && state.captureMode === "active") {
				state.captureMode = "ready";
				setStatus("Ready", "ready");
			}
			return;
		}

		if (stream === "runtime" && kind === "capabilities") {
			session.capabilities = record.payload || {};
			return;
		}

		if (stream === "render" && kind === "frame") {
			session.latestFrame = record;
			const payload = record.payload || {};
			session.frames.push({
				frame: record.frame,
				tsUs: record.tsUs != null ? record.tsUs : null,
				detailed: !!(payload.batchGroups && payload.batchGroups.length),
				payload: payload
			});
			if (session.frames.length > MAX_SESSION_FRAMES) session.frames.splice(0, session.frames.length - MAX_SESSION_FRAMES);
			if (payload.batchGroups && payload.batchGroups.length) session.latestDetailedFrame = record;
			clampSelectedFrames(session);
		}
	}

	function normalizeFramePayload(payload) {
		if (!payload || typeof payload !== "object") return {};
		if (!Array.isArray(payload.batchGroups) || !payload.batchGroups.length) {
			payload.batchGroups = inflateCompressedBatchGroups(payload.batchGroupsCompressed);
		}
		if (Array.isArray(payload.batchGroups) && payload.batchGroups.length) {
			payload.batchGroups = payload.batchGroups.map(normalizeBatchGroup);
		}
		if (!Array.isArray(payload.batchGroups)) payload.batchGroups = [];
		return payload;
	}

	function normalizeBatchGroup(group) {
		if (!group || typeof group !== "object") return group;
		if (!Array.isArray(group.textureItems) || !group.textureItems.length) {
			group.textureItems = Array.isArray(group.textures) ? group.textures.map(function (label) { return createFallbackTextureItem(label); }) : [];
		}
		group.textureSlotCount = numberOrDefault(group.textureSlotCount, group.textureItems.length);
		group.textureSlotCapacity = numberOrDefault(group.textureSlotCapacity, group.textureSlotCount);
		if (Array.isArray(group.sourceItems) && group.sourceItems.length) {
			group.sourceItems = group.sourceItems.map(normalizeSourceItem);
		}
		group.sourceCount = numberOrDefault(group.sourceCount, Array.isArray(group.sourceItems) ? group.sourceItems.length : 0);
		return group;
	}

	function normalizeSourceItem(item) {
		if (!item || typeof item !== "object") return item;
		if (!Array.isArray(item.path) || !item.path.length) item.path = [item.label || "unknown"];
		if (!Array.isArray(item.pathKeys) || !item.pathKeys.length) item.pathKeys = item.path.slice();
		if (!Array.isArray(item.pathTypes) || !item.pathTypes.length) item.pathTypes = item.path.map(function () { return item.shortType || item.type || "Object"; });
		if (!item.pathText) item.pathText = item.path.join(" / ");
		if (!item.key) item.key = item.pathText + "|" + (item.type || "unknown") + "|" + numberOrDefault(item.depth, -1);
		return item;
	}

	function inflateCompressedBatchGroups(compressed) {
		if (!compressed || typeof compressed !== "object") return [];
		const strings = Array.isArray(compressed.s) ? compressed.s : [];
		const groups = Array.isArray(compressed.g) ? compressed.g : [];
		const inflated = [];
		for (let index = 0; index < groups.length; index += 1) {
			const group = inflateCompressedBatchGroup(groups[index], strings);
			if (group) inflated.push(group);
		}
		return inflated;
	}

	function inflateCompressedBatchGroup(groupData, strings) {
		if (!Array.isArray(groupData) || groupData.length < 12) return null;
		const usesExtendedBatchTuple = groupData.length >= 16;
		const textureSlotCountIndex = usesExtendedBatchTuple ? 9 : -1;
		const textureSlotCapacityIndex = usesExtendedBatchTuple ? 10 : -1;
		const splitReasonIndex = usesExtendedBatchTuple ? 11 : -1;
		const texturesIndex = usesExtendedBatchTuple ? 12 : 9;
		const detailIndex = usesExtendedBatchTuple ? 13 : 10;
		const sourcesIndex = usesExtendedBatchTuple ? 14 : 11;
		const textureItemsIndex = usesExtendedBatchTuple ? 15 : 12;
		const sourceItems = [];
		const encodedSources = Array.isArray(groupData[sourcesIndex]) ? groupData[sourcesIndex] : [];
		for (let index = 0; index < encodedSources.length; index += 1) {
			const sourceItem = inflateCompressedBatchSource(encodedSources[index], strings);
			if (sourceItem) sourceItems.push(sourceItem);
		}
		const textureItems = [];
		const encodedTextureItems = Array.isArray(groupData[textureItemsIndex]) ? groupData[textureItemsIndex] : [];
		for (let index = 0; index < encodedTextureItems.length; index += 1) {
			const textureItem = inflateCompressedTextureItem(encodedTextureItems[index], strings);
			if (textureItem) textureItems.push(textureItem);
		}
		const textures = inflateCompressedStringArray(groupData[texturesIndex], strings);
		return {
			drawIndex: numberOrDefault(groupData[0], 0),
			kind: resolveCompressedString(strings, groupData[1]) || "unknown",
			batchMode: resolveCompressedString(strings, groupData[2]) || "DIRECT",
			blendMode: resolveCompressedString(strings, groupData[3]) || "UNKNOWN",
			quadCount: numberOrDefault(groupData[4], 0),
			vertexCount: numberOrDefault(groupData[5], 0),
			indexCount: numberOrDefault(groupData[6], 0),
			projected: !!numberOrDefault(groupData[7], 0),
			material: resolveCompressedString(strings, groupData[8]) || "none",
			textureSlotCount: usesExtendedBatchTuple ? numberOrDefault(groupData[textureSlotCountIndex], textures.length) : textures.length,
			textureSlotCapacity: usesExtendedBatchTuple ? numberOrDefault(groupData[textureSlotCapacityIndex], textures.length) : textures.length,
			splitReason: usesExtendedBatchTuple ? resolveCompressedString(strings, groupData[splitReasonIndex]) : null,
			textures: textures,
			textureItems: textureItems.length ? textureItems : textures.map(function (label) { return createFallbackTextureItem(label); }),
			detail: resolveCompressedString(strings, groupData[detailIndex]),
			sourceCount: sourceItems.length,
			sourceItems: sourceItems
		};
	}

	function inflateCompressedBatchSource(sourceData, strings) {
		if (!Array.isArray(sourceData) || sourceData.length < 10) return null;
		const label = resolveCompressedString(strings, sourceData[0]) || "unknown";
		const type = resolveCompressedString(strings, sourceData[1]) || "unknown";
		const shortType = resolveCompressedString(strings, sourceData[2]) || type;
		const name = resolveCompressedString(strings, sourceData[3]);
		const depth = numberOrDefault(sourceData[4], -1);
		const path = inflateCompressedStringArray(sourceData[5], strings);
		const pathKeys = inflateCompressedStringArray(sourceData.length >= 12 ? sourceData[6] : null, strings);
		const pathTypes = inflateCompressedStringArray(sourceData.length >= 12 ? sourceData[7] : null, strings);
		const submissionsIndex = sourceData.length >= 12 ? 8 : 6;
		const quadsIndex = sourceData.length >= 12 ? 9 : 7;
		const verticesIndex = sourceData.length >= 12 ? 10 : 8;
		const indicesIndex = sourceData.length >= 12 ? 11 : 9;
		if (!path.length) path.push(label);
		const pathText = path.join(" / ");
		return {
			key: pathText + "|" + type + "|" + depth,
			label: label,
			type: type,
			shortType: shortType,
			name: name,
			depth: depth,
			path: path,
			pathKeys: pathKeys.length ? pathKeys : path.slice(),
			pathTypes: pathTypes.length ? pathTypes : path.map(function () { return shortType; }),
			pathText: pathText,
			submissions: numberOrDefault(sourceData[submissionsIndex], 0),
			quads: numberOrDefault(sourceData[quadsIndex], 0),
			vertices: numberOrDefault(sourceData[verticesIndex], 0),
			indices: numberOrDefault(sourceData[indicesIndex], 0)
		};
	}

	function inflateCompressedTextureItem(textureData, strings) {
		if (!Array.isArray(textureData) || textureData.length < 13) return null;
		return {
			label: resolveCompressedString(strings, textureData[0]) || "texture",
			kind: resolveCompressedString(strings, textureData[1]) || "texture",
			width: numberOrDefault(textureData[2], 0),
			height: numberOrDefault(textureData[3], 0),
			regionX: nullableNumber(textureData[4]),
			regionY: nullableNumber(textureData[5]),
			regionWidth: nullableNumber(textureData[6]),
			regionHeight: nullableNumber(textureData[7]),
			rotated: !!numberOrDefault(textureData[8], 0),
			scale: nullableNumber(textureData[9]),
			renderTarget: !!numberOrDefault(textureData[10], 0),
			arrayFamilyId: resolveCompressedString(strings, textureData[11]),
			layerCount: numberOrDefault(textureData[12], 0)
		};
	}

	function inflateCompressedStringArray(values, strings) {
		if (!Array.isArray(values)) return [];
		const result = [];
		for (let index = 0; index < values.length; index += 1) {
			const value = resolveCompressedString(strings, values[index]);
			if (value != null && value.length) result.push(value);
		}
		return result;
	}

	function resolveCompressedString(strings, index) {
		const numericIndex = Number(index);
		if (!Number.isInteger(numericIndex) || numericIndex < 0 || numericIndex >= strings.length) return null;
		const value = strings[numericIndex];
		return value == null ? null : String(value);
	}

	function numberOrDefault(value, fallback) {
		const numericValue = Number(value);
		return Number.isFinite(numericValue) ? numericValue : fallback;
	}

	function nullableNumber(value) {
		const numericValue = Number(value);
		return Number.isFinite(numericValue) ? numericValue : null;
	}

	function createFallbackTextureItem(label) {
		return {
			label: label || "texture",
			kind: "texture",
			width: 0,
			height: 0,
			regionX: null,
			regionY: null,
			regionWidth: null,
			regionHeight: null,
			rotated: false,
			scale: null,
			renderTarget: false,
			arrayFamilyId: null,
			layerCount: 0
		};
	}

	function resolveSessionForRecord(record, sourceType, liveSessionKey) {
		const runtimeId = normalizeRuntimeId(record.runtimeId);
		const stream = record.stream || "unknown";
		const kind = record.kind || "record";

		if (stream === "runtime" && kind === "session_start") {
			const session = createSession({
				liveSessionKey: sourceType === "live" ? liveSessionKey : null,
				runtimeId: runtimeId,
				sourceType: sourceType === "live" ? "live" : "loaded",
				status: sourceType === "live" ? "active" : "loaded"
			});
			if (sourceType === "live" && liveSessionKey) {
				state.activeSessionIdByLiveKey.set(liveSessionKey, session.id);
				state.lastSessionIdByLiveKey.set(liveSessionKey, session.id);
			}
			if (runtimeId) {
				state.activeSessionIdByRuntime.set(runtimeId, session.id);
				state.lastSessionIdByRuntime.set(runtimeId, session.id);
			}
			if (session.sourceType === "live") {
				state.selectedSessionId = session.id;
			} else if (!state.selectedSessionId) {
				state.selectedSessionId = session.id;
			}
			return session;
		}

		let sessionId = null;
		if (sourceType === "live" && liveSessionKey) {
			sessionId = state.activeSessionIdByLiveKey.get(liveSessionKey) || state.lastSessionIdByLiveKey.get(liveSessionKey) || null;
		}
		if (runtimeId) {
			sessionId = sessionId || state.activeSessionIdByRuntime.get(runtimeId) || state.lastSessionIdByRuntime.get(runtimeId) || null;
		}
		let session = sessionId ? state.sessionsById.get(sessionId) : null;
		if (!session) {
			if (sourceType === "live") return null;
			session = createSession({
				liveSessionKey: sourceType === "live" ? liveSessionKey : null,
				runtimeId: runtimeId,
				sourceType: sourceType === "live" ? "live" : "loaded",
				status: sourceType === "live" ? "active" : "loaded"
			});
			if (sourceType === "live" && liveSessionKey) state.lastSessionIdByLiveKey.set(liveSessionKey, session.id);
			if (runtimeId) state.lastSessionIdByRuntime.set(runtimeId, session.id);
			if (!state.selectedSessionId) state.selectedSessionId = session.id;
		}
		return session;
	}

	function createSession(options) {
		const ordinal = state.nextSessionOrdinal++;
		const session = {
			id: "session-" + ordinal + "-" + Date.now(),
			ordinal: ordinal,
			title: "Session " + ordinal,
			liveSessionKey: options && options.liveSessionKey ? options.liveSessionKey : null,
			runtimeId: options && options.runtimeId ? options.runtimeId : null,
			sourceType: options && options.sourceType ? options.sourceType : "loaded",
			status: options && options.status ? options.status : "loaded",
			createdAtMs: Date.now(),
			records: 0,
			capabilities: null,
			latestFrame: null,
			latestDetailedFrame: null,
			logEntries: [],
			frames: [],
			startedAtMs: null,
			endedAtMs: null,
			startedTsUs: null,
			endedTsUs: null,
			lastRecordTsUs: null,
			autoFollowFrames: true,
			frameWindowStartFrame: null,
			selectedFrameStart: null,
			selectedFrameEnd: null,
			selectedFrameSnapshot: null,
			selectedDrawFrame: null,
			selectedDrawIndex: null
		};
		state.sessions.push(session);
		state.sessionsById.set(session.id, session);
		return session;
	}

	function selectSession(sessionId) {
		if (!sessionId || !state.sessionsById.has(sessionId)) return;
		state.selectedSessionId = sessionId;
		render();
	}

	function removeSelectedSession() {
		const session = getSelectedSession();
		if (!session) return;
		removeSessionById(session.id);
		render();
	}

	function removeSessionById(sessionId) {
		const session = sessionId ? state.sessionsById.get(sessionId) : null;
		if (!session) return;
		state.sessions = state.sessions.filter(function (entry) { return entry.id !== sessionId; });
		state.sessionsById.delete(sessionId);
		if (session.runtimeId) {
			if (state.activeSessionIdByRuntime.get(session.runtimeId) === sessionId) state.activeSessionIdByRuntime.delete(session.runtimeId);
			if (state.lastSessionIdByRuntime.get(session.runtimeId) === sessionId) state.lastSessionIdByRuntime.delete(session.runtimeId);
		}
		if (session.liveSessionKey) {
			if (state.activeSessionIdByLiveKey.get(session.liveSessionKey) === sessionId) state.activeSessionIdByLiveKey.delete(session.liveSessionKey);
			if (state.lastSessionIdByLiveKey.get(session.liveSessionKey) === sessionId) state.lastSessionIdByLiveKey.delete(session.liveSessionKey);
		}
		if (state.selectedSessionId === sessionId) {
			state.selectedSessionId = state.sessions.length ? state.sessions[state.sessions.length - 1].id : null;
		}
	}

	function clearAllSessions() {
		stopNativePolling();
		state.recordKeys.clear();
		state.sessions.length = 0;
		state.sessionsById.clear();
		state.selectedSessionId = null;
		state.nextSessionOrdinal = 1;
		state.activeSessionIdByLiveKey.clear();
		state.lastSessionIdByLiveKey.clear();
		state.activeSessionIdByRuntime.clear();
		state.lastSessionIdByRuntime.clear();
		state.nativeViewerId = null;
		state.nativeCursor = 0;
		state.captureMode = "idle";
		if (state.traceApi) startWaitingForActiveSession();
		else {
			setStatus("Idle", "offline");
			render();
		}
	}

	function saveSelectedSession() {
		const session = getSelectedSession();
		if (!session) return;

		const payload = {
			format: "gx-profiler-session",
			version: SESSION_EXPORT_VERSION,
			exportedAtMs: Date.now(),
			sessions: [serializeSession(session)]
		};
		const blob = new Blob([JSON.stringify(payload, null, 2)], { type: "application/json" });
		const href = URL.createObjectURL(blob);
		const anchor = document.createElement("a");
		anchor.href = href;
		anchor.download = buildSessionFileName(session);
		document.body.appendChild(anchor);
		anchor.click();
		document.body.removeChild(anchor);
		URL.revokeObjectURL(href);
	}

	function buildSessionFileName(session) {
		const label = (session && session.title ? session.title : "session").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "");
		return (label || "session") + ".gxprof.json";
	}

	function loadSessionFile(file) {
		const reader = new FileReader();
		reader.onload = function () {
			const text = String(reader.result || "");
			if (!text.trim()) return;
			try {
				const json = JSON.parse(text);
				if (json && json.format === "gx-profiler-session" && Array.isArray(json.sessions)) {
					importSavedSessions(json.sessions);
					return;
				}
				if (Array.isArray(json)) {
					importSavedSessions(json);
					return;
				}
			} catch (_error) {}

			importNdjsonSessions(text);
		};
		reader.readAsText(file);
	}

	function importSavedSessions(snapshots) {
		for (let index = 0; index < snapshots.length; index += 1) {
			const snapshot = snapshots[index];
			if (!snapshot || typeof snapshot !== "object") continue;
			const session = createSession({
				runtimeId: snapshot.runtimeId || null,
				sourceType: "loaded",
				status: snapshot.status || "loaded"
			});
			hydrateSessionSnapshot(session, snapshot);
		}
		if (!state.selectedSessionId && state.sessions.length) state.selectedSessionId = state.sessions[state.sessions.length - 1].id;
		render();
	}

	function importNdjsonSessions(text) {
		stopNativePolling();
		ingestNdjsonText(text, "loaded");
		if (!state.selectedSessionId && state.sessions.length) state.selectedSessionId = state.sessions[state.sessions.length - 1].id;
		render();
	}

	function hydrateSessionSnapshot(session, snapshot) {
		session.title = snapshot.title || session.title;
		session.liveSessionKey = snapshot.liveSessionKey || session.liveSessionKey;
		session.sourceType = snapshot.sourceType || "loaded";
		session.status = snapshot.status || "loaded";
		session.createdAtMs = snapshot.createdAtMs != null ? snapshot.createdAtMs : session.createdAtMs;
		session.records = Number(snapshot.records || 0);
		session.capabilities = snapshot.capabilities || null;
		session.latestFrame = normalizeSavedFrameRecord(snapshot.latestFrame || null);
		session.latestDetailedFrame = normalizeSavedFrameRecord(snapshot.latestDetailedFrame || null);
		session.logEntries = Array.isArray(snapshot.logEntries) ? snapshot.logEntries.slice(0, MAX_LOG_ENTRIES) : [];
		session.frames = Array.isArray(snapshot.frames) ? snapshot.frames.slice(-MAX_SESSION_FRAMES).map(normalizeSavedFrameEntry) : [];
		session.startedAtMs = snapshot.startedAtMs != null ? snapshot.startedAtMs : null;
		session.endedAtMs = snapshot.endedAtMs != null ? snapshot.endedAtMs : null;
		session.startedTsUs = snapshot.startedTsUs != null ? snapshot.startedTsUs : null;
		session.endedTsUs = snapshot.endedTsUs != null ? snapshot.endedTsUs : null;
		session.lastRecordTsUs = snapshot.lastRecordTsUs != null ? snapshot.lastRecordTsUs : null;
		session.autoFollowFrames = snapshot.autoFollowFrames !== false;
		session.frameWindowStartFrame = snapshot.frameWindowStartFrame != null ? snapshot.frameWindowStartFrame : null;
		session.selectedFrameStart = snapshot.selectedFrameStart != null ? snapshot.selectedFrameStart : null;
		session.selectedFrameEnd = snapshot.selectedFrameEnd != null ? snapshot.selectedFrameEnd : null;
		session.selectedFrameSnapshot = Array.isArray(snapshot.selectedFrameSnapshot) ? snapshot.selectedFrameSnapshot.map(normalizeSavedFrameEntry) : null;
		session.selectedDrawFrame = snapshot.selectedDrawFrame != null ? snapshot.selectedDrawFrame : null;
		session.selectedDrawIndex = snapshot.selectedDrawIndex != null ? snapshot.selectedDrawIndex : null;
		session.pending = false;
		clampSelectedFrames(session);
	}

	function normalizeSavedFrameRecord(record) {
		if (!record || typeof record !== "object") return null;
		record.payload = normalizeFramePayload(record.payload || {});
		return record;
	}

	function normalizeSavedFrameEntry(entry) {
		if (!entry || typeof entry !== "object") return entry;
		entry.payload = normalizeFramePayload(entry.payload || {});
		entry.detailed = !!(entry.payload && Array.isArray(entry.payload.batchGroups) && entry.payload.batchGroups.length);
		return entry;
	}

	function serializeSession(session) {
		return {
			title: session.title,
			liveSessionKey: session.liveSessionKey,
			runtimeId: session.runtimeId,
			sourceType: session.sourceType,
			status: session.status,
			createdAtMs: session.createdAtMs,
			records: session.records,
			capabilities: session.capabilities,
			latestFrame: session.latestFrame,
			latestDetailedFrame: session.latestDetailedFrame,
			logEntries: session.logEntries,
			frames: session.frames,
			startedAtMs: session.startedAtMs,
			endedAtMs: session.endedAtMs,
			startedTsUs: session.startedTsUs,
			endedTsUs: session.endedTsUs,
			lastRecordTsUs: session.lastRecordTsUs,
			autoFollowFrames: session.autoFollowFrames,
			frameWindowStartFrame: session.frameWindowStartFrame,
			selectedFrameStart: session.selectedFrameStart,
			selectedFrameEnd: session.selectedFrameEnd,
			selectedFrameSnapshot: session.selectedFrameSnapshot,
			selectedDrawFrame: session.selectedDrawFrame,
			selectedDrawIndex: session.selectedDrawIndex
		};
	}

	function finalizeOpenLiveSessions(status, endedAtMs) {
		const openIds = getOpenLiveSessionIds();
		for (let index = 0; index < openIds.length; index += 1) {
			const session = state.sessionsById.get(openIds[index]);
			if (!session) continue;
			if (session.status !== "completed") session.status = status || "stopped";
			if (session.endedAtMs == null && endedAtMs != null) session.endedAtMs = endedAtMs;
			if (session.endedTsUs == null) session.endedTsUs = session.lastRecordTsUs;
		}
		state.activeSessionIdByLiveKey.clear();
		state.activeSessionIdByRuntime.clear();
	}

	function updateLiveSessionStatuses(status) {
		const openIds = getOpenLiveSessionIds();
		for (let index = 0; index < openIds.length; index += 1) {
			const session = state.sessionsById.get(openIds[index]);
			if (!session) continue;
			session.status = status === "ready" ? "active" : status;
		}
	}

	function getOpenLiveSessionIds() {
		const ids = [];
		state.activeSessionIdByLiveKey.forEach(function (sessionId) {
			if (ids.indexOf(sessionId) < 0) ids.push(sessionId);
		});
		state.activeSessionIdByRuntime.forEach(function (sessionId) {
			if (ids.indexOf(sessionId) < 0) ids.push(sessionId);
		});
		return ids;
	}

	function appendSessionLog(session, stream, kind, payload) {
		const summaryPayload = stream === "render" && kind === "frame"
			? {
				drawCalls: payload && payload.drawCalls != null ? payload.drawCalls : 0,
				quads: payload && payload.quads != null ? payload.quads : 0,
				textureUploads: payload && payload.textureUploads != null ? payload.textureUploads : 0,
				capturedDrawGroups: payload && Array.isArray(payload.batchGroups) ? payload.batchGroups.length : 0
			}
			: payload;
		session.logEntries.push({ stream: stream, kind: kind, payload: summaryPayload });
		if (session.logEntries.length > MAX_LOG_ENTRIES) session.logEntries.splice(0, session.logEntries.length - MAX_LOG_ENTRIES);
	}

	function getSelectedSession() {
		if (state.selectedSessionId && state.sessionsById.has(state.selectedSessionId)) return state.sessionsById.get(state.selectedSessionId);
		return state.sessions.length ? state.sessions[state.sessions.length - 1] : null;
	}

	function getVisibleFrameEntries(session) {
		if (!session || !Array.isArray(session.frames) || !session.frames.length) return [];
		if (session.autoFollowFrames !== false) {
			return session.frames.slice(-MAX_VISIBLE_FRAME_POINTS);
		}
		const minFrame = Number(session.frames[0].frame);
		const maxFrame = Number(session.frames[session.frames.length - 1].frame);
		let startFrame = session.frameWindowStartFrame != null ? Number(session.frameWindowStartFrame) : maxFrame - MAX_VISIBLE_FRAME_POINTS + 1;
		if (!Number.isFinite(startFrame)) startFrame = maxFrame - MAX_VISIBLE_FRAME_POINTS + 1;
		const maxStart = Math.max(minFrame, maxFrame - MAX_VISIBLE_FRAME_POINTS + 1);
		if (startFrame < minFrame) startFrame = minFrame;
		if (startFrame > maxStart) startFrame = maxStart;
		session.frameWindowStartFrame = startFrame;
		const endFrame = startFrame + MAX_VISIBLE_FRAME_POINTS - 1;
		return session.frames.filter(function (entry) {
			const frameNumber = Number(entry.frame);
			return Number.isFinite(frameNumber) && frameNumber >= startFrame && frameNumber <= endFrame;
		});
	}

	function resolveFrameWindowStart(session, preferredStartFrame) {
		if (!session || !Array.isArray(session.frames) || !session.frames.length) return null;
		const minFrame = Number(session.frames[0].frame);
		const maxFrame = Number(session.frames[session.frames.length - 1].frame);
		let startFrame = Number(preferredStartFrame);
		if (!Number.isFinite(startFrame)) startFrame = maxFrame - MAX_VISIBLE_FRAME_POINTS + 1;
		const maxStart = Math.max(minFrame, maxFrame - MAX_VISIBLE_FRAME_POINTS + 1);
		if (startFrame < minFrame) startFrame = minFrame;
		if (startFrame > maxStart) startFrame = maxStart;
		return startFrame;
	}

	function lockFrameWindowAroundFrame(session, focusFrame) {
		if (!session || !Array.isArray(session.frames) || !session.frames.length) return;
		const numericFrame = Number(focusFrame);
		const anchorFrame = Number.isFinite(numericFrame) ? numericFrame : Number(session.frames[session.frames.length - 1].frame);
		const centeredStart = anchorFrame - Math.floor(MAX_VISIBLE_FRAME_POINTS * 0.5);
		session.autoFollowFrames = false;
		session.frameWindowStartFrame = resolveFrameWindowStart(session, centeredStart);
	}

	function getVisibleFrameRange(session) {
		const visibleFrames = getVisibleFrameEntries(session);
		if (!visibleFrames.length) return null;
		return {
			startFrame: Number(visibleFrames[0].frame),
			endFrame: Number(visibleFrames[visibleFrames.length - 1].frame)
		};
	}

	function clampSelectedFrames(session) {
		if (!session || !Array.isArray(session.frames) || !session.frames.length) {
			if (session) {
				if (!session.selectedFrameSnapshot) {
					session.selectedFrameStart = null;
					session.selectedFrameEnd = null;
				}
			}
			return;
		}
		if (session.selectedFrameSnapshot && session.selectedFrameSnapshot.length) return;
		const frameNumbers = session.frames.map(function (entry) { return Number(entry.frame); }).filter(Number.isFinite);
		if (!frameNumbers.length) {
			session.selectedFrameStart = null;
			session.selectedFrameEnd = null;
			return;
		}
		const minFrame = frameNumbers[0];
		const maxFrame = frameNumbers[frameNumbers.length - 1];
		if (session.selectedFrameStart != null && session.selectedFrameStart < minFrame) session.selectedFrameStart = minFrame;
		if (session.selectedFrameStart != null && session.selectedFrameStart > maxFrame) session.selectedFrameStart = maxFrame;
		if (session.selectedFrameEnd != null && session.selectedFrameEnd < minFrame) session.selectedFrameEnd = minFrame;
		if (session.selectedFrameEnd != null && session.selectedFrameEnd > maxFrame) session.selectedFrameEnd = maxFrame;
	}

	function lockFrameWindowToCurrentView(session) {
		if (!session) return;
		const visibleRange = getVisibleFrameRange(session);
		if (visibleRange) {
			session.autoFollowFrames = false;
			session.frameWindowStartFrame = resolveFrameWindowStart(session, visibleRange.startFrame);
			return;
		}
		lockFrameWindowAroundFrame(session, null);
	}

	function followLatestFrames() {
		const session = getSelectedSession();
		if (!session) return;
		session.autoFollowFrames = true;
		session.frameWindowStartFrame = null;
		session.selectedFrameStart = null;
		session.selectedFrameEnd = null;
		session.selectedFrameSnapshot = null;
		session.selectedDrawFrame = null;
		session.selectedDrawIndex = null;
	}

	function stepFrameWindow(direction) {
		const session = getSelectedSession();
		if (!session || !Array.isArray(session.frames) || !session.frames.length) return;
		const visibleRange = getVisibleFrameRange(session);
		if (!visibleRange) return;
		const minFrame = Number(session.frames[0].frame);
		const maxFrame = Number(session.frames[session.frames.length - 1].frame);
		const step = Math.max(1, Math.floor(MAX_VISIBLE_FRAME_POINTS * 0.5));
		let nextStart = visibleRange.startFrame + (direction < 0 ? -step : step);
		const maxStart = Math.max(minFrame, maxFrame - MAX_VISIBLE_FRAME_POINTS + 1);
		if (nextStart < minFrame) nextStart = minFrame;
		if (nextStart > maxStart) nextStart = maxStart;
		session.autoFollowFrames = false;
		session.frameWindowStartFrame = resolveFrameWindowStart(session, nextStart);
		render();
	}

	function jumpToFrame() {
		const session = getSelectedSession();
		if (!session || !Array.isArray(session.frames) || !session.frames.length) return;
		const requestedFrame = Number(chartJumpInput.value);
		if (!Number.isFinite(requestedFrame)) return;
		let targetEntry = null;
		for (let index = 0; index < session.frames.length; index += 1) {
			const entry = session.frames[index];
			if (Number(entry.frame) === requestedFrame) {
				targetEntry = entry;
				break;
			}
		}
		if (!targetEntry) {
			targetEntry = session.frames.reduce(function (closest, entry) {
				if (!closest) return entry;
				return Math.abs(Number(entry.frame) - requestedFrame) < Math.abs(Number(closest.frame) - requestedFrame) ? entry : closest;
			}, null);
		}
		if (!targetEntry) return;
		lockFrameWindowAroundFrame(session, targetEntry.frame);
		session.selectedFrameStart = targetEntry.frame;
		session.selectedFrameEnd = targetEntry.frame;
		updateSelectedFrameSnapshot(session);
		session.selectedDrawFrame = null;
		session.selectedDrawIndex = null;
		chartJumpInput.value = String(targetEntry.frame);
		render();
	}

	function getSelectedFrameEntries(session) {
		if (!session) return [];
		if (Array.isArray(session.selectedFrameSnapshot) && session.selectedFrameSnapshot.length && session.selectedDrawFrame != null) {
			return session.selectedFrameSnapshot;
		}
		if ((!Array.isArray(session.frames) || !session.frames.length) && Array.isArray(session.selectedFrameSnapshot)) return session.selectedFrameSnapshot;
		if (!Array.isArray(session.frames) || !session.frames.length) return [];
		const startFrame = session.selectedFrameStart;
		const endFrame = session.selectedFrameEnd;
		if (startFrame == null || endFrame == null) return [session.frames[session.frames.length - 1]];
		const minFrame = Math.min(startFrame, endFrame);
		const maxFrame = Math.max(startFrame, endFrame);
		const entries = session.frames.filter(function (entry) {
			const frameNumber = Number(entry.frame);
			return Number.isFinite(frameNumber) && frameNumber >= minFrame && frameNumber <= maxFrame;
		});
		if (entries.length) return entries;
		return Array.isArray(session.selectedFrameSnapshot) ? session.selectedFrameSnapshot : [];
	}

	function updateSelectedFrameSnapshot(session) {
		if (!session) return;
		const startFrame = session.selectedFrameStart;
		const endFrame = session.selectedFrameEnd;
		if (startFrame == null || endFrame == null) {
			session.selectedFrameSnapshot = null;
			return;
		}
		const minFrame = Math.min(startFrame, endFrame);
		const maxFrame = Math.max(startFrame, endFrame);
		const entries = session.frames.filter(function (entry) {
			const frameNumber = Number(entry.frame);
			return Number.isFinite(frameNumber) && frameNumber >= minFrame && frameNumber <= maxFrame;
		});
		session.selectedFrameSnapshot = entries.length ? cloneFrameEntries(entries) : null;
	}

	function cloneFrameEntries(entries) {
		if (!entries || !entries.length) return null;
		try {
			return JSON.parse(JSON.stringify(entries));
		} catch (_error) {
			return entries.map(function (entry) {
				return {
					frame: entry.frame,
					tsUs: entry.tsUs,
					detailed: !!entry.detailed,
					payload: entry.payload || {}
				};
			});
		}
	}

	function getPrimarySelectedFrameEntry(session, selectedEntries) {
		if (!session || !selectedEntries || !selectedEntries.length) return null;
		if (selectedEntries.length === 1) return selectedEntries[0];
		return selectedEntries[selectedEntries.length - 1];
	}

	function render() {
		const session = getSelectedSession();
		const visibleFrames = session ? getVisibleFrameEntries(session) : [];
		chartState.visibleFrames = visibleFrames;
		const selectedEntries = session ? getSelectedFrameEntries(session) : [];
		const selectedPrimaryEntry = session ? getPrimarySelectedFrameEntry(session, selectedEntries) : null;
		const selectedPayload = selectedPrimaryEntry && selectedPrimaryEntry.payload ? selectedPrimaryEntry.payload : null;
		const selectedDetailedEntry = selectedEntries.length === 1 && selectedPrimaryEntry && selectedPrimaryEntry.detailed ? selectedPrimaryEntry : null;
		const drawGroups = getLatestDrawGroups(selectedDetailedEntry ? selectedDetailedEntry.payload : null);
		const selectedGroup = ensureSelectedDrawGroup(session, drawGroups, selectedDetailedEntry ? selectedDetailedEntry.frame : null);
		const capabilities = session ? session.capabilities : null;

		setStatus(state.connectionText, state.connectionKind);
		updateButtonStates(session);
		sessionCount.textContent = state.sessions.length + (state.sessions.length === 1 ? " session" : " sessions");
		sessionList.innerHTML = renderSessionList();

		if (!session) {
			sessionTitle.textContent = state.traceApi ? "Ready for session" : "Waiting for a session";
			sessionSubtitle.textContent = state.traceApi
				? "The profiler is ready and will attach to the next active telemetry session automatically."
				: "Load a saved session file to inspect captured profiler data.";
			sessionState.textContent = describeCaptureMode();
			sessionSource.textContent = "none";
			sessionRecords.textContent = "0";
			frameIndex.textContent = "-";
			frameDraws.textContent = "draw calls -";
			graphicsProfile.textContent = "-";
			graphicsBackend.textContent = "backend -";
			batchModeMix.textContent = "-";
			batchBinds.textContent = "binds -";
			frameWindowNote.textContent = "waiting for data";
			chartSessionNote.textContent = "No session selected.";
			capabilitiesView.textContent = "No capability record yet.";
			frameView.textContent = "No frame record yet.";
			drawGroupSummary.textContent = "No draw groups yet.";
			drawGroupList.innerHTML = "<div class=\"tree-empty\">No draw-call groups in this session yet.</div>";
			selectedGroupTitle.textContent = "No draw call selected.";
			selectedGroupMeta.innerHTML = "";
			groupSourceTree.innerHTML = "<div class=\"tree-empty\">No draw call selected.</div>";
			selectedGroupView.textContent = "No draw call selected.";
			logCount.textContent = "0 shown";
			recordLog.innerHTML = "<div class=\"tree-empty\">No records in the selected view yet.</div>";
			setElementTooltip(sessionState, "Session lifecycle state.");
			setElementTooltip(sessionSource, "Session source type.");
			setElementTooltip(sessionRecords, "Telemetry records currently loaded into this session.");
			setElementTooltip(frameIndex, "Selected frame or frame range.");
			setElementTooltip(frameDraws, "Frame metrics for the current frame or frame range.");
			setElementTooltip(graphicsProfile, "Resolved graphics profile for the selected session.");
			setElementTooltip(graphicsBackend, "GPU backend for the selected session.");
			setElementTooltip(batchModeMix, "Batching summary for the selected frame or frame range.");
			setElementTooltip(batchBinds, "Texture bind and upload summary.");
			setElementTooltip(frameWindowNote, "Retained frame history and current chart window.");
			setElementTooltip(chartSessionNote, "Current session context for the chart.");
			setElementTooltip(drawGroupSummary, "Draw-call group summary.");
			setElementTooltip(selectedGroupTitle, "No draw-call group selected yet.");
			drawFrameChart([], null, null);
			return;
		}

		sessionTitle.textContent = session.title;
		sessionSubtitle.textContent = buildSessionSubtitle(session);
		sessionState.textContent = prettySessionStatus(session.status);
		sessionSource.textContent = prettySourceType(session.sourceType);
		sessionRecords.textContent = String(session.records);
		frameIndex.textContent = describeSelectedFrameLabel(session, selectedEntries);
		frameDraws.textContent = buildSelectedFrameMetricLine(selectedEntries, drawGroups);
		graphicsProfile.textContent = capabilities && capabilities.resolvedGraphicsProfile ? capabilities.resolvedGraphicsProfile : "-";
		graphicsBackend.textContent = "backend " + ((capabilities && capabilities.gpuBackend) || "-");

		if (selectedEntries.length === 1 && selectedPayload && selectedPayload.rendererMetrics) {
			const metrics = selectedPayload.rendererMetrics;
			batchModeMix.textContent = "s " + safeMetric(metrics.singleTextureBatchDrawCalls) + " | m " + safeMetric(metrics.multiTextureBatchDrawCalls) + " | a " + safeMetric(metrics.arrayTextureBatchDrawCalls);
			batchBinds.textContent = "binds " + safeMetric(metrics.textureBindCount) + " | uploads " + safeMetric(selectedPayload.textureUploads);
		} else if (selectedEntries.length > 1) {
			const aggregate = buildFrameRangeAggregate(selectedEntries);
			batchModeMix.textContent = "avg dc " + aggregate.avgDrawCalls.toFixed(1) + " | avg q " + aggregate.avgQuads.toFixed(1);
			batchBinds.textContent = "peak dc " + aggregate.maxDrawCalls + " | peak q " + aggregate.maxQuads;
		} else {
			batchModeMix.textContent = "-";
			batchBinds.textContent = "binds -";
		}

		frameWindowNote.textContent = buildFrameWindowNote(session, selectedEntries);
		chartSessionNote.textContent = buildChartSessionNote(session, selectedEntries);
		applySessionTooltips(session, selectedEntries, drawGroups, selectedGroup, capabilities, selectedPayload);
		capabilitiesView.textContent = capabilities ? prettyJson(capabilities) : "No capability record yet.";
		frameView.textContent = selectedEntries.length ? prettyJson(buildSelectedFrameSummary(selectedEntries, drawGroups, selectedDetailedEntry)) : "No frame record yet.";
		drawGroupSummary.textContent = buildDrawGroupSummary(selectedEntries, drawGroups, selectedDetailedEntry);
		drawGroupList.innerHTML = renderDrawGroupList(drawGroups, selectedGroup, selectedEntries, selectedDetailedEntry ? selectedDetailedEntry.frame : null);
		selectedGroupTitle.textContent = selectedGroup ? describeGroupTitle(selectedGroup) : "No draw call selected.";
		selectedGroupMeta.innerHTML = selectedGroup ? renderSelectedGroupMeta(selectedGroup) : "";
		groupBoundaryList.innerHTML = selectedGroup ? renderSelectedGroupBoundaries(drawGroups, selectedGroup) : buildEmptyGroupPayloadMessage(selectedEntries);
		groupTextureList.innerHTML = selectedGroup ? renderSelectedGroupTextures(selectedGroup) : buildEmptyGroupPayloadMessage(selectedEntries);
		groupSourceTree.innerHTML = selectedGroup ? renderSourceTree(selectedGroup.sourceItems || []) : buildEmptyGroupTreeMessage(selectedEntries);
		selectedGroupView.textContent = selectedGroup ? prettyJson(selectedGroup) : buildEmptyGroupPayloadMessage(selectedEntries);
		logCount.textContent = session.logEntries.length + " shown";
		recordLog.innerHTML = renderLogEntries(session.logEntries);
		drawFrameChart(visibleFrames, session.selectedFrameStart, session.selectedFrameEnd);
	}

	function applySessionTooltips(session, selectedEntries, drawGroups, selectedGroup, capabilities, selectedPayload) {
		setElementTooltip(sessionState, "Session lifecycle state. In Progress means the runtime is still connected; Completed means the runtime ended and this session is now closed.");
		setElementTooltip(sessionSource, "Session source type. Live Capture is coming from a running app; Loaded Session came from a saved file.");
		setElementTooltip(sessionRecords, "Telemetry records currently loaded into this session.");
		setElementTooltip(frameIndex, "Selected frame or frame range. This drives the frame summary and draw-call inspection panels.");
		setElementTooltip(frameDraws, buildFrameMetricTooltip(selectedEntries, drawGroups));
		setElementTooltip(graphicsProfile, buildGraphicsProfileTooltip(capabilities));
		setElementTooltip(graphicsBackend, buildGraphicsBackendTooltip(capabilities));
		setElementTooltip(batchModeMix, buildBatchModeTooltip(selectedEntries, selectedPayload));
		setElementTooltip(batchBinds, buildBatchBindTooltip(selectedEntries, selectedPayload));
		setElementTooltip(frameWindowNote, "Retained frame history, visible chart window, and the current frame selection.");
		setElementTooltip(chartSessionNote, "Current session context for the chart, including the selected frame or range.");
		setElementTooltip(drawGroupSummary, buildDrawGroupSummaryTooltip(selectedEntries, drawGroups, selectedGroup));
		setElementTooltip(selectedGroupTitle, selectedGroup ? "Currently selected draw-call group. Click another group card to inspect a different batch." : "No draw-call group selected yet.");
	}

	function updateButtonStates(session) {
		const hasTrace = !!state.traceApi;
		const isPolling = !!state.traceTimer;
		const canPause = isPolling && state.captureMode === "active";
		const canResume = !isPolling && state.captureMode === "paused";
		const canStop = hasTrace && (state.captureMode === "active" || state.captureMode === "paused");
		const visibleRange = session ? getVisibleFrameRange(session) : null;
		const canStepBack = !!(session && session.frames.length > MAX_VISIBLE_FRAME_POINTS && visibleRange && Number(session.frames[0].frame) < visibleRange.startFrame);
		const canStepForward = !!(session && session.frames.length > MAX_VISIBLE_FRAME_POINTS && visibleRange && Number(session.frames[session.frames.length - 1].frame) > visibleRange.endFrame);

		pauseButton.disabled = !canPause;
		resumeButton.disabled = !canResume;
		stopButton.disabled = !canStop;
		saveButton.disabled = !session;
		removeButton.disabled = !session;
		clearButton.disabled = !state.sessions.length;
		chartBackButton.disabled = !canStepBack;
		chartForwardButton.disabled = !canStepForward;
		chartJumpInput.disabled = !session || !session.frames.length;
		chartJumpButton.disabled = !session || !session.frames.length;
		chartLiveButton.disabled = !(session && session.autoFollowFrames === false);
	}

	function renderSessionList() {
		if (!state.sessions.length) return "<div class=\"tree-empty\">No sessions captured yet.</div>";
		return state.sessions.slice().sort(function (a, b) { return b.ordinal - a.ordinal; }).map(renderSessionCard).join("");
	}

	function buildSessionCardTooltip(session, latestFrame) {
		return [
			session.title,
			"Status: " + prettySessionStatus(session.status),
			"Type: " + prettySourceType(session.sourceType),
			"Started: " + formatSessionStart(session),
			"Latest frame: " + latestFrame,
			"Records: " + session.records,
			"Hover to preview, click to inspect this session."
		].join("\n");
	}

	function buildFrameMetricTooltip(selectedEntries, drawGroups) {
		if (!selectedEntries || !selectedEntries.length) return "Frame metrics for the current frame or frame range.";
		if (selectedEntries.length === 1) {
			return "Current frame metrics.\nDraw calls are renderer submissions.\nQuads are total quad-equivalent geometry for the selected frame.\nGroups are inspectable draw-call batches captured for this frame.";
		}
		return "Aggregated metrics for the selected frame range.\nSelect a single detailed frame to inspect draw-call groups.";
	}

	function buildGraphicsProfileTooltip(capabilities) {
		if (!capabilities) return "Resolved graphics profile for the selected session.";
		return "Resolved graphics profile.\nThis is the hardware/capability contract Graphaxe selected for this runtime.";
	}

	function buildGraphicsBackendTooltip(capabilities) {
		if (!capabilities) return "GPU backend for the selected session.";
		return "GPU backend / GL surface used by the runtime.\nBackend: " + safeMetric(capabilities.gpuBackend);
	}

	function buildBatchModeTooltip(selectedEntries, selectedPayload) {
		if (!selectedEntries || !selectedEntries.length) return "Batching summary for the selected frame or frame range.";
		if (selectedEntries.length === 1 && selectedPayload && selectedPayload.rendererMetrics) {
			return "Batch draw calls by batching strategy for the selected frame.\nS = single-texture batches\nM = multi-sampler batches\nA = texture-array batches";
		}
		return "Aggregate batching summary for the selected frame range.";
	}

	function buildBatchBindTooltip(selectedEntries, selectedPayload) {
		if (!selectedEntries || !selectedEntries.length) return "Texture bind and upload summary.";
		if (selectedEntries.length === 1 && selectedPayload) {
			return "Texture state changes for the selected frame.\nBinds = texture binding operations\nUploads = texture uploads performed during the frame";
		}
		return "Aggregate bind/upload summary for the selected frame range.";
	}

	function buildDrawGroupSummaryTooltip(selectedEntries, drawGroups, selectedGroup) {
		if (!selectedEntries || !selectedEntries.length) return "Draw-call group summary.";
		if (selectedEntries.length > 1) return "Select a single detailed frame to inspect draw-call groups and object provenance.";
		if (!drawGroups.length) return "No inspectable draw-call provenance was captured for this frame.";
		if (selectedGroup) return "Draw-call groups captured for this frame.\nThe selected group is shown in the inspector on the right.";
		return "Draw-call groups captured for this frame.\nClick a group to inspect why it batched the way it did.";
	}

	function renderSessionCard(session) {
		const selected = state.selectedSessionId === session.id;
		const latestFrame = session.latestFrame && session.latestFrame.frame != null ? String(session.latestFrame.frame) : "-";
		return "<article class=\"session-card" + (selected ? " selected" : "") + "\" data-session-id=\"" + escapeHtml(session.id) + "\"" + tooltipAttr(buildSessionCardTooltip(session, latestFrame)) + ">"
			+ "<div class=\"session-card-head\">"
			+ "<div class=\"session-card-title\">" + escapeHtml(session.title) + "</div>"
			+ "<span class=\"session-badge " + escapeHtml(session.status) + "\">" + escapeHtml(prettySessionStatus(session.status)) + "</span>"
			+ "</div>"
			+ "<div class=\"session-card-type\">" + escapeHtml(prettySourceType(session.sourceType)) + "</div>"
			+ "<div class=\"session-card-meta\"><span>" + escapeHtml("Started " + formatSessionStart(session)) + "</span><span>" + escapeHtml("Frame " + latestFrame) + "</span></div>"
			+ "<div class=\"session-card-meta\"><span>" + escapeHtml(session.records + (session.records === 1 ? " record" : " records")) + "</span><span>" + escapeHtml(formatSessionActivity(session)) + "</span></div>"
			+ "</article>";
	}

	function buildSessionSubtitle(session) {
		const parts = [prettySourceType(session.sourceType)];
		parts.push("Started " + formatSessionStart(session));
		if (session.endedAtMs != null || session.endedTsUs != null) parts.push("Ended " + formatSessionEnd(session));
		else if (session.lastRecordTsUs != null) parts.push("Last activity " + formatSessionActivity(session));
		return parts.join(" | ");
	}

	function buildChartSessionNote(session, selectedEntries) {
		const parts = [session.title, prettySourceType(session.sourceType)];
		parts.push(formatSessionStart(session));
		if (selectedEntries && selectedEntries.length > 1) {
			parts.push("Frames " + selectedEntries[0].frame + "-" + selectedEntries[selectedEntries.length - 1].frame);
		} else if (selectedEntries && selectedEntries.length === 1) {
			parts.push("Frame " + selectedEntries[0].frame);
		}
		return parts.join(" | ");
	}

	function describeSelectedFrameLabel(session, selectedEntries) {
		if (!session || !selectedEntries || !selectedEntries.length) return session && session.latestFrame && session.latestFrame.frame != null ? String(session.latestFrame.frame) : "-";
		if (selectedEntries.length === 1) return String(selectedEntries[0].frame);
		return String(selectedEntries[0].frame) + "-" + String(selectedEntries[selectedEntries.length - 1].frame);
	}

	function buildSelectedFrameMetricLine(selectedEntries, drawGroups) {
		if (!selectedEntries || !selectedEntries.length) return "draw calls -";
		if (selectedEntries.length === 1) {
			const payload = selectedEntries[0].payload || {};
			return "draw calls " + (payload.drawCalls ?? "-") + " | quads " + (payload.quads ?? "-") + " | groups " + drawGroups.length;
		}
		const aggregate = buildFrameRangeAggregate(selectedEntries);
		return "avg draw calls " + aggregate.avgDrawCalls.toFixed(1) + " | avg quads " + aggregate.avgQuads.toFixed(1) + " | frames " + selectedEntries.length;
	}

	function getLatestDrawGroups(payload) {
		return payload && Array.isArray(payload.batchGroups) ? payload.batchGroups : [];
	}

	function ensureSelectedDrawGroup(session, groups, selectedFrame) {
		if (!session || !groups.length) {
			if (session) {
				session.selectedDrawFrame = null;
				session.selectedDrawIndex = null;
			}
			return null;
		}
		let selected = null;
		const hasScopedSelection = session.selectedDrawFrame != null && selectedFrame != null && Number(session.selectedDrawFrame) === Number(selectedFrame);
		if (hasScopedSelection && session.selectedDrawIndex != null) {
			selected = groups.find(function (group) {
				return Number(group.drawIndex) === Number(session.selectedDrawIndex);
			}) || null;
			if (!selected) {
				return null;
			}
		}
		if (!selected) {
			selected = groups[groups.length - 1];
			session.selectedDrawFrame = selectedFrame != null ? Number(selectedFrame) : null;
			session.selectedDrawIndex = selected && selected.drawIndex != null ? Number(selected.drawIndex) : null;
		}
		return selected;
	}

	function buildFrameSummaryPayload(payload, groups, detailedFrameRecord) {
		return {
			drawCalls: payload.drawCalls,
			quads: payload.quads,
			textureUploads: payload.textureUploads,
			capturedDrawGroups: groups.length,
			detailedFrame: detailedFrameRecord && detailedFrameRecord.frame != null ? detailedFrameRecord.frame : null,
			rendererMetrics: payload.rendererMetrics || {},
			updateMetrics: payload.updateMetrics || {}
		};
	}

	function buildFrameRangeAggregate(entries) {
		const aggregate = {
			frameCount: entries ? entries.length : 0,
			totalDrawCalls: 0,
			totalQuads: 0,
			maxDrawCalls: 0,
			maxQuads: 0,
			detailedFrameCount: 0
		};
		if (!entries || !entries.length) {
			aggregate.avgDrawCalls = 0;
			aggregate.avgQuads = 0;
			return aggregate;
		}
		for (let index = 0; index < entries.length; index += 1) {
			const payload = entries[index].payload || {};
			const drawCalls = Number(payload.drawCalls || 0);
			const quads = Number(payload.quads || 0);
			aggregate.totalDrawCalls += drawCalls;
			aggregate.totalQuads += quads;
			aggregate.maxDrawCalls = Math.max(aggregate.maxDrawCalls, drawCalls);
			aggregate.maxQuads = Math.max(aggregate.maxQuads, quads);
			if (entries[index].detailed) aggregate.detailedFrameCount += 1;
		}
		aggregate.avgDrawCalls = aggregate.totalDrawCalls / entries.length;
		aggregate.avgQuads = aggregate.totalQuads / entries.length;
		return aggregate;
	}

	function buildSelectedFrameSummary(selectedEntries, groups, detailedFrameEntry) {
		if (!selectedEntries || !selectedEntries.length) return { note: "No frame selected." };
		if (selectedEntries.length === 1) {
			return buildFrameSummaryPayload(selectedEntries[0].payload || {}, groups, detailedFrameEntry);
		}
		const aggregate = buildFrameRangeAggregate(selectedEntries);
		return {
			frameRange: {
				start: selectedEntries[0].frame,
				end: selectedEntries[selectedEntries.length - 1].frame,
				count: selectedEntries.length
			},
			average: {
				drawCalls: Number(aggregate.avgDrawCalls.toFixed(2)),
				quads: Number(aggregate.avgQuads.toFixed(2))
			},
			peak: {
				drawCalls: aggregate.maxDrawCalls,
				quads: aggregate.maxQuads
			},
			detailedFrames: aggregate.detailedFrameCount,
			capturedDrawGroups: groups.length,
			note: "Range inspection uses aggregate frame metrics. Select a single detailed frame to inspect draw-call provenance."
		};
	}

	function buildDrawGroupSummary(selectedEntries, groups, detailedFrameEntry) {
		if (!selectedEntries || !selectedEntries.length) return "No frame telemetry yet.";
		if (selectedEntries.length > 1) {
			const aggregate = buildFrameRangeAggregate(selectedEntries);
			return selectedEntries.length + " frames selected | avg draw calls " + aggregate.avgDrawCalls.toFixed(1) + " | avg quads " + aggregate.avgQuads.toFixed(1) + ". Select a single detailed frame for draw-call provenance.";
		}
		const payload = selectedEntries[0].payload || {};
		if (!groups.length) return Number(payload.drawCalls || 0) > 0 ? "No captured draw groups in this frame." : "No draw groups yet.";
		const suffix = detailedFrameEntry && detailedFrameEntry.frame != null ? " | detailed frame " + detailedFrameEntry.frame : "";
		return groups.length + " groups captured of " + Number(payload.drawCalls || 0) + " draw calls" + suffix + ".";
	}

	function buildFrameWindowNote(session, selectedEntries) {
		const parts = [];
		if (session.frames.length > 0) parts.push(session.frames.length + " retained frame points");
		else parts.push("waiting for frame telemetry");
		const visibleRange = getVisibleFrameRange(session);
		if (visibleRange) parts.push("window " + visibleRange.startFrame + "-" + visibleRange.endFrame);
		if (session.latestDetailedFrame && session.latestDetailedFrame.frame != null) parts.push("latest detailed frame " + session.latestDetailedFrame.frame);
		if (selectedEntries && selectedEntries.length > 1) parts.push("selected range " + selectedEntries[0].frame + "-" + selectedEntries[selectedEntries.length - 1].frame);
		else if (selectedEntries && selectedEntries.length === 1) parts.push("selected frame " + selectedEntries[0].frame);
		return parts.join(" | ");
	}

	function renderDrawGroupList(groups, selectedGroup, selectedEntries, selectedFrame) {
		if (!groups.length) {
			if (selectedEntries && selectedEntries.length > 1) return "<div class=\"tree-empty\">Select a single detailed frame to inspect draw-call groups.</div>";
			if (selectedEntries && selectedEntries.length === 1) return "<div class=\"tree-empty\">No draw-call provenance was captured for this frame.</div>";
			return "<div class=\"tree-empty\">No draw-call groups in this session yet.</div>";
		}
		return groups.map(function (group) { return renderDrawGroupCard(group, selectedGroup, selectedFrame); }).join("");
	}

	function buildEmptyGroupTreeMessage(selectedEntries) {
		if (selectedEntries && selectedEntries.length > 1) return "<div class=\"tree-empty\">Range selection shows aggregate frame metrics. Select a single detailed frame to inspect object provenance.</div>";
		if (selectedEntries && selectedEntries.length === 1) return "<div class=\"tree-empty\">No object provenance was captured for this frame.</div>";
		return "<div class=\"tree-empty\">No draw call selected.</div>";
	}

	function buildEmptyGroupPayloadMessage(selectedEntries) {
		if (selectedEntries && selectedEntries.length > 1) return "Range selection shows aggregate frame metrics. Select a single detailed frame to inspect an individual draw-call payload.";
		if (selectedEntries && selectedEntries.length === 1) return "No draw-call payload with provenance was captured for this frame.";
		return "No draw call selected.";
	}

	function buildGroupCardTooltip(group, selectedFrame) {
		return [
			describeGroupTitle(group) + (selectedFrame != null ? " in frame #" + selectedFrame : ""),
			"Mode: " + safeMetric(group.batchMode || "DIRECT"),
			"Blend: " + safeMetric(group.blendMode || "UNKNOWN"),
			"Quads: " + safeMetric(group.quadCount) + ", Vertices: " + safeMetric(group.vertexCount) + ", Objects: " + safeMetric(group.sourceCount),
			"Texture slots: " + safeMetric(group.textureSlotCount) + " / " + safeMetric(group.textureSlotCapacity),
			"Split reason: " + describeSplitReason(group.splitReason),
			"Click to inspect this draw-call group."
		].join("\n");
	}

	function renderDrawGroupCard(group, selectedGroup, selectedFrame) {
		const selected = !!selectedGroup && Number(selectedGroup.drawIndex) === Number(group.drawIndex);
		const textures = Array.isArray(group.textures) ? group.textures.slice(0, 4) : [];
		return "<article class=\"group-card" + (selected ? " selected" : "") + "\" data-draw-index=\"" + escapeHtml(group.drawIndex) + "\" data-frame=\"" + escapeHtml(selectedFrame != null ? selectedFrame : "") + "\"" + tooltipAttr(buildGroupCardTooltip(group, selectedFrame)) + ">"
			+ "<div class=\"group-card-head\"><div class=\"group-card-title\">" + escapeHtml(describeGroupTitle(group)) + "</div><div class=\"group-card-index\">#" + escapeHtml(group.drawIndex) + "</div></div>"
			+ "<div class=\"group-card-meta\"><span class=\"group-card-mode\">" + escapeHtml(prettyGroupKind(group.kind)) + " | " + escapeHtml(group.batchMode || "DIRECT") + "</span><span class=\"group-card-mode\">q " + safeMetric(group.quadCount) + " | v " + safeMetric(group.vertexCount) + " | objs " + safeMetric(group.sourceCount) + "</span></div>"
			+ "<div class=\"group-card-meta\"><span class=\"group-card-mode\">slots " + safeMetric(group.textureSlotCount) + "/" + safeMetric(group.textureSlotCapacity) + "</span><span class=\"group-card-mode\">" + escapeHtml(describeSplitReason(group.splitReason)) + "</span></div>"
			+ (textures.length ? "<div class=\"group-card-textures\">" + textures.map(function (texture) { return "<code>" + escapeHtml(texture) + "</code>"; }).join("") + "</div>" : "")
			+ (group.detail ? "<div class=\"group-card-note\">" + escapeHtml(group.detail) + "</div>" : "")
			+ "</article>";
	}

	function describeGroupTitle(group) {
		return prettyGroupKind(group.kind) + " #" + safeMetric(group.drawIndex);
	}

	function prettyGroupKind(kind) {
		if (!kind) return "Draw";
		return String(kind).split("_").map(function (segment) {
			return segment.length ? segment.charAt(0).toUpperCase() + segment.slice(1) : segment;
		}).join(" ");
	}

	function renderSelectedGroupMeta(group) {
		const chips = [
			renderGroupChip("Mode", group.batchMode || "DIRECT"),
			renderGroupChip("Blend", group.blendMode || "UNKNOWN"),
			renderGroupChip("Quads", safeMetric(group.quadCount)),
			renderGroupChip("Vertices", safeMetric(group.vertexCount)),
			renderGroupChip("Indices", safeMetric(group.indexCount)),
			renderGroupChip("Objects", safeMetric(group.sourceCount)),
			renderGroupChip("Textures", Array.isArray(group.textureItems) && group.textureItems.length ? String(group.textureItems.length) : safeMetric(Array.isArray(group.textures) ? group.textures.length : 0)),
			renderGroupChip("Texture Slots", safeMetric(group.textureSlotCount) + " / " + safeMetric(group.textureSlotCapacity)),
			renderGroupChip("Projected", group.projected ? "yes" : "no"),
			renderGroupChip("Material", group.material || "none")
		];
		if (group.splitReason) chips.push(renderGroupChip("Split", describeSplitReason(group.splitReason)));
		if (group.detail) chips.push(renderGroupChip("Note", group.detail));
		return chips.join("");
	}

	function renderGroupChip(label, value) {
		return "<div class=\"group-chip\"" + tooltipAttr(label + ": " + value) + "><strong>" + escapeHtml(label) + "</strong> " + escapeHtml(value) + "</div>";
	}

	function renderSelectedGroupBoundaries(groups, selectedGroup) {
		if (!Array.isArray(groups) || !groups.length || !selectedGroup) return "<div class=\"tree-empty\">No batching boundaries available.</div>";
		const selectedIndex = groups.findIndex(function (group) {
			return Number(group.drawIndex) === Number(selectedGroup.drawIndex);
		});
		if (selectedIndex < 0) return "<div class=\"tree-empty\">No batching boundaries available.</div>";
		const previousGroup = selectedIndex > 0 ? groups[selectedIndex - 1] : null;
		const nextGroup = selectedIndex < groups.length - 1 ? groups[selectedIndex + 1] : null;
		const cards = [];
		cards.push(renderBoundaryCard("Previous → Selected", previousGroup, selectedGroup, previousGroup ? previousGroup.splitReason : null, previousGroup ? "This is why the previous batch ended before the selected group began." : "This group begins the captured draw-call sequence."));
		cards.push(renderBoundaryCard("Selected → Next", selectedGroup, nextGroup, selectedGroup.splitReason, nextGroup ? "This is why the selected batch could not continue into the next group." : "There is no captured next group after this one."));
		return cards.join("");
	}

	function renderBoundaryCard(title, leftGroup, rightGroup, reason, emptyNote) {
		if (!leftGroup || !rightGroup) {
			return "<article class=\"boundary-card\"" + tooltipAttr(title + "\n" + emptyNote) + ">"
				+ "<div class=\"boundary-card-head\"><div class=\"boundary-card-title\">" + escapeHtml(title) + "</div><div class=\"boundary-card-reason\">No boundary</div></div>"
				+ "<div class=\"boundary-card-note\">" + escapeHtml(emptyNote) + "</div>"
				+ "</article>";
		}
		const diffs = describeGroupBoundaryDiffs(leftGroup, rightGroup, reason);
		const chips = [];
		chips.push(renderGroupChip("Left", describeGroupTitle(leftGroup)));
		chips.push(renderGroupChip("Right", describeGroupTitle(rightGroup)));
		if (leftGroup.textureSlotCount != null || leftGroup.textureSlotCapacity != null) chips.push(renderGroupChip("Left Slots", safeMetric(leftGroup.textureSlotCount) + " / " + safeMetric(leftGroup.textureSlotCapacity)));
		if (rightGroup.textureSlotCount != null || rightGroup.textureSlotCapacity != null) chips.push(renderGroupChip("Right Slots", safeMetric(rightGroup.textureSlotCount) + " / " + safeMetric(rightGroup.textureSlotCapacity)));
		return "<article class=\"boundary-card\"" + tooltipAttr(buildBoundaryTooltip(title, leftGroup, rightGroup, reason, diffs)) + ">"
			+ "<div class=\"boundary-card-head\"><div class=\"boundary-card-title\">" + escapeHtml(title) + "</div><div class=\"boundary-card-reason\">" + escapeHtml(describeSplitReason(reason)) + "</div></div>"
			+ "<div class=\"boundary-card-meta\">" + chips.join("") + "</div>"
			+ "<div class=\"boundary-card-note\">" + escapeHtml(diffs) + "</div>"
			+ "</article>";
	}

	function buildBoundaryTooltip(title, leftGroup, rightGroup, reason, explanation) {
		return [
			title,
			"Reason: " + describeSplitReason(reason),
			"Left: " + describeGroupTitle(leftGroup) + " | slots " + safeMetric(leftGroup.textureSlotCount) + " / " + safeMetric(leftGroup.textureSlotCapacity),
			"Right: " + describeGroupTitle(rightGroup) + " | slots " + safeMetric(rightGroup.textureSlotCount) + " / " + safeMetric(rightGroup.textureSlotCapacity),
			explanation
		].join("\n");
	}

	function describeGroupBoundaryDiffs(leftGroup, rightGroup, reason) {
		switch (reason) {
			case "blend_mode":
				return "Blend mode changed from " + safeMetric(leftGroup.blendMode) + " to " + safeMetric(rightGroup.blendMode) + ".";
			case "material":
				return "Material changed from " + safeMetric(leftGroup.material) + " to " + safeMetric(rightGroup.material) + ".";
			case "material_scale":
				return "Material scale compatibility changed between these neighboring draws.";
			case "vertex_capacity":
				return "The left batch hit vertex/index capacity and had to flush before the next group.";
			case "texture_slot_capacity":
				return "The left batch already used " + safeMetric(leftGroup.textureSlotCount) + " of " + safeMetric(leftGroup.textureSlotCapacity) + " available texture slots.";
			case "texture_array_family":
				return "Texture array batching could not continue because the neighboring textures do not share the same array family.";
			case "texture_compatibility":
			case "texture_upgrade_unavailable":
				return "Texture batching could not be upgraded between these groups. Left textures: " + summarizeTextureKinds(leftGroup) + ". Right textures: " + summarizeTextureKinds(rightGroup) + ".";
			case "automatic_batching_unsupported":
				return "One of the neighboring materials does not support automatic texture batching.";
			case "priority_split":
				return "A multi-batch priority fence intentionally split these neighboring groups.";
			case "particle_batch":
				return "A particle batch boundary forced the previous mesh batch to end.";
			case "draw_type_change":
				return "The renderer changed draw type between these neighboring groups.";
			case "pending_single_realize":
				return "A pending single fast-path draw had to be realized into a buffered batch before continuing.";
			case "frame_end":
				return "The renderer flushed the batch because the frame ended.";
			case "render_barrier":
				return "A render barrier forced the previous batch to flush before the neighboring group. Observed mode changes happened after that split, not as the recorded cause.";
			case "offscreen_pass_end":
				return "An offscreen pass ended and forced the previous batch to flush before the neighboring group.";
			case "batch_mode":
				return "The batching mode changed from " + describeBatchMode(leftGroup.batchMode) + " to " + describeBatchMode(rightGroup.batchMode) + ".";
			default:
				if (leftGroup.batchMode !== rightGroup.batchMode) {
					return "Batch mode changed from " + describeBatchMode(leftGroup.batchMode) + " to " + describeBatchMode(rightGroup.batchMode) + ".";
				}
				if (leftGroup.blendMode !== rightGroup.blendMode) {
					return "Blend mode changed from " + safeMetric(leftGroup.blendMode) + " to " + safeMetric(rightGroup.blendMode) + ".";
				}
				if (leftGroup.material !== rightGroup.material) {
					return "Material changed from " + safeMetric(leftGroup.material) + " to " + safeMetric(rightGroup.material) + ".";
				}
				return "The renderer inserted a boundary between these groups.";
		}
	}

	function describeBatchMode(mode) {
		switch (mode) {
			case 0:
			case "0":
			case "SINGLE":
				return "SINGLE";
			case 1:
			case "1":
			case "MULTI_SAMPLER":
				return "MULTI_SAMPLER";
			case 2:
			case "2":
			case "TEXTURE_ARRAY":
				return "TEXTURE_ARRAY";
			case null:
			case undefined:
				return "-";
			default:
				return String(mode);
		}
	}

	function summarizeTextureKinds(group) {
		const items = Array.isArray(group.textureItems) ? group.textureItems : [];
		if (!items.length) return "none";
		return items.map(function (item) { return prettyTextureKind(item.kind, item.renderTarget); }).join(", ");
	}

	function renderSelectedGroupTextures(group) {
		const textureItems = Array.isArray(group.textureItems) && group.textureItems.length
			? group.textureItems
			: (Array.isArray(group.textures) ? group.textures.map(function (label) { return createFallbackTextureItem(label); }) : []);
		if (!textureItems.length) return "<div class=\"tree-empty\">No textures recorded for this draw call.</div>";
		return textureItems.map(renderTextureCard).join("");
	}

	function renderTextureCard(textureItem) {
		const sizeText = textureItem.width > 0 && textureItem.height > 0 ? textureItem.width + "x" + textureItem.height : "size unknown";
		const kindText = prettyTextureKind(textureItem.kind, textureItem.renderTarget);
		const regionText = describeTextureRegion(textureItem);
		const meta = [
			renderGroupChip("Size", sizeText),
			renderGroupChip("Scale", textureItem.scale != null ? String(textureItem.scale) : "-"),
			renderGroupChip("Rotated", textureItem.rotated ? "yes" : "no")
		];
		if (textureItem.arrayFamilyId) meta.push(renderGroupChip("Array", textureItem.arrayFamilyId + " (" + safeMetric(textureItem.layerCount) + " layers)"));
		return "<article class=\"texture-card\"" + tooltipAttr(buildTextureTooltip(textureItem, sizeText, kindText, regionText)) + ">"
			+ "<div class=\"texture-card-header\"><div class=\"texture-card-title\">" + escapeHtml(textureItem.label || "texture") + "</div><div class=\"texture-card-kind\">" + escapeHtml(kindText) + "</div></div>"
			+ "<div class=\"texture-card-meta\">" + meta.join("") + "</div>"
			+ "<div class=\"texture-card-region\">" + escapeHtml(regionText) + "</div>"
			+ "</article>";
	}

	function buildTextureTooltip(textureItem, sizeText, kindText, regionText) {
		const lines = [
			textureItem.label || "texture",
			"Kind: " + kindText,
			"Size: " + sizeText,
			"Region: " + regionText
		];
		if (textureItem.scale != null) lines.push("Scale: " + textureItem.scale);
		if (textureItem.arrayFamilyId) lines.push("Array family: " + textureItem.arrayFamilyId + " (" + safeMetric(textureItem.layerCount) + " layers)");
		return lines.join("\n");
	}

	function prettyTextureKind(kind, renderTarget) {
		if (kind === "texture_array_family") return "Texture Array Family";
		if (kind === "render_texture" || renderTarget) return "Render Texture";
		return "Texture";
	}

	function describeSplitReason(reason) {
		switch (reason) {
			case "frame_end": return "Frame End";
			case "render_barrier": return "Render Barrier";
			case "offscreen_pass_end": return "Offscreen Pass End";
			case "blend_mode": return "Blend Mode Changed";
			case "material": return "Material Changed";
			case "material_scale": return "Material Scale Changed";
			case "vertex_capacity": return "Vertex Capacity";
			case "texture_compatibility": return "Texture Compatibility";
			case "texture_upgrade_unavailable": return "Texture Upgrade Unavailable";
			case "texture_slot_capacity": return "Texture Slot Capacity";
			case "texture_array_family": return "Texture Array Family";
			case "automatic_batching_unsupported": return "Automatic Batching Unsupported";
			case "priority_split": return "Priority Split";
			case "particle_batch": return "Particle Batch";
			case "draw_type_change": return "Draw Type Changed";
			case "pending_single_realize": return "Pending Single Realize";
			case "batch_mode": return "Batch Mode";
			default: return reason ? String(reason) : "Open Batch";
		}
	}

	function describeTextureRegion(textureItem) {
		if (textureItem.arrayFamilyId) return "Family layers " + safeMetric(textureItem.layerCount);
		if (textureItem.regionWidth != null && textureItem.regionHeight != null) {
			return "Region " + textureItem.regionX + "," + textureItem.regionY + " " + textureItem.regionWidth + "x" + textureItem.regionHeight;
		}
		return "Whole texture";
	}

	function renderSourceTree(items) {
		if (!Array.isArray(items) || !items.length) return "<div class=\"tree-empty\">No object provenance captured for this draw call.</div>";
		const tree = buildSourceTree(items);
		return tree.children.map(function (child) { return renderSourceTreeNode(child, 0); }).join("");
	}

	function buildSourceTree(items) {
		const root = createSourceTreeNode("root", "root", "root", []);
		items.forEach(function (item) {
			const path = Array.isArray(item.path) && item.path.length ? item.path : [item.label || "unknown"];
			const pathKeys = Array.isArray(item.pathKeys) && item.pathKeys.length ? item.pathKeys : path.slice();
			const pathTypes = Array.isArray(item.pathTypes) && item.pathTypes.length ? item.pathTypes : path.map(function () { return item.shortType || item.type || "Object"; });
			let node = root;
			applySourceMetrics(node, item);
			path.forEach(function (segment, index) {
				const segmentKey = pathKeys[index] || segment;
				const segmentType = pathTypes[index] || (index === path.length - 1 ? (item.shortType || item.type || "Object") : "branch");
				let child = null;
				for (let childIndex = 0; childIndex < node.children.length; childIndex += 1) {
					if (node.children[childIndex].key === segmentKey) {
						child = node.children[childIndex];
						break;
					}
				}
				if (!child) {
					child = createSourceTreeNode(segmentKey, segment, segmentType, path.slice(0, index + 1));
					node.children.push(child);
				}
				applySourceMetrics(child, item);
				node = child;
			});
			node.leafItems.push(item);
		});
		return root;
	}

	function createSourceTreeNode(key, label, type, path) {
		return { key: key, label: label, type: type, path: path, children: [], submissions: 0, quads: 0, vertices: 0, indices: 0, leafItems: [] };
	}

	function applySourceMetrics(node, item) {
		node.submissions += Number(item.submissions || 0);
		node.quads += Number(item.quads || 0);
		node.vertices += Number(item.vertices || 0);
		node.indices += Number(item.indices || 0);
	}

	function renderSourceTreeNode(node, depth) {
		const labelHtml = "<span class=\"tree-node-label\"" + tooltipAttr(buildSourceNodeTooltip(node)) + "><span>" + escapeHtml(node.label) + "</span><span class=\"tree-node-type\">" + escapeHtml(node.type || "Object") + "</span></span>";
		const metricsHtml = "<span class=\"tree-node-metrics\">q " + safeMetric(node.quads) + " | s " + safeMetric(node.submissions) + " | v " + safeMetric(node.vertices) + "</span>";
		const leafDetails = node.leafItems && node.leafItems.length ? "<div class=\"tree-leaf-items\">" + node.leafItems.map(renderSourceLeafDetail).join("") + "</div>" : "";
		if (!node.children.length) return "<div class=\"tree-leaf\">" + labelHtml + metricsHtml + leafDetails + "</div>";
		return "<details class=\"tree-node\"" + (depth < 2 ? " open" : "") + "><summary>" + labelHtml + metricsHtml + "</summary>" + leafDetails + node.children.map(function (child) { return renderSourceTreeNode(child, depth + 1); }).join("") + "</details>";
	}

	function buildSourceNodeTooltip(node) {
		return [
			node.label || "Object",
			"Type: " + safeMetric(node.type || "Object"),
			"Quads: " + safeMetric(node.quads),
			"Submissions: " + safeMetric(node.submissions),
			"Vertices: " + safeMetric(node.vertices)
		].join("\n");
	}

	function renderSourceLeafDetail(item) {
		return "<div class=\"tree-leaf-detail\"" + tooltipAttr(buildSourceLeafTooltip(item)) + ">"
			+ "<div class=\"tree-leaf-detail-head\"><span>" + escapeHtml(item.label || "unknown") + "</span><span class=\"tree-node-type\">" + escapeHtml(item.shortType || item.type || "Object") + "</span></div>"
			+ "<div class=\"tree-node-metrics\">q " + safeMetric(item.quads) + " | s " + safeMetric(item.submissions) + " | v " + safeMetric(item.vertices) + " | i " + safeMetric(item.indices) + "</div>"
			+ "</div>";
	}

	function buildSourceLeafTooltip(item) {
		const lines = [
			item.label || "unknown",
			"Type: " + safeMetric(item.shortType || item.type || "Object"),
			"Quads: " + safeMetric(item.quads),
			"Submissions: " + safeMetric(item.submissions),
			"Vertices: " + safeMetric(item.vertices),
			"Indices: " + safeMetric(item.indices)
		];
		if (Array.isArray(item.path) && item.path.length) lines.push("Path: " + item.path.join(" > "));
		return lines.join("\n");
	}

	function renderLogEntries(entries) {
		if (!entries || !entries.length) return "<div class=\"tree-empty\">No records in the selected view yet.</div>";
		return entries.map(renderLogEntry).join("");
	}

	function renderLogEntry(entry) {
		return "<div class=\"log-entry\"><span class=\"log-entry-kind\">" + escapeHtml(entry.stream + "/" + entry.kind) + "</span><div>" + escapeHtml(prettyJson(entry.payload)) + "</div></div>";
	}

	function drawFrameChart(frames, selectedFrameStart, selectedFrameEnd) {
		const width = chartCanvas.width;
		const height = chartCanvas.height;
		chartContext.clearRect(0, 0, width, height);
		chartContext.fillStyle = "#07111a";
		chartContext.fillRect(0, 0, width, height);
		if (!frames || !frames.length) {
			chartContext.fillStyle = "#7aa5c5";
			chartContext.font = "16px Segoe UI";
			chartContext.fillText("Awaiting frame telemetry", 24, 36);
			return;
		}

		const values = frames.map(function (frame) {
			const payload = frame.payload || {};
			return { drawCalls: Number(payload.drawCalls || 0), quads: Number(payload.quads || 0) };
		});
		const maxDrawCalls = Math.max(1, values.reduce(function (max, entry) { return Math.max(max, entry.drawCalls); }, 1));
		const maxQuads = Math.max(1, values.reduce(function (max, entry) { return Math.max(max, entry.quads); }, 1));
		const left = 44;
		const top = 18;
		const plotWidth = width - left - 18;
		const plotHeight = height - top - 30;
		const selection = resolveChartSelection(frames, selectedFrameStart, selectedFrameEnd);

		drawFrameBoundaries(frames, left, top, plotWidth, plotHeight);

		if (selection.startIndex != null && selection.endIndex != null) {
			const selectionLeft = frameIndexToChartX(selection.startIndex, values.length, left, plotWidth) - 6;
			const selectionRight = frameIndexToChartX(selection.endIndex, values.length, left, plotWidth) + 6;
			chartContext.fillStyle = "rgba(49, 185, 255, 0.12)";
			chartContext.fillRect(selectionLeft, top, Math.max(4, selectionRight - selectionLeft), plotHeight);
		}

		chartContext.strokeStyle = "rgba(125, 214, 255, 0.14)";
		chartContext.lineWidth = 1;
		for (let step = 0; step <= 4; step += 1) {
			const y = top + (plotHeight * step / 4);
			chartContext.beginPath();
			chartContext.moveTo(left, y);
			chartContext.lineTo(left + plotWidth, y);
			chartContext.stroke();
		}
		drawSeries(values, maxDrawCalls, left, top, plotWidth, plotHeight, "#7dd6ff", "drawCalls");
		drawSeries(values, maxQuads, left, top, plotWidth, plotHeight, "#ffcb6b", "quads");
		drawSelectionMarkers(values, left, top, plotWidth, plotHeight, maxDrawCalls, maxQuads, selection);
		drawFrameLabels(frames, left, top, plotWidth, plotHeight);
		chartContext.fillStyle = "#7aa5c5";
		chartContext.font = "12px Segoe UI";
		chartContext.fillText("draw calls max " + maxDrawCalls, left, height - 10);
		chartContext.fillText("quads max " + maxQuads, left + 180, height - 10);
		const detailedCount = frames.reduce(function (count, entry) { return count + (entry && entry.detailed ? 1 : 0); }, 0);
		chartContext.fillStyle = "rgba(112, 240, 178, 0.82)";
		chartContext.fillText("inspectable " + detailedCount, left + 340, height - 10);
		chartContext.fillStyle = "#7aa5c5";
		chartContext.fillText("click to inspect | drag for range | double-click to follow latest", left + 470, height - 10);
	}

	function drawFrameBoundaries(frames, left, top, plotWidth, plotHeight) {
		if (!frames || !frames.length) return;
		const majorStride = getFrameLabelStride(frames.length);
		for (let index = 0; index < frames.length; index += 1) {
			const x = frameIndexToChartX(index, frames.length, left, plotWidth);
			const isMajor = index % majorStride === 0 || index === frames.length - 1;
			if (frames[index] && frames[index].detailed) {
				chartContext.fillStyle = "rgba(112, 240, 178, 0.10)";
				chartContext.fillRect(x - 4, top, 8, plotHeight);
				chartContext.fillStyle = "rgba(112, 240, 178, 0.55)";
				chartContext.fillRect(x - 4, top + plotHeight - 10, 8, 10);
			}
			chartContext.strokeStyle = isMajor ? "rgba(125, 214, 255, 0.18)" : "rgba(125, 214, 255, 0.08)";
			chartContext.lineWidth = 1;
			chartContext.beginPath();
			chartContext.moveTo(x, top);
			chartContext.lineTo(x, top + plotHeight);
			chartContext.stroke();
		}
	}

	function drawFrameLabels(frames, left, top, plotWidth, plotHeight) {
		if (!frames || !frames.length) return;
		const majorStride = getFrameLabelStride(frames.length);
		chartContext.fillStyle = "rgba(155, 182, 209, 0.9)";
		chartContext.font = "11px Segoe UI";
		for (let index = 0; index < frames.length; index += majorStride) {
			const x = frameIndexToChartX(index, frames.length, left, plotWidth);
			const label = "#" + frames[index].frame;
			chartContext.fillText(label, Math.max(left, x - 12), top + 12);
		}
		if ((frames.length - 1) % majorStride !== 0) {
			const lastIndex = frames.length - 1;
			const lastX = frameIndexToChartX(lastIndex, frames.length, left, plotWidth);
			chartContext.fillText("#" + frames[lastIndex].frame, Math.max(left, lastX - 18), top + 12);
		}
	}

	function getFrameLabelStride(frameCount) {
		if (frameCount <= 12) return 1;
		if (frameCount <= 24) return 2;
		if (frameCount <= 48) return 4;
		if (frameCount <= 96) return 8;
		if (frameCount <= 180) return 12;
		return 20;
	}

	function resolveChartSelection(frames, selectedFrameStart, selectedFrameEnd) {
		if (!frames || !frames.length) return { startIndex: null, endIndex: null };
		const defaultIndex = frames.length - 1;
		if (selectedFrameStart == null || selectedFrameEnd == null) return { startIndex: defaultIndex, endIndex: defaultIndex };
		let startIndex = findFrameEntryIndex(frames, selectedFrameStart);
		let endIndex = findFrameEntryIndex(frames, selectedFrameEnd);
		if (startIndex < 0) startIndex = defaultIndex;
		if (endIndex < 0) endIndex = startIndex;
		if (startIndex > endIndex) {
			const swap = startIndex;
			startIndex = endIndex;
			endIndex = swap;
		}
		return { startIndex: startIndex, endIndex: endIndex };
	}

	function drawSeries(values, maxValue, left, top, plotWidth, plotHeight, color, field) {
		chartContext.strokeStyle = color;
		chartContext.lineWidth = 2;
		chartContext.beginPath();
		for (let index = 0; index < values.length; index += 1) {
			const x = left + (values.length <= 1 ? 0 : (plotWidth * index / (values.length - 1)));
			const ratio = maxValue > 0 ? values[index][field] / maxValue : 0;
			const y = top + plotHeight - (plotHeight * ratio);
			if (index === 0) chartContext.moveTo(x, y);
			else chartContext.lineTo(x, y);
		}
		chartContext.stroke();
	}

	function drawSelectionMarkers(values, left, top, plotWidth, plotHeight, maxDrawCalls, maxQuads, selection) {
		if (!values || !values.length || selection.startIndex == null || selection.endIndex == null) return;
		for (let index = selection.startIndex; index <= selection.endIndex; index += 1) {
			const x = frameIndexToChartX(index, values.length, left, plotWidth);
			drawChartPoint(x, valueToChartY(values[index].drawCalls, maxDrawCalls, top, plotHeight), "#7dd6ff");
			drawChartPoint(x, valueToChartY(values[index].quads, maxQuads, top, plotHeight), "#ffcb6b");
		}
	}

	function drawChartPoint(x, y, color) {
		chartContext.fillStyle = color;
		chartContext.beginPath();
		chartContext.arc(x, y, 3.5, 0, Math.PI * 2);
		chartContext.fill();
	}

	function frameIndexToChartX(index, valueCount, left, plotWidth) {
		return left + (valueCount <= 1 ? 0 : (plotWidth * index / (valueCount - 1)));
	}

	function valueToChartY(value, maxValue, top, plotHeight) {
		const ratio = maxValue > 0 ? value / maxValue : 0;
		return top + plotHeight - (plotHeight * ratio);
	}

	function handleChartPointerDown(event) {
		const session = getSelectedSession();
		if (!session || !chartState.visibleFrames.length) return;
		const frameEntry = pickFrameEntryFromChartEvent(chartState.visibleFrames, event);
		if (!frameEntry) return;
		lockFrameWindowToCurrentView(session);
		chartState.dragging = true;
		chartState.startFrame = frameEntry.frame;
		chartState.endFrame = frameEntry.frame;
		session.selectedFrameStart = frameEntry.frame;
		session.selectedFrameEnd = frameEntry.frame;
		updateSelectedFrameSnapshot(session);
		session.selectedDrawFrame = null;
		session.selectedDrawIndex = null;
		chartJumpInput.value = String(frameEntry.frame);
		render();
	}

	function handleChartPointerMove(event) {
		if (!chartState.dragging) return;
		const session = getSelectedSession();
		if (!session || !chartState.visibleFrames.length) return;
		const frameEntry = pickFrameEntryFromChartEvent(chartState.visibleFrames, event);
		if (!frameEntry) return;
		chartState.endFrame = frameEntry.frame;
		session.selectedFrameStart = chartState.startFrame;
		session.selectedFrameEnd = chartState.endFrame;
		updateSelectedFrameSnapshot(session);
		session.selectedDrawFrame = null;
		session.selectedDrawIndex = null;
		render();
	}

	function handleChartPointerUp() {
		if (!chartState.dragging) return;
		chartState.dragging = false;
		chartState.startFrame = null;
		chartState.endFrame = null;
	}

	function handleChartPointerLeave() {
		handleChartPointerUp();
	}

	function pickFrameEntryFromChartEvent(frames, event) {
		if (!frames || !frames.length || !event) return null;
		const rect = chartCanvas.getBoundingClientRect();
		if (!rect || rect.width <= 0) return null;
		const left = 44;
		const plotWidth = chartCanvas.width - left - 18;
		const x = ((event.clientX - rect.left) / rect.width) * chartCanvas.width;
		const relative = Math.max(0, Math.min(plotWidth, x - left));
		const ratio = plotWidth > 0 ? relative / plotWidth : 0;
		const index = Math.round(ratio * Math.max(0, frames.length - 1));
		return frames[Math.max(0, Math.min(frames.length - 1, index))] || null;
	}

	function findFrameEntryIndex(frames, frameNumber) {
		for (let index = 0; index < frames.length; index += 1) {
			if (Number(frames[index].frame) === Number(frameNumber)) return index;
		}
		return -1;
	}

	function setStatus(text, kind) {
		state.connectionText = text;
		state.connectionKind = kind || "offline";
		liveStatus.textContent = text;
		liveStatus.classList.remove("live", "offline", "ready");
		liveStatus.classList.add(state.connectionKind);
		setElementTooltip(liveStatus, "Profiler connection state.\nReady means the viewer is waiting for a telemetry runtime.\nLive means a session is actively streaming.\nCurrent state: " + text);
	}

	function normalizeRuntimeId(value) {
		if (value == null) return null;
		const normalized = String(value).trim();
		return normalized.length ? normalized : null;
	}

	function prettySessionStatus(status) {
		switch (status) {
			case "active": return "In Progress";
			case "paused": return "Paused";
			case "stopped": return "Stopped";
			case "completed": return "Completed";
			case "loaded": return "Loaded";
			default: return "Waiting";
		}
	}

	function prettySourceType(sourceType) {
		return sourceType === "live" ? "Live Capture" : "Loaded Session";
	}

	function describeCaptureMode() {
		switch (state.captureMode) {
			case "ready": return "ready";
			case "active": return "active";
			case "paused": return "paused";
			case "stopped": return "stopped";
			default: return "idle";
		}
	}

	function formatWallClockMs(ms) {
		if (ms == null) return "time unknown";
		const millis = Number(ms);
		if (!Number.isFinite(millis)) return "time unknown";
		try { return DATE_TIME_FORMATTER.format(new Date(millis)); }
		catch (_error) { return "time unknown"; }
	}

	function formatElapsedUs(tsUs, baseTsUs) {
		const current = Number(tsUs);
		if (!Number.isFinite(current)) return "time unknown";
		const base = Number(baseTsUs);
		const seconds = Number.isFinite(base) ? Math.max(0, (current - base) / 1000000) : current / 1000000;
		if (!Number.isFinite(seconds)) return "time unknown";
		if (seconds < 1) return "+" + seconds.toFixed(3) + "s";
		if (seconds < 10) return "+" + seconds.toFixed(2) + "s";
		if (seconds < 60) return "+" + seconds.toFixed(1) + "s";
		const minutes = Math.floor(seconds / 60);
		const remainder = seconds - (minutes * 60);
		return "+" + minutes + "m " + remainder.toFixed(remainder >= 10 ? 0 : 1) + "s";
	}

	function formatSessionStart(session) {
		if (session && session.startedAtMs != null) return formatWallClockMs(session.startedAtMs);
		if (session && session.createdAtMs != null) return formatWallClockMs(session.createdAtMs);
		if (session && session.startedTsUs != null) return formatElapsedUs(session.startedTsUs, session.startedTsUs);
		return "time unknown";
	}

	function formatSessionEnd(session) {
		if (session && session.endedAtMs != null) return formatWallClockMs(session.endedAtMs);
		if (session && session.endedTsUs != null) return formatElapsedUs(session.endedTsUs, session.startedTsUs);
		return "time unknown";
	}

	function formatSessionActivity(session) {
		if (session && session.endedAtMs != null) return formatWallClockMs(session.endedAtMs);
		if (session && session.lastRecordTsUs != null) return formatElapsedUs(session.lastRecordTsUs, session.startedTsUs);
		return "time unknown";
	}

	function resolveInitialTraceApi() {
		const params = new URLSearchParams(window.location.search || "");
		return (params.get("traceApi") || "").trim();
	}

	function resolveInitialStatusApi() {
		const traceApi = resolveInitialTraceApi();
		return traceApi ? traceApi.replace("/poll", "/status") : "";
	}

	function buildRecordKey(record, sourceType, liveSessionKey) {
		const runtimeId = record.runtimeId != null ? String(record.runtimeId) : "runtime";
		const seq = record.seq != null ? String(record.seq) : "seq";
		const tsUs = record.tsUs != null ? String(record.tsUs) : "ts";
		const stream = record.stream != null ? String(record.stream) : "stream";
		const kind = record.kind != null ? String(record.kind) : "kind";
		const scope = sourceType === "live" && liveSessionKey ? String(liveSessionKey) : "default";
		return scope + ":" + runtimeId + ":" + seq + ":" + tsUs + ":" + stream + ":" + kind;
	}

	function safeMetric(value) {
		return value == null ? "-" : String(value);
	}

	function setElementTooltip(element, text) {
		if (!element) return;
		if (text == null || text === "") element.removeAttribute("title");
		else element.setAttribute("title", String(text));
	}

	function tooltipAttr(text) {
		if (text == null || text === "") return "";
		return " title=\"" + escapeHtml(text) + "\"";
	}

	function prettyJson(value) {
		try { return JSON.stringify(value, null, 2); }
		catch (_error) { return String(value); }
	}

	function escapeHtml(text) {
		return String(text)
			.replace(/&/g, "&amp;")
			.replace(/</g, "&lt;")
			.replace(/>/g, "&gt;")
			.replace(/\"/g, "&quot;");
	}

	function createDateTimeFormatter() {
		try {
			return new Intl.DateTimeFormat(undefined, {
				dateStyle: "medium",
				timeStyle: "medium"
			});
		} catch (_error) {
			return { format: function (date) { return date.toLocaleString(); } };
		}
	}
})();
