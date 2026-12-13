local OPCODE = 130
local movementKeys = {'wsadWalking', 'smartWalk'}
local revisions, pending, loaded = {}, {}, {}
local ready, loading, saving, nextRequest, baseMovement, importBox
local nextSave, timeout

local function status(text)
  if modules.game_textmessage then modules.game_textmessage.displayStatusMessage(text) end
end

function getMovement()
  local data = {}
  for _, key in ipairs(movementKeys) do
    data[key] = modules.client_options.getOption(key) == true
  end
  return data
end

function overridesMovement(key)
  return baseMovement ~= nil and (key == 'wsadWalking' or key == 'smartWalk')
end

local function apply(scope, data)
  if scope == 'movement' then
    baseMovement = baseMovement or {
      wsadWalking = g_settings.getBoolean('wsadWalking'),
      smartWalk = g_settings.getBoolean('smartWalk')
    }
    modules.client_options.applyAccountMovement(data)
  elseif scope == 'hotkeys' then
    modules.game_hotkeys.applyAccountBindings(data.bindings)
  else
    modules.game_actionbar.applyAccountBar(tonumber(scope:sub(4)), data.slots)
  end
end

local function send(packet)
  local protocol = g_game.getProtocolGame()
  if not protocol or not g_game.isOnline() then return nil end
  nextRequest = (nextRequest or 0) + 1
  packet.v, packet.requestId = 1, nextRequest
  local wire = json.encode(packet)
  if #wire > 7400 then
    status('Settings too large. Reduce the number or length of bindings.')
    return nil
  end
  protocol:sendExtendedOpcode(OPCODE, wire)
  return nextRequest
end

local queue, logoutRequested, attempts = {}, false, 0
local loadSettings, flush

local function cancelTimer()
  if timeout then removeEvent(timeout); timeout = nil end
end

local function failed(message)
  cancelTimer()
  loading, saving, ready, logoutRequested = nil, nil, nil, false
  status(message)
end

local function transmit()
  local id = send(saving)
  if not id then
    failed('Settings not saved. Check the size of your bindings and try again.')
    return
  end
  attempts = attempts + 1
  timeout = scheduleEvent(function()
    if not saving or saving.requestId ~= id then return end
    timeout = nil
    if attempts < 3 then
      status('Still waiting for the server. Retrying settings save.')
      transmit()
    else
      failed('Settings save unconfirmed. Edit again to retry or log out to discard changes.')
    end
  end, 10000)
end

flush = function()
  nextSave = nil
  if not ready or saving then return end
  saving = queue[1]
  if not saving then
    if logoutRequested then
      logoutRequested = false
      g_game.safeLogout()
    end
    return
  end
  attempts = 0
  saving.revision = revisions[saving.scope] or 0
  if saving.otherScope then saving.otherRevision = revisions[saving.otherScope] or 0 end
  transmit()
end

function logout()
  if not BROWSER_CLIENT or not queue[1] or not (ready or loading) then
    g_game.safeLogout()
    return
  end
  logoutRequested = true
  status('Saving settings before logout...')
  if not nextSave then flush() end
end

