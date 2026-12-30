(function () {
  "use strict";
  const icons = @ICONS@;
  const several = @NAMES@;
  const kind = document.getElementById("app").dataset.kind;
  const app = document.getElementById("app"), tabs = document.getElementById("tabs"), body = document.getElementById("body"),
    over = document.getElementById("over"), ask = document.getElementById("ask");
  const tints = new Set(["fire", "water", "earth", "wind", "spirit", "or", "heart", "ink", "dim"]);
  const tops = {};
  let front = "", drawn = "", mode = "night", askedFrom = null, cardFrom = null;

  // An empty Lua table may arrive as an object.
  const list = (value) => (Array.isArray(value) ? value : []);
  const say = (event, data) => mudforge.send(event, data || {});
  const tint = (name) => {
    const plain = String(name || "").replace(/_tint$/, "").replace(/^gold$/, "or");
    return tints.has(plain) ? `var(--${plain})` : "var(--or)";
  };

  // Every text of the game goes in as text, never as markup.
  function el(tag, options, ...children) {
    const node = document.createElement(tag);
    for (const [name, value] of Object.entries(options || {})) {
      if (value === undefined || value === null || value === false) continue;
      if (name === "class") node.className = value;
      else if (name === "click") node.addEventListener("click", value);
      else if (name === "vars") for (const [key, one] of Object.entries(value)) node.style.setProperty(key, one);
      else node.setAttribute(name, value === true ? "" : value);
    }
    if (tag === "button") node.type = "button";
    node.append(...children.filter((child) => child !== undefined && child !== null && child !== false && child !== ""));
    return node;
  }
  function icon(name, color) {
    const holder = el("span", { "aria-hidden": "true" });
    if (Object.hasOwn(icons, name)) holder.innerHTML = icons[name];
    const drawing = holder.firstElementChild;
    if (drawing && color) drawing.style.color = tint(color);
    return drawing || holder;
  }
  function picture(path, className) {
    const image = el("img", { src: path, alt: "", class: className });
    image.addEventListener("error", () => image.remove());
    return image;
  }
  const face = (path) => (path ? picture(path, "face") : el("span", { class: "face", "aria-hidden": "true" }, icon("person")));
  // What was typed goes out after a moment, or before the next click.
  let waiting = null, waits = 0;
  function sendTyped() {
    clearTimeout(waits);
    if (waiting) say("input", waiting);
    waiting = null;
  }
  // A button if there is something to click, else what it would hold.
  function press(call, options, ...children) {
    if (!call) return el(options.tag || "div", { ...options, tag: null }, ...children);
    return el("button", { ...options, tag: null, click: () => { sendTyped(); say("call", { id: call }); } }, ...children);
  }
  function nameOf(text, color) {
    const colors = several[color] && several[color][mode];
    const node = el("span", { class: colors ? "several" : null }, String(text));
    if (colors) node.style.backgroundImage = `linear-gradient(90deg, ${colors.join(", ")})`;
    else if (color) node.style.color = tint(color);
    return node;
  }
  function gauge(one) {
    const part = typeof one.part === "number" ? Math.min(Math.max(one.part, 0), 1) : null;
    const word = one.word + (one.low ? ", low" : "");
    const track = part === null ? null : el("div", { class: "track", "aria-hidden": "true" }, el("i"));
    if (track) {
      track.firstChild.style.width = `${part * 100}%`;
      track.firstChild.style.setProperty("--c", `var(--${tints.has(one.color) ? one.color : "or"}-fill)`);
    }
    return el("div", { class: "gauge", title: one.tip }, el("p", null, el("span", null, word), el("span", null, one.text || "")), track);
  }

  // ---- A panel ----------------------------------------------------------------------------------------------------

  function row(one) {
    if (one.heading) return el("h3", { class: "heading" }, one.text);
    const actions = list(one.actions);
    const words = el("span", { class: "words" + (one.dim ? " dim" : "") }, nameOf(one.text, one.color),
      one.tag && el("span", { class: "tag" }, one.tag), one.heart && el("span", { class: "heart" }, icon("heart_full")),
      one.note && el("span", { class: "note" }, one.note));
    const main = press(one.call, { class: "main", title: one.tip, "aria-label": one.call ? one.name : null, "data-k": one.key },
      (one.portrait || one.person) && face(one.portrait), one.icon && icon(one.icon, one.tint), words,
      one.right !== undefined && el("span", { class: "right", "data-v": one.key }, one.right));
    main.style.setProperty("--in", one.indent || 0);
    const marks = actions.filter((action) => action.mark), acts = actions.filter((action) => !action.mark);
    return el("div", { class: "row" + (one.framed ? " framed" : "") }, one.banner && picture(one.banner, "banner"), main,
      marks[0] && el("div", { class: "marks" }, ...marks.map((mark) => el("span", { title: mark.tip }, mark.text))),
      acts[0] && el("div", { class: "acts" }, ...acts.map((action) => press(action.call,
        { title: action.tip, "aria-label": action.tip, "data-k": `${one.key} ${action.text}` }, action.text))));
  }
  function find(panel, input) {
    const field = el("input", { placeholder: input.hint, "aria-label": input.name, "data-k": "find", spellcheck: "false" });
    field.value = input.value || "";
    const clear = el("button", { class: "plain", title: "Clear", "aria-label": "Clear", click: () => {
      field.value = "";
      say("input", { panel, text: "" });
      field.focus();
    } }, icon("close"));
    clear.hidden = !field.value;
    let timer;
    field.addEventListener("input", () => {
      clear.hidden = !field.value;
      clearTimeout(timer);
      timer = setTimeout(() => say("input", { panel, text: field.value }), 150);
    });
    return el("div", { class: "find" }, field, clear);
  }
  function place(room) {
    const node = el("div", { class: "place" }, el("h2", null, room.name), room.area && el("div", { class: "dim" }, room.area));
    if (tints.has(room.realm)) node.style.setProperty("--realm", `var(--${room.realm})`);
    if (list(room.offers)[0]) node.append(el("div", { class: "chips" }, ...list(room.offers).map((one) => el("span", null, icon(one.icon), one.text))));
    if (list(room.exits)[0]) node.append(el("div", { class: "chips" }, ...list(room.exits).map((one) => press(one.call,
      { title: one.tip, "data-k": `exit ${one.text}` }, one.text))));
    return node;
  }

  const blocks = {
    words: (one) => el("p", { class: "nothing" }, one.text),
    heading: (one) => press(one.call, { class: "heading", title: one.tip, "data-k": `heading ${one.text}` }, one.text),
    button: (one) => el("div", { class: "chips" }, press(one.call, { class: "plain", "data-k": one.text }, one.text)),
    gauge,
    person: (one) => press(one.call, { class: "person" + (one.small ? " small" : ""), "data-k": `person ${one.name}` }, face(one.portrait),
      el("span", { class: "words" }, one.small ? el("b", null, one.name) : el("h2", null, one.name), el("span", { class: "note" }, one.text || ""))),
    fact: (one) => el("div", { class: "fact" }, press(one.call, { title: one.tip, "data-k": `fact ${one.word}` },
      el("span", null, one.word), el("span", { "data-v": one.key }, one.text))),
    stats: (one) => el("div", { class: "stats" }, ...list(one.cells).map((cell) => el("div", { class: cell.mark,
      title: cell.mark && (cell.mark === "low" ? "Lower than it should be" : "Higher than usual") }, cell.word, el("b", null, cell.text)))),
    chips: (one) => el("div", { class: "chips" }, ...list(one.chips).map((chip) => el("span", null, icon(chip.icon), chip.text))),
    tiles: (one) => el("div", { class: "tiles" }, ...list(one.tiles).map((tile) => el("span",
      { class: (tile.has ? "has" : "") + (tile.damaged ? " damaged" : ""), title: tile.tip, role: "img", "aria-label": tile.tip }, icon(tile.icon)))),
  };

  // Words as the game would write them. Only a plain color goes into the page.
  const hexed = (color) => (/^#[0-9a-f]{6}$/i.test(color) ? color : "");
  function sample(text, look, options) {
    // Each line has a kind of its own, so each has an element of its own.
    const lined = list(look && look.lines).filter((one) => /^(underline|line-through|overline)$/.test(one.at)).reduce((inner, one) => {
      const line = el("span", null, inner);
      line.style.textDecorationLine = one.at;
      if (/^(wavy|dotted|dashed)$/.test(one.kind || "")) line.style.textDecorationStyle = one.kind;
      line.style.textDecorationColor = hexed(look.line);
      return line;
    }, text);
    const node = el("span", { class: "sample", ...options }, lined);
    if (!look) return node;
    node.style.color = hexed(look.color);
    node.style.backgroundColor = hexed(look.back);
    if (look.bold) node.style.fontWeight = 700;
    if (look.italic) node.style.fontStyle = "italic";
    return node;
  }
  // Black or white, whichever is easier to read on a color.
  function inkOn(hex) {
    const [red, green, blue] = [1, 3, 5].map((at) => parseInt(hex.slice(at, at + 2), 16) / 255)
      .map((part) => (part <= 0.04045 ? part / 12.92 : ((part + 0.055) / 1.055) ** 2.4));
    return 0.2126 * red + 0.7152 * green + 0.0722 * blue > 0.179 ? "#000" : "#fff";
  }
  const pick = (one) => press(one.call, { class: "pick", "aria-pressed": one.chosen === undefined ? null : String(one.chosen),
    "aria-label": one.name, "data-k": one.key || one.name }, one.text);
  const picks = (one) => el("div", { class: "picks", role: "group", "aria-label": one.name }, ...list(one.picks).map(pick));
  Object.assign(blocks, {
    bar: (one) => el("div", { class: "find bar" }, ...list(one.buttons).map((button) => press(button.call,
      { class: "plain" + (button.strong && !button.off ? " strong" : ""), title: button.name, "data-k": button.key,
        "aria-disabled": button.off ? "true" : null }, button.text)),
      one.says && el("p", { "aria-hidden": "true" }, one.says)),
    card: (one) => el("div", { class: "worn" }, cardTop(one.card)),
    row: (one) => row(one.row),
    // The same element each time, so that a screen reader hears what changes in it. One that is only spoken stands
    // for the words in the bar.
    status: (one) => {
      const node = body.querySelector(".status") || el("p", { role: "status" });
      node.className = (one.spoken ? "unseen" : "hint") + " status";
      if (node.textContent !== one.text) node.textContent = one.text;
      return node;
    },
    // It stays too while the player types, until the text comes from somewhere else. What was typed and is not sent yet
    // is newer than that text.
    field: (one) => {
      const old = body.querySelector(".field");
      if (old && waiting) old.dataset.set = one.set;
      if (old && old.dataset.set === String(one.set)) return old;
      const panel = front;
      const input = el("input", { placeholder: one.hint, "data-k": one.key, spellcheck: "true", "aria-label": `${one.title}. ${one.hint}` });
      input.value = one.value || "";
      input.addEventListener("input", () => {
        waiting = { panel, text: input.value };
        clearTimeout(waits);
        waits = setTimeout(sendTyped, 150);
      });
      return el("div", { class: "field", "data-set": one.set }, el("span", { "aria-hidden": "true" }, one.title), input);
    },
    choices: (one) => el("div", { class: "swatches choices", role: "group", "aria-label": one.name }, ...list(one.choices).map((choice) =>
      press(choice.call, { class: "pick", "aria-pressed": String(choice.chosen === true), "aria-label": choice.name, "data-k": choice.key },
        choice.image && picture(choice.image, "thumb"), nameOf(choice.text, choice.color), choice.note && el("small", null, choice.note)))),
    fold: (one) => press(one.call, { class: "heading fold", "aria-expanded": String(one.open === true), "data-k": one.key }, one.text),
    hint: (one) => el("p", { class: "hint" }, one.text),
    picks: (one) => el("div", { class: "pickrow" }, one.title && el("span", null, one.title), picks(one)),
    sample: (one) => el("div", { class: "preview" }, sample(one.text, one.look)),
    setting: (one) => el("div", { class: "setting" }, press(one.call, { class: "main", "data-k": one.key,
      title: one.call ? `Change ${one.name}` : null }, el("span", { class: "words" }, one.look ? sample(one.name, one.look) : el("b", null, one.name),
      one.says && el("span", { class: "unseen" }, `: ${one.says}.`), one.note && el("span", { class: "note" }, one.note))),
    list(one.picks)[0] && picks({ name: one.name, picks: one.picks })),
    swatches: (one) => el("div", { class: "swatches" }, ...list(one.swatches).map((swatch) => {
      const node = pick({ ...swatch, chosen: swatch.chosen === true });
      if (hexed(swatch.hex)) {
        node.style.backgroundColor = swatch.hex;
        node.style.color = inkOn(swatch.hex);
      }
      return node;
    })),
  });

  // The game's own pages are Markdown, of which this knows what they use.
  function inline(node, text) {
    const marks = /!!([^!]+)!!|\{\{([^;}]+);[^}]*\}\}|`([^`]+)`|\*\*([^ *].*?)\*\*|\*([^ *][^*]*)\*/g;
    text = text.replace(/%\^[A-Z_]*%\^/g, "");
    let at = 0;
    for (const found of text.matchAll(marks)) {
      node.append(text.slice(at, found.index));
      const plain = found[1] || found[2];
      node.append(plain ? plain : el(found[3] ? "code" : found[4] ? "b" : "i", null, found[3] || found[4] || found[5]));
      at = found.index + found[0].length;
    }
    node.append(text.slice(at));
    return node;
  }
  function read(text) {
    const page = el("div", { class: "page" });
    let open = null, code = null, table = null;
    for (const line of text.replace(/\r/g, "").split("\n")) {
      const words = line.trim();
      if (words.startsWith("```")) {
        code = code ? null : page.appendChild(el("pre"));
        open = table = null;
      } else if (code) {
        code.append(line + "\n");
      } else if (words.startsWith("|")) {
        const cells = words.replace(/^\||\|$/g, "").split("|").map((cell) => cell.trim());
        const first = !table;
        table = table || page.appendChild(el("table"));
        if (!cells.every((cell) => /^:?-*:?$/.test(cell))) table.append(el("tr", null, ...cells.map((cell) => inline(el(first ? "th" : "td"), cell))));
        open = null;
      } else {
        table = null;
        const heading = words.match(/^(#+) +(.*?) *#*$/), item = line.match(/^\s*([-*+]|\d+[.)]) +(.+)$/);
        if (!words) open = null;
        else if (heading) {
          page.append(inline(el(heading[1].length === 1 ? "h2" : "h3"), heading[2]));
          open = null;
        } else if (/^([-=_~*])\1{2,}$/.test(words)) {
          page.append(el("hr"));
          open = null;
        } else if (item) {
          const tag = /\d/.test(item[1]) ? "OL" : "UL";
          const last = page.lastElementChild;
          const holder = last && last.tagName === tag ? last : page.appendChild(el(tag.toLowerCase()));
          open = holder.appendChild(inline(el("li"), item[2]));
        } else if (open) {
          open.append(" ");
          inline(open, words);
        } else open = page.appendChild(inline(el("p"), words));
      }
    }
    return page;
  }

  function panel(id, view) {
    if (id !== front) return;
    // The search field stays, so that what is typed there meanwhile is not lost.
    // One panel can have several places, each with a top of its own. keep says that one comes back to where one was.
    const spot = view.at ? `${id} ${view.at}` : id;
    if (drawn) tops[drawn] = body.scrollTop;
    const same = drawn === spot, kept = same && view.input && body.querySelector(".find");
    const at = same || view.keep ? tops[spot] || 0 : 0, held = document.activeElement && document.activeElement.dataset.k;
    const made = [];
    if (view.kind === "page") {
      made.push(el("div", { class: "find" }, press(view.back, { class: "plain", "data-k": "back" }, "Back")));
      made.push(view.text ? read(view.text) : el("p", { class: "nothing" }, view.waiting || ""));
      const links = list(view.links);
      if (links[0]) made.push(el("h3", { class: "heading" }, view.title), el("div", { class: "chips" }, ...links.map((link) => press(link.call, {}, link.text))));
    } else if (view.kind === "blocks") {
      for (const one of list(view.blocks)) if (Object.hasOwn(blocks, one.kind)) made.push(blocks[one.kind](one));
    } else {
      if (view.input) made.push(kept || find(id, view.input));
      if (view.room) made.push(place(view.room));
      const rows = list(view.rows);
      if (rows[0]) made.push(...rows.map(row));
      else if (!view.room && view.empty) made.push(el("p", { class: "nothing" }, view.empty));
    }
    for (const node of [...body.children]) if (!made.includes(node)) node.remove();
    // What stays is not moved, or it would lose the focus.
    let next = body.firstChild;
    for (const node of made) {
      if (node === next) next = next.nextSibling;
      else body.insertBefore(node, next);
    }
    drawn = spot;
    body.scrollTop = at;
    if (held && (same || view.at) && document.activeElement === document.body) {
      const all = [...body.querySelectorAll("[data-k]")];
      const again = all.find((node) => node.dataset.k === held) || all.find((node) => node.dataset.k === view.focus);
      if (again) again.focus({ preventScroll: true });
    }
  }
  function values(all) {
    for (const node of document.querySelectorAll("[data-v]")) {
      const value = all && all[node.dataset.v];
      if (value !== undefined && node.textContent !== String(value)) node.textContent = value;
    }
  }

  // ---- The tabs ---------------------------------------------------------------------------------------------------

  function drawTabs(message) {
    front = message.front;
    const all = list(message.tabs), held = tabs.contains(document.activeElement);
    tabs.hidden = false;
    tabs.replaceChildren(...all.map((tab) => el("button", {
      role: "tab", "aria-selected": String(tab.id === front), tabindex: tab.id === front ? 0 : -1, title: tab.title + (tab.note ? `, ${tab.note}` : ""),
      "aria-label": tab.title + (tab.note ? `, ${tab.note}` : "") + (tab.fresh ? ", new" : ""), class: tab.fresh && tab.id !== front ? "fresh" : null,
      click: () => say("tab", { id: tab.id }),
    }, tab.icon && icon(tab.icon), (!tab.icon || tab.id === front) && tab.title, tab.note && (!tab.icon || tab.id === front) && el("small", null, tab.note))));
    if (held) tabs.querySelector("[aria-selected=true]").focus();
  }
  tabs.addEventListener("keydown", (event) => {
    const all = [...tabs.children], at = all.indexOf(document.activeElement);
    const step = { ArrowRight: 1, ArrowLeft: -1 }[event.key];
    if (!step || at < 0) return;
    event.preventDefault();
    all[(at + step + all.length) % all.length].click();
  });

  // ---- The card and the question ----------------------------------------------------------------------------------

  function cardTop(card, ...more) {
    const signs = [card.staff && "Staff", card.away && "Away", card.pk && "PK"].filter(Boolean);
    const top = el("div", { class: "top" + (card.scene ? " pictured" : "") }, card.scene && picture(card.scene, "scene"),
      el("div", { class: "portrait" }, face(card.portrait), card.frame && picture(card.frame, "frame")),
      el("div", { class: "words" }, el("h2", null, nameOf(card.name, card.color), card.tag && el("span", { class: "tag" }, card.tag),
        card.heart && el("span", { class: "heart", title: "Supports StickMUD" }, icon("heart_full"))), el("div", null, card.who),
      card.words && el("div", null, el("i", null, `“${card.words}”`)),
      signs[0] && el("div", { class: "note" }, signs.join(", "))), ...more);
    const band = String(card.band || "gold").replace("gold", "or");
    top.style.setProperty("--band", `var(--${tints.has(band) ? band : "or"}-fill)`);
    return top;
  }
  function closeCard() {
    say("closeCard");
  }
  function drawCard(card) {
    const field = over.querySelector("input"), typed = field && over.dataset.name === (card && card.name) ? field.value : "";
    const inField = field && document.activeElement === field;
    if (!card) {
      over.hidden = true;
      over.replaceChildren();
      if (cardFrom && cardFrom.isConnected) cardFrom.focus();
      cardFrom = null;
      return;
    }
    if (over.hidden) cardFrom = document.activeElement;
    const fresh = over.hidden || over.dataset.name !== card.name;
    over.dataset.name = card.name;
    const top = cardTop(card, el("button", { class: "close", "aria-label": "Close", title: "Close", click: closeCard }, icon("close")));
    const actions = list(card.actions), made = [top];
    if (actions[0]) made.push(el("div", { class: "buttons" }, ...actions.map((one) => press(one.call, { class: "plain", title: one.tip }, one.text))));
    if (card.tell) {
      const input = el("input", { placeholder: `Tell ${card.name}`, "aria-label": `Tell ${card.name}`, maxlength: 1000 });
      input.value = typed;
      const form = el("form", null, input, el("button", { class: "plain strong", click: () => form.requestSubmit() }, "Send"));
      form.addEventListener("submit", (event) => {
        event.preventDefault();
        if (input.value.trim()) say("tell", { text: input.value });
        input.value = "";
      });
      made.push(form);
    }
    made.push(...list(card.facts).map(blocks.fact));
    over.replaceChildren(...made);
    over.hidden = false;
    if (fresh) over.querySelector(".close").focus();
    else if (inField && over.querySelector("input")) over.querySelector("input").focus();
  }
  function drawAsk(message) {
    askedFrom = document.activeElement;
    const no = el("button", { class: "plain", click: closeAsk }, "Cancel");
    ask.replaceChildren(el("p", { id: "question" }, message.question), el("div", { class: "buttons" },
      el("button", { class: "plain strong", click: () => { say("call", { id: message.call }); closeAsk(); } }, message.word), no));
    ask.hidden = false;
    no.focus();
  }
  function closeAsk() {
    ask.hidden = true;
    if (askedFrom && askedFrom.isConnected) askedFrom.focus();
  }
  document.addEventListener("keydown", (event) => {
    if (event.key !== "Escape") return;
    if (!ask.hidden) closeAsk();
    else if (!over.hidden) closeCard();
  });

  // ---- The chat ---------------------------------------------------------------------------------------------------

  function chatLine(one) {
    const act = (what) => () => say("line", { id: one.id, what });
    const lead = (side) => one[side] && (one.talk === side
      ? el("button", { class: "lead", title: "Talk on this channel", click: act("talk") }, one[side]) : el("span", { class: "lead" }, one[side]));
    const node = el("div", { class: "line" }, one.time && el("span", { class: "dim" }, `${one.time} `), lead("before"),
      one.who && el("button", { class: "who", title: `About ${one.who}`, click: act("who") }, one.who),
      lead("after"), one.text,
      one.reply && el("button", { class: "reply", click: act("reply") }, "Reply"));
    node.style.setProperty("--t", tint(one.tint));
    return node;
  }
  function drawLines(message) {
    const atEnd = body.scrollHeight - body.scrollTop - body.clientHeight < 30;
    const made = list(message.lines).map(chatLine);
    if (message.fresh) {
      body.setAttribute("role", "log");
      body.setAttribute("aria-label", "Chat");
      body.replaceChildren(...(made[0] ? made : [el("p", { class: "nothing" }, message.empty || "")]));
    } else {
      const nothing = body.querySelector(".nothing");
      if (nothing) nothing.remove();
      body.append(...made);
      const lines = body.querySelectorAll(".line");
      for (let i = 0; i < lines.length - (message.most || 200); i++) lines[i].remove();
    }
    const old = document.getElementById("new");
    if (message.fresh || atEnd) {
      if (old) old.remove();
      body.scrollTop = body.scrollHeight;
    } else {
      body.append(old || el("button", { id: "new", class: "plain strong", click: () => { body.scrollTop = body.scrollHeight; } }, "New lines"));
    }
  }
  if (kind === "chat") body.addEventListener("scroll", () => {
    const more = document.getElementById("new");
    if (more && body.scrollHeight - body.scrollTop - body.clientHeight < 30) more.remove();
  });

  // ---- The vitals -------------------------------------------------------------------------------------------------

  const effectTints = { affliction: "fire", buff: "earth", defense: "water", ability: "or", cooldown: "dim" };
  function drawVitals(message) {
    if (message.note || !list(message.bars)[0]) {
      body.replaceChildren(el("p", { class: "dim" }, message.note || ""));
      return;
    }
    const bars = list(message.bars).map((bar) => gauge({ ...bar, low: !bar.enemy && bar.part < 0.25 }));
    const chips = list(message.chips).map((chip) => {
      const node = el("span", { title: chip.tip }, chip.text, " ", el("i", { "data-v": chip.key }, chip.right || ""));
      node.style.setProperty("--c", tint(effectTints[chip.what] || "dim"));
      return node;
    });
    body.replaceChildren(el("div", { class: "bars" }, face(message.portrait), ...bars), ...(chips[0] ? [el("div", { class: "effects" }, ...chips)] : []));
  }

  const hear = {
    look(message) {
      mode = message.mode === "day" ? "day" : "night";
      app.dataset.mode = mode;
      app.style.fontSize = `${Number(message.size) || 14}px`;
    },
    tabs: drawTabs,
    view: (message) => panel(message.panel, message.view || {}),
    values: (message) => values(message.values),
    card: (message) => drawCard(message.card),
    confirm: drawAsk,
    lines: drawLines,
    vitals: drawVitals,
  };
  mudforge.onMessage((text) => {
    const message = JSON.parse(text);
    if (Object.hasOwn(hear, message.t)) hear[message.t](message);
  });
  say("ready");
})();
