// Compiles every sample against the sources beside this file, without writing a program: node tests/samples.js [names]
// Each is copied to bin/samples and its asset classes are generated there, so nothing in samples/ changes. `graphaxe build`
// would take Graphaxe from haxelib, which can be another checkout.
"use strict";

const fs = require("fs");
const path = require("path");
const { spawnSync } = require("child_process");

const root = path.resolve(__dirname, "..");
const samples = path.join(root, "samples");
const out = path.join(root, "bin", "samples");
const MADE = new Set(["bin", ".graphaxe", "export"]);

function haxe(args) {
	const run = spawnSync("haxe", args, { cwd: root, encoding: "utf8", maxBuffer: 1 << 28 });
	if (run.error) throw run.error;
	const said = (run.stdout + run.stderr).split(/\r?\n/).filter((line) => line && !line.includes("(WDeprecated"));
	return { ok: run.status === 0, said };
}

const all = fs.readdirSync(samples).filter((name) => fs.existsSync(path.join(samples, name, "Graphaxe.hx")));
const names = process.argv.length > 2 ? process.argv.slice(2) : all;
let failed = 0;
for (const name of names) {
	if (!all.includes(name)) {
		console.log(`${name}: there is no such sample, only ${all.join(", ")}`);
		failed++;
		continue;
	}
	const start = Date.now();
	const copy = path.join(out, name);
	fs.rmSync(copy, { recursive: true, force: true });
	fs.cpSync(path.join(samples, name), copy, { recursive: true, filter: (from) => !MADE.has(path.basename(from)) });
	let run = haxe(["-cp", "src", "--run", "gx.tools.Run", "sync", "--cwd", copy]);
	if (run.ok) {
		run = haxe(["-cp", "src", "-cp", copy, "-cp", path.join(copy, "src"), "-cp", path.join(copy, ".graphaxe", "generated"),
			"-lib", "lime", "-lib", "emitter", "-D", "graphaxe_generated_project_runtime", "-D", "html5", "-D", "tools", "-D", "web",
			"-D", "lime-webgl", "-D", "lime-canvas", "-js", path.join(copy, "unused.js"), "--no-output", "Main"]);
	}
	console.log(`${name}: ${run.ok ? "compiles" : "FAILS"}, ${Math.round((Date.now() - start) / 1000)} s`);
	if (!run.ok) {
		failed++;
		for (const line of run.said.slice(-40)) console.log("  " + line);
	}
}
fs.rmSync(out, { recursive: true, force: true });
process.exit(failed > 0 ? 1 : 0);
