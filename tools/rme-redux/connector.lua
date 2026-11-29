-- @Title: Rookhaven MCP connector
-- @Description: Local MCP access to an explicitly approved map copy and edit rectangle.
-- @Shortcut: Ctrl+Alt+M

local config = assert(app.storage('config.json'):load(), 'Missing connector config')
local requestStore = app.storage('request.json')
local responseStore = app.storage('response.json')
local statusStore = app.storage('status.json')
local function normalized(path) return tostring(path):gsub('\\', '/'):lower() end
local function approvedMap()
    assert(app.hasMap() and app.map, 'Open the approved map copy first')
    assert(normalized(app.map.filename) == normalized(config.map), 'This map is not the approved working copy')
    return app.map
end
local function integer(n, lo, hi)
    assert(type(n) == 'number' and n == math.floor(n) and n >= lo and n <= hi, 'Invalid integer')
    return n
end
local function position(p, editing)
    integer(p.x, 0, 65535); integer(p.y, 0, 65535); integer(p.z, 0, 15)
    if editing then
        local b = config.bounds
        local floorAllowed = p.z == b.z
        for _, zone in ipairs(config.upperFloors or {}) do
            if p.z == zone.z and p.x >= zone.minX and p.x <= zone.maxX and p.y >= zone.minY and p.y <= zone.maxY then floorAllowed = true end
        end
        assert(floorAllowed and p.x >= b.minX and p.x <= b.maxX and p.y >= b.minY and p.y <= b.maxY,
            'Edit is outside the approved test rectangle')
    end
end
local function itemId(id)
    integer(id, 1, Items.getMaxId()); assert(Items.exists(id), 'Unknown item ID: ' .. id)
end
local function status()
    local map = approvedMap()
    return { connected = true, map = map.filename, changed = map.hasChanged,
        tiles = map.tileCount, width = map.width, height = map.height, bounds = config.bounds, version = app.version }
