local _, ns = ...

local DELAYS = { 0, 5, 10, 15 }
local ROW_HEIGHT = 34
local NAME_X, NUMBER_X, CHECK_X, DELAY_X, TAB_X = 0, 180, 270, 365, 455
local NAME_WIDTH, NUMBER_WIDTH, DELAY_WIDTH, TAB_WIDTH = 170, 80, 75, 155
local NUMBER_MENU_HEIGHT = 300

local panel = CreateFrame("Frame")
panel:Hide()

local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 7, -22)
title:SetText(ns.NAME)

local help = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
help:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
help:SetWidth(600)
help:SetJustifyH("LEFT")
help:SetText("Reloads selected Battle.net communities in chat for you, due to a bug I keep seeing where the community chat does not show up in in-game chat. Say, whisper, party, raid and similar chats are always kept on your General tab; guild chat is left alone.")

local function CreateHeader(text, x)
	local header = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	header:SetPoint("TOPLEFT", 10 + x, -80)
	header:SetText(text)
end
CreateHeader("Channel", NAME_X)
CreateHeader("Number", NUMBER_X)
CreateHeader("Auto-Reload", CHECK_X)
CreateHeader("Delay (sec)", DELAY_X)
CreateHeader("Chat Tabs", TAB_X)

local scroll = CreateFrame("ScrollFrame", nil, panel, "ScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 10, -100)
scroll:SetPoint("BOTTOMRIGHT", -30, 10)

local list = CreateFrame("Frame", nil, scroll)
list:SetSize(TAB_X + TAB_WIDTH, 1)
scroll:SetScrollChild(list)

local status = panel:CreateFontString(nil, "ARTWORK", "GameFontDisable")
status:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, -10 - #ns.ZONE_CHANNELS * ROW_HEIGHT)

local rows = {}
local listComplete = false -- whether every channel that could own a number has a row

-- Returns the name of another channel that has this number. One that isn't listed any more, such as a
-- community you left, doesn't count: nobody could free its number.
local function GetOtherOwner(key, number)
	local owner = ns.GetNumberOwner(number)
	if not owner or owner == key then
		return nil
	end
	for _, row in ipairs(rows) do
		if row:IsShown() and row.channelKey == owner then
			return row.name:GetText()
		end
	end
	return not listComplete and "in use" or nil
end

local function GenerateNumberMenu(dropdown, root)
	local key = dropdown:GetParent().channelKey
	local function IsSelected(value) return (ns.Get(key, "number") or 0) == value end
	local function Select(value) ns.SetNumber(key, value > 0 and value or nil) end

	root:SetScrollMode(NUMBER_MENU_HEIGHT)
	root:CreateRadio("Auto", IsSelected, Select, 0)
	for number = 1, Constants.ChatFrameConstants.MaxChatChannels do
		local owner = GetOtherOwner(key, number)
		local text = owner and ("%d (%s)"):format(number, owner) or tostring(number)
		root:CreateRadio(text, IsSelected, Select, number):SetEnabled(not owner)
	end
end

local function GenerateDelayMenu(dropdown, root)
	local key = dropdown:GetParent().channelKey
	for _, delay in ipairs(DELAYS) do
		root:CreateRadio(tostring(delay),
			function(value) return ns.Get(key, "delay") == value end,
			function(value) ns.Set(key, "delay", value) end,
			delay)
	end
end

local function GenerateTabMenu(dropdown, root)
	local key = dropdown:GetParent().channelKey
	for _, tab in ipairs(ns.GetTabs()) do
		root:CreateCheckbox(tab.name,
			function(value) return ns.GetTargetTabs(key)[value.index] == true end,
			function(value) ns.ToggleTargetTab(key, value) end,
			tab)
	end
end

local function UpdateDelayEnabled(row)
	local enabled = ns.Get(row.channelKey, "enabled")
	row.delay:SetEnabled(enabled)
	row.delay:SetAlpha(enabled and 1 or 0.5)
end

local function CreateRow(index)
	local row = CreateFrame("Frame", nil, list)
	row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
	row:SetSize(TAB_X + TAB_WIDTH, ROW_HEIGHT)

	row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	row.name:SetPoint("LEFT", NAME_X, 0)
	row.name:SetWidth(NAME_WIDTH)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)

	row.number = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
	row.number:SetPoint("LEFT", NUMBER_X, 0)
	row.number:SetWidth(NUMBER_WIDTH)

	row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
	row.check:SetSize(26, 26)
	row.check:SetPoint("LEFT", CHECK_X + 22, 0)
	row.check:SetScript("OnClick", function(check)
		ns.Set(row.channelKey, "enabled", check:GetChecked() and true or false)
		UpdateDelayEnabled(row)
	end)

	row.delay = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
	row.delay:SetPoint("LEFT", DELAY_X, 0)
	row.delay:SetWidth(DELAY_WIDTH)

	row.tabs = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
	row.tabs:SetPoint("LEFT", TAB_X, 0)
	row.tabs:SetWidth(TAB_WIDTH)

	return row
end

local function Refresh()
	local communities, ready = ns.GetChannels()
	listComplete = ready

	local channels = {}
	for _, source in ipairs({ ns.ZONE_CHANNELS, communities }) do
		for _, channel in ipairs(source) do
			table.insert(channels, channel)
		end
	end

	for index, channel in ipairs(channels) do
		local row = rows[index] or CreateRow(index)
		rows[index] = row
		row.channelKey = channel.key
		row.name:SetText(channel.name)
		row.check:SetShown(not channel.isZone)
		row.delay:SetShown(not channel.isZone)
		row.tabs:SetShown(not channel.isZone)
		row.check:SetChecked(ns.Get(channel.key, "enabled"))
		row.delay:SetupMenu(GenerateDelayMenu)
		row.tabs:SetupMenu(GenerateTabMenu)
		UpdateDelayEnabled(row)
		row:Show()
	end
	for index = #channels + 1, #rows do
		rows[index]:Hide()
	end
	for index = 1, #channels do
		rows[index].number:SetupMenu(GenerateNumberMenu) -- needs every row filled in, to name the owners
	end
	list:SetHeight(math.max(1, #channels * ROW_HEIGHT))

	if ns.IsLocked() then
		status:SetText("The game hides community info during this encounter. Reopen this page afterwards.")
	elseif not ready then
		status:SetText("Loading communities...")
	else
		status:SetText("You are not in any communities.")
	end
	status:SetShown(#communities == 0)
end

panel:SetScript("OnShow", Refresh)
panel:SetScript("OnEvent", function()
	if panel:IsVisible() then
		Refresh()
	end
end)
for _, event in ipairs({ "INITIAL_CLUBS_LOADED", "CLUB_ADDED", "CLUB_REMOVED", "CLUB_UPDATED",
	"CLUB_STREAMS_LOADED", "CLUB_STREAM_ADDED", "CLUB_STREAM_REMOVED", "CLUB_STREAM_UPDATED" }) do
	panel:RegisterEvent(event)
end

local category = Settings.RegisterCanvasLayoutCategory(panel, "jimmys-chatfix")
Settings.RegisterAddOnCategory(category)

SLASH_JIMMYSCHATFIX1 = "/jcf"
SlashCmdList.JIMMYSCHATFIX = function(message)
	if strtrim(message):lower() == "status" then
		ns.PrintStatus()
		return
	end
	if InCombatLockdown() then
		print(ns.NAME .. " options can't be opened in combat.")
		return
	end
	Settings.OpenToCategory(category:GetID())
end
