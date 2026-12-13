-- Run from the client root with LuaJIT. Control time and acknowledgements
-- explicitly so no test depends on wall-clock timing or a live account.
dofile('modules/corelib/json.lua')
BROWSER_CLIENT = true
local events, sent, callbacks, receive, left = {}, {}, nil, nil, false
local protocol = {}
function protocol:sendExtendedOpcode(op, payload)
  assert(op == 130)
  sent[#sent+1] = json.decode(payload)
end
g_game = {
  getProtocolGame=function() return protocol end,
  isOnline=function() return not left end,
  getCharacterName=function() return 'tester' end,
  safeLogout=function() left=true; callbacks.onGameEnd() end
}
g_settings = {getNode=function() return {tester=true} end}
modules = {game_actionbar={applyAccountBar=function() end}}
ProtocolGame = {registerExtendedOpcode=function(_, cb) receive=cb end}
function connect(_, cb) callbacks=cb end
function scheduleEvent(fn, delay)
  local token={fn=fn, delay=delay}
  events[#events+1]=token
  return token
end
function removeEvent(token) token.cancelled=true end
local function fire(delay)
  for _, token in ipairs(events) do
    if not token.cancelled and token.delay==delay then
      token.cancelled=true
      token.fn()
      return
    end
  end
  error('No timer for '..delay)
end
local function reply(request, action)
  receive(protocol,130,json.encode({v=1,requestId=request.requestId,action=action,
    scope=request.scope,revision=1,otherScope=request.otherScope,otherRevision=1}))
end
local function bar(text)
  return {slots={['1']={type=1,sayText=text}}}
end
dofile('modules/game_client_settings/client_settings.lua')
init()
callbacks.onGameStart()
commit('bar1',bar('A'))
fire(10000)
reply(sent[1],'ready')
assert(#sent==2)
reply(sent[2],'ready')
assert(sent[3].action=='save')
commit('bar1',bar('B'),'bar2',bar('A'))
logout()
reply(sent[3],'saved')
assert(not left)
fire(230)
local swap=sent[4]
assert(swap.action=='swap' and swap.revision==1 and swap.otherRevision==0)
assert(swap.data.slots['1'].sayText=='B' and swap.otherData.slots['1'].sayText=='A')
fire(10000)
assert(sent[5].action=='swap' and sent[5].requestId~=swap.requestId)
reply(swap,'saved')
assert(not left)
reply(sent[5],'saved')
fire(230)
assert(left and #sent==5)
print('BROWSER_SETTINGS_QUEUE_OK')
