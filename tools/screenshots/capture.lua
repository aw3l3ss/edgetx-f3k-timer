-- Записывает вызовы lcd.* настоящих модулей в кадры для render.py.
--
--   lua tools/screenshots/capture.lua > build/frames.txt
--
-- Скрипты работают через заглушки test/harness.lua, как в тестах; сценарии
-- кадров повторяют нажатия из test/test_f3k.lua.
package.path = "test/?.lua;" .. package.path
-- заглушки подменяют io (через него скрипт пишет конфиг): берём stdout заранее
local out = io.stdout
local H = require("harness")

local ops = {}
local orig = {}
for k, f in pairs(lcd) do orig[k] = f end

lcd.clear = function(...)
  ops = {}
  return orig.clear(...)
end
lcd.drawText = function(x, y, s, f)
  ops[#ops + 1] = string.format("T %d %d %d %s", x, y, f or 0, tostring(s))
  return orig.drawText(x, y, s, f)
end
lcd.drawFilledRectangle = function(x, y, w, h, f)
  ops[#ops + 1] = string.format("F %d %d %d %d %d", x, y, w, h, f or 0)
  return orig.drawFilledRectangle(x, y, w, h, f)
end
lcd.drawLine = function(x1, y1, x2, y2, p, f)
  ops[#ops + 1] = string.format("L %d %d %d %d %d %d", x1, y1, x2, y2, p or 0, f or 0)
  return orig.drawLine(x1, y1, x2, y2, p, f)
end
for _, k in ipairs({ "drawNumber", "drawTimer", "drawRectangle" }) do
  lcd[k] = function() error("capture: lcd." .. k .. " не поддержан в render.py") end
end

local function frame(name)
  out:write("FRAME ", name, "\n")
  for _, o in ipairs(ops) do out:write(o, "\n") end
  out:write("END\n")
end

local ENTER, EXIT, NEXT = EVT_VIRTUAL_ENTER, EVT_VIRTUAL_EXIT, EVT_VIRTUAL_NEXT
local function pressStart(s)
  H.swE = 1024;  s.background()
  H.swE = -1024; s.background()
end
local function advance(s, sec)
  H.time = H.time + sec * 100
  s.background()
end
local function fresh()
  H.files = {}
  H.telemetry, H.rssi, H.modelName = true, 98, "SNIPE 2"
  H.txv, H.rxbt, H.t1, H.alt = 8.0, 8.1, 83, 42
  local s = H.load(); s.init()
  for _ = 1, 30 do s.background() end
  return s
end

-- главный экран, FAI: окно идёт, 05:37 до конца тура
local s = fresh()
pressStart(s); advance(s, 10); advance(s, 263)
H.blinkOn(); s.run(0); frame("main")

-- преролл: до старта тура 7 секунд
s = fresh()
pressStart(s); advance(s, 3)
H.blinkOn(); s.run(0); frame("preroll")

-- последняя минута: 45 секунд, фаза с инверсией зоны окна
s = fresh()
pressStart(s); advance(s, 10); advance(s, 555)
H.blinkOn(); s.run(0)
if not H.filled(0, 37, 82, 27) then H.blinkOff(); s.run(0) end
frame("last-minute")

-- TRAIN: правый блок инвертирован, высота на экране
s = fresh()
s.run(ENTER); s.run(ENTER); s.run(NEXT); s.run(ENTER); s.run(EXIT)
advance(s, 6)
pressStart(s); advance(s, 10); advance(s, 128)
H.blinkOn(); s.run(0); frame("train")

-- меню настроек
s = fresh()
s.run(ENTER); s.run(0); frame("settings")
