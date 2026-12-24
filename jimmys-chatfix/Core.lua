local ADDON_NAME, ns = ...

local GENERAL_TAB = 1
local CLUBS_TIMEOUT = 30 -- seconds to wait for the community list after a UI load
local MAX_ATTEMPTS = 15 -- one per second, per community

local DEFAULTS = { enabled = false, delay = 0 }

local clubsLoaded = false
local currentRun = 0 -- a new loading screen replaces any reload still in progress

ns.NAME = "|cffa335eejimmys-chatfix|r"

-- Settings are account-wide and keyed by club ID. `tab` is a chat tab name; nil means General.
function ns.Get(clubId, key)
	local entry = JimmysChatfixDB.communities[tostring(clubId)]
	if entry and entry[key] ~= nil then
		return entry[key]
	end
	return DEFAULTS[key]
end

function ns.Set(clubId, key, value)
	local id = tostring(clubId)
	JimmysChatfixDB.communities[id] = JimmysChatfixDB.communities[id] or {}
	JimmysChatfixDB.communities[id][key] = value
end

-- The game hides community data from addons during some encounters.
function ns.IsLocked()
	return C_ChatInfo.InChatMessagingLockdown()
end

-- Returns the non-guild communities sorted by name, and whether the game has loaded the list yet.
function ns.GetCommunities()
	local communities = {}
	if ns.IsLocked() then
		return communities, false
	end

	-- pcall: club functions can't be used until the game has initialized clubs.
	local ok, clubs = pcall(C_Club.GetSubscribedClubs)
	if not ok or not clubs then
		return communities, false
	end

	for _, club in ipairs(clubs) do
		if club.clubType ~= Enum.ClubType.Guild then
			table.insert(communities, { clubId = club.clubId, name = club.name, clubType = club.clubType })
		end
	end
	table.sort(communities, function(a, b) return a.name:lower() < b.name:lower() end)
	return communities, clubsLoaded or #clubs > 0
end

-- Same tabs Blizzard offers for communities: General and custom tabs, not Combat Log or Voice.
function ns.GetTabs()
	local tabs = {}
	for index = 1, Constants.ChatFrameConstants.MaxChatWindows do
		local allowed = index == GENERAL_TAB or not FCF_IsChatWindowIndexReserved(index)
		if allowed and (index == GENERAL_TAB or FCF_IsChatWindowIndexActive(index)) then
			local name = FCF_GetChatWindowInfo(index)
			if not name or name == "" then
				name = index == GENERAL_TAB and GENERAL or CHAT_NAME_TEMPLATE:format(index)
			end
			table.insert(tabs, { index = index, name = name })
		end
	end
	return tabs
end

-- Falls back to General when this character doesn't have the saved tab.
function ns.GetTargetTab(clubId)
	local saved = ns.Get(clubId, "tab")
	if saved then
		for _, tab in ipairs(ns.GetTabs()) do
			if tab.index ~= GENERAL_TAB and tab.name == saved then
				return tab.index
			end
		end
	end
	return GENERAL_TAB
end

function ns.SetTargetTab(clubId, tab)
	ns.Set(clubId, "tab", tab.index ~= GENERAL_TAB and tab.name or nil)
end

local function WindowHasChannel(index, channelName)
	if _G["ChatFrame" .. index]:ContainsChannel(channelName) then
		return true
	end
	local saved = { GetChatWindowChannels(index) } -- name1, zone1, name2, zone2, ...
	for i = 1, #saved, 2 do
		if saved[i] == channelName then
			return true
		end
	end
	return false
end

local function IsInAnyWindow(channelName)
	for index = 1, Constants.ChatFrameConstants.MaxChatWindows do
		if WindowHasChannel(index, channelName) then
			return true
		end
	end
	return false
end

-- The community's channels already shown in chat, or its General channel if there are none.
local function FindStreams(clubId)
	local registered, general = {}, {}
	for _, stream in ipairs(C_Club.GetStreams(clubId) or {}) do
		local channelName = ChatFrameUtil.GetCommunitiesChannelName(clubId, stream.streamId)
		local entry = {
			id = stream.streamId,
			channelName = channelName,
			isNew = not ChatFrameUtil.GetCommunitiesChannel(clubId, stream.streamId),
		}
		if IsInAnyWindow(channelName) then
			table.insert(registered, entry)
		elseif stream.streamType == Enum.ClubStreamType.General then
			table.insert(general, entry)
		end
	end
	return #registered > 0 and registered or general
end

