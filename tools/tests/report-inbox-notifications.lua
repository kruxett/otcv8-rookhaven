-- Exercise notification and direct navigation using the actual inbox controller.
local last, serial, poll, timeout = nil, 0, nil
local function newWidget()
  local w = {visible=true}
  function w:setVisible(value) self.visible=value end
  function w:isVisible() return self.visible end
  function w:show() self.visible=true end
  function w:hide() self.visible=false end
  function w:setText(value) self.text=value end
  function w:getWidth() return 146 end
  function w:setMarginRight(value) self.margin=value end
  return setmetatable(w,{__index=function() return function() end end})
end
local reports, notice, panel = newWidget(), newWidget(), newWidget()
for _, id in ipairs({'items','replyBox','heading','hint','bar','dismissButton','closeButton','reload','newer','older','primary'}) do
  panel[id]=newWidget()
end
g_ui={importStyle=function() end, createWidget=function(style) return style=='ReportInbox' and panel or newWidget() end}
modules={game_interface={watchTouchDialog=function() end},game_console={consolePanel={
  getChildById=function(_,id) return id=='reportsButton' and reports or notice end
}}}
g_crypt={genUUID=function() serial=serial+1; return tostring(serial) end}
json={encode=function(packet) return packet end}
g_game={isOnline=function() return true end, getProtocolGame=function()
  return {sendExtendedOpcode=function(_,_,packet) last=packet end}
end}
function scheduleEvent(callback,ms)
  if ms==1500 or ms==60000 then poll=callback end
  if ms==8000 then timeout=callback end
  return 1
end
function removeEvent() end
dofile('modules/game_bugreport/inbox.lua')
ReportInbox.start()
local function answer(fields)
  fields.id=last.id
  fields.view=last.action
  ReportInbox.receive(fields)
end
answer({unread=false})
assert(reports.text=='' and not notice.visible and reports.margin==8)
poll(); answer({unread=true, unreadTicket='one'})
assert(reports.text=='' and notice.visible)
ReportInbox.open()
assert(last.action=='inbox')
answer({unread=true, unreadTicket='one', rows={}})
assert(notice.visible,'Opening list acknowledged unread conversation')
poll(); local staleId=last.id
ReportInbox.openUnread()
assert(last.action=='thread' and last.ticket=='one')
assert(not notice.visible and reports.margin==8, 'Shortcut must collapse before the server replies')
ReportInbox.receive({id=staleId,view='badge',unread=true,unreadTicket='one'})
assert(not notice.visible and reports.margin==8, 'A poll restored the shortcut mid-load')
answer({error='Unavailable'})
assert(notice.visible and reports.margin==154, 'Cannot retry a failed open')
ReportInbox.openUnread(); timeout()
assert(notice.visible, 'Timeout lost the unread shortcut')
ReportInbox.openUnread(); panel.dismissButton.onClick()
assert(notice.visible and not panel.visible, 'Closing a pending open lost the unread shortcut')
ReportInbox.openUnread()
answer({subject='one',status='Awaiting reply',messages={},unread=true,unreadTicket='two'})
ReportInbox.receive({id=staleId,view='badge',unread=true,unreadTicket='one'})
ReportInbox.openUnread()
assert(last.action=='thread' and last.ticket=='two','Stale poll or cleared second unread ticket')
answer({subject='two',status='Awaiting reply',messages={},unread=false})
assert(reports.text=='' and not notice.visible)
poll(); answer({unread=true})
assert(reports.text=='!' and not notice.visible,'Status-only update claimed a staff reply')
ReportInbox.openUnread()
assert(last.action=='inbox','Missing ticket ID failed to fall back')
ReportInbox.offline()
assert(not notice.visible and reports.text=='')
print('PASS: inbox discoverability, two unread threads, direct open, stale poll, status-only update, legacy fallback and logout')
