-- Policy checks for the actual connector. No editor, original map or server writes.
local source = arg and arg[1] or 'tools/rme-redux/connector.lua'
local function run(filename, requests, upperFloors)
    local stores, replies, tiles = {}, {}, {}
    local transactions, cursor, active = 0, 1, true
    stores['config.json'] = { map = 'C:/sandbox/copy.otbm', bounds = { minX = 1, maxX = 3, minY = 1, maxY = 3, z = 7 } }
    stores['config.json'].upperFloors = upperFloors
    stores['request.json'] = requests[1]
    local function tileAt(x, y, z)
        local key = x .. ',' .. y .. ',' .. z
        if not tiles[key] then
            local tile = { items = {}, houseId = 0 }
            function tile:addItem(id) self.items[#self.items + 1] = { id = id, uniqueId = 0, actionId = 0 } end
            function tile:removeItem(item) for i, value in ipairs(self.items) do if value == item then table.remove(self.items, i); break end end end
            function tile:applyBrush() return true end
            function tile:borderize() end
            function tile:wallize() end
            function tile:setCreature(name, time) self.creature = { name = name, spawnTime = time } end
            function tile:setSpawn(radius) self.spawn = { radius = radius } end
            function tile:removeCreature() self.creature = nil end
            function tile:removeSpawn() self.spawn = nil end
            tiles[key] = setmetatable(tile, {
                __index = function(self, key) if key == 'ground' then return self._ground end end,
                __newindex = function(self, key, value) if key == 'ground' then rawset(self, '_ground', { id = value }) else rawset(self, key, value) end end
            })
        end
        return tiles[key]
    end
    local map = { filename = filename, tileCount = 1, width = 100, height = 100, hasChanged = false }
    function map:getOrCreateTile(x, y, z) return tileAt(x, y, z) end
    function map:getTile(x, y, z) return tiles[x .. ',' .. y .. ',' .. z] end
    app = {
        version = 'test', map = map, hasMap = function() return active end,
        storage = function(name) return {
            load = function() return stores[name] end,
            save = function(_, value) stores[name] = value; if name == 'response.json' then replies[#replies + 1] = value end end
        } end,
        transaction = function(_, fn) transactions = transactions + 1; fn() end,
        refresh = function() end, sleep = function() end,
        yield = function() cursor = cursor + 1; stores['request.json'] = requests[cursor]; if not requests[cursor] then active = false end end
    }
    Items = { getMaxId = function() return 9999 end, exists = function(id) return id == 100 or id == 4526 end }
    Brushes = { get = function(name) if name == 'grass' then return { type = 'ground' } end end }
    creatureExists = function(name) return name == 'Rat' end
    Dialog = function()
        local dialog = {}
        for _, key in ipairs({ 'label', 'newrow', 'button', 'show', 'close' }) do dialog[key] = function(self) return self end end
        return dialog
    end
    local ok, err = pcall(assert(loadfile(source)))
    return { ok = ok, error = err, replies = replies, tiles = tiles, transactions = transactions }
end
local function request(id, tiles, expires)
    return { id = id, name = 'rme_edit_tiles', expires = expires or os.time() + 30, arguments = { tiles = tiles } }
end
local good = { x = 2, y = 2, z = 7, ground = 4526, items = { 100 } }
local forbidden = run('C:/server/original.otbm', { request('original', { good }) })
assert(not forbidden.ok and forbidden.transactions == 0 and next(forbidden.tiles) == nil, 'original map was not refused')
local mixed = run('C:/sandbox/copy.otbm', { request('mixed', { good, { x = 4, y = 2, z = 7, ground = 4526 } }) })
assert(mixed.ok and not mixed.replies[1].ok and mixed.transactions == 0 and next(mixed.tiles) == nil, 'partial request mutated before bounds validation')
local expired = run('C:/sandbox/copy.otbm', { request('expired', { good }, os.time() - 1) })
assert(not expired.replies[1].ok and expired.transactions == 0, 'expired edit was replayed')
local unknown = run('C:/sandbox/copy.otbm', { request('bad-item', { { x = 2, y = 2, z = 7, ground = 4526, items = { 999 } } }) })
assert(not unknown.replies[1].ok and unknown.transactions == 0, 'unknown item mutated map')
local valid = run('C:/sandbox/copy.otbm', { request('once', { good }), request('once', { good }) })
assert(valid.ok and valid.transactions == 1 and #valid.replies == 1, 'duplicate request reapplied')
assert(valid.tiles['2,2,7'].ground.id == 4526 and #valid.tiles['2,2,7'].items == 1, 'valid edit failed')
local badCreature = run('C:/sandbox/copy.otbm', { request('bad-creature', { good, { x = 1, y = 1, z = 7, creature = 'Unknown' } }) })
assert(not badCreature.replies[1].ok and badCreature.transactions == 0, 'unknown creature partially mutated map')
local badRadius = run('C:/sandbox/copy.otbm', { request('bad-radius', { { x = 2, y = 2, z = 7, creature = 'Rat', spawnRadius = 100 } }) })
assert(not badRadius.replies[1].ok and badRadius.transactions == 0, 'unbounded spawn radius accepted')
local rats = run('C:/sandbox/copy.otbm', { request('rat', { { x = 2, y = 2, z = 7, creature = 'Rat', spawnRadius = 2, spawnTime = 60 } }) })
assert(rats.replies[1].ok and rats.tiles['2,2,7'].creature.name == 'Rat' and rats.tiles['2,2,7'].spawn.radius == 2, 'rat spawn failed')
local removal = run('C:/sandbox/copy.otbm', {
 request('add', {{x=2,y=2,z=7,creature='Rat',spawnRadius=2}}),
 request('wrong', {{x=2,y=2,z=7,removeCreature='Wolf',removeSpawn=true}}),
 request('remove', {{x=2,y=2,z=7,removeCreature='Rat',removeSpawn=true}})
})
assert(removal.replies[1].ok and not removal.replies[2].ok and removal.replies[3].ok and removal.transactions==2, 'expected-name removal guard failed')
assert(not removal.tiles['2,2,7'].creature and not removal.tiles['2,2,7'].spawn,'spawn removal failed')
local scan = run('C:/sandbox/copy.otbm', {{id='scan',name='rme_scan_area',expires=os.time()+30,arguments={minX=0,maxX=65535,minY=0,maxY=1,z=7}}})
assert(not scan.replies[1].ok and scan.transactions==0 and next(scan.tiles)==nil,'unbounded scan accepted or mutated map')
local wrongFloor=run('C:/sandbox/copy.otbm',{request('floor6',{{x=2,y=2,z=6,ground=4526}})})
assert(not wrongFloor.replies[1].ok and wrongFloor.transactions==0,'unapproved upper floor edited')
local roof=run('C:/sandbox/copy.otbm',{
 request('roof',{{x=2,y=2,z=6,ground=4526}}),
 request('outside-roof',{{x=3,y=2,z=6,ground=4526}})
},{{minX=2,maxX=2,minY=2,maxY=2,z=6}})
assert(roof.replies[1].ok and not roof.replies[2].ok and roof.transactions==1,'roof rectangle not enforced')
local selective=run('C:/sandbox/copy.otbm',{
 request('items',{{x=2,y=2,z=7,ground=4526,items={100,4526}}}),
 request('missing',{{x=2,y=2,z=7,removeItems={999}}}),
 request('remove-item',{{x=2,y=2,z=7,removeItems={100}}})
})
assert(selective.replies[1].ok and not selective.replies[2].ok and selective.replies[3].ok and selective.transactions==2,'selective removal validation failed')
assert(selective.tiles['2,2,7'].ground.id==4526 and #selective.tiles['2,2,7'].items==1 and selective.tiles['2,2,7'].items[1].id==4526,'selective removal damaged unrelated content')
print('RME_CONNECTOR_POLICY_OK: original refused, complete bounds/item validation before mutation, expiry, valid edit, duplicate suppression')
