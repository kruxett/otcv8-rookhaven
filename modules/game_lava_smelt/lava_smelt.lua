---@diagnostic disable: undefined-global, undefined-field, need-check-nil
local LAVA_SMELT_OPCODE = 98
local window = nil
local rerollConfirmWindow = nil
local slotWidgets = {}
local slotData = {}
local ui = {}
local pendingRerollMaterial = nil
local smeltSession, smeltToken = nil, nil
local materialSerial = 0
local rerollItemIds = {
  [12805] = true,
  [12807] = true,
  [12808] = true,
  [12810] = true,
  [12813] = true,
  [12814] = true,
  [12819] = true,
}

local function findWidgetById(root, id)
  if not root or not id then
    return nil
  end

  if root.getId and root:getId() == id then
    return root
  end

  if not root.getChildren then
    return nil
  end

  for _, child in ipairs(root:getChildren() or {}) do
    local found = findWidgetById(child, id)
    if found then
      return found
    end
  end

  return nil
end

local function positionKey(pos)
  if type(pos) ~= 'table' then
    return ''
  end
  return string.format('%s:%s:%s', tostring(pos.x), tostring(pos.y), tostring(pos.z))
end

local function copyPos(pos)
  if type(pos) ~= 'table' then
    return nil
  end
  return {
    x = tonumber(pos.x) or 0,
    y = tonumber(pos.y) or 0,
    z = tonumber(pos.z) or 0,
  }
end

local function protocolSend(payload)
  local protocol = g_game.getProtocolGame()
  if protocol then
    protocol:sendExtendedOpcode(LAVA_SMELT_OPCODE, json.encode(payload))
  end
end

local function destroyRerollConfirm()
  if rerollConfirmWindow then
    rerollConfirmWindow:destroy()
    rerollConfirmWindow = nil
  end
end

local function destroyWindow(clearPending)
  if smeltSession then protocolSend({action='close',session=smeltSession}) end
  smeltSession, smeltToken = nil, nil
  ForgottenWorks.destroy(clearPending)
  destroyRerollConfirm()
  if window then
    window:destroy()
    window = nil
  end
  slotWidgets = {}
  slotData = {}
  ui = {}
end

local function setStatus(text, color)
  if ui.statusLabel then
    ui.statusLabel:setText(text or '')
    ui.statusLabel:setColor(color or '#d9d2bf')
  end
end

local function setResult(text, color)
  if ui.resultLabel then
    ui.resultLabel:setText(text or '')
    ui.resultLabel:setTooltip(text or '')
    ui.resultLabel:setColor(color or '#cdbb91')
  end
end

local function applySlotVisual(index)
  local widget = slotWidgets[index]
  local data = slotData[index]
  if not widget then
    return
  end

  local item = widget:getChildById('item')
  local nameLabel = widget:getChildById('nameLabel')
  local tierLabel = widget:getChildById('tierLabel')
  if not item or not nameLabel or not tierLabel then
    return
  end

  if not data then
    item:setItemId(0)
    nameLabel:setText('Place a rarity item here')
    tierLabel:setText('Right-click to remove this offering')
    tierLabel:setColor('#9e9080')
    return
  end

  item:setItemId(data.clientId or data.itemId or 0)
  nameLabel:setText(data.name or 'Chosen item')
  tierLabel:setText(string.format('%s offering   Due: %d gold', data.tierLabel or '-', tonumber(data.fee) or 0))

  local tier = (data.tier or ''):lower()
  if tier == 'legendary' then
    tierLabel:setColor('#f0cf67')
  elseif tier == 'epic' then
    tierLabel:setColor('#b8a7ff')
  elseif tier == 'rare' then
    tierLabel:setColor('#8dd0ff')
  else
    tierLabel:setColor('#cdbb91')
  end
end

