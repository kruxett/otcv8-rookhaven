local actionBars = {}
local settings = {}
local localSettings = {}
local accountBars = {}
local settingsFile = ""
local cachedSettings = nil
local window = nil
local mouseGrabberWidget = nil
local abilityEditor, availableSpells, abilityInput
local SPELL_OPCODE = 131

local function phoneAbilities()
  return BROWSER_CLIENT and g_window.isTouchBrowser()
end

local spellbookButton, discovery, spellEntries, pickerRefresh
local lastCatalogRequest = nil
local CATALOG_OPCODE = 109

local function spellAtlas()
  return RookhavenSpellAtlas and RookhavenSpellAtlas.enabled() and RookhavenSpellAtlas or nil
end

local function requestCatalog()
  if not spellAtlas() or not g_game.isOnline() then return end
  local client=g_game.getProtocolGame()
  if not client then return end
  local now=g_clock.millis()
  if lastCatalogRequest and now-lastCatalogRequest<2000 then return end
  lastCatalogRequest=now
  client:sendExtendedOpcode(CATALOG_OPCODE,'sc|2|list')
end

local function receiveCatalog(protocol, opcode, buffer)
  local atlas=spellAtlas()
  if not pickerRefresh or not atlas or type(buffer)~='string' or #buffer>8192 then return end
  local ok, response=pcall(json.decode,buffer)
  if not ok then return end
  local proven, entries=atlas.readDiscovery(response)
  if proven then
    discovery, spellEntries=proven, entries
    if pickerRefresh then pickerRefresh() end
  end
end

local function cancelActionDrag()
  if cachedSettings then
    local widget = cachedSettings.widget
    if widget and not widget:isDestroyed() then
      widget.item:setBorderColor('#00000000')
    end
    cachedSettings = nil
    g_mouse.popCursor('target')
  end
  if mouseGrabberWidget then mouseGrabberWidget:ungrabMouse() end
end

local TYPE = {
  BLANK = 0,
  TEXT = 1,
  SPELL = 2,
  ITEM = 3
}

local ACTION = {
  BLANK = 0,
  EQUIP = 1,
  USE = 2,
  USE_SELF = 3,
  USE_TARGET = 4,
  USE_CROSS = 5
}

-- servers may have different id's, change if not working properly (only for protocols 910+)
local function translateVocation(id) 
  if id == 1 or id == 11 then
    return 8 -- ek
  elseif id == 2 or id == 12 then
    return 7 -- rp
  elseif id == 3 or id == 13 then
    return 5 -- ms
  elseif id == 4 or id == 14 then
    return 6 -- ed
  end
end

local function getSpellFilterVocations(id)
  local vocations = {}
  if id then
    table.insert(vocations, id)
  end

  local translated = translateVocation(id)
  if translated and not table.find(vocations, translated) then
    table.insert(vocations, translated)
  end

  return vocations
end

local function isSpell(text) -- returns bool or table (spelldata, param text)
  text = text:lower():trim()

  for spellName, spellData in pairs(SpellInfo['Default']) do
    local words = spellData.words
    local param = spellData.parameter
    local data = spellData
    data.spellName = spellName

    if not param then
      if words == text then
        return {data=data}
      end
    else
      if text:find(words) then
        text = text:gsub(words, ""):trim()
        text = text:gsub('"', "")
        text = text:gsub("'", "")
        return {data=data, param=text}
      end
    end
  end

  return false
end

function init()
  ProtocolGame.registerExtendedOpcode(CATALOG_OPCODE, receiveCatalog)
  connect(g_game, {
    onGameStart = online,
    onGameEnd = offline,
    onSpellGroupCooldown = onSpellGroupCooldown,
    onSpellCooldown = onSpellCooldown
  })

  if phoneAbilities() then
    ProtocolGame.registerExtendedOpcode(SPELL_OPCODE, receiveTouchSpells)
    connect(Container, {onOpen=refreshTouchAbilityItems})
  end
  if g_game.isOnline() then
    online()
  end

  -- taken from game_hotkeys
  mouseGrabberWidget = g_ui.createWidget('UIWidget')
  mouseGrabberWidget:setVisible(false)
  mouseGrabberWidget:setFocusable(false)
  mouseGrabberWidget.onMouseRelease = onDropActionButton
end

function terminate()
  if phoneAbilities() then
    ProtocolGame.unregisterExtendedOpcode(SPELL_OPCODE)
    disconnect(Container, {onOpen=refreshTouchAbilityItems})
  end
  ProtocolGame.unregisterExtendedOpcode(CATALOG_OPCODE)
  if spellbookButton then spellbookButton:destroy(); spellbookButton=nil end
  disconnect(g_game, {
    onGameStart = online,
    onGameEnd = offline,
    onSpellGroupCooldown = onSpellGroupCooldown,
    onSpellCooldown = onSpellCooldown
  })
  if #actionBars > 0 then offline() else cancelActionDrag() end
  if mouseGrabberWidget then
    mouseGrabberWidget:destroy()
    mouseGrabberWidget = nil
  end
end

function createActionBars()
  local bottomPanel = modules.game_interface.getBottomActionPanel()
  local leftPanel = modules.game_interface.getLeftActionPanel()
  local rightPanel = modules.game_interface.getRightActionPanel()

  -- 1-3: bottom
  -- 4-6: left
  -- 7-9: right
  for i=1,9 do
    local parent
    local index
    local layout

    if i <= 3 then
      parent = bottomPanel
      index = i
      layout = 'actionbar'
    elseif i <= 6 then
      parent = leftPanel
      index = i - 3
      layout = 'sideactionbar'
    else
      parent = rightPanel
      index = i - 6
      layout = 'sideactionbar'
    end

    actionBars[i] = g_ui.loadUI(layout, parent)
    actionBars[i]:setId("actionbar."..i)
    actionBars[i].n = i
    parent:moveChildToIndex(actionBars[i], index)
  end
end

function getAccountBar(index)
  local slots = {}
  for slot = 1, 50 do
    local entry = settings[index..'.'..slot]
    if entry and next(entry) then
      local spell = entry.spellData
      slots[tostring(slot)] = {
        hotkey=entry.hotkey, type=entry.type, itemId=entry.itemId, action=entry.action,
        sayText=entry.sayText, autoSay=entry.autoSay,
        spell=spell and {name=spell.name,param=type(spell.param)=='string' and spell.param or nil}
      }
    end
  end
  return slots
end

