---------------------------------------------------------------------
-- F3K Timer 1.1 -- EdgeTX 2.11, ч/б экран 128x64 (проверено на FrSky X-Lite Pro)
--
--  Всё берётся из радио, скрипт показывает, озвучивает и настраивается:
--   * Timer1 = секундомер полёта (сброс взлётным режимом — в радио)
--   * Окно тура считает САМ СКРИПТ (системная функция сброса не нужна):
--     PAUSE -> [START KEY, по умолчанию SE] -> преролл -> окно -> 0 c ->
--     снова PAUSE. Повторное нажатие во время хода ставит на паузу.
--   * Режимы полёта: имена из модели; звук = <имя режима>.wav
--
--  ДВА РЕЖИМА РАБОТЫ:
--   * FAI   — соревнования. Высота НЕ выводится и НЕ озвучивается.
--             Состояние по умолчанию при каждой загрузке модели,
--             в конфиг никогда не сохраняется.
--   * TRAIN — тренировка. Высота видна и озвучивается.
--             Включается только так: SETTINGS -> MODE -> ENTER ->
--             в полноэкранном предупреждении перевести курсор на YES
--             -> ENTER. Выключается обратно одним нажатием ENTER.
--             Пока включён — мигает бейдж TRAIN.
--
--  УПРАВЛЕНИЕ (без удержаний — долгое нажатие перехватывает аппаратура):
--   * ENTER на главном экране — вкладка настроек
--   * вверх/вниз — выбор пункта, ENTER — изменить значение
--   * EXIT — выход из настроек с сохранением в /SCRIPTS/f3k.cfg
--   * кнопка START KEY (по умолчанию SE) — старт окна / пауза
--   * кнопка ASK KEY   (по умолчанию SF) — озвучить остаток окна тура
--
--  БАТАРЕИ:
--   * передатчик — 2 банки Li-Ion (18650/18500), сверху только проценты
--   * планер      — 2S LiPo, снизу вольты и проценты
--
--  tur.wav — хвост "до конца тура", звучит после времени окна, чтобы
--  его нельзя было спутать с озвучкой секундомера полёта.
--
--  ВАЖНО, чтобы не было двойной озвучки:
--   * Timer1: выключить "Огл. мин" / "Minute call"
--   * Timer2: "Обр. отсчёт" / "Countdown" поставить "Тихо" / "Silent"
--
--  Файлы положить в /SCRIPTS/TELEMETRY/ : f3k.lua, f3kscr.lua и f3kcfg.lua
--  (экран и меню — отдельные модули, в памяти всегда ровно один)
--  Звуки        в /SOUNDS/ru/f3k/ или /SOUNDS/en/f3k/ (по языку голоса
--                радио: ru — русские, любой другой — английские):
--                                   rstart.wav, rend.wav, tur.wav,
--                                   fai.wav, train.wav,
--                                   режимы полёта: cruise, start, speed,
--                                   therm, brake (таблица FM_SOUND)
---------------------------------------------------------------------

local SND         = "/SOUNDS/ru/f3k/"   -- уточняется в initAll() по языку
local ALT_SENSOR  = "Alt"
local RXBT_SENSOR = "RxBt"
local RSSI_SOURCE = "RSSI"
local TX_CELLS    = 2       -- банок Li-Ion в передатчике

-- Кандидаты. Реальный список собирается на init: чего нет на этой
-- аппаратуре, в меню не показывается.
local SW_CAND = { "SA", "SB", "SC", "SD", "SE", "SF", "SG", "SH" }
local SW_LIST, SW_IDX = {}, {}
-- true, когда прошивка не отдала ни одного индекса и кнопки опрашиваются
-- по-старому, по имени. Это страховка, а не рабочий путь.
local swLegacy = false

-- Имя режима полёта из модели -> имя файла в SND. Через таблицу, а не
-- напрямую по имени: карта в FAT, регистр там не различается, и без неё
-- "therm"/"Therm" всё равно указывали бы в один файл — здесь это сделано
-- осознанно (обе термы озвучиваются одинаково).
-- Режима нет в таблице — играем файл по самому имени режима.
local FM_SOUND = {
  ["Cruise"] = "cruise",
  ["Start"]  = "start",
  ["Speed"]  = "speed",
  ["therm"]  = "therm",
  ["Therm"]  = "therm",
  ["Brake"]  = "brake",
}

