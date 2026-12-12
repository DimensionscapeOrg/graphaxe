const fs = require("fs");
const path = require("path");
const vscode = require("vscode");

const DEFAULT_TARGETS = ["windows", "html5", "hl"];

function activate(context) {
	context.subscriptions.push(
		vscode.commands.registerCommand("graphaxe.resolveCurrentLimeTarget", async () => {
			return await getPreferredBuildTarget();
		}),
		vscode.commands.registerCommand("graphaxe.runCurrentTarget", async () => {
			await startCurrentTarget(false);
		}),
		vscode.commands.registerCommand("graphaxe.debugCurrentTarget", async () => {
			await startCurrentTarget(true);
		}),
		vscode.commands.registerCommand("graphaxe.buildCurrentTarget", async () => {
			const target = await getPreferredBuildTarget();
			await executeWorkspaceTask("Graphaxe: Build Current Lime Target", { command: "build", target });
		}),
		vscode.commands.registerCommand("graphaxe.syncProject", async () => {
			await executeWorkspaceTask("Graphaxe: Sync Generated Sources", { command: "sync" });
		}),
		vscode.commands.registerCommand("graphaxe.explainProject", async () => {
			await executeWorkspaceTask("Graphaxe: Explain Project", { command: "explain" });
		}),
		vscode.commands.registerCommand("graphaxe.exportProjectXml", async () => {
			await executeWorkspaceTask("Graphaxe: Export Generated XML", { command: "export-xml" });
		}),
		vscode.commands.registerCommand("graphaxe.buildProject", async () => {
			const target = await selectBuildTarget();
			if (!target) {
				return;
			}

			await executeWorkspaceTask(`Graphaxe: Build ${target}`, { command: "build", target });
		}),
		vscode.commands.registerCommand("graphaxe.openGeneratedProjectXml", async () => {
			const workspaceRoot = getWorkspaceRoot();
			if (!workspaceRoot) {
				vscode.window.showErrorMessage("Graphaxe commands require an open workspace folder.");
				return;
			}

			const generatedXml = path.join(workspaceRoot, ".aedifex", "graphaxe", "project.xml");
			if (!fs.existsSync(generatedXml)) {
				vscode.window.showWarningMessage("No generated .aedifex/graphaxe/project.xml found yet. Run Graphaxe: Export Generated XML first.");
				return;
			}

			const document = await vscode.workspace.openTextDocument(generatedXml);
			await vscode.window.showTextDocument(document);
		}),
		vscode.tasks.registerTaskProvider("graphaxe", new GraphaxeTaskProvider())
	);
}

function deactivate() {}

class GraphaxeTaskProvider {
	provideTasks() {
		const workspaceRoot = getWorkspaceRoot();
		if (!workspaceRoot) {
			return [];
		}

		const tasks = [
			createTask(workspaceRoot, "Graphaxe: Build Current Lime Target", { command: "build" }),
			createTask(workspaceRoot, "Graphaxe: Sync Generated Sources", { command: "sync" }),
			createTask(workspaceRoot, "Graphaxe: Explain Project", { command: "explain" }),
			createTask(workspaceRoot, "Graphaxe: Export Generated XML", { command: "export-xml" })
		];

		for (const target of getCommonTargets()) {
			tasks.push(createTask(workspaceRoot, `Graphaxe: Build ${target}`, { command: "build", target }));
		}

		return tasks;
	}

	resolveTask(task) {
		const workspaceRoot = getWorkspaceRoot();
		if (!workspaceRoot) {
			return undefined;
		}

		const definition = task.definition || {};
		if (definition.type !== "graphaxe" || !definition.command) {
			return undefined;
		}

		return createTask(workspaceRoot, task.name, definition);
	}
}

function getWorkspaceRoot() {
	const folders = vscode.workspace.workspaceFolders;
	if (!folders || folders.length === 0) {
		return null;
	}

	return folders[0].uri.fsPath;
}

function getCommonTargets() {
	const configuredTargets = vscode.workspace.getConfiguration("graphaxe").get("commonTargets", DEFAULT_TARGETS);
	const seen = new Set();
	const result = [];
	for (const value of configuredTargets || []) {
		if (typeof value !== "string") {
			continue;
		}

		const target = value.trim();
		if (target.length === 0 || seen.has(target)) {
			continue;
		}

		seen.add(target);
		result.push(target);
	}

	return result.length > 0 ? result : DEFAULT_TARGETS.slice();
}

