// Draws the same scenes with two checkouts of Graphaxe and says what differs:
//
//     node tests/bench/compare.js <old checkout> <new checkout> [--native hl|windows] [--no-web] [--frames 60] [--scenes ground,crowd] [--out bin/bench/result.json]
//
// Both sides are in one run and take turns frame by frame, so that whatever else the PC does falls on both. Counts don't
// depend on that at all. Times are of the CPU alone, in milliseconds: the best, the middle and the worst frame.
// In a browser everything is done twice, the second time with the CPU slowed 6 times, as on a cheap phone.
"use strict";

const fs = require("fs");
const path = require("path");
const crypto = require("crypto");
const { spawn, spawnSync } = require("child_process");
const { pathToFileURL } = require("url");
const { findBrowser, makeProfile, waitForFile, endBrowser } = require("../run-browser.js");

// No scene is timed for longer than this in milliseconds, but for a least number of frames: some take a second a frame when slowed.
const WIDTH = 1280, HEIGHT = 720, WARM = 12, LONGEST = 500, LEAST = 3;
// Turned, added particles come out a little differently from one time to the next with the same source too: 2 to 4 pixels a frame.
const SAME = 16;
const args = process.argv.slice(2), options = { frames: "60", out: "bin/bench/result.json", scenes: "ground,crowd,lights,interface,particles,walk" }, checkouts = [];
for (let i = 0; i < args.length; i++) {
	if (args[i] === "--no-web") options.noWeb = true;
	else if (args[i].startsWith("--")) options[args[i].slice(2)] = args[++i];
	else checkouts.push(path.resolve(args[i]));
}
if (checkouts.length !== 2) {
	console.error("Give two checkouts: node tests/bench/compare.js <old> <new>");
	process.exit(2);
}
const tests = path.resolve(__dirname, ".."), root = path.resolve("bin/bench"), scenes = options.scenes.split(","), MODES = ["STANDARD", "ADVANCED"], frames = +options.frames;

// --- Building: only what changed since it was last built

function stamp(folders, extra) {
	const hash = crypto.createHash("sha1").update(extra);
	const walk = (folder) => {
		for (const entry of fs.readdirSync(folder, { withFileTypes: true })) {
			const file = path.join(folder, entry.name);
			if (entry.isDirectory()) walk(file);
			else if (!file.endsWith(".js")) hash.update(file + fs.statSync(file).mtimeMs);
		}
	};
	folders.forEach(walk);
	return hash.digest("hex");
}

let building = 0;

function build(side, kind, command, params) {
	const out = path.join(root, kind + "-" + "ab"[side]), mark = path.join(out, "stamp.txt");
	fs.mkdirSync(out, { recursive: true });
	const now = stamp([path.join(checkouts[side], "src"), path.join(tests, "scenes"), path.join(tests, "bench"), path.join(tests, "support")], params(out).join(" "));
	if (fs.existsSync(mark) && fs.readFileSync(mark, "utf8") === now) return out;
	console.log(`Building ${kind} against ${checkouts[side]}`);
	const from = Date.now();
	const done = spawnSync(command, params(out), { encoding: "utf8", maxBuffer: 1 << 28 });
	if (done.status !== 0) {
		console.error(((done.stdout || "") + (done.stderr || "")).split("\n").filter((line) => !line.includes("WDeprecated")).slice(0, 40).join("\n"));
		throw new Error("It doesn't build against " + checkouts[side]);
	}
	fs.writeFileSync(mark, now);
	building += Date.now() - from;
	return out;
}

// --- Numbers

function summed(times) {
	const sorted = times.slice().sort((a, b) => a - b), round = (x) => Math.round(x * 1000) / 1000;
	return { best: round(sorted[0]), middle: round(sorted[sorted.length >> 1]), worst: round(sorted[sorted.length - 1]), average: round(times.reduce((sum, one) => sum + one, 0) / times.length) };
}