function commit(scope, data, otherScope, otherData)
  if not BROWSER_CLIENT or not g_game.isOnline() then return end
  local edit = json.decode(json.encode({
    action=otherScope and 'swap' or 'save', scope=scope, data=data,
    otherScope=otherScope, otherData=otherData
  }))
  -- Reject oversized changes before they can block unrelated saves.
  if #json.encode(edit) + 100 > 7400 then
    status('Settings too large. Reduce the number or length of bindings. Change not synced.')
    return
  end
  local tail = queue[#queue]
  -- A swap is an ordering barrier for edits on either side.
  if tail and tail ~= saving and not otherScope and not tail.otherScope and tail.scope == scope then
    queue[#queue] = edit
  else
    queue[#queue+1] = edit
  end
  pending[scope] = edit.data
  if otherScope then pending[otherScope] = edit.otherData end
  if not ready and not loading then loadSettings(1)
  elseif not nextSave then flush() end
end

local function offerImport()
  local existing = g_settings.getNode('accountSettingsImportSeen') or {}
  local character = g_game.getCharacterName()
  if existing[character] then return end
  local data = {}
  if not revisions.movement and not pending.movement then data.movement = getMovement() end
  if not revisions.hotkeys and not pending.hotkeys then
    local bindings = modules.game_hotkeys.getAccountBindings()
    if next(bindings) then data.hotkeys = {bindings=bindings} end
  end
  for index = 1, 9 do
    local scope = 'bar'..index
    local slots = modules.game_actionbar.getAccountBar(index)
    if not revisions[scope] and not pending[scope] and next(slots) then
      data[scope] = {slots=slots}
    end
  end
  if not next(data) then return end
  local function dismiss()
    importBox:destroy()
    importBox = nil
    existing[character] = true
    g_settings.setNode('accountSettingsImportSeen', existing)
    g_settings.save()
  end
  local function import()
    dismiss()
    for scope, value in pairs(data) do
      if not revisions[scope] and not pending[scope] and (not saving or saving.scope ~= scope) then
        commit(scope, value)
      end
    end
  end
  importBox = displayGeneralBox('Account settings',
      'Save settings from this browser to your account? Existing account settings will be kept.',
      {{text='Import',callback=import}, {text='Later',callback=dismiss}}, import, dismiss)
end

local function onOpcode(protocol, _, wire)
  if protocol ~= g_game.getProtocolGame() or not g_game.isOnline() then return end
  local ok, response = pcall(json.decode, wire)
  if not ok or type(response) ~= 'table' or response.v ~= 1 then return end
  local action, scope = response.action, response.scope
  if loading and response.requestId == loading then
    if action == 'state' then
      revisions[scope], loaded[scope] = response.revision, response.data
    elseif action == 'ready' then
      cancelTimer()
      ready, loading = true, nil
      for key, data in pairs(loaded) do apply(key, pending[key] or data) end
      loaded = {}
      if not importBox and not logoutRequested then offerImport() end
      flush()
    elseif action == 'error' then
      failed('Settings load failed. Edit to retry or reconnect.')
    end
    return
  end
  if not saving or response.requestId ~= saving.requestId or scope ~= saving.scope then return end
  cancelTimer()
  local edit = saving
  saving = nil
  if action == 'saved' then
    table.remove(queue, 1)
    local function confirm(key, revision, value)
      local first = not revisions[key]
      revisions[key] = revision
      if pending[key] == value then pending[key] = nil end
      if first then apply(key, pending[key] or value) end
    end
    confirm(scope, response.revision, edit.data)
    if edit.otherScope then confirm(edit.otherScope, response.otherRevision, edit.otherData) end
    if not queue[1] then status('Settings saved to your account.') end
    nextSave = scheduleEvent(flush, 230)
  elseif action == 'conflict' then
    -- Drop only stale edits that depend on the conflicted sections.
    local stale = {[scope]=true}
    if edit.otherScope then stale[edit.otherScope] = true end
    local kept = {}
    for _, item in ipairs(queue) do
      if stale[item.scope] or stale[item.otherScope] then
        stale[item.scope] = true
        if item.otherScope then stale[item.otherScope] = true end
      else
        kept[#kept+1] = item
      end
    end
    queue, logoutRequested = kept, false
    for key in pairs(stale) do pending[key] = nil end
    status('Settings changed on the server. Reloading. Check recent edits.')
    loadSettings(1)
  else
    failed('Settings not saved. Edit to retry or reconnect.')
  end
end

loadSettings = function(attempt)
  cancelTimer()
  if nextSave then removeEvent(nextSave); nextSave = nil end
  ready, revisions, loaded = nil, {}, {}
  loading = send({action='load'})
  local request = loading
  if not request then failed('Could not connect to account settings.'); return end
  timeout = scheduleEvent(function()
    if loading ~= request then return end
    timeout = nil
    if attempt < 3 then
      status('Settings are slow to load. Retrying.')
      loadSettings(attempt+1)
    else
      failed('Settings unavailable. Edit to retry or reconnect.')
    end
  end, 10000)
end

local function online()
  loadSettings(1)
end

local function offline()
  queue, logoutRequested = {}, false
  if nextSave then removeEvent(nextSave); nextSave = nil end
  if timeout then removeEvent(timeout); timeout = nil end
  if importBox then importBox:destroy(); importBox = nil end
  if baseMovement then
    local localMovement = baseMovement
    baseMovement = nil
    modules.client_options.applyAccountMovement(localMovement)
  end
  ready, saving, loading = nil, nil, nil
  revisions, pending, loaded = {}, {}, {}
end

function init()
  if not BROWSER_CLIENT then return end
  ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode)
  connect(g_game, {onGameStart=online,onGameEnd=offline})
end

function terminate()
  if not BROWSER_CLIENT then return end
  disconnect(g_game, {onGameStart=online,onGameEnd=offline})
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  offline()
end
