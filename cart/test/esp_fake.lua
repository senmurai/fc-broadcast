-- 쓰는 법: README의 「받기 시험」. 경로는 /tmp/m3 기준(필요하면 고쳐 쓰기)
-- 가짜 ESP: Rainbow Net 명령에 답함(시험용)
local M = emu.memType.nesMemory
local DIST = "/tmp/m3/dist/"
local ALIAS = {}
local q, staged, files, cur, pos = {}, false, {}, nil, 0
local log = io.open("/tmp/m3/esp.log", "w")
local OFFLINE = os.getenv("ESP_OFFLINE") == "1"
for i = 0, 63 do local h = io.open("/tmp/m3/flash/"..i, "rb"); if h then files[i] = h:read("a"); h:close() end end
local function L(s) log:write(s.."\n"); log:flush() end
local function stage()
  if staged or #q == 0 then return end
  local m = table.remove(q, 1)
  for i = 1, #m do emu.write(0x4800 + i - 1, m[i], M) end
  staged = true
end
local function push(t) q[#q+1] = t end
local function bytes(s) local t = {} for i = 1, #s do t[i] = s:byte(i) end return t end
local function handle(b)
  local c = b[1]
  if c == 0 then push({2, 0, 0}); L("STATUS")
  elseif c == 9 then if OFFLINE then push({4, 4, 0, 1, 1}) else push({4, 4, 2, 0, 3}) end; L("WIFI")
  elseif c == 30 then
    local ts = os.time() + 2208988800
    local r = {49, 13}; for i = 1, 48 do r[#r+1] = 0 end
    r[2+41] = (ts >> 24) & 255; r[2+42] = (ts >> 16) & 255; r[2+43] = (ts >> 8) & 255; r[2+44] = ts & 255
    push(r); L("NTP "..ts)
  elseif c == 39 then cur = b[4]; pos = 0; files[cur] = files[cur] or ""; L("OPEN "..cur.." size "..#files[cur])
  elseif c == 40 then cur = nil
  elseif c == 44 then pos = b[2]
  elseif c == 45 then
    local d = cur and files[cur]:sub(pos + 1, pos + b[2]) or ""
    pos = pos + #d
    local r = {#d + 2, 22, #d}; for _, v in ipairs(bytes(d)) do r[#r+1] = v end
    push(r)
  elseif c == 46 then
    local d = {} for i = 2, #b do d[#d+1] = string.char(b[i]) end
    d = table.concat(d); local f = files[cur]
    files[cur] = f:sub(1, pos) .. d .. f:sub(pos + #d + 1); pos = pos + #d; L("WRITE "..cur.." "..#d)
  elseif c == 53 then
    local n = b[3]; local url = {} for i = 4, 3 + n do url[#url+1] = string.char(b[i]) end
    url = table.concat(url); local fid = b[5 + n]
    local PFX = "https://senmurai.github.io/fc-broadcast/dist/"   -- 실제 Pages 배포 위치(docs/format.md)
    local name = url:sub(1, #PFX) == PFX and url:match("[^/]+$") or "__bad_prefix__"; name = ALIAS[name] or name
    local h = io.open(DIST .. name, "rb")
    if h then files[fid] = h:read("a"); h:close(); push({4, 27, 0, 0, 200}); L("DL "..url.." -> "..fid.." ("..#files[fid]..")")
    else push({4, 27, 5, 1, 148}); L("DL 404 "..url) end
  elseif c == 31 then push({2, 14, 3}); L("SCAN")
  elseif c == 33 then
    local nets = {{"MyHome-2G", 52}, {"MyHome-5G", 68}, {"Cafe_Free", 82}}
    local n = nets[b[2] + 1]
    if n then local r = {0, 15, 4, n[2], 0, 0, 0, 6, 0, #n[1]}; for i = 1, #n[1] do r[#r+1] = n[1]:byte(i) end; r[1] = #r - 1; push(r) else push({1, 15}) end
  elseif c == 36 then local t = {} for i = 1, #b do t[#t+1] = b[i] end L("REGISTER "..table.concat(t, ","))
  elseif c == 10 then local n = "MyHome-2G"; local r = {#n + 2, 5, #n}; for i = 1, #n do r[#r+1] = n:byte(i) end; push(r)
  elseif c == 51 then
    local function be(v) local t = {} for i = 7, 0, -1 do t[#t+1] = (v >> (i*8)) & 255 end return t end
    local r = {27, 25}; for _, v in ipairs(be(1048576)) do r[#r+1] = v end; for _, v in ipairs(be(912384)) do r[#r+1] = v end; r[#r+1] = 87
    for i = 1, 8 do r[#r+1] = 0 end; push(r)
  else L("CMD "..c) end
end
emu.addMemoryCallback(function(a, v)
  local len = emu.read(0x4900, M); local b = {}
  for i = 1, len do b[i] = emu.read(0x4900 + i, M) end
  handle(b); stage()
end, emu.callbackType.write, 0x4192)
emu.addMemoryCallback(function() staged = false; stage() end, emu.callbackType.write, 0x4191)
emu.addMemoryCallback(function() return staged and 0x80 or 0 end, emu.callbackType.read, 0x4191)
emu.addMemoryCallback(function() return 0x80 end, emu.callbackType.read, 0x4192)

local f, hold = 0, 0
local seq = { {200,0x08},{215,0x01},{230,0x80},{260,0x80},{275,0x04},{290,0x04},{305,0x80},{360,nil,"a810"},{380,0x80},{420,nil,"b811"},{440,0x80},{460,0x01},{475,0x80},{490,0x04},{505,0x80},{520,0x08},{535,0x08},{550,0x01},{565,0x01},{590,nil,"c811"},{610,0x10},{660,nil,"d800"} }
local press, shots = {}, {}
for _, s in ipairs(seq) do if s[2] then press[s[1]] = s[2] end if s[3] then shots[s[1]] = s[3] end end
emu.addEventCallback(function()
  f = f + 1
  if press[f] then emu.write(0x07F0, press[f], M); hold = 3 end
  if hold > 0 then hold = hold - 1; if hold == 0 then emu.write(0x07F0, 0, M) end end
  if shots[f] then local png = emu.takeScreenshot(); local h = io.open("/tmp/m3/"..shots[f]..".png", "wb"); h:write(png); h:close() end
  if f == 880 then for k, v in pairs(files) do local h = io.open("/tmp/m3/flash/"..k, "wb"); h:write(v); h:close() end emu.stop(0) end
end, emu.eventType.endFrame)
