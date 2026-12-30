local ADDON_NAME, ns = ...

local GENERAL_TAB = 1
local GENERAL_KEY = "@general" -- saved in place of the tab name, which can be renamed
local CLUBS_TIMEOUT = 30 -- seconds to wait for the community list after a UI load
local MAX_ATTEMPTS = 15 -- one per second, per channel

-- Everyday chats kept on the General tab. Guild and officer chat are deliberately left alone.
local NORMAL_CHATS = {
	"SAY", "EMOTE", "YELL", "WHISPER", "BN_WHISPER",
	"PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER", "RAID_WARNING",
	"INSTANCE_CHAT", "INSTANCE_CHAT_LEADER",
}

-- The game's own channels: only their number can be set. IDs are the same in every language.
ns.ZONE_CHANNELS = {
	{ key = "@zone:1", name = GENERAL, isZone = true },
	{ key = "@zone:2", name = TRADE, isZone = true },
}

local DEFAULTS = { enabled = false, delay = 0 }

local clubsLoaded = false
local currentRun = 0 -- a new loading screen replaces any reload still in progress
local numbersQueued = false
local settledLayout -- the channel layout ApplyNumbers last finished with
local numberWarnings = {}

ns.NAME = "|cffa335eejimmys-chatfix|r"

-- Settings are account-wide and keyed by channel name ("Community:<clubId>:<streamId>").
-- `tabs` is a set of chat tab names; nil means General.
function ns.Get(channelKey, setting)
	local entry = JimmysChatfixDB.channels[channelKey]
	if entry and entry[setting] ~= nil then
		return entry[setting]
	end
	return DEFAULTS[setting]
end

function ns.Set(channelKey, setting, value)
	JimmysChatfixDB.channels[channelKey] = JimmysChatfixDB.channels[channelKey] or {}
	JimmysChatfixDB.channels[channelKey][setting] = value
end

-- The game hides community data from addons during some encounters.
function ns.IsLocked()
	return C_ChatInfo.InChatMessagingLockdown()
end

-- v0.0.2 and earlier saved one entry per community; move it to the community's General channel.
local function MigrateCommunity(clubId, channelKey)
	local old = JimmysChatfixDB.communities and JimmysChatfixDB.communities[tostring(clubId)]
	if old then
		JimmysChatfixDB.channels[channelKey] = {
			enabled = old.enabled,
			delay = old.delay,
			tabs = old.tab and { [old.tab] = true },
		}
		JimmysChatfixDB.communities[tostring(clubId)] = nil
	end
end

-- Returns every channel of the non-guild communities, and whether the game has loaded them all yet.
function ns.GetChannels()
	local channels = {}
	if ns.IsLocked() then
		return channels, false
	end

	-- pcall: club functions can't be used until the game has initialized clubs.
	local ok, clubs = pcall(C_Club.GetSubscribedClubs)
	if not ok or not clubs then
		return channels, false
	end

	local ready = clubsLoaded or #clubs > 0
	for _, club in ipairs(clubs) do
		if club.clubType ~= Enum.ClubType.Guild then
			local streams = C_Club.GetStreams(club.clubId) or {}
			ready = ready and #streams > 0 -- every community has at least a General channel
			local community = club.shortName
			if not community or community == "" then
				community = club.name
			end
			for _, stream in ipairs(streams) do
				local key = ChatFrameUtil.GetCommunitiesChannelName(club.clubId, stream.streamId)
				local isGeneral = stream.streamType == Enum.ClubStreamType.General
				if isGeneral then
					MigrateCommunity(club.clubId, key)
				end
				table.insert(channels, {
					key = key,
					clubId = club.clubId,
					streamId = stream.streamId,
					clubType = club.clubType,
					community = community,
					isGeneral = isGeneral,
					name = community .. " - " .. stream.name,
				})
			end
		end
	end

	table.sort(channels, function(a, b)
		if a.community:lower() ~= b.community:lower() then
			return a.community:lower() < b.community:lower()
		elseif a.clubId ~= b.clubId then
			return tostring(a.clubId) < tostring(b.clubId)
		elseif a.isGeneral ~= b.isGeneral then
			return a.isGeneral
		end
		return a.name:lower() < b.name:lower()
	end)
	return channels, ready
end

local function GetEnabledChannels()
	local channels, ready = ns.GetChannels()
	local enabled = {}
	for _, channel in ipairs(channels) do
		if ns.Get(channel.key, "enabled") then
			table.insert(enabled, channel)
		end
	end
	return enabled, ready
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

