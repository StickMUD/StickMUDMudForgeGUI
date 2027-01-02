// node beipmu/build.mjs [--release] writes dist/beipmu/, after tools/build.py. With --release it runs that one itself, and
// also makes the zip.
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import { strToU8, zipSync } from "fflate";
import { rolldown } from "rolldown";

const here = import.meta.dirname, root = path.dirname(here), out = path.join(root, "dist/beipmu");
const plugin = path.join(root, "dist/plugin"), need = createRequire(import.meta.url);
const read = (...parts) => fs.readFileSync(path.join(...parts), "utf8");
const version = read(here, "VERSION").trim();
if (!/^\d+$/.test(version)) throw new Error("beipmu/VERSION must be a whole number.");
if (process.argv.includes("--release")) execFileSync("python3", [path.join(root, "tools/build.py")], { stdio: "inherit" });
if (!fs.existsSync(path.join(plugin, "main.lua"))) throw new Error("Run python3 tools/build.py first.");

const files = {};
for (const name of ["index.html", "page.css", "frame.js"]) files[name] = strToU8(read(here, name));

const wasmoon = path.dirname(path.dirname(need.resolve("wasmoon-lua5.1")));
// Node's own modules are named in wasmoon, for when it doesn't run in a browser.
const bundle = await rolldown({ input: path.join(here, "app.js"), platform: "browser", external: ["module"], logLevel: "silent" });
const { output } = await bundle.generate({ format: "iife", minify: true, globals: { module: "{}" } });
files["app.js"] = strToU8(output[0].code);
files["lua.wasm"] = new Uint8Array(fs.readFileSync(path.join(wasmoon, "dist/liblua5.1.wasm")));

const scripts = { "host.lua": read(here, "host.lua"), "json.lua": read(root, "tests/json.lua") };
for (const name of fs.globSync("**/*.lua", { cwd: plugin }).map((one) => one.replaceAll("\\", "/")).sort()) {
  scripts[name] = read(plugin, name);
}
scripts["client.lua"] = read(here, "client.lua");
// The site lets no script run that isn't in a file, so the one of the windows gets its own.
scripts["page.lua"] = scripts["page.lua"].replace(/<script>([\s\S]*)<\/script>\n/, (_, script) => {
  files["panel.js"] = strToU8(script);
  return "";
});
if (!files["panel.js"] || scripts["page.lua"].includes("<script")) throw new Error("The page of the windows has another shape.");
files["scripts.json"] = strToU8(JSON.stringify(scripts));

const lua = "Copyright (C) 1994-2012 Lua.org, PUC-Rio.";
files["LICENSES.txt"] = strToU8([["StickMUD's panels", read(root, "LICENSE")],
  ["wasmoon-lua5.1, in app.js and lua.wasm", read(wasmoon, "LICENSE")],
  ["Lua 5.1, in lua.wasm, under the MIT License as above", lua],
  ["lodash, in app.js", read(path.dirname(need.resolve("lodash")), "LICENSE")],
].map(([title, text]) => `${title}\n${"=".repeat(title.length)}\n\n${text.trim()}\n`).join("\n\n"));

fs.mkdirSync(out, { recursive: true });
for (const name of fs.readdirSync(out)) if (!files[name]) throw new Error(`${path.join(out, name)} is not from this build.`);
for (const [name, data] of Object.entries(files)) fs.writeFileSync(path.join(out, name), data);
console.log(out, Object.values(files).reduce((sum, data) => sum + data.length, 0), "bytes");

if (process.argv.includes("--release")) {
  // The same sources give the same file, and so the same sha256. The time has no zone in a zip.
  const sorted = Object.fromEntries(Object.entries(files).sort(([a], [b]) => (a < b ? -1 : 1)));
  const zip = zipSync(sorted, { level: 9, mtime: new Date(2026, 0, 1) });
  const file = path.join(root, `dist/stickmud-beipmu-${version}.zip`);
  fs.writeFileSync(file, zip);
  console.log(file, zip.length, "bytes");
  console.log(createHash("sha256").update(zip).digest("hex"));
}
