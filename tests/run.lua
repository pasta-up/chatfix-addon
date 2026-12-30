-- Loads the addon the way the game does (from its TOC) against tests/mock.lua.
-- Run from the repo root: lua5.1 tests/run.lua
local report, failures = print, 0

local function read(path)
  local file = assert(io.open(path, "rb"), "missing file: " .. path)
  local text = file:read("*a")
  file:close()
  return text
end

local function run(path, ...)
  return assert((loadstring or load)(read(path), "@" .. path))(...)
end

local toc = read("jimmys-chatfix/jimmys-chatfix.toc")

local function boot(db)
  JimmysChatfixDB = db
  setup()
  local ns = {}
  for line in toc:gmatch("[^\r\n]+") do
    if not line:match("^%s*#") and line:match("%S") then
      run("jimmys-chatfix/" .. line:gsub("\\", "/"), "jimmys-chatfix", ns)
    end
  end
  fire("ADDON_LOADED", "jimmys-chatfix")
end

local function test(name, body)
  run("tests/mock.lua")
  local ok, err = pcall(body)
  report((ok and "PASS " or "FAIL ") .. name .. (ok and "" or ": " .. tostring(err)))
  if not ok then failures = failures + 1 end
end

test("TOC metadata", function()
  assert(toc:match("## Interface: 16001"), "Interface must be 16001")
  assert(toc:match("## SavedVariables: JimmysChatfixDB"), "SavedVariables missing")
  assert(toc:match("## Version: %S+"), "Version missing")
end)

