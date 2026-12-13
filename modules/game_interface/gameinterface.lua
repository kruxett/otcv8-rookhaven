gameRootPanel = nil
gameMapPanel = nil
gameRightPanels = nil
gameLeftPanels = nil
gameBottomPanel = nil
gameBottomActionPanel = nil
gameLeftActionPanel = nil
gameRightActionPanel = nil
gameLeftActions = nil
local touchBrowser = false
local touchDialogs = {}
local touchDialogVisible = false
local touchDrawer = ''
local touchBagPanel
local touchLootSource
local touchPendingLoot
local touchLootMove
local touchLootTimeout
local touchChatHeight = 0
local TOUCH_ATTACK_OPCODE = 132
local touchAttackRequest, touchAttackDeadline
local touchAttackSequence = 0

local function attackHint(text)
  if modules.game_textmessage then modules.game_textmessage.displayStatusMessage(text) end
end

local function touchTargetVisible(creature, position)
  local target = creature and creature:getPosition()
  if not target or target.z ~= position.z or not creature:isMonster() or
      not creature:canBeSeen() or creature:isRemoved() or creature:getHealthPercent() <= 0 then return end
  local dimensions = gameMapPanel:getVisibleDimension()
  local dx, dy = math.abs(target.x-position.x), math.abs(target.y-position.y)
  if dx <= math.min(9, math.floor(dimensions.width/2)) and dy <= math.min(7, math.floor(dimensions.height/2)) then
    return math.max(dx,dy), dx+dy
  end
end

