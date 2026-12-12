-- Replies, retries, and out-of-order acknowledgements in the actual controller.
local sequence, last, timer = 0, nil, nil
local function widget()
  local w = {text='',visible=true,children={}}
  function w:setText(v) self.text=v end
  function w:getText() return self.text end
  function w:destroyChildren() self.children={} end
  function w:isVisible() return self.visible end
  function w:setEnabled(v) self.enabled=v end
  function w:show() self.visible=true end
  function w:hide() self.visible=false end
  return setmetatable(w,{__index=function() return function() end end})
end
local panel=widget()
for _, id in ipairs({'items','replyBox','heading','hint','bar','dismissButton','closeButton','reload','newer','older','primary'}) do
  panel[id]=widget()
end
g_ui={importStyle=function() end,createWidget=function(style,parent)
  if style=='ReportInbox' then return panel end
  local w=widget(); table.insert(parent.children,w); return w
end}
modules={game_interface={watchTouchDialog=function() end}}
g_crypt={genUUID=function() sequence=sequence+1; return tostring(sequence) end}
json={encode=function(v) return v end}
g_game={isOnline=function() return true end,getProtocolGame=function()
  return {sendExtendedOpcode=function(_,_,packet) last=packet end}
end}
function scheduleEvent(fn,ms) if ms==8000 then timer=fn end; return fn end
function removeEvent() end
function string:trim() return self:match('^%s*(.-)%s*$') end
dofile('modules/game_bugreport/inbox.lua')
ReportInbox.start()
local function receive(action, id, fields)
  fields.view,fields.id=action,id
  ReportInbox.receive(fields)
end
ReportInbox.open()
receive('inbox',last.id,{rows={{ticket='a',status='Awaiting reply',subject='Fixture'}}})
panel.items.children[1].onClick()
local function page(messages)
  receive('thread',last.id,{subject='Fixture',status='Awaiting reply',messages=messages})
end
page({})
assert(panel.heading.text:find('Your turn to reply',1,true))
local function send(text)
  panel.replyBox:setText(text)
  panel.primary.onClick()
  return last.id
end
local first=send('hello')
assert(#panel.items.children==1 and panel.items.children[1].text:find('hello',1,true))
assert(not panel.primary.enabled and panel.replyBox.text=='')
receive('respond',first,{queued=true})
assert(#panel.items.children==1 and panel.primary.enabled and panel.heading.text:find('In review',1,true))
local second=send('again')
receive('respond',second,{error='Please wait 30 seconds between replies.'})
assert(#panel.items.children==1 and panel.replyBox.text=='again' and panel.hint.text:find('30 seconds',1,true))
assert(send('again')==second)
timer()
assert(panel.replyBox.text=='again' and panel.hint.text:find('retry',1,true))
panel.replyBox:setText('next draft')
receive('respond',second,{queued=true})
assert(#panel.items.children==2 and panel.replyBox.text=='next draft')
local third=send('identical')
panel.reload.onClick()
page({{author='You',time=1,text='identical',clientId='other'},{author='You',time=2,text='identical',clientId=third}})
receive('respond',third,{queued=true})
assert(#panel.items.children==2 and panel.primary.enabled)
panel.closeButton.onClick()
assert(panel.visible and last.action=='inbox', 'Back should return to the inbox')
panel.dismissButton.onClick()
assert(not panel.visible)
for _, dismiss in ipairs({panel.dismissButton.onClick, panel.onEscape}) do
  ReportInbox.open()
  receive('inbox',last.id,{rows={{ticket='a',status='Resolved',subject='Fixture'}}})
  panel.items.children[1].onClick()
  local loading=last.id
  dismiss()
  receive('thread',loading,{subject='Fixture',status='Resolved',messages={}})
  assert(not panel.visible and last.action=='thread', 'Closing a thread must dismiss directly, even while loading')
end
local function openTicket(key)
  ReportInbox.open()
  receive('inbox',last.id,{rows={{ticket=key,status='Awaiting reply',subject='A\195\165'}}})
  assert(panel.items.children[1].text:find('A\229',1,true))
  panel.items.children[1].onClick()
  page({{author='Team (Bj\195\182rn)',time=1,text='\195\133\195\132\195\150\195\165\195\164\195\182'}})
  local msg=panel.items.children[1].text
  assert(msg:find('Team (Bj\246rn)',1,true) and msg:find('\197\196\214\229\228\246',1,true))
end
openTicket('one')
panel.replyBox:setText('first draft')
openTicket('two')
assert(panel.replyBox.text=='')
panel.replyBox:setText('second draft')
panel.dismissButton.onClick()
openTicket('one')
assert(panel.replyBox.text=='first draft')
local one=send('first draft')
openTicket('two')
assert(panel.replyBox.text=='second draft')
local two=send('second draft')
receive('respond',two,{queued=true})
receive('respond',one,{error='Retry later'})
assert(panel.replyBox.text=='' and panel.items.children[2].text:find('second draft',1,true))
openTicket('one')
assert(panel.replyBox.text=='first draft' and panel.hint.text=='Retry later')
assert(send('first draft')==one)
panel.reload.onClick()
local stale=last.id
receive('respond',one,{queued=true})
receive('thread',stale,{subject='STALE',status='Received'})
page({{author='You',time=3,text='first draft',clientId=one}})
assert(#panel.items.children==1 and panel.replyBox.text=='')
local background=send('restore after close')
panel.dismissButton.onClick()
receive('respond',background,{error='Delivery paused'})
openTicket('one')
assert(panel.replyBox.text=='restore after close')
panel.replyBox:setText('private')
ReportInbox.offline()
openTicket('one')
assert(panel.replyBox.text=='')
ReportInbox.offline()
print('PASS: Swedish text, per-ticket drafts, reverse delivery, recovery, stale refresh and session isolation')
print('PASS: instant echo, acknowledgement, rejection, retry ID, late confirmation, repeated text and refresh reconciliation')