-- Настройки. Читает и пишет их модуль f3kcfg.lua — ВСЕ, КРОМЕ режима.
local cfg = {
  ver       = 2,    -- версия формата настроек
  win       = 600,  -- окно тура, с (метка "старт тура")
  pre       = 10,   -- преролл: на сколько раньше запускается Timer2, с
  calls     = 1,    -- профиль озвучки тура: 1 RARE, 2 NORM, 3 FULL
  t1step    = 30,   -- шаг озвучки секундомера полёта, с (0 = выкл)
  launchAlt = 1,    -- озвучка высоты броска (работает только в TRAIN)
  showRx    = 1,    -- показывать батарею планера
  rxCells   = 2,    -- банок LiPo в планере
  startSw   = "SE", -- кнопка старт/пауза окна, имя
  askSw     = "SF", -- кнопка запроса остатка, имя
  sayMode   = 1,    -- объявлять голосом FAI / TRAIN
  sayFm     = 1,    -- объявлять голосом смену лётного режима
  hapt      = 10,   -- вибро при смене режима, 0 = выкл. Документация EdgeTX
                    -- называет параметр playHaptic миллисекундами, но на
                    -- X-Lite Pro единица заметно крупнее: 20 ощущается как
                    -- нормальный отклик, а не как двадцатая доля секунды.
                    -- Проверено на аппаратуре, шкала та же, что была на
                    -- OpenTX. Допустимы 0, 5, 10, 15, 20.
}

-- =========================== СОСТОЯНИЕ =============================

local FAI = true                   -- ВСЕГДА true при загрузке модели
local haveAlt, haveRx = false, false
local sensorScan = 0
local t2rem, t2prev = 0, nil
local t1val, t1prev, t1mark = 0, 0, 0
local fltMax, launchSaid = 0, true
local fmIdx, fmName = -1, ""
local modelName = ""
local askPrev = false

local preSaid = nil          -- какая секунда преролла уже объявлена
local WIN_PAUSE, WIN_RUN = 0, 1
local winState, winEnd = WIN_PAUSE, 0
local startPrev = false

local linked, everLinked = false, false
local lastRssi, lastRxV = 0, 0
local t2idle = true
local trainFlashUntil = 0
local battWarned = false

local SCR_MAIN, SCR_CFG = 0, 1
local scr = SCR_MAIN

local errMsg = nil           -- текст ПЕРВОЙ рантайм-ошибки (для экрана)
local errTag = ""            -- какой участок упал
local stage  = ""            -- какой именно опрос выполняется прямо сейчас

-- Скрипт не должен умирать посреди тура: ловим ошибку, продолжаем работать
-- и показываем место. Пишем только первую — иначе tostring() на каждом
-- кадре плодит строки, то есть диагностика сама течёт по памяти.
local function safe(fn, a, tag)
  local ok, r = pcall(fn, a)
  if not ok then
    if errMsg == nil then errMsg, errTag = tostring(r), (tag or "?") .. stage end
    return nil
  end
  return r
end

-- --------------------------- часы ----------------------------------
-- getTime(): тики по 10 мс. Проверяем не только наличие функции, но и тип
-- результата — арифметика над nil валит скрипт целиком.

local function nowTicks()
  if getTime == nil then return 0 end
  local t = getTime()
  if type(t) ~= "number" then return 0 end
  return t
end

-- ------------------- фаза мигания (1 Гц) ---------------------------
-- Период 1 c = 100 тиков (тик = 10 мс), половину времени горит.

local function blinkOn()
  return (nowTicks() % 100) < 50
end

-- ------------------------ высота: один шлюз ------------------------
-- Единственное место, решающее, можно ли трогать высоту. В FAI — нельзя
-- ни показывать, ни озвучивать, ни копить максимум.

local function altOn()
  return (not FAI) and haveAlt
end

-- --------------------------- датчики -------------------------------
-- Индексы источников ищем один раз: getSourceIndex по документации
-- EdgeTX «computationally intensive», каждый кадр её звать нельзя.
-- Значение берём getSourceValue(id) — он же отдаёт признак свежести.
local SRC = { alt = nil, rx = nil, rssi = nil }

local function srcIndex(name)
  if getSourceIndex ~= nil then
    local ok, id = pcall(getSourceIndex, name)
    if ok and id ~= nil then return id end
  end
  if getFieldInfo ~= nil then          -- сборка без нового API
    local ok, fi = pcall(getFieldInfo, name)
    if ok and type(fi) == "table" then return fi.id end
  end
  return nil