local function requestTouchAttack()
  if g_game.getAttackingCreature() then return end
  if touchAttackRequest and g_clock.millis() < touchAttackDeadline then return end
  local player, protocol = g_game.getLocalPlayer(), g_game.getProtocolGame()
  local pos = player and player:getPosition()
  if not pos or not protocol then return end
  local candidates = {}
  for _, creature in ipairs(g_map.getSpectatorsInRange(pos, false, 9, 7)) do
    local distance, steps = touchTargetVisible(creature, pos)
    if distance then candidates[#candidates+1] = {id=creature:getId(), distance=distance, steps=steps} end
  end
  table.sort(candidates, function(a,b)
    if a.distance ~= b.distance then return a.distance < b.distance end
    if a.steps ~= b.steps then return a.steps < b.steps end
    return a.id < b.id
  end)
  local ids = {}
  for i=1,math.min(32,#candidates) do ids[i] = candidates[i].id end
  if #ids == 0 then attackHint('No nearby monster to attack.'); return end
  touchAttackSequence = touchAttackSequence % 2147483646 + 1
  touchAttackRequest = touchAttackSequence
  touchAttackDeadline = g_clock.millis()+1600
  protocol:sendExtendedOpcode(TOUCH_ATTACK_OPCODE, json.encode({
    v=1, action='pick', requestId=touchAttackRequest, candidates=ids
  }))
end

local function receiveTouchAttack(protocol, _, wire)
  if protocol ~= g_game.getProtocolGame() or not g_game.isOnline() or not touchAttackRequest then return end
  local ok, response = pcall(json.decode, wire)
  if not ok or type(response) ~= 'table' or response.v ~= 1 or response.requestId ~= touchAttackRequest then return end
  touchAttackRequest = nil
  if g_clock.millis() > touchAttackDeadline or g_game.getAttackingCreature() or
      getLeftAction() ~= '' or not gameRootPanel:isVisible() then return end
  local player = g_game.getLocalPlayer()
  local pos = player and player:getPosition()
  local candidate = type(response.target) == 'number' and response.target > 0 and g_map.getCreatureById(response.target)
  if pos and candidate and touchTargetVisible(candidate, pos) then
    g_game.attack(candidate)
  else
    attackHint('No nearby monster to attack.')
  end
end

local function syncTouchAttackState()
  if not touchBrowser then return end
  touchAttackRequest = nil
  g_window.setBrowserGameControls(gameRootPanel:isVisible(), 'attack-state',
      g_game.getAttackingCreature() and 'locked' or '')
end

local function fitTouchDialogs()
  local viewport = g_ui.getRootWidget():getSize()
  local visible = false
  for dialog, fit in pairs(touchDialogs) do
    if dialog:isVisible() then
      fit(dialog, viewport)
      visible = true
    end
  end
  if visible ~= touchDialogVisible then
    touchDialogVisible = visible
    g_window.setBrowserGameControls(true, 'dialog', visible and 'open' or '')
  end
end

function watchTouchDialog(dialog, width, height, reflow)
  if not touchBrowser or touchDialogs[dialog] then return false end
  dialog:setDraggable(false)
  touchDialogs[dialog] = function(widget, viewport)
    local w, h = math.min(width, viewport.width - 12), math.min(height, viewport.height - 12)
    if w < 1 or h < 1 then return end
    widget:setSize({width=w, height=h})
    if reflow then reflow(widget, w, h) end
  end
  connect(dialog, {onVisibilityChange=fitTouchDialogs, onDestroy=function()
    touchDialogs[dialog] = nil
    fitTouchDialogs()
  end})
  fitTouchDialogs()
  return true
end

local function layoutTouchGame()
  local root = gameRootPanel:getRect()
  local top = root.y + 28
  local chatComposerHeight = touchChatHeight > 0 and 54 or 0
  local bottom = root.y + root.height - chatComposerHeight
  local actionHeight = math.max(0, gameBottomActionPanel:getHeight())
  local mapHeight = math.max(1, bottom - touchChatHeight - top)
  gameBottomPanel:setRect({x = root.x, y = bottom - touchChatHeight,
                          width = root.width, height = 94})
  gameBottomActionPanel:setVisible(touchChatHeight == 0 and touchDrawer == '')
  gameBottomActionPanel:setRect({x = root.x + root.width - 202, y = bottom - 101,
                                width = 196, height = actionHeight})
  gameMapPanel:setRect({x = root.x, y = top, width = root.width, height = mapHeight})
  local drawer = {x = root.x + root.width - 198, y = top, width = 198, height = mapHeight}
  gameRightPanels:setRect(drawer)
  touchBagPanel:setRect(drawer)
  fitTouchDialogs()
end

local function syncTouchControls()
  local drawer = touchDrawer
  if drawer == 'bag' and touchLootSource and not touchLootMove and
     touchLootSource.container:getItemsCount() > 0 then drawer = 'loot' end
  g_window.setBrowserGameControls(gameRootPanel:isVisible(), drawer, getLeftAction())
end

local function updateTouchVitals()
  local player = g_game.getLocalPlayer()
  if player and g_game.isOnline() then
    g_window.setBrowserVitals(player:getHealth(), player:getMaxHealth(), player:getMana(), player:getMaxMana())
  end
end

local function setTouchDrawer(drawer)
  touchDrawer = drawer
  gameRightPanels:setVisible(drawer == 'gear')
  touchBagPanel:setVisible(drawer == 'bag')
  layoutTouchGame()
  syncTouchControls()
end

local function stopTouchLoot()
  if touchLootTimeout then removeEvent(touchLootTimeout); touchLootTimeout = nil end
  touchLootMove = nil
  syncTouchControls()
end

local function moveNextTouchLoot()
  local source = touchLootSource
  local player = g_game.getLocalPlayer()
  local pos = player and player:getPosition()
  if not source or source.container:isClosed() or touchDrawer ~= 'bag' or not pos or
     pos.z ~= source.position.z or math.abs(pos.x - source.position.x) > 1 or
     math.abs(pos.y - source.position.y) > 1 or not player:getInventoryItem(InventorySlotBack) then
    stopTouchLoot()
    return
  end
  for index = source.container:getItemsCount() - 1, 0, -1 do
    local item = source.container:getItem(index)
    if item and item:isPickupable() then
      touchLootMove = item
      syncTouchControls()
      -- Send one ordinary item move at a time. Stop if the server refuses it.
      touchLootTimeout = scheduleEvent(function()
        touchLootTimeout = nil
        stopTouchLoot()
      end, 1500)
      g_game.move(item, {x = 65535, y = InventorySlotBack, z = 0}, item:getCount())
      return
    end
  end
  stopTouchLoot()
end

local function onTouchContainerOpen(container, previous)
  if touchLootSource and touchLootSource.container == previous then
    touchLootSource = nil
    stopTouchLoot()
  end
  local pending = touchPendingLoot
  if pending and container:getId() == pending.id then
    touchPendingLoot = nil
    if g_clock.millis() <= pending.untilTime and container:getContainerItem():getId() == pending.itemId then
      touchLootSource = {container = container, position = pending.position}
      setTouchDrawer('bag')
    end
  end
end

local function onTouchContainerClose(container)
  if touchLootSource and touchLootSource.container == container then
    touchLootSource = nil
    stopTouchLoot()
  end
end

local function onTouchLootMoved(container, slot, item)
  if not touchLootSource or touchLootSource.container ~= container or touchLootMove ~= item then return end
  if touchLootTimeout then removeEvent(touchLootTimeout); touchLootTimeout = nil end
  addEvent(function()
    if touchLootMove == item then moveNextTouchLoot() end
  end)
end

local function setTouchChatHeight(height)
  touchChatHeight = height
  gameBottomPanel:setVisible(height > 0)
  layoutTouchGame()
end

local function onTouchControl(command, text)
  if not gameRootPanel:isVisible() or not g_game.isOnline() then return end
  if command == 'bag' or command == 'gear' then
    local drawer = touchDrawer ~= command and command or ''
    stopTouchLoot()
    if drawer == 'gear' then
      local panel = gameRightPanels:getChildByIndex(-1)
      local inventory = panel:getChildById('inventoryWindow')
      if inventory then
        panel:moveChildToIndex(inventory, 1)
        inventory:open()
      end
    end
    setTouchDrawer(drawer)
    if drawer == 'bag' and touchBagPanel:getChildCount() == 0 then
      local player = g_game.getLocalPlayer()
      local bag = player and player:getInventoryItem(InventorySlotBack)
      if bag then g_game.open(bag) end
    end
  elseif command == 'use' then
    touchAttackRequest = nil
    selectLeftAction('use')
  elseif command == 'attack' then
    resetLeftActions()
    setTouchDrawer('')
    requestTouchAttack()
  elseif command == 'manual-attack' then
    touchAttackRequest = nil
    resetLeftActions()
    selectLeftAction('attack')
    setTouchDrawer('')
    attackHint('Tap a creature to attack.')
  elseif command == 'stop-attack' then
    touchAttackRequest = nil
    resetLeftActions()
    if g_game.getAttackingCreature() then g_game.attack(nil) end
  elseif command == 'ability' or command == 'edit-ability' then
    if touchDrawer == '' and touchChatHeight == 0 and modules.game_actionbar then
      modules.game_actionbar.touchAbility(tonumber(text), command == 'edit-ability')
    end
  elseif command == 'ability-input' or command == 'ability-input-cancel' then
    if modules.game_actionbar then modules.game_actionbar.finishTouchAbilityInput(text, command == 'ability-input-cancel') end
  elseif command == 'keypad-press' or command == 'keypad-move' then
    modules.client_mobile.updateBrowserKeypad(text, command == 'keypad-press')
  elseif command == 'keypad-stop' then
    modules.client_mobile.stopBrowserKeypad()
  elseif command == 'keypad-map-action' then
    local x, y = text:match('^(%d+),(%d+)$')
    x, y = tonumber(x), tonumber(y)
    if not x or not y or x > 1000 or y > 1000 then return end
    local root = gameRootPanel:getRect()
    local pos = {x=root.x+math.floor(root.width*x/1000), y=root.y+math.floor(root.height*y/1000)}
    if gameRootPanel:recursiveGetChildByPos(pos, false) == gameMapPanel then
      gameMapPanel:onMousePress(pos, MouseLeftButton)
      gameMapPanel:onMouseRelease(pos, MouseLeftButton)
    end
  elseif command == 'report-reply' then
    modules.game_bugreport.ReportInbox.openUnread()
  elseif command == 'chat' then
    setTouchDrawer('')
    setTouchChatHeight(94)
  elseif command == 'close-chat' then
    setTouchChatHeight(0)
  elseif command == 'loot' and touchLootSource and not touchLootMove then
    moveNextTouchLoot()
  elseif command == 'say' and modules.game_console then
    local message = text:trim()
    if #message > 0 then modules.game_console.sendMessage(message) end
  end
end

local function setupTouchLayout()
  gameLeftPanels:hide()
  bottomSplitter:hide()
  gameLeftActionPanel:hide()
  gameRightActionPanel:hide()
  gameTopBar:hide()
  gameBottomActionPanel:hide()
  local layout = gameRootPanel:getLayout()
  for _, widget in ipairs({gameBottomPanel, gameMapPanel, gameRightPanels}) do
    layout:removeAnchors(widget)
  end
  local touchActionPanel = g_ui.createWidget('Panel', gameRootPanel)
  touchActionPanel:setId('touchActionPanel')
  touchActionPanel:setPhantom(true)
  touchActionPanel:setFocusable(false)
  local actionLayout = UIVerticalLayout.create(touchActionPanel)
  actionLayout:setFitChildren(true)
  touchActionPanel:setLayout(actionLayout)
  gameBottomActionPanel = touchActionPanel
  gameMapPanel:setKeepAspectRatio(false)
  gameMapPanel:setLimitVisibleRange(false)
  touchBagPanel = g_ui.createWidget('GameSidePanel', gameRootPanel)
  touchBagPanel:setId('touchBagPanel')
  gameRootPanel.onGeometryChange = layoutTouchGame
  gameBottomActionPanel.onGeometryChange = layoutTouchGame
  setTouchChatHeight(0)
  setTouchDrawer('')
end
gameTopBar = nil
logoutButton = nil
mouseGrabberWidget = nil
countWindow = nil
logoutWindow = nil
exitWindow = nil
bottomSplitter = nil
limitedZoom = false
hookedMenuOptions = {}
lastDirTime = g_clock.millis()
spectateLabel = nil
spectateLocalWasHidden = false
spectateActive = false
spectateHideEvent = nil
spectateLocalOriginalName = nil
spectateMoveHintAt = 0
spectateLocalBarsWasEnabled = true
spectateDrawLightsWasEnabled = true
spectateMinimumAmbientLightWas = 0
local STAFF_LIGHT_OPCODE = 91
local staffLightMode = 'natural'
local staffNaturalDrawLightsWasEnabled = true
local staffNaturalMinimumAmbientLightWas = 0

local function rememberStaffNaturalLightMode()
  if not gameMapPanel or spectateActive or staffLightMode == 'full' then
    return
  end

  staffNaturalDrawLightsWasEnabled = gameMapPanel:isDrawingLights()
  staffNaturalMinimumAmbientLightWas = gameMapPanel:getMinimumAmbientLight()
end

local function applyStaffLightMode()
  if not gameMapPanel or spectateActive then
    return
  end

  if staffLightMode == 'full' then
    gameMapPanel:setDrawLights(false)
    gameMapPanel:setMinimumAmbientLight(1)
  else
    gameMapPanel:setDrawLights(staffNaturalDrawLightsWasEnabled)
    gameMapPanel:setMinimumAmbientLight(staffNaturalMinimumAmbientLightWas)
  end
end

local function onStaffLightOpcode(protocol, opcode, buffer)
  if buffer == 'toggle' then
    if staffLightMode == 'full' then
      staffLightMode = 'natural'
    else
      rememberStaffNaturalLightMode()
      staffLightMode = 'full'
    end
  elseif buffer == 'full' then
    rememberStaffNaturalLightMode()
    staffLightMode = 'full'
  else
    staffLightMode = 'natural'
  end

  applyStaffLightMode()
end

local function applySpectateLocalVisualNow()
  if not spectateActive then
    return
  end

  local localPlayer = g_game.getLocalPlayer()
  if localPlayer then
    if spectateLocalOriginalName == nil then
      spectateLocalOriginalName = localPlayer:getName()
    end
    localPlayer:setHidden(true)
    localPlayer:setName('')
    localPlayer:lockWalk(650)
  end
end

local function onLocalPlayerPositionChange(player, newPos, oldPos)
  if spectateActive then
    applySpectateLocalVisualNow()
  end
end

local function onSpectateMoveAttempt()
  if not spectateActive then
    return
  end

  local now = g_clock.millis()
  if now - spectateMoveHintAt > 1200 then
    modules.game_textmessage.displayFailureMessage('You are spectating. Use /spectate to stop before moving.')
    spectateMoveHintAt = now
  end

  local localPlayer = g_game.getLocalPlayer()
  if localPlayer then
    localPlayer:lockWalk(650)
  end
end

local function stopSpectateLocalVisual()
  spectateActive = false
  if spectateHideEvent then
    removeEvent(spectateHideEvent)
    spectateHideEvent = nil
  end

  local localPlayer = g_game.getLocalPlayer()
  if localPlayer then
    localPlayer:setHidden(spectateLocalWasHidden)
    if spectateLocalOriginalName ~= nil then
      localPlayer:setName(spectateLocalOriginalName)
    end
  end

  if gameMapPanel then
    gameMapPanel:setDrawPlayerBars(true)
    gameMapPanel:setDrawLights(spectateDrawLightsWasEnabled)
    gameMapPanel:setMinimumAmbientLight(spectateMinimumAmbientLightWas)
  end

  spectateLocalWasHidden = false
  spectateLocalOriginalName = nil

  applyStaffLightMode()
end

local function enforceSpectateLocalVisual()
  if not spectateActive then
    return
  end

  applySpectateLocalVisualNow()

  spectateHideEvent = scheduleEvent(enforceSpectateLocalVisual, 30)
end

function init()
  g_ui.importStyle('styles/countwindow')

  connect(LocalPlayer, {
    onPositionChange = onLocalPlayerPositionChange
  })

  connect(g_game, {
    onGameStart = onGameStart,
    onGameEnd = onGameEnd,
    onLoginAdvice = onLoginAdvice,
  }, true)

  -- Call load AFTER game window has been created and 
  -- resized to a stable state, otherwise the saved 
  -- settings can get overridden by false onGeometryChange
  -- events
  connect(g_app, {
    onRun = load,
    onExit = save
  })
  
  gameRootPanel = g_ui.displayUI('gameinterface')
  gameRootPanel:hide()
  gameRootPanel:lower()
  gameRootPanel.onGeometryChange = updateStretchShrink

  mouseGrabberWidget = gameRootPanel:getChildById('mouseGrabber')
  mouseGrabberWidget.onMouseRelease = onMouseGrabberRelease
  mouseGrabberWidget.onTouchRelease = mouseGrabberWidget.onMouseRelease

  bottomSplitter = gameRootPanel:getChildById('bottomSplitter')
  local originalSplitterMouseRelease = bottomSplitter.onMouseRelease
  bottomSplitter.onMouseRelease = function(self, mousePos, mouseButton)
    if originalSplitterMouseRelease then
      originalSplitterMouseRelease(self, mousePos, mouseButton)
    end
    save()
  end
  gameMapPanel = gameRootPanel:getChildById('gameMapPanel')
  -- Restore default world-map behavior: allow normal floor rendering (holes/trapdoors/stairs).
  gameMapPanel:setMultifloor(true)
  gameRightPanels = gameRootPanel:getChildById('gameRightPanels')
  gameLeftPanels = gameRootPanel:getChildById('gameLeftPanels')
  gameBottomPanel = gameRootPanel:getChildById('gameBottomPanel')
  gameBottomActionPanel = gameRootPanel:getChildById('gameBottomActionPanel')
  gameRightActionPanel = gameRootPanel:getChildById('gameRightActionPanel')
  gameLeftActionPanel = gameRootPanel:getChildById('gameLeftActionPanel')  
  gameTopBar = gameRootPanel:getChildById('gameTopBar')
  gameLeftActions = gameRootPanel:getChildById('gameLeftActions')
  connect(gameLeftPanel, { onVisibilityChange = onLeftPanelVisibilityChange })

  logoutButton = modules.client_topmenu.addLeftButton('logoutButton', tr('Exit'),
    '/images/topbuttons/logout', tryLogout, true)


  gameRightPanels:addChild(g_ui.createWidget('GameSidePanel'))
  touchBrowser = BROWSER_CLIENT and g_window.isTouchBrowser()
  if touchBrowser then
    setupTouchLayout()
    _G.rookhavenTouchControl = onTouchControl
    ProtocolGame.registerExtendedOpcode(TOUCH_ATTACK_OPCODE, receiveTouchAttack)
    connect(g_game, {onAttackingCreatureChange=syncTouchAttackState})
    connect(LocalPlayer, {onHealthChange = updateTouchVitals, onManaChange = updateTouchVitals})
    connect(Container, {onOpen = onTouchContainerOpen, onClose = onTouchContainerClose,
                        onRemoveItem = onTouchLootMoved})
  end
 
  setupLeftActions()
  refreshViewMode()

  bindKeys()
  
  connect(gameMapPanel, { onGeometryChange = updateSize, onVisibleDimensionChange = updateSize })
  connect(g_game, { onMapChangeAwareRange = updateSize })

  if g_game.isOnline() then
    show()
  end
end

function bindKeys()
  gameRootPanel:setAutoRepeatDelay(10)

  local lastAction = 0
  g_keyboard.bindKeyPress('Escape', function() 
    if lastAction + 50 > g_clock.millis() then return end 
    lastAction = g_clock.millis()
    g_game.cancelAttackAndFollow() 
  end, gameRootPanel)
  g_keyboard.bindKeyPress('Ctrl+=', function() if g_game.getFeature(GameNoDebug) then return end gameMapPanel:zoomIn() end, gameRootPanel)
  g_keyboard.bindKeyPress('Ctrl+-', function() if g_game.getFeature(GameNoDebug) then return end gameMapPanel:zoomOut() end, gameRootPanel)
  g_keyboard.bindKeyDown('Ctrl+Q', function() tryLogout(false) end, gameRootPanel)
  g_keyboard.bindKeyDown('Ctrl+L', function() tryLogout(false) end, gameRootPanel)
  -- Block local movement input during spectate for a clean camera feel.
  g_keyboard.bindKeyDown('Up', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('Right', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('Down', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('Left', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('Numpad8', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('Numpad9', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('Numpad6', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('Numpad3', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('Numpad2', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('Numpad1', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('Numpad4', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('Numpad7', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('W', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('D', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('S', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('A', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('E', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('Q', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('C', onSpectateMoveAttempt, gameRootPanel, true)
  g_keyboard.bindKeyDown('Z', onSpectateMoveAttempt, gameRootPanel, true)
end

function terminate()
  if touchBrowser then
    disconnect(LocalPlayer, {onHealthChange = updateTouchVitals, onManaChange = updateTouchVitals})
    disconnect(Container, {onOpen = onTouchContainerOpen, onClose = onTouchContainerClose,
                           onRemoveItem = onTouchLootMoved})
    stopTouchLoot()
    _G.rookhavenTouchControl = nil
    ProtocolGame.unregisterExtendedOpcode(TOUCH_ATTACK_OPCODE)
    disconnect(g_game, {onAttackingCreatureChange=syncTouchAttackState})
    g_window.setBrowserGameControls(false, '', '')
  end
  hide()

  hookedMenuOptions = {}
  markThing = nil
  

  disconnect(LocalPlayer, {
    onPositionChange = onLocalPlayerPositionChange
  })

  disconnect(g_game, {
    onGameStart = onGameStart,
    onGameEnd = onGameEnd,
    onLoginAdvice = onLoginAdvice
  })

  disconnect(gameMapPanel, { onGeometryChange = updateSize })
  connect(gameMapPanel, { onGeometryChange = updateSize, onVisibleDimensionChange = updateSize })

  logoutButton:destroy()
  gameRootPanel:destroy()
end

function onGameStart()
if ClientLog and ClientLog.info then
  ClientLog.info("interface", "gameinterface.onGameStart() called")
end
refreshViewMode()
show()
  staffLightMode = 'natural'
  rememberStaffNaturalLightMode()
  
if not g_game.isOfficialTibia() then
    g_game.enableFeature(GameForceFirstAutoWalkStep)
  else
    g_game.disableFeature(GameForceFirstAutoWalkStep)
  end
  ProtocolGame.registerExtendedOpcode(90, onSpectateOpcode)
  ProtocolGame.registerExtendedOpcode(STAFF_LIGHT_OPCODE, onStaffLightOpcode)
end

function onSpectateOpcode(protocol, opcode, buffer)
  if buffer == "stop" then
    stopSpectateLocalVisual()
    gameMapPanel:followCreature(g_game.getLocalPlayer())
    if spectateLabel then
      spectateLabel:destroy()
      spectateLabel = nil
    end
  else
    local parts = buffer:split(",")
    if parts[1] == "start" then
      local localPlayer = g_game.getLocalPlayer()
      if localPlayer then
        spectateLocalWasHidden = localPlayer:isHidden()
      end
      if gameMapPanel then
        spectateLocalBarsWasEnabled = true
        gameMapPanel:setDrawPlayerBars(false)

        spectateDrawLightsWasEnabled = gameMapPanel:isDrawingLights()
        spectateMinimumAmbientLightWas = gameMapPanel:getMinimumAmbientLight()
        gameMapPanel:setDrawLights(true)
        gameMapPanel:setMinimumAmbientLight(0)
      end
      spectateActive = true
      enforceSpectateLocalVisual()
      local creatureId = tonumber(parts[2])
      local targetName = parts[3] or "?"
      scheduleEvent(function()
        local creature = g_map.getCreatureById(creatureId)
        if creature then
          gameMapPanel:followCreature(creature)
        end
      end, 100)
      if spectateLabel then spectateLabel:destroy() end
      spectateLabel = g_ui.createWidget('UILabel', gameRootPanel)
      spectateLabel:setText('[Spectating: ' .. targetName .. ']')
      spectateLabel:setFont('verdana-11px-rounded')
      spectateLabel:setColor('#ffffff')
      spectateLabel:setBackgroundColor('#00000088')
      spectateLabel:setWidth(220)
      spectateLabel:setHeight(20)
      spectateLabel:setTextAlign(AlignCenter)
      spectateLabel:addAnchor(AnchorHorizontalCenter, 'parent', AnchorHorizontalCenter)
      spectateLabel:addAnchor(AnchorBottom, 'parent', AnchorBottom)
      spectateLabel:setMarginBottom(40)
    end
  end
end

function onGameEnd()
  hide()
  modules.client_topmenu.getTopMenu():setImageColor('white')
  stopSpectateLocalVisual()
  ProtocolGame.unregisterExtendedOpcode(90)
  ProtocolGame.unregisterExtendedOpcode(STAFF_LIGHT_OPCODE)
  staffLightMode = 'natural'
  staffNaturalDrawLightsWasEnabled = true
  staffNaturalMinimumAmbientLightWas = 0
  applyStaffLightMode()
  if spectateLabel then
    spectateLabel:destroy()
    spectateLabel = nil
  end
end

function show()
  connect(g_app, { onClose = tryExit })
  modules.client_background.hide()
  gameRootPanel:show()
  gameRootPanel:focus()
  gameMapPanel:followCreature(g_game.getLocalPlayer())
  if touchBrowser then
    resetLeftActions()
    setTouchDrawer('')
    updateTouchVitals()
    g_game.changeMapAwareRange(19, 15)
    -- Recompute the map viewport now that the game sprites have loaded.
    gameMapPanel:setZoom(gameMapPanel:getZoom())
    updateSize()
  end
    
  updateStretchShrink()
  logoutButton:setTooltip(tr('Logout'))
  
  addEvent(function()
    if touchBrowser then
      gameMapPanel:setMaxZoomOut(15)
      return
    elseif not limitedZoom or g_game.isGM() then
      gameMapPanel:setMaxZoomOut(513)
      gameMapPanel:setLimitVisibleRange(false)
    else
      gameMapPanel:setMaxZoomOut(15)
      gameMapPanel:setLimitVisibleRange(true)
    end
  end)
end

function hide()
  disconnect(g_app, { onClose = tryExit })
  logoutButton:setTooltip(tr('Exit'))

  if logoutWindow then
    logoutWindow:destroy()
    logoutWindow = nil
  end
  if exitWindow then
    exitWindow:destroy()
    exitWindow = nil
  end
  if countWindow then
    countWindow:destroy()
    countWindow = nil
  end
  gameRootPanel:hide()
  if touchBrowser then
    touchAttackRequest = nil
    setTouchChatHeight(0)
    touchLootSource = nil
    touchPendingLoot = nil
    stopTouchLoot()
    resetLeftActions()
    setTouchDrawer('')
  end
  gameMapPanel:setShader("")
  modules.client_background.show()
end

function save()
  local settings = {}
  settings.splitterMarginBottom = bottomSplitter:getMarginBottom()
  g_settings.setNode('game_interface', settings)
end

function load()
  local settings = g_settings.getNode('game_interface')
  if settings then
    if settings.splitterMarginBottom then
      bottomSplitter:setMarginBottom(settings.splitterMarginBottom)
    end
  end
end

function onLoginAdvice(message)
  displayInfoBox(tr("For Your Information"), message)
end

function forceExit()
  g_game.cancelLogin()
  scheduleEvent(exit, 10)
  return true
end

local function logoutAfterSave()
  if modules.game_client_settings then
    modules.game_client_settings.logout()
  else
    g_game.safeLogout()
  end
end

function tryExit()
  if exitWindow then
    return true
  end

  local exitFunc = function() scheduleEvent(exit, 10) end
  local logoutFunc = function() logoutAfterSave() exitWindow:destroy() exitWindow = nil end
  local cancelFunc = function() exitWindow:destroy() exitWindow = nil end

  exitWindow = displayGeneralBox(tr('Exit'), tr("If you shut down the program, your character might stay in the game.\nClick on 'Logout' to ensure that you character leaves the game properly.\nClick on 'Exit' if you want to exit the program without logging out your character."),
  { { text=tr('Force Exit'), callback=exitFunc },
    { text=tr('Logout'), callback=logoutFunc },
    { text=tr('Cancel'), callback=cancelFunc },
    anchor=AnchorHorizontalCenter }, logoutFunc, cancelFunc)

  return true
end

function tryLogout(prompt)
  if type(prompt) ~= "boolean" then
    prompt = true
  end
  if not g_game.isOnline() then
    exit()
    return
  end

  if logoutWindow then
    return
  end

  local msg, yesCallback
  if not g_game.isConnectionOk() then
    msg = 'Your connection is failing, if you logout now your character will be still online, do you want to force logout?'

    yesCallback = function()
      g_game.forceLogout()
      if logoutWindow then
        logoutWindow:destroy()
        logoutWindow=nil
      end
    end
  else
    msg = 'Are you sure you want to logout?'

    yesCallback = function()
      logoutAfterSave()
      if logoutWindow then
        logoutWindow:destroy()
        logoutWindow=nil
      end
    end
  end

  local noCallback = function()
    logoutWindow:destroy()
    logoutWindow=nil
  end

  if prompt then
    logoutWindow = displayGeneralBox(tr('Logout'), tr(msg), {
      { text=tr('Yes'), callback=yesCallback },
      { text=tr('No'), callback=noCallback },
      anchor=AnchorHorizontalCenter}, yesCallback, noCallback)
  else
     yesCallback()
  end
end

function updateStretchShrink()
  if touchBrowser then return end
  if modules.client_options.getOption('dontStretchShrink') and not alternativeView then
    gameMapPanel:setVisibleDimension({ width = 15, height = 11 })

    -- Set gameMapPanel size to height = 11 * 32 + 2
    bottomSplitter:setMarginBottom(bottomSplitter:getMarginBottom() + (gameMapPanel:getHeight() - 32 * 11) - 10)
  end
end

function onMouseGrabberRelease(self, mousePosition, mouseButton)
  if mouseButton == MouseTouch then return end
  if selectedThing == nil then return false end
  if mouseButton == MouseLeftButton then
    local clickedWidget = gameRootPanel:recursiveGetChildByPos(mousePosition, false)
    if clickedWidget then
      if selectedType == 'use' then
        onUseWith(clickedWidget, mousePosition)
      elseif selectedType == 'trade' then
        onTradeWith(clickedWidget, mousePosition)
      end
    end
  end

  selectedThing = nil
  g_mouse.popCursor('target')
  self:ungrabMouse()
  gameMapPanel:blockNextMouseRelease(true)
  return true
end

function onUseWith(clickedWidget, mousePosition)
  if clickedWidget:getClassName() == 'UIGameMap' then
    local tile = clickedWidget:getTile(mousePosition)
    if tile then      
      if selectedThing:isFluidContainer() or selectedThing:isMultiUse() then      
        if selectedThing:getId() == 3180 or selectedThing:getId() == 3156 then
          -- special version for mwall
          g_game.useWith(selectedThing, tile:getTopUseThing(), selectedSubtype)      
        else
          g_game.useWith(selectedThing, tile:getTopMultiUseThingEx(clickedWidget:getPositionOffset(mousePosition)), selectedSubtype)
        end
      else
        g_game.useWith(selectedThing, tile:getTopUseThing(), selectedSubtype)
      end
    end
  elseif clickedWidget:getClassName() == 'UIItem' and not clickedWidget:isVirtual() then
    g_game.useWith(selectedThing, clickedWidget:getItem(), selectedSubtype)
  elseif clickedWidget:getClassName() == 'UICreatureButton' then
    local creature = clickedWidget:getCreature()
    if creature then
      g_game.useWith(selectedThing, creature, selectedSubtype)
    end
  end
end

function onTradeWith(clickedWidget, mousePosition)
  if clickedWidget:getClassName() == 'UIGameMap' then
    local tile = clickedWidget:getTile(mousePosition)
    if tile then
      g_game.requestTrade(selectedThing, tile:getTopCreatureEx(clickedWidget:getPositionOffset(mousePosition)))
    end
  elseif clickedWidget:getClassName() == 'UICreatureButton' then
    local creature = clickedWidget:getCreature()
    if creature then
      g_game.requestTrade(selectedThing, creature)
    end
  end
end

function startUseWith(thing, subType)
  gameMapPanel:blockNextMouseRelease()
  if not thing then return end
  if g_ui.isMouseGrabbed() then
    if selectedThing then
      selectedThing = thing
      selectedType = 'use'
    end
    return
  end
  selectedType = 'use'
  selectedThing = thing
  selectedSubtype = subType or 0
  mouseGrabberWidget:grabMouse()
  g_mouse.pushCursor('target')
end

function startTradeWith(thing)
  if not thing then return end
  if g_ui.isMouseGrabbed() then
    if selectedThing then
      selectedThing = thing
      selectedType = 'trade'
    end
    return
  end
  selectedType = 'trade'
  selectedThing = thing
  mouseGrabberWidget:grabMouse()
  g_mouse.pushCursor('target')
end

function isMenuHookCategoryEmpty(category)
  if category then
    for _,opt in pairs(category) do
      if opt then return false end
    end
  end
  return true
end

function addMenuHook(category, name, callback, condition, shortcut)
  if not hookedMenuOptions[category] then
    hookedMenuOptions[category] = {}
  end
  hookedMenuOptions[category][name] = {
    callback = callback,
    condition = condition,
    shortcut = shortcut
  }
end

function removeMenuHook(category, name)
  if not name then
    hookedMenuOptions[category] = {}
  else
    hookedMenuOptions[category][name] = nil
  end
end

function createThingMenu(menuPosition, lookThing, useThing, creatureThing)
  if not g_game.isOnline() then return end

  local menu = g_ui.createWidget('PopupMenu')
  menu:setGameMenu(true)

  local classic = modules.client_options.getOption('classicControl')
  local shortcut = nil

  if not classic and not g_app.isMobile() then shortcut = '(Shift)' else shortcut = nil end
  if lookThing then
    menu:addOption(tr('Look'), function() g_game.look(lookThing) end, shortcut)
  end

  if not classic and not g_app.isMobile() then shortcut = '(Ctrl)' else shortcut = nil end
  if useThing then
    if useThing:isContainer() then
      if useThing:getParentContainer() then
        menu:addOption(tr('Open'), function() g_game.open(useThing, useThing:getParentContainer()) end, shortcut)
        menu:addOption(tr('Open in new window'), function() g_game.open(useThing) end)
      else
        menu:addOption(tr('Open'), function() g_game.open(useThing) end, shortcut)
      end
    else
      if useThing:isMultiUse() then
        menu:addOption(tr('Use with ...'), function() startUseWith(useThing) end, shortcut)
      else
        menu:addOption(tr('Use'), function() g_game.use(useThing) end, shortcut)
      end
    end

    if useThing:isRotateable() then
      menu:addOption(tr('Rotate'), function() g_game.rotate(useThing) end)
    end
    if useThing:isWrapable() then
      menu:addOption(tr('Wrap'), function() g_game.wrap(useThing) end)
    end
    if useThing:isUnwrapable() then
      menu:addOption(tr('Unwrap'), function() g_game.wrap(useThing) end)
    end

    if g_game.getFeature(GameBrowseField) and useThing:getPosition().x ~= 0xffff then
      menu:addOption(tr('Browse Field'), function() g_game.browseField(useThing:getPosition()) end)
    end
  end

  if lookThing and not lookThing:isCreature() and not lookThing:isNotMoveable() and lookThing:isPickupable() then
    menu:addSeparator()
    menu:addOption(tr('Trade with ...'), function() startTradeWith(lookThing) end)
  end

  if lookThing then
    local parentContainer = lookThing:getParentContainer()
    if parentContainer and parentContainer:hasParent() then
      menu:addOption(tr('Move up'), function() g_game.moveToParentContainer(lookThing, lookThing:getCount()) end)
    end
  end

  if creatureThing then
    local localPlayer = g_game.getLocalPlayer()
    menu:addSeparator()

    if creatureThing:isLocalPlayer() then
      menu:addOption(tr('Set Outfit'), function() g_game.requestOutfit() end)

      if g_game.getFeature(GamePlayerMounts) then
        if not localPlayer:isMounted() then
          menu:addOption(tr('Mount'), function() localPlayer:mount() end)
        else
          menu:addOption(tr('Dismount'), function() localPlayer:dismount() end)
        end
      end
      
      if g_game.getFeature(GamePrey) and modules.game_prey then
        menu:addOption(tr('Open Prey Dialog'), function() modules.game_prey.show() end)
      end
      
      if creatureThing:isPartyMember() then
        if creatureThing:isPartyLeader() then
          if creatureThing:isPartySharedExperienceActive() then
            menu:addOption(tr('Disable Shared Experience'), function() g_game.partyShareExperience(false) end)
          else
            menu:addOption(tr('Enable Shared Experience'), function() g_game.partyShareExperience(true) end)
          end
        end
        menu:addOption(tr('Leave Party'), function() g_game.partyLeave() end)
      end

      menu:addOption(tr('Personal Store'), function() modules.game_personalstore.requestPersonalStore(creatureThing:getName()) end)

    else
      local localPosition = localPlayer:getPosition()
      if not classic and not g_app.isMobile() then shortcut = '(Alt)' else shortcut = nil end
      if creatureThing:getPosition().z == localPosition.z then
        if g_game.getAttackingCreature() ~= creatureThing then
          menu:addOption(tr('Attack'), function() g_game.attack(creatureThing) end, shortcut)
        else
          menu:addOption(tr('Stop Attack'), function() g_game.cancelAttack() end, shortcut)
        end

        if g_game.getFollowingCreature() ~= creatureThing then
          menu:addOption(tr('Follow'), function() g_game.follow(creatureThing) end)
        else
          menu:addOption(tr('Stop Follow'), function() g_game.cancelFollow() end)
        end

        if creatureThing:getPersonalStoreMode() >= 1 then
          menu:addOption(tr('Open Store'), function() modules.game_personalstore.requestPersonalStore(creatureThing:getName()) end)
        end
      end

      if creatureThing:isPlayer() then
        menu:addSeparator()
        local creatureName = creatureThing:getName()
        menu:addOption(tr('Message to %s', creatureName), function() g_game.openPrivateChannel(creatureName) end)
        if modules.game_console.getOwnPrivateTab() then
          menu:addOption(tr('Invite to private chat'), function() g_game.inviteToOwnChannel(creatureName) end)
          menu:addOption(tr('Exclude from private chat'), function() g_game.excludeFromOwnChannel(creatureName) end) -- [TODO] must be removed after message's popup labels been implemented
        end
        if not localPlayer:hasVip(creatureName) then
          menu:addOption(tr('Add to VIP list'), function() g_game.addVip(creatureName) end)
        end

        if modules.game_console.isIgnored(creatureName) then
          menu:addOption(tr('Unignore') .. ' ' .. creatureName, function() modules.game_console.removeIgnoredPlayer(creatureName) end)
        else
          menu:addOption(tr('Ignore') .. ' ' .. creatureName, function() modules.game_console.addIgnoredPlayer(creatureName) end)
        end

        local localPlayerShield = localPlayer:getShield()
        local creatureShield = creatureThing:getShield()

        if localPlayerShield == ShieldNone or localPlayerShield == ShieldWhiteBlue then
          if creatureShield == ShieldWhiteYellow then
            menu:addOption(tr('Join %s\'s Party', creatureThing:getName()), function() g_game.partyJoin(creatureThing:getId()) end)
          else
            menu:addOption(tr('Invite to Party'), function() g_game.partyInvite(creatureThing:getId()) end)
          end
        elseif localPlayerShield == ShieldWhiteYellow then
          if creatureShield == ShieldWhiteBlue then
            menu:addOption(tr('Revoke %s\'s Invitation', creatureThing:getName()), function() g_game.partyRevokeInvitation(creatureThing:getId()) end)
          end
        elseif localPlayerShield == ShieldYellow or localPlayerShield == ShieldYellowSharedExp or localPlayerShield == ShieldYellowNoSharedExpBlink or localPlayerShield == ShieldYellowNoSharedExp then
          if creatureShield == ShieldWhiteBlue then
            menu:addOption(tr('Revoke %s\'s Invitation', creatureThing:getName()), function() g_game.partyRevokeInvitation(creatureThing:getId()) end)
          elseif creatureShield == ShieldBlue or creatureShield == ShieldBlueSharedExp or creatureShield == ShieldBlueNoSharedExpBlink or creatureShield == ShieldBlueNoSharedExp then
            menu:addOption(tr('Pass Leadership to %s', creatureThing:getName()), function() g_game.partyPassLeadership(creatureThing:getId()) end)
          else
            menu:addOption(tr('Invite to Party'), function() g_game.partyInvite(creatureThing:getId()) end)
          end
        end

        if modules.game_guild and modules.game_guild.canInviteMembers and modules.game_guild.canInviteMembers() then
          menu:addOption(tr('Invite to Guild'), function()
            modules.game_guild.inviteByName(creatureName)
          end)
        end
      end
    end

    if creatureThing:isPlayer() and creatureThing ~= localPlayer and modules.game_bugreport then
      local reportName = creatureThing:getName()
      menu:addOption(tr('Report player'), function() modules.game_bugreport.show(reportName) end)
    end
    if modules.game_ruleviolation.hasWindowAccess() and creatureThing:isPlayer() then
      menu:addSeparator()
      menu:addOption(tr('Rule Violation'), function() modules.game_ruleviolation.show(creatureThing:getName()) end)
    end

    menu:addSeparator()
    menu:addOption(tr('Copy Name'), function() g_window.setClipboardText(creatureThing:getName()) end)
  end

  -- hooked menu options
  for _,category in pairs(hookedMenuOptions) do
    if not isMenuHookCategoryEmpty(category) then
      menu:addSeparator()
      for name,opt in pairs(category) do
        if opt and opt.condition(menuPosition, lookThing, useThing, creatureThing) then
          menu:addOption(name, function() opt.callback(menuPosition, 
            lookThing, useThing, creatureThing) end, opt.shortcut)
        end
      end
    end
  end

  menu:display(menuPosition)
end

function processMouseAction(menuPosition, mouseButton, autoWalkPos, lookThing, useThing, creatureThing, attackCreature, marking)
  local keyboardModifiers = g_keyboard.getModifiers()
  local player = g_game.getLocalPlayer()

  if mouseButton == MouseLeftButton and creatureThing then
    local playerPos = player:getPosition()
    local creaturePos = creatureThing:getPosition()
    local dx = math.abs(playerPos.x - creaturePos.x)
    local dy = math.abs(playerPos.y - creaturePos.y)
    local dz = math.abs(playerPos.z - creaturePos.z)

    if dx <= 1 and dy <= 1 and dz == 0 then
      if creatureThing:getPersonalStoreMode() >= 1 then
        modules.game_personalstore.requestPersonalStore(creatureThing:getName())
        return true
      end
    end
  end

  if g_app.isMobile() or touchBrowser then
    if mouseButton == MouseRightButton then
      createThingMenu(menuPosition, lookThing, useThing, creatureThing)
      return true      
    end
    if mouseButton ~= MouseLeftButton and mouseButton ~= MouseTouch2 and mouseButton ~= MouseTouch3 then
      return false
    end
    local action = getLeftAction()
    if action == "look" then
      if lookThing then
        resetLeftActions()
        g_game.look(lookThing)
        return true    
      end
      return true    
    elseif action == "use" then
      if useThing then
        resetLeftActions()
        if useThing:isContainer() then
          if useThing:getParentContainer() then
            g_game.open(useThing, useThing:getParentContainer())
          else
            local id = g_game.open(useThing)
            if touchBrowser and autoWalkPos and id >= 0 then
              touchPendingLoot = {id = id, itemId = useThing:getId(), position = useThing:getPosition(),
                                  untilTime = g_clock.millis() + 5000}
            end
          end
          return true
        elseif useThing:isMultiUse() then
          startUseWith(useThing)
          return true
        else
          g_game.use(useThing)
          return true
        end
      end
      return true
    elseif action == "attack" then
      if attackCreature and attackCreature ~= player then
        resetLeftActions()
        g_game.attack(attackCreature)
        return true
      elseif creatureThing and creatureThing ~= player and creatureThing:getPosition().z == autoWalkPos.z then
        resetLeftActions()
        g_game.attack(creatureThing)
        return true
      end
      return true
    elseif action == "follow" then
      if attackCreature and attackCreature ~= player then
        resetLeftActions()
        g_game.follow(attackCreature)
        return true
      elseif creatureThing and creatureThing ~= player and creatureThing:getPosition().z == autoWalkPos.z then
        resetLeftActions()
        g_game.follow(creatureThing)
        return true
      end
      return true
    elseif not autoWalkPos and useThing then
      createThingMenu(menuPosition, lookThing, useThing, creatureThing)      
      return true
    end
  elseif not modules.client_options.getOption('classicControl') then
    if keyboardModifiers == KeyboardNoModifier and mouseButton == MouseRightButton then
      createThingMenu(menuPosition, lookThing, useThing, creatureThing)
      return true
    elseif lookThing and keyboardModifiers == KeyboardShiftModifier and (mouseButton == MouseLeftButton or mouseButton == MouseRightButton) then
      g_game.look(lookThing)
      return true
    elseif useThing and keyboardModifiers == KeyboardCtrlModifier and (mouseButton == MouseLeftButton or mouseButton == MouseRightButton) then
      if useThing:isContainer() then
        if useThing:getParentContainer() then
          g_game.open(useThing, useThing:getParentContainer())
        else
          g_game.open(useThing)
        end
        return true
      elseif useThing:isMultiUse() then
        startUseWith(useThing)
        return true
      else
        g_game.use(useThing)
        return true
      end
      return true
    elseif attackCreature and g_keyboard.isAltPressed() and (mouseButton == MouseLeftButton or mouseButton == MouseRightButton) then
      g_game.attack(attackCreature)
      return true
    elseif creatureThing and creatureThing:getPosition().z == autoWalkPos.z and g_keyboard.isAltPressed() and (mouseButton == MouseLeftButton or mouseButton == MouseRightButton) then
      g_game.attack(creatureThing)
      return true
    end
  else -- classic control
    if useThing and keyboardModifiers == KeyboardNoModifier and mouseButton == MouseRightButton and not g_mouse.isPressed(MouseLeftButton) then
      local player = g_game.getLocalPlayer()
      if attackCreature and attackCreature ~= player then
        g_game.attack(attackCreature)
        return true
      elseif creatureThing and creatureThing ~= player and creatureThing:getPosition().z == autoWalkPos.z then
        g_game.attack(creatureThing)
        return true
      elseif useThing:isContainer() then
        if useThing:getParentContainer() then
          g_game.open(useThing, useThing:getParentContainer())
          return true
        else
          g_game.open(useThing)
          return true
        end
      elseif useThing:isMultiUse() then
        startUseWith(useThing)
        return true
      else
        g_game.use(useThing)
        return true
      end
      return true
    elseif lookThing and keyboardModifiers == KeyboardShiftModifier and (mouseButton == MouseLeftButton or mouseButton == MouseRightButton) then
      g_game.look(lookThing)
      return true
    elseif lookThing and ((g_mouse.isPressed(MouseLeftButton) and mouseButton == MouseRightButton) or (g_mouse.isPressed(MouseRightButton) and mouseButton == MouseLeftButton)) then
      g_game.look(lookThing)
      return true
    elseif useThing and keyboardModifiers == KeyboardCtrlModifier and (mouseButton == MouseLeftButton or mouseButton == MouseRightButton) then
      createThingMenu(menuPosition, lookThing, useThing, creatureThing)
      return true
    elseif attackCreature and g_keyboard.isAltPressed() and (mouseButton == MouseLeftButton or mouseButton == MouseRightButton) then
      g_game.attack(attackCreature)
      return true
    elseif creatureThing and creatureThing:getPosition().z == autoWalkPos.z and g_keyboard.isAltPressed() and (mouseButton == MouseLeftButton or mouseButton == MouseRightButton) then
      g_game.attack(creatureThing)
      return true
    end
  end

  player:stopAutoWalk()  

  if autoWalkPos and keyboardModifiers == KeyboardNoModifier and (mouseButton == MouseLeftButton or mouseButton == MouseTouch2 or mouseButton == MouseTouch3) then
    local autoWalkTile = g_map.getTile(autoWalkPos)
    if autoWalkTile and not autoWalkTile:isWalkable(true) then
      modules.game_textmessage.displayFailureMessage(tr('Sorry, not possible.'))
      return false
    end
    if creatureThing and creatureThing:isPlayer() and not creatureThing:isLocalPlayer() then
      local playerPos = player:getPosition()
      local creaturePos = creatureThing:getPosition()
      local dx = math.abs(playerPos.x - creaturePos.x)
      local dy = math.abs(playerPos.y - creaturePos.y)
      local dz = math.abs(playerPos.z - creaturePos.z)
      if dx <= 1 and dy <= 1 and dz == 0 then
        if creatureThing:getPersonalStoreMode() >= 1 then
          modules.game_personalstore.requestPersonalStore(creatureThing:getName())
          return true
        end
      end
    end

    player:autoWalk(autoWalkPos)
    return true
  end

  return false
end

function moveStackableItem(item, toPos)
  if countWindow then
    return
  end
  local moveFullStack = modules.client_options.getOption('autoMoveFullStack')
  if moveFullStack then
    if g_keyboard.isCtrlPressed() then
      local count = item:getCount()

      countWindow = g_ui.createWidget('CountWindow', rootWidget)
      local itembox = countWindow:getChildById('item')
      local scrollbar = countWindow:getChildById('countScrollBar')
      itembox:setItemId(item:getId())
      itembox:setItemCount(count)
      scrollbar:setMaximum(count)
      scrollbar:setMinimum(1)
      scrollbar:setValue(count)

      local spinbox = countWindow:getChildById('spinBox')
      spinbox:setMaximum(count)
      spinbox:setMinimum(0)
      spinbox:setValue(0)
      spinbox:hideButtons()
      spinbox:focus()
      spinbox.firstEdit = true

      local updateCount = function(value)
        spinbox.firstEdit = false
        scrollbar:setValue(value)
        itembox:setItemCount(value)
      end
      spinbox.onValueChange = function(self, value)
        updateCount(value)
      end

      local check = function()
        if spinbox.firstEdit then
          updateCount(spinbox:getMaximum())
        end
      end
      local okButton = countWindow:getChildById('buttonOk')
      local moveFunc = function()
        g_game.move(item, toPos, itembox:getItemCount())
        okButton:getParent():destroy()
        countWindow = nil
      end

      okButton.onClick = moveFunc
      okButton.onKeyPress = function(self, keyCode, keyboardModifiers)
        if keyCode == KeyEnter or keyCode == KeyReturn then
          moveFunc()
          return true
        end
      end

      local cancelButton = countWindow:getChildById('buttonCancel')
      cancelButton.onClick = function()
        cancelButton:getParent():destroy()
        countWindow = nil
      end
      cancelButton.onKeyPress = okButton.onKeyPress

      countWindow.onKeyPress = function(self, keyCode, keyboardModifiers)
        if keyCode == KeyEscape then
          cancelButton.onClick()
          return true
        elseif keyCode == KeyEnter or keyCode == KeyReturn then
          moveFunc()
          return true
        end
      end

      scrollbar.onValueChange = function(self, value)
        updateCount(value)
      end

      itembox.onMouseRelease = function(self, mousePosition, mouseButton)
        if mouseButton == MouseLeftButton or mouseButton == MouseTouch then
          check()
          updateCount(itembox:getItemCount())
          moveFunc()
          return true
        elseif mouseButton == MouseRightButton then
          cancelButton.onClick()
          return true
        end
        return false
      end

      scrollbar.onClick = check

      countWindow.onGeometryChange = function()
        itembox:setItemCount(scrollbar:getValue())
      end

      countWindow.onTextChange = function()
        itembox:setItemCount(scrollbar:getValue())
      end

      countWindow:raise()
      countWindow:focus()
      return
    end
    if g_keyboard.isShiftPressed() then
      g_game.move(item, toPos, 1)
    else
      g_game.move(item, toPos, item:getCount())
    end
    return
  end
  if g_keyboard.isCtrlPressed() then
    g_game.move(item, toPos, item:getCount())
    return
  elseif g_keyboard.isShiftPressed() then
    g_game.move(item, toPos, 1)
    return
  end
  local count = item:getCount()

  countWindow = g_ui.createWidget('CountWindow', rootWidget)
  local itembox = countWindow:getChildById('item')
  local scrollbar = countWindow:getChildById('countScrollBar')
  itembox:setItemId(item:getId())
  itembox:setItemCount(count)
  scrollbar:setMaximum(count)
  scrollbar:setMinimum(1)
  scrollbar:setValue(count)

  local spinbox = countWindow:getChildById('spinBox')
  spinbox:setMaximum(count)
  spinbox:setMinimum(0)
  spinbox:setValue(0)
  spinbox:hideButtons()
  spinbox:focus()
  spinbox.firstEdit = true

  local spinBoxValueChange = function(self, value)
    spinbox.firstEdit = false
    scrollbar:setValue(value)
  end
  spinbox.onValueChange = spinBoxValueChange

  local check = function()
    if spinbox.firstEdit then
      spinbox:setValue(spinbox:getMaximum())
      spinbox.firstEdit = false
    end
  end
  local okButton = countWindow:getChildById('buttonOk')
  local moveFunc = function()
    g_game.move(item, toPos, itembox:getItemCount())
    okButton:getParent():destroy()
    countWindow = nil
  end
  local cancelButton = countWindow:getChildById('buttonCancel')
  local cancelFunc = function()
    cancelButton:getParent():destroy()
    countWindow = nil
  end

  
  g_keyboard.bindKeyPress("Up", function() check() spinbox:up() end, spinbox)
  g_keyboard.bindKeyPress("Down", function() check() spinbox:down() end, spinbox)
  g_keyboard.bindKeyPress("Right", function() check() spinbox:up() end, spinbox)
  g_keyboard.bindKeyPress("Left", function() check() spinbox:down() end, spinbox)
  g_keyboard.bindKeyPress("PageUp", function() check() spinbox:setValue(spinbox:getValue()+10) end, spinbox)
  g_keyboard.bindKeyPress("PageDown", function() check() spinbox:setValue(spinbox:getValue()-10) end, spinbox)
  g_keyboard.bindKeyPress("Enter", function() moveFunc() end, spinbox)

  scrollbar.onValueChange = function(self, value)
    itembox:setItemCount(value)
    spinbox.onValueChange = nil
    spinbox:setValue(value)
    spinbox.onValueChange = spinBoxValueChange
  end
  countWindow.onEnter = moveFunc
  countWindow.onEscape = cancelFunc

  okButton.onClick = moveFunc
  cancelButton.onClick = cancelFunc
end

function getRootPanel()
  return gameRootPanel
end

function getMapPanel()
  return gameMapPanel
end

function getRightPanel()
  if gameRightPanels:getChildCount() == 0 then
    addRightPanel()
  end
  return gameRightPanels:getChildByIndex(-1)
end

function getLeftPanel()
  if gameLeftPanels:getChildCount() >= 1 then
    return gameLeftPanels:getChildByIndex(-1)
  end
  return getRightPanel()
end

function getContainerPanel()
  if touchBrowser then return touchBagPanel end
  local containerPanel = g_settings.getNumber("containerPanel")
  if not containerPanel or containerPanel < 1 then
    containerPanel = 1
  elseif containerPanel > 8 then
    containerPanel = 8
  end

  if containerPanel >= 5 then
    containerPanel = containerPanel - 4
    return gameRightPanels:getChildByIndex(math.min(containerPanel, gameRightPanels:getChildCount()))
  end
  if gameLeftPanels:getChildCount() == 0 then
    return getRightPanel()
  end
  return gameLeftPanels:getChildByIndex(math.min(containerPanel, gameLeftPanels:getChildCount()))
end

function saveContainerPanel(panel)
  if not panel or panel:getClassName() ~= 'UIMiniWindowContainer' then
    return
  end

  local panelId = panel:getId()
  if not panelId then
    return
  end

  local leftIndex = panelId:match('^leftPanel(%d+)$')
  if leftIndex then
    local value = tonumber(leftIndex)
    if value then
      g_settings.set('containerPanel', value)
      if modules.client_options and modules.client_options.setOption then
        modules.client_options.setOption('containerPanel', value, true)
      end
    end
    return
  end

  local rightIndex = panelId:match('^rightPanel(%d+)$')
  if rightIndex then
    local value = tonumber(rightIndex)
    if value then
      value = value + 4
      g_settings.set('containerPanel', value)
      if modules.client_options and modules.client_options.setOption then
        modules.client_options.setOption('containerPanel', value, true)
      end
    end
  end
end

local function addRightPanel()
  if gameRightPanels:getChildCount() >= 4 then
    return
  end
  local panel = g_ui.createWidget('GameSidePanel')
  panel:setId("rightPanel" .. (gameRightPanels:getChildCount() + 1))
  gameRightPanels:insertChild(1, panel)
end

local function addLeftPanel()
  if gameLeftPanels:getChildCount() >= 4 then
    return
  end
  local panel = g_ui.createWidget('GameSidePanel')
  panel:setId("leftPanel" .. (gameLeftPanels:getChildCount() + 1))
  gameLeftPanels:addChild(panel)
end

local function removeRightPanel()
  if gameRightPanels:getChildCount() <= 1 then
    return
  end
  local panel = gameRightPanels:getChildByIndex(1)
  panel:moveTo(gameRightPanels:getChildByIndex(2))
  gameRightPanels:removeChild(panel)
end

local function removeLeftPanel()
  if gameLeftPanels:getChildCount() == 0 then
    return
  end
  local panel = gameLeftPanels:getChildByIndex(-1)
  if gameLeftPanels:getChildCount() >= 2 then
    panel:moveTo(gameLeftPanels:getChildByIndex(-2))
  else
    panel:moveTo(gameRightPanels:getChildByIndex(1))
  end
  gameLeftPanels:removeChild(panel)
end

function getBottomPanel()
  return gameBottomPanel
end

function getBottomActionPanel()
  return gameBottomActionPanel
end

function getLeftActionPanel()
  return gameLeftActionPanel
end

function getRightActionPanel()
  return gameRightActionPanel
end

function getTopBar()
  return gameTopBar
end

function refreshViewMode()  
  if touchBrowser then return end
  local classic = g_settings.getBoolean("classicView") and not g_app.isMobile()
  local rightPanels = g_settings.getNumber("rightPanels") - gameRightPanels:getChildCount()
  local leftPanels = g_settings.getNumber("leftPanels") - 1 - gameLeftPanels:getChildCount()

  while rightPanels ~= 0 do
    if rightPanels > 0 then
      addRightPanel()
      rightPanels = rightPanels - 1
    else
      removeRightPanel()
      rightPanels = rightPanels + 1
    end
  end
  while leftPanels ~= 0 do
    if leftPanels > 0 then
      addLeftPanel()
      leftPanels = leftPanels - 1
    else
      removeLeftPanel()
      leftPanels = leftPanels + 1
    end
  end
  
  if not g_game.isOnline() then
    return
  end

  local minimumWidth = (g_settings.getNumber("rightPanels") + g_settings.getNumber("leftPanels") - 1) * 200 + 200
  minimumWidth = math.max(minimumWidth, g_resources.getLayout() == "mobile" and 640 or 800)
  g_window.setMinimumSize({ width = minimumWidth, height = (g_resources.getLayout() == "mobile" and 360 or 600)})
  if g_window.getWidth() < minimumWidth then
    local oldPos = g_window.getPosition()
    local size = { width = minimumWidth, height = g_window.getHeight() }
    g_window.resize(size)
    g_window.move(oldPos)
  end

  for i=1,gameRightPanels:getChildCount()+gameLeftPanels:getChildCount() do
    local panel
    if i > gameRightPanels:getChildCount() then
      panel = gameLeftPanels:getChildByIndex(i - gameRightPanels:getChildCount())
    else
      panel = gameRightPanels:getChildByIndex(i)
    end
    if classic then
      panel:setImageColor('white')
    else
      panel:setImageColor('alpha')
    end
  end
  
  if classic then
    gameRightPanels:setMarginTop(0)
    gameLeftPanels:setMarginTop(0)
    gameMapPanel:setMarginLeft(0)
    gameMapPanel:setMarginRight(0)
    gameMapPanel:setMarginTop(0)
  end

  gameMapPanel:setVisibleDimension({ width = 15, height = 11 })
  
  if classic then  
    g_game.changeMapAwareRange(19, 15)
    gameMapPanel:addAnchor(AnchorLeft, 'gameLeftActionPanel', AnchorRight)
    gameMapPanel:addAnchor(AnchorRight, 'gameRightActionPanel', AnchorLeft)
    gameMapPanel:addAnchor(AnchorBottom, 'gameBottomActionPanel', AnchorTop)
    gameMapPanel:addAnchor(AnchorTop, 'gameTopBar', AnchorBottom)
    gameMapPanel:setKeepAspectRatio(true)
    gameMapPanel:setLimitVisibleRange(false)
    gameMapPanel:setZoom(11)
    gameMapPanel:setOn(false) -- frame

    modules.client_topmenu.getTopMenu():setImageColor('white')
  
    if modules.game_console then
      modules.game_console.switchMode(false)
    end
  else
    g_game.changeMapAwareRange(31, 21)
    gameMapPanel:fill('parent')
    gameMapPanel:setKeepAspectRatio(false)
    gameMapPanel:setLimitVisibleRange(false)
    gameMapPanel:setOn(true)
    if g_app.isMobile() then
      gameMapPanel:setZoom(11)
    else
      gameMapPanel:setZoom(15)
    end
               
    modules.client_topmenu.getTopMenu():setImageColor('#ffffff66')  
    if g_app.isMobile() then
      gameMapPanel:setMarginTop(-32)   
    end
    if modules.game_console then
      modules.game_console.switchMode(true)
    end
  end
--  if modules.game_actionbar then
--    modules.game_actionbar.switchMode(not classic)    
--  end
  
  if g_settings.getBoolean("cacheMap") then
    g_game.enableFeature(GameBiggerMapCache)
  end
  
  updateSize()
end

function limitZoom()
  limitedZoom = true
end

function updateSize()
  if touchBrowser then
    local width, height = gameMapPanel:getWidth(), gameMapPanel:getHeight()
    if width > 0 and height > 0 then
      local zoom = math.max(5, math.min(15, math.floor(height / 30), math.floor(19 * height / width)))
      if gameMapPanel:getZoom() ~= zoom then gameMapPanel:setZoom(zoom) end
    end
    return
  end
  if g_app.isMobile() then return end

  local classic = g_settings.getBoolean("classicView")
  local height = gameMapPanel:getHeight()
  local width = gameMapPanel:getWidth()
     
  if not classic then
    local rheight = gameRootPanel:getHeight()
    local rwidth = gameRootPanel:getWidth()

    local dimenstion = gameMapPanel:getVisibleDimension()  
    local zoom = gameMapPanel:getZoom()  
    local awareRange = g_map.getAwareRange()
    local dheight = dimenstion.height
    local dwidth = dimenstion.width
    local tileSize = rheight / dheight
    local maxWidth = tileSize * (awareRange.width + 1)
    if g_game.getFeature(GameChangeMapAwareRange) and g_game.getFeature(GameNewWalking) then
      maxWidth = tileSize * (awareRange.width - 1)
    end
    gameMapPanel:setMarginTop(-tileSize)
    if modules.game_stats then
      modules.game_stats.ui:setMarginTop(tileSize)
    end
    if g_settings.getBoolean("cacheMap") then
      gameMapPanel:setMarginLeft(0)
      gameMapPanel:setMarginRight(0)    
    else
      local margin = math.max(0, math.floor((rwidth - maxWidth) / 2))
      gameMapPanel:setMarginLeft(margin)
      gameMapPanel:setMarginRight(margin)
    end
      
  else
    if modules.game_stats then
      modules.game_stats.ui:setMarginTop(0)
    end  
  end
  
    --[[
  local maxWidth = math.floor(height * 2)
  local extraMargin = 0
  if width >= maxWidth then
    extraMargin = math.ceil((width - maxWidth) / 2)
  end
  local bottomMaxWidth = 1200  -- something broken, it's not pixels
  local bottomMargin = 0
  if width > bottomMaxWidth then
    bottomMargin = math.ceil((width - bottomMaxWidth) / 2)
  end
  gameMapPanel:setMarginLeft(extraMargin)
  gameMapPanel:setMarginRight(extraMargin) ]]
end

function selectLeftAction(id, allowDoubleClick)
  local widget = gameLeftActions:getChildById(id)
  if widget.image:isChecked() then
    local doubleClick = allowDoubleClick and widget.doubleClickAction and widget.lastClicked + 200 > g_clock.millis()
    resetLeftActions()
    if doubleClick then widget.doubleClickAction() end
    return
  end
  resetLeftActions()
  widget.image:setChecked(true)
  widget.lastClicked = g_clock.millis()
  if touchBrowser then syncTouchControls() end
end

function setupLeftActions()
  if not g_app.isMobile() and not touchBrowser then return end
  for _, widget in ipairs(gameLeftActions:getChildren()) do
    widget.image:setChecked(false)
    widget.lastClicked = 0
    widget.onClick = function()
      selectLeftAction(widget:getId(), true)
    end
  end
  if gameLeftActions.use then
    gameLeftActions.use.doubleClickAction = function()
      local player = g_game.getLocalPlayer()
      local dir = player:getDirection()
      local usePos = player:getPrewalkingPosition(true)
      if dir == North then
        usePos.y = usePos.y - 1
      elseif dir == East then
        usePos.x = usePos.x + 1
      elseif dir == South then
        usePos.y = usePos.y + 1
      elseif dir == West then
        usePos.x = usePos.x - 1
      end
      local tile = g_map.getTile(usePos)
      if not tile then return end
      local thing = tile:getTopUseThing()
      if thing then
        g_game.use(thing)
      end
    end
  end
  if gameLeftActions.attack then
    gameLeftActions.attack.doubleClickAction = function()
      local battlePanel = modules.game_battle.battlePanel
      local attackedCreature = g_game.getAttackingCreature()
      local child = battlePanel:getFirstChild()
      if child and (not child.creature or not child:isOn()) then
        child = nil
      end
      if child then
        g_game.attack(child.creature)
      else
        g_game.attack(nil)
      end
    end
  end
  if gameLeftActions.follow then
    gameLeftActions.follow.doubleClickAction = function()
      local battlePanel = modules.game_battle.battlePanel
      local attackedCreature = g_game.getAttackingCreature()
      local child = battlePanel:getFirstChild()
      if child and (not child.creature or not child:isOn()) then
        child = nil
      end
      if child then
        g_game.follow(child.creature)
      else
        g_game.follow(nil)
      end
    end
  end
  if gameLeftActions.look then
    gameLeftActions.look.doubleClickAction = function()
      local battlePanel = modules.game_battle.battlePanel
      local attackedCreature = g_game.getAttackingCreature()
      local child = battlePanel:getFirstChild()
      if child and (not child.creature or child:isHidden()) then
        child = nil
      end
      if child then
        g_game.look(child.creature)
      end
    end
  end  
  if not gameLeftActions.chat then return end
  gameLeftActions.chat.onClick = function()
    if gameBottomPanel:getHeight() <= 5 then
      gameBottomPanel:setHeight(90)
    else
      gameBottomPanel:setHeight(0)    
    end
  end
end

function resetLeftActions()
  for _, widget in ipairs(gameLeftActions:getChildren()) do
    widget.image:setChecked(false)
    widget.lastClicked = 0
  end
  if touchBrowser then syncTouchControls() end
end

function getLeftAction()
  for _, widget in ipairs(gameLeftActions:getChildren()) do
    if widget.image:isChecked() then
      return widget:getId()
    end
  end
  return ""
end

function isChatVisible()
  return gameBottomPanel:getHeight() >= 5
end
