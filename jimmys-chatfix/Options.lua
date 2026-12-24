local _, ns = ...

local DELAYS = { 0, 5, 10, 15 }
local ROW_HEIGHT = 34
local NAME_X, CHECK_X, DELAY_X, TAB_X = 0, 240, 340, 440
local NAME_WIDTH, DELAY_WIDTH, TAB_WIDTH = 230, 80, 150

local panel = CreateFrame("Frame")
panel:Hide()

local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 7, -22)
title:SetText(ns.NAME)

local help = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
help:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
help:SetWidth(600)
help:SetJustifyH("LEFT")
help:SetText("Reloads selected Battle.net communities in chat for you, due to a bug I keep seeing where the community chat does not show up in in-game chat.")

local function CreateHeader(text, x)
	local header = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	header:SetPoint("TOPLEFT", 10 + x, -80)
	header:SetText(text)
end
CreateHeader("Community", NAME_X)
CreateHeader("Auto-Reload", CHECK_X)
CreateHeader("Delay (sec)", DELAY_X)
CreateHeader("Chat Tab", TAB_X)

local scroll = CreateFrame("ScrollFrame", nil, panel, "ScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 10, -100)
scroll:SetPoint("BOTTOMRIGHT", -30, 10)

local list = CreateFrame("Frame", nil, scroll)
list:SetSize(TAB_X + TAB_WIDTH, 1)
scroll:SetScrollChild(list)

local status = panel:CreateFontString(nil, "ARTWORK", "GameFontDisable")
status:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, -10)

local function GenerateDelayMenu(dropdown, root)
	local clubId = dropdown:GetParent().clubId
	for _, delay in ipairs(DELAYS) do
		root:CreateRadio(tostring(delay),
			function(value) return ns.Get(clubId, "delay") == value end,
			function(value) ns.Set(clubId, "delay", value) end,
			delay)
	end
end

local function GenerateTabMenu(dropdown, root)
	local clubId = dropdown:GetParent().clubId
	for _, tab in ipairs(ns.GetTabs()) do
		root:CreateRadio(tab.name,
			function(value) return ns.GetTargetTab(clubId) == value.index end,
			function(value) ns.SetTargetTab(clubId, value) end,
			tab)
	end
end

local function UpdateDelayEnabled(row)
	local enabled = ns.Get(row.clubId, "enabled")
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

	row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
	row.check:SetSize(26, 26)
	row.check:SetPoint("LEFT", CHECK_X + 22, 0)
	row.check:SetScript("OnClick", function(check)
		ns.Set(row.clubId, "enabled", check:GetChecked() and true or false)
		UpdateDelayEnabled(row)
	end)

	row.delay = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
	row.delay:SetPoint("LEFT", DELAY_X, 0)
	row.delay:SetWidth(DELAY_WIDTH)

	row.tab = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
	row.tab:SetPoint("LEFT", TAB_X, 0)
	row.tab:SetWidth(TAB_WIDTH)

	return row
end

local rows = {}

local function Refresh()
	local communities, ready = ns.GetCommunities()

	for index, community in ipairs(communities) do
		local row = rows[index] or CreateRow(index)
		rows[index] = row
		row.clubId = community.clubId
		row.name:SetText(community.name)
		row.check:SetChecked(ns.Get(community.clubId, "enabled"))
		row.delay:SetupMenu(GenerateDelayMenu)
		row.tab:SetupMenu(GenerateTabMenu)
		UpdateDelayEnabled(row)
		row:Show()
	end
	for index = #communities + 1, #rows do
		rows[index]:Hide()
	end
	list:SetHeight(math.max(1, #communities * ROW_HEIGHT))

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
for _, event in ipairs({ "INITIAL_CLUBS_LOADED", "CLUB_ADDED", "CLUB_REMOVED", "CLUB_UPDATED" }) do
	panel:RegisterEvent(event)
end

local category = Settings.RegisterCanvasLayoutCategory(panel, "jimmys-chatfix")
Settings.RegisterAddOnCategory(category)

SLASH_JIMMYSCHATFIX1 = "/jcf"
SlashCmdList.JIMMYSCHATFIX = function()
	if InCombatLockdown() then
		print(ns.NAME .. " options can't be opened in combat.")
		return
	end
	Settings.OpenToCategory(category:GetID())
end