/** Of the frames counted: the first apart, for it sends everything, and the most and the sum of the rest. */
function counted(all) {
	const rest = all.slice(1), most = (name) => Math.max(...rest.map((one) => one[name]));
	return {
		draws: most("draws"), quads: most("quads"), pages: most("pages"), textureMemory: most("textureMemory"),
		firstTextureBytes: all[0].textureBytes, textureBytes: rest.reduce((sum, one) => sum + one.textureBytes, 0), worstTextureBytes: most("textureBytes"), vertexBytes: most("vertexBytes")
	};
}

// --- In a browser

/** Runs in the page. `rate` is how much slower the CPU is made, for the frames that are timed alone: scenes are made at full speed. */
async function play(scenes, modes, frames, warm, width, height, counting, longest, least, rate) {
	const results = {}, players = window.sides.map((make) => make(width, height));
	const pace = (slower) => rate === 1 ? null : new Promise((resolve) => {
		window.paced = resolve;
		window.setPace(String(slower));
	});
	for (const scene of scenes) for (const mode of modes) {
		const result = (results[scene + " " + mode] = { sides: players.map(() => ({ times: [], counts: [] })), differing: 0 });
		players.forEach((player) => player.begin(scene, mode === "ADVANCED"));
		if (!counting) players.forEach((player) => player.stopCounting());
		let from = performance.now();
		for (let n = 0; n < warm + frames; n++) {
			if (n === warm) {
				await pace(rate);
				from = performance.now();
			}
			if (!counting && n >= warm + least && performance.now() - from > longest) break;
			for (const i of n % 2 ? [1, 0] : [0, 1]) {
				const took = players[i].frame();
				if (counting) result.sides[i].counts.push(players[i].last);
				else if (n >= warm) result.sides[i].times.push(took);
			}
			// Lets the browser do what it has put off
			if (n % 10 === 9) await new Promise((resolve) => setTimeout(resolve, 0));
		}
		if (counting) {
			const [a, b] = players.map((player) => new Uint8Array(player.picture().b.buffer));
			for (let at = 0; at < a.length; at += 4) for (let k = 0; k < 3; k++) if (Math.abs(a[at + k] - b[at + k]) > 3) {
				result.differing++;
				break;
			}
		}
		await pace(1);
		players.forEach((player) => player.end());
	}
	return results;
}