end

-- Без pcall намеренно: сбой опроса обязан дойти до внешнего safe(),
-- иначе он станет невидимым и на экране не будет метки места.
local function srcValue(id)
  if id == nil then return 0, false end
  if getSourceValue ~= nil then
    local v, cur = getSourceValue(id)
    return v or 0, cur ~= false
  end
  return getValue(id) or 0, true
end

local function scanSensors()
  if SRC.alt  == nil then SRC.alt  = srcIndex(ALT_SENSOR)  end
  if SRC.rx   == nil then SRC.rx   = srcIndex(RXBT_SENSOR) end
  if SRC.rssi == nil then SRC.rssi = srcIndex(RSSI_SOURCE) end
  haveAlt = SRC.alt ~= nil
  haveRx  = SRC.rx  ~= nil
end

local function pollSensors()
  -- RSSI в гейте обязателен: на живой аппаратуре источник RSSI и датчики
  -- телеметрии (Alt/RxBt) резолвятся не одним сканом, а в разные моменты.
  -- Если выйти по одним Alt+RxBt, SRC.rssi может остаться nil навсегда —
  -- scanSensors() больше не позовётся, pollLink() будет вечно получать
  -- srcValue(nil) = (0, false), и связь до конца сессии будет "потеряна".
  if haveAlt and haveRx and SRC.rssi ~= nil then return end
  if sensorScan > 0 then
    sensorScan = sensorScan - 1
    return
  end
  sensorScan = 20
  scanSensors()
end

-- --------------------------- конфиг --------------------------------
-- Читаем настройки САМИ, а не через модуль: чтение обязано отработать при
-- загрузке модели и не должно зависеть от того, загрузился ли модуль.
-- Запись осталась в модуле настроек — она нужна только при выходе из меню.

-- Настройка могла не прочитаться из файла или прийти битой: любое
-- арифметическое действие над nil валит весь скрипт, поэтому все
-- значения из cfg берём только через num().
local function num(v, dflt)
  if type(v) == "number" then return v end
  return dflt
end

