-- Native fixture for a private desktop QA package; no login or player mutation.
local done, checks = false, 0
local function check(value, label) checks = checks + 1; assert(value, label) end
local function later(ms, fn)
    scheduleEvent(function()
        if done then return end
        local ok, err = pcall(fn)
        if not ok then done = true; print('TASK_TRACKER_NATIVE_FAILED ' .. tostring(err)); g_app.exit() end
    end, ms)
end
later(200, function()
    assert(LOCAL_PASSIVES_TEST and Services.updater == '')
    EnterGame.hide()
    if modules.client_discord then modules.client_discord.terminate() end
    g_game.setClientVersion(860); g_game.setProtocolVersion(860)
    assert(g_things.loadDat('/things/860/Tibia')); assert(g_sprites.loadSpr('/things/860/Tibia'))
    g_window.resize({width = 800, height = 640})
    local mod = modules.game_cyclopedia
    local C = mod.Cyclopedia
    g_ui.importStyle('/modules/game_cyclopedia/cyclopedia_widgets.otui')
    local function window(title, x)
        local w = g_ui.createWidget('BestiaryTracker', rootWidget)
        w:setText(title); w:setPosition({x = x, y = 100}); w:setSize({width = 190, height = 170}); w:show()
        return w
    end
    local task = window('Task Tracker', 180)
    local bestiary = window('Bestiary Tracker', 390)
    mod.trackerMiniWindowTask, mod.trackerMiniWindow = task, bestiary
    local function update(progress, completed)
        C.parseAndLoadTaskTracker('1,0,' .. progress .. ',6,13,20,Rat Extermination,Rat,21,Rat,0' ..
            (completed and '~2,0,20.0,6,13,20,Cave Rats,Cave Rat,21,Cave Rat,1' or ''))
        return task.contentsPanel:getChildById('1')
    end
    local function bars(row, widths, ids)
        for i, id in ipairs(ids or {'killsBar2', 'ProgressBack33', 'ProgressBack55'}) do
            local b = row[id]
            check(b:isVisible() == (widths[i] > 0), 'bar visibility ' .. id)
            if widths[i] > 0 then
                check(b:getWidth() == widths[i], 'widget width ' .. id)
                local rect = b:getImageRect()
                check(rect.width == widths[i] and rect.height == 12, 'drawable image ' .. id)
            end
        end
    end
    local row = update('12.5', true)
    check(row.kills:getText() == '12.5/20', 'fraction label')
    check(row:getTooltip():find('Progress: 12.5/20', 1, true), 'fraction tooltip')
    bars(row, {54, 50, 0})
    check(task.contentsPanel:getChildById('2').kills:getText() == 'Completed', 'turn-in label')
    bars(task.contentsPanel:getChildById('2'), {54, 54, 54})
    C.onParseCyclopediaTracker(0, {{1, 12, 6, 13, 20, 'Rat', 21}, {2, 20, 6, 13, 20, 'Cave Rat', 21}})
    bars(bestiary.contentsPanel:getChildById('1'), {54, 46, 0})
    bars(bestiary.contentsPanel:getChildById('2'), {54, 54, 54})

    -- Exercise the same native widgets repeatedly, as the Bestiary detail page does.
    -- Its three segments are 60px rather than the tracker's 54px.
    local detailHost = g_ui.createWidget('Panel', rootWidget)
    detailHost:setPosition({x = 30, y = 290}); detailHost:setSize({width = 740, height = 330})
    local detail = g_ui.loadUI('/modules/game_cyclopedia/tab/bestiary/bestiary.otui', detailHost)
    detail:show(); detail.ListBase.CreatureInfo:show()
    local info = detail.ListBase.CreatureInfo
    for _, case in ipairs({{0, {0,0,0}}, {3,{30,0,0}}, {6,{60,0,0}},
        {12.5,{60,55,0}}, {13,{60,60,0}}, {19,{60,60,51}}, {20,{60,60,60}},
        {21,{60,60,60}}, {3,{30,0,0}}, {0,{0,0,0}}}) do
        C.SetBestiaryProgress(60, info.ProgressBack, info.ProgressBack33, info.ProgressBack55, case[1], 6, 13, 20)
        bars(info, case[2], {'ProgressBack', 'ProgressBack33', 'ProgressBack55'})
    end
    detailHost:hide()
    later(1500, function()
        local r = task.contentsPanel:getChildById('1')
        -- OTUI anchors use inclusive right edges; a 4px margin leaves 3 clear pixels.
        check(r.label:getX() + r.label:getWidth() + 3 <= r.kills:getX(), 'task title overlaps progress')
        g_app.doScreenshot('/task-tracker-fixed.png')
        later(300, function()
            row = update('13.0', false)
            check(row.kills:getText() == '13/20', 'integer has no .0 suffix')
            check(task.contentsPanel:getChildCount() == 1, 'claimed row removed')
            bars(row, {54,54,0})
            row = update('20.0', false)
            check(row.kills:getText() == 'Completed', 'completion on refresh')
            bars(row, {54,54,54})
            row = update('0.0', false); bars(row, {0,0,0})
            C.parseAndLoadTaskTracker('')
            check(task.contentsPanel:getChildCount() == 0, 'empty response clears all rows')
            task:hide(); update('12.5', true); task:show()
            check(task.contentsPanel:getChildById('1').kills:getText() == '12.5/20', 'reopen renders current progress')
            print('TASK_TRACKER_NATIVE_OK checks=' .. checks .. ' size=800x640 live=false')
            later(300, function() done = true; g_app.exit() end)
        end)
    end)
end)