local function TabKey(tab)
	return tab.index == GENERAL_TAB and GENERAL_KEY or tab.name
end

-- Set of chat window indexes. Falls back to General when this character has none of the saved tabs.
function ns.GetTargetTabs(channelKey)
	local saved = ns.Get(channelKey, "tabs") or {}
	local targets = {}
	for _, tab in ipairs(ns.GetTabs()) do
		if saved[TabKey(tab)] then
			targets[tab.index] = true
		end
	end
	if not next(targets) then
		targets[GENERAL_TAB] = true
	end
	return targets
end

function ns.ToggleTargetTab(channelKey, tab)
	local targets = ns.GetTargetTabs(channelKey)
	local tabs = {}
	for name in pairs(ns.Get(channelKey, "tabs") or {}) do
		tabs[name] = true -- keeps tabs that only exist on other characters
	end
	if targets[GENERAL_TAB] then
		tabs[GENERAL_KEY] = true -- it may only be the fallback so far
	end
	tabs[TabKey(tab)] = not targets[tab.index] or nil
	ns.Set(channelKey, "tabs", next(tabs) and tabs or nil)
end

-- Everything joined, including channels that are inactive here (such as Trade outside a city).
local function GetLayout()
	local slots, names, parts = {}, {}, {}
	local list = { GetChannelList() } -- number1, name1, disabled1, number2, ...
	for i = 1, #list, 3 do
		local number, name = list[i], list[i + 1]
		local info = C_ChatInfo.GetChannelInfoFromIdentifier(name)
		local key = info and info.zoneChannelID > 0 and "@zone:" .. info.zoneChannelID or name
		slots[key], names[key] = number, name
		table.insert(parts, number .. "=" .. name)
	end
	return slots, names, table.concat(parts, "|")
end

local function SwapNumbers(first, second)
	local firstType, secondType = "CHANNEL" .. first, "CHANNEL" .. second
	local a, b = ChatTypeInfo[firstType], ChatTypeInfo[secondType]
	local ar, ag, ab, br, bg, bb = a.r, a.g, a.b, b.r, b.g, b.b
	C_ChatInfo.SwapChatChannelsByChannelIndex(first, second)
	-- Colors belong to the number, so move them too. Writing to ChatTypeInfo directly would taint chat.
	ChangeChatColor(firstType, br, bg, bb)
	ChangeChatColor(secondType, ar, ag, ab)
end

local ApplyNumbers

local function QueueNumbers(delay)
	if not numbersQueued then
		numbersQueued = true
		C_Timer.After(delay, ApplyNumbers)
	end
end

-- Moves each joined channel to its chosen number, swapping with whatever is there.
function ApplyNumbers()
	numbersQueued = false
	if ns.IsLocked() then
		QueueNumbers(2)
		return
	end

	local slots, names, layout = GetLayout()
	if layout == settledLayout then
		return -- our own swaps fire CHANNEL_UI_UPDATE too
	end
	for key, entry in pairs(JimmysChatfixDB.channels) do
		local number = entry.number
		if number and slots[key] and slots[key] ~= number then
			SwapNumbers(slots[key], number)
			slots, names, layout = GetLayout()
			if slots[key] ~= number and numberWarnings[key] ~= number then
				numberWarnings[key] = number
				local name = names[key] and ChatFrameUtil.ResolveChannelName(names[key]) or key
				print(ns.NAME .. " could not move " .. name .. " to channel number " .. number)
			end
		end
	end
	settledLayout = layout
end

-- A number belongs to one channel only, so it is taken from any other channel. nil means automatic.
function ns.SetNumber(channelKey, number)
	for key, entry in pairs(JimmysChatfixDB.channels) do
		if number and key ~= channelKey and entry.number == number then
			entry.number = nil
		end
	end
	ns.Set(channelKey, "number", number)
	settledLayout = nil
	numberWarnings[channelKey] = nil
	QueueNumbers(0)
end

-- The key of the channel that has this number, if any.
function ns.GetNumberOwner(number)
	for key, entry in pairs(JimmysChatfixDB.channels) do
		if entry.number == number then
			return key
		end
	end
end

local function RegisterNormalChats(onlyMissing)
	local window = _G["ChatFrame" .. GENERAL_TAB]
	for _, group in ipairs(NORMAL_CHATS) do
		local present = window:ContainsMessageGroup(group)
		if not (present and onlyMissing) then
			if present then
				window:RemoveMessageGroup(group) -- AddMessageGroup doesn't check for duplicates
			end
			window:AddMessageGroup(group)
		end
	end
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

