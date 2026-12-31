-- Differences between MacroQuest and the Hailstone client. See docs/HAILSTONE-COMPAT.md.
-- On MacroQuest every function here keeps the original behavior, and client.ImGui is MacroQuest's own ImGui.
local mq    = require('mq')
local ImGui = require('ImGui')

local client = { _version = '0.1', }

local isHailstone
---@return boolean @Returns true when running on the Hailstone client.
function client.isHailstone()
    if isHailstone == nil then
        local ok, nativeNameplateManager = pcall(function()
            return mq.TLO.Hailstone.NativeNameplateManager()
        end)
        isHailstone = ok and type(nativeNameplateManager) == 'boolean'
    end
    return isHailstone
end

---Load a module which may not exist on this client. Errors inside a module that does exist still propagate.
---@param name string
---@return any|nil
function client.optional(name)
    local ok, result = pcall(require, name)
    if ok then return result end
    if type(result) == 'string' and result:find("module '" .. name .. "' not found", 1, true) then return nil end
    error(result, 0)
end

------------------------------------
--      Files and paths
------------------------------------

---Hailstone puts text such as "[] " in front of some server names. It is left out of folder names,
---so that they match the folders MacroQuest uses.
---@param server string
---@return string
function client.serverFolder(server)
    if not client.isHailstone() then return server end
    return (server:gsub('^%[[^%]]*%][ _]*', ''))
end

---Hailstone scripts may only write below mq.configDir, so the databases are kept there instead of in resources.
---@return string
function client.databaseDir()
    if client.isHailstone() then return mq.configDir end
    return mq.TLO.MacroQuest.Path('resources')() .. "/"
end

---@param path string
---@return boolean
function client.fileExists(path)
    if client.isHailstone() then
        return require('lfs').attributes(path, 'mode') == 'file'
    end
    return require('mq.Utils').File.Exists(path)
end

---Hailstone delivers every number in an actor message as a decimal, which prints as "123.0".
---Turn whole numbers back into integers.
---@param value any
---@return any
function client.integers(value)
    if not client.isHailstone() then return value end
    if type(value) == 'number' then
        return math.tointeger and math.tointeger(value) or value
    elseif type(value) == 'table' then
        local copy = {}
        for k, v in pairs(value) do copy[client.integers(k)] = client.integers(v) end
        return copy
    end
    return value
end

------------------------------------
--      Game commands
------------------------------------

---Wait until a character is in game. The modules read its name, server and class while they load.
function client.waitUntilInGame()
    local function inGame()
        return mq.TLO.MacroQuest.GameState() == 'INGAME' and mq.TLO.Me.Class.ShortName() ~= nil
    end
    if inGame() then return end
    print('\ay[LootNScoot]\ax Waiting for a character to be in game.')
    while not inGame() do mq.delay(250) end
end

---Me is NULL on Hailstone while zoning, and GameState stays INGAME. Wait until the character is back.
function client.waitForCharacter()
    while client.isHailstone() and not mq.TLO.Me() and mq.TLO.MacroQuest.GameState() == 'INGAME' do
        mq.delay(50)
    end
end

---Loot everything from the open loot window. Hailstone has no /lootall.
function client.lootAll()
    if not client.isHailstone() then
        mq.cmdf('/lootall')
        return
    end
    mq.cmdf('/nomodkey /notify LootWnd LW_LootAllButton leftmouseup')
    mq.delay(2000, function()
        return mq.TLO.Window('ConfirmationDialogBox').Open() or not mq.TLO.Window('LootWnd').Open()
    end)
    if mq.TLO.Window('ConfirmationDialogBox').Open() then
        mq.cmdf('/nomodkey /notify ConfirmationDialogBox Yes_Button leftmouseup')
    end
end

---Hailstone has no /drop.
---@return boolean @Returns true if the cursor item can be dropped on the ground.
function client.canDrop()
    return not client.isHailstone()
end

---Select a row in the merchant's item list. Hailstone has no Window.Select.
---@param row number
function client.selectMerchantRow(row)
    if client.isHailstone() then
        mq.cmdf('/nomodkey /notify MerchantWnd MW_ItemList listselect %s', row)
    else
        mq.TLO.Window("MerchantWnd/MW_ItemList").Select(row)()
    end
end

---Set the amount in the quantity window. Hailstone has no Window.SetText.
---@param quantity number
function client.setQuantity(quantity)
    if client.isHailstone() then
        mq.cmdf('/nomodkey /notify QuantityWnd QTYW_Slider newvalue %s', quantity)
    else
        mq.TLO.Window("QuantityWnd/QTYW_SliderInput").SetText(tostring(quantity))()
    end
end

