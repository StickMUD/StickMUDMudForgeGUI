-- lua5.1 tools/preview.lua [day] writes dist/preview.html: the windows as they look in a busy session, without MudForge.
package.path = "tests/?.lua;" .. package.path
local json, scene = require("json"), require("scene")

local function escaped(value)
  return (json.encode(value):gsub("<", "\\u003c"))
end

local frames = {}
local function frame(title, w, h, c, name)
  local page = c.widgets[name].content
  frames[#frames + 1] = { title = title, w = w, h = h, page = page, raw = c.widgets[name].raw }
end

local function start(mode, asked)
  local c = scene.busy({ saved = { settings = { theme = mode, webTip = asked ~= false } } })
  for _, name in ipairs({ "panels", "chat", "vitals" }) do
    c.widgets[name].raw = {}
    c.ready(name)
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

for _, mode in ipairs({ arg[1] or "night" }) do
  local c = start(mode)
  frame("Vitals", 820, 72, c, "vitals")
  c.receive("Comm.Channel.List", { { name = "newbie", caption = "Newbie", command = "newbie" },
    { name = "ninjakanbu", caption = "Kanbu", command = "ninjakanbu" } })
  for _, line in ipairs({
    { channel = "newbie", talker = "tam", text = "[Newbie Tam] hi", tag = { "[Newbie ", "]" } },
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
    c.say("panels", "tab", { id = id })
    frame(id, 380, 520, c, "panels")
  end
  for _, id in ipairs({ "players", "flair" }) do
    c = start(mode, false)
    c.receive("Char.Look.Info", { id = ("a"):rep(32), url = "https://supporters.stickmud.com" })
    c.say("panels", "tab", { id = id })
    frame(id .. " before the yes", 380, 520, c, "panels")
  end
  c = start(mode)
  c.receive("Char.Look.Info", { id = ("a"):rep(32), url = "https://supporters.stickmud.com" })
  c.say("panels", "tab", { id = "flair" })
  c.http[#c.http].answer(200, tiers)
  c.advance(0)
  c.receive("Char.Look.Pass", { token = "pass", expires_in = 900 })
  c.advance(0)
  c.http[#c.http].answer(200, own)
  c.advance(0)
  for _, block in ipairs(c.last("panels", "view", "flair").view.blocks) do
    if block.key == "fold name" then
      c.say("panels", "call", { id = block.call })
    end
  end
  c.advance(0)
  frame("flair", 380, 520, c, "panels")
  for _, key in ipairs({ "set combat hitting", "page gags", "page links", "page styles" }) do
    c = start(mode)
    c.say("panels", "tab", { id = "display" })
    for _, block in ipairs(c.last("panels", "view", "display").view.blocks) do
      for _, one in ipairs(block.picks and block.kind == "picks" and block.picks or { block }) do
        if one.key == key then
          c.say("panels", "call", { id = one.call })
        end
      end
    end
    c.advance(0)
    frame("display " .. key, 380, 520, c, "panels")
  end
  c = start(mode)
  c.say("panels", "tab", { id = "players" })
  for _, row in ipairs(c.last("panels", "view", "players").view.rows) do
    if row.name and row.name:find("^Bob") then
      c.say("panels", "call", { id = row.call })
    end
  end
  c.receive("Game.Players.Info", scene.copy(require("fixtures").flair, { name = "bob", level = 88, race = "elf", guild = "mage", gender = "male",
    kingdom = "Tristeza", deity = "boccob", clan = "lantern", clan_name = "The Lanternwrights", age = "41d 6h",
    alignment = "good", top_rankings = { cast = 2 } }))
  c.advance(0)
  frame("card", 380, 520, c, "panels")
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
