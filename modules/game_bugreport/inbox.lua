ReportInbox = {}
local panel, icon, poll, deadline, request, ticket, page, listPage, replyId
local option, badgeRequest, lastRevision, unreadSeen
local function uid() return g_crypt.genUUID():gsub('-', '') end
local function send(packet)
  packet.id = packet.id or uid()
  local protocol = g_game.getProtocolGame()
  if protocol then protocol:sendExtendedOpcode(119, json.encode(packet)) end
  return packet.id
end

local function badge(value)
  icon:setText(value and '!' or '')
  option:setText(value and 'My reports !' or 'My reports')
  local inventory = modules.game_inventory and modules.game_inventory.inventoryWindow
  local shortcut = inventory and inventory:recursiveGetChildById('inventoryOptionsButton')
  if shortcut then shortcut:setText(tr('Options') .. (value and ' !' or '')) end
  icon:setTooltip(value and 'My reports - new update' or 'My reports')
end

local function checkBadge()
  removeEvent(poll)
  if not g_game.isOnline() then return end
  badgeRequest = send({action='badge'})
  poll = scheduleEvent(checkBadge,60000)
end

local function close()
  panel:hide()
  request = nil
  removeEvent(deadline)
end

local function ask(packet)
  removeEvent(deadline)
  request = send(packet)
  panel.primary:setEnabled(false)
  panel.hint:setText('Loading...')
  deadline = scheduleEvent(function()
    panel.hint:setText('No response. Refresh to try again.')
    panel.primary:setEnabled(true)
  end,8000)
end

local function load()
  ask({action=ticket and 'thread' or 'inbox',ticket=ticket,page=page})
end

local function selectTicket(key)
  if ticket ~= key then
    panel.replyBox:setText('')
    replyId = nil
  end
  ticket,page = key,key and 0 or listPage
  panel.items:destroyChildren()
  panel.heading:setText(key and 'Conversation' or 'Reports from your game account')
  panel.closeButton:setText(key and 'Back' or 'Close')
  panel.primary:setText(key and 'Send reply' or 'New report')
  panel.replyBox:setVisible(key ~= nil)
  panel.replyBox:setHeight(key and 42 or 1)
  panel.newer:setEnabled(false)
  panel.older:setEnabled(false)
  load()
end

function ReportInbox.open()
  if not g_game.isOnline() then return end
  panel:show()
  panel:raise()
  panel:focus()
  listPage = 0
  selectTicket(nil)
end

function ReportInbox.receive(r)
  if r.view == 'badge' then
    if r.id ~= badgeRequest or type(r.unread) ~= 'boolean' or not g_game.isOnline() then return end
    badgeRequest = nil
    badge(r.unread)
    local revision = tonumber(r.revision)
    if r.unread and (not unreadSeen or (revision and revision ~= lastRevision)) then
      modules.game_textmessage.displayReportUpdate()
    end
    unreadSeen, lastRevision = r.unread, revision
    return
  end
  if not panel:isVisible() or r.id ~= request then return end
  removeEvent(deadline)
  panel.primary:setEnabled(true)
  if r.error then panel.hint:setText(r.error); return end
  if r.queued then
    panel.replyBox:setText('')
    replyId = nil
    panel.hint:setText('Reply received. It will appear after delivery.')
    return
  end
  panel.items:destroyChildren()
  panel.newer:setEnabled(page > 0)
  panel.older:setEnabled(r.older == true)
  if ticket then
    panel.heading:setText(r.subject .. '  |  ' .. r.status)
    for _, m in ipairs(r.messages or {}) do
      local label = g_ui.createWidget('ReportMessage',panel.items)
      label:setText(m.author .. '  -  ' .. os.date('%d %b %H:%M',m.time) .. '\n' .. m.text)
    end
    panel.replyBox:setEnabled(r.status ~= 'Resolved')
    panel.primary:setEnabled(r.status ~= 'Resolved')
    panel.hint:setText(r.status == 'Resolved' and 'This report is resolved.' or 'Your reply to the team')
    panel.bar:setValue(panel.bar:getMaximum())
  else
    badgeRequest = nil
    unreadSeen = false
    badge(false)
    for _, row in ipairs(r.rows or {}) do
      local entry = g_ui.createWidget('ReportRow',panel.items)
      entry:setText((row.unread and 'New  |  ' or '') .. row.status .. '  |  ' .. row.subject)
      entry:setTooltip(row.subject)
      entry.onClick = function() selectTicket(row.ticket) end
    end
    panel.hint:setText(#(r.rows or {}) == 0 and 'No reports yet. Use New report to contact the team.' or 'Select a report to read the conversation.')
  end
end

function ReportInbox.start(button)
  icon = button
  option = modules.client_options.addButton('My reports', function()
    modules.client_options.hide()
    ReportInbox.open()
  end, '/images/topbuttons/reports')
  option:setIconClip({x=0, y=0, width=20, height=20})
  icon:setVisible(g_game.isOnline())
  option:setVisible(g_game.isOnline())
  g_ui.importStyle('inbox')
  panel = g_ui.createWidget('ReportInbox',rootWidget)
  panel:hide()
  panel.replyBox:setMaxLength(800)
  panel.replyBox.onTextChange = function() replyId=nil end
  panel.closeButton.onClick = function() if ticket then selectTicket(nil) else close() end end
  panel.onEscape = panel.closeButton.onClick
  panel.reload.onClick = load
  local function turn(delta)
    page = page + delta
    if not ticket then listPage = page end
    load()
  end
  panel.newer.onClick = function() turn(-1) end
  panel.older.onClick = function() turn(1) end
  panel.primary.onClick = function()
    if not ticket then close(); show(); return end
    local body = panel.replyBox:getText():trim()
    if body == '' then panel.hint:setText('Write a reply first.'); panel.replyBox:focus(); return end
    replyId = replyId or uid()
    ask({action='respond',ticket=ticket,id=replyId,body=body})
  end
  if g_game.isOnline() then checkBadge() end
end

function ReportInbox.online()
  icon:show()
  option:show()
  removeEvent(poll)
  poll = scheduleEvent(checkBadge,1500)
end

function ReportInbox.offline()
  badgeRequest, unreadSeen, lastRevision = nil, false, nil
  icon:hide()
  option:hide()
  removeEvent(poll)
  close()
  panel.items:destroyChildren()
  panel.replyBox:setText('')
  ticket,replyId = nil,nil
  badge(false)
end

function ReportInbox.stop()
  ReportInbox.offline()
  option:destroy()
  panel:destroy()
end
