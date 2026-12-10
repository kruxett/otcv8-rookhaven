-- Rookhaven 8.60 spell identity and icon registry.
-- Artwork is the approved 35-image set. Stock spell words are included only
-- where the pinned server registration agrees with the client atlas.
RookhavenSpellAtlas = {}
local A = RookhavenSpellAtlas
local custom = {
  {"Head Splitter", "exori sec", "head-splitter", "Reaver", 1, false},
  {"Axe Throw", "exevo sec", "axe-throw", "Reaver", 1, false},
  {"Cleaving Arc", "exori sec arc", "cleaving-arc", "Reaver", 1, false},
  {"Rend", "exori sec vul", "rend", "Reaver", 1, false},
  {"Swipe", "exori sis", "swipe", "Blademaster", 1, false},
  {"Pommel Strike", "exori sis con", "pommel-strike", "Blademaster", 1, false},
  {"Focused Thrust", "exori sis punct", "focused-thrust", "Blademaster", 1, false},
  {"Flurry", "exori sis duo", "flurry", "Blademaster", 1, false},
  {"Ground Slam", "exori mal", "ground-slam", "Earthshaker", 1, false},
  {"Seismic Shockwave", "exevo mal", "seismic-shockwave", "Earthshaker", 1, false},
  {"Crushing Blow", "exori mal grav", "crushing-blow", "Earthshaker", 1, false},
  {"Rolling Thunder", "exevo mal ton", "rolling-thunder", "Earthshaker", 1, false},
  {"Sure Shot", "exevo sagitta", "sure-shot", "Marksman", 1, false},
  {"Volley", "exevo gran sagitta", "volley", "Marksman", 1, false},
  {"Blitzshot", "exevo sagitta duo", "blitzshot", "Marksman", 1, false},
  {"Scattershot", "exevo sagitta mas", "scattershot", "Marksman", 1, false},
  {"Resonant Burst", "exori arcan pul", "resonant-burst", "Arcanist", 1, false},
  {"Arcane Surge", "exevo arcan lux", "arcane-surge", "Arcanist", 1, false},
  {"Mending Thread", "exura vita filo", "mending-thread", "Lifekeeper", 2, true},
  {"Essence Lash", "exori vita", "essence-lash", "Lifekeeper", 1, false},
  {"Wand Fire Burst", "exevo flam vis", "wand-fire-burst", "Wand", 1, false},
  {"Wand Flame Nova", "exevo gran flam", "wand-flame-nova", "Wand", 1, false},
  {"Wand Inferno", "exevo mas flam", "wand-inferno", "Wand", 1, false},
  {"Wand Lightning Bolt", "exori vis lux", "wand-lightning-bolt", "Wand", 1, false},
  {"Wand Shock Blast", "exori gran vis", "wand-shock-blast", "Wand", 1, false},
  {"Wand Chain Lightning", "exori mas vis", "wand-chain-lightning", "Wand", 1, false},
  {"Wand Ensnare", "exori tera con", "wand-ensnare", "Wand", 1, false},
  {"Wand Toxic Root", "exori gran tera", "wand-toxic-root", "Wand", 1, false},
  {"Wand Deadly Vines", "exori mas tera", "wand-deadly-vines", "Wand", 1, false},
  {"Wand Frost Shard", "exori frigo lux", "wand-frost-shard", "Wand", 1, false},
  {"Wand Ice Lance", "exori gran frigo", "wand-ice-lance", "Wand", 1, false},
  {"Wand Glacial Spike", "exori mas frigo", "wand-glacial-spike", "Wand", 1, false},
  {"Wand Shadow Bolt", "exori mort lux", "wand-shadow-bolt", "Wand", 1, false},
  {"Wand Raise Dead", "exori mas mort", "wand-raise-dead", "Wand", 1, false},
  {"Wand Soul Drain", "exori gran mort", "wand-soul-drain", "Wand", 1, false},
}
local supportedStock = {
  "Berserk",
  "Cancel Invisibility",
  "Challenge",
  "Charge",
  "Conjure Arrow",
  "Conjure Bolt",
  "Conjure Explosive Arrow",
  "Conjure Piercing Bolt",
  "Conjure Poisoned Arrow",
  "Conjure Power Bolt",
  "Conjure Sniper Arrow",
  "Creature Illusion",
  "Cure Poison",
  "Cure Poison Rune",
  "Death Strike",
  "Divine Caldera",
  "Divine Healing",
  "Divine Missile",
  "Enchant Party",
  "Enchant Spear",
  "Enchant Staff",
  "Energy Beam",
  "Energy Strike",
  "Energy Wave",
  "Eternal Winter",
  "Ethereal Spear",
  "Fierce Berserk",
  "Find Person",
  "Fire Wave",
  "Flame Strike",
  "Food",
  "Great Energy Beam",
  "Great Light",
  "Groundshaker",
  "Haste",
  "Heal Friend",
  "Heal Party",
  "Ice Strike",
  "Ice Wave",
  "Intense Healing",
  "Intense Healing Rune",
  "Invisibility",
  "Levitate",
  "Light",
  "Light Healing",
  "Magic Rope",
  "Magic Shield",
  "Mass Healing",
  "Protect Party",
  "Protector",
  "Rage of the Skies",
  "Sharpshooter",
  "Strong Haste",
  "Summon Creature",
  "Swift Foot",
  "Terra Strike",
  "Terra Wave",
  "Train Party",
  "Ultimate Healing",
  "Ultimate Healing Rune",
  "Ultimate Light",
  "Whirlwind Throw",
  "Wrath of Nature",
}
local all, names, exact, ambiguous, paramEntries = {}, {}, {}, {}, {}
local function add(e)
  all[#all + 1] = e
  names[e.name] = e
  if exact[e.words] then ambiguous[e.words] = true end
  exact[e.words] = e
  if e.parameter then paramEntries[#paramEntries + 1] = e end
end
for _, c in ipairs(custom) do
  add({name=c[1], words=c[2], id='rookhaven:' .. c[3], source='/images/game/spells/rookhaven/' .. c[3],
    clip='0 0 32 32', scope=c[4], group={c[5]}, parameter=c[6], custom=true})
end
for _, name in ipairs(supportedStock) do
  local s = SpellInfo.Default[name]
  local icon = s and SpellIcons[s.icon]
  if s and icon then
    local groups = {}
    for id in pairs(s.group or {}) do groups[#groups + 1] = id end
    add({name=name, words=s.words, id=s.id, source=SpelllistSettings.Default.iconFile,
      clip=Spells.getImageClip(icon[1],'Default'), scope='Standard', group=groups,
      parameter=not not s.parameter})
  end
end
-- Display type is separate from the cooldown groups used by the action bar.
local types = {
  {id='melee', label='Melee'}, {id='ranged', label='Ranged'},
  {id='magic', label='Magic'}, {id='healing', label='Healing'},
  {id='utility', label='Utility'},
}
local meleeScopes = {Reaver=true, Blademaster=true, Earthshaker=true}
local meleeStock = {Berserk=true, ['Fierce Berserk']=true, Groundshaker=true}
local rangedStock = {['Ethereal Spear']=true, ['Whirlwind Throw']=true}
for _, e in ipairs(all) do
  local attack, healing = false, false
  for _, group in ipairs(e.group) do
    attack, healing = attack or group==1, healing or group==2
  end
  if e.scope=='Marksman' or e.name=='Axe Throw' or rangedStock[e.name] then
    e.spellType='ranged'
  elseif meleeScopes[e.scope] or meleeStock[e.name] then
    e.spellType='melee'
  elseif healing then
    e.spellType='healing'
  elseif attack then
    e.spellType='magic'
  else
    e.spellType='utility'
  end
end
function A.getTypes() return types end
table.sort(all,function(a,b) return a.name:lower()<b.name:lower() end)
table.sort(paramEntries,function(a,b) return #a.words>#b.words end)
function A.enabled()
  return APP_NAME=='Rookhaven' and ALLOW_CUSTOM_SERVERS==false and g_game.getClientVersion()==860
end
function A.getAll() return all end
function A.byName(name) return names[name] end
function A.forText(text)
  if type(text)~='string' then return end
  local raw=text:match('^%s*(.-)%s*$')
  local words=raw:lower()
  if not ambiguous[words] and exact[words] then return exact[words] end
  for _, e in ipairs(paramEntries) do
    if not ambiguous[e.words] and words:sub(1,#e.words+1)==e.words..' ' then
      local arg=raw:sub(#e.words+2):match('^%s*(.-)%s*$')
      if arg:match([[^"[A-Za-z][A-Za-z '%-]*"$]]) or arg:match("^[A-Za-z][A-Za-z'%-]*$") then return e end
    end
  end
end
function A.bind(e,param)
  return {name=e.name,words=e.words,id=e.id,source=e.source,clip=e.clip,group=e.group,
    param=e.parameter and (param or '') or ''}
end
-- The atlas knows about artwork for every class; only the server knows whether
-- a spell belongs in this character's book. Never use the atlas as a fallback.
function A.readDiscovery(payload)
  if type(payload)~='table' or payload.v~=2 or type(payload.discoverable)~='table' then return end
  local list=payload.discoverable
  if #list>256 then return end
  for i in pairs(list) do
    if type(i)~='number' or i%1~=0 or i<1 or i>#list then return end
  end
  local result, entries, seen={}, {}, {}
  for i=1,#list do
    local item=list[i]
    if type(item)~='table' or type(item.name)~='string' or type(item.words)~='string'
      or #item.name==0 or #item.name>80 or item.name:find('%c')
      or #item.words==0 or #item.words>96 or item.words:find('%c')
      or type(item.learned)~='boolean' or seen[item.name]
      or (item.p~=nil and item.p~=true)
      or (item.t~='magic' and item.t~='healing' and item.t~='utility') then return end
    seen[item.name]=true
    local e=names[item.name]
    if not e then
      -- A real spell without approved artwork remains browsable and bindable
      -- by name, without substituting a misleading icon from another spell.
      e={name=item.name, words=item.words, scope='', spellType=item.t,
        parameter=item.p==true, group={}}
    end
    if e.words==item.words then
      result[e.name]=item.learned
      entries[#entries+1]=e
    end
  end
  table.sort(entries,function(a,b)
    if a.name:lower()==b.name:lower() then return a.name<b.name end
    return a.name:lower()<b.name:lower()
  end)
  return result, entries
end

function A.isVisible(e, discovery, knownOnly, category, query)
  local known=discovery and discovery[e.name]
  return known~=nil and (not knownOnly or known)
    and (category=='all' or e.spellType==category)
    and (query=='' or (e.name..' '..e.words..' '..e.scope):lower():find(query,1,true)~=nil)
end
