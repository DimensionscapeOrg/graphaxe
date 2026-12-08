// Runs the compiled runtime tests in headless Chrome (or Edge) and exits with their result.
//
//     node tests/run-browser.js bin/test/runtime-tests.js
//
// Needs Node 22 or later (built-in WebSocket) and no npm packages: it drives the browser over the DevTools
// protocol. Set CHROME_PATH to choose the browser.
"use strict";

const fs = require("fs");
const os = require("os");
const path = require("path");
const { spawn, spawnSync } = require("child_process");
const { pathToFileURL } = require("url");

// For a busy PC: the tests take about a minute by themselves
const TIMEOUT_MS = 600000;

function findBrowser() {
	const candidates = [process.env.CHROME_PATH];
	if (process.platform === "win32") {
		for (const base of [process.env.PROGRAMFILES, process.env["PROGRAMFILES(X86)"], process.env.LOCALAPPDATA]) {
			if (!base) continue;
			candidates.push(path.join(base, "Google", "Chrome", "Application", "chrome.exe"));
			candidates.push(path.join(base, "Microsoft", "Edge", "Application", "msedge.exe"));
		}
	} else if (process.platform === "darwin") {
		candidates.push("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "/Applications/Chromium.app/Contents/MacOS/Chromium");
	} else {
		candidates.push("/usr/bin/google-chrome", "/usr/bin/google-chrome-stable", "/usr/bin/chromium", "/usr/bin/chromium-browser");
	}
	return candidates.find((candidate) => candidate && fs.existsSync(candidate));
}

// Makes the folder a browser keeps its profile in, `graphaxe-<kind>-<process id>-<six letters>`, and deletes those of
// runs that were stopped before they could.
function makeProfile(kind) {
	for (const name of fs.readdirSync(os.tmpdir())) {
		const owner = /^graphaxe-(?:tests|bench)-(\d+)-\w{6}$/.exec(name);
		if (!owner || isRunning(Number(owner[1]))) continue;
		try {
			fs.rmSync(path.join(os.tmpdir(), name), { recursive: true, force: true });
		} catch (_) {
			// Something still holds it: the next run tries again
		}
	}
	return fs.mkdtempSync(path.join(os.tmpdir(), `graphaxe-${kind}-${process.pid}-`));
}

function isRunning(pid) {
	try {
		process.kill(pid, 0);
		return true;
	} catch (error) {
		return error.code !== "ESRCH";
	}
}

async function waitForFile(file, timeoutMs) {
	const end = Date.now() + timeoutMs;
	while (!fs.existsSync(file) || fs.readFileSync(file, "utf8").trim().length === 0) {
		if (Date.now() > end) throw new Error("The browser did not open its DevTools port.");
		await new Promise((resolve) => setTimeout(resolve, 100));
	}
}

function consoleText(args) {
	return args.map((arg) => (arg.value !== undefined ? String(arg.value) : arg.description || "")).join(" ");
}

// Navigates to the test page and resolves with the exit code once the report's result line appears.
function runPage(webSocketUrl, pageUrl) {
	return new Promise((resolve) => {
		const socket = new WebSocket(webSocketUrl);
		let nextId = 0, finished = false, said = false;
		const send = (method, params = {}) => socket.send(JSON.stringify({ id: ++nextId, method, params }));
		const finish = (code) => {
			finished = true;
			clearTimeout(timer);
			socket.close();
			resolve(code);
		};
		const timer = setTimeout(() => {
			console.error("Timed out waiting for the test results.");
			finish(1);
		}, TIMEOUT_MS);

		socket.addEventListener("open", () => {
			send("Runtime.enable");
			send("Page.navigate", { url: pageUrl });
		});
		socket.addEventListener("message", (event) => {
			const message = JSON.parse(event.data);
			if (message.method === "Runtime.consoleAPICalled") {
				const text = consoleText(message.params.args);
				console.log(text);
				said = true;
				const result = /results: .*\(success: (true|false)\)/.exec(text);
				if (result) finish(result[1] === "true" ? 0 : 1);
			} else if (message.method === "Runtime.exceptionThrown") {
				const details = message.params.exceptionDetails;
				console.error("Uncaught: " + ((details.exception && details.exception.description) || details.text));
				// Before a word was said the tests never began, and nothing more will come
				if (!said) finish(1);
			}
		});
		socket.addEventListener("error", () => {
			if (finished) return;
			console.error("Lost the DevTools connection.");
			finish(1);
		});
	});
}

async function main() {
	const script = path.resolve(process.argv[2] || "bin/test/runtime-tests.js");
	const page = script.replace(/\.js$/, "") + ".html";
	fs.writeFileSync(page, `<!doctype html>\n<meta charset="utf-8">\n<title>Graphaxe runtime tests</title>\n<script src="${path.basename(script)}"></script>\n`);

	const browser = findBrowser();
	if (!browser) {
		console.error("No Chrome or Edge found. Set CHROME_PATH to a Chromium-based browser.");
		process.exit(2);
	}

	const profile = makeProfile("tests");
	const child = spawn(browser, [
		"--headless=new",
		"--disable-gpu",
		// Past 16 the browser takes one from another test, which looks like a lost graphics card
		"--max-active-webgl-contexts=128",
		"--no-first-run",
		"--no-default-browser-check",
		"--remote-debugging-port=0",
		`--user-data-dir=${profile}`,
		"about:blank"
	], { stdio: "ignore" });

	let code = 1;
	try {
		const portFile = path.join(profile, "DevToolsActivePort");
		await waitForFile(portFile, 30000);
		const port = fs.readFileSync(portFile, "utf8").split("\n")[0].trim();
		const targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
		const target = targets.find((entry) => entry.type === "page");
		if (!target) throw new Error("The browser has no page to run the tests in.");
		code = await runPage(target.webSocketDebuggerUrl, pathToFileURL(page).href);
	} catch (error) {
		console.error(error.message);
	} finally {
		await endBrowser(child, profile);
	}
	process.exit(code);
}

// Ends the browser and deletes its profile, which its other processes hold for some moments longer.
async function endBrowser(child, profile) {
	const gone = child.exitCode !== null ? null : new Promise((resolve) => child.once("exit", resolve));
	// On Windows `kill` ends the first of its processes alone, and the others keep the profile open
	if (process.platform === "win32") spawnSync("taskkill", ["/pid", String(child.pid), "/T", "/F"], { stdio: "ignore" });
	else child.kill();
	await Promise.race([gone, new Promise((resolve) => setTimeout(resolve, 5000))]);
	for (let tries = 0; tries < 120; tries++) {
		try {
			fs.rmSync(profile, { recursive: true, force: true });
			return;
		} catch (_) {
			await new Promise((resolve) => setTimeout(resolve, 250));
		}
	}
	console.error("The browser still holds its profile, which stays behind: " + profile);
}

module.exports = { findBrowser, makeProfile, waitForFile, endBrowser };
if (require.main === module) main();