async function web() {
	const defines = ["graphaxe_generated_project_runtime", "html5", "tools", "web", "lime-webgl", "lime-canvas", "lime-dom", "lime-howlerjs"];
	const outs = [0, 1].map((side) => build(side, "web", "haxe", (out) => ["-cp", path.join(checkouts[side], "src"), "-cp", tests, "-lib", "lime", "-lib", "emitter",
		...defines.flatMap((name) => ["-D", name]), "-main", "bench.WebBench", "-js", path.join(out, "bench.js")]));
	const page = path.join(root, "bench.html");
	fs.writeFileSync(page, `<!doctype html><meta charset="utf-8"><title>Graphaxe bench</title>${outs.map((out) => `<script src="${path.basename(out)}/bench.js"></script>`).join("")}`);
	const profile = makeProfile("bench");
	const browser = spawn(findBrowser(), ["--headless=new", "--no-first-run", "--no-default-browser-check", "--remote-debugging-port=0", `--user-data-dir=${profile}`, "about:blank"], { stdio: "ignore" });
	try {
		const portFile = path.join(profile, "DevToolsActivePort");
		await waitForFile(portFile, 30000);
		const port = fs.readFileSync(portFile, "utf8").split("\n")[0].trim(), targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
		const socket = new WebSocket(targets.find((one) => one.type === "page").webSocketDebuggerUrl), waiting = new Map(), loaded = {};
		loaded.done = new Promise((resolve) => (loaded.resolve = resolve));
		await new Promise((resolve, reject) => {
			socket.addEventListener("open", resolve);
			socket.addEventListener("error", reject);
		});
		let id = 0;
		socket.addEventListener("message", (event) => {
			const message = JSON.parse(event.data);
			if (message.method === "Page.loadEventFired") loaded.resolve();
			if (message.method === "Runtime.bindingCalled") send("Emulation.setCPUThrottlingRate", { rate: +message.params.payload }).then(() => send("Runtime.evaluate", { expression: "window.paced()" }));
			if (message.method === "Runtime.exceptionThrown") console.error("In the page: " + (message.params.exceptionDetails.exception || {}).description);
			if (waiting.has(message.id)) waiting.get(message.id)(message);
		});
		const send = (method, params = {}) => new Promise((resolve, reject) => {
			waiting.set(++id, (message) => (message.error ? reject(new Error(message.error.message)) : resolve(message.result)));
			socket.send(JSON.stringify({ id, method, params }));
		});
		const run = async (count, counting, warm, rate = 1) => {
			const said = await send("Runtime.evaluate", { expression: `(${play})(${JSON.stringify(scenes)}, ${JSON.stringify(MODES)}, ${count}, ${warm}, ${WIDTH}, ${HEIGHT}, ${counting}, ${LONGEST}, ${LEAST}, ${rate})`, awaitPromise: true, returnByValue: true });
			if (said.exceptionDetails) throw new Error((said.exceptionDetails.exception || {}).description || said.exceptionDetails.text);
			return said.result.value;
		};
		await send("Runtime.enable");
		await send("Page.enable");
		await send("Runtime.addBinding", { name: "setPace" });
		await send("Page.navigate", { url: pathToFileURL(page).href });
		await loaded.done;
		const began = Date.now(), counts = await run(Math.ceil(frames / 2), true, 0), counting = Date.now(), times = await run(frames, false, WARM), timed = Date.now();
		const slow = await run(Math.ceil(frames / 6), false, 2, 6), result = {};
		socket.close();
		console.log(`Counting took ${Math.round((counting - began) / 1000)} s, timing ${Math.round((timed - counting) / 1000)} s, timing slowed ${Math.round((Date.now() - timed) / 1000)} s`);
		for (const name in counts) result[name] = {
			samePicture: counts[name].differing <= SAME, differingPixels: counts[name].differing,
			sides: [0, 1].map((i) => ({ ...counted(counts[name].sides[i].counts), ms: summed(times[name].sides[i].times), msSlowed: summed(slow[name].sides[i].times) }))
		};
		return result;
	} finally {
		await endBrowser(browser, profile);
	}
}

// --- As two programs

class Program {
	constructor(file) {
		this.child = spawn(file, [], { cwd: path.dirname(file), stdio: ["pipe", "pipe", "inherit"], windowsHide: true });
		// Not as arguments: HashLink takes the first for a program to run
		this.child.stdin.write(`size ${WIDTH} ${HEIGHT}\n`);
		this.waiting = [];
		this.lines = [];
		let text = "";
		this.child.stdout.on("data", (data) => {
			text += data;
			const parts = text.split("\n");
			text = parts.pop();
			for (const line of parts) if (line.startsWith("> ")) {
				const said = JSON.parse(line.slice(2));
				if (this.waiting.length) this.waiting.shift().resolve(said);
				else this.lines.push(said);
			}
		});
		this.child.on("exit", (code) => {
			this.over = new Error(`${file} ended with ${code}`);
			this.waiting.forEach((one) => one.reject(this.over));
		});
	}

	answer() {
		if (this.lines.length) return Promise.resolve(this.lines.shift());
		if (this.over) return Promise.reject(this.over);
		return new Promise((resolve, reject) => this.waiting.push({ resolve, reject }));
	}

	ask(line) {
		this.child.stdin.write(line + "\n");
		return this.answer();
	}
}

