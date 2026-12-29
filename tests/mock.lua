-- Minimal stand-in for the WoW client. Re-run before each test to reset all state.
unpack = unpack or table.unpack
out, now, timers, joined, saved, handlers = {}, 0, {}, {}, {}, {}
savedGroups, groupCalls = nil, {}
locked, joinWorks, colorCalls, combat, opened = false, true, 0, false, nil
print = function(s) out[#out+1] = ("%d|%s"):format(now, s) end
GetTime = function() return now end
C_Timer = { After = function(d, f) timers[#timers+1] = { t = now + d, f = f, n = #timers } end }
function advance(limit)
  while true do
    local bi
    for i, t in ipairs(timers) do if t.t <= limit and (not bi or t.t < timers[bi].t) then bi = i end end
    if not bi then break end
    local t = table.remove(timers, bi); now = math.max(now, t.t); t.f()
  end
  now = limit
end
Enum = { ClubType = { BattleNet=0, Character=1, Guild=2 }, ClubStreamType = { General=0, Other=4 } }
Constants = { ChatFrameConstants = { MaxChatWindows=10, MaxChatChannels=20 } }
GENERAL="General"; TRADE="Trade"; CHAT_NAME_TEMPLATE="Chat %d"
BATTLENET_FONT_COLOR = { GetRGB=function() return 1,1,1 end }
ChatTypeInfo = {}
for i = 1, 20 do ChatTypeInfo["CHANNEL" .. i] = { r = i, g = 0, b = 0 } end
ChangeChatColor = function(c, r, g, b) assert(c, "nil channel"); local t = ChatTypeInfo[c]; t.r, t.g, t.b = r, g, b; colorCalls = colorCalls + 1 end
zones = { ["General - Elwynn"] = 1, ["Trade - City"] = 2 }
swapWorks, swaps = true, 0
GetChannelList = function() local r = {} for i = 1, 20 do if joined[i] then r[#r+1] = i; r[#r+1] = joined[i]; r[#r+1] = false end end return unpack(r) end
GetChannelName = function(k)
  if type(k)=="number" then if joined[k] then return k, joined[k] end return 0 end
  for i=1,20 do if joined[i]==k then return i,k end end return 0
end
names = { "", "Combat Log", "Voice", "Community", "Loot" }
GetChatWindowChannels = function(i) local r={} for _,n in ipairs(saved[i] or {}) do r[#r+1]=n; r[#r+1]=0 end return unpack(r) end
AddChatWindowChannel = function(i,n) if GetChannelName(n)==0 then return nil end saved[i]=saved[i] or {}; table.insert(saved[i],n) return 0 end
RemoveChatWindowChannel = function(i,n) for k,v in ipairs(saved[i] or {}) do if v==n then table.remove(saved[i],k) return end end end
FCF_IsChatWindowIndexReserved = function(i) return i<=3 end
FCF_IsChatWindowIndexActive = function(i) return names[i]~=nil end
FCF_GetChatWindowInfo = function(i) return names[i] or "" end
C_ChatInfo = { InChatMessagingLockdown=function() return locked end, GetNumActiveChannels=function() return #joined end,
  GetChannelInfoFromIdentifier=function(n) return { zoneChannelID = zones[n] or 0 } end,
  SwapChatChannelsByChannelIndex=function(a, b)
    assert(not locked); swaps = swaps + 1
    if swapWorks then joined[a], joined[b] = joined[b], joined[a] end
    fire("CHANNEL_UI_UPDATE")
  end }
clubs = {
 {clubId="1",name="My Guild",clubType=2},{clubId="506",name="Zed Friends",shortName="ZED",clubType=0},{clubId="7",name="Alpha",clubType=1} }
streams = {
  ["506"] = { {streamId="2",streamType=4,name="Raids"}, {streamId="1",streamType=0,name="General"}, {streamId="3",streamType=4,name="Loot"} },
  ["7"] = { {streamId="1",streamType=0,name="General"} }, ["1"] = {},
}
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
C_Club = { GetSubscribedClubs=function() assert(not locked); return clubs end, GetStreams=function(id) return streams[id] end,
 AddClubStreamChatChannel=function(c,s) local n=ChatFrameUtil.GetCommunitiesChannelName(c,s); if joinWorks and GetChannelName(n)==0 then local i=1 while joined[i] do i=i+1 end joined[i]=n end end }
-- widgets
created = {}
local W = {}
local function widget(kind)
  local o = { kind=kind, scripts={}, shown=true, enabled=true }
  created[#created+1]=o
  return setmetatable(o, { __index=function(_,k) return W[k] or (k:match("^%u") and k~="ContainsChannel" and function() end or nil) end })
end
function W:SetScript(e,f) self.scripts[e]=f; if e=="OnEvent" then handlers[#handlers+1]=self end end
function W:RegisterEvent(e) self.ev=self.ev or {}; self.ev[e]=true end
function W:UnregisterEvent(e) self.ev[e]=nil end
function W:Hide() self.shown=false end
function W:Show() self.shown=true end
function W:SetShown(b) self.shown=b end
function W:IsShown() return self.shown end
function W:GetText() return self.text end
function W:IsVisible() return self.shown end
function W:SetText(t) self.text=t end
function W:SetEnabled(b) self.enabled=b end
function W:SetChecked(b) self.checked=b end
function W:GetChecked() return self.checked end
function W:GetParent() return self.parent end
function W:SetHeight(h) self.h=h end
function W:CreateFontString() return widget("fs") end
function W:SetupMenu(g)
  self.items = {}
  local function add(_, t, is, set, d) local item = { t = t, enabled = true, is = function() return is(d) end, set = function() set(d) end }
    item.SetEnabled = function(_, b) item.enabled = b end
    table.insert(self.items, item)
    return item
  end
  g(self, { CreateRadio = add, CreateCheckbox = add, SetScrollMode = function() end })
end
CreateFrame = function(k,_,p) local w=widget(k); w.parent=p; return w end
Settings = { RegisterCanvasLayoutCategory=function(f,n) panel=f; return {GetID=function() return 42 end} end, RegisterAddOnCategory=function() end, OpenToCategory=function(id) opened=id end }
SlashCmdList = {}
InCombatLockdown = function() return combat end
ChatFrameUtil = {
  GetCommunitiesChannelName = function(c, s) return "Community:" .. c .. ":" .. s end,
  CanAddChannel = function() return #joined < 20 end,
  ResolveChannelName = function(n) return n end,
}
function ChatFrameUtil.GetCommunitiesChannel(c, s)
  local index = GetChannelName(ChatFrameUtil.GetCommunitiesChannelName(c, s))
  if index > 0 then return "CHANNEL" .. index, index end
end
-- Chat windows keep their own channel list beside the client's saved one, as in the real UI.
function setup()
  for i = 1, 10 do
    local shown = {}
    for _, n in ipairs(saved[i] or {}) do shown[n] = true end
    local groups = {}
    for _, g in ipairs(savedGroups and savedGroups[i] or {}) do groups[#groups + 1] = g end
    _G["ChatFrame" .. i] = {
      groups = groups,
      ContainsMessageGroup = function(_, g) for _, v in pairs(groups) do if v == g then return true end end return false end,
      AddMessageGroup = function(_, g) groupCalls[#groupCalls + 1] = "+" .. g; table.insert(groups, g) end,
      RemoveMessageGroup = function(_, g) groupCalls[#groupCalls + 1] = "-" .. g; for k, v in pairs(groups) do if v == g then groups[k] = nil end end end,
      shown = shown,
      ContainsChannel = function(_, n) return shown[n] == true end,
      AddChannel = function(_, n) if AddChatWindowChannel(i, n) then shown[n] = true end end,
      RemoveChannel = function(_, n) shown[n] = nil; RemoveChatWindowChannel(i, n) end,
    }
  end
end
function fire(e, ...)
  for _, h in ipairs(handlers) do if h.ev and h.ev[e] then h.scripts.OnEvent(h, e, ...) end end
end
-- Windows showing a channel, checking the UI and client lists agree.
function where(n)
  local r = {}
  for i = 1, 10 do
    local shown, count = _G["ChatFrame" .. i]:ContainsChannel(n), 0
    for _, v in ipairs(saved[i] or {}) do if v == n then count = count + 1 end end
    assert(count == (shown and 1 or 0), "client/UI mismatch in window " .. i)
    if shown then r[#r + 1] = i end
  end
  return table.concat(r, ",")
end
function eq(a, b) if a ~= b then error(("expected [%s] got [%s]"):format(tostring(b), tostring(a)), 2) end end
