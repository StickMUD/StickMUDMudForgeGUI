local boards, panels, parts, state = StickMUD.boards, StickMUD.panels, StickMUD.parts, StickMUD.state

local kinds = {
  { word = "Health", now = "hp", max = "maxhp", color = "fire" },
  { word = "Spell", now = "sp", max = "maxsp", color = "water" },
  { word = "Fatigue", now = "fp", max = "maxfp", color = "earth" },
}

local panel = { id = "party", title = "Party", icon = "guild", topics = { "party", "players" } }

function panel:build()
end

function panel:draw()
end

function panel:view()
  local party, blocks = state.party, {}
  if not party then
    return { kind = "blocks", blocks = { { kind = "words", text = "You are not in a party." },
      { kind = "button", text = "Party help",
        call = boards.call(panel, function() StickMUD.typing.press("party help", true) end) } } }
  end
  if party.name then
    blocks[1] = { kind = "heading", text = party.name }
  end
  for _, member in ipairs(party.members) do
    local known, words = {}, {}
    for _, player in ipairs(state.players) do
      known = player.name == member.name and player or known
    end
    if party.leader == member.name then
      words[1] = "Leader"
    end
    if member.level then
      words[#words + 1] = "level " .. member.level
    end
    if not member.here then
      words[#words + 1] = "not here"
    end
    blocks[#blocks + 1] = { kind = "person", small = true, name = state.capital(member.name),
      text = state.capital(table.concat(words, ", ")), portrait = parts.portraitPath(known.race, known.gender),
      call = boards.call(panel, function() StickMUD.card.open(member.name) end) }
    for _, kind in ipairs(kinds) do
      local now, max = member[kind.now], member[kind.max]
      if now and max then
        blocks[#blocks + 1] = { kind = "gauge", word = kind.word .. (now < max / 4 and ", low" or ""), color = kind.color,
          part = max > 0 and now / max or 0, text = string.format("%d / %d", now, max) }
      end
    end
  end
  return { kind = "blocks", blocks = blocks }
end

panels.register(panel)