local function collectPositions()
  local positions = {}
  for index = 1, 6 do
    local slot = slotData[index]
    if slot and slot.pos then
      local entry = copyPos(slot.pos)
      entry.itemId = slot.itemId or 0
      positions[#positions + 1] = entry
    end
  end
  return positions
end

local function refreshSlots()
  for index = 1, 6 do
    applySlotVisual(index)
  end
end

local function requestPreview()
  setResult('')
  smeltToken = nil
  if ui.smeltButton then ui.smeltButton:setEnabled(false) end
  protocolSend({ action = 'preview', session = smeltSession, positions = collectPositions() })
end

local function clearSlot(index, skipPreview)
  slotData[index] = nil
  applySlotVisual(index)
  if not skipPreview then
    requestPreview()
  end
end

local function clearAll()
  for index = 1, 6 do
    slotData[index] = nil
  end
  refreshSlots()
  requestPreview()
end

local function findFirstEmptySlot()
  for index = 1, 6 do
    if not slotData[index] then
      return index
    end
  end
  return nil
end

local function rebuildFromPreview(entries)
  slotData = {}
  for index = 1, math.min(#(entries or {}), 6) do
    local entry = entries[index]
    slotData[index] = {
      pos = copyPos(entry.pos),
      itemId = entry.itemId,
      clientId = entry.clientId,
      name = entry.name,
      tier = entry.tier,
      tierLabel = entry.tierLabel,
      fee = entry.fee,
    }
  end
  refreshSlots()
end

local function applyPreview(preview)
  preview = preview or {}
  smeltSession = preview.session or smeltSession
  smeltToken = preview.token
  rebuildFromPreview(preview.entries or {})

  if ui.selectedCountLabel then
    ui.selectedCountLabel:setText(string.format('Offerings: %d / 6', tonumber(preview.totalCount) or 0))
  end
  if ui.goldCostLabel then
    local fee = tonumber(preview.totalFee) or 0
    local gold = tonumber(preview.playerGold) or 0
    ui.goldCostLabel:setText(string.format('Forging fee: %d/%d', fee, gold))
    if gold < fee then
      ui.goldCostLabel:setColor('#e05050') -- röd
    else
      ui.goldCostLabel:setColor('#d0b060') -- standardfärg
    end
  end
  if ui.rarityBreakdownLabel then
    local counts = preview.counts or {}
    ui.rarityBreakdownLabel:setText(string.format('Rare: %d  Epic: %d  Legendary: %d', tonumber(counts.rare) or 0, tonumber(counts.epic) or 0, tonumber(counts.legendary) or 0))
  end
  if ui.smeltButton then
    ui.smeltButton:setEnabled(smeltToken ~= nil and (tonumber(preview.totalCount) or 0) > 0)
  end

  if preview.success == false then
    setStatus(preview.message or 'Select your offerings at the lava forge again.', '#e05050')
  elseif tonumber(preview.ignored) and tonumber(preview.ignored) > 0 then
    setStatus(string.format('%d invalid offering(s) were ignored. The forge accepts only rare, epic, or legendary gear.', tonumber(preview.ignored) or 0), '#e05050')
  elseif (tonumber(preview.totalCount) or 0) > 0 then
    setStatus('The forge is prepared. Smelting will consume all listed offerings.', '#d9d2bf')
  else
    setStatus('The forge accepts only rare, epic, or legendary gear.', '#d9d2bf')
  end
end

local function handleDrop(index, droppedWidget)
  if not droppedWidget or type(droppedWidget.getItem) ~= 'function' then
    return
  end

  local item = droppedWidget:getItem()
  if not item then
    return
  end

  local pos = item:getPosition()
  local key = positionKey(pos)
  if key == '' then
    return
  end

  for slotIndex = 1, 6 do
    if slotData[slotIndex] and positionKey(slotData[slotIndex].pos) == key then
      setStatus('That offering is already bound to the forge.', '#e05050')
      return
    end
  end

  local targetIndex = index or findFirstEmptySlot()
  if not targetIndex then
    setStatus('The offering list is full.', '#e05050')
    return
  end

  slotData[targetIndex] = {
    pos = copyPos(pos),
    itemId = item:getId(),
    clientId = item:getId(),
    name = 'Inspecting offering...',
    tier = '',
    tierLabel = '-',
    fee = 0,
  }
  applySlotVisual(targetIndex)
  requestPreview()
end

local function titleCase(name)
  return (name:gsub('(%a)([%w]*)', function(a, b) return a:upper() .. b end))
end

local function materialRequest(token, recipe)
  if not smeltSession then return end
  materialSerial = materialSerial + 1
  ui.orderButton:setEnabled(false)
  ui.orderStatus:setText(token and 'Smelting...' or 'Checking materials...')
  ui.orderStatus:setColor('#d9d2bf')
  protocolSend({action = token and 'material_smelt' or 'material_preview',
    session = smeltSession, recipe = recipe, token = token, requestId = materialSerial})
end

local function loadMaterials()
  materialRequest(nil, ui.recipe or 'rareStone')
end

local function showMaterials(data)
  if not window or data.session ~= smeltSession or data.requestId ~= materialSerial then return end
  ui.orderButton:setEnabled(false)
  if not data.recipes then
    ui.orderStatus:setText(data.message or 'Refresh to check your materials.')
    ui.orderStatus:setColor('#ff9980')
    return
  end
  ui.recipe = data.recipe
  ui.materialList:destroyChildren()
  ui.materialCosts:destroyChildren()
  local function addCost(id, name, owned, required)
    local row = g_ui.createWidget('ForgottenMaterialRow', ui.materialCosts)
    row:setHeight(31)
    local icon = row:getChildById('item')
    icon:setSize({width=30, height=30})
    icon:setItemId(id)
    row:getChildById('nameLabel'):setText(name)
    local amount = row:getChildById('amountLabel')
    amount:setWidth(125)
    amount:setText(string.format('%d / %d', owned, required))
    amount:setColor(owned >= required and '#a3de99' or '#ff9980')
  end
  for _, r in ipairs(data.recipes) do
    local key = r.key
    local row = g_ui.createWidget('ForgottenRecipeButton', ui.materialList)
    row:setHeight(54)
    row:setId(key)
    row:setOn(key == data.recipe)
    row:getChildById('item'):setItemId(r.clientId)
    local name = row:getChildById('nameLabel')
    name:setMarginTop(10)
    name:setText(titleCase(r.name))
    name:setColor(key == data.recipe and '#ffdc89' or '#eeeeee')
    local state = row:getChildById('stateLabel')
    state:setText(r.tier .. '  |  ' .. (r.available and 'Ready' or 'Missing supplies'))
    state:setColor(r.available and '#a3de99' or '#dab59d')
    row.onClick = function() materialRequest(nil, key) end
    if key == data.recipe then
      ui.outputIcon:setItemId(r.clientId)
      ui.outputName:setText('1x ' .. titleCase(r.name))
      ui.outputEffect:setText(r.effect .. ' on ' .. (r.tier == 'Epic' and 'an Epic' or 'a Rare') .. ' item.')
      for _, cost in ipairs(r.costs) do addCost(cost.clientId, titleCase(cost.name), cost.have, cost.need) end
      addCost(3031, 'Gold', data.gold, r.gold)
    end
  end
  if data.completed then
    ui.orderStatus:setText('Received 1x ' .. titleCase(data.received) .. '.')
    ui.orderStatus:setColor('#a3de99')
  else
    ui.orderStatus:setText(data.token and 'Guaranteed result. No bonus rolls.' or 'Gather the missing supplies, then refresh.')
    ui.orderStatus:setColor(data.token and '#d9d2bf' or '#ff9980')
  end
  ui.orderButton:setEnabled(data.token ~= nil)
  ui.orderButton.onClick = function()
    if data.token then materialRequest(data.token) end
  end
end

local function bindWindow()
  ui.selectedCountLabel = findWidgetById(window, 'selectedCountLabel')
  ui.goldCostLabel = findWidgetById(window, 'goldCostLabel')
  ui.rarityBreakdownLabel = findWidgetById(window, 'rarityBreakdownLabel')
  ui.statusLabel = findWidgetById(window, 'statusLabel')
  ui.resultLabel = findWidgetById(window, 'resultLabel')
  ui.clearButton = findWidgetById(window, 'clearButton')
  ui.smeltButton = findWidgetById(window, 'smeltButton')
  ui.closeButton = findWidgetById(window, 'closeButton')

  slotWidgets = {}
  for index = 1, 6 do
    local slot = findWidgetById(window, 'slot' .. index)
    slotWidgets[index] = slot
    if slot then
      slot.onDrop = function(widget, droppedWidget, mousePos)
        handleDrop(index, droppedWidget)
      end
      slot.onMouseRelease = function(widget, mousePos, mouseButton)
        if mouseButton == MouseRightButton then
          clearSlot(index)
          return true
        end
        return false
      end
    end
  end

  if ui.clearButton then
    ui.clearButton.onClick = clearAll
  end
  if ui.smeltButton then
    ui.smeltButton.onClick = function()
      local fee = 0
      local gold = 0
      if ui.goldCostLabel and ui.goldCostLabel:getText() then
        local feeStr, goldStr = string.match(ui.goldCostLabel:getText(), '(%d+)%s*/%s*(%d+)')
        fee = tonumber(feeStr) or 0
        gold = tonumber(goldStr) or 0
      end
      if gold < fee then
        setStatus('You cannot afford the forging fee.', '#e05050')
        return
      end
      if not smeltToken then return end
      local token = smeltToken
      smeltToken = nil
      ui.smeltButton:setEnabled(false)
      protocolSend({ action = 'smelt', session = smeltSession, token = token })
    end
    ui.smeltButton:setEnabled(false)
  end
  if ui.closeButton then
    ui.closeButton.onClick = function()
      modules.game_lava_smelt.close()
    end
  end

  refreshSlots()
  for _, id in ipairs({'orderRefresh','orderClose','orderButton','orderStatus','materialList',
    'materialCosts','outputIcon','outputName','outputEffect'}) do ui[id] = findWidgetById(window, id) end
  ui.orderRefresh.onClick = loadMaterials
  ui.orderClose.onClick = modules.game_lava_smelt.close
  ForgottenWorks.init(window, protocolSend, loadMaterials)
end

local function ensureWindow()
  if window then
    return true
  end

  window = g_ui.displayUI('lava_smelt', rootWidget)
  if not window then
    return false
  end

  bindWindow()
  return true
end

local function showRerollPrompt(data)
  destroyRerollConfirm()

  local message = string.format('Invoke %s to %s on %s (%s item)?', data.materialName or 'this catalyst', data.modeText or 'reroll', data.targetName or 'the chosen item', (data.tierLabel or 'unknown'):lower())

  -- Lägg till affixdata om den finns
  if type(data.affixData) == 'table' and #data.affixData > 0 then
    if data.isRangeReroll then
      -- For range rerolls, show only current total and reroll range.
      message = message .. '\n\nCurrent affixes (total values):'
      for i = 1, #data.affixData do
        local entry = data.affixData[i]
        if entry.name and entry.minTotal and entry.maxTotal then
          message = message .. string.format('\n- %s: %d (reroll range %d-%d)',
            entry.name,
            tonumber(entry.currentTotal) or 0,
            tonumber(entry.minTotal) or 0,
            tonumber(entry.maxTotal) or 0)
        end
      end
      message = message .. '\n\n(One random affix total will be rerolled)'
    else
      -- För andra rerolls: visa affix-chanser
      message = message .. '\n\nAffix chances:'
      for i = 1, #data.affixData do
        local entry = data.affixData[i]
        if entry.name and entry.chance then
          message = message .. string.format('\n- %s: %.1f%%', entry.name, entry.chance)
        end
      end
    end
  end

  rerollConfirmWindow = displayGeneralBox(tr('Confirm Tempering'), message, {
    {
      text = tr('Proceed'),
      callback = function()
        if rerollConfirmWindow then
          local closed = rerollConfirmWindow
          rerollConfirmWindow = nil
          closed:ok()
        end
        protocolSend({ action = 'reroll_confirm' })
      end
    },
    {
      text = tr('Cancel'),
      callback = function()
        if rerollConfirmWindow then
          local closed = rerollConfirmWindow
          rerollConfirmWindow = nil
          closed:cancel()
        end
        protocolSend({ action = 'reroll_cancel' })
      end
    }
  })
end

local function formatYieldText(yields)
  if type(yields) ~= 'table' or #yields == 0 then
    return ''
  end

  local parts = {}
  for index = 1, #yields do
    local entry = yields[index]
    parts[#parts + 1] = string.format('%dx %s', tonumber(entry.count) or 0, entry.name or 'Material')
  end
  return 'Forge yield: ' .. table.concat(parts, ', ')
end

local function onLavaSmeltOpcode(protocol, opcode, buffer)
  if not protocol or protocol ~= g_game.getProtocolGame() or type(buffer) ~= 'string' or #buffer > 7900 then return end
  local decoded, data = pcall(json.decode, buffer)
  if not decoded or type(data) ~= 'table' or type(data.action) ~= 'string' then
    return
  end

  if data.action == 'reroll_prompt' then
    showRerollPrompt(data)
    return
  end

  if data.action == 'reroll_result' then
    destroyRerollConfirm()
    if data.success then
      modules.game_textmessage.displayStatusMessage(data.message or 'Tempering complete.')
    else
      modules.game_textmessage.displayFailureMessage(data.message or 'Tempering failed.')
    end
    setStatus(data.message or '', data.success and '#7fd992' or '#e05050')
    return
  end

  if data.action == 'material_offer' then showMaterials(data) return end
  if ForgottenWorks.handles(data.action) then
    ForgottenWorks.handle(data)
    return
  end

  if data.action == 'open' then
    -- Opening is a response to using the forge. Each deliberate opening gets
    -- a new request context; late responses from an older window stay inert.
    if window then destroyWindow() end
    if not ensureWindow() then return end
    window:show(); window:raise(); window:focus()
    applyPreview(data.preview or {})
    setResult('')
    if type(data.forgotten) == 'table' then ForgottenWorks.handle(data.forgotten, true) end
    return
  end

  if data.action == 'result' and not window then
    if data.success then modules.game_textmessage.displayStatusMessage(data.message or 'Smelting rite complete.')
    else modules.game_textmessage.displayFailureMessage(data.message or 'Smelting rite failed.') end
    return
  end

  -- Updates may refresh an existing window, but never reopen it or take focus.
  if not window then return end

  if data.action == 'preview' then
    applyPreview(data)
    return
  end

  if data.action == 'result' then
    if data.preview then
      applyPreview(data.preview)
    end
    setStatus(data.message or '', data.success and '#7fd992' or '#e05050')
    setResult(formatYieldText(data.yields), data.success and '#cdbb91' or '#c47c7c')
    if data.success then
      modules.game_textmessage.displayStatusMessage(data.message or 'Smelting rite complete.')
    else
      modules.game_textmessage.displayFailureMessage(data.message or 'Smelting rite failed.')
    end
  end
end

local function onGameEnd()
  destroyWindow(true)
  pendingRerollMaterial = nil
end

local function isValidPos(pos)
  return type(pos) == 'table' and pos.x ~= nil and pos.y ~= nil and pos.z ~= nil
end

local function clearPendingRerollMaterial()
  pendingRerollMaterial = nil
end

local function setPendingRerollMaterial(item)
  if not item then
    clearPendingRerollMaterial()
    return
  end

  local pos = item:getPosition()
  pendingRerollMaterial = {
    id = item:getId(),
    pos = copyPos(pos),
    name = item:getName() or 'tempering catalyst',
  }

  modules.game_textmessage.displayStatusMessage(string.format('Chosen %s. Right-click a target item and select Apply Tempering Catalyst.', pendingRerollMaterial.name))
end

local function rerollMenuCondition(menuPosition, lookThing, useThing, creatureThing)
  return useThing and useThing:isItem() and rerollItemIds[useThing:getId()] == true
end

local function rerollMenuCallback(menuPosition, lookThing, useThing, creatureThing)
  if useThing then
    setPendingRerollMaterial(useThing)
  end
end

local function rerollTargetMenuCondition(menuPosition, lookThing, useThing, creatureThing)
  if not pendingRerollMaterial or not isValidPos(pendingRerollMaterial.pos) then
    return false
  end

  if not useThing or not useThing:isItem() then
    return false
  end

  local targetPos = copyPos(useThing:getPosition())
  if not isValidPos(targetPos) then
    return false
  end

  if useThing:getId() == pendingRerollMaterial.id and positionKey(targetPos) == positionKey(pendingRerollMaterial.pos) then
    return false
  end

  return true
end

local function rerollTargetMenuCallback(menuPosition, lookThing, useThing, creatureThing)
  if not pendingRerollMaterial or not useThing then
    clearPendingRerollMaterial()
    return
  end

  local targetPos = copyPos(useThing:getPosition())
  if not isValidPos(targetPos) then
    modules.game_textmessage.displayFailureMessage('Invalid tempering target.')
    clearPendingRerollMaterial()
    return
  end

  protocolSend({
    action = 'reroll_begin',
    material = {
      id = pendingRerollMaterial.id,
      pos = pendingRerollMaterial.pos,
    },
    target = {
      id = useThing:getId(),
      pos = targetPos,
    },
  })

  clearPendingRerollMaterial()
end

function init()
  connect(g_game, {
    onGameEnd = onGameEnd,
  })
  ProtocolGame.registerExtendedOpcode(LAVA_SMELT_OPCODE, onLavaSmeltOpcode)
  modules.game_interface.addMenuHook('lava_smelt', 'Mark Tempering Catalyst', rerollMenuCallback, rerollMenuCondition)
  modules.game_interface.addMenuHook('lava_smelt', 'Apply Tempering Catalyst', rerollTargetMenuCallback, rerollTargetMenuCondition)
end

function terminate()
  disconnect(g_game, {
    onGameEnd = onGameEnd,
  })
  ProtocolGame.unregisterExtendedOpcode(LAVA_SMELT_OPCODE)
  modules.game_interface.removeMenuHook('lava_smelt', 'Mark Tempering Catalyst')
  modules.game_interface.removeMenuHook('lava_smelt', 'Apply Tempering Catalyst')
  clearPendingRerollMaterial()
  destroyWindow(true)
end

function close()
  destroyWindow()
end
