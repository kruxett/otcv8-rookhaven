-- LuaJIT fixture from the real client catalog and callback. No server login.
dofile('modules/gamelib/spells.lua')
dofile('modules/gamelib/rookhavenspells.lua')
local atlas=RookhavenSpellAtlas
local n=0
local function check(x,name) assert(x,name); n=n+1 end
APP_NAME='Rookhaven'
ALLOW_CUSTOM_SERVERS=false
local version=860
local cast={}
g_game={getClientVersion=function() return version end,talk=function(text) cast[#cast+1]=text end}
g_app={isMobile=function() return false end}
modules={game_interface={isChatVisible=function() return false end, getRootPanel=function() return nil end}}
check(atlas.enabled(),'not enabled in Rookhaven 860')
ALLOW_CUSTOM_SERVERS=true
check(not atlas.enabled(),'foreign/custom worlds must not inherit Rookhaven spells')
ALLOW_CUSTOM_SERVERS=false
version=1098
check(not atlas.enabled(),'generic profile not changed')
version=860
local approved=0
local sources={}
for _,e in ipairs(atlas.getAll()) do
  if e.custom then
    approved=approved+1
    check(not sources[e.source],'duplicate custom PNG')
    sources[e.source]=true
    local f=assert(io.open('data'..e.source..'.png','rb'))
    local h=f:read(24);f:close()
    check(h:sub(1,8)=='\137PNG\r\n\26\n' and h:byte(20)==32 and h:byte(24)==32,'not a 32 x 32 asset')
    check(atlas.forText(e.words)==e,'cast-to-icon mismatch: '..e.name)
  end
end
check(approved==35,'not all custom artwork exported')
for words,name in pairs({['exori gran vis']='Wand Shock Blast',['exori gran tera']='Wand Toxic Root',['exori gran frigo']='Wand Ice Lance'}) do
  check(atlas.forText(words).name==name,'legacy stock cast words resolved incorrectly')
end
check(atlas.forText('exura').name=='Light Healing','standard spell route')
check(atlas.forText('  EXEVO FLAM VIS  ').name=='Wand Fire Burst','case and trailing whitespace')
check(atlas.forText('exura vita filo "Marcus Omberg"').name=='Mending Thread','quoted parameter')
check(not atlas.forText('hello exura vita filo please'),'normal chat got an icon')
check(not atlas.forText('exori gran vis extra'),'extra cast words cannot resolve non-param spell')
check(not atlas.forText('exura vita filo @"test"'),'malformed parameter resolved')
local e=atlas.byName('Mending Thread')
local saved=atlas.bind(e,'A Friend')
check(saved.param=='A Friend' and saved.words=='exura vita filo','spell binding payload')
local eligibility=atlas.readEligible({v=1,spells={{name=e.name,words=e.words},{name='Wand Shock Blast',words='wrong'},{name='Unknown',words='test'}}})
check(eligibility[e.name] and not eligibility['Wand Shock Blast'],'server availability must match identity and words')
check(not atlas.readEligible({v=2,spells={}}),'unknown catalog version')
check(not atlas.readEligible({v=1,spells={true}}),'malformed catalog row')
check(type(atlas.readEligible({v=1,spells={}}))=='table','empty valid catalog')
dofile('modules/game_actionbar/actionbar.lua')
local testSlot={type=2,spellData=saved,hotkey=''}
setupAction(testSlot)
testSlot.callback()
check(cast[#cast]=='exura vita filo "A Friend"','new spell hotkey must send original exact spell and param')
local legacy={type=1,sayText='  EXEVO FLAM VIS  ',autoSay=true,hotkey=''}
setupAction(legacy);legacy.callback()
check(cast[#cast]=='  EXEVO FLAM VIS  ','existing text hotkey changed cast bytes')
local chat={type=1,sayText='hello team',autoSay=true,hotkey=''}
setupAction(chat);chat.callback()
check(cast[#cast]=='hello team','normal chat changed')
print('OK: '..n..' client checks')
