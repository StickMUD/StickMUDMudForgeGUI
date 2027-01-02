// Stands between BeipMU and the scripts in host.lua. Only this page can talk to BeipMU, and the windows are frames in it.
import wasmoon from "wasmoon-lua5.1";
import { commandLine } from "./line.js";

// BeipMU hands on only the names that go on with a dot after one of these.
const prefixes = ["Core", "Char", "Room", "Comm", "Game", "Group"];
const client = window.chrome?.webview?.hostObjects?.client;
const windows = document.getElementById("windows");
const frames = new Map(), clocks = new Map();
let beip = null, beipWhy = null, line = null;
// BeipMU says that it is connected also while it tries to be, and sending GMCP then can take it down. So what the
// scripts send waits until BeipMU reports the connection or the game is heard.
let live = false, unsent = [];

const problem = (text) => console.error(text);
function tell(what, ...args) {
  beip?.(what, ...args);
  if (what === "gmcp" || what === "connect" || what === "disconnect") line.look();
}
// BeipMU answers later, and refuses what can't go out without a connection.
async function ask(name, ...args) {
  try {
    return await client[name](...args);
  } catch (error) {
    problem(`BeipMU's ${name}: ${error?.message || error}`);
  }
}

const store = {
  get(name) {
    try { return localStorage.getItem(`stickmud-beipmu.${name}`) || ""; } catch (error) { problem(error.message); return ""; }
  },
  set(name, text) {
    try { localStorage.setItem(`stickmud-beipmu.${name}`, text); } catch (error) { problem(error.message); }
  },
};

function words(...lines) {
  const box = document.createElement("div");
  box.className = "words";
  for (const line of lines) {
    const one = document.createElement("p");
    one.append(line);
    box.append(one);
  }
  windows.replaceChildren(box);
  return box;
}

// The page around the windows has their colors. What isn't a table counts as nothing saved.
function dress(name, text) {
  let saved = null;
  try { saved = JSON.parse(text); } catch { /* Nothing saved, or not by this page. */ }
  if (typeof saved !== "object" || !saved) return "";
  if (name === "settings") document.body.dataset.mode = saved.theme;
  return text;
}

// ---- What the scripts ask for -------------------------------------------------------------------------------------

const acts = {
  gmcp(text) {
    if (!live) return void unsent.push(text);
    const gap = text.indexOf(" ");
    ask("SendGMCP", gap < 0 ? text : text.slice(0, gap), gap < 0 ? "" : text.slice(gap + 1));
  },
  send: (text) => void ask("Send", text, false),
  echo: (text) => void ask("Display", text),
  prompt: (text) => line.lead(text),
  problem,
  save: (name, text) => store.set(name, dress(name, text)),
  load: (name) => dress(name, store.get(name)),
  timer(key, wait, again) {
    clocks.set(key, again ? setInterval(tell, wait, "timer", key) : setTimeout(() => {
      clocks.delete(key);
      tell("timer", key);
    }, wait));
  },
  killTimer(key) {
    clearInterval(clocks.get(key));
    clocks.delete(key);
  },
  open(key, name, content) {
    if (!frames.size) windows.replaceChildren();
    const frame = document.createElement("iframe");
    frame.className = name;
    frame.title = `StickMUD ${name}`;
    frame.dataset.key = key;
    // No site may be framed here, and only scripts in files run. So the page writes the frame and names its scripts.
    frame.srcdoc = `<!DOCTYPE html><html lang="en"><body>${content}<script src="frame.js"></script><script src="panel.js"></script>`;
    frames.set(key, frame);
    windows.append(frame);
  },
  close(key) {
    frames.get(key)?.remove();
    frames.delete(key);
  },
  show(key, on) {
    const frame = frames.get(key);
    if (frame) frame.hidden = !on;
  },
  tell(key, text) { frames.get(key)?.contentWindow?.mudforge?.hear?.(text); },
  async http(key, url, body, headers) {
    try {
      const answer = await fetch(url, { method: body ? "POST" : "GET", body: body || undefined, headers: JSON.parse(headers) });
      tell("answer", key, answer.status, await answer.text(), "");
    } catch (error) {
      tell("answer", key, 0, "", String(error?.message || error));
    }
  },
};

// A click in a window waits until the scripts are free.
window.panel = {
  hear: (key, event, data) => void setTimeout(tell, 0, "widget", key, event, JSON.stringify(data)),
  watch: (one) => line.watch(one),
};

// ---- The start ----------------------------------------------------------------------------------------------------

async function file(name) {
  const answer = await fetch(name);
  if (!answer.ok) throw new Error(`${name}: status ${answer.status}`);
  return answer;
}

async function start() {
  const [scripts] = await Promise.all([file("scripts.json").then((answer) => answer.text()), file("panel.js"), file("frame.js")]);
  const lua = await wasmoon.Lua.create({ customWasmUri: new URL("lua.wasm", location.href).href });
  lua.ctx.hostPage = (what, ...args) => acts[what](...args);
  lua.ctx.hostJsonText = JSON.parse(scripts)["json.lua"];
  lua.ctx.hostFilesText = scripts;
  lua.doStringSync("hostJson = assert(loadstring(hostJsonText, '=json.lua'))() hostFiles = hostJson.decode(hostFilesText)");
  lua.doStringSync("assert(loadstring(hostFiles['host.lua'], '=host.lua'))()");
  // BeipMU's window waits for these, so the scripts work on a message after it has its answer.
  // With each connection the scripts report anew, so what waited is not needed.
  await ask("SetOnConnect", () => {
    [live, unsent] = [true, []];
    setTimeout(tell, 0, "connect");
  });
  await ask("SetOnDisconnect", () => {
    [live, unsent] = [false, []];
    setTimeout(tell, 0, "disconnect");
  });
  for (const prefix of prefixes) {
    await ask("SetOnGMCP", prefix, (name, text) => {
      live = true;
      setTimeout(() => {
        for (const one of unsent.splice(0)) acts.gmcp(one);
        tell("gmcp", String(name), String(text));
      });
    });
  }
  const connected = await ask("IsConnected") === true;
  [beip, beipWhy] = [lua.ctx.beip, lua.ctx.beipWhy];
  tell("start", connected ? 1 : 0);
  if (!frames.size) throw new Error("no window opened");
}

// What a narrow panel says until the player has closed it or made the panel wider.
function tip() {
  const box = document.getElementById("tip"), narrow = () => innerWidth < 300;
  if (store.get("tip") || !narrow()) return;
  const done = () => {
    box.hidden = true;
    store.set("tip", "done");
    removeEventListener("resize", wider);
  };
  const wider = () => narrow() || done();
  box.hidden = false;
  box.querySelector("button").addEventListener("click", done);
  addEventListener("resize", wider);
}

// What the player typed, by way of the aliases that BeipMU has.
function send(text) {
  ask("Send", text, true);
  ask("AddToInputHistory", text);
}

if (client) {
  line = commandLine({ send, why: () => beipWhy ? beipWhy() : "The panels have not started." });
  tip();
  start().catch((error) => {
    problem(error?.stack || error);
    beip = beipWhy = null;
    words("The panels could not start.", "Type gui on in the game to try again.");
  });
} else {
  const how = document.createElement("a");
  how.href = "https://www.stickmud.com/index.php/clients/";
  how.textContent = "How to play StickMUD with BeipMU and other clients";
  words("This page is StickMUD's interface for BeipMU, a game client for Windows.", how);
}
