-- Exercise the shipped inbox poller with reordered replies and repeated snapshots.
local notices, currentId, serial = 0, nil, 0
local widget = setmetatable({}, {__index = function() return function() end end})
local panel = setmetatable({items=widget, replyBox=widget, closeButton={}, reload={}, newer={}, older={}, primary={}}, {__index=widget})
g_ui = {importStyle=function() end, createWidget=function() return panel end}
modules = {client_options={addButton=function() return widget end},
  game_textmessage={displayReportUpdate=function() notices=notices+1 end}}
g_crypt = {genUUID=function() serial=serial+1; return tostring(serial) end}
json = {encode=function(packet) return packet end}
g_game = {isOnline=function() return true end, getProtocolGame=function()
  return {sendExtendedOpcode=function(_, _, p) currentId=p.id end}
end}
local nextPoll
function scheduleEvent(callback) nextPoll=callback; return 1 end
function removeEvent() end
dofile('modules/game_bugreport/inbox.lua')
ReportInbox.start(widget)
local function report(unread, revision)
  ReportInbox.receive({id=currentId,view='badge',unread=unread,revision=revision})
end
report(false, 0)
nextPoll(); report(true, 1)
nextPoll(); report(true, 1)
assert(notices==1, 'Same update repeated')
nextPoll(); report(true, 2)
assert(notices==2, 'Second update while badge was lit')
nextPoll(); local old=currentId; nextPoll()
ReportInbox.receive({id=old,view='badge',unread=true,revision=1})
report(true, 2); assert(notices==2, 'Stale response retriggered notice')
ReportInbox.offline()
ReportInbox.online(); nextPoll(); report(true, nil)
nextPoll(); report(true, nil); assert(notices==3, 'Legacy server compatibility')
print('PASS: first, repeated, subsequent, stale, relogin and legacy badge replies')
