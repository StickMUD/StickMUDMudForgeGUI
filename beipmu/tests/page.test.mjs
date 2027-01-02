// node --test beipmu/tests/*.test.mjs, after tools/build.py and beipmu/build.mjs
import assert from "node:assert/strict";
import { test } from "node:test";
import { open } from "./beip.mjs";
import { browser, inTab, server, shows, together, until } from "./tab.mjs";

const supports = async (tab) => (await tab.calls("SendGMCP")).filter(([name]) => name === "Core.Supports.Add");
const mode = (tab) => tab.frame("panels").locator("#app").getAttribute("data-mode");
const day = async (tab) => {
  await tab.frame("panels").locator("[role=tab][title^=Settings]").click();
  await tab.frame("panels").locator("[data-k='theme day']").click();
  await until(() => mode(tab), "day");
};

together(() => {
  inTab("the windows open under the site's own rules", {}, async (tab) => {
    await shows(tab.frame("vitals"), "Not connected");
    assert.equal(await tab.page.locator("iframe").count(), 3);
  });

  inTab("the values of the game show", {}, async (tab) => {
    await shows(tab.frame("vitals"), "Not connected");
    await tab.signIn();
    await shows(tab.frame("panels"), "Common shop");
    await shows(tab.frame("vitals"), "212");
    await until(async () => (await supports(tab)).length, 1);
    const [[, modules]] = await supports(tab);
    assert.ok(JSON.parse(modules).includes("Core 1") && JSON.parse(modules).includes("Group 1"), modules);
  });

  inTab("a button sends its command past the aliases", {}, async (tab) => {
    await shows(tab.frame("vitals"), "Not connected");
    await tab.signIn();
    await tab.frame("panels").getByRole("button", { name: /north/i }).first().click();
    await until(() => tab.calls("Send"), [["\\north", false]]);
  });

  inTab("a lost connection empties the panels, and the next one fills them", {}, async (tab) => {
    await shows(tab.frame("vitals"), "Not connected");
    await tab.signIn();
    await shows(tab.frame("panels"), "Common shop");
    await tab.drop();
    await shows(tab.frame("vitals"), "Not connected");
    await until(() => tab.frame("panels").getByText("Common shop").count(), 0);
    await tab.signIn();
    await shows(tab.frame("panels"), "Common shop");
    await until(async () => (await supports(tab)).length, 2);
  });

  inTab("nothing is sent while BeipMU still tries to connect", { trying: true }, async (tab) => {
    await shows(tab.frame("vitals"), "Waiting for the game");
    await tab.page.waitForTimeout(500);
    assert.deepEqual(await tab.calls("SendGMCP"), []);
    await tab.signIn();
    await shows(tab.frame("panels"), "Common shop");
    await until(async () => (await supports(tab)).length, 1);
    await tab.drop(true);
    const before = (await tab.calls("SendGMCP")).length;
    await tab.page.waitForTimeout(500);
    assert.equal((await tab.calls("SendGMCP")).length, before);
    await tab.signIn();
    await until(async () => (await supports(tab)).length, 2);
  });

  inTab("a page that opens during a game reports once the game is heard", { connected: true }, async (tab) => {
    await shows(tab.frame("vitals"), "Waiting for the game");
    await tab.page.waitForTimeout(300);
    assert.deepEqual(await tab.calls("SendGMCP"), []);
    await tab.gmcp("Core.Ping", "");
    await until(async () => (await supports(tab)).length, 1);
  });

  test("settings that can't be read count as none", { concurrency: true, timeout: 20000 }, async () => {
    for (const saved of ["{", "null", "5"]) {
      const tab = await open(browser, { server, saved });
      await shows(tab.frame("vitals"), "Not connected");
      assert.deepEqual(tab.problems, []);
      await tab.close();
    }
  });

  for (const [width, height, second] of [[373, 620, true], [280, 450, false]]) {
    inTab(`the vitals stay in sight at ${width} by ${height}`, { width, height, saved: JSON.stringify({ second }) }, async (tab) => {
      await shows(tab.frame("vitals"), "Not connected");
      await tab.signIn();
      await tab.frame("panels").locator("#app").click();
      await tab.page.keyboard.type("look");
      const [vitals, line] = await Promise.all(["iframe.vitals", "#line"].map((one) => tab.page.locator(one).boundingBox()));
      assert.ok(vitals.y + vitals.height <= line.y && line.y + line.height <= height, JSON.stringify([vitals, line]));
    });
  }

  inTab("the choices stay", {}, async (tab) => {
    await shows(tab.frame("vitals"), "Not connected");
    await day(tab);
    await tab.page.reload();
    await shows(tab.frame("vitals"), "Not connected");
    await until(() => mode(tab), "day");
  });

  inTab("a second copy works beside the first", {}, async (tab) => {
    const second = await open(browser, { server, context: tab.context });
    for (const one of [tab, second]) {
      await shows(one.frame("vitals"), "Not connected");
      await one.signIn();
    }
    for (const one of [tab, second]) await shows(one.frame("panels"), "Common shop");
    assert.deepEqual(second.problems, []);
  });

  inTab("a support link is printed in the game's window", {}, async (tab) => {
    const [rowena, bob] = ["1".repeat(32), "2".repeat(32)];
    const answers = {
      "/tiers": { tiers: [{ name: "Friend", description: "A heart." }], marks: { heart: "Friend" }, parts: { card: { gold: null } },
        defaults: {}, links: [{ name: "Patreon", url: "https://www.patreon.com/example" }], lasting: null },
      "/look": { tier: "Friend", choices: { card: "gold" }, words: "", shown: true, words_blocked: false },
      "/looks": { looks: {} },
    };
    await tab.context.route("https://supporters.stickmud.com/**", (route) => route.fulfill({ status: 200,
      contentType: "application/json", headers: { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "*" },
      body: JSON.stringify(answers[new URL(route.request().url()).pathname]) }));
    await shows(tab.frame("vitals"), "Not connected");
    await tab.signIn();
    await tab.gmcp("Char.Look.Info", { id: rowena, url: "https://supporters.stickmud.com" });
    await tab.gmcp("Game.Players.List", [{ name: "bob", id: bob, race: "elf", guild: "mage", level: 88 }]);
    const panels = tab.frame("panels");
    await panels.locator("[role=tab][title^=Players]").click();
    await panels.getByRole("button", { name: "Show them" }).click();
    await panels.locator("[role=tab][title^='Your flair']").click();
    await until(async () => (await tab.calls("SendGMCP")).some(([name]) => name === "Char.Look.Edit"), true);
    await tab.gmcp("Char.Look.Pass", { token: "pass", expires_in: 900 });
    const before = tab.page.url();
    await panels.locator("[data-k='see tiers']").click();
    await panels.getByRole("button", { name: "Support on Patreon" }).click();
    await until(async () => (await tab.calls("Display")).flat().some((line) => line.includes("https://www.patreon.com/example")), true);
    assert.equal(tab.page.url(), before);
    assert.equal(tab.context.pages().length, 1);
  });

  test("a page that can't load its files says so", { concurrency: true, timeout: 20000 }, async () => {
    for (const missing of ["lua.wasm", "scripts.json"]) {
      const tab = await open(browser, { server, missing });
      await shows(tab.page, "The panels could not start.");
      await shows(tab.page, "Type gui on in the game to try again.");
      assert.equal(await tab.page.locator("iframe").count(), 0);
      await tab.close();
    }
  });

  test("a page whose first script doesn't come has words", { concurrency: true, timeout: 20000 }, async () => {
    const tab = await open(browser, { server, missing: "app.js" });
    await shows(tab.page, "The panels are loading. If nothing else comes, type gui on in the game.");
    await tab.close();
  });

  inTab("an ordinary browser gets an explanation", { beipmu: false }, async (tab) => {
    await shows(tab.page, "This page is StickMUD's interface for BeipMU, a game client for Windows.");
    assert.deepEqual(await tab.page.locator("a").evaluateAll((all) => all.map((one) => one.href)),
      ["https://www.stickmud.com/index.php/clients/"]);
    assert.equal(await tab.page.locator("iframe").count(), 0);
  });

  inTab("a narrow panel says once that it can be dragged", { width: 280 }, async (tab) => {
    const words = tab.page.getByText("Drag the edge of this panel to make it wider.");
    await words.waitFor();
    await tab.page.getByRole("button", { name: "Close this tip" }).click();
    await words.waitFor({ state: "hidden" });
    await tab.page.reload();
    await shows(tab.frame("vitals"), "Not connected");
    assert.equal(await words.isVisible(), false);
  });

  inTab("a wide panel has no tip about its edge", {}, async (tab) => {
    await shows(tab.frame("vitals"), "Not connected");
    assert.equal(await tab.page.getByText("Drag the edge of this panel").isVisible(), false);
  });
});
