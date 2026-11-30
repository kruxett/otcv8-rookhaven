-- Native UI fixture, no network/login or player mutation.
local done=false
local function later(ms,fn) scheduleEvent(function()if done then return end;local ok,e=pcall(fn);if not ok then done=true;print('PLAYER_COMMAND_UI_NATIVE_FAILED '..tostring(e));g_app.exit()end end,ms)end
later(200,function()
 assert(LOCAL_PASSIVES_TEST and Services.updater=='')
 EnterGame.hide()
 if modules.client_discord then modules.client_discord.terminate()end
 g_game.setClientVersion(860);g_game.setProtocolVersion(860)
 assert(g_things.loadDat('/things/860/Tibia'));assert(g_sprites.loadSpr('/things/860/Tibia'))
 g_window.resize({width=800,height=640})
 local realUI,realGame,mod=g_ui,g_game,modules.game_cyclopedia
 realUI.importStyle('/modules/game_cyclopedia/cyclopedia_widgets.otui')
 local host=realUI.createWidget('Panel',rootWidget);host:setBackgroundColor('#303030');host:setSize({width=720,height=480})
 host:addAnchor(AnchorHorizontalCenter,'parent',AnchorHorizontalCenter);host:addAnchor(AnchorVerticalCenter,'parent',AnchorVerticalCenter)
 local controls=realUI.createWidget('Panel',rootWidget)
 for _,id in ipairs({'CharmsBase','GoldBase','BestiaryTrackerButton'})do realUI.createWidget('UIWidget',controls):setId(id)end
 local player={getName=function()return 'Character Preview'end,getLevel=function()return 35 end,getVocation=function()return 3 end,
  getOutfit=function()return{type=128}end,getInventoryItem=function()return nil end,getMoney=function()return 0 end,
  getBankBalance=function()return 0 end,getSkillLevel=function()return 10 end,getSkillBaseLevel=function()return 10 end,getSkillLevelPercent=function()return 0 end}
 local requested={}
 local cyclopedia={clientCombat=mod.Cyclopedia.clientCombat,InventorySlotStyles=mod.Cyclopedia.InventorySlotStyles,
 sendCyclopediaRequest=function(action)table.insert(requested,action);return true,true end}
 local env={Cyclopedia=cyclopedia,contentContainer=host,controllerCyclopedia={ui=controls},connect=function()end,disconnect=function()end,
 g_game=setmetatable({isOnline=function()return true end,getLocalPlayer=function()return player end,getClientVersion=function()return 860 end,
 getFightMode=function()return FightOffensive end,requestCharacterInfo=function()end},{__index=realGame}),
 g_ui=setmetatable({loadUI=function(name,parent)return realUI.loadUI('/modules/game_cyclopedia/tab/character/character.otui',parent)end},{__index=realUI})}
 env._G=env;setmetatable(env,{__index=mod})
 local chunk=assert(loadfile('/modules/game_cyclopedia/tab/character/character.lua'));setfenv(chunk,env);chunk();env.showCharacter()
 cyclopedia.setCharacterIdentity({className='Reaver',ascension='Ascended'});local panel=assert(host:getChildById('Cat6'));local selected=false
 for _,group in ipairs(panel.OptionsBase:getChildren())do
  if group.Button then
   if not group.opened then signalcall(group.Button.onClick,group.Button)end
   for _,row in ipairs(group:getChildren())do if row.open=='RecentKills' then signalcall(row.Button.onClick,row.Button);selected=true;break end end
   if selected then break end
  end
 end
 assert(selected and panel.RecentKills:isVisible(),'PvP category navigation')
 assert(table.contains(requested,'character.killStatus'),'Opening category requests current status')
 cyclopedia.loadCharacterKillStatus(2,3661)
 cyclopedia.loadCharacterRecentKills({{timestamp=os.time(),description='Defeated Training Rival (Level 35)',status='Unjustified'}})
 later(600,function()
  local p=panel.RecentKills
  assert(p.UnjustifiedCount:getText()=='Unjustified kills: 2')
  assert(p.KillReduction:getText()=='Next reduction: 1h 01m 01s')
  assert(p.ListBase:getY()>=p.KillReduction:getY()+p.KillReduction:getHeight(),'Summary overlaps history')
  assert(p.ListBase:getY()+p.ListBase:getHeight()<=panel:getY()+panel:getHeight(),'History exceeds panel')
  g_app.doScreenshot('/player-command-pvp.png')
  cyclopedia.loadCharacterKillStatus(0,0);cyclopedia.loadCharacterRecentKills({})
  assert(p.KillReduction:getText()=='No unjustified kills to clear.')
  assert(p.ListBase.List:getChildCount()==0,'Old history remains after empty response')
  local passive=modules.game_passives
  local oldOnline,oldProtocol=g_game.isOnline,g_game.getProtocolGame
  local opens=0
  g_game.isOnline=function()return true end
  g_game.getProtocolGame=function()return {sendExtendedOpcode=function(_,op,data)assert(op==103 and json.decode(data).action=='open');opens=opens+1 end}end
  ProtocolGame.onExtendedOpcode({},103,json.encode({v=1,action='hello',enabled=true,capable=true,canChooseClass=true,classId='',classCatalog={}}))
  assert(passive.getReopenButton(),'Unchosen eligible player has no button')
  assert(passive.getReopenButton():getTooltip()=='Passive talents - choose your class')
  signalcall(passive.getReopenButton().onMouseRelease,passive.getReopenButton(),passive.getReopenButton():getPosition(),MouseLeftButton);assert(opens==1,'Button did not send open request')
  local ps=passive.getDebugState();ps.active=true;ps.mode='permanent';ps.tree={name='Reaver'}
  ProtocolGame.onExtendedOpcode({},103,json.encode({v=1,action='hello',enabled=true,capable=true,canChooseClass=false}))
  assert(passive.getReopenButton():getTooltip()=='Reaver - passive talents','Existing class button')
  ProtocolGame.onExtendedOpcode({},103,json.encode({v=1,action='hello',enabled=false}))
  g_game.isOnline,g_game.getProtocolGame=oldOnline,oldProtocol
  assert(not passive.getReopenButton(),'Disabled capability retained button')
  host:hide()
  local tracker=realUI.createWidget('BestiaryTracker',rootWidget);tracker:setText('Task Tracker');tracker:setPosition({x=300,y=100});tracker:setSize({width=190,height=170});tracker:show()
  mod.trackerMiniWindowTask=tracker
  mod.Cyclopedia.parseAndLoadTaskTracker('1,0,12,6,13,20,Rat Extermination,Rat,21,Rat,0~2,0,20,6,13,20,Cave Rats,Cave Rat,21,Cave Rat,1')
  assert(tracker.contentsPanel:getChildCount()==2,'Task rows missing')
  assert(tracker.contentsPanel:getChildById('1').kills:getText()=='12/20','Task active progress')
  assert(tracker.contentsPanel:getChildById('2').kills:getText()=='Completed','Task turn-in status')
  later(300,function()g_app.doScreenshot('/player-command-task-tracker.png')end)
  print('PLAYER_COMMAND_UI_NATIVE_OK category=true summary=true history=true empty=true classButton=true size=800x640 live=false')
  later(500,function()done=true;host:destroy();controls:destroy();g_app.exit()end)
 end)
end)