---Hailstone has no Item.CanUse. There, check the item's classes, races and required level.
---@param item MQItem
---@return boolean
function client.canUse(item)
    if not client.isHailstone() then return item.CanUse() or false end
    if (item.RequiredLevel() or 0) > (mq.TLO.Me.Level() or 0) then return false end

    local numClasses, myClass = item.Classes() or 0, mq.TLO.Me.Class.ShortName()
    local classOk = numClasses >= 16
    for i = 1, classOk and 0 or numClasses do
        if item.Class(i).ShortName() == myClass then classOk = true end
    end
    if not classOk then return false end

    local numRaces, myRace = item.Races() or 0, mq.TLO.Me.Race.Name()
    local raceOk = numRaces >= 15
    for i = 1, raceOk and 0 or numRaces do
        if item.Race(i).Name() == myRace then raceOk = true end
    end
    return raceOk
end

---@return boolean
function client.isInvis()
    if mq.TLO.Me.Invis(1)() or mq.TLO.Me.Invis(2)() or mq.TLO.Me.Invis(3)() then return true end
    return client.isHailstone() and mq.TLO.Me.Invis() == true
end

---Show an item link. Hailstone has no /executelink, but opens an item's display by its ID.
---@param link string
function client.showItemLink(link)
    if not client.isHailstone() then
        mq.cmdf('/executelink %s', link)
        return
    end
    link = tostring(link)
    local name = client.plainText(link)
    local parsed = mq.ParseItemLink and mq.ParseItemLink(link)
    -- a name without link data can only be looked up when the item is at hand
    local itemID = parsed and parsed.itemID or mq.TLO.FindItem('=' .. name).ID() or mq.TLO.Corpse.Item('=' .. name).ID()
    local hailstone = client.optional('hailstone')
    if (itemID or 0) > 0 and hailstone and hailstone.inspect_item then
        hailstone.inspect_item(itemID, parsed and parsed.sockets)
        return
    end
    printf('\ay[LootNScoot]\ax Cannot show the details of %s, because its link is not known.', name)
end

---Tell the other characters something with MQ2DanNet. Without it the message is only shown here, by the caller.
---@param message string
---@param ... any
function client.popAll(message, ...)
    if client.isHailstone() then return end
    mq.cmdf('/dg /pop ' .. message, ...)
end

---@param channel string
---@return boolean @Returns true if the channel belongs to MQ2DanNet or MQ2EQBC, which Hailstone doesn't have.
function client.isMissingChannel(channel)
    if not client.isHailstone() then return false end
    channel = tostring(channel):lower()
    return channel:find('^dg') ~= nil or channel:find('^dex') ~= nil or channel:find('^bc') ~= nil
end

---Remove color codes and item link data from text.
---@param text string
---@return string
function client.plainText(text)
    text = tostring(text)
    if mq.StripTextLinks then text = mq.StripTextLinks(text) end
    return (text:gsub('\a#%x%x%x%x%x%x', ''):gsub('\a%-?%a', ''))
end

------------------------------------
--      ImGui
------------------------------------

local fallbacks = {}
local intEdits = {}
local drawnCell

---Text in place of icons from the EverQuest icon sheets, by cell
local cellText = { [144] = 'p', [145] = 'g', [146] = 's', [147] = 'c', [3994] = 'Yes', [3995] = 'No', }

---@return table @Returns the animation for item icons, or a stand-in where the client has none.
function client.itemIcons()
    if mq.FindTextureAnimation then return mq.FindTextureAnimation('A_DragItem') end
    return { SetTextureCell = function(_, cell) drawnCell = cell end, }
end

function fallbacks.DrawTextureAnimation()
    ImGui.Text(cellText[drawnCell] or require('mq.Icons').FA_CUBE)
end

function fallbacks.ArrowButton(id, direction)
    return ImGui.Button((id:find('Previous') and '<' or '>') .. id)
end

function fallbacks.RadioButton(label, active)
    return ImGui.Button((active and '(' .. label .. ')' or ' ' .. label .. ' ') .. '###radio' .. label)
end

function fallbacks.TextUnformatted(text) ImGui.Text('%s', text) end

function fallbacks.HelpMarker(text)
    ImGui.TextDisabled('(?)')
    if ImGui.IsItemHovered() then
        ImGui.BeginTooltip()
        ImGui.Text('%s', text)
        ImGui.EndTooltip()
    end
end

-- A menu button, since there is no menu bar to put the menus in
function fallbacks.BeginMenuBar()
    if ImGui.Button('Menu##menubar') then ImGui.OpenPopup('##menubar_popup') end
    return ImGui.BeginPopup('##menubar_popup')
end

function fallbacks.EndMenuBar() ImGui.EndPopup() end

