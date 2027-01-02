// The command line of the page. BeipMU can't give the keyboard back to the game's window, so after a click in a window
// of the page this takes what the player types.
export function commandLine({ send, why }) {
  const form = document.getElementById("line"), input = form.querySelector("input"), says = document.getElementById("says");
  // Whether the player's last act was a click. Then a key types, and after Tab it works the buttons as in any page.
  let clicked = false;

  const focused = () => document.activeElement === input;
  function close() {
    form.hidden = true;
    says.textContent = "";
  }
  // Whether the line may take something now. If not, it says why.
  function may() {
    const reason = why();
    input.readOnly = reason !== "";
    says.textContent = reason && `${reason} Click in the game's window to type there.`;
    return !reason;
  }
  function focus() {
    form.hidden = false;
    window.focus();
    input.focus();
  }
  function type(text) {
    if (!may()) return;
    focus();
    input.setRangeText(text, input.selectionStart, input.selectionEnd, "end");
  }
  function lead(text) {
    if (!may()) return;
    input.value = text;
    focus();
    input.setSelectionRange(text.length, text.length);
  }
  function enter() {
    if (!may() || !input.value.trim()) return;
    send(input.value);
    input.value = "";
  }

  const taken = (event) => { event.preventDefault(); event.stopImmediatePropagation(); };
  const inField = (event) => event.target.closest?.("input, textarea, select");
  function key(event) {
    if (event.key === "Tab") clicked = false;
    if (event.target === input) {
      // Before the key does something, as the connection may have gone.
      may();
      if (event.key === "Escape" && !event.isComposing) {
        input.value = "";
        close();
      }
      return;
    }
    if (inField(event)) return;
    if (event.key.startsWith("Arrow")) clicked = false;
    if ((event.ctrlKey || event.altKey || event.metaKey) && !event.getModifierState("AltGraph")) return;
    if (event.key === "Enter") {
      if (!clicked) return;
      taken(event);
      if (input.value) {
        focus();
        enter();
      }
    } else if (event.key === "Dead" || event.key === "Process") {
      // The browser makes the letter, and puts it where the keyboard is by then.
      if (may()) focus(); else taken(event);
    } else if (event.key.length === 1 && (clicked || event.key !== " ")) {
      taken(event);
      type(event.key);
    }
  }
  function paste(event) {
    if (event.target !== input && inField(event)) return;
    taken(event);
    type(event.clipboardData.getData("text").split(/[\r\n]/, 1)[0]);
  }
  // Empty, it goes when the keyboard is no longer in this page or a window of it.
  const left = () => void setTimeout(() => { if (!document.hasFocus() && !input.value) close(); });

  function watch(one) {
    one.addEventListener("pointerdown", () => { clicked = true; }, true);
    one.addEventListener("keydown", key, true);
    one.addEventListener("paste", paste, true);
    one.addEventListener("blur", left);
  }
  watch(window);
  form.addEventListener("submit", (event) => {
    event.preventDefault();
    enter();
  });

  return {
    type, lead, watch,
    // After news of the connection: what it said may no longer be so.
    look() {
      if (says.textContent && may() && !input.value && !focused()) close();
    },
  };
}
