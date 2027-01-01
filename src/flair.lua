-- The player's own look. It is tried on here and worn with one button, and the supporter service says how that went.
local boards, bus, card, looks = StickMUD.boards, StickMUD.bus, StickMUD.card, StickMUD.looks
local panels, parts, state, timers = StickMUD.panels, StickMUD.parts, StickMUD.state, StickMUD.timers
local lower, capital = state.lower, state.capital
-- Kept from here, as in the Mudlet GUI, whose panel shows the same row.
local rowOf = panels.defs.players.row

local switchTitle = "Show that I support StickMUD"
local unseen = "Others see this once you turn on “" .. switchTitle .. "”."
local howToLink = "Do you support StickMUD already? Type “link discord” in the game, and then “link share yes”. Your "
  .. "tier can take some hours to show."
-- What a save ends with that may have gone well or not.
local unsureSays = looks.sentences[3]

-- set counts how often the field got a text that the player did not type.
-- tiers is whether the page of the tiers is open: false from its button Back to the next drawing, and nil without it.
local panel = { id = "flair", title = "Your flair", icon = "heart",
  topics = { "flair", "tiers" }, picks = {}, open = {}, text = "", base = "", set = 0 }

-- The parts in the order of their tiers. "called" is a part's name in a sentence.
local sections = {
  { part = "card", title = "Card color", called = "the card color", note = "The band behind your portrait." },
  { part = "name", title = "Name color", called = "the name color" },
  { part = "banner", title = "Banner in the list", called = "the banner", picture = parts.bannerPath },
  { part = "frame", title = "Portrait frame", called = "the frame", picture = parts.framePath },
  { part = "scene", title = "Scene on your card", called = "the scene", picture = parts.scenePath },
  { part = "movement", title = "Movement", called = "movement", words = { off = "Still", on = "Moving" },
    note = "A light goes over your name, and your frame, scene and edge move." },
  { part = "edge", title = "Edge around your card", called = "the edge",
    note = "It moves with Movement on." },
  { part = "crest", title = "Crest on your card", called = "the crest", picture = parts.crestPath },
  { part = "sweep", title = "Sweep across your card", called = "the sweep",
    note = "It plays when your card opens, with Movement on." },
}
local themes = StickMUD.lookData.themes

local function again()
  panels.refresh("flair")
end

local function isSaving()
  return state.saving ~= nil and state.saving.doing == "saving"
end

local function trim(text)
  return text:match("^%s*(.-)%s*$")
end

-- The tier that a value needs, or nil when the service does not offer it.
local function need(part, value)
  return state.flair.parts[part][value]
end

local function wanted(part)
  return panel.picks[part] or state.flair.choices[part]
end

local function tierName(tier)
  return state.flair.tiers[tier].name
end

local function wordOf(section, value)
  return section.words and section.words[value] or themes[value] and themes[value].title or capital(value)
end

-- What the player wrote and does not wear yet, or nil.
local function newWords()
  local words = trim(panel.text)
  return not state.flair.blocked and words ~= panel.base and words or nil
end

local function write(text)
  panel.text, panel.set = text, panel.set + 1
end

-- Takes over what the service has said since the last drawing. Only what the player has not touched goes along.
local function settle()
  local flair = state.flair
  local worn = flair.words or ""
  if panel.owner ~= state.chatOwner then
    panel.owner, panel.picks, panel.sentWords, panel.base, panel.unsure = state.chatOwner, {}, nil, worn, false
    write(worn)
  end
  if flair ~= panel.seen then
    local words = trim(panel.text)
    -- The same words stay as they are in the field, since the player may be typing on.
    if words ~= worn and (words == panel.base or words == panel.sentWords) then
      write(worn)
    end
    panel.seen, panel.base, panel.sentWords, panel.unsure = flair, worn, nil, false
  elseif not isSaving() then
    panel.sentWords = nil
  end
  if state.saving and state.saving.said == unsureSays then
    panel.unsure = true
  end
  -- While it saves, a pick may be a way back to what is still worn.
  if not isSaving() then
    for part, value in pairs(panel.picks) do
      if value == flair.choices[part] or not need(part, value) then
        panel.picks[part] = nil
      end
    end
  end
end

