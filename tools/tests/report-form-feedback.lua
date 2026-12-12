-- Exercise the real form, codec and upload controller with an isolated transport.
BROWSER_CLIENT = arg[1] == 'web'
local cb, captured, sent, scheduled
local notices={}
local function widget()
  local w={text=''}
  function w:getText() return self.text end
  function w:setText(v) self.text=v; if type(rawget(self,'onTextChange'))=='function' then self:onTextChange(v) end end
  function w:getCursorPos() return #self.text end
  function w:getCurrentOption() return {data='private_bug'} end
  function w:setChecked(v) self.checked=v; self:onCheckChange(v) end
  function w:isChecked() return self.checked end
  function w:hide() self.visible=false end
  function w:show() self.visible=true end
  return setmetatable(w,{__index=function() return function() end end})
end
local form=widget()
for _,key in ipairs({'subject','details','status','kind','sendButton','attach','preview','cancelButton','audience'}) do
  form[key]=widget()
end
g_ui={createWidget=function() return form end,importStyle=function() end}
g_app={captureReportImage=function(id) captured(id,string.rep('a',4004)) end}
g_game={isOnline=function() return true end,getCharacterName=function() return 'Test' end,getWorldName=function() return 'DEV' end,
  getProtocolGame=function() return {sendExtendedOpcode=function(_,op,raw) assert(op==119); sent=json.decode(raw) end} end}
g_window={getWidth=function() return 800 end,getHeight=function() return 600 end}
g_graphics={getRenderer=function() return 'QA' end}
modules={game_interface={getRootPanel=widget,watchTouchDialog=function() end},
         game_textmessage={displayGameMessage=function(text) table.insert(notices,text) end}}
ProtocolGame={registerExtendedOpcode=function(_,fn) cb=fn end}
g_crypt={genUUID=function() return string.rep('a',32) end}
function connect(_,events) captured=events.onReportImage or captured end
function removeEvent() end
function scheduleEvent(fn,ms) if ms==205 then scheduled=fn end; return fn end
function string:trim() return self:match('^%s*(.-)%s*$') end
dofile('modules/corelib/json.lua')
dofile('modules/game_bugreport/inbox.lua')
ReportInbox.start=function() end
dofile('modules/game_bugreport/bugreport.lua')
init()
local function receive(state,offset)
  cb(nil,119,json.encode({state=state,id=sent.id,offset=offset,receipt='abc',message='Retry'}))
end
local letters='\197\196\214\229\228\246'
local input=BROWSER_CLIENT and '\195\133\195\132\195\150\195\165\195\164\195\182' or letters
show()
form.subject:setText(input)
form.details:setText(input..input)
form.attach:setChecked(true)
assert(form.status.text:find('longer'))
submit()
assert(not form.visible and sent.size==4004 and sent.subject==letters and sent.details==letters..letters)
assert(#notices==1 and notices[1]:find('background'))
receive('next',0); scheduled()
assert(#sent.data==4000)
receive('next',4000); scheduled()
assert(#sent.data==4)
receive('next',4004)
assert(sent.action=='finish' and #notices==1)
receive('saved')
assert(notices[2]:find('received'))
show()
form.subject:setText(input)
form.details:setText(input..input)
submit()
assert(sent.size==0 and #notices==2)
receive('error')
show()
assert(form.visible and form.details.text==letters..letters and notices[3]:find('retry'))
print('PASS: '..arg[1]..' text input, attachment notice, chunks, acknowledgement and error recovery')