local function accountSlot(entry)
  if not entry then return nil end
  local hotkey = entry.hotkey
  if hotkey and retranslateKeyComboDesc(hotkey) ~= hotkey then hotkey = nil end
  local slot = {
    hotkey=hotkey, type=entry.type, itemId=entry.itemId, action=entry.action,
    sayText=entry.sayText, autoSay=entry.autoSay
  }
  if slot.type == TYPE.SPELL then
    local name = entry.spell and entry.spell.name
    local atlas = spellAtlas()
    local known = atlas and name and atlas.byName(name)
    if known then
      slot.spellData = atlas.bind(known, entry.spell.param or '')
      return slot
    end
    local spell = name and modules.gamelib.SpellInfo.Default[name]
    if not spell or not SpellIcons[spell.icon] then return {hotkey=hotkey} end
    local groups = {}
    for group in pairs(spell.group) do groups[#groups + 1] = group end
    slot.spellData = {
      words=spell.words, cd=spell.exhaustion/1000, mana=spell.mana,
      source=SpelllistSettings.Default.iconFile,
      clip=Spells.getImageClip(SpellIcons[spell.icon][1], 'Default'),
      name=name,param=entry.spell.param,group=groups,id=spell.id
    }
  end
  return slot
end

function applyAccountBar(index, slots)
  accountBars[index] = true
  local bar = actionBars[index]
  for slot = 1, 50 do settings[index..'.'..slot] = accountSlot(slots[tostring(slot)]) end
  if not bar then return end
  local root = modules.game_interface.getRootPanel()
  for _, widget in ipairs(bar.tabBar:getChildren()) do
    if widget.callback and widget.hotkey and #widget.hotkey > 0 then
      g_keyboard.unbindKeyPress(widget.hotkey, widget.callback, root)
    end
    setupButton(widget)
  end
end

local function commitAccountBar(widget, other)
  local sync = modules.game_client_settings
  if not sync then return end
  local index = tonumber(widget:getId():match('^(%d+)%.'))
  if index then
    save()
    local second = other and tonumber(other:getId():match('^(%d+)%.'))
    if second and second ~= index then
      sync.commit('bar'..index, {slots=getAccountBar(index)}, 'bar'..second, {slots=getAccountBar(second)})
    else
      sync.commit('bar'..index, {slots=getAccountBar(index)})
    end
  end
end

function offline()
  availableSpells, abilityInput = nil, nil
  if abilityEditor then abilityEditor:destroy(); abilityEditor = nil end
  discovery, spellEntries, lastCatalogRequest, pickerRefresh = nil, nil, nil, nil
  if spellbookButton then spellbookButton:hide() end
  -- save settings to json
  save()

  -- destroy windows
  destroyAssignWindows()
  -- The grabber belongs to the module, not one game session. Cancel the drag
  -- before destroying its source buttons, and keep it valid for the next login.
  cancelActionDrag()

  -- remove binds
  for index, actionbar in ipairs(actionBars) do
    if actionbar.tabBar then
      for i, actionButton in ipairs(actionbar.tabBar:getChildren()) do
        if actionButton.cooldownEvent then
          removeEvent(actionButton.cooldownEvent)
          actionButton.cooldownEvent = nil
        end
        local callback = actionButton.callback
        local hotkey = actionButton.hotkey and actionButton.hotkey:len() > 0 and actionButton.hotkey or false

        if callback and hotkey then
          local gameRootPanel = modules.game_interface.getRootPanel()
          g_keyboard.unbindKeyPress(hotkey, callback, gameRootPanel)
        end
      end
    end
  end

  -- destroy actionbars
  for i, panel in ipairs(actionBars) do
    panel:destroy()
  end
  actionBars = {}
  accountBars = {}
end

function online()
  settingsFile = modules.client_profiles.getSettingsFilePath("actionbar_v2.json")
  -- load settings
  load()

  -- create actionbars
  createActionBars()

  -- show & setup actionbars
  show()

  destroyAssignWindows()
  if spellAtlas() and not spellbookButton then
    spellbookButton=modules.client_topmenu.addRightGameButton('rookhavenSpellbook', 'Spellbook - browse and bind spells',
      '/images/topbuttons/spelllist', function() assignSpell(nil) end, false, 8)
  end
  if spellbookButton then spellbookButton:setVisible(not not spellAtlas()) end
end

function show()
  for i=1,#actionBars do
    local actionbar = actionBars[i]
    local enabled = phoneAbilities() and i == 1 or
      (not phoneAbilities() and g_settings.getBoolean("actionbar"..i, false))

    actionbar:setOn(enabled)
    setupActionBar(i)
  end
end

function refresh()
  -- first save
  save()

  -- recheck file
  settingsFile = modules.client_profiles.getSettingsFilePath("actionbar_v2.json")

  -- load settings
  load()

  -- setup actionbars
  show()

  destroyAssignWindows()
end

function translateHotkeyDesc(text)
  -- formatting similar to cip Tibia 12
  if not text then 
    return ""
  end

  local values = {
    {"Shift", "S"},
    {"Ctrl", "C"},
    {"+", ""},
    {"PageUp", "PgUp"},
    {"PageDown", "PgDown"},
    {"Enter", "Return"},
    {"Insert", "Ins"},
    {"Delete", "Del"},
    {"Escape", "Esc"}
  }

  for i, v in pairs(values) do
    text = text:gsub(v[1], v[2])
  end

  if text:len() > 6 then
    text = text:sub(text:len()-3,text:len())
    text = "..."..text
  end

  return text
end

function destroyAssignWindows()
  local windows = {
    'assignItemWindow',
    'assignSpellWindow',
    'assignTextWindow',
    'assignHotkeyWindow'
  }

  local rootWidget = g_ui.getRootWidget()
  for i, id in ipairs(windows) do
    local widget = rootWidget[id]

    if widget then
      widget:destroy()
    end
  end
end

function changeLockState(widget)
  local actionbar = widget:getParent():getParent()

  widget:setOn(not widget:isOn())
  widget.image:setOn(widget:isOn())
  actionbar.locked = not widget:isOn()

  settings[actionbar:getId()] = not widget:isOn() or nil
end

function moveActionButtons(widget)
  local dir = widget:getId()
  local actionBar = widget:getParent():getParent()
  local scroll = actionBar.actionScroll
  local buttons = {actionBar.prevPanel.prev, actionBar.prevPanel.first, actionBar.nextPanel.next, actionBar.nextPanel.last}

  if dir == "next" then
    scroll:increment(37)
  elseif dir == "last" then
    scroll:setValue(scroll:getMaximum())
  elseif dir == "prev" then
    scroll:decrement(37)
  else
    scroll:setValue(scroll:getMinimum())
  end

  local prevEnabled = scroll:getValue() > 0
  local nextEnabled = scroll:getValue() < scroll:getMaximum()
  
  buttons[1]:setOn(prevEnabled)
  buttons[2]:setOn(prevEnabled)
  buttons[3]:setOn(nextEnabled)
  buttons[4]:setOn(nextEnabled)
  buttons[1].image:setOn(prevEnabled)
  buttons[2].image:setOn(prevEnabled)
  buttons[3].image:setOn(nextEnabled)
  buttons[4].image:setOn(nextEnabled)
end

function onDropActionButton(self, mousePosition, mouseButton)
  if not g_ui.isMouseGrabbed() then return end
  if not cachedSettings then self:ungrabMouse(); return end

  local clickedWidget = modules.game_interface.getRootPanel():recursiveGetChildByPos(mousePosition, false)
  if clickedWidget and clickedWidget:getParent() and clickedWidget:getParent():getStyleName():find('ActionButton') then
    if cachedSettings then
      clickedWidget = clickedWidget:getParent()
      if clickedWidget ~= cachedSettings.widget then
        local clickedHotkey = clickedWidget.hotkey
        local cachedHotkey = cachedSettings.widget.hotkey

        settings[cachedSettings.id] = settings[clickedWidget:getId()]
        settings[clickedWidget:getId()] = cachedSettings.data
        
        local clickedTill = clickedWidget.cooldownTill or 0
        local clickedStart = clickedWidget.cooldownStart or 0
        local cachedTill = cachedSettings.widget.cooldownTill or 0
        local cachedStart = cachedSettings.widget.cooldownStart or 0

        cachedSettings.widget.cooldownTill = clickedTill
        cachedSettings.widget.cooldownStart = clickedStart
        clickedWidget.cooldownTill = cachedTill
        clickedWidget.cooldownStart = cachedStart

        -- hotkeys remain unchanged
        settings[cachedSettings.id] = settings[cachedSettings.id] or {}
        settings[cachedSettings.id].hotkey = cachedHotkey
        settings[clickedWidget:getId()] = settings[clickedWidget:getId()] or {}
        settings[clickedWidget:getId()].hotkey = clickedHotkey

        updateCooldown(clickedWidget)
        updateCooldown(cachedSettings.widget)
        setupButton(cachedSettings.widget)
        setupButton(clickedWidget)
        commitAccountBar(cachedSettings.widget, clickedWidget)
      end
    end
  end

  cancelActionDrag()
end

function setupActionBar(n)
  local actionbar = actionBars[n]
  local visible = actionbar:isVisible()
  locked = settings[actionbar:getId()]
  actionbar.tabBar.onMouseWheel = nil -- disable scroll wheel
  local compact = phoneAbilities() and n == 1
  if compact then
    actionbar:setHeight(48)
    actionbar:setMarginTop(0)
    actionbar.prevPanel:hide()
    actionbar.nextPanel:hide()
    actionbar.tabBar:setMarginLeft(0)
    actionbar.tabBar:setMarginRight(0)
    actionbar.tabBar:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    actionbar.tabBar:addAnchor(AnchorRight, 'parent', AnchorRight)
  end

  actionbar.locked = locked
  actionbar.nextPanel.lock:setOn(not locked)
  actionbar.nextPanel.lock.image:setOn(not locked)

  if not visible then
    return actionbar.tabBar:destroyChildren() -- will hopefully lower stress
  else
    actionbar.tabBar:destroyChildren()
    for i=1,(compact and 4 or 50) do
      local layout = n < 4 and 'ActionButton' or 'SideActionButton'
      local widget = g_ui.createWidget(layout, actionbar.tabBar)
      widget:setId(actionbar.n.."."..i)
      if compact then
        widget:setWidth(46)
        widget:setMarginLeft(i == 1 and 0 or 4)
      end
      setupButton(widget)
    end
  end
end

function setupButton(widget)
  local id = widget:getId()
  local config = settings[id]
  local actionbar = widget:getParent():getParent()

  -- disable count
  widget.item:setShowCount(false)

  -- remove callback to avoid recurrency
  widget.item.onItemChange = nil

  -- clear settings
  widget.type = TYPE.BLANK
  widget.text:setText("")
  widget.parameterText:setText("")
  if widget.item:getItemId() ~= 0 then
    widget.item:setItemId(0)
  end
  widget.item:setOn(false)
  widget.autoSay = nil
  widget.action = ACTION.BLANK
  widget.spellData = nil
  widget.item:setItemVisible(true)
  widget.text:setImageSource('')
  widget.hotkey = config and config.hotkey or ""
  widget.callback = nil

  -- add new settings
  if config and config.type then
    widget.item:setOn(true)
    widget.type = config.type
    widget.text:setText(config.sayText or "")
    if widget.item:getItemId() ~= (config.itemId and config.itemId > 100 and config.itemId or 0) then
      widget.item:setItem(Item.create(config.itemId, 50))
    end
    widget.sayText = config.sayText
    widget.autoSay = config.autoSay
    widget.action = config.action
    widget.spellData = config.spellData
    if config.type ~= 0 and config.type ~= 3 then
      widget.item:setItemVisible(false)
    end
  end

  -- callback
  setupAction(widget)

  --hotkey
  if phoneAbilities() then
    widget.hotkeyLabel:setText(id:match('%.(%d+)$') or '')
    if widget.type == TYPE.BLANK then
      widget.text:setText('+')
    end
  else
    widget.hotkeyLabel:setText(translateHotkeyDesc(widget.hotkey))
  end
  
  local atlas=spellAtlas()
  local mapped=atlas and (widget.spellData and atlas.byName(widget.spellData.name)
    or widget.type==TYPE.TEXT and atlas.forText(widget.sayText))
  widget.displaySpell=mapped or widget.spellData
  if widget.displaySpell then
    if widget.displaySpell.source then
      widget.text:setText('')
      widget.text:setImageSource(widget.displaySpell.source)
      if widget.displaySpell.clip then widget.text:setImageClip(widget.displaySpell.clip) end
    else
      widget.text:setImageSource('')
      widget.text:setText(widget.displaySpell.name)
    end

    --param
    local param = widget.spellData and widget.spellData.param
    if param and param:len() > 6 then
      param = param:sub(1,5) .. "..."
    end
    widget.parameterText:setText(param or "")
  else
    widget.text:setImageSource('')
  end

  widget.item.onDragEnter = function(self)
    if g_ui.isMouseGrabbed() or actionbar.locked then return end
    mouseGrabberWidget:grabMouse()
    g_mouse.pushCursor('target')

    self:setBorderColor('#FFFFFF')
    cachedSettings = {id=widget:getId(), data=settings[widget:getId()], widget=widget}
  end

  -- popupmenu & execute action
  widget.onMouseRelease = function(widget, mousePos, mouseButton)
    if mouseButton == MouseRightButton then 

      local menu = g_ui.createWidget('PopupMenu')
      menu:setGameMenu(true)
      menu:addOption(widget.item:getItemId() > 100 and tr('Edit Object') or tr('Assign Object'), function() assignItem(widget) end)
      if spellAtlas() then
        menu:addOption(widget.type==TYPE.SPELL and tr('Change Spell') or tr('Assign Spell'), function() assignSpell(widget) end)
      end
      menu:addOption(widget.type==TYPE.TEXT and tr('Edit Text') or tr('Assign Text'), function() assignText(widget) end)
      menu:addOption(widget.hotkey and #widget.hotkey>0 and tr('Edit Hotkey') or tr('Assign Hotkey'), function() assignHotkey(widget) end)

      if widget.type > 0 then
        menu:addSeparator()
        menu:addOption(tr('Clear Action'), function() resetSlot(widget) end)
      end
      menu:display(mousePos)
    elseif mouseButton == MouseLeftButton and widget.callback then 
      widget.callback()
    end
  end

  widget.item.onItemChange = function(widget)
    widget:setOn(true)
    assignItem(widget:getParent())
  end

  -- tooltip
  local itemAction
  if widget.type == TYPE.ITEM then
    if widget.action == ACTION.EQUIP then
      itemAction = "Equip/Unequip this object"
    elseif widget.action == ACTION.USE then
      itemAction = "Use this object"
    elseif widget.action == ACTION.USE_SELF then
      itemAction = "Use this object on Yourself"
    elseif widget.action == ACTION.USE_TARGET then
      itemAction = "Use this object on Attack Target"
    elseif widget.action == ACTION.USE_CROSS then
      itemAction = "Use this object with Crosshair"
    end
  end

  local actionDesc
  local spellData = widget.spellData
  if widget.type == TYPE.BLANK then
    actionDesc = "None"
  elseif widget.type == TYPE.TEXT then
    actionDesc = (widget.displaySpell and (widget.displaySpell.name..'\n') or '') .. 'Say: "'..(widget.sayText or '')..'"\n'
    actionDesc = actionDesc.. "Auto sent:  " .. (widget.autoSay and "Yes" or "No")
  elseif widget.type == TYPE.SPELL then
    local paramText 
    if spellData.param and spellData.param:len() > 0 then
      paramText = ' "'.. spellData.param ..'"' 
    else 
      paramText = ""
    end
    actionDesc = "Cast " .. spellData.name .."\n"
    actionDesc = actionDesc.. "Formula:  ".. spellData.words .. paramText.."\n"
    if spellData.cd then actionDesc = actionDesc.. "Cooldown:  "..spellData.cd.."s\n" end
    if spellData.mana then actionDesc = actionDesc.. "Mana:  "..spellData.mana end
  elseif widget.type == TYPE.ITEM then
    actionDesc = itemAction
  end

  local hotkeyDesc = widget.hotkey and widget.hotkey:len() > 0 and widget.hotkey or "None"
  local tooltip = "Action Button "..id
  tooltip = tooltip.."\n\n\tAction:  ".. actionDesc
  tooltip = tooltip.."\nHotkeys:  ".. hotkeyDesc

  widget.item:setTooltip(tooltip)
end

function resetSlot(widget)
  local hotkey = settings[widget:getId()] and settings[widget:getId()].hotkey or nil
  if hotkey and hotkey:len() > 0 and widget.callback then
    local gameRootPanel = modules.game_interface.getRootPanel()
    g_keyboard.unbindKeyPress(widget.hotkey, widget.callback, gameRootPanel)
  end
  
  if hotkey then
    settings[widget:getId()] = {hotkey=hotkey}
  else
    settings[widget:getId()] = nil
  end

  setupButton(widget)
  if phoneAbilities() then save() end
  commitAccountBar(widget)
end

function assignItem(widget)
  destroyAssignWindows()
  local radio = UIRadioGroup.create()
  local item = widget.item:getItem()
  local id = widget.item:getItemId()

  -- check if item wasn't cleared
  if id == 0 and widget.item:isOn() then
    return resetSlot(widget) 
  end

  -- create window
  window = g_ui.loadUI('object', g_ui.getRootWidget())
  window:show()
  window:raise()
  window:focus()

  -- basics
  window:setText("Assign Object to Action Button "..widget:getId())
  window:setId("assignItemWindow")

  -- select item
  window.select.onClick = function()
    modules.game_itemselector.show(widget.item)
  end

  -- checks
  window.item:setShowCount(false)
  window.item.onItemChange = function(widget)
    local item = window.item:getItem()

    if item then
      for i, child in ipairs(window.checks:getChildren()) do
        -- add to radio grouo
        radio:addWidget(child)

        -- enabled
        if item:getId() < 100 then
          child:setEnabled(false)
        elseif i < 4 then
          local check = item:isMultiUse()
          child:setEnabled(check)
          if check then
            radio:selectWidget(child)
          end
        elseif g_game.getClientVersion() >= 910 then
          if i == 4 then
  --           local check = item:getClothSlot() > 0
            local check = true -- unfortunately two handed weapons returns cloth 0, so we have to disable this check
            child:setEnabled(check)
            if check then
              radio:selectWidget(child)
            end
          else
            child:setEnabled(true)
            radio:selectWidget(child)
          end
        else
          child:setVisible(false)
        end
      end
    end

    -- validation
    window.buttonOk:setEnabled(item and item:getId() > 100)
    window.buttonApply:setEnabled(item and item:getId() > 100)
  end

  window.item:setItemId(id)

  -- select current action, if exists
  local actionType = widget.action or 0
  if actionType > ACTION.BLANK then
    local id
    if actionType == ACTION.USE_SELF then
      id = "useSelf"
    elseif actionType == ACTION.USE_TARGET then
      id = "useTarget"
    elseif actionType == ACTION.USE_CROSS then
      id = "useCross"
    elseif actionType == ACTION.EQUIP then
      id = "equip"
    elseif actionType == ACTION.USE then
      id = "use"
    end

    for i, child in ipairs(radio.widgets) do
      local childId = child:getId()
      if childId == id then
        radio:selectWidget(child)
        break
      end
    end
  end

  -- functions
  local okFunc = function(destroy)
    local hotkey = settings[widget:getId()] and settings[widget:getId()].hotkey
    if hotkey and hotkey:len() > 0 and widget.callback then
      local gameRootPanel = modules.game_interface.getRootPanel()
      g_keyboard.unbindKeyPress(widget.hotkey, widget.callback, gameRootPanel)
    end

    settings[widget:getId()] = {hotkey=hotkey}
    settings[widget:getId()].itemId = window.item:getItemId()
    settings[widget:getId()].type = TYPE.ITEM

    local selected = radio:getSelectedWidget():getId()
    if selected == "useSelf" then
      settings[widget:getId()].action = ACTION.USE_SELF
    elseif selected == "useTarget" then
      settings[widget:getId()].action = ACTION.USE_TARGET
    elseif selected == "useCross" then
      settings[widget:getId()].action = ACTION.USE_CROSS
    elseif selected == "equip" then
      settings[widget:getId()].action = ACTION.EQUIP
    else
      settings[widget:getId()].action = ACTION.USE
    end

    if destroy then
      window:destroy()
      radio:destroy()
    end
    setupButton(widget)
    if phoneAbilities() then save() end
    commitAccountBar(widget)
  end

  local cancelFunc = function()
    setupButton(widget)
    window:destroy()
    radio:destroy()
  end

  -- callbacks
  window.buttonOk.onClick = function() okFunc(true) end
  window.onEnter = function() okFunc(true) end
  window.buttonApply.onClick = function() okFunc(false) end
  window.buttonClose.onClick = cancelFunc
  window.onEscape = cancelFunc

  local actionbar = widget:getParent():getParent()
  if actionbar.locked then
    cancelFunc()
  end
end

function assignText(widget)
  destroyAssignWindows()

  -- create window
  window = g_ui.loadUI('text', g_ui.getRootWidget())
  window:show()
  window:raise()
  window:focus()

  window.text.onTextChange = function(self, text)
    window.buttonOk:setEnabled(text:len() > 0)
    window.buttonApply:setEnabled(text:len() > 0)
  end

  -- copy settings from current widget
  window.text:setText(widget.type==TYPE.TEXT and (widget.sayText or '') or '')
  if widget.type > 0 then
    window.checkPanel.tick:setChecked(widget.autoSay)
  end

  -- functions
  local okFunc = function(destroy) 
    local autoSay = window.checkPanel.tick:isChecked()
    local text = window.text:getText()

    local hotkey = settings[widget:getId()] and settings[widget:getId()].hotkey
    if hotkey and hotkey:len() > 0 and widget.callback then
      local gameRootPanel = modules.game_interface.getRootPanel()
      g_keyboard.unbindKeyPress(hotkey, widget.callback, gameRootPanel)
    end

    settings[widget:getId()] = {hotkey=hotkey}

    settings[widget:getId()].sayText = text
    settings[widget:getId()].type = TYPE.TEXT
    settings[widget:getId()].autoSay = autoSay
  
    if destroy then
      window:destroy()
    end
    setupButton(widget)
    if phoneAbilities() then save() end
    commitAccountBar(widget)
  end
  local cancelFunc = function()
    window:destroy()
    setupButton(widget)
  end

  -- buttons
  window.buttonOk.onClick = function() okFunc(true) end
  window.buttonApply.onClick = function() okFunc(false) end
  window.buttonClose.onClick = cancelFunc
  window.onEscape = cancelFunc
  window.onEnter = function() okFunc(true) end

  local actionbar = widget:getParent():getParent()
  if actionbar.locked then
    cancelFunc()
  end
end

function assignSpell(slot)
  local atlas=spellAtlas()
  if not atlas or not g_game.isOnline() then return end
  if slot and slot:getParent():getParent().locked then return end
  destroyAssignWindows()
  local picker = g_ui.loadUI('spell', g_ui.getRootWidget())
  window=picker
  picker:setText(slot and tr('Assign Spell') or tr('Spellbook'))
  picker:show()
  picker:raise()
  local radio
  local sections, shownEntries={}
  local initialSelection=slot and slot.displaySpell and slot.displaySpell.name
  local expired=false
  discovery, spellEntries=nil, nil
  picker.typeFilter:addOption(tr('All types'), 'all')
  for _, category in ipairs(atlas.getTypes()) do
    picker.typeFilter:addOption(tr(category.label), category.id)
  end
  picker.buttonClose:setText(slot and tr('Cancel') or tr('Close'))
  picker.buttonOk:setVisible(slot~=nil)
  picker.buttonOk:setText(tr('Assign'))
  picker.paramLabel:setVisible(slot~=nil)
  picker.paramText:setVisible(slot~=nil)
  picker.checkPanel.tick:setChecked(slot~=nil)
  local function showSelected(row)
    local e=row and row.entry
    picker.preview:setText(e and row:getText() or not discovery and (expired and tr('Spell list unavailable') or tr('Loading spells...')) or tr('No matching spells'))
    picker.preview.image:setImageSource(e and e.source or '')
    if e and e.clip then picker.preview.image:setImageClip(e.clip) end
    picker.paramLabel:setOn(e and e.parameter or false)
    picker.paramText:setEnabled(slot~=nil and e~=nil and e.parameter)
    picker.buttonOk:setEnabled(slot~=nil and e~=nil)
    if row then picker.spellList:ensureChildVisible(row) end
  end
  local function rebuildRows()
    if radio then
      local selected=radio:getSelectedWidget()
      if selected then initialSelection=selected.entry.name end
      radio:destroy()
    end
    radio=UIRadioGroup.create()
    radio.onSelectionChange=function(_,row) showSelected(row) end
    picker.spellList:destroyChildren()
    sections={}
    shownEntries=spellEntries
    if not spellEntries then return end
    local sectionByType={}
    for _, category in ipairs(atlas.getTypes()) do
      local section={category=category, entries={}, rows={}}
      sectionByType[category.id]=section
      sections[#sections+1]=section
    end
    for _, e in ipairs(spellEntries) do
      local entries=sectionByType[e.spellType].entries
      entries[#entries+1]=e
    end
    for _, section in ipairs(sections) do
      section.header=g_ui.createWidget('SpellTypeHeading',picker.spellList)
      section.header:setText(tr(section.category.label))
      for _, e in ipairs(section.entries) do
        local row=g_ui.createWidget('SpellPreview',picker.spellList)
        radio:addWidget(row)
        row.entry=e
        if e.source then
          row.image:setImageSource(e.source)
          row.image:setImageClip(e.clip)
        end
        section.rows[#section.rows+1]=row
      end
    end
  end
  local function refresh()
    if picker:isDestroyed() then return end
    if not radio or shownEntries~=spellEntries then rebuildRows() end
    picker.checkPanel.tick:setEnabled(discovery~=nil and slot==nil)
    local knownOnly=slot~=nil or picker.checkPanel.tick:isChecked()
    picker.filterNote:setText(not discovery and (expired and tr('Try closing and reopening the window.') or '')
      or slot and tr('Only known spells can be assigned.')
      or tr('Right-click an action slot to assign a spell.'))
    local query=picker.search:getText():lower():trim()
    local category=picker.typeFilter:getCurrentOption().data
    local first, preferred
    local current=radio:getSelectedWidget()
    for _, section in ipairs(sections) do
      local showSection=false
      for _, row in ipairs(section.rows) do
        local e=row.entry
        local visible=not not atlas.isVisible(e,discovery,knownOnly,category,query)
        row:setVisible(visible)
        if visible then
          local label=e.words
          if not discovery[e.name] then label=label..'  ('..tr('Not learned')..')' end
          row:setText(e.name..'\n'..label)
          showSection=true
          first=first or row
          if e.name==initialSelection then preferred=row end
        end
      end
      section.header:setVisible(showSection and category=='all')
    end
    if discovery then initialSelection=nil end
    if preferred or not current or not current:isVisible() then radio:selectWidget(preferred or first) end
    showSelected(radio:getSelectedWidget())
  end
  pickerRefresh=refresh
  picker.onDestroy=function()
    if pickerRefresh==refresh then pickerRefresh=nil end
  end
  local function close()
    if not picker:isDestroyed() then picker:destroy() end
    if window==picker then window=nil end
  end
  local function apply()
    if not slot or slot:isDestroyed() then return end
    local row=radio:getSelectedWidget()
    if not row or not row:isVisible() or not discovery or not discovery[row.entry.name] then return end
    local e=row.entry
    local param=picker.paramText:getText():trim()
    if e.parameter and param~='' and (#param>30 or not param:match("^[A-Za-z][A-Za-z '%-]*$")) then
      picker.filterNote:setText(tr('Enter a player name without quotes or commands.'))
      return
    end
    local old=settings[slot:getId()]
    local key=old and old.hotkey
    if key and #key>0 and slot.callback then
      g_keyboard.unbindKeyPress(key,slot.callback,modules.game_interface.getRootPanel())
    end
    settings[slot:getId()]={hotkey=key,type=TYPE.SPELL,spellData=atlas.bind(e,param)}
    close()
    setupButton(slot)
    commitAccountBar(slot)
  end
  picker.search.onTextChange=refresh
  picker.typeFilter.onOptionChange=refresh
  picker.checkPanel.tick.onCheckChange=refresh
  picker.buttonOk.onClick=apply
  picker.buttonClose.onClick=close
  picker.onEscape=close
  picker.onEnter=apply
  refresh()
  if slot and slot.spellData and slot.spellData.param then picker.paramText:setText(slot.spellData.param) end
  picker.search:focus()
  local elapsed=lastCatalogRequest and g_clock.millis()-lastCatalogRequest or 2000
  local delay=math.max(0,2000-elapsed)
  if delay==0 then
    requestCatalog()
  else
    scheduleEvent(function() if pickerRefresh==refresh then requestCatalog() end end, delay+10)
  end
  scheduleEvent(function()
    if pickerRefresh==refresh and not discovery then
      expired=true
      refresh()
    end
  end,delay+5000)
end

function assignHotkey(widget)
  destroyAssignWindows()

  -- create window
  window = g_ui.loadUI('hotkey', g_ui.getRootWidget())
  window:show()
  window:raise()
  window:focus()

  local barN = widget:getParent():getParent().n
  local barDesc
  if barN < 4 then
    barDesc = "Bottom"
  elseif barN < 7 then
    barDesc = "Left"
  else
    barDesc = "Right"
  end

  -- things
  barDesc = barDesc.." Action Bar: Action Button "..widget:getId()
  window:setText('Edit Hotkey for "'..barDesc)
  window.desc:setText(window.desc:getText()..barDesc..'"')
  window.display:setText(widget.hotkey or "")
  
  -- hotkey
  window:grabKeyboard()
  window.onKeyDown = function(window, keyCode, keyboardModifiers)
    local keyCombo = determineKeyComboDesc(keyCode, keyboardModifiers)
    window.display:setText(keyCombo)
    return true
  end

  local okFunc = function() 
    local hotkey = window.display:getText()

    if settings[widget:getId()].hotkey and settings[widget:getId()].hotkey:len() > 0 and widget.callback then
      local gameRootPanel = modules.game_interface.getRootPanel()
      g_keyboard.unbindKeyPress(widget.hotkey, widget.callback, gameRootPanel)
    end
    settings[widget:getId()] = settings[widget:getId()] or {}
    settings[widget:getId()].hotkey = hotkey
  
    window:destroy()
    setupButton(widget)
    commitAccountBar(widget)
  end
  local clearFunc = function() 
    window.display:setText('')
    local hotkey = window.display:getText()

    if settings[widget:getId()].hotkey and settings[widget:getId()].hotkey:len() > 0 and widget.callback then
      local gameRootPanel = modules.game_interface.getRootPanel()
      g_keyboard.unbindKeyPress(widget.hotkey, widget.callback, gameRootPanel)
    end
    settings[widget:getId()] = settings[widget:getId()] or {}
    settings[widget:getId()].hotkey = hotkey
  
    window:destroy()
    setupButton(widget)
    commitAccountBar(widget)
  end
  local closeFunc = function() 
    window:destroy()
    setupButton(widget)
  end

  window.buttonOk.onClick = okFunc
  window.buttonClear.onClick = clearFunc
  window.buttonClose.onClick = closeFunc

  local actionbar = widget:getParent():getParent()
  if actionbar.locked then
    cancelFunc()
  end
end

local function closeAbilityEditor()
  if abilityEditor then
    abilityEditor:destroy()
    abilityEditor = nil
    g_window.setBrowserGameControls(true, 'ability-editor', '')
  end
end

local function renderAvailableSpells()
  if not abilityEditor or abilityEditor.selectingItem then return end
  local editor = abilityEditor
  editor.spells:destroyChildren()
  editor.assign:setEnabled(false)
  editor.parameter:hide()
  editor.selected, editor.selectedRow = nil, nil
  for _, spell in ipairs(availableSpells or {}) do
    local row = g_ui.createWidget('TouchSpellChoice', editor.spells)
    row:setText(spell.name)
    local atlas = spellAtlas()
    local art = atlas and atlas.byName(spell.name)
    if art and art.words:lower() == spell.words:lower() and art.source then
      row.spellIcon:setImageSource(art.source)
      if art.clip then row.spellIcon:setImageClip(art.clip) end
      row:setTextOffset({x=40, y=0})
    end
    row.onClick = function()
      if editor.selectedRow then editor.selectedRow:setOn(false) end
      editor.selectedRow, editor.selected = row, spell
      row:setOn(true)
      editor.assign:setEnabled(true)
      editor.parameter:setVisible(spell.parameter)
      editor.parameterValue = ''
      editor.parameter:setText('Optional player name')
    end
  end
  editor.status:setText(availableSpells and (#availableSpells > 0 and 'Choose a spell.' or 'No available spells.') or 'Loading spells...')
end

function receiveTouchSpells(protocol, _, wire)
  if protocol ~= g_game.getProtocolGame() or not abilityEditor then return end
  local ok, response = pcall(json.decode, wire)
  if not ok or type(response) ~= 'table' or response.v ~= 1 then return end
  if response.action == 'start' then
    availableSpells = {}
  elseif response.action == 'page' and availableSpells and type(response.spells) == 'table' then
    for _, spell in ipairs(response.spells) do
      if #availableSpells >= 250 then break end
      if type(spell.name) == 'string' and type(spell.words) == 'string' and
          #spell.name <= 80 and spell.words:match('^[A-Za-z ]+$') then
        availableSpells[#availableSpells + 1] = spell
      end
    end
  elseif response.action == 'end' and availableSpells then
    renderAvailableSpells()
  end
end

local function readAbilityInput(label, value, callback)
  abilityInput = callback
  g_window.setBrowserGameControls(true, 'ability-input', json.encode({label=label,value=value}))
end

function finishTouchAbilityInput(value, cancelled)
  if not abilityInput then return end
  local callback = abilityInput
  abilityInput = nil
  g_window.setBrowserGameControls(true, 'ability-input', '')
  if not cancelled then callback(value:trim()) end
end

local itemModes = {ACTION.USE_TARGET,ACTION.USE_SELF,ACTION.USE_CROSS}
local itemModeLabels = {'Use on target','Use on yourself','Tap a target'}

function refreshTouchAbilityItems()
  local editor = abilityEditor
  if not editor or not editor.selectingItem then return end
  editor.spells:destroyChildren()
  editor.assign:setEnabled(false)
  editor.parameter:hide()
  editor.selectedItem, editor.selectedRow = nil, nil
  local seen, count = {}, 0
  for _, container in pairs(g_game.getContainers()) do
    for index = 0, container:getItemsCount() - 1 do
      local item = container:getItem(index)
      local id = item and item:getId()
      if id and not seen[id] and count < 60 then
        seen[id], count = true, count + 1
        local row = g_ui.createWidget('TouchItemChoice', editor.spells)
        row.icon:setItemId(id)
        local name = item:getName()
        row:setText(name and #name > 0 and name or (item:isContainer() and 'Open container' or ('Item '..id)))
        row.onClick = function()
          if item:isContainer() then
            g_game.open(item)
            return
          end
          if editor.selectedRow then editor.selectedRow:setOn(false) end
          editor.selectedRow, editor.selectedItem = row, item
          editor.itemMode = 1
          row:setOn(true)
          editor.assign:setEnabled(true)
          editor.parameter:setVisible(item:isMultiUse())
          editor.parameter:setText(itemModeLabels[1])
        end
      end
    end
  end
  editor.status:setText(count > 0 and 'Choose an item from your bags.' or 'Open a backpack to choose an item.')
end

local function saveTouchAbility(widget, entry)
  local existing = settings[widget:getId()] or {}
  if widget.callback and widget.hotkey and #widget.hotkey > 0 then
    g_keyboard.unbindKeyPress(widget.hotkey, widget.callback, modules.game_interface.getRootPanel())
  end
  entry.hotkey = existing.hotkey
  settings[widget:getId()] = entry
  closeAbilityEditor()
  setupButton(widget)
  save()
  commitAccountBar(widget)
end

function touchAbility(index, editing)
  if not phoneAbilities() or not index or index < 1 or index > 4 or index % 1 ~= 0 then return end
  local bar = actionBars[1]
  local widget = bar and bar.tabBar:getChildByIndex(index)
  if not widget then return end
  if not editing and widget.callback then
    if not abilityEditor and (not window or window:isDestroyed()) then widget.callback() end
    return
  end
  closeAbilityEditor()
  destroyAssignWindows()
  abilityEditor = g_ui.displayUI('mobileabilities', g_ui.getRootWidget())
  abilityEditor:setText('Ability '..index)
  g_window.setBrowserGameControls(true, 'ability-editor', 'open')
  local editor = abilityEditor
  editor.onEscape = closeAbilityEditor
  editor.close.onClick = closeAbilityEditor
  editor.clear:setEnabled(widget.type ~= TYPE.BLANK)
  editor.clear.onClick = function() closeAbilityEditor(); resetSlot(widget) end
  editor.item.onClick = function()
    editor.selectingItem = true
    editor.item:setEnabled(false)
    editor.assign:setText('Assign item')
    refreshTouchAbilityItems()
    if not next(g_game.getContainers()) then
      local bag = g_game.getLocalPlayer():getInventoryItem(InventorySlotBack)
      if bag then g_game.open(bag) end
    end
  end
  editor.parameter.onClick = function()
    if editor.selectingItem then
      editor.itemMode = editor.itemMode % #itemModes + 1
      editor.parameter:setText(itemModeLabels[editor.itemMode])
      return
    end
    readAbilityInput('Player name', editor.parameterValue or '', function(value)
      if abilityEditor ~= editor then return end
      if #value > 30 or (#value > 0 and not value:match("^[A-Za-z][A-Za-z '%-]*$")) then
        editor.status:setText('Enter a player name.')
        return
      end
      editor.parameterValue = value
      editor.parameter:setText(#value > 0 and value or 'Optional player name')
    end)
  end
  editor.words.onClick = function()
    local current = settings[widget:getId()] or {}
    readAbilityInput('Spell words', current.sayText or '', function(value)
      if abilityEditor ~= editor or #value == 0 then return end
      if #value > 255 or not value:match('^[A-Za-z]') then
        editor.status:setText('Enter the words of a spell.')
        return
      end
      saveTouchAbility(widget, {type=TYPE.TEXT,sayText=value,autoSay=true})
    end)
  end
  editor.assign.onClick = function()
    if editor.selectingItem then
      local item = editor.selectedItem
      if item then
        local mode = item:isMultiUse() and itemModes[editor.itemMode] or ACTION.USE
        saveTouchAbility(widget, {type=TYPE.ITEM,itemId=item:getId(),action=mode})
      end
      return
    end
    local spell = editor.selected
    if not spell then return end
    local param = spell.parameter and (editor.parameterValue or '') or ''
    if #param > 30 or (#param > 0 and not param:match("^[A-Za-z][A-Za-z '%-]*$")) then
      editor.status:setText('Enter a player name.')
      return
    end
    local data = {name=spell.name,words=spell.words,mana=spell.mana,param=param}
    local common = modules.gamelib.SpellInfo.Default[spell.name]
    if common and common.words == spell.words and SpellIcons[common.icon] then
      data.id, data.cd = common.id, common.exhaustion/1000
      data.source = SpelllistSettings.Default.iconFile
      data.clip = Spells.getImageClip(SpellIcons[common.icon][1], 'Default')
      data.group = {}
      for group in pairs(common.group) do data.group[#data.group + 1] = group end
    end
    local passives = modules.game_passives and modules.game_passives.ClassSpells
    local catalog = passives and passives.getState().catalog
    for _, classSpell in ipairs(catalog and catalog.spells or {}) do
      if classSpell.words == spell.words then
        data.classId, data.kind, data.source = classSpell.id, classSpell.kind, classSpell.icon
        data.cd, data.clip = classSpell.cooldown/1000, nil
        break
      end
    end
    saveTouchAbility(widget, {type=TYPE.SPELL,spellData=data})
  end
  availableSpells = nil
  renderAvailableSpells()
  local protocol = g_game.getProtocolGame()
  if protocol then protocol:sendExtendedOpcode(SPELL_OPCODE, '{"v":1,"action":"list"}') end
  scheduleEvent(function()
    if abilityEditor == editor and not availableSpells then
      editor.status:setText('Spell list unavailable. You can enter spell words.')
    end
  end, 3000)
end

function onTouchClassSpellCooldown(id, kind, duration)
  if not phoneAbilities() then return end
  local bar = actionBars[1]
  if not bar then return end
  for _, widget in ipairs(bar.tabBar:getChildren()) do
    local spell = widget.spellData
    if spell and spell.classId and (spell.classId == id or spell.kind == kind) then
      startCooldown(widget, duration)
    end
  end
end

function setupAction(widget)
  if widget.type == TYPE.BLANK then 
    return
  end
  if widget.type == TYPE.TEXT then
    widget.callback = function()
      if modules.game_interface.isChatVisible() then
        if widget.autoSay then
          modules.game_console.sendMessage(widget.sayText)
        else
          modules.game_console.setTextEditText(widget.sayText)
        end
      elseif widget.autoSay then
        g_game.talk(widget.sayText)
      end
    end
  elseif widget.type == TYPE.SPELL then
    widget.callback = function()
      if g_app.isMobile() then -- turn to direction of targer
        local target = g_game.getAttackingCreature()
        if target then
          local pos = g_game.getLocalPlayer():getPosition()
          local tpos = target:getPosition()
          if pos and tpos then
            local offx = tpos.x - pos.x
            local offy = tpos.y - pos.y
            if offy < 0 and offx <= 0 and math.abs(offx) < math.abs(offy) then
              g_game.turn(Directions.North)
            elseif offy > 0 and offx >= 0 and math.abs(offx) < math.abs(offy) then
              g_game.turn(Directions.South)
            elseif offx < 0 and offy <= 0 and math.abs(offx) > math.abs(offy) then
              g_game.turn(Directions.West)
            elseif offx > 0 and offy >= 0 and math.abs(offx) > math.abs(offy) then
              g_game.turn(Directions.East)
            end
          end
        end
      end
      local paramText 
      if widget.spellData.param and widget.spellData.param:len() > 0 then
        paramText = ' "'.. widget.spellData.param ..'"' 
      else 
        paramText = ""
      end
      g_game.talk(widget.spellData.words..paramText)
    end
  elseif widget.type == TYPE.ITEM then
    widget.callback = function()
      if widget.action == ACTION.BLANK then
        return
      elseif widget.action == ACTION.EQUIP then
        if g_game.getClientVersion() >= 910 then
          local item = Item.create(widget.item:getItemId())
          return g_game.equipItem(item)
        end
      elseif widget.action == ACTION.USE then
        if g_game.getClientVersion() < 780 then
          local item = g_game.findPlayerItem(widget.item:getItemId(), widget.item:getItemSubType() or -1)
          if item then
            g_game.use(item)
          end
        else
          g_game.useInventoryItem(widget.item:getItemId())
        end
      elseif widget.action == ACTION.USE_SELF then
        if g_game.getClientVersion() < 780 then
          local item = g_game.findPlayerItem(widget.item:getItemId(), widget.item:getItemSubType() or -1)
          if item then
            g_game.useWith(item, g_game.getLocalPlayer())
          end
        else
          g_game.useInventoryItemWith(widget.item:getItemId(), g_game.getLocalPlayer(), widget.item:getItemSubType() or -1)
        end
      elseif widget.action == ACTION.USE_TARGET then
        local attackingCreature = g_game.getAttackingCreature()
        if not attackingCreature then
          local item = Item.create(widget.item:getItemId())
          if g_game.getClientVersion() < 780 then
            local tmpItem = g_game.findPlayerItem(widget.item:getItemId(), widget.item:getItemSubType() or -1)
            if not tmpItem then return end
            item = tmpItem
          end
          modules.game_interface.startUseWith(item, widget.item:getItemSubType() or - 1)
          return
        end
        if not attackingCreature:getTile() then return end
        if g_game.getClientVersion() < 780 then
          local item = g_game.findPlayerItem(widget.item:getItemId(), widget.item:getItemSubType() or -1)
          if item then
            g_game.useWith(item, attackingCreature, widget.item:getItemSubType() or -1)
          end
        else
          g_game.useInventoryItemWith(widget.item:getItemId(), attackingCreature, widget.item:getItemSubType() or -1)
        end
      elseif widget.action == ACTION.USE_CROSS then
        local item = Item.create(widget.item:getItemId())
        if g_game.getClientVersion() < 780 then
          local tmpItem = g_game.findPlayerItem(widget.item:getItemId(), widget.item:getItemSubType() or -1)
          if not tmpItem then return true end
          item = tmpItem
        end
        modules.game_interface.startUseWith(item, widget.item:getItemSubType() or - 1)
      end
    end
  end

  if widget.hotkey and widget.hotkey:len() > 0 and widget.callback then
    local gameRootPanel = modules.game_interface.getRootPanel()
    g_keyboard.bindKeyPress(widget.hotkey, widget.callback, gameRootPanel)
  end
end

function onSpellCooldown(iconId, duration)
  for index, actionbar in ipairs(actionBars) do
    for i, child in ipairs(actionbar.tabBar:getChildren()) do
      if child.type == 2 and child.spellData.id == iconId then
        startCooldown(child, duration)
      end
    end
  end
end

function onSpellGroupCooldown(groupId, duration)
  for index, actionbar in ipairs(actionBars) do
    for i, child in ipairs(actionbar.tabBar:getChildren()) do
      if child.type == 2 and child.spellData.group then
        for i, group in ipairs(child.spellData.group) do
          if groupId == group then
            startCooldown(child, duration)
          end
        end
      end
    end
  end
end

function startCooldown(action, duration)
  if type(action.cooldownTill) == 'number' and action.cooldownTill > g_clock.millis() + duration then
    return -- already has cooldown with greater duration
  end
  action.cooldownStart = g_clock.millis()
  action.cooldownTill = g_clock.millis() + duration
  updateCooldown(action)
end

function updateCooldown(action)
  if not action or not action.cooldownTill then return end
  local timeleft = action.cooldownTill - g_clock.millis()
  if timeleft <= 50 then
    action.cooldown:setPercent(100)
    action.cooldownEvent = nil
    action.cooldown:setText("")
    return
  end
  local duration = action.cooldownTill - action.cooldownStart
  local formattedText
  if timeleft > 60000 then
    formattedText = math.floor(timeleft / 60000) .. "m"
  else
    formattedText = timeleft/1000
    formattedText = math.floor(formattedText * 10) / 10
    formattedText = math.floor(formattedText) .. "." .. math.floor(formattedText * 10) % 10
  end

  local retry
  if timeleft > 60000 then
    retry = math.min(math.floor(timeleft * 0.1), 60 * 1000) -- max 1min
    retry = math.max(retry, 100) -- min 100
  elseif timeleft > 1000 then
    retry = 100
  else
    retry = 30
  end
  action.cooldown:setText(formattedText) 
  action.cooldown:setPercent(100 - math.floor(100 * timeleft / duration))
  action.cooldownEvent = scheduleEvent(function() updateCooldown(action) end, retry)
end

function save()
  if settingsFile == '' then return end
  local deviceSettings = settings
  if next(accountBars) then
    deviceSettings = {}
    for key, entry in pairs(settings) do
      local bar = tonumber(key:match('^(%d+)%.'))
      if not accountBars[bar] then deviceSettings[key] = entry end
    end
    for key, entry in pairs(localSettings) do
      local bar = tonumber(key:match('^(%d+)%.'))
      if accountBars[bar] then deviceSettings[key] = entry end
    end
  end
  local status, result = pcall(function() return json.encode(deviceSettings, 2) end)
  if not status then
      return g_logger.error(
                 "Error while saving top bar settings. Data won't be saved. Details: " ..
                     result)
  end

  if result:len() > 100 * 1024 * 1024 then
      return g_logger.error(
                 "Something went wrong, file is above 100MB, won't be saved")
  end

  g_resources.writeFileContents(settingsFile, result)
end

function load()
  if g_resources.fileExists(settingsFile) then
      local status, result = pcall(function()
          return json.decode(g_resources.readFileContents(settingsFile))
      end)
      if not status then
          return g_logger.error(
                     "Error while reading top bar settings file. To fix this problem you can delete storage.json. Details: " ..
                         result)
      end
      localSettings = result
  else
      localSettings = {}
  end
  if not BROWSER_CLIENT then
    settings = localSettings
    return
  end
  local nextSettings = {}
  for key, entry in pairs(localSettings) do
    local bar = tonumber(key:match('^(%d+)%.'))
    if not accountBars[bar] then nextSettings[key] = entry end
  end
  for key, entry in pairs(settings) do
    local bar = tonumber(key:match('^(%d+)%.'))
    if accountBars[bar] then nextSettings[key] = entry end
  end
  -- Keep the underlying device settings independent of in-memory slot edits.
  settings = json.decode(json.encode(nextSettings))
end