end
local running = true
local function dispatch(name, args)
    local map = approvedMap()
    if name == 'rme_status' then return status() end
    if name == 'rme_camera' then
        position(args, false); app.setCameraPosition(args.x, args.y, args.z); app.refresh(); return { moved = true }
    end
    if name == 'rme_find_items' then
        return Items.findByName(tostring(args.query or ''), integer(args.limit or 50, 1, 100))
    end
    if name == 'rme_list_brushes' then
        local names, out = Brushes.getNames(), {}
        local query = tostring(args.query or ''):lower()
        for _, name in ipairs(names) do
            if name:lower():find(query, 1, true) then out[#out + 1] = name end
            if #out >= 150 then break end
        end
        return out
    end
    if name == 'rme_read_tiles' then
        assert(type(args.positions) == 'table' and #args.positions <= 256, 'At most 256 read positions')
        local out = {}
        for _, p in ipairs(args.positions) do
            position(p, false)
            local tile = map:getTile(p.x, p.y, p.z)
            local row = { x = p.x, y = p.y, z = p.z, exists = tile ~= nil, items = {} }
            if tile then
                row.ground = tile.ground and tile.ground.id or 0
                row.houseId = tile.houseId
                row.blocking = tile.isBlocking
                if tile.creature then row.creature = tile.creature.name; row.spawnTime = tile.creature.spawnTime end
                if tile.spawn then row.spawnRadius = tile.spawn.radius end
                row.details = {}
                for _, item in ipairs(tile.items) do
                    row.items[#row.items + 1] = item.id
                    row.details[#row.details + 1] = {id=item.id, uniqueId=item.uniqueId, actionId=item.actionId}
                end
            end
            out[#out + 1] = row
        end
        return out
    end
    if name == 'rme_scan_area' then
        integer(args.minX, 0, 65535); integer(args.maxX, args.minX, 65535)
        integer(args.minY, 0, 65535); integer(args.maxY, args.minY, 65535); integer(args.z, 0, 15)
        assert((args.maxX-args.minX+1)*(args.maxY-args.minY+1) <= 65536, 'Scan at most 65536 tiles')
        local out = {}
        for y = args.minY, args.maxY do for x = args.minX, args.maxX do
            local t = map:getTile(x, y, args.z)
            if t then
                local ids, protected = {}, t.houseId ~= 0
                for _, item in ipairs(t.items) do
                    ids[#ids+1] = item.id
                    if item.uniqueId ~= 0 or item.actionId ~= 0 then protected = true end
                end
                if t.ground and (t.ground.uniqueId ~= 0 or t.ground.actionId ~= 0) then protected = true end
                out[#out+1] = { x, y, t.ground and t.ground.id or 0, t.isBlocking, ids,
                    protected, t.creature and t.creature.name or '', t.spawn and t.spawn.radius or 0 }
            end
        end end
        return out
    end
    if name == 'rme_move_items' then
        assert(type(args.moves)=='table' and #args.moves>0 and #args.moves<=16,'Expected 1-16 moves')
        local resolved, seen, destinations = {}, {}, {}
        for _, p in ipairs(args.moves) do
            position(p.from,true); position(p.to,true)
            assert(p.itemId==1740 or p.itemId==1387,'Only explicitly identified chests and teleports')
            integer(p.uniqueId,0,65535); integer(p.actionId,0,65535)
            local source=map:getTile(p.from.x,p.from.y,p.from.z)
            local dest=map:getTile(p.to.x,p.to.y,p.to.z)
            assert(source and dest and source.houseId==0 and dest.houseId==0,'Both tiles must exist outside houses')
            local key=p.from.x..','..p.from.y..','..p.from.z..','..p.itemId
            local target=p.to.x..','..p.to.y..','..p.to.z
            assert(not seen[key] and not destinations[target],'Repeated source or destination')
            assert(source.x~=dest.x or source.y~=dest.y or source.z~=dest.z,'Source equals destination')
            seen[key]=true; destinations[target]=true
            local item, count=nil,0
            for _, candidate in ipairs(source.items) do
                if candidate.id==p.itemId and candidate.uniqueId==p.uniqueId and candidate.actionId==p.actionId then item=candidate; count=count+1 end
            end
            assert(count==1,'Expected exactly one matching source object')
            assert(type(source.moveItem)=='function','Native item relocation is unavailable')
            resolved[#resolved+1]={source=source,dest=dest,item=item}
        end
        if args.dryRun then return {validated=#resolved,changed=false} end
        app.transaction(tostring(args.label or 'Move quest objects preserving metadata'),function()
            for _, r in ipairs(resolved) do r.source:moveItem(r.item,r.dest) end
        end)
        app.refresh(); return {moved=#resolved,undoable=true,saved=false}
    end
    if name == 'rme_edit_tiles' then
        assert(type(args.tiles) == 'table' and #args.tiles > 0 and #args.tiles <= 4096, 'Expected 1–4096 tile edits')
        -- Validate the entire request before starting an undoable edit.
        for _, p in ipairs(args.tiles) do
            position(p, true)
            if p.ground then itemId(p.ground) end
            if p.removeItems then
                assert(type(p.removeItems)=='table' and #p.removeItems<=12,'At most 12 expected item IDs')
                local old=map:getTile(p.x,p.y,p.z)
                assert(old and old.houseId==0,'Cannot remove from a house or absent tile')
                for _,id in ipairs(p.removeItems)do
                    itemId(id);local found=false
                    for _,item in ipairs(old.items)do
                        if item.id==id then assert(item.uniqueId==0 and item.actionId==0,'Protected item');found=true end
                    end
                    assert(found,'Expected item not present')
                end
            end
            if p.brush then
                local brush = Brushes.get(p.brush)
                assert(brush and (brush.type == 'ground' or brush.type == 'wall'), 'Use ground/wall brushes only')
            end
            assert(not p.items or (#p.items <= 12 and type(p.items) == 'table'), 'Too many items on one tile')
            for _, id in ipairs(p.items or {}) do itemId(id) end
            if p.creature then
                assert(type(p.creature) == 'string' and #p.creature <= 80 and creatureExists(p.creature), 'Unknown creature')
                integer(p.spawnTime or 60, 10, 3600)
            end
            if p.spawnRadius then integer(p.spawnRadius, 1, 10) end
            if p.removeCreature then
                local old = map:getTile(p.x, p.y, p.z)
                assert(type(p.removeCreature) == 'string' and old and old.creature
                    and old.creature.name == p.removeCreature, 'Creature removal requires the expected name')
            end
            if p.removeSpawn then assert(p.removeCreature, 'Remove a spawn only together with its expected creature') end
            if p.wallize ~= nil then assert(type(p.wallize)=='boolean','wallize must be boolean')end
        end
        app.transaction(tostring(args.label or 'MCP test-area edit'), function()
            for _, p in ipairs(args.tiles) do
                local tile = map:getOrCreateTile(p.x, p.y, p.z)
                if p.clearItems then
                    local items = tile.items
                    for i = #items, 1, -1 do tile:removeItem(items[i]) end
                end
                if p.removeItems then
                    local remove={};for _,id in ipairs(p.removeItems)do remove[id]=true end
                    local items=tile.items
                    for i=#items,1,-1 do if remove[items[i].id]then tile:removeItem(items[i])end end
                end
                if p.ground then tile.ground = p.ground end
                if p.brush then assert(tile:applyBrush(p.brush, false), 'Brush failed') end
                for _, id in ipairs(p.items or {}) do tile:addItem(id) end
                if p.removeCreature then tile:removeCreature() end
                if p.removeSpawn then tile:removeSpawn() end
                if p.spawnRadius then tile:setSpawn(p.spawnRadius) end
                if p.creature then tile:setCreature(p.creature, p.spawnTime or 60) end
            end
            if args.borders then
                for _, p in ipairs(args.tiles) do map:getTile(p.x, p.y, p.z):borderize() end
            end
            for _,p in ipairs(args.tiles)do if p.wallize then map:getTile(p.x,p.y,p.z):wallize()end end
        end)
        app.refresh()
        return { changedTiles = #args.tiles, undoable = true, saved = false }
    end
    if name == 'rme_stop' then running = false; return { stopped = true } end
    error('Unknown tool: ' .. tostring(name))
end

approvedMap()
local previous = responseStore:load()
local lastId = previous and previous.id
local second = 0
local dialog = Dialog { title = 'Rookhaven MCP', onclose = function() running = false end }
dialog:label { text = 'Connected to the approved map copy. Changes remain undoable.' }
dialog:newrow():button { text = 'Stop MCP', onclick = function() running = false end }
dialog:show { wait = false }
while running and app.hasMap() do
    local request = requestStore:load()
    if request and request.id and request.id ~= lastId then
        lastId = request.id
        local ok, result = pcall(function()
            assert(type(request.expires) == 'number' and request.expires >= os.time(), 'Expired request; inspect before retrying')
            return dispatch(request.name, request.arguments or {})
        end)
        responseStore:save { id = request.id, ok = ok, result = ok and result or nil, error = not ok and tostring(result) or nil }
    end
    if second ~= os.time() then
        second = os.time()
        local ok, value = pcall(status)
        statusStore:save { connected = ok, updated = second, map = ok and value.map or nil }
    end
    app.yield()
    app.sleep(25)
end
statusStore:save { connected = false, updated = os.time() }
dialog:close()
