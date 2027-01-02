// A test in a tab of its own, for the test files.
import assert from "node:assert/strict";
import { after, before, describe, test } from "node:test";
import { chromium } from "playwright-core";
import { open, serve } from "./beip.mjs";

export let browser, server;
before(async () => { [browser, server] = await Promise.all([chromium.launch({ channel: "chrome" }), serve()]); });
after(async () => { await browser?.close(); server?.close(); });

// Several tabs at a time.
export const together = (fn) => describe("in Chrome", { concurrency: 4 }, fn);

// Each test has a tab of its own, and nothing may go wrong in it that the test doesn't name.
export function inTab(name, options, fn) {
  test(name, { concurrency: true, timeout: 20000 }, async () => {
    const tab = await open(browser, { server, ...options });
    tab.page.setDefaultTimeout(5000);
    try {
      await fn(tab);
      assert.deepEqual(tab.problems, []);
    } finally { await tab.close(); }
  });
}
export const shows = (place, text) => place.getByText(text, { exact: false }).first().waitFor();
export async function until(read, wanted) {
  let got;
  for (let i = 0; i < 50; i++) {
    got = await read();
    if (JSON.stringify(got) === JSON.stringify(wanted)) return;
    await new Promise((done) => setTimeout(done, 100));
  }
  assert.deepEqual(got, wanted);
}