async function selectBuildTarget() {
	const defaultTarget = await getPreferredBuildTarget();
	const targets = getCommonTargets();
	const picks = targets.map((target) => ({
		label: target,
		description: target === defaultTarget ? "Default" : ""
	}));
	const selected = await vscode.window.showQuickPick(picks, {
		placeHolder: "Select a Graphaxe build target"
	});
	return selected ? selected.label : null;
}

async function executeWorkspaceTask(name, definition) {
	const workspaceRoot = getWorkspaceRoot();
	if (!workspaceRoot) {
		vscode.window.showErrorMessage("Graphaxe commands require an open workspace folder.");
		return;
	}

	const task = createTask(workspaceRoot, name, definition);
	await vscode.tasks.executeTask(task);
}

async function startCurrentTarget(debugMode) {
	const workspaceRoot = getWorkspaceRoot();
	if (!workspaceRoot) {
		vscode.window.showErrorMessage("Graphaxe commands require an open workspace folder.");
		return;
	}

	const target = await getPreferredBuildTarget();
	const configuration = createDebugConfiguration(workspaceRoot, target);
	if (!configuration) {
		vscode.window.showErrorMessage(`The current Lime target '${target}' does not have a Graphaxe run/debug launcher yet.`);
		return;
	}

	await vscode.debug.startDebugging(undefined, configuration, { noDebug: !debugMode });
}

function createDebugConfiguration(workspaceRoot, target) {
	switch ((target || "").toLowerCase()) {
		case "html5":
			return {
				name: "Graphaxe Current Target",
				type: "msedge",
				request: "launch",
				file: path.join(workspaceRoot, "bin", "html5", "bin", "index.html"),
				webRoot: path.join(workspaceRoot, "bin", "html5", "bin"),
				preLaunchTask: "Graphaxe: Build Current Lime Target"
			};
		case "windows":
			const appFile = readAppFileStem(workspaceRoot);
			return {
				name: "Graphaxe Current Target",
				type: "cppvsdbg",
				request: "launch",
				program: path.join(workspaceRoot, "bin", "windows", "bin", `${appFile}.exe`),
				cwd: path.join(workspaceRoot, "bin", "windows", "bin"),
				console: "integratedTerminal",
				stopAtEntry: false,
				preLaunchTask: "Graphaxe: Build Current Lime Target"
			};
		default:
			return null;
	}
}

function readAppFileStem(workspaceRoot) {
	const candidates = [
		path.join(workspaceRoot, ".aedifex", "graphaxe", "project.xml"),
		path.join(workspaceRoot, "project.xml")
	];

	for (const candidate of candidates) {
		if (!fs.existsSync(candidate)) {
			continue;
		}

		const content = fs.readFileSync(candidate, "utf8");
		const match = content.match(/<app\b[^>]*\bfile="([^"]+)"/);
		if (match && match[1] && match[1].trim().length > 0) {
			return match[1].trim();
		}
	}

	return path.basename(workspaceRoot);
}

function createTask(workspaceRoot, name, definition) {
	const sanitizedDefinition = {
		type: "graphaxe",
		command: definition.command,
		target: definition.target,
		cwd: definition.cwd,
		args: Array.isArray(definition.args) ? definition.args.slice() : []
	};
	const execution = createExecution(workspaceRoot, sanitizedDefinition);
	const task = new vscode.Task(sanitizedDefinition, vscode.TaskScope.Workspace, name, "graphaxe", execution, []);
	if (sanitizedDefinition.command === "build") {
		task.group = vscode.TaskGroup.Build;
	}

	return task;
}

function createExecution(workspaceRoot, definition) {
	const tool = resolveTool(workspaceRoot, definition.cwd);
	const args = [definition.command];
	args.push("--cwd", tool.projectCwd);
	if (definition.command === "build") {
		args.push(definition.target || vscode.workspace.getConfiguration("graphaxe").get("defaultBuildTarget", "windows"));
	}

	for (const argument of definition.args || []) {
		args.push(argument);
	}

	return new vscode.ProcessExecution(tool.command, tool.baseArgs.concat(args), { cwd: tool.cwd });
}

