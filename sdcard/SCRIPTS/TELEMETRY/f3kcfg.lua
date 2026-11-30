---------------------------------------------------------------------
-- F3K Timer -- экран настроек. Отдельный модуль: главный скрипт грузит
-- его через loadScript() при входе в меню и отпускает при выходе, после
-- чего вызывает collectgarbage(). В памяти всегда ровно один экран.
--
-- Файл положить рядом: /SCRIPTS/TELEMETRY/f3kcfg.lua
---------------------------------------------------------------------

-- Общую таблицу получаем первым значением vararg: ядро вызывает chunk(SHARED).
-- Тип проверяем так же, как в f3kscr.lua: без проверки индексация nil валит
-- сам чанк, ядро видит только "модуль не загрузился" и меню молча не
-- открывается. С проверкой сбой доходит до экрана меткой ERR cfgRun.
local S = ...
if type(S) ~= "table" then S = {} end
local cfg, num, SW = S.cfg, S.num, S.SW

local WIN_LIST  = { 180, 240, 300, 360, 420, 480, 540, 600, 660, 720 }
local PRE_LIST  = { 0, 5, 10, 15, 20, 30 }
local STEP_LIST = { 0, 15, 30, 60 }
local CELL_LIST = { 1, 2 }
local HAPT_LIST = { 0, 5, 10, 15, 20 }
local CALL_LIST = { 1, 2, 3 }

-- Пункты заданы данными, а не парой замыканий на каждый.
--   kind 1 = значение из списка, 2 = вкл/выкл, 3 = переключатель, 4 = режим
--   fmt  1 = мм:сс, 2 = секунды, 3 = секунды или OFF, 4 = банки "2S",
--        5 = мс или OFF, 6 = имя профиля озвучки
local M = {
  { n = "MODE",      kind = 4 },
  { n = "WINDOW",    kind = 1, key = "win",       list = WIN_LIST,  fmt = 1 },
  { n = "PREROLL",   kind = 1, key = "pre",       list = PRE_LIST,  fmt = 2 },
  { n = "CALLS",     kind = 1, key = "calls",     list = CALL_LIST, fmt = 6 },
  { n = "FLT CALL",  kind = 1, key = "t1step",    list = STEP_LIST, fmt = 3 },
  { n = "LAUNCH",    kind = 2, key = "launchAlt" },
  { n = "RX BATT",   kind = 2, key = "showRx" },
  { n = "RX CELLS",  kind = 1, key = "rxCells",   list = CELL_LIST, fmt = 4 },
  { n = "START KEY", kind = 3, key = "startSw" },
  { n = "ASK KEY",   kind = 3, key = "askSw" },
  { n = "HAPTIC",    kind = 1, key = "hapt",      list = HAPT_LIST, fmt = 5 },
  { n = "SAY MODE",  kind = 2, key = "sayMode" },
  { n = "SAY FM",    kind = 2, key = "sayFm" },
}

local ROWS = 3
local sel, top = 1, 1
local ask, askYes = false, false     -- окно подтверждения TRAIN

local function itemValue(it)
  local k = it.kind
  if k == 2 then
    return cfg[it.key] == 1 and "ON" or "OFF"
  elseif k == 3 then
    return cfg[it.key]
  elseif k == 1 then
    local v = num(cfg[it.key], 0)
    local f = it.fmt
    if f == 1 then return string.format("%d:%02d", math.floor(v / 60), v % 60) end
    if f == 4 then return v .. "S" end
    if v == 0 and (f == 3 or f == 5) then return "OFF" end
    if f == 5 then return "" .. v end
    if f == 6 then return S.callName[v] or "?" end
    return v .. "s"
  end
  return S.isFai() and "FAI" or "TRAIN"
end

