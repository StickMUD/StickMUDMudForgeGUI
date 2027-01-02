// A server with the rules of play.stickmud.com, and a tab with a stand-in for BeipMU.
import fs from "node:fs";
import http from "node:http";
import path from "node:path";

const dist = path.resolve(import.meta.dirname, "../../dist/beipmu");
const rule = "script-src 'self' 'wasm-unsafe-eval'; worker-src 'self' blob:; frame-src 'none'; object-src 'none'; "
  + "base-uri 'self'; frame-ancestors 'self'";
const types = { ".html": "text/html", ".css": "text/css", ".js": "text/javascript", ".wasm": "application/wasm",
  ".json": "application/json", ".txt": "text/plain" };

export async function serve() {
  const server = http.createServer((request, response) => {
    const name = new URL(request.url, "http://localhost").pathname.replace(/^\/beipmu\//, "") || "index.html";
    const file = path.join(dist, path.basename(name));
    const there = request.url.startsWith("/beipmu/") && fs.existsSync(file);
    response.writeHead(there ? 200 : 404, { "Content-Type": types[path.extname(file)] || "text/plain",
      "Content-Security-Policy": rule, "X-Content-Type-Options": "nosniff", "Cache-Control": "no-cache" });
    response.end(there ? fs.readFileSync(file) : "");
  });
  await new Promise((done) => server.listen(0, "127.0.0.1", done));
  return { address: `http://127.0.0.1:${server.address().port}/beipmu/`, close: () => server.close() };
}

// What BeipMU gives the page, in the page itself. It hands on only the names with a dot after one that was asked for.
function standIn([connected, trying]) {
  if (window !== top) return;
  const hooks = new Map();
  const beip = { connected, trying, calls: [], onConnect: null, onDrop: null,
    hand(name, text) {
      for (const [prefix, fn] of hooks) if (name.toLowerCase().startsWith(`${prefix.toLowerCase()}.`)) fn(name, text);
    } };
  const note = (name) => async (...args) => { beip.calls.push([name, ...args]); };
  const client = {
    Send: note("Send"), Display: note("Display"), AddToInputHistory: note("AddToInputHistory"),
    SendGMCP: async (...args) => {
      // The real one goes down here.
      if (beip.trying) throw new Error("BeipMU sent without a connection");
      if (!beip.connected) throw new Error("not connected");
      beip.calls.push(["SendGMCP", ...args]);
    },
    SetOnGMCP: async (prefix, fn) => { hooks.set(prefix, fn); },
    SetOnConnect: async (fn) => { beip.onConnect = fn; },
    SetOnDisconnect: async (fn) => { beip.onDrop = fn; },
    IsConnected: async () => beip.connected || beip.trying,
  };
  window.beip = beip;
  window.chrome = window.chrome || {};
  window.chrome.webview = { hostObjects: { client } };
}

// Options: server, context (a new one by default), width, beipmu (false for an ordinary browser), connected, trying (BeipMU still tries to connect, and says it is connected), saved (the settings), missing (a file), web (let the page reach the web).
export async function open(browser, options) {
  const context = options.context || await browser.newContext({ viewport: { width: options.width || 560, height: options.height || 900 } });
  const page = await context.newPage();
  const problems = [];
  page.on("pageerror", (error) => problems.push(`error: ${error.message}`));
  page.on("console", (message) => message.type() === "error" && problems.push(`console: ${message.text()}`));
  // Nothing in a test goes to the web. Pictures and fonts come empty.
  if (!options.web) await context.route((url) => url.hostname !== "127.0.0.1", (route) =>
    route.fulfill({ status: 200, contentType: route.request().url().includes("supporters.") ? "application/json" : "image/svg+xml",
      headers: { "Access-Control-Allow-Origin": "*" }, body: route.request().url().includes("supporters.") ? "{}"
        : '<svg xmlns="http://www.w3.org/2000/svg"/>' }));
  if (options.missing) await page.route(`**/${options.missing}`, (route) => route.fulfill({ status: 404, body: "" }));
  if (options.beipmu !== false) await page.addInitScript(standIn, [options.connected || false, options.trying || false]);
  if (options.saved) await page.addInitScript((text) => {
    if (window === top) localStorage.setItem("stickmud-beipmu.settings", text);
  }, options.saved);
  const tab = {
    page, context, problems,
    frame: (name) => page.frameLocator(`iframe[title="StickMUD ${name}"]`),
    calls: (name) => page.evaluate((wanted) => beip.calls.filter(([one]) => one === wanted).map(([, ...args]) => args), name),
    gmcp: (name, data) => page.evaluate(([one, text]) => beip.hand(one, text), [name, JSON.stringify(data)]),
    connect: () => page.evaluate(() => { [beip.connected, beip.trying] = [true, false]; beip.onConnect(); }),
    drop: (trying = false) => page.evaluate((more) => { [beip.connected, beip.trying] = [false, more]; beip.onDrop(); }, trying),
    async signIn() {
      await tab.connect();
      await tab.gmcp("Char.Name", { name: "Rowena", fullname: "Rowena" });
      await tab.gmcp("Char.Status", { name: "Rowena", fullname: "Rowena", race: "human", gender: "female", level: 60,
        class: "druid", title: "the Keeper of Oaks" });
      await tab.gmcp("Char.Vitals", { hp: 212, maxhp: 480, sp: 301, maxsp: 340, fp: 60, maxfp: 300, enemy: "None" });
      await tab.gmcp("Room.Info", { num: 19, name: "Common shop", area: "City of Tristeza", environment: "Shop", map: "",
        coords: "", details: ["shop"], exits: { north: 18, south: 20 } });
    },
    close: () => options.context ? page.close() : context.close(),
  };
  await page.goto(options.server.address);
  return tab;
}
