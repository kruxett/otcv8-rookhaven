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
    status('This settings section is too large to save to your account.')
    return nil
  end
  protocol:sendExtendedOpcode(OPCODE, wire)
  return nextRequest
end

local function flush()
  nextSave = nil
  if not ready or saving then return end
  local scope, data = next(pending)
  if not scope then return end
  pending[scope] = nil
  local id = send({action='save', scope=scope, revision=revisions[scope] or 0, data=data})
  if not id then
    if next(pending) then nextSave = scheduleEvent(flush, 230) end
    return
  end
  saving = {id=id, scope=scope, data=data}
  timeout = scheduleEvent(function()
    timeout, saving = nil, nil
    ready = nil
    status('Account settings save could not be confirmed. Reconnect before saving again.')
  end, 10000)
end

function commit(scope, data)
  if not BROWSER_CLIENT or not (ready or loading) then return end
  -- Freeze a confirmed edit before the widget or its backing table changes again.
  pending[scope] = json.decode(json.encode(data))
  if not nextSave then flush() end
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
      ready, loading = true, nil
      for key, data in pairs(loaded) do apply(key, pending[key] or data) end
      loaded = {}
      offerImport()
      flush()
    elseif action == 'error' then
      loading, pending, loaded = nil, {}, {}
      status('Account settings could not be loaded.')
    end
    return
  end
  if not saving or response.requestId ~= saving.id or scope ~= saving.scope then return end
  removeEvent(timeout)
  timeout = nil
  local savedData = saving.data
  saving = nil
  if action == 'saved' then
    local wasLocal = not revisions[scope]
    revisions[scope] = response.revision
    if wasLocal then apply(scope, pending[scope] or savedData) end
    status('Settings saved to your account.')
  elseif action == 'conflict' then
    revisions[scope] = response.revision
    pending[scope] = nil
    apply(scope, response.data)
    status('Settings changed in another session. The account version was loaded.')
  else
    status('Account settings could not be saved.')
  end
  nextSave = scheduleEvent(flush, 230)
end

local function online()
  loading = send({action='load'})
  local request = loading
  if request then
    scheduleEvent(function()
      if loading ~= request then return end
      loading, pending, loaded = nil, {}, {}
    end, 10000)
  end
end

local function offline()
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
