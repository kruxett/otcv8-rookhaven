local OPCODE = 119
local CHUNK = 4000
local window, draft, captureTimer, timeout, nextChunk
local categories = {
  {'Bug', 'private_bug'},
  {'Suspected bot', 'bot'}, {'Player conduct', 'player'}, {'Other - private', 'other'}
}
local function status(text)
  window.status:setText(text)
end

local function edit(enabled)
  for _, widget in ipairs({window.kind, window.subject, window.details, window.sendButton}) do
    widget:setEnabled(enabled)
  end
  window.attach:setEnabled(enabled and draft and draft.image ~= nil)
end

function discard()
  removeEvent(captureTimer)
  removeEvent(timeout)
  removeEvent(nextChunk)
  draft = nil
  window.preview:setImageSourceBase64('')
  window:hide()
  window.subject:setText('')
  window.details:setText('')
end

local function showForm()
  window:show()
  window:raise()
  window:focus()
  window.subject:focus()
end

local function imageReady(id, image)
  if not draft or draft.id ~= id or not draft.capturing then return end
  removeEvent(captureTimer)
  draft.capturing = false
  if type(image) == 'string' and #image > 0 then
    draft.image = image
    window.attach:setEnabled(true)
    status('Screenshot available. Tick the box to include it.')
  else
    status('Screenshot unavailable. You can still send text.')
  end
  showForm()
end

function show(target)
  if not g_game.isOnline() then return end
  if draft then
    if draft.sending then
      modules.game_textmessage.displayGameMessage('Your report is pending.')
    elseif not draft.capturing then
      showForm()
    end
    return
  end
  draft = {id = g_crypt.genUUID():gsub('-', ''), capturing = true,
    character=g_game.getCharacterName(), world=g_game.getWorldName()}
  window.kind:setCurrentOptionByData(target and 'player' or 'private_bug')
  window.subject:setText(target or '')
  window.details:setText('')
  window.attach:setChecked(false)
  window.preview:setVisible(false)
  edit(true)
  local id = draft.id
  captureTimer = scheduleEvent(function() imageReady(id, '') end, 4500)
  g_app.captureReportImage(id)
end

local function send(packet)
  packet.id = draft.id
  g_game.getProtocolGame():sendExtendedOpcode(OPCODE, json.encode(packet))
end

local function failed(message)
  removeEvent(timeout)
  removeEvent(nextChunk)
  draft.sending = false
  edit(true)
  status(message)
  modules.game_textmessage.displayGameMessage('Report not confirmed. Open Report to retry.')
end

local function onGameEnd()
  ReportInbox.offline()
  if not draft or not (draft.sending or draft.submitted) then return discard() end
  removeEvent(timeout)
  removeEvent(nextChunk)
  draft.sending = false
  window:hide()
end

local function onGameStart()
  ReportInbox.online()
  if not draft then return end
  if draft.character ~= g_game.getCharacterName() or draft.world ~= g_game.getWorldName() then
    return discard()
  end
  failed('Connection interrupted. Press Send to retry.')
end

local function armTimeout()
  removeEvent(timeout)
  timeout = scheduleEvent(function()
    if draft and draft.sending then failed('No reply. Your draft is here. Press Send to retry.') end
  end, 10000)
end

function submit()
  if not draft or draft.sending then return end
  local subject = window.subject:getText():trim()
  local details = window.details:getText():trim()
  if #subject < 2 or #details < 8 then
    status('Add a short subject and at least 8 characters of detail.')
    return
  end
  local image = window.attach:isChecked() and draft.image or ''
  draft.payload = image
  draft.sending = true
  draft.submitted = true
  edit(false)
  window:hide()
  modules.game_interface.getRootPanel():focus()
  if #image > 0 then
    modules.game_textmessage.displayGameMessage('Sending report in the background. You can keep playing.')
  end
  armTimeout()
  send({action='begin', kind=window.kind:getCurrentOption().data, subject=subject, details=details,
    size=#image, build=tostring(APP_VERSION), renderer=g_graphics.getRenderer():sub(1,96),
    width=g_window.getWidth(), height=g_window.getHeight()})
end

local function onReply(_, _, raw)
  local ok, r = pcall(json.decode, raw)
  if ok and type(r) == "table" and r.view then return ReportInbox.receive(r) end
  if not ok or not draft or not draft.sending or r.id ~= draft.id then return end
  if r.state == 'saved' then
    local receipt = r.receipt
    discard()
    modules.game_textmessage.displayGameMessage('Report received. Reference: ' .. receipt)
  elseif r.state == 'error' then
    failed(r.message)
  elseif r.state == 'next' and type(r.offset) == 'number' and r.offset >= 0 and r.offset <= #draft.payload then
    armTimeout()
    removeEvent(nextChunk)
    local offset = r.offset
    if offset == #draft.payload then
      send({action='finish'})
    else
      nextChunk = scheduleEvent(function()
        if draft and draft.sending then
          send({action='chunk', offset=offset, data=draft.payload:sub(offset + 1, offset + CHUNK)})
        end
      end, 205)
    end
  end
end

function init()
  g_ui.importStyle('bugreport')
  window = g_ui.createWidget('BugReportWindow', rootWidget)
  window:hide()
  modules.game_interface.watchTouchDialog(window, 426, 411)
  for _, entry in ipairs(categories) do window.kind:addOption(entry[1], entry[2]) end
  window.audience:setText('Private. Only authorized staff can read this report.')
  window.subject:setMaxLength(80)
  window.details:setMaxLength(1200)
  ReportInbox.bindText(window.subject)
  ReportInbox.bindText(window.details)
  window.attach.onCheckChange = function(_, checked)
    if draft and draft.image then
      status(checked and 'Screenshots take a little longer. You can keep playing after you send.' or
        'Screenshot available. Tick the box to include it.')
    end
    window.preview:setVisible(checked)
    window.preview:setImageSourceBase64(checked and draft and draft.image or '')
  end
  window.cancelButton.onClick = discard
  window.sendButton.onClick = submit
  window.onEscape = discard
  ReportInbox.start()
  ProtocolGame.registerExtendedOpcode(OPCODE, onReply)
  connect(g_app, {onReportImage=imageReady})
  connect(g_game, {onGameEnd=onGameEnd, onGameStart=onGameStart})
end

function terminate()
  disconnect(g_game, {onGameEnd=onGameEnd, onGameStart=onGameStart})
  disconnect(g_app, {onReportImage=imageReady})
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  discard()
  ReportInbox.stop()
  window:destroy()
end