async function getPreferredBuildTarget() {
	const activeLimeTarget = await getActiveLimeTaskTarget();
	if (activeLimeTarget) {
		return activeLimeTarget;
	}

	const limeTarget = vscode.workspace.getConfiguration("lime").get("defaultTargetConfiguration", "");
	if (typeof limeTarget === "string" && limeTarget.trim().length > 0) {
		return normalizeTargetLabel(limeTarget);
	}

	return vscode.workspace.getConfiguration("graphaxe").get("defaultBuildTarget", "windows");
}

async function getActiveLimeTaskTarget() {
	try {
		const tasks = await vscode.tasks.fetchTasks({ type: "lime" });
		const activeBuildTask = tasks.find((task) => task && task.name === "build (active configuration)" && task.source === "lime");
		if (!activeBuildTask || !activeBuildTask.execution) {
			return null;
		}

		const commandLine = typeof activeBuildTask.execution.commandLine === "string"
			? activeBuildTask.execution.commandLine
			: null;
		if (!commandLine) {
			return null;
		}

		const parsed = parseLimeBuildTarget(commandLine);
		return parsed || null;
	} catch (_) {
		return null;
	}
}

function parseLimeBuildTarget(commandLine) {
	const tokens = tokenizeCommandLine(commandLine);
	const buildIndex = tokens.findIndex((token) => token.toLowerCase() === "build");
	if (buildIndex < 0 || buildIndex + 1 >= tokens.length) {
		return null;
	}

	let index = buildIndex + 1;
	if (index < tokens.length && looksLikeProjectFile(tokens[index])) {
		index++;
	}

	if (index >= tokens.length) {
		return null;
	}

	return normalizeTargetLabel(tokens[index]);
}

function looksLikeProjectFile(token) {
	const lower = token.toLowerCase();
	return lower.endsWith(".xml") || lower.endsWith(".hxp") || lower.endsWith(".lime");
}

function normalizeTargetLabel(value) {
	const normalized = String(value || "").trim().toLowerCase();
	if (normalized.length === 0) {
		return "windows";
	}

	const slashIndex = normalized.indexOf("/");
	const base = slashIndex >= 0 ? normalized.substring(0, slashIndex).trim() : normalized;
	const collapsed = base.replace(/\s+/g, "");
	switch (collapsed) {
		case "html5":
		case "windows":
		case "hl":
		case "mac":
		case "linux":
		case "android":
		case "air":
		case "flash":
		case "emscripten":
		case "electron":
		case "neko":
			return collapsed;
		default:
			return collapsed;
	}
}

function tokenizeCommandLine(commandLine) {
	const tokens = [];
	const pattern = /"([^"]*)"|[^\s]+/g;
	let match;
	while ((match = pattern.exec(commandLine)) !== null) {
		tokens.push(match[1] !== undefined ? match[1] : match[0]);
	}
	return tokens;
}

function resolveTool(workspaceRoot, projectCwdSetting) {
	const projectCwd = resolveProjectCwd(workspaceRoot, projectCwdSetting);
	const preferWorkspaceSource = vscode.workspace.getConfiguration("graphaxe").get("useWorkspaceSourceTool", true);
	const localToolPath = path.join(workspaceRoot, "src", "gx", "tools", "Run.hx");
	if (preferWorkspaceSource && fs.existsSync(localToolPath)) {
		return {
			command: "haxe",
			baseArgs: ["-cp", "src", "-lib", "openfl", "--run", "gx.tools.Run"],
			cwd: workspaceRoot,
			projectCwd
		};
	}

	return {
		command: "haxelib",
		baseArgs: ["run", "graphaxe"],
		cwd: projectCwd,
		projectCwd
	};
}

function resolveProjectCwd(workspaceRoot, projectCwdSetting) {
	if (!projectCwdSetting || typeof projectCwdSetting !== "string" || projectCwdSetting.trim().length === 0) {
		return workspaceRoot;
	}

	if (path.isAbsolute(projectCwdSetting)) {
		return projectCwdSetting;
	}

	return path.join(workspaceRoot, projectCwdSetting);
}

module.exports = {
	activate,
	deactivate
};