-- Резолвим кнопки в индексы EdgeTX один раз. Нажатием считается нижняя
-- позиция: раньше это было getValue(sw) > 512, то есть +1024.
local function scanSwitches()
  SW_LIST, SW_IDX = {}, {}
  swLegacy = false
  -- Разделитель считаем и проверяем ОДИН раз до цикла: конкатенация —
  -- аргумент pcall, Lua вычисляет её в кадре вызывающего, ДО входа в
  -- защищённый вызов. Битый CHAR_DOWN уронил бы весь init, а вместе с ним
  -- события, SHARED и чтение конфига — то есть и саму запасную ветку ниже.
  local down = CHAR_DOWN
  if type(down) ~= "string" then down = "" end
  for i = 1, #SW_CAND do
    local nm = SW_CAND[i]
    local ok, idx = pcall(getSwitchIndex, nm .. down)
    if ok and idx ~= nil then
      SW_LIST[#SW_LIST + 1] = nm
      SW_IDX[nm] = idx
    end
  end
  if #SW_LIST == 0 then                     -- прошивка списка не дала
    -- Косметический список без индексов означал бы мёртвые кнопки, поэтому
    -- вместе со списком включаем и старый способ опроса — как откат на
    -- getFieldInfo у датчиков.
    swLegacy = true
    for i = 1, #SW_CAND do SW_LIST[i] = SW_CAND[i] end
  end
end

local function swDown(name)
  if type(name) ~= "string" then return false end
  -- Прошивка не отдала индексы: читаем кнопку по имени, как раньше.
  if swLegacy then return (getValue(string.lower(name)) or 0) > 512 end
  local idx = SW_IDX[name]
  if idx == nil then return false end
  return getSwitchValue(idx) == true
end

local CFG_FILE = "/SCRIPTS/f3k.cfg"

-- Старый формат: кнопки хранились индексом в этом списке.
local OLD_SW = { "SA", "SB", "SC", "SD", "SE", "SF", "SG", "SH" }

local function cfgLoad()
  local f = io.open(CFG_FILE, "r")
  if f == nil then return end
  local t = ""
  while true do
    local c = io.read(f, 100)
    if c == nil or #c == 0 then break end
    t = t .. c
  end
  io.close(f)

  -- Сырые строки: значение приводим к числу только там, где ключ числовой.
  -- %w в имени ключа, а не %a: с буквами-только "t1step" разбирался как
  -- "step" и настройка шага озвучки полёта не восстанавливалась.
  local raw = {}
  for k, v in string.gmatch(t, "(%w+)=(%S+)") do raw[k] = v end

  for k, d in pairs(cfg) do
    local v = raw[k]
    if v ~= nil then
      if type(d) == "number" then
        local n = tonumber(v)
        if n ~= nil then cfg[k] = n end
      else
        cfg[k] = v
      end
    end
  end

  -- Гейт миграции — по версии В ФАЙЛЕ, а не по cfg: у cfg версия всегда
  -- актуальная, иначе свежий конфиг мигрировал бы сам себя.
  if (tonumber(raw.ver) or 0) < 2 then
    local si = tonumber(raw.startSw)
    local ai = tonumber(raw.askSw)
    if si ~= nil and OLD_SW[si] ~= nil then cfg.startSw = OLD_SW[si] end
    if ai ~= nil and OLD_SW[ai] ~= nil then cfg.askSw   = OLD_SW[ai] end
    cfg.calls = (tonumber(raw.minCall) == 1) and 2 or 1
  end
  cfg.ver = 2
end

-- Приведение настроек к тому, что аппаратура и код вообще выдерживают.
-- Отдельно от разбора файла: при первой установке файла нет, cfgLoad выходит
-- сразу, и внутри него эти проверки не выполнялись бы никогда — умолчания
-- уезжали бы на аппаратуру несверенными.
local function cfgSanitize()
  -- Кнопка обязана существовать на этой аппаратуре. Но если скан выродился,
  -- конфиг не трогаем: иначе поправимый сбой прошивки навсегда затрёт выбор
  -- владельца первым же cfgSave.
  if not swLegacy then
    if SW_IDX[cfg.startSw] == nil then cfg.startSw = SW_LIST[1] end
    if SW_IDX[cfg.askSw]   == nil then cfg.askSw   = SW_LIST[1] end
  end

  -- Профиль озвучки — индекс в CALL_MARK, вне 1..3 строки таблицы нет.
  local c = num(cfg.calls, 1)
  if c < 1 then c = 1 elseif c > 3 then c = 3 end
  cfg.calls = c

  -- Банок в планере. Ноль здесь — деление на ноль: процент заряда становится
  -- бесконечностью (то есть вечные 100 % на севшей батарее), а порог
  -- предупреждения не срабатывает никогда. Идиома "or 2" ноль не ловит:
  -- ноль в Lua ИСТИНЕН.
  -- Негодное значение заменяем ОБЪЯВЛЕННЫМ умолчанием (2), а не ближайшей
  -- границей: занижение числа банок ЗАВЫШАЕТ процент заряда — на реальном
  -- 2S-паке одна банка даёт вдвое большее напряжение, кривая упирается в
  -- верхний якорь, и на разряженной батарее горит 100 %. Это ровно тот
  -- отказ, ради которого clamp и добавлен. Единица, пришедшая из файла или
  -- выбранная в меню, остаётся законной.
  local n = num(cfg.rxCells, 2)
  if n < 1 or n > 2 then n = 2 end
  cfg.rxCells = n

  -- Длительность вибро. Допустимы 0, 5, 10, 15, 20 — всё остальное
  -- снимаем к ближайшему. Сюда попадают и значения из промежуточной
  -- версии, где список был 0..300: она опиралась на документацию EdgeTX,
  -- а та называет параметр миллисекундами, чего аппаратура не подтвердила.
  local h = num(cfg.hapt, 10)
  if h <= 0 then
    h = 0
  else
    if h < 5 then h = 5 elseif h > 20 then h = 20 end
    h = math.floor(h / 5 + 0.5) * 5
  end
  cfg.hapt = h

  -- Переключатели ON/OFF. Меню меняет их выражением 1 - v: любое значение
  -- вне 0/1 колеблется между двумя неверными и в норму само не приходит.
  local sw2 = { "launchAlt", "showRx", "sayMode", "sayFm" }
  for i = 1, #sw2 do
    cfg[sw2[i]] = (num(cfg[sw2[i]], 1) == 0) and 0 or 1
  end
end

-- ------------------------- таймер тура -----------------------------
-- Окно тура считает сам скрипт (см. ниже), но Timer2 в радио держим в
-- согласии с настройками: тот же старт и, главное, Countdown/минуты в
-- ТИХОМ режиме — иначе радио дублирует озвучку скрипта.
-- Идущий в радио отсчёт не трогаем ни при каких условиях.

-- Профили озвучки окна. Фиксированные метки лежат таблицей, а «каждая целая
-- минута» считается: длина окна настраивается, в таблицу её не зашить.
local CALL_NAME = { "RARE", "NORM", "FULL" }
local CALL_MARK = {
  { 60, 30, 15, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0 },
  { 60, 30, 15, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0 },
  { 90, 60, 45, 30, 20, 15, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0 },
}
local CALL_MIN = { false, true, true }

local function isMark(v, win)
  if v == win then return true end
  local p = num(cfg.calls, 1)
  if p < 1 or p > 3 then p = 1 end
  local m = CALL_MARK[p]
  for i = 1, #m do
    if v == m[i] then return true end
  end
  if CALL_MIN[p] and v > 60 and v < win and v % 60 == 0 then return true end
  return false
end

-- Время окна всегда произносим с хвостом "до конца тура" — иначе на слух
-- не отличить от озвучки секундомера полёта ("30 секунд" и там, и там).
local function sayTur(sec)
  playDuration(sec, 0)
  playFile(SND .. "tur.wav")
end

local function playMark(th)
  if th == num(cfg.win, 600) then
    playFile(SND .. "rstart.wav")              -- "старт тура"
  elseif th == 0 then
    playFile(SND .. "rend.wav")                -- "тур окончен"
    playTone(800, 300, 0)
  elseif th >= 15 then
    sayTur(th)                                 -- "1 минута до конца тура"
  else
    playNumber(th, 0)                          -- 10, 9, 8 ... 1
  end
end

local function t2Announce(prev, cur)
  local win = num(cfg.win, 600)
  local from = prev - 1
  if from - cur > 60 then from = cur + 60 end   -- после большого скачка
  local hit = nil
  for v = from, cur, -1 do
    if isMark(v, win) then hit = v end          -- берём самый "срочный"
  end
  if hit ~= nil then playMark(hit) end
end

-- Окно тура ведёт САМ СКРИПТ: системная функция сброса в радио не нужна.
--   PAUSE --SE--> преролл --само--> окно --0 c--> PAUSE (само)
--     ^                                  |
--     +----------- SE (пауза) -----------+

local function winStart()
  local total = num(cfg.win, 600) + num(cfg.pre, 10)
  preSaid  = nil
  winState = WIN_RUN
  winEnd   = nowTicks() + total * 100                 -- тик = 10 мс
  t2rem    = total
  t2prev   = nil                       -- старт без озвучки меток
  t2idle   = false
end

local function winPause()
  winState = WIN_PAUSE
  t2prev   = nil
  t2idle   = true
end

local function pollT2()
  if winState ~= WIN_RUN then
    t2idle = true
    return
  end
  local rem = math.ceil((winEnd - nowTicks()) / 100)
  if rem < 0 then rem = 0 end

  -- преролл: считаем вслух последние 10 секунд до старта тура
  local win = num(cfg.win, 600)
  if rem > win then
    local left = rem - win
    if left ~= preSaid and left >= 1 and left <= 10 then
      preSaid = left
      playNumber(left, 0)
    end
  end

  if t2prev == nil or rem > t2prev then
    t2prev = rem
  elseif rem < t2prev then
    t2Announce(t2prev, rem)            -- метки: старт тура, 60/30/15, 10..0
    t2prev = rem
  end
  t2rem  = rem
  t2idle = false
  if rem <= 0 then winPause() end      -- окно истекло -> пауза сама
end

-- кнопка старт/пауза (по умолчанию SE)
local function pollStartKey()
  local v = swDown(cfg.startSw)
  if v and not startPrev then
    if winState == WIN_RUN then winPause() else winStart() end
  end
  startPrev = v
end

-- ------------- запрос остатка окна кнопкой (по умолчанию SF) --------

local function sayRemaining()
  local rem = math.floor(t2rem + 0.5)
  if rem > 0 then
    sayTur(rem)
  else
    playFile(SND .. "rend.wav")
  end
end

local function pollAsk()
  local v = swDown(cfg.askSw)
  if v and not askPrev then sayRemaining() end
  askPrev = v
end

-- --------------------- секундомер полёта (Timer1) ------------------

local function pollT1()
  local t = model.getTimer(0)
  t1val = (t and t.value) or 0

  if t1val < t1prev then             -- сброс взлётным режимом
    t1mark, fltMax, launchSaid = 0, 0, false
  end

  if altOn() then
    local a = srcValue(SRC.alt)
    if a > fltMax then fltMax = a end
  else
    fltMax = 0                       -- в FAI максимум не копится вообще
  end

  -- высота броска: через 3 c после старта секундомера, только в TRAIN
  if cfg.launchAlt == 1 and altOn() and (not launchSaid) and t1val >= 3 then
    launchSaid = true
    local a = math.floor(fltMax + 0.5)
    if a > 0 then playNumber(a, 9) end -- 9 = метры
  end

  local step = num(cfg.t1step, 30)
  if step > 0 then
    local mark = math.floor(t1val / step) * step
    if mark > t1mark then
      t1mark = mark
      if mark > 0 then playDuration(mark, 0) end
    end
  end
  t1prev = t1val
end

-- ------------------------ режимы полёта ----------------------------

local function trim(s)
  if type(s) ~= "string" then return "" end
  local i, j = 1, #s
  while i <= j and string.sub(s, i, i) == " " do i = i + 1 end
  while j >= i and string.sub(s, j, j) == " " do j = j - 1 end
  return string.sub(s, i, j)
end

local function pollFM()
  local i, name = getFlightMode()
  if i ~= fmIdx then
    local n = trim(name)
    if fmIdx >= 0 then
      -- вибро: рука узнаёт о смене режима раньше, чем ухо
      local h = num(cfg.hapt, 10)
      if h > 0 and playHaptic ~= nil then playHaptic(h, 0) end
      if n ~= "" and num(cfg.sayFm, 1) == 1 then
        playFile(SND .. (FM_SOUND[n] or n) .. ".wav")
      end
    end
    fmIdx, fmName = i, n
  end
end

-- ------------------- связь и батарея планера ------------------------

local function pollLink()
  local r, cur = srcValue(SRC.rssi)
  linked = cur and r > 0
  if linked then
    everLinked = true
    lastRssi = r
    if haveRx then
      -- Удержание делаем явно: srcValue отдаёт 0, а не nil, поэтому прежнее
      -- "or lastRxV" не срабатывало и ноль затирал живое показание.
      local v, cur = srcValue(SRC.rx)
      if cur and v > 0 then lastRxV = v end
    end
  end
end

-- Ниже 50 % — голосом один раз, с возвратом порога на 60 %.
-- Порог по напряжению на банку: 3.84 в ~ 50 % ёмкости LiPo, 3.87 ~ 60 %
-- (55 % по той же таблице — это 3.85).
-- Кривая разряда живёт в модуле экрана, ядру она не нужна.
local function pollBatt()
  if not (linked and haveRx) then return end
  -- Показание обязано быть свежим и положительным. srcValue отдаёт НОЛЬ за
  -- отсутствующее значение, а не nil, и без этой проверки мгновенный ноль
  -- от датчика прошёл бы порог разряда: посреди тура голос объявил бы
  -- "ноль вольт". Несвежее показание не объявляем по той же причине —
  -- ровно так же устроен и pollLink.
  local v, cur = srcValue(SRC.rx)
  if not cur or v <= 0 then return end
  local u = v / num(cfg.rxCells, 2)
  if u < 3.84 and not battWarned then
    battWarned = true
    playNumber(math.floor(v * 10 + 0.5), 1, PREC1)   -- "7.6 вольта"
  elseif u > 3.87 then
    battWarned = false
  end
end

-- ------------------------- общий цикл ------------------------------

local function tick()
  stage = "S"; pollSensors()
  stage = "L"; pollLink()
  stage = "B"; pollBatt()
  stage = "K"; pollStartKey()
  stage = "W"; pollT2()
  stage = "T"; pollT1()
  stage = "M"; pollFM()
  stage = "A"; pollAsk()
  stage = ""
end

-- --------------------- переключение режима -------------------------

local function setMode(fai)
  if FAI == fai then return end
  FAI = fai
  if not fai then
    trainFlashUntil = nowTicks() + 500  -- 5 c мигания плашки TRAIN
  end
  if cfg.sayMode == 1 then
    playFile(SND .. (fai and "fai.wav" or "train.wav"))
  end
  if fai then fltMax = 0 end
end

-- ---------------------- события кнопок -----------------------------
-- Длинных нажатий не используем: их перехватывает меню аппаратуры.
--
-- EdgeTX шлёт только виртуальные события, поэтому арбитража наборов здесь
-- нет и не нужно: в EV лежат ровно четыре виртуальных кода. Любой другой код
-- (в том числе legacy-коды старых прошивок и длинное нажатие) в таблице не
-- находится, evAction отдаёт nil и событие просто игнорируется — ровно это
-- проверяет раздел 10 тестов.

-- Код события -> действие (1 вниз, 2 вверх, 3 ввод, 4 выход).

local EV = {}

local function buildEvents()
  if EVT_VIRTUAL_NEXT  ~= nil then EV[EVT_VIRTUAL_NEXT]  = 1 end
  if EVT_VIRTUAL_PREV  ~= nil then EV[EVT_VIRTUAL_PREV]  = 2 end
  if EVT_VIRTUAL_ENTER ~= nil then EV[EVT_VIRTUAL_ENTER] = 3 end
  if EVT_VIRTUAL_EXIT  ~= nil then EV[EVT_VIRTUAL_EXIT]  = 4 end
end

local function evAction(event)
  return EV[event]
end

-- ------------------------- модули экранов --------------------------
-- Загружен ровно один модуль: у ч/б аппаратур на всё 128-192 КБ ОЗУ, и
-- документация EdgeTX прямо рекомендует делить телеметрийный скрипт на
-- подгружаемые части. Переключение освобождает предыдущий модуль и
-- вызывает сборку мусора.

local SCR_FILE = "/SCRIPTS/TELEMETRY/f3kscr.lua"
local MOD_CFG_FILE = "/SCRIPTS/TELEMETRY/f3kcfg.lua"
local MOD_SCR, MOD_CFG = 1, 2

local mod, modKind = nil, 0
local V = {}                       -- состояние для модуля экрана
local SHARED = nil                 -- общая таблица для модуля настроек
local idleTicks = 0                -- сколько тактов экран не рисовался

local function unloadMod()
  mod, modKind = nil, 0
  if collectgarbage ~= nil then collectgarbage() end
end

local function loadMod(kind)
  if modKind == kind and mod ~= nil then return end
  unloadMod()
  if loadScript == nil then return end
  local file, arg = SCR_FILE, V
  if kind == MOD_CFG then file, arg = MOD_CFG_FILE, SHARED end
  local okc, chunk = pcall(loadScript, file)
  if not okc or chunk == nil then return end
  -- EdgeTX передаёт аргумент чанка штатно, вызываем chunk(arg).
  local okr, m = pcall(chunk, arg)
  if okr and type(m) == "table" then
    mod, modKind = m, kind
  end
end

-- Всё, что нужно нарисовать, кладём в V: модуль экрана ничего не считает
-- и никуда не лезет сам.
local function fillV()
  V.on     = blinkOn()
  V.txv    = getValue("tx-voltage") or 0
  if type(modelName) == "string" then V.model = modelName else V.model = "" end
  V.err    = nil
  V.rssi   = lastRssi
  V.linked = linked
  V.ever   = everLinked
  V.t1     = t1val
  V.fai    = FAI
  V.fm     = fmName or ""
  V.flash  = nowTicks() < trainFlashUntil
  V.alt    = altOn() and (srcValue(SRC.alt)) or nil
  V.max    = fltMax
  V.idle   = t2idle
  V.rem    = t2rem
  V.win    = num(cfg.win, 600)
  V.rx     = (haveRx and cfg.showRx == 1) and lastRxV or 0
  V.cells  = num(cfg.rxCells, 2)
end

local function handle(event)
  if event == nil or event == 0 then return end
  if evAction(event) == 3 then scr = SCR_CFG end   -- ENTER открывает меню
end

-- ---------------------- интерфейс EdgeTX ---------------------------

-- Папка фраз по языку голоса радио: числа радио берёт из пака этого языка,
-- и фразы скрипта должны звучать на нём же. Нет API или ошибка — русский.
local function voiceDir()
  if getGeneralSettings == nil then return "/SOUNDS/ru/f3k/" end
  local okS, gs = pcall(getGeneralSettings)
  if not okS or type(gs) ~= "table" or gs.voice == nil or gs.voice == "ru" then
    return "/SOUNDS/ru/f3k/"
  end
  return "/SOUNDS/en/f3k/"
end

local function initAll()
  SND = voiceDir()
  FAI = true                         -- режим НИКОГДА не восстанавливается
  haveAlt, haveRx = false, false
  SRC.alt, SRC.rx, SRC.rssi = nil, nil, nil
  sensorScan = 0
  scanSwitches()                     -- список кнопок нужен до чтения конфига
  scanSensors()
  buildEvents()
  scr, idleTicks = SCR_MAIN, 0

  SHARED = {
    cfg = cfg, SW = SW_LIST, num = num,
    setMode = setMode, ev = evAction,
    isFai = function() return FAI end,
    callName = CALL_NAME,
  }

  -- Конфиг читает и применяет модуль настроек: держать этот код в главном
  -- скрипте постоянно память не позволяет. Загрузили, прочитали, отпустили.
  safe(cfgLoad, nil, "cfgLoad")      -- настройки читаем сами, до всего
  safe(cfgSanitize, nil, "cfgFix")   -- и сверяем с аппаратурой и диапазонами

  local t = model.getTimer(0)
  t1prev = (t and t.value) or 0
  t1val  = t1prev
  local st = num(cfg.t1step, 30)
  t1mark = (st > 0) and math.floor(t1prev / st) * st or 0
  launchSaid = true                  -- не болтать сразу после включения
  t2prev, fltMax = nil, 0

  -- Имя модели: радио вернуло не строку (на аппе в имя попадала системная
  -- rotable), поэтому проверяем тип на каждом шаге. Если имя недоступно,
  -- показываем короткую подсказку "N?<тип>" вместо мусора.
  local okInfo, info = pcall(model.getInfo)
  if okInfo and type(info) == "table" then
    if type(info.name) == "string" then
      modelName = trim(info.name)
    else
      modelName = "N?" .. type(info.name)
    end
  else
    modelName = "N?info"
  end

  askPrev   = swDown(cfg.askSw)
  startPrev = swDown(cfg.startSw)
  winState, winEnd, t2rem = WIN_PAUSE, 0, 0
  t2idle = true
  if cfg.sayMode == 1 then playFile(SND .. "fai.wav") end
end

local function run(event)
  safe(tick, nil, "tick")
  idleTicks = 0

  if scr == SCR_CFG then
    safe(loadMod, MOD_CFG, "loadCfg")
    if mod == nil then
      scr = SCR_MAIN                       -- модуль не загрузился
    else
      local ok, alive = pcall(mod.run, event)
      if not ok then
        errMsg, errTag = tostring(alive), "cfgRun"
        scr = SCR_MAIN
        unloadMod()
      elseif alive == false then
        scr = SCR_MAIN
        unloadMod()
      end
      return 0
    end
  end

  safe(handle, event, "keys")
  safe(loadMod, MOD_SCR, "loadScr")
  if mod ~= nil then
    safe(fillV, nil, "fillV")              -- сбор данных тоже под защитой
    safe(mod.run, nil, "draw")
  else
    lcd.clear()
    lcd.drawText(1, 20, "SCR MODULE FAILED", SMLSIZE)
  end

  -- Ошибку показываем ПОСЛЕ модуля и поверх всего: если модуль упал на
  -- середине отрисовки, текст всё равно должен быть виден. Две строки по
  -- 25 символов — это как раз начало сообщения с именем файла и строкой.
  -- Ошибка: метка места и начало сообщения, поверх всего.
  -- Метку места пишем крупно и отдельно: по ней ищется причина, а текст
  -- ошибки от прошивки бывает нечитаемым (приходит системный объект).
  if errMsg ~= nil then
    local m = string.match(errMsg, "[^/]*$") or errMsg
    lcd.drawFilledRectangle(0, 40, 128, 24)
    lcd.drawText(2, 41, "ERR " .. errTag, MIDSIZE + INVERS)
    lcd.drawText(1, 55, m:sub(1, 25), SMLSIZE + INVERS)
  end
  return 0
end

local function background()
  safe(tick, nil, "bg")
  -- Экран телеметрии закрыт: через ~2 секунды отпускаем модуль экрана,
  -- чтобы в фоне память занимало только ядро.
  if mod ~= nil and modKind == MOD_SCR then
    idleTicks = idleTicks + 1
    if idleTicks > 200 then unloadMod() end
  end
end

local function init()
  safe(initAll, nil, "init")
end

return { init = init, background = background, run = run }
