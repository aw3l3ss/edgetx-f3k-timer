---------------------------------------------------------------------
-- F3K Timer -- главный экран. Отдельный модуль по той же причине, что и
-- f3kcfg.lua: EdgeTX рекомендует делить телеметрийный скрипт на
-- подгружаемые части, и в памяти держится ровно один экран.
--
-- Модуль ничего не считает и никуда не лезет: рисует по таблице V,
-- которую заполняет главный скрипт и передаёт первым значением vararg.
--
-- Файл положить рядом: /SCRIPTS/TELEMETRY/f3kscr.lua
---------------------------------------------------------------------

-- Таблицу состояния получаем первым значением vararg: ядро вызывает
-- chunk(V), EdgeTX передаёт её без изменений.
local V = ...
if type(V) ~= "table" then V = {} end

-- Заряд по напряжению на банку. Таблицы разряда: пары «В на банку, %» по
-- убыванию, между соседними точками — линейная интерполяция. Раньше здесь
-- стояли две прямые с изломом (памяти на таблицы не хватало), они
-- врали на 2-3 % в рабочей зоне.
local LIPO = { 4.20,100, 4.15,95, 4.11,90, 4.08,85, 4.02,80, 3.98,75, 3.95,70,
               3.91,65,  3.87,60, 3.85,55, 3.84,50, 3.82,45, 3.80,40, 3.79,35,
               3.77,30,  3.75,25, 3.73,20, 3.71,15, 3.69,10, 3.61,5,  3.27,0 }
local LION = { 4.20,100, 4.15,95, 4.11,90, 4.08,85, 4.02,80, 3.98,75, 3.95,70,
               3.91,65,  3.87,60, 3.83,55, 3.79,50, 3.75,45, 3.71,40, 3.68,35,
               3.64,30,  3.60,25, 3.55,20, 3.51,15, 3.44,10, 3.35,5,  3.00,0 }

local function pct(v, cells, curve)
  local u = v / cells
  if u >= curve[1] then return 100 end
  for i = 1, #curve - 3, 2 do
    local hv, hp, lv, lp = curve[i], curve[i+1], curve[i+2], curve[i+3]
    if u >= lv then
      return math.floor(lp + (hp - lp) * (u - lv) / (hv - lv) + 0.5)
    end
  end
  return 0
end

-- ---------------- крупные цифры таймеров ---------------------------
-- Начертание из макета: клетка 16, глиф 15 x 23, толщина сегмента 3 px.
-- Сегменты одной плоской таблицей x,y,w,h подряд (a g d f b e c), цифры —
-- битовыми масками: выглядит как в макете, но в памяти дёшево.
--
--      a          a верх, g середина, d низ,
--    f   b        f/b верхние боковые, e/c нижние боковые.
--      g
--    e   c
--      d

local SEG = { 0,0,15,3,  0,10,15,3,  0,20,15,3,  0,0,3,13,
              12,0,3,13, 0,10,3,13,  12,10,3,13 }
local DIG = { 125, 80, 55, 87, 90, 79, 111, 81, 127, 95 }   -- 0..9

local function segChar(x, y, ch, flags)
  if ch == ":" then
    lcd.drawFilledRectangle(x + 6, y + 6,  3, 3, flags)
    lcd.drawFilledRectangle(x + 6, y + 14, 3, 3, flags)
    return
  end
  local d = string.byte(ch) - 48
  if d < 0 or d > 9 then return end
  local m = DIG[d + 1]
  for i = 0, 6 do
    if m % 2 == 1 then
      local o = i * 4
      lcd.drawFilledRectangle(x + SEG[o+1], y + SEG[o+2], SEG[o+3], SEG[o+4], flags)
    end
    m = math.floor(m / 2)
  end
end

-- "MM:SS" = 5 клеток по 16 = 80 px, левый край 1 -> занимает 1...80
local function bigTimer(y, sec, white)
  if sec == nil or sec < 0 then sec = 0 end
  local mn = math.floor(sec / 60)
  if mn > 99 then mn = 99 end
  local str = string.format("%02d:%02d", mn, sec % 60)
  local f = FORCE
  if white then f = ERASE or FORCE end
  for i = 1, #str do
    segChar(1 + (i - 1) * 16, y, string.sub(str, i, i), f)
  end
end

