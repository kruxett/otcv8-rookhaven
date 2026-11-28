-- Focused Lua regression for the real Cyclopedia house controller.
-- Run with LuaJIT from the repository root; no server or account writes.
local source=arg and arg[1] or 'modules/game_cyclopedia/tab/house/house.lua'
local methods={}
local function node(parent)
  local n={children={},checked=false,parent=parent}
  return setmetatable(n,{__index=function(self,key)
    if methods[key] then return methods[key] end
    local child=node(self);rawset(self,key,child);return child
  end})
end
function methods:getChildren()return self.children end
function methods:getChildByIndex(i)return self.children[i]end
function methods:getChildById(id)
  for _,child in ipairs(self.children)do if child.id==id then return child end end
end
function methods:destroyChildren()self.children={}end
function methods:destroy()
  if self.parent then for i,child in ipairs(self.parent.children)do if child==self then table.remove(self.parent.children,i);break end end end
end
function methods:setId(id)self.id=id end
function methods:getId()return self.id end
function methods:setChecked(value)self.checked=value end
function methods:isChecked()return self.checked end
function methods:setText(value)self.text=value end
function methods:setColoredText(value)self.text=value end
function methods:setVisible(value)self.visible=value end
function methods:show()self.visible=true end
function methods:hide()self.visible=false end
for _,name in ipairs({'setEnabled','setTooltip','setColor','setImageSource','setSize','addAnchor','setMarginBottom','setMarginLeft','clearOptions','addOption','setCurrentOptionByData'})do methods[name]=function()end end
local root=node()
local requests={}
local selected
Cyclopedia={}
controllerCyclopedia={ui=node()}
g_game={getLocalPlayer=function()return nil end}
g_resources={fileExists=function()return false end}
g_ui={loadUI=function()return root end,createWidget=function(_,parent)local child=node(parent);table.insert(parent.children,child);return child end}
HouseMarketUI={attach=function()end,detach=function()end,getFilters=function()return {status=0,sort='name',filter='all',townId=0}end,list=function()end,getData=function()return selected end,select=function(id)requests[#requests+1]=id end}
table.empty=function(t)return next(t)==nil end
assert(loadfile(source))()
showHouse()
local function data(id)
  return {id=id,name='Test house '..id,description='',rent=100,beds=1,sqm=20,size=20,visible=true,state=2,owner='Tenant',ownerName='Tenant',townName='Rookhaven',town='Rookhaven',rentPeriod='never',isOwner=false,bank=10}
end
Cyclopedia.House.Data={data(1),data(2),data(3)}
local list=root.ListBase.AuctionList
local function verify(id)
  local count=0
  for _,row in ipairs(list:getChildren())do
    assert(row:isChecked()==(row.data.id==id),'wrong highlight on house '..row.data.id..', expected '..tostring(id))
    if row:isChecked()then count=count+1 end
  end
  assert(count==(id and 1 or 0),'selection must be exclusive')
end
Cyclopedia.reloadHouseList();verify(1)
-- The engine supplies mousePos as the second onClick argument.
local second=list:getChildByIndex(2)
second.onClick(second,{x=80,y=120});verify(2)
assert(requests[#requests]==2,'real click must request the selected house, not enter hydrated rendering')
selected=data(2);selected.owner=1
Cyclopedia.applyNativeHouseDetail(selected,false);verify(2)
local before=#requests
Cyclopedia.reloadHouseList(true)
second=list:getChildById('2')
Cyclopedia.selectHouse(second,true,selected);verify(2)
assert(#requests==before,'restoring hydrated selection must not send a new request')
Cyclopedia.reloadHouseList();verify(2)
local third=list:getChildById('3');third.onClick(third,{x=90,y=200});verify(3)
third.onClick(third,{x=90,y=200});verify(3)
list:getChildById('1').onClick(list:getChildById('1'),{x=90,y=20});verify(1)
-- A refreshed page without the previous house falls back to its first entry.
Cyclopedia.House.Data={data(4),data(5)}
Cyclopedia.reloadHouseList();verify(4)
Cyclopedia.House.Data={};Cyclopedia.reloadHouseList();assert(#list:getChildren()==0,'empty list kept obsolete highlight')
print('HOUSE_SELECTION_OK: native click arguments, detail reply, hydrated rebuild without request, refresh, repeated click, switch back, page fallback and empty list')