async function native(target) {
	const folder = target === "hl" ? "hl" : "windows";
	const outs = [0, 1].map((side) => build(side, target, "haxelib", (out) => ["run", "lime", "build", path.join(tests, "bench"), target, `-Dcheckout=${checkouts[side].replace(/\\/g, "/")}`, `-Dout=${out.replace(/\\/g, "/")}`]));
	const programs = outs.map((out) => new Program(path.join(out, folder, "bin", "bench.exe"))), result = {}, both = (line) => Promise.all(programs.map((one) => one.ask(line)));
	try {
		result.card = (await programs[0].answer()).ready;
		await programs[1].answer();
		for (const scene of scenes) for (const mode of MODES) {
			await both(`begin ${scene} ${mode}`);
			const counts = [[], []], times = [[], []];
			for (let n = 0; n < WARM + frames; n++) for (const i of n % 2 ? [1, 0] : [0, 1]) {
				const said = await programs[i].ask("frame");
				counts[i].push(said.counts);
				if (n >= WARM) times[i].push(said.ms);
			}
			const pictures = outs.map((out) => path.join(out, "picture.bin"));
			await Promise.all(programs.map((one, i) => one.ask("picture " + pictures[i])));
			const [a, b] = pictures.map((file) => fs.readFileSync(file));
			let differing = 0;
			for (let at = 0; at < a.length; at += 4) if ([0, 1, 2].some((k) => Math.abs(a[at + k] - b[at + k]) > 3)) differing++;
			result[scene + " " + mode] = {
				samePicture: differing <= SAME, differingPixels: differing,
				sides: [0, 1].map((i) => {
					const { draws, quads, pages } = counted(counts[i]);
					return { draws, quads, pages, ms: summed(times[i]) };
				})
			};
			await both("end");
		}
	} finally {
		programs.forEach((one) => one.child.stdin.end("quit\n"));
	}
	return result;
}

// --- And what came of it

function shown(title, result) {
	const pair = (sides, get) => sides.map(get).join(" > "), kb = (bytes) => Math.round(bytes / 1024) + " KB";
	console.log(`\n${title}: old > new`);
	for (const name in result) {
		const one = result[name];
		if (!one.sides) continue;
		console.log(`${name.padEnd(20)} draws ${pair(one.sides, (s) => s.draws)}, pages ${pair(one.sides, (s) => s.pages)}` +
			(one.sides[0].vertexBytes === undefined ? "" : `, textures sent ${pair(one.sides, (s) => kb(s.firstTextureBytes + s.textureBytes))}, held ${pair(one.sides, (s) => kb(s.textureMemory))}, vertices ${pair(one.sides, (s) => kb(s.vertexBytes))}`) +
			`, ms ${pair(one.sides, (s) => `${s.ms.best}/${s.ms.middle}/${s.ms.worst}${s.msSlowed ? "" : ` (average ${s.ms.average.toFixed(1)})`}`)}` + (one.sides[0].msSlowed ? `, slowed ${pair(one.sides, (s) => `${s.msSlowed.best}/${s.msSlowed.middle}/${s.msSlowed.worst}`)}` : "") +
			(one.samePicture ? "" : `, THE PICTURES DIFFER in ${one.differingPixels} pixels`));
	}
}

async function main() {
	const commit = (folder) => (spawnSync("git", ["-C", folder, "describe", "--always", "--dirty"], { encoding: "utf8" }).stdout || "").trim();
	const result = { when: new Date().toISOString(), width: WIDTH, height: HEIGHT, frames, checkouts: checkouts.map((folder) => ({ folder, commit: commit(folder) })) };
	const from = Date.now();
	if (!options.noWeb) shown("In a browser", (result.web = await web()));
	if (options.native) shown(`Native, ${options.native}`, (result.native = await native(options.native)));
	fs.mkdirSync(path.dirname(path.resolve(options.out)), { recursive: true });
	fs.writeFileSync(options.out, JSON.stringify(result, null, "\t"));
	console.log(`\nTook ${Math.round((Date.now() - from - building) / 1000)} s, and ${Math.round(building / 1000)} s to build. Written to ${options.out}`);
}

main().then(() => process.exit(0), (error) => {
	console.error(error.message);
	process.exit(1);
});