local function itemCycle(it)
  local k = it.kind
  if k == 2 then
    cfg[it.key] = 1 - cfg[it.key]
  elseif k == 3 then
    local cur, i = cfg[it.key], 1
    for j = 1, #SW do if SW[j] == cur then i = j end end
    cfg[it.key] = SW[i % #SW + 1]
  elseif k == 1 then
    local l, cur, nxt = it.list, num(cfg[it.key], 0), nil
    for i = 1, #l do
      if l[i] == cur then nxt = l[i % #l + 1] break end
    end
    cfg[it.key] = nxt or l[1]
  end
end


-- --------- конфиг и таймер радио: живут здесь, а не в главном ---------
local CFG_FILE = "/SCRIPTS/f3k.cfg"

local KEYS = { "ver", "win", "pre", "calls", "t1step", "launchAlt", "showRx",
               "rxCells", "startSw", "askSw", "sayMode", "sayFm", "hapt" }

local function cfgSave()
  local f = io.open(CFG_FILE, "w")
  if f == nil then return end
  for i = 1, #KEYS do
    local k = KEYS[i]
    io.write(f, k, "=", cfg[k], "\n")
  end
  io.close(f)            -- режим сознательно НЕ пишется в файл
end

local function t2Running(t)
  return (t.start or 0) > 0 and t.value > 0 and t.value < t.start
end

local function syncRadioTimer()
  if model.setTimer == nil then return end
  local t = model.getTimer(1)
  if t == nil then return end
  if t2Running(t) then return end            -- тур идёт — не вмешиваемся
  local want = num(cfg.win, 600) + num(cfg.pre, 10)
  if (t.start or 0) == want and (t.countdownBeep or 0) == 0
     and t.minuteBeep ~= true then
    return                                   -- уже настроено как надо
  end
  model.setTimer(1, { start = want, countdownBeep = 0, minuteBeep = false })
  if model.resetTimer ~= nil then model.resetTimer(1) end
end


-- ---------------------------- экраны -------------------------------

local function drawMenu()
  lcd.clear()
  lcd.drawFilledRectangle(0, 0, 128, 10)
  lcd.drawText(2, 1, "SETTINGS", SMLSIZE + INVERS)
  -- свободная память Lua-машины: видно запас, пока настраиваешься.
  -- Больше 99K не показываем: трёхзначное число наезжает на EXIT=SAVE
  if getAvailableMemory ~= nil then
    local free = getAvailableMemory()
    if type(free) == "number" then
      lcd.drawText(42, 1, "v1.1 " .. math.min(99, math.floor(free / 1024)) .. "K",
                   SMLSIZE + INVERS)
    end
  end
  lcd.drawText(78, 1, "EXIT=SAVE", SMLSIZE + INVERS)

  for r = 0, ROWS - 1 do
    local i = top + r
    if i > #M then break end
    local y = 13 + r * 17
    local it = M[i]
    local flag = (i == sel) and INVERS or 0
    lcd.drawText(2, y, it.n, MIDSIZE + flag)
    local vf = 0
    if it.kind == 4 and not S.isFai() then vf = BLINK end
    lcd.drawText(74, y, itemValue(it), MIDSIZE + flag + vf)
  end

  local trackY, trackH = 12, 51
  lcd.drawLine(126, trackY, 126, trackY + trackH, SOLID, FORCE)
  local thumbH = math.floor(trackH * ROWS / #M + 0.5)
  local thumbY = trackY + math.floor(trackH * (top - 1) / #M + 0.5)
  lcd.drawFilledRectangle(125, thumbY, 3, thumbH)
end

-- Полноэкранное предупреждение: меню под ним НЕ рисуется, иначе на
-- 128x64 всё сливается в кашу.
local function drawAsk()
  lcd.clear()
  lcd.drawFilledRectangle(0, 0, 128, 11)
  lcd.drawText(26, 2, "TRAINING MODE", SMLSIZE + INVERS)
  lcd.drawText(4, 16, "ALTITUDE WILL BE",   SMLSIZE)
  lcd.drawText(4, 25, "SHOWN AND SPOKEN.",  SMLSIZE)
  lcd.drawText(4, 34, "NOT ALLOWED IN FAI!", SMLSIZE)
  lcd.drawText(14, 48, " NO ",  MIDSIZE + (askYes and 0 or INVERS))
  lcd.drawText(74, 48, " YES ", MIDSIZE + (askYes and INVERS or 0))
end

-- Возвращает false, когда пользователь вышел из настроек.
local function run(event)
  local a = S.ev(event)

  if ask then
    if a == 1 or a == 2 then
      askYes = not askYes                  -- курсор: NO <-> YES
    elseif a == 3 then
      if askYes then S.setMode(false) end  -- TRAIN только осознанно
      ask = false
    elseif a == 4 then
      ask = false                          -- отказ: остаёмся в FAI
    end
    drawAsk()
    return true
  end

  if a == 4 then
    cfgSave()
    syncRadioTimer()                       -- меню -> Timer2 в радио
    drawMenu()
    return false
  elseif a == 1 then
    sel = sel % #M + 1
  elseif a == 2 then
    sel = (sel - 2) % #M + 1
  elseif a == 3 then
    local it = M[sel]
    if it.kind == 4 then
      if S.isFai() then
        askYes, ask = false, true          -- курсор всегда стартует с NO
      else
        S.setMode(true)                    -- обратно в FAI — одним нажатием
      end
    else
      itemCycle(it)
    end
  end

  if sel < top then top = sel end
  if sel > top + ROWS - 1 then top = sel - ROWS + 1 end

  if ask then drawAsk() else drawMenu() end
  return true
end

return { run = run }