test("load message, nothing enabled", function()
  boot(nil)
  fire("PLAYER_ENTERING_WORLD")
  advance(60)
  eq(#out, 2)
  eq(out[1], "0||cffa335eejimmys-chatfix|r Addon Loaded... type /jcf to manage addon")
  eq(out[2], "0|No Channels Set to Reload")
end)

test("reloads again after zoning", function()
  boot({ channels={["Community:506:1"] = { enabled = true } } })
  fire("PLAYER_ENTERING_WORLD")
  advance(20)
  fire("PLAYER_ENTERING_WORLD")
  advance(40)
  eq(#out, 6)
  eq(out[6], "20|All selected channels have been reloaded")
  eq(where("Community:506:1"), "1")
end)

test("zoning during a delay restarts it", function()
  boot({ channels={["Community:506:1"] = { enabled = true, delay = 10 } } })
  fire("PLAYER_ENTERING_WORLD")
  advance(6)
  fire("PLAYER_ENTERING_WORLD")
  advance(60)
  eq(#out, 5)
  eq(out[5], "16|All selected channels have been reloaded")
end)

test("moves from General+Combat Log to custom tab, delay 0, keeps color", function()
  joined={"x","Community:506:1"}
  saved={[1]={"Community:506:1"},[2]={"Community:506:1"}}
  boot({channels={["Community:506:1"]={enabled=true,tabs={["Community"]=true}}}})
  fire("PLAYER_ENTERING_WORLD")
  advance(60)
  eq(#out,3)
  eq(out[2],"0|Selected channels reloading according to delay setting...")
  eq(out[3],"0|All selected channels have been reloaded")
  eq(where("Community:506:1"),"4")
  eq(where("Community:506:2"),"")
  eq(colorCalls,0)
end)

test("delays: done message after the slowest", function()
  boot({channels={["Community:506:1"]={enabled=true,delay=15},["Community:7:1"]={enabled=true,delay=5}}})
  fire("PLAYER_ENTERING_WORLD")
  advance(4)
  eq(where("Community:7:1"),"")
  advance(5)
  eq(where("Community:7:1"),"1")
  eq(where("Community:506:1"),"")
  advance(14)
  eq(#out,2)
  advance(15)
  eq(out[3],"15|All selected channels have been reloaded")
  eq(colorCalls,1)
end)

test("only selected channels move, missing tab falls back to General", function()
  joined={"Community:506:1","Community:506:2"}
  saved={[4]={"Community:506:2"},[5]={"Community:506:1"}}
  boot({channels={["Community:506:1"]={enabled=true,tabs={Gone=true}}}})
  fire("PLAYER_ENTERING_WORLD")
  advance(1)
  eq(where("Community:506:1"),"1")
  eq(where("Community:506:2"),"4")
end)

test("registers in several tabs", function()
  joined={"Community:506:2"}
  saved={[2]={"Community:506:2"}}
  boot({channels={["Community:506:2"]={enabled=true,tabs={["@general"]=true,Loot=true,Gone=true}}}})
  fire("PLAYER_ENTERING_WORLD")
  advance(1)
  eq(where("Community:506:2"),"1,5")
  eq(out[3],"0|All selected channels have been reloaded")
end)

test("settings from v0.0.2 move to the General channel", function()
  boot({communities={["506"]={enabled=true,delay=5,tab="Loot"}}})
  fire("PLAYER_ENTERING_WORLD")
  advance(5)
  eq(where("Community:506:1"),"5")
  eq(out[3],"5|All selected channels have been reloaded")
  eq(next(JimmysChatfixDB.communities),nil)
end)

test("status command", function()
  boot({channels={["Community:506:3"]={enabled=true},["Community:506:1"]={enabled=true},["Community:7:1"]={enabled=false}}})
  SlashCmdList.JIMMYSCHATFIX(" Status ")
  eq(table.concat(out,"\n"),"0|the following chat channels are configured to automatically reregister:\n0| - ZED - General\n0| - ZED - Loot")
  eq(opened,nil)
  out={}
  JimmysChatfixDB.channels={}
  SlashCmdList.JIMMYSCHATFIX("status")
  eq(out[1],"0|No Channels Set to Reload")
  out={}
  locked=true
  SlashCmdList.JIMMYSCHATFIX("status")
  assert(out[1]:find("can't read your communities"))
end)

test("window lost it in UI only (the bug)", function()
  joined={"Community:506:1"}
  saved={[1]={"Community:506:1"}}
  boot({channels={["Community:506:1"]={enabled=true}}})
  ChatFrame1.shown["Community:506:1"]=nil
  fire("PLAYER_ENTERING_WORLD")
  advance(1)
  eq(where("Community:506:1"),"1")
end)

test("clubs load late", function()
  local c=clubs
  clubs={}
  boot({channels={["Community:506:1"]={enabled=true}}})
  fire("PLAYER_ENTERING_WORLD")
  advance(3)
  eq(#out,1)
  clubs=c
  fire("INITIAL_CLUBS_LOADED")
  advance(5)
  eq(out[3],"4|All selected channels have been reloaded")
end)

test("enabled community not on this character", function()
  boot({channels={["Community:999:1"]={enabled=true}}})
  fire("PLAYER_ENTERING_WORLD")
  advance(60)
  eq(out[2],"0|No Channels Set to Reload")
  eq(#out,2)
end)

test("join slow then ok; join never leaves tabs alone and reports", function()
  joinWorks=false
  saved={[4]={"Community:506:1"}}
  boot({channels={["Community:506:1"]={enabled=true}}})
  fire("PLAYER_ENTERING_WORLD")
  advance(60)
  eq(out[3],"14||cffa335eejimmys-chatfix|r could not reload: ZED - General")
  eq(where("Community:506:1"),"4")
end)

test("join succeeds on retry", function()
  joinWorks=false
  boot({channels={["Community:506:1"]={enabled=true}}})
  fire("PLAYER_ENTERING_WORLD")
  advance(2)
  joinWorks=true
  advance(9)
  eq(out[3],"3|All selected channels have been reloaded")
  eq(where("Community:506:1"),"1")
end)

test("encounter lockdown waits", function()
  locked=true
  boot({channels={["Community:506:1"]={enabled=true}}})
  fire("PLAYER_ENTERING_WORLD")
  advance(101)
  eq(#out,1)
  locked=false
  advance(110)
  eq(out[3],"102|All selected channels have been reloaded")
end)

test("options page and slash command", function()
  boot(nil)
  panel:Show()
  panel.scripts.OnShow(panel)
  local rows={} for _,w in ipairs(created) do if w.channelKey then rows[#rows+1]=w end end
  local names={} for i,w in ipairs(rows) do names[i]=w.name.text end
  eq(table.concat(names,", "),"General, Trade, Alpha - General, ZED - General, ZED - Loot, ZED - Raids")
  local r=rows[4]
  eq(r.delay.enabled,false)
  eq(r.tabs.enabled,true)
  eq(r.check.checked,false)
  local t={} for _,i in ipairs(r.delay.items) do t[#t+1]=i.t..(i.is() and "*" or "") end eq(table.concat(t," "),"0* 5 10 15")
  t={} for _,i in ipairs(r.tabs.items) do t[#t+1]=i.t..(i.is() and "*" or "") end eq(table.concat(t," "),"General* Community Loot")
  r.check.checked=true
  r.check.scripts.OnClick(r.check)
  eq(r.delay.enabled,true)
  r.delay.items[3].set()
  local function checked() local n={} for _,i in ipairs(r.tabs.items) do if i.is() then n[#n+1]=i.t end end return table.concat(n,",") end
  eq(JimmysChatfixDB.channels["Community:506:1"].delay,10)
  r.tabs.items[2].set()
  eq(checked(),"General,Community")
  r.tabs.items[3].set()
  r.tabs.items[1].set()
  eq(checked(),"Community,Loot")
  r.tabs.items[2].set()
  r.tabs.items[3].set()
  eq(checked(),"General")
  r.tabs.items[1].set()
  eq(checked(),"General")
  r.check.checked=false
  r.check.scripts.OnClick(r.check)
  eq(r.delay.enabled,false)
  SlashCmdList.JIMMYSCHATFIX("")
  eq(opened,42)
  opened=nil
  combat=true
  SlashCmdList.JIMMYSCHATFIX("")
  eq(opened,nil)
end)

local function layout()
  local t={} for i=1,20 do if joined[i] then t[#t+1]=i.."="..joined[i] end end return table.concat(t," ")
end

test("channel numbers: swaps into place, moves colors, then stays put", function()
  joined={"Community:506:1","General - Elwynn","Trade - City","Community:7:1"}
  boot({channels={["@zone:1"]={number=1},["@zone:2"]={number=2},["Community:7:1"]={number=3},["Community:506:1"]={number=4}}})
  fire("PLAYER_ENTERING_WORLD")
  advance(30)
  eq(layout(),"1=General - Elwynn 2=Trade - City 3=Community:7:1 4=Community:506:1")
  eq(ChatTypeInfo.CHANNEL1.r,2) eq(ChatTypeInfo.CHANNEL2.r,3) eq(ChatTypeInfo.CHANNEL3.r,4) eq(ChatTypeInfo.CHANNEL4.r,1)
  eq(swaps,3)
  eq(#out,2)
  fire("CHANNEL_UI_UPDATE")
  fire("PLAYER_ENTERING_WORLD")
  advance(60)
  eq(swaps,3)
end)

test("channel numbers: Trade joined later on foot, and empty slots", function()
  joined={"General - Elwynn","Community:506:1"}
  boot({channels={["@zone:2"]={number=2},["Community:506:1"]={number=5}}})
  fire("PLAYER_ENTERING_WORLD")
  advance(5)
  eq(layout(),"1=General - Elwynn 5=Community:506:1")
  joined[3]="Trade - City"
  fire("CHANNEL_UI_UPDATE")
  advance(10)
  eq(layout(),"1=General - Elwynn 2=Trade - City 5=Community:506:1")
end)

test("channel numbers: applied to a community that was just reloaded", function()
  joined={"General - Elwynn"}
  boot({channels={["Community:506:1"]={enabled=true,delay=5,number=1}}})
  fire("PLAYER_ENTERING_WORLD")
  advance(10)
  eq(layout(),"1=Community:506:1 2=General - Elwynn")
  eq(where("Community:506:1"),"1")
end)

test("channel numbers: failure is reported once and doesn't loop", function()
  joined={"General - Elwynn"}
  swapWorks=false
  boot({channels={["@zone:1"]={number=9}}})
  fire("PLAYER_ENTERING_WORLD")
  advance(60)
  eq(swaps,1)
  fire("PLAYER_ENTERING_WORLD")
  advance(120)
  eq(swaps,2)
  local n=0 for _,l in ipairs(out) do if l:find("could not move General %- Elwynn to channel number 9") then n=n+1 end end
  eq(n,1)
end)

test("channel numbers: wait for lockdown to end", function()
  joined={"Trade - City","General - Elwynn"}
  locked=true
  boot({channels={["@zone:1"]={number=1}}})
  fire("PLAYER_ENTERING_WORLD")
  advance(20)
  eq(swaps,0)
  locked=false
  advance(25)
  eq(layout(),"1=General - Elwynn 2=Trade - City")
end)

test("number menu: exclusive, zone rows only have a number", function()
  joined={"General - Elwynn","Trade - City"}
  boot({channels={["Community:999:1"]={number=7}}})
  panel.scripts.OnShow(panel)
  local rows={} for _,w in ipairs(created) do if w.channelKey then rows[#rows+1]=w end end
  local general,trade,zed=rows[1],rows[2],rows[4]
  eq(general.check.shown,false) eq(general.delay.shown,false) eq(general.tabs.shown,false)
  eq(zed.check.shown,true)
  eq(#general.number.items,21)
  eq(general.number.items[1].is(),true)
  general.number.items[3].set()
  advance(1)
  eq(layout(),"1=Trade - City 2=General - Elwynn")
  panel.scripts.OnShow(panel)
  eq(general.number.items[3].is(),true) eq(general.number.items[3].enabled,true)
  eq(trade.number.items[3].enabled,false) eq(trade.number.items[3].t,"2 (General)")
  eq(trade.number.items[8].enabled,true) -- its owner is a community you left
  trade.number.items[8].set()
  eq(JimmysChatfixDB.channels["Community:999:1"].number,nil)
  eq(JimmysChatfixDB.channels["@zone:2"].number,7)
  general.number.items[1].set()
  eq(JimmysChatfixDB.channels["@zone:1"].number,nil)
  locked=true
  JimmysChatfixDB.channels["Community:506:1"]={number=4}
  panel.scripts.OnShow(panel)
  eq(general.number.items[5].enabled,false) eq(general.number.items[5].t,"4 (in use)")
end)

test("normal chats return to General without duplicates; guild untouched", function()
  savedGroups={[1]={"SAY","GUILD","OFFICER","PARTY"},[4]={"RAID"}}
  boot(nil)
  local function count(i,g) local n=0 for _,v in pairs(_G["ChatFrame"..i].groups) do if v==g then n=n+1 end end return n end
  fire("PLAYER_ENTERING_WORLD")
  fire("PLAYER_ENTERING_WORLD")
  for _,g in ipairs({"SAY","EMOTE","YELL","WHISPER","BN_WHISPER","PARTY","PARTY_LEADER","RAID","RAID_LEADER","RAID_WARNING","INSTANCE_CHAT","INSTANCE_CHAT_LEADER","GUILD","OFFICER"}) do eq(count(1,g),1) end
  eq(count(4,"RAID"),1)
  for _,c in ipairs(groupCalls) do assert(not c:find("GUILD") and not c:find("OFFICER"),c) end
  ChatFrame1:RemoveMessageGroup("RAID")
  groupCalls={}
  fire("UPDATE_CHAT_WINDOWS")
  advance(1)
  eq(table.concat(groupCalls,","),"+RAID")
end)

if failures > 0 then
  report(failures .. " test(s) failed")
  os.exit(1)
end
