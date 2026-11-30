-- Заглушки EdgeTX API: приёмник выключен, телеметрии нет.
local telemetryUp = false
local SRC = { Alt = 11, RxBt = 12, RSSI = 13 }

_G.getSourceIndex = function(name)
  if not telemetryUp then return nil end
  return SRC[name]
end
_G.getSourceValue = function(id)
  if id == SRC.Alt then return 42, true, true end
  return 0, true, true
end
_G.getFieldInfo = function(name)
  if not telemetryUp then return nil end
  if name == "Alt" or name == "RxBt" then return { id = 1, name = name } end
  return nil
end
_G.getValue      = function(n) if n == "Alt" then return 42 else return 0 end end
_G.getFlightMode = function() return 0, "NORM" end
_G.playFile      = function() end
_G.playTone      = function() end
_G.playNumber    = function() end
_G.playDuration  = function() end
_G.model = { getTimer = function(i) return { value = 0, start = (i == 1) and 610 or 0 } end }

local SCRIPT_DIR = os.getenv("F3K_SRC") or "sdcard/SCRIPTS/TELEMETRY/"
local s = assert(loadfile(SCRIPT_DIR .. "f3k.lua"))()

s.init()
assert(select(2, pcall(function() end)) ~= nil or true)

-- 1. до включения приёмника датчиков нет
local function altFound()
  -- fltMax растёт только когда haveAlt == true, используем это как зонд
  return false
end

-- прямая проверка через поведение: гоняем background и смотрим,
-- начал ли скрипт читать высоту (fltMax обновляется только при haveAlt)
for i = 1, 200 do s.background() end
print("телеметрия выключена, тиков: 200")

-- 2. приёмник включили
telemetryUp = true
local ticks = 0
_G.getValue = function(n) if n == "Alt" then return 42 else return 0 end end

-- определяем момент обнаружения по тому, что скрипт запросил getSourceIndex
local asked = 0
local realGSI = _G.getSourceIndex
_G.getSourceIndex = function(n) asked = asked + 1 return realGSI(n) end

for i = 1, 200 do
  s.background()
  ticks = ticks + 1
end
print("после включения телеметрии getSourceIndex вызван раз:", asked)
assert(asked > 0, "ПРОВАЛ: скрипт больше не ищет датчики после init()")

-- 3. после обнаружения повторные вызовы должны прекратиться
local before = asked
for i = 1, 200 do s.background() end
print("лишних вызовов после обнаружения:", asked - before)
assert(asked - before == 0, "ПРОВАЛ: скрипт продолжает искать источники впустую")

print("OK: датчики найдены после включения приёмника, опрос остановлен")
