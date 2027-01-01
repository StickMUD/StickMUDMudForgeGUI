-- lua5.1 tools/preview.lua [day] writes dist/preview.html: the windows as they look in a busy session, without MudForge.
package.path = "tests/?.lua;" .. package.path
local json, scene, fixtures = require("json"), require("scene"), require("fixtures")

local function escaped(value)
  return (json.encode(value):gsub("<", "\\u003c"))
end

local frames = {}
local function frame(title, w, h, c, name)
  local page = c.widgets[name].content
  frames[#frames + 1] = { title = title, w = w, h = h, page = page, raw = c.widgets[name].raw }
end

local function start(mode, settings)
  local c = scene.busy({ saved = { settings = scene.copy({ theme = mode, webTip = true }, settings) } })
  for _, name in ipairs({ "panels", "panels2", "chat", "vitals" }) do
    if c.widgets[name] then
      c.widgets[name].raw = {}
      c.ready(name)
    end
  end
  return c
end

-- What the supporter service sends to "Your flair".
local tiers = [[{"tiers": [{"name": "Friend", "description": "A heart."}, {"name": "Patron", "description": "A frame."}],
  "marks": {"heart": "Friend"}, "defaults": {},
  "links": [{"name": "Patreon", "url": "https://www.patreon.com/example"}], "lasting": null,
  "parts": {"card": {"gold": null, "fire": null, "water": null}, "name": {"plain": null, "gold": "Friend", "fire": "Friend"},
  "frame": {"none": null, "stars": "Patron"}, "movement": {"off": null, "on": "Patron"}}}]]
local own = [[{"tier": "Friend", "choices": {"card": "fire", "name": "gold", "frame": "none", "movement": "off"},
  "words": "Gone fishing", "shown": true, "words_blocked": false}]]

-- The same with every value that a look can have, all of them from the second tier on.
local looks = scene.busy().world.StickMUD.state.looks
local function everything()
  local all, worn = {}, { card = "water", name = "starfall", banner = "wind", frame = "laurel", scene = "spirit",
    movement = "on", edge = "riptide", crest = "harlequin", sweep = "bones" }
  for part, values in pairs(looks) do
    all[part] = {}
    for _, value in ipairs(values) do
      all[part][value] = "Patron"
    end
  end
  local sheet = json.decode(tiers)
  sheet.parts = all
  return json.encode(sheet), json.encode({ tier = "Friend", choices = worn, words = "", shown = true, words_blocked = false })
end

-- Clicks what has this key in the view as it stands, since each drawing has calls of its own.
local function click(c, id, key)
  for _, block in ipairs(c.last("panels", "view", id).view.blocks) do
    for _, one in ipairs(block.kind == "picks" and block.picks or { block }) do
      if one.key == key then
        c.say("panels", "call", { id = one.call })
        c.advance(0)
        return
      end
    end
  end
  error("nothing to click: " .. key)
end

local function flair(mode, sheet, worn, folds)
  local c = start(mode)
  c.receive("Char.Look.Info", { id = ("a"):rep(32), url = "https://supporters.stickmud.com" })
  c.say("panels", "tab", { id = "flair" })
  c.http[#c.http].answer(200, sheet)
  c.advance(0)
  c.receive("Char.Look.Pass", { token = "pass", expires_in = 900 })
  c.advance(0)
  c.http[#c.http].answer(200, worn)
  c.advance(0)
  for _, part in ipairs(folds) do
    click(c, "flair", "fold " .. part)
  end
  return c
end

-- The list of players has the look too, as in the game, or its sweep would be the one that plays.
local function card(mode, look, more)
  fixtures.flair = look
  local c = start(mode)
  c.say("panels", "tab", { id = "players" })
  for _, row in ipairs(c.last("panels", "view", "players").view.rows) do
    if row.name and row.name:find("^Bob") then
      c.say("panels", "call", { id = row.call })
    end
  end
  c.receive("Game.Players.Info", scene.copy(scene.copy(look, more or {}), { name = "bob", level = 88, race = "elf", guild = "mage", gender = "male",
    kingdom = "Tristeza", deity = "boccob", clan = "lantern", clan_name = "The Lanternwrights", age = "41d 6h",
    alignment = "good" }))
  c.advance(0)
  return c
end

for _, mode in ipairs({ arg[1] or "night" }) do
  local c = start(mode)
  frame("Vitals", 820, 72, c, "vitals")
  c.receive("Char.Display.Update", { channels = { newbie = "bold lime", ["newbie brackets"] = "coral", party = "sky" } })
  c.receive("Comm.Channel.List", { { name = "newbie", caption = "Newbie", command = "newbie" },
    { name = "ninjakanbu", caption = "Kanbu", command = "ninjakanbu" } })
  for _, line in ipairs({
    { channel = "newbie", talker = "tam", text = "[Newbie Tam] hi", tag = { "[Newbie ", "]" } },
    { channel = "newbie", talker = "tam", text = "[Newbie Sir Tam] hi", tag = { "[Newbie ", "]" }, setting = "newbie" },
    { channel = "newbie", talker = "", text = "[Newbie Someone] hi", tag = { "[Newbie ", "]" }, setting = "newbie" },
    { channel = "chat", talker = "bob", text = "{Chat} Bob: hi", tag = { "{Chat} ", "" }, setting = "chat" },
    { channel = "newbie", talker = "tam", text = "Newbie, Tam: hi", tag = { "Newbie, ", "" } },
    { channel = "ninjakanbu", talker = "rina", text = "Rina <Kanbu> hi", tag = { "", " <Kanbu>" } },
    { channel = "Party", talker = "", text = "[Party] The party is disbanded.", tag = { "[Party]", "" } },
    { channel = "Tell", talker = "tam", text = "Tam tells you: hi" },
  }) do
    c.receive("Comm.Channel.Text", line)
  end
  frame("Chat", 380, 315, c, "chat")
  for _, id in ipairs({ "room", "bag", "character", "effects", "skills", "players", "party", "events", "help", "display" }) do
    c = start(mode)
    c.receive("Char.Guild.Info", fixtures["Char.Guild.Info"])
    c.say("panels", "tab", { id = id })
    frame(id, 380, 520, c, "panels")
  end
  for _, id in ipairs({ "players", "flair" }) do
    c = start(mode, { webTip = false })
    c.receive("Char.Look.Info", { id = ("a"):rep(32), url = "https://supporters.stickmud.com" })
    c.say("panels", "tab", { id = id })
    frame(id .. " before the yes", 380, 520, c, "panels")
  end
  frame("flair", 380, 520, flair(mode, tiers, own, { "name" }), "panels")
  local sheet, worn = everything()
  frame("flair all parts", 380, 3820, flair(mode, sheet, worn, { "card", "name", "banner", "frame", "scene", "movement", "edge", "crest", "sweep" }), "panels")
  for _, key in ipairs({ "set combat hitting", "page gags", "page links", "page styles" }) do
    c = start(mode)
    c.say("panels", "tab", { id = "display" })
    click(c, "display", key)
    frame("display " .. key, 380, 520, c, "panels")
  end
  for _, one in ipairs({ { "channels", 2900 }, { "brackets", 900, "set channels brackets ring brackets" } }) do
    c = start(mode)
    c.say("panels", "tab", { id = "display" })
    for _, key in ipairs({ "page channels", "fold channels brackets", one[3] }) do
      click(c, "display", key)
    end
    frame("display " .. one[1], 380, one[2], c, "panels")
  end
  for _, one in ipairs({ { "window", 640 }, { "channels", 520 }, { "sound", 640 } }) do
    c = start(mode)
    c.say("panels", "tab", { id = "settings" })
    click(c, "settings", "page " .. one[1])
    frame("settings " .. one[1], 380, one[2], c, "panels")
  end
  c = flair(mode, tiers, own, {})
  click(c, "flair", "see tiers")
  click(c, "flair", "support https://www.patreon.com/example")
  frame("tiers", 380, 520, c, "panels")
  for _, accent in ipairs({ "fire", "wind", "spirit" }) do
    c = start(mode, { accent = accent })
    frame("accent " .. accent, 380, 520, c, "panels")
    c = start(mode, { accent = accent })
    c.receive("Game.Info", { event = "level" })
    c.say("panels", "tab", { id = "character" })
    frame("accent " .. accent .. " moment", 380, 520, c, "panels")
  end
  frame("second window", 380, 520, start(mode, { second = true }), "panels2")
  c = start(mode)
  c.receive("Game.Info", { event = "level" })
  frame("moment", 380, 520, c, "panels")
  local look = fixtures.flair
  frame("card", 380, 520, card(mode, look), "panels")
  local honors = { noble_title = "Baron", clan_leader = 1, top_rankings = { cast = 2, stealth = 6 } }
  frame("card honors", 380, 520, card(mode, look, honors), "panels")
  c = card(mode, look, honors)
  c.receive("Game.Info", { event = "clover4" })
  frame("moment over a card", 380, 520, c, "panels")
  local scenes, borders = { "fire", "water", "earth", "wind", "spirit" }, { "line", "laurel", "thorns", "flames", "stars" }
  -- The first value of an edge is "none".
  for i = 2, #looks.edge do
    local theme, at = looks.edge[i], (i - 2) % 5 + 1
    frame("card " .. theme, 380, 520, card(mode, scene.copy(look, { flair = scene.copy(look.flair, { name = theme, edge = theme,
      crest = theme, sweep = theme, movement = "on", scene = scenes[at], frame = borders[at] }) })), "panels")
  end
end

local out = assert(io.open("dist/preview.html", "w"))
out:write([[<!DOCTYPE html><meta charset="utf-8"><title>Preview</title>
<style>body { margin: 10px; display: flex; flex-wrap: wrap; gap: 10px; background: #555; } iframe { border: 1px solid #000; }</style>
<body><script>
const frames = ]], escaped(frames), [[;
for (const one of frames) {
  const frame = document.createElement("iframe");
  frame.title = one.title;
  frame.width = one.w;
  frame.height = one.h;
  const shim = `<script>window.mudforge = { said: [], onMessage(fn) { this.hear = fn; }, send(event, data) { this.said.push([event, data]);
    if (event === "ready") setTimeout(() => { for (const text of window.raw) this.hear(text); }, 0); } };
    window.raw = ${JSON.stringify(one.raw).replaceAll("<", "\\u003c")};<\/script>`;
  frame.srcdoc = "<!DOCTYPE html><body>" + shim + one.page;
  document.body.append(frame);
}
</script>
]])
out:close()
