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
local marksman={v=2,discoverable={
  {name='Sure Shot',words='exevo sagitta',learned=true,t='magic'},
  {name='Volley',words='exevo gran sagitta',learned=false,t='magic'},
  {name='Wand Shock Blast',words='wrong',learned=true,t='magic'},
}}
marksman.discoverable[#marksman.discoverable+1]={name='Web Buster',words='exura web',learned=true,t='utility',p=true}
local discovery,entries=atlas.readDiscovery(marksman)
check(#entries==3 and entries[3].name=='Web Buster' and entries[3].parameter and not entries[3].source,
  'legitimate spells without artwork must appear and use their real parameters')
check(entries[1].spellType=='ranged','server generic type must not override hand-classified icon entry')
local function visible(name,list,known,category,query)
  return not not atlas.isVisible(assert(atlas.byName(name)),list,known,category or 'all',query or '')
end
check(visible('Sure Shot',discovery,true,'ranged'),'known Marksman ability must be assignable')
check(visible('Volley',discovery,false,'ranged'),'future Marksman ability must be discoverable')
check(not visible('Volley',discovery,true,'all'),'unknown spell must not be bindable')
check(not visible('Eternal Winter',discovery,false,'all','eternal'),'off-class atlas spell leaked in search')
check(not visible('Wand Shock Blast',discovery,false),'wrong spell words must not match')
check(not visible('Sure Shot',discovery,false,'magic'),'category filter must exclude other types')
check(visible('Sure Shot',discovery,false,'ranged','exevo sagitta'),'cast words stay searchable')
check(not visible('Sure Shot',nil,false),'pending list must never fall back to all atlas rows')
check(not atlas.readDiscovery({v=1,spells={{name='Eternal Winter', words='exevo gran mas frigo'}}}),'old GM-wide catalog is not authoritative')
check(not atlas.readDiscovery({v=2,discoverable={true}}),'malformed row')
check(not atlas.readDiscovery({v=2,discoverable={{name=e.name,words=e.words}}}),'missing learned flag')
check(not atlas.readDiscovery({v=2,discoverable={all=true}}),'malformed non-array catalog')
check(type(atlas.readDiscovery({v=2,discoverable={}}))=='table','empty valid catalog')
for name,category in pairs({['Head Splitter']='melee',['Axe Throw']='ranged',['Wand Ice Lance']='magic',
  ['Mending Thread']='healing',['Haste']='utility',['Light Healing']='healing'}) do
  check(atlas.byName(name).spellType==category,'wrong display type: '..name)
end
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
