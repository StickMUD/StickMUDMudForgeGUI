// node beipmu/tests/live.mjs <port> <name> <password> <picture> opens the page beside a game server on this computer,
// signs in, and says what the windows show. It talks to the game as BeipMU does.
import net from "node:net";
import { chromium } from "playwright-core";
import { open, serve } from "./beip.mjs";

const [port, name, password, picture] = process.argv.slice(2);
if (!picture) throw new Error("live.mjs <port> <name> <password> <picture>");
const wait = (ms) => new Promise((done) => setTimeout(done, ms));
const [IAC, SB, SE, WILL, WONT, DO, DONT, GMCP] = [255, 250, 240, 251, 252, 253, 254, 201];
const browser = await chromium.launch({ channel: "chrome" }), server = await serve();
const tab = await open(browser, { server, web: true });
await tab.frame("vitals").getByText("Not connected").waitFor();
let text = "", rest = Buffer.alloc(0), order = Promise.resolve();
const inPage = (fn, ...args) => { order = order.then(() => tab.page.evaluate(fn, args)); };
const socket = net.connect(Number(port), "127.0.0.1", () => inPage(() => { beip.connected = true; beip.onConnect(); }));
const gmcp = (line) => socket.write(Buffer.concat([Buffer.from([IAC, SB, GMCP]), Buffer.from(line), Buffer.from([IAC, SE])]));

function take() {
  for (;;) {
    const at = rest.indexOf(IAC);
    text += (at < 0 ? rest : rest.subarray(0, at)).toString();
    rest = at < 0 ? Buffer.alloc(0) : rest.subarray(at);
    if (rest.length < 2) return;
    if (rest[1] === SB) {
      const end = rest.indexOf(Buffer.from([IAC, SE]));
      if (end < 0) return;
      const line = rest.subarray(3, end).toString(), gap = line.indexOf(" ");
      if (rest[2] === GMCP && gap > 0) inPage(([one, data]) => beip.hand(one, data), line.slice(0, gap), line.slice(gap + 1));
      rest = rest.subarray(end + 2);
    } else if (rest[1] >= WILL) {
      if (rest.length < 3) return;
      const [, what, option] = rest;
      rest = rest.subarray(3);
      if (what === WILL) socket.write(Buffer.from([IAC, option === GMCP ? DO : DONT, option]));
      if (what === DO) socket.write(Buffer.from([IAC, WONT, option]));
      if (what === WILL && option === GMCP) {
        gmcp('Core.Hello {"client":"Beip", "version":"400"}');
        gmcp('Core.Supports.Set [ "WebView 1", "Beip.Stats 1", "Beip.Tilemap 1", "Beip.Id 1", "Client.Media 1" ]');
      }
    } else rest = rest.subarray(2);
  }
}
socket.on("data", (data) => { rest = Buffer.concat([rest, data]); take(); });
// What the page asks BeipMU for.
const pump = setInterval(async () => {
  for (const [what, ...args] of await tab.page.evaluate(() => beip.calls.splice(0)).catch(() => [])) {
    if (what === "SendGMCP") gmcp(args.join(" "));
    if (what === "Send") socket.write(`${args[0]}\r\n`);
    if (what === "Display") console.log("in the game's window:", args[0]);
  }
}, 50);
async function answer(question, line) {
  for (let i = 0; !question.test(text); i++) {
    if (i > 100) throw new Error(`The game did not ask ${question}:\n${text.slice(-600)}`);
    await wait(100);
  }
  text = "";
  socket.write(`${line}\r\n`);
}
try {
  await answer(/name|login|account|who/i, name);
  await answer(/password/i, password);
  await wait(4000);
  for (const window of ["panels", "chat", "vitals"]) {
    console.log(`${window}:`, (await tab.frame(window).locator("body").innerText()).replace(/\s+/g, " ").slice(0, 300));
  }
  await tab.page.screenshot({ path: picture });
  console.log("problems:", tab.problems);
  process.exitCode = tab.problems.length ? 1 : 0;
} finally {
  clearInterval(pump);
  socket.destroy();
  await browser.close();
  server.close();
}