-- What can be worn now as looks.save() takes it, or nil without any. Then the parts above the player's tier, each
-- { called, tier }, and whether some of what can be worn is seen only with the switch on.
local function changes()
  local change, above, hidden = { choices = {}, words = newWords() }, {}, false
  for _, section in ipairs(sections) do
    local value = panel.picks[section.part]
    local tier = value and need(section.part, value)
    if tier and tier > state.flair.tier then
      above[#above + 1] = { section.called, tier }
    elseif tier then
      change.choices[section.part] = value
      hidden = hidden or tier > 0 and not state.flair.shown
    end
  end
  return (change.words or next(change.choices)) and change or nil, above, hidden
end

local function together(names)
  local last = table.remove(names)
  return names[1] and table.concat(names, ", ") .. " and " .. last or last
end

-- What stands below the card, and whether there is something to wear.
local function judged()
  local flair, saving = state.flair, state.saving or {}
  local change, above, hidden = changes()
  if saving.said then
    return saving.said, change ~= nil
  elseif isSaving() then
    return "Saving.", false
  elseif above[1] then
    local names, highest = {}, 0
    for i, one in ipairs(above) do
      names[i], highest = one[1], math.max(highest, one[2])
    end
    return string.format("With %s you get %s.%s", tierName(highest), together(names),
      change and " You can wear the rest now." or ""), change ~= nil
  elseif change then
    return hidden and unseen or "Others see this once you wear it.", true
  elseif panel.unsure then
    return "Your last change may be saved or not.", false
  end
  local kept = 0
  for part, value in pairs(flair.choices) do
    kept = math.max(kept, need(part, value) or 0)
  end
  if kept > flair.tier then
    return "Some of this is kept for you. Others see it when you have " .. tierName(kept) .. ".", false
  end
  return kept > 0 and not flair.shown and unseen or "You're wearing this.", false
end

-- The player as others would see them with all of it.
local function madeUp()
  local flair, status = state.flair, state.status
  local name = status.name or ""
  local made = { name = name, race = status.race, gender = status.gender, guild = status.guild, level = status.level }
  for _, one in ipairs(state.players) do
    if lower(one.name) == lower(name) then
      made = { name = one.name, race = one.race, gender = one.gender, guild = one.guild, level = one.level,
        tag = one.tag, staff = one.staff, away = one.away, pk = one.pk }
    end
  end
  local tier = flair.shown and flair.tier or 0
  made.heart, made.line, made.flair = tier >= flair.marks.heart, tier >= flair.marks.line, {}
  made.words = state.wordsOf(flair.blocked and flair.words or not flair.blocked and trim(panel.text) or nil)
  for _, section in ipairs(sections) do
    made.flair[section.part] = wanted(section.part)
  end
  return made
end

-- ---- What can be clicked ----------------------------------------------------------------------------------------

-- The look may be gone by the time of the click.
local function does(fn)
  return boards.call(panel, function()
    if state.flair then
      fn()
      again()
    end
  end)
end

-- The player goes on after what the service said. When it is not clear what was saved, the look is read again.
local function goOn()
  looks.heard()
  if panel.unsure then
    looks.edit()
  end
end

local function wear()
  settle()
  local change = changes()
  local _, ready = judged()
  if ready and looks.save(change) then
    panel.sentWords = change.words
  end
end

local function reset()
  goOn()
  panel.picks = {}
  write(panel.base)
end

panel.input = { enter = function(text)
  if text ~= panel.text then
    panel.text = text
    goOn()
    again()
  end
end }

-- ---- What the page draws ----------------------------------------------------------------------------------------

local function addWords(blocks)
  local flair = state.flair
  if flair.blocked then
    blocks[#blocks + 1] = { kind = "hint", text = "An admin has stopped you from setting words." }
    if flair.words then
      blocks[#blocks + 1] = { kind = "button", text = "Remove my words",
        call = does(function() looks.save({ words = "" }) end) }
    end
    return
  end
  blocks[#blocks + 1] = { kind = "field", title = "Your words", key = "words", value = panel.text, set = panel.set,
    hint = string.format("Up to %d characters", state.longestWords) }
end

local function addSection(blocks, section)
  local choices, now, above = {}, wanted(section.part), false
  for _, value in ipairs(state.looks[section.part]) do
    local tier = need(section.part, value)
    if tier then
      local word = wordOf(section, value)
      local locked = tier > state.flair.tier
      above = above or locked
      choices[#choices + 1] = { text = word, key = section.part .. " " .. value, chosen = value == now,
        color = section.part ~= "movement" and parts.tintOf(value) or nil,
        image = section.picture and section.picture(value) or nil, note = locked and tierName(tier) or nil,
        name = section.title .. ": " .. word .. (tier > 0 and ". Comes with " .. tierName(tier) or ""),
        call = does(function()
          panel.picks[section.part] = value
          goOn()
        end) }
    end
  end
  if #choices < 2 then
    return
  end
  local open = panel.open[section.part] or false
  blocks[#blocks + 1] = { kind = "fold", key = "fold " .. section.part, open = open,
    text = section.title .. ": " .. wordOf(section, now),
    call = does(function() panel.open[section.part] = not open end) }
  if open then
    if section.note then
      blocks[#blocks + 1] = { kind = "hint", text = section.note }
    end
    if above then
      blocks[#blocks + 1] = { kind = "hint",
        text = "You can try all of them on. The small name is the tier that one comes with." }
    end
    blocks[#blocks + 1] = { kind = "choices", name = section.title, choices = choices }
  end
end

local function addSupport(blocks)
  local flair = state.flair
  if flair.tier > 0 then
    local function switch(text, shown)
      return { text = text, chosen = flair.shown == shown, key = "shown " .. text, name = switchTitle .. ": " .. text,
        call = does(function()
          if flair.shown ~= shown then
            looks.save({ shown = shown })
          end
        end) }
    end
    blocks[#blocks + 1] = { kind = "picks", name = switchTitle, title = switchTitle,
      picks = { switch("On", true), switch("Off", false) } }
    blocks[#blocks + 1] = { kind = "hint", text = "Your tier is " .. tierName(flair.tier) .. ". Thank you. "
      .. (flair.shown and "Others see it, and what comes with it."
      or "Others don't see it, or what comes with it, until you turn this on.") }
  else
    blocks[#blocks + 1] = { kind = "hint", text = howToLink }
  end
  blocks[#blocks + 1] = { kind = "button", key = "see tiers", text = "See what each tier adds",
    call = does(function() panel.tiers, panel.linkSays = true, "" end) }
end

-- The guide of MudForge does not say that a page may open a website, so the link goes to the game's window.
local function support(link)
  echo("Support on " .. link.name .. ": " .. link.url, "#dfb250")
  if hyperlink then
    hyperlink("[Open it in your browser]", link.url, { hint = link.url })
  end
  panel.linkSays = string.format(hyperlink and "The link to %s is in the game's window now. Click it there."
    or "Copy the address of %s into your browser.", link.name)
end

-- What each tier adds, as the service has it.
local function tiersPage()
  local flair, sheet, words = state.flair, looks.tiers(), StickMUD.choices.support
  local blocks = { { kind = "bar", buttons = { { text = "Back", key = "back", name = "Back to Your flair",
    call = does(function() panel.tiers = false end) } } } }
  if flair.tier > 0 then
    blocks[2] = { kind = "hint", text = string.format("Thank you for supporting StickMUD. Your tier is %s.",
      tierName(flair.tier)) }
  end
  blocks[#blocks + 1] = { kind = "hint", text = words.why }
  for _, link in ipairs(sheet and sheet.links or {}) do
    blocks[#blocks + 1] = { kind = "button", key = "support " .. link.name, text = "Support on " .. link.name,
      call = does(function() support(link) end) }
    blocks[#blocks + 1] = { kind = "hint", text = link.url }
  end
  blocks[#blocks + 1] = { kind = "status", text = panel.linkSays }
  blocks[#blocks + 1] = { kind = "heading", text = "What each tier adds" }
  for _, tier in ipairs(flair.tiers) do
    blocks[#blocks + 1] = { kind = "setting", name = tier.name, note = tier.adds }
  end
  blocks[#blocks + 1] = { kind = "hint", text = words.include }
  return { kind = "blocks", blocks = blocks, at = "tiers", focus = "back" }
end

function panel:build()
end

function panel:draw()
  if not StickMUD.compat.mayConnect() then
    return
  end
  -- Each opening asks for the look, and so does a service that has just been turned on.
  if not self.begun or not (state.flair or state.saving) then
    self.begun = true
    looks.edit()
  end
  timers.every("panel.flair", function()
    if looks.endSaved() then
      again()
    end
  end)
end

function panel:view()
  if not state.flair then
    self.tiers, self.linkSays = nil, ""
  end
  local notice = parts.notice(self)
  if notice then
    return { kind = "blocks", blocks = { notice } }
  end
  local flair, saving = state.flair, state.saving or {}
  if not looks.active() then
    return { kind = "blocks", blocks = { { kind = "words",
      text = state.notSignedIn() or "The game has not said where looks are kept. Type flair in the game to see yours." } } }
  elseif not flair then
    local blocks = { { kind = "status", text = saving.said or "Getting your flair." } }
    if saving.failed then
      blocks[2] = { kind = "button", text = "Try again", call = boards.call(self, looks.edit) }
    end
    return { kind = "blocks", blocks = blocks }
  end
  settle()
  if self.tiers then
    return tiersPage()
  end
  local says, ready = judged()
  local touched = newWords() ~= nil or next(self.picks) ~= nil
  local player = madeUp()
  local one = rowOf(player)
  one.onClick, one.actions = nil, nil
  local top = card.top(capital(player.name), player)
  top.who = card.described(player)
  local blocks = { { kind = "bar", says = says, buttons = {
    { text = "Reset", key = "reset", name = "Go back to what you wear", off = not touched or isSaving(),
      call = does(reset) },
    { text = "Wear this", key = "wear", name = "Save this look", off = not ready, strong = true, call = does(wear) } } },
    { kind = "card", card = top }, { kind = "row", row = parts.row(self, one) }, { kind = "status", text = says, spoken = true } }
  addWords(blocks)
  for _, section in ipairs(sections) do
    addSection(blocks, section)
  end
  addSupport(blocks)
  -- Only the first drawing after the button Back leads to where the player was.
  local back = self.tiers == false
  self.tiers = nil
  return { kind = "blocks", blocks = blocks, at = "look", keep = back or nil, focus = back and "see tiers" or nil }
end

function panel:away()
  self.begun, self.tiers = false, nil
  looks.needTiers("flair", false)
  looks.heard()
end

-- The status comes with every change in a fight, and of all that is in it the preview shows only this.
bus.on("status", "flair panel", function()
  local status, now = state.status, {}
  for i, key in ipairs({ "name", "race", "gender", "guild", "level" }) do
    now[i] = tostring(status[key])
  end
  now = table.concat(now, "\n")
  if now ~= panel.about then
    panel.about = now
    again()
  end
end)

panels.register(panel)