local function ReloadStream(community, stream, targetIndex)
	local clubId = community.clubId
	if not ChatFrameUtil.GetCommunitiesChannel(clubId, stream.id) and not ChatFrameUtil.CanAddChannel() then
		return false
	end

	C_Club.AddClubStreamChatChannel(clubId, stream.id)
	local channel = ChatFrameUtil.GetCommunitiesChannel(clubId, stream.id)
	if not channel then
		return false -- not joined yet, so leave the chat tabs alone and try again
	end

	-- Not ChatFrameUtil.AddNewCommunitiesChannel: it resets custom channel colors every time.
	if stream.isNew and community.clubType == Enum.ClubType.BattleNet then
		ChangeChatColor(channel, BATTLENET_FONT_COLOR:GetRGB())
		stream.isNew = false
	end

	for index = 1, Constants.ChatFrameConstants.MaxChatWindows do
		if WindowHasChannel(index, stream.channelName) then
			_G["ChatFrame" .. index]:RemoveChannel(stream.channelName)
		end
	end

	local target = _G["ChatFrame" .. targetIndex]
	target:AddChannel(stream.channelName)
	return target:ContainsChannel(stream.channelName)
end

local function ReloadCommunity(community)
	-- Kept between attempts, since a failed attempt can leave a channel in no window.
	if not community.streams or #community.streams == 0 then
		community.streams = FindStreams(community.clubId)
	end

	local targetIndex = ns.GetTargetTab(community.clubId)
	local done = #community.streams > 0
	for _, stream in ipairs(community.streams) do
		if not stream.done then
			stream.done = ReloadStream(community, stream, targetIndex)
			done = done and stream.done
		end
	end
	return done
end

local function ReloadAll(communities, startTime, run)
	local pending = #communities
	local failed = {}

	local function Finish(community, success)
		if not success then
			table.insert(failed, community.name)
		end
		pending = pending - 1
		if pending > 0 then
			return
		end
		if #failed == 0 then
			print("All selected channels have been reloaded")
		else
			print(ns.NAME .. " could not reload: " .. table.concat(failed, ", "))
		end
	end

	for _, community in ipairs(communities) do
		local attempts = 0
		local function Attempt()
			if run ~= currentRun then
				return
			end
			if ns.IsLocked() then
				C_Timer.After(2, Attempt)
				return
			end
			attempts = attempts + 1
			if ReloadCommunity(community) then
				Finish(community, true)
			elseif attempts >= MAX_ATTEMPTS then
				Finish(community, false)
			else
				C_Timer.After(1, Attempt)
			end
		end

		local delay = ns.Get(community.clubId, "delay")
		C_Timer.After(math.max(0, startTime + delay - GetTime()), Attempt)
	end
end

local function OnUILoaded()
	currentRun = currentRun + 1
	local run = currentRun
	print(ns.NAME .. " Addon Loaded... type /jcf to manage addon")

	local anyEnabled = false
	for _, entry in pairs(JimmysChatfixDB.communities) do
		anyEnabled = anyEnabled or entry.enabled
	end
	if not anyEnabled then
		print("No Channels Set to Reload")
		return
	end

	local startTime = GetTime()
	local waited = 0
	local function WaitForClubs()
		if run ~= currentRun then
			return
		end
		if ns.IsLocked() then
			C_Timer.After(2, WaitForClubs)
			return
		end

		local communities, ready = ns.GetCommunities()
		if not ready and waited < CLUBS_TIMEOUT then
			waited = waited + 1
			C_Timer.After(1, WaitForClubs)
			return
		end

		local selected = {}
		for _, community in ipairs(communities) do
			if ns.Get(community.clubId, "enabled") then
				table.insert(selected, community)
			end
		end
		if #selected == 0 then
			print("No Channels Set to Reload")
			return
		end
		print("Selected channels reloading according to delay setting...")
		ReloadAll(selected, startTime, run)
	end
	WaitForClubs()
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("INITIAL_CLUBS_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(_, event, addonName)
	if event == "ADDON_LOADED" then
		if addonName == ADDON_NAME then
			JimmysChatfixDB = JimmysChatfixDB or {}
			JimmysChatfixDB.communities = JimmysChatfixDB.communities or {}
			events:UnregisterEvent("ADDON_LOADED")
		end
	elseif event == "INITIAL_CLUBS_LOADED" then
		clubsLoaded = true
	elseif event == "PLAYER_ENTERING_WORLD" then
		OnUILoaded() -- fires after every loading screen: login, /reload and zoning
	end
end)
