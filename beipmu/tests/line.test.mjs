// The command line: what a player types after a click in the panel. Run like page.test.mjs.
import assert from "node:assert/strict";
import { inTab, shows, together, until } from "./tab.mjs";

const line = (tab) => tab.page.locator("#line input");
const text = (tab) => line(tab).inputValue();
const focused = (tab) => line(tab).evaluate((field) => document.activeElement === field);
const sent = (tab) => tab.calls("Send");
const north = (tab) => tab.frame("panels").getByRole("button", { name: /north/i }).first();
const open = (tab, title) => tab.frame("panels").locator(`[role=tab][title^='${title}']`).click();
const press = (tab, ...keys) => keys.reduce((before, key) => before.then(() => tab.page.keyboard.press(key)), Promise.resolve());
const closed = (tab) => until(() => line(tab).isVisible(), false);
// For the keys that a test can't press, in the window that has the keyboard.
const act = (tab, kind, what) => tab.page.evaluate(([one, more]) => {
  let place = document;
  while (place.activeElement?.contentDocument) place = place.activeElement.contentDocument;
  const view = place.defaultView, target = place.activeElement || place.body;
  if (one === "key") return target.dispatchEvent(new view.KeyboardEvent("keydown", { bubbles: true, cancelable: true, ...more }));
  const data = new view.DataTransfer();
  data.setData("text/plain", more);
  return target.dispatchEvent(new view.ClipboardEvent("paste", { bubbles: true, cancelable: true, clipboardData: data }));
}, [kind, what]);

function played(name, fn) {
  inTab(name, {}, async (tab) => {
    await shows(tab.frame("vitals"), "Not connected");
    await tab.signIn();
    await shows(tab.frame("panels"), "Common shop");
    await fn(tab);
  });
}