local function ReloadChannel(channel)
	local chatType = ChatFrameUtil.GetCommunitiesChannel(channel.clubId, channel.streamId)
	if not chatType then
		channel.isNew = true
		if not ChatFrameUtil.CanAddChannel() then
			return false
		end
	end

	C_Club.AddClubStreamChatChannel(channel.clubId, channel.streamId)
	chatType = ChatFrameUtil.GetCommunitiesChannel(channel.clubId, channel.streamId)
	if not chatType then
		return false -- not joined yet, so leave the chat tabs alone and try again
	end

	-- Not ChatFrameUtil.AddNewCommunitiesChannel: it resets custom channel colors every time.
	if channel.isNew and channel.clubType == Enum.ClubType.BattleNet then
		ChangeChatColor(chatType, BATTLENET_FONT_COLOR:GetRGB())
		channel.isNew = false
	end

	for index = 1, Constants.ChatFrameConstants.MaxChatWindows do
		if WindowHasChannel(index, channel.key) then
			_G["ChatFrame" .. index]:RemoveChannel(channel.key)
		end
	end

	local done = true
	for index in pairs(ns.GetTargetTabs(channel.key)) do
		local window = _G["ChatFrame" .. index]
		window:AddChannel(channel.key)
		done = window:ContainsChannel(channel.key) and done
	end
	QueueNumbers(0)
	return done
end

local function ReloadAll(channels, startTime, run)
	local pending = #channels
	local failed = {}

	local function Finish(channel, success)
		if not success then
			table.insert(failed, channel.name)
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

	for _, channel in ipairs(channels) do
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
			if ReloadChannel(channel) then
				Finish(channel, true)
			elseif attempts >= MAX_ATTEMPTS then
				Finish(channel, false)
			else
				C_Timer.After(1, Attempt)
			end
		end

		local delay = ns.Get(channel.key, "delay")
		C_Timer.After(math.max(0, startTime + delay - GetTime()), Attempt)
	end
end

local function OnUILoaded()
	currentRun = currentRun + 1
	local run = currentRun
	print(ns.NAME .. " Addon Loaded... type /jcf to manage addon")
	RegisterNormalChats()
	settledLayout = nil
	QueueNumbers(1)

	local anyEnabled = false
	for _, saved in ipairs({ JimmysChatfixDB.channels, JimmysChatfixDB.communities or {} }) do
		for _, entry in pairs(saved) do
			anyEnabled = anyEnabled or entry.enabled
		end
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

		local selected, ready = GetEnabledChannels()
		if not ready and waited < CLUBS_TIMEOUT then
			waited = waited + 1
			C_Timer.After(1, WaitForClubs)
			return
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

function ns.PrintStatus()
	local enabled, ready = GetEnabledChannels()
	if #enabled > 0 then
		print("the following chat channels are configured to automatically reregister:")
		for _, channel in ipairs(enabled) do
			print(" - " .. channel.name)
		end
	elseif ready then
		print("No Channels Set to Reload")
	else
		print(ns.NAME .. " can't read your communities right now. Try again in a moment.")
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("INITIAL_CLUBS_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("CHANNEL_UI_UPDATE")
events:RegisterEvent("UPDATE_CHAT_WINDOWS")
events:SetScript("OnEvent", function(_, event, addonName)
	if event == "ADDON_LOADED" then
		if addonName == ADDON_NAME then
			JimmysChatfixDB = JimmysChatfixDB or {}
			JimmysChatfixDB.channels = JimmysChatfixDB.channels or {}
			events:UnregisterEvent("ADDON_LOADED")
		end
	elseif event == "INITIAL_CLUBS_LOADED" then
		clubsLoaded = true
	elseif event == "PLAYER_ENTERING_WORLD" then
		OnUILoaded() -- fires after every loading screen: login, /reload and zoning
	elseif event == "CHANNEL_UI_UPDATE" then
		if JimmysChatfixDB then
			QueueNumbers(1) -- a channel was joined, left or moved, such as Trade on entering a city
		end
	elseif event == "UPDATE_CHAT_WINDOWS" then
		-- The game just reset the tabs from its saved settings; run after the tabs handle this event.
		C_Timer.After(0, function() RegisterNormalChats(true) end)
	end
end)