-- Keeps the text while it is being edited, and returns a new value only once the text is a whole number
function fallbacks.InputInt(label, value)
    value = value or 0
    local edit = intEdits[label]
    if not edit or edit.value ~= value then
        edit = { value = value, text = client.plainText(client.integers(value)), }
        intEdits[label] = edit
    end
    edit.text = ImGui.InputText(label, edit.text)
    local number = edit.text:match('^%s*%-?%d+%s*$') and tonumber(edit.text)
    if number then edit.value = number end
    return edit.value, edit.value ~= value
end

function fallbacks.GetStyle() return { ItemSpacing = { x = 8, y = 4, }, } end

function fallbacks.GetFrameHeightWithSpacing() return 24 end

function fallbacks.GetColumnWidth() return (ImGui.GetContentRegionAvail()) end

function fallbacks.GetWindowWidth()
    return ImGui.GetCursorPosX() + (ImGui.GetContentRegionAvail())
end

local MAX_CONSOLE_LINES = 500
fallbacks.ConsoleWidget = {
    new = function(id)
        local lines = {}
        return {
            autoScroll = true,
            AppendText = function(_, text, ...)
                if select('#', ...) > 0 then text = string.format(text, ...) end
                lines[#lines + 1] = client.plainText(text)
                if #lines > MAX_CONSOLE_LINES then table.remove(lines, 1) end
            end,
            Clear = function() lines = {} end,
            Render = function(self)
                if ImGui.BeginChild(id) then
                    for _, line in ipairs(lines) do ImGui.TextWrapped('%s', line) end
                    if self.autoScroll and ImGui.SetScrollHereY then ImGui.SetScrollHereY(1) end
                end
                ImGui.EndChild()
            end,
        }
    end,
}

-- Functions which Hailstone has, but which don't take or return the same values as MacroQuest's
local adapters = {}

---@return number|nil, number|nil @Returns the two numbers of an ImVec2, or the numbers given
local function xy(x, y)
    if type(x) == 'table' then return x.x, x.y end
    return x, y
end

-- Hailstone returns only whether the window is visible when no open value is given
function adapters.Begin(name, open, flags)
    if open ~= nil then return ImGui.Begin(name, open, flags) end
    local visible = ImGui.Begin(name, nil, flags)
    return visible, visible
end

function adapters.PushStyleVar(index, x, y)
    x, y = xy(x, y)
    if y == nil then return ImGui.PushStyleVar(index, x) end
    return ImGui.PushStyleVar(index, x, y)
end

function adapters.BeginTable(id, columns, flags, width, height)
    width, height = xy(width, height)
    return ImGui.BeginTable(id, columns, flags or 0, width or 0, height or 0)
end

-- Hailstone takes whether to draw a border where MacroQuest takes child flags
function adapters.BeginChild(id, width, height, childFlags, windowFlags)
    if type(width) == 'table' then
        childFlags, windowFlags = height, childFlags
        width, height = xy(width)
    end
    return ImGui.BeginChild(id, width or 0, height or 0, childFlags ~= nil and childFlags ~= 0, windowFlags or 0)
end

-- Hailstone takes (label, selected, enabled, shortcut) and returns only whether it was pressed
function adapters.MenuItem(label, shortcut, selected, enabled)
    selected = selected and true or false
    local pressed = ImGui.MenuItem(label, selected, enabled ~= false, shortcut or '')
    if pressed then selected = not selected end
    return pressed, selected
end

-- An unset value is an unchecked box
function adapters.Checkbox(label, value) return ImGui.Checkbox(label, value and true or false) end

function adapters.BeginPopupContextItem(id) return ImGui.BeginPopupContextItem(id or '##item_popup') end

function adapters.BeginPopupContextWindow(id) return ImGui.BeginPopupContextWindow(id or '##window_popup') end

---MacroQuest's ImGui, with stand-ins for the functions this client doesn't have or which work differently
client.ImGui = ImGui
if client.isHailstone() then
    for name, fallback in pairs(fallbacks) do
        if ImGui[name] == nil then adapters[name] = fallback end
    end
    client.ImGui = setmetatable(adapters, { __index = ImGui, })
end

---An ImGui enum in which the flags that this client doesn't have are 0
---@param enum table|nil
---@param defaults table|nil Values for an enum this client doesn't have
---@return table
function client.flags(enum, defaults)
    if not client.isHailstone() then return enum end
    enum = enum or defaults
    return setmetatable({}, { __index = function(_, name) return enum and enum[name] or 0 end, })
end

---@return table @Returns ImGuiKey, which Hailstone keeps in its ImGui table
function client.keys()
    return ImGuiKey or ImGui.Key
end

---@param text string|number
function client.copyText(text)
    if ImGui.LogToClipboard then
        ImGui.LogToClipboard()
        ImGui.LogText(text)
        ImGui.LogFinish()
    elseif ImGui.SetClipboardText then
        ImGui.SetClipboardText(tostring(text))
    end
end

return client