-- Отсчёт преролла: одна-две крупные цифры по центру зоны шириной 82
local function bigCount(y, n)
  if n == nil or n < 0 then n = 0 elseif n > 99 then n = 99 end
  local str = string.format("%d", n)
  local sx = 1 + math.floor((80 - #str * 16) / 2)
  for i = 1, #str do
    segChar(sx + (i - 1) * 16, y, string.sub(str, i, i), FORCE)
  end
end

local function altStr(v, has)
  if not has then return " --m" end
  return string.format("%3dm", math.floor(v + 0.5))
end

-- Блок "значение + порог": ниже warn мигает, ниже crit ещё и инвертируется.
-- Одинаково устроены и заряд аппы в шапке, и заряд планера в колонке.
local function battBlock(x, y, l1, l2, p, warn, crit, fx, fy, fw, fh, on)
  if p < crit then
    if not on then return end
    lcd.drawFilledRectangle(fx, fy, fw, fh)
    lcd.drawText(x, y, l1, INVERS)
    if l2 then lcd.drawText(x, y + 8, l2, INVERS) end
    return
  end
  if p < warn and not on then return end
  lcd.drawText(x, y, l1, 0)
  if l2 then lcd.drawText(x, y + 8, l2, 0) end
end

-- ---------------------------- экран --------------------------------

local function run()
  lcd.clear()
  local on = V.on

  -- ---- шапка: заряд аппы, имя модели, RSSI --------------------------
  local txp = pct(V.txv or 0, 2, LION)
  battBlock(0, 0, txp .. "%", nil, txp, 50, 40, 0, 0, 19, 8, on)

  -- Имя модели. Тип проверяем прямо здесь: если прошивка отдала не строку,
  -- на экран не должен лезть системный объект.
  local mn = V.model
  if type(mn) ~= "string" or mn == "" then mn = "MODEL" end
  if #mn > 12 then mn = string.sub(mn, 1, 12) end
  lcd.drawText(math.floor((128 - #mn * 6) / 2 + 0.5), 0, mn, 0)

  local rs
  if V.ever then
    rs = "R" .. math.floor(V.rssi or 0)
  else
    rs = "R--"
  end
  if V.linked or on then                 -- нет связи: RSSI мигает
    lcd.drawText(128 - #rs * 6, 0, rs, 0)
  end

  lcd.drawLine(0, 8, 127, 8, SOLID, FORCE)
  lcd.drawLine(82, 9, 82, 63, SOLID, FORCE)

  -- ---- таймер полёта: доминанта -------------------------------------
  bigTimer(11, V.t1 or 0, false)

  -- ---- правая колонка, верхний блок ---------------------------------
  local fm = tostring(V.fm or "")
  if fm == "" then fm = "FM" end
  if #fm > 6 then fm = string.sub(fm, 1, 6) end

  if V.fai then
    lcd.drawText(86, 11, "FLIGHT", 0)
    lcd.drawText(86, 19, "FAI", 0)
    lcd.drawText(86, 27, fm, 0)
  elseif (not V.flash) or on then
    -- 5 секунд после включения TRAIN плашка мигает, дальше горит ровно
    lcd.drawFilledRectangle(83, 9, 45, 28)
    lcd.drawText(86, 11, fm, INVERS)
    lcd.drawText(86, 19, "A:" .. altStr(V.alt or 0, V.alt ~= nil), INVERS)
    lcd.drawText(86, 27, "M:" .. altStr(V.max or 0, V.alt ~= nil), INVERS)
  end

  -- ---- зона окна тура -----------------------------------------------
  lcd.drawLine(0, 36, 81, 36, SOLID, FORCE)
  local pre = false
  if V.idle then
    lcd.drawText(26, 47, "PAUSE", INVERS)   -- тур не начат или отсчитал
  else
    local shown = V.rem or 0
    if shown < 0 then shown = 0 end
    pre = shown > (V.win or 600)
    if pre then                             -- преролл: счёт до старта тура
      bigCount(39, shown - (V.win or 600))
    elseif shown <= 60 and on then          -- последняя минута: инверсия
      lcd.drawFilledRectangle(0, 37, 82, 27)
      bigTimer(39, shown, true)
    else
      bigTimer(39, shown, false)
    end
  end
  lcd.drawText(86, 39, pre and "START" or "WINDOW", 0)

  -- ---- правая колонка, нижний блок: батарея планера ------------------
  if (V.rx or 0) > 0 then
    local rp = pct(V.rx, V.cells or 2, LIPO)
    battBlock(86, 47, string.format("%.1fv", V.rx), rp .. "%",
              rp, 60, 50, 83, 46, 45, 18, on)
  elseif on then
    lcd.drawText(86, 47, "NO", 0)
    lcd.drawText(86, 55, "SIGNAL", 0)
  end
end

return { run = run }
