// Writes what a mutation run builds: `test-runtime.hxml` without its `--cmd`, into a folder of its own, and the page that
// loads it. hxmutate opens the page itself, and runs this before each build (`prepare` in the configuration).
// With MUTATION_TESTS=TileMap in the environment only tests with that in their names are built, which makes a run shorter.
"use strict";

const fs = require("fs");
const path = require("path");

const folder = path.join("bin", "mutation");
fs.mkdirSync(folder, { recursive: true });
const lines = fs.readFileSync("test-runtime.hxml", "utf8").split(/\r?\n/)
	.filter((line) => !line.startsWith("--cmd") && !line.startsWith("#"))
	.map((line) => (line.startsWith("-js ") ? "-js bin/mutation/runtime-tests.js" : line));
if (process.env.MUTATION_TESTS) lines.push("-D UTEST_PATTERN=" + process.env.MUTATION_TESTS);
fs.writeFileSync(path.join(folder, "runtime.hxml"), lines.join("\n"));
fs.writeFileSync(path.join(folder, "index.html"), '<!doctype html>\n<meta charset="utf-8">\n<title>Graphaxe runtime tests</title>\n<script src="runtime-tests.js"></script>\n');