together(() => {
  played("typing after a click reaches the game", async (tab) => {
    await open(tab, "Settings");
    await tab.frame("panels").locator("[data-k='theme day']").click();
    await tab.page.keyboard.type("look");
    assert.equal(await tab.page.getByRole("textbox", { name: "Command for the game" }).inputValue(), "look");
    await press(tab, "Enter");
    await until(() => sent(tab), [["look", true]]);
    assert.deepEqual(await tab.calls("AddToInputHistory"), [["look"]]);
    assert.deepEqual([await text(tab), await focused(tab)], ["", true]);
  });

  played("Enter after a click doesn't press the button again", async (tab) => {
    await north(tab).click();
    await press(tab, "Enter", "Enter", "Space");
    await tab.page.waitForTimeout(200);
    assert.deepEqual(await sent(tab), [["\\north", false]]);
  });

  for (const key of ["Enter", "Space"]) {
    played(`the keyboard alone still presses buttons, with ${key}`, async (tab) => {
      await open(tab, "Room");
      for (let i = 0; i < 20 && !await north(tab).evaluate((one) => one === one.ownerDocument.activeElement); i++) await press(tab, "Tab");
      await press(tab, key);
      await until(() => sent(tab), [["\\north", false]]);
      await closed(tab);
    });
  }

  played("a field in a panel keeps its typing", async (tab) => {
    await tab.gmcp("Game.Players.List", [{ name: "bob", race: "elf", guild: "mage", level: 88 }]);
    await open(tab, "Players");
    const find = tab.frame("panels").locator("[data-k=find]");
    await find.click();
    await tab.page.keyboard.type("bob");
    assert.equal(await find.inputValue(), "bob");
    await closed(tab);
  });

  played("AltGr, a dead key and a paste land in the line", async (tab) => {
    await open(tab, "Room");
    await act(tab, "key", { key: "@", ctrlKey: true, altKey: true, modifierAltGraph: true });
    await until(() => text(tab), "@");
    await act(tab, "paste", "say hi\nsecond");
    await until(() => text(tab), "@say hi");
    await press(tab, "Escape");
    await open(tab, "Room");
    assert.equal(await focused(tab), false);
    assert.equal(await act(tab, "key", { key: "Dead" }), true, "the browser must go on with a dead key");
    await until(() => focused(tab), true);
    await press(tab, "Escape");
    await open(tab, "Room");
    await act(tab, "paste", "look\r\nsecond");
    await until(() => text(tab), "look");
  });

  played("Ctrl+C doesn't open the line", async (tab) => {
    await open(tab, "Room");
    assert.equal(await act(tab, "key", { key: "c", ctrlKey: true }), true);
    await closed(tab);
  });

  inTab("a password typed before the sign-in goes nowhere", {}, async (tab) => {
    await shows(tab.frame("vitals"), "Not connected");
    await tab.connect();
    await open(tab, "Settings");
    await tab.page.keyboard.type("secret");
    await press(tab, "Enter");
    await act(tab, "paste", "secret");
    await act(tab, "key", { key: "Dead" });
    await shows(tab.page, "You are not signed in. Click in the game's window to type there.");
    assert.deepEqual([await sent(tab), await tab.calls("AddToInputHistory"), await text(tab)], [[], [], ""]);
    for (const frame of tab.page.frames()) {
      const all = await frame.evaluate(() => document.body.innerText + [...document.querySelectorAll("input")].map((one) => one.value));
      assert.ok(!all.includes("secret") && !all.includes("s,"), all);
    }
    await tab.signIn();
    await until(() => tab.page.getByText("You are not signed in.").isVisible(), false);
    await closed(tab);
  });

  played("half a command survives a lost connection", async (tab) => {
    await open(tab, "Room");
    await tab.page.keyboard.type("tell bob");
    await tab.drop();
    await shows(tab.frame("vitals"), "Not connected");
    await tab.page.keyboard.type("more");
    await press(tab, "Enter", "Backspace");
    await act(tab, "paste", "more");
    await shows(tab.page, "You are not signed in.");
    assert.deepEqual([await sent(tab), await text(tab)], [[], "tell bob"]);
    await tab.signIn();
    await until(() => tab.page.getByText("You are not signed in.").isVisible(), false);
    await line(tab).focus();
    await press(tab, "Enter");
    await until(() => sent(tab), [["tell bob", true]]);
  });

  played("Escape clears the line, and leaving keeps half-typed text", async (tab) => {
    const leave = () => tab.page.evaluate(() => {
      document.hasFocus = () => false;
      dispatchEvent(new Event("blur"));
      return new Promise((done) => setTimeout(() => { delete document.hasFocus; done(); }, 50));
    });
    await open(tab, "Room");
    await tab.page.keyboard.type("look");
    await leave();
    assert.deepEqual([await line(tab).isVisible(), await text(tab)], [true, "look"]);
    // This one ends the choice of a letter in an input method.
    await act(tab, "key", { key: "Escape", isComposing: true });
    assert.equal(await text(tab), "look");
    await press(tab, "Escape");
    await closed(tab);
    assert.equal(await text(tab), "");
    await open(tab, "Room");
    await tab.page.keyboard.type("x");
    await press(tab, "Backspace");
    assert.equal(await line(tab).isVisible(), true);
    await leave();
    await closed(tab);
  });

  played("a button that prepares a command fills the line", async (tab) => {
    await open(tab, "Room");
    await tab.page.keyboard.type("old");
    await open(tab, "Character");
    await tab.frame("panels").getByRole("button", { name: /title/i }).first().click();
    await until(() => text(tab), "title ");
    assert.equal(await focused(tab), true);
    await tab.page.keyboard.type("the Bold");
    assert.equal(await text(tab), "title the Bold");
  });

  played("a panel that is drawn again leaves the keyboard in the line", async (tab) => {
    await open(tab, "Settings");
    await tab.frame("panels").locator("[data-k='text larger']").click();
    await shows(tab.frame("panels"), "Text size: 15");
    await tab.page.keyboard.type("lo");
    // A click without the keyboard or the mouse, so that the panel is drawn while the player types.
    await tab.frame("panels").locator("[data-k='text larger']").evaluate((button) => button.click());
    await shows(tab.frame("panels"), "Text size: 16");
    assert.equal(await focused(tab), true);
    await tab.page.keyboard.type("ok");
    assert.equal(await text(tab), "look");
  });

  played("Enter after another click sends what is in the line", async (tab) => {
    await open(tab, "Room");
    await tab.page.keyboard.type("look");
    await open(tab, "Players");
    await press(tab, "Enter");
    await until(() => sent(tab), [["look", true]]);
  });
});
