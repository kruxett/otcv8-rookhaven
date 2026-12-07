-- private variables
local background
local clientVersionLabel

local function updateLoginArtwork()
  local size = background:getSize()
  local portrait = size.width > 0 and size.height / size.width >= 1.65
  background:setImageSource(portrait and '/images/background-portrait' or '/images/background')
end

-- public functions
function init()
  background = g_ui.displayUI('background')
  background:lower()

  if BROWSER_CLIENT then
    connect(background, { onGeometryChange = updateLoginArtwork })
    updateLoginArtwork()
  end

  clientVersionLabel = background:getChildById('clientVersionLabel')
  if BROWSER_CLIENT then
    clientVersionLabel:setText('Version ' .. g_app.getVersion())
    clientVersionLabel:setWidth(124)
    clientVersionLabel:setHeight(28)
    clientVersionLabel:setMarginRight(12)
    clientVersionLabel:setMarginBottom(12)
  else
    clientVersionLabel:setText(g_app.getName() .. ' ' .. g_app.getVersion() .. '\nrev ' .. g_app.getBuildRevision() .. '\nMade for ' .. g_app.getAuthor())
  end
  
  if not g_game.isOnline() then
    addEvent(function() g_effects.fadeIn(clientVersionLabel, 1500) end)
  end

  connect(g_game, { onGameStart = hide })
  connect(g_game, { onGameEnd = show })
end

function terminate()
  disconnect(g_game, { onGameStart = hide })
  disconnect(g_game, { onGameEnd = show })

  g_effects.cancelFade(background:getChildById('clientVersionLabel'))
  background:destroy()

  Background = nil
end

function hide()
  background:hide()
end

function show()
  background:show()
end

function hideVersionLabel()
  background:getChildById('clientVersionLabel'):hide()
end

function setVersionText(text)
  clientVersionLabel:setText(text)
end

function getBackground()
  return background
end
