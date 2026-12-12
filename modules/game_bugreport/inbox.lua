ReportInbox = {}
local panel, poll, deadline, request, ticket, page, listPage
local replies, drafts, thread = {}, {}, nil

-- Discord and stored messages are UTF-8. The game font indexes single bytes.
local function glyphs(value)
  return (value:gsub('[\194-\244][\128-\191]+', function(bytes)
    local first, second = bytes:byte(1,2)
    if first <= 195 and #bytes == 2 then
      return string.char((first-194)*64 + second)
    end
    return '?'
  end))
end

function ReportInbox.bindText(widget)
  if not BROWSER_CLIENT then return end
  -- SDL delivers UTF-8 while Windows already delivers single-byte text.
  widget.onTextChange = function(field, value)
    local converted = glyphs(value)
    if converted == value then return end
    local pos = field:getCursorPos()
    field:setText(converted)
    field:setCursorPos(#glyphs(value:sub(1,pos)))
  end
end
local badgeRequest, unreadTicket, openingTicket
local hasUnread = false
local function uid() return g_crypt.genUUID():gsub('-', '') end
local function send(packet)
  packet.id = packet.id or uid()
  local protocol = g_game.getProtocolGame()
  if protocol then protocol:sendExtendedOpcode(119, json.encode(packet)) end
  return packet.id
end

local function updateShortcut()
  local showNotice = unreadTicket ~= nil and unreadTicket ~= openingTicket
  if BROWSER_CLIENT and g_window.isTouchBrowser() then
    g_window.setBrowserGameControls(g_game.isOnline(), 'report-update', showNotice and 'reply' or '')
  end
  local console = modules.game_console and modules.game_console.consolePanel
  local shortcut = console and console:getChildById('reportsButton')
  if shortcut then
    local notice = console:getChildById('reportNotice')
    shortcut:setMarginRight(8 + (showNotice and notice:getWidth() or 0))
    notice:setVisible(showNotice)
    shortcut:setText(hasUnread and not unreadTicket and '!' or '')
    shortcut:setColor(hasUnread and '#ffda92' or '#dfdfdf')
    shortcut:setTooltip('My Reports')
  end
end

local function badge(value, target)
  hasUnread = value
  unreadTicket = value and target or nil
  updateShortcut()
end

local function finishOpening()
  if openingTicket then
    openingTicket = nil
    updateShortcut()
  end
end

local function checkBadge()
  removeEvent(poll)
  if not g_game.isOnline() then return end
  badgeRequest = send({action='badge'})
  poll = scheduleEvent(checkBadge,60000)
end

local function saveDraft()
  if ticket then drafts[ticket] = panel.replyBox:getText() end
end

local function close()
  saveDraft()
  finishOpening()
  panel:hide()
  ticket, thread = nil, nil
  request = nil
  removeEvent(deadline)
end

local function ask(packet)
  removeEvent(deadline)
  request = send(packet)
  panel.primary:setEnabled(false)
  panel.newer:setEnabled(false)
  panel.older:setEnabled(false)
  panel.hint:setText('Loading...')
  deadline = scheduleEvent(function()
    request = nil
    finishOpening()
    panel.hint:setText('No response. Refresh to try again.')
    panel.primary:setEnabled(true)
  end,8000)
end

local function load()
  openingTicket = page == 0 and ticket == unreadTicket and ticket or nil
  updateShortcut()
  ask({action=ticket and 'thread' or 'inbox',ticket=ticket,page=page})
end

local function renderThread()
  if not thread or not ticket then return end
  local pending = replies[ticket]
  local sending = pending and not pending.error
  local status = thread.status
  if sending and status == 'Awaiting reply' then status = 'In review' end
  panel.items:destroyChildren()
  panel.heading:setText(glyphs(thread.subject) .. '  |  ' .. (status == 'Awaiting reply' and 'Your turn to reply' or status))
  local function line(author, stamp, body)
    local label = g_ui.createWidget('ReportMessage',panel.items)
    label:setText(author .. '  -  ' .. os.date('%d %b %H:%M',stamp) .. '\n' .. body)
  end
  for _, message in ipairs(thread.messages or {}) do
    line(glyphs(message.author), message.time, glyphs(message.text))
  end
  if sending and page == 0 then line('You', pending.time, pending.body) end
  local writable = status ~= 'Resolved' and page == 0 and not sending
  panel.replyBox:setEnabled(writable)
  panel.primary:setEnabled(writable)
  local hint = 'Your reply to the team'
  if pending and pending.error then hint = pending.error
  elseif status == 'Resolved' then hint = 'This report is resolved.'
  elseif page > 0 then hint = 'Open the newest page to reply.' end
  panel.hint:setText(hint)
  panel.bar:setValue(panel.bar:getMaximum())
end

local function finishReply(entry, errorText)
  removeEvent(entry.timer)
  entry.timer = nil
  if replies[entry.ticket] ~= entry then return end
  local previousError = entry.error
  entry.error = errorText
  local visible = ticket == entry.ticket and panel:isVisible() and page == 0
  if errorText then
    if not previousError or drafts[entry.ticket] == nil then drafts[entry.ticket] = entry.body end
    if not visible and not previousError and modules.game_textmessage then
      modules.game_textmessage.displayGameMessage('Reply not confirmed. Open My Reports to retry.')
    end
  else
    replies[entry.ticket] = nil
    if drafts[entry.ticket] == entry.body then drafts[entry.ticket] = nil end
    if visible and previousError and panel.replyBox:getText() == entry.body then panel.replyBox:setText('') end
    if visible and thread then
      thread.messages[#thread.messages+1] = {author='You',time=entry.time,text=entry.body,clientId=entry.id}
      if thread.status == 'Awaiting reply' then thread.status = 'In review' end
    end
  end
  if not ticket and panel:isVisible() and errorText and not previousError then load() end
  if visible and not errorText and request then
    -- A page requested before the acknowledgement may omit the accepted reply.
    load()
    return
  end
  if visible then
    if errorText and (not previousError or panel.replyBox:getText() == '') then panel.replyBox:setText(entry.body) end
    renderThread()
  end
end

local function selectTicket(key)
  saveDraft()
  if ticket ~= key then
    local previous = key and replies[key]
    panel.replyBox:setText(drafts[key] or (previous and previous.error and previous.body or ''))
  end
  thread = nil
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

local function openView(key)
  if not g_game.isOnline() then return end
  panel:show()
  panel:raise()
  panel:focus()
  listPage = 0
  selectTicket(key)
end

function ReportInbox.open()
  openView(nil)
end

function ReportInbox.openUnread()
  openView(unreadTicket)
end

function ReportInbox.receive(r)
  if r.view == 'badge' then
    if r.id ~= badgeRequest or type(r.unread) ~= 'boolean' or not g_game.isOnline() then return end
    badgeRequest = nil
    badge(r.unread, r.unreadTicket)
    return
  end
  if r.view == 'respond' then
    for _, entry in pairs(replies) do
      if entry.id == r.id then
        if r.queued or r.error then finishReply(entry, r.error) end
        break
      end
    end
    return
  end
  if not panel:isVisible() or r.id ~= request then return end
  request = nil
  removeEvent(deadline)
  panel.primary:setEnabled(true)
  if r.error then finishOpening(); panel.hint:setText(r.error); return end
  local openedNotice = openingTicket ~= nil
  openingTicket = nil
  if type(r.unread) == 'boolean' then
    badgeRequest = nil
    badge(r.unread, r.unreadTicket)
  elseif not ticket or openedNotice then
    -- Older servers may omit badge state on navigation.
    badgeRequest = nil
    badge(false)
  end
  panel.items:destroyChildren()
  panel.newer:setEnabled(page > 0)
  panel.older:setEnabled(r.older == true)
  if ticket then
    thread = r
    thread.messages = r.messages or {}
    local entry = replies[ticket]
    if entry then
      for _, message in ipairs(thread.messages) do
        if message.clientId == entry.id then
          removeEvent(entry.timer)
          if panel.replyBox:getText() == entry.body then panel.replyBox:setText('') end
          if drafts[ticket] == entry.body then drafts[ticket] = nil end
          replies[ticket] = nil
          break
        end
      end
    end
    renderThread()
  else
    for _, row in ipairs(r.rows or {}) do
      local entry = g_ui.createWidget('ReportRow',panel.items)
      local reply = replies[row.ticket]
      local prefix = reply and reply.error and 'Retry  |  ' or
        (drafts[row.ticket] or '') ~= '' and 'Draft  |  ' or ''
      entry:setText(prefix .. (row.unread and 'New  |  ' or '') .. (row.status == 'Awaiting reply' and 'Your turn to reply' or row.status) .. '  |  ' .. glyphs(row.subject))
      if row.unread then entry:setColor('#ffda92') end
      entry:setTooltip(glyphs(row.subject))
      entry.onClick = function() selectTicket(row.ticket) end
    end
    panel.hint:setText(#(r.rows or {}) == 0 and 'No reports yet. Use New report to contact the team.' or 'Select a report to read the conversation.')
  end
end

function ReportInbox.start()
  g_ui.importStyle('inbox')
  panel = g_ui.createWidget('ReportInbox',rootWidget)
  panel:hide()
  modules.game_interface.watchTouchDialog(panel, 454, 392)
  panel.replyBox:setMaxLength(800)
  ReportInbox.bindText(panel.replyBox)
  panel.closeButton.onClick = function() if ticket then selectTicket(nil) else close() end end
  panel.dismissButton.onClick = close
  panel.onEscape = close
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
    if request or not thread or page ~= 0 or thread.status == 'Resolved' then return end
    local entry = replies[ticket]
    if entry and not entry.error then return end
    if not entry or entry.body ~= body then
      entry = {id=uid(),ticket=ticket,body=body,time=os.time()}
      replies[ticket] = entry
    end
    drafts[ticket] = nil
    entry.error = nil
    panel.replyBox:setText('')
    renderThread()
    entry.timer = scheduleEvent(function()
      finishReply(entry, 'No confirmation. Press Send reply to retry.')
    end,8000)
    send({action='respond',ticket=ticket,id=entry.id,body=body})
  end
  if g_game.isOnline() then checkBadge() end
end

function ReportInbox.online()
  removeEvent(poll)
  poll = scheduleEvent(checkBadge,1500)
end

function ReportInbox.offline()
  badgeRequest = nil
  removeEvent(poll)
  close()
  panel.items:destroyChildren()
  panel.replyBox:setText('')
  for _, entry in pairs(replies) do removeEvent(entry.timer) end
  ticket,thread,replies,drafts = nil,nil,{},{}
  badge(false)
end

function ReportInbox.stop()
  ReportInbox.offline()
  panel:destroy()
end
