-- Заглушки EdgeTX 2.11.7 для запуска f3k.lua на десктопном Lua.
local H = { drawn = {}, items = {}, fills = {}, timers = {}, sounds = {}, altReads = 0, files = {} }
-- где лежат скрипты: та же раскладка, что на SD-карте
H.SRC = os.getenv("F3K_SRC") or "sdcard/SCRIPTS/TELEMETRY/"

-- lcd -----------------------------------------------------------------
_G.SMLSIZE, _G.MIDSIZE, _G.DBLSIZE, _G.XXLSIZE = 1, 2, 4, 8
_G.INVERS, _G.BLINK, _G.SOLID, _G.FORCE = 16, 32, 64, 128
_G.ERASE = 256
_G.lcd = {
  clear = function() H.drawn, H.items, H.fills, H.timers = {}, {}, {}, {} end,
  drawText = function(x, y, s, f)
    H.drawn[#H.drawn+1] = tostring(s)
    H.items[#H.items+1] = { s = tostring(s), f = f or 0, x = x, y = y }
  end,
  drawTimer = function(x, y, v, f)
    H.timers[#H.timers+1] = { x = x, y = y, v = v, f = f or 0 }
    H.items[#H.items+1] = { s = "TMR" .. tostring(v), f = f or 0, x = x, y = y }
    H.drawn[#H.drawn+1] = "TMR" .. tostring(v)
  end,
  drawNumber = function(x, y, v, f)
    H.items[#H.items+1] = { s = "N" .. tostring(v), f = f or 0, x = x, y = y }
    H.drawn[#H.drawn+1] = "N" .. tostring(v)
  end,
  drawLine = function() end,
  drawRectangle = function() end,
  drawFilledRectangle = function(x, y, w, h, f)
    H.fills[#H.fills+1] = { x = x, y = y, w = w, h = h, f = f or 0 }
  end,
}
function H.screen() return table.concat(H.drawn, "|") end
-- флаги, с которыми был отрисован текст (для проверки размера шрифта)
function H.flagsOf(text)
  for _, it in ipairs(H.items) do if it.s == text then return it.f end end
  return nil
end
-- границы всех заливок: так проверяем, что цифры не вылезли из зоны
-- ymin: считать только заливки ниже этой линии (чтобы отделить зоны)
function H.fillBounds(ymin)
  local x1, y1, x2, y2 = 999, 999, -1, -1
  for _, f in ipairs(H.fills) do
    if f.w < 128 and (ymin == nil or f.y >= ymin) then
    if f.x < x1 then x1 = f.x end
    if f.y < y1 then y1 = f.y end
    if f.x + f.w - 1 > x2 then x2 = f.x + f.w - 1 end
    if f.y + f.h - 1 > y2 then y2 = f.y + f.h - 1 end
    end
  end
  return x1, y1, x2, y2
end
function H.fillsWith(flag)
  local n = 0
  for _, f in ipairs(H.fills) do
    if f.f % (flag * 2) >= flag then n = n + 1 end
  end
  return n
end
-- была ли залита область (x,y,w,h) — так проверяем инверсные блоки
function H.filled(x, y, w, h)
  for _, f in ipairs(H.fills) do
    if f.x == x and f.y == y and f.w == w and f.h == h then return true end
  end
  return false
end
-- найти отрисованный таймер по значению
function H.timerAt(v)
  for _, t in ipairs(H.timers) do if t.v == v then return t end end
  return nil
end
function H.posOf(text)
  for _, it in ipairs(H.items) do if it.s == text then return it.x, it.y end end
  return nil, nil
end
function H.hasFlag(text, flag)
  local f = H.flagsOf(text)
  return f ~= nil and (f % (flag * 2)) >= flag
end

-- события -------------------------------------------------------------
_G.EVT_VIRTUAL_NEXT, _G.EVT_VIRTUAL_PREV = 101, 102
_G.EVT_VIRTUAL_ENTER, _G.EVT_VIRTUAL_ENTER_LONG = 103, 104
_G.EVT_VIRTUAL_EXIT = 105
-- Чужие коды событий, которых EdgeTX не шлёт. Раздел 10 тестов подаёт их
-- скрипту и проверяет, что незнакомый код не вызывает действия.
_G.EVT_ENTER_BREAK, _G.EVT_EXIT_BREAK = 201, 202
_G.EVT_DOWN_BREAK,  _G.EVT_UP_BREAK   = 203, 204
_G.EVT_ROT_RIGHT,   _G.EVT_ROT_LEFT   = 205, 206
_G.EVT_PLUS_BREAK,  _G.EVT_MINUS_BREAK = 207, 208
_G.EVT_RIGHT_BREAK, _G.EVT_LEFT_BREAK = 209, 210
_G.EVT_ROT_BREAK = 211
_G.killEvents = function() end
_G.PREC1 = 32
H.freeMem = 12000
_G.getAvailableMemory = function() return H.freeMem end
-- loadScript: аппа грузит модуль настроек по требованию
H.uiLoads = 0
_G.loadScript = function(path)
  H.uiLoads = H.uiLoads + 1
  local f = path:match("([^/]+)$")
  return loadfile(H.SRC .. f)
end
-- getTime(): тики по 10 мс. H.time двигаем вручную, чтобы управлять фазой
-- мигания детерминированно (0 = фаза "горит").
H.time = 0
H.noGetTime = false        -- true: getTime() возвращает nil (встречалось на реальной аппаратуре)
_G.getTime = function()
  if H.noGetTime then return nil end
  return H.time
end
-- Фазу переключаем ТОЛЬКО вперёд: отмотка часов назад ломала бы уже
-- запущенный отсчёт окна.
function H.blinkOn()
  local r = H.time % 100
  if r >= 50 then H.time = H.time + (100 - r) end
end
function H.blinkOff()
  H.time = H.time + ((60 - H.time % 100) % 100)
end

-- телеметрия / модель --------------------------------------------------
H.telemetry = true
H.alt, H.rxbt, H.txv, H.sw = 0, 4.9, 8.0, -1024
H.rssi = 98
H.swE = -1024            -- кнопка старт/пауза окна (SE)
H.t1, H.t2 = 0, 610

_G.getFieldInfo = function(n)
  if not H.telemetry then return nil end
  if n == "Alt" or n == "RxBt" then return { id = 1, name = n } end
  return nil
end
H.breakGetValue = false   -- true: getValue бросает ошибку (проверка живучести)
_G.getValue = function(n)
  if H.breakGetValue then error("f3k.lua:999: boom") end
  if n == "Alt" then H.altReads = H.altReads + 1 return H.alt end
  if n == "RxBt" then return H.rxbt end
  if n == "tx-voltage" then return H.txv end
  if n == "RSSI" then return H.rssi end
  if n == "sf" then return H.sw end
  if n == "se" then return H.swE end
  return 0
end

-- EdgeTX: источники и переключатели ------------------------------------
-- Значения констант произвольные: важно только, что склейка "SE"..CHAR_DOWN
-- даёт строку, которую разбирает getSwitchIndex.
_G.CHAR_UP, _G.CHAR_DOWN = "\194\165", "\194\166"

local SRC = { Alt = 11, RxBt = 12, RSSI = 13 }
H.srcLookups = 0
H.rxStale = false      -- true: показание планера есть, но несвежее
H.noRssiSrc = false   -- true: RSSI резолвится позже остальных источников
_G.getSourceIndex = function(name)
  H.srcLookups = H.srcLookups + 1
  if not H.telemetry then return nil end
  if name == "RSSI" and H.noRssiSrc then return nil end
  return SRC[name]
end
-- Возвращает value, isCurrent, isFresh — как EdgeTX.
-- В pcall НЕ заворачиваем: H.breakGetValue обязан пробить наружу.
_G.getSourceValue = function(id)
  if H.breakGetValue then error("f3k.lua:999: boom") end
  if id == SRC.Alt then H.altReads = H.altReads + 1 return H.alt, true, true end
  if id == SRC.RxBt then return H.rxbt, not H.rxStale, not H.rxStale end
  if id == SRC.RSSI then return H.rssi, true, true end
  return 0, false, false
end

-- На X-Lite Pro восьми кнопок нет: список задаётся заглушкой.
H.hasSwitch = { SA = true, SB = true, SC = true, SD = true, SE = true, SF = true }
local SWIDX = { SA = 1, SB = 2, SC = 3, SD = 4, SE = 5, SF = 6, SG = 7, SH = 8 }
H.noSwitchIdx = false    -- true: прошивка не отдаёт индексов ни на одну кнопку
_G.getSwitchIndex = function(pos)
  if H.noSwitchIdx then return nil end
  if string.sub(pos, 3) ~= CHAR_DOWN then return nil end
  local base = string.sub(pos, 1, 2)
  if not H.hasSwitch[base] then return nil end
  return SWIDX[base]
end
-- Нажатие берём из тех же H.swE / H.sw, что и раньше: старые тесты
-- продолжают работать без правок.
_G.getSwitchValue = function(idx)
  if idx == SWIDX.SE then return H.swE > 512 end
  if idx == SWIDX.SF then return H.sw > 512 end
  return false
end
_G.switches = function()
  local i = 0
  return function()
    i = i + 1
    local names = { "SA", "SB", "SC", "SD", "SE", "SF", "SG", "SH" }
    while names[i] ~= nil and not H.hasSwitch[names[i]] do i = i + 1 end
    if names[i] == nil then return nil end
    return SWIDX[names[i]], names[i] .. CHAR_DOWN
  end
end

H.fmIdx, H.fmName = 0, "NORM"
_G.getFlightMode = function() return H.fmIdx, H.fmName end
-- часы радио идут от той же H.time, чтобы проверять запасной путь
_G.getDateTime = function()
  local t = math.floor(H.time / 100)
  return { hour = math.floor(t / 3600) % 24, min = math.floor(t / 60) % 60,
           sec = t % 60 }
end
H.modelName = "SNIPE 2"
H.t2start = 610          -- start у Timer2 в радио
H.t2beep  = 0            -- countdownBeep в радио
H.setTimers = {}         -- журнал вызовов model.setTimer
H.resets = 0
_G.model = {
  getInfo = function() return { name = H.modelName } end,
  getTimer = function(i)
    if i == 0 then return { value = H.t1, start = 0 } end
    return { value = H.t2, start = H.t2start, countdownBeep = H.t2beep,
             minuteBeep = false }
  end,
  setTimer = function(i, v)
    H.setTimers[#H.setTimers+1] = { i = i, v = v }
    if v.start ~= nil then H.t2start = v.start end
    if v.countdownBeep ~= nil then H.t2beep = v.countdownBeep end
  end,
  resetTimer = function(i) H.resets = H.resets + 1; H.t2 = H.t2start end,
}
function H.lastSetTimer() return H.setTimers[#H.setTimers] end

-- язык голоса радио: getGeneralSettings().voice ------------------------
H.voice = "ru"
H.noGeneralSettings = false     -- true: функции нет вовсе
H.breakGeneralSettings = false  -- true: функция бросает ошибку
local function generalSettings()
  if H.breakGeneralSettings then error("boom") end
  return { voice = H.voice, language = "en", imperial = 0 }
end
_G.getGeneralSettings = generalSettings

-- звук -----------------------------------------------------------------
local function say(s) H.sounds[#H.sounds+1] = s end
_G.playFile     = function(f) say("file:" .. f) end
_G.playNumber   = function(n, u) say("num:" .. n .. "/" .. u) end
_G.playDuration = function(d, u) say("dur:" .. d) end
_G.playTone     = function() say("tone") end
_G.playHaptic   = function(d, p) say("haptic:" .. d .. "/" .. p) end
function H.said(pat)
  for _, s in ipairs(H.sounds) do if string.find(s, pat, 1, true) then return true end end
  return false
end
function H.clearSounds() H.sounds = {} end

-- io в стиле EdgeTX ----------------------------------------------------
_G.io = {
  open = function(name, mode)
    if mode == "r" then
      if H.files[name] == nil then return nil end
      return { name = name, pos = 1, mode = "r" }
    end
    H.files[name] = ""
    return { name = name, mode = "w" }
  end,
  read = function(f, n)
    local data = H.files[f.name] or ""
    local chunk = string.sub(data, f.pos, f.pos + n - 1)
    f.pos = f.pos + #chunk
    return chunk
  end,
  write = function(f, ...)
    local parts = {}
    for i = 1, select("#", ...) do parts[#parts+1] = tostring((select(i, ...))) end
    H.files[f.name] = (H.files[f.name] or "") .. table.concat(parts)
  end,
  close = function() end,
}

function H.load()
  H.drawn, H.items, H.fills, H.timers, H.sounds, H.altReads = {}, {}, {}, {}, {}, 0
  H.setTimers, H.resets = {}, 0
  _G.getGeneralSettings = (not H.noGeneralSettings) and generalSettings or nil
  return assert(loadfile(H.SRC .. "f3k.lua"))()
end
return H
