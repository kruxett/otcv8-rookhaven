local OPCODE = 106
local window, token, selected, busy
local offeredChoices = {}

local function child(id) return window:recursiveGetChildById(id) end
local function destroy()
  if window then window:ungrabKeyboard(); window:destroy() end
  window, token, selected, busy = nil, nil, nil, false
  offeredChoices = {}
end
local function send(message)
  local protocol = g_game.getProtocolGame()
  if not protocol then return false end
  protocol:sendExtendedOpcode(OPCODE, json.encode(message))
  return true
end
local function updateButtons()
  child('confirm'):setEnabled(selected ~= nil and not busy)
  for index, choice in ipairs(offeredChoices) do
    local row = child('choice' .. index)
    row:setEnabled(not busy)
    row:setBorderColor(selected == choice.key and '#c8a456' or '#555555')
    row:getChildById('title'):setText((selected == choice.key and '> ' or '') .. choice.name)
  end
end
function selectChoice(key)
  if not window or busy then return end
  local valid = false
  for _, choice in ipairs(offeredChoices) do if choice.key == key then valid = true end end
  if not valid then return end
  selected = key
  child('status'):setText('')
  updateButtons()
end
function confirm()
  if not window or not selected or busy then return end
  busy = true
  updateButtons()
  child('status'):setText(tr('Claiming your reward...'))
  if not send({action='choose',token=token,choice=selected}) then destroy() end
end
function cancel()
  if token and g_game.isOnline() then send({action='cancel',token=token}) end
  destroy()
end
local function onOpcode(protocol, opcode, buffer)
  if type(buffer) ~= 'string' or #buffer > 8192 then return end
  local ok, data = pcall(json.decode, buffer)
  if not ok or type(data) ~= 'table' or type(data.token) ~= 'string' or #data.token > 128 then return end
  if data.action == 'offer' then
    if type(data.choices) ~= 'table' or #data.choices ~= 2 or type(data.message) ~= 'string' or #data.message > 512 then return end
    local offered = {}
    for _, choice in ipairs(data.choices) do
      if type(choice) ~= 'table' or (type(choice.key) ~= 'string' or not choice.key:match('^[a-z]+$') or #choice.key > 16) or offered[choice.key]
          or type(choice.name) ~= 'string' or #choice.name > 64 or type(choice.clientId) ~= 'number'
          or choice.clientId < 1 or choice.clientId > 65535 or choice.clientId % 1 ~= 0
          or type(choice.role) ~= 'string' or #choice.role > 64
          or type(choice.element) ~= 'string' or #choice.element > 32
          or type(choice.summary) ~= 'string' or #choice.summary > 160
          or type(choice.bonuses) ~= 'string' or #choice.bonuses > 160
          or (choice.level ~= nil and (type(choice.level) ~= 'number' or choice.level < 0 or choice.level > 65535 or choice.level % 1 ~= 0)) then return end
      offered[choice.key] = choice
    end
    if data.title ~= nil and (type(data.title) ~= 'string' or #data.title > 80) then return end
    destroy()
    window = g_ui.displayUI('questreward', rootWidget)
    if not window then return end
    token, busy = data.token, false
    offeredChoices = data.choices
    window:setText(data.title or tr("The Ssythari's Hoard"))
    child('description'):setText(data.message)
    for index, choice in ipairs(offeredChoices) do
      local row, key = child('choice' .. index), choice.key
      row:getChildById('icon'):setItemId(choice.clientId)
      row:getChildById('title'):setText(choice.name)
      local detail = choice.role
      if choice.element ~= '' then detail = detail .. ' | ' .. choice.element end
      if (choice.level or 0) > 0 then detail = detail .. ' | ' .. tr('Level') .. ' ' .. choice.level end
      row:getChildById('role'):setText(detail)
      row:getChildById('summary'):setText(choice.summary)
      row:getChildById('bonuses'):setText(choice.bonuses)
      row:getChildById('bonuses'):setVisible(choice.bonuses ~= '')
      row.onClick = function() selectChoice(key) end
    end
    child('confirm').onClick = confirm
    child('cancel').onClick = cancel
    window.onEscape = cancel
    window.onEnter = confirm
    window:grabKeyboard()
    updateButtons()
  elseif window and data.token == token then
    if data.action == 'close' or (data.action == 'result' and (data.success or data.closed)) then
      destroy()
      if data.message and not data.success then displayInfoBox(tr('Quest Reward'), data.message) end
    elseif data.action == 'result' then
      busy = false
      child('status'):setText(type(data.message) == 'string' and data.message or tr('Please try again.'))
      updateButtons()
    end
  end
end
function init()
  ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode)
  connect(g_game, {onGameEnd=destroy})
end
function terminate()
  cancel()
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  disconnect(g_game, {onGameEnd=destroy})
end
