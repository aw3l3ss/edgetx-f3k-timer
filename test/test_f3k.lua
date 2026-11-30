package.path = (os.getenv("SP") or "test") .. "/?.lua;" .. package.path
local H = require("harness")

local pass, fail = 0, 0
local function ok(cond, name)
  if cond then pass = pass + 1; print("  ok   " .. name)
  else fail = fail + 1; print("  FAIL " .. name) end
end
local function has(hay, needle) return string.find(hay, needle, 1, true) ~= nil end
local function scr() return H.screen() end

local ENTER, EXIT = EVT_VIRTUAL_ENTER, EVT_VIRTUAL_EXIT
local NEXT, PREV, LONG = EVT_VIRTUAL_NEXT, EVT_VIRTUAL_PREV, EVT_VIRTUAL_ENTER_LONG

-- окно тура: кнопка SE (нажатие + отпускание) и ход времени
local function pressStart(s)
  H.swE = 1024;  s.background()
  H.swE = -1024; s.background()
end
-- шаг ровно в целых секундах: фаза мигания при этом не меняется
local function advance(s, sec)
  H.time = H.time + sec * 100
  s.background()
end

-- плашка режима TRAIN по макету A3: инверсия блока 83,9 45x28
local function trainBlock() return H.filled(83, 9, 45, 28) end
-- включить TRAIN: настройки -> ENTER на MODE -> курсор на YES -> ENTER -> выход
local function enableTrain(s)
  s.run(ENTER); s.run(ENTER); s.run(NEXT); s.run(ENTER); s.run(EXIT)
end

print("\n== 1. Макет A3: шапка и колонки ==")
H.blinkOn(); H.telemetry = true; H.modelName = "SNIPE 2"
H.txv, H.rxbt, H.t1, H.t2, H.alt = 8.0, 8.1, 83, 400, 42
local s = H.load(); s.init()
for i = 1, 30 do s.background() end
s.run(0)
local _, mnY = H.posOf("SNIPE 2")
ok(mnY == 0, "имя модели в шапке, y=0")
ok(has(scr(), "78%"), "заряд аппы процентами")
ok(has(scr(), "R98"), "RSSI в шапке")
ok(has(scr(), "FLIGHT") and has(scr(), "WINDOW"), "подписи FLIGHT и WINDOW в колонке")
local fx, fy = H.posOf("FLIGHT")
local wx, wy = H.posOf("WINDOW")
ok(fx == 86 and fy == 11, "FLIGHT в правой колонке (86, 11)")
ok(wx == 86 and wy == 39, "WINDOW в правой колонке (86, 39)")
ok(has(scr(), "8.1v") and has(scr(), "83%"), "батарея планера: вольты и проценты по кривой")
local vx, vy = H.posOf("8.1v")
ok(vx == 86 and vy == 47, "вольты планера в (86, 47)")

print("\n== 2. FAI: тихий индикатор, высоты нет ==")
ok(has(scr(), "FAI"), "слово FAI в колонке")
ok(not trainBlock(), "инверсного блока режима нет")
ok(not has(scr(), "A:"), "высоты на экране нет")
H.altReads = 0
for i = 1, 30 do s.background() end
ok(H.altReads == 0, "датчик высоты не читается")

print("\n== 3. TRAIN: индикатор — инверсия блока, а не слово ==")
enableTrain(s)
H.time = 600                       -- вспышка 5 c уже прошла
s.run(0)
ok(trainBlock(), "блок 83,9 45x28 залит — это и есть индикатор TRAIN")
ok(H.hasFlag("A: 42m", INVERS), "высота текущая белым по чёрному")
ok(H.hasFlag("M: 42m", INVERS) or H.hasFlag("M: 58m", INVERS), "высота максимум в блоке")
ok(not has(scr(), "FAI"), "слова FAI в TRAIN нет")

print("\n== 4. Вспышка плашки TRAIN 5 секунд ==")
local s2 = H.load(); H.time = 0; s2.init()
for i = 1, 30 do s2.background() end
enableTrain(s2)
H.time = 60                        -- фаза "погашено", вспышка ещё идёт
s2.run(0)
ok(not trainBlock(), "во время вспышки блок гаснет в тёмной фазе")
H.time = 660                       -- 6.6 c: вспышка закончилась, фаза тёмная
s2.run(0)
ok(trainBlock(), "после 5 секунд блок горит ровно, не мигает")

print("\n== 5. Последняя минута окна: инверсия зоны 2 Гц ==")
H.files = {}
local s3 = H.load(); H.time = 0; H.swE = -1024; s3.init()
pressStart(s3); advance(s3, 210)          -- 610 - 210 = 400 c остатка
s3.run(0)
ok(not H.filled(0, 37, 82, 27), "обычный ход: зона окна не инвертирована")
advance(s3, 355)                          -- остаток 45 c
H.blinkOn(); s3.run(0)
ok(H.filled(0, 37, 82, 27), "последняя минута: зона залита в светлой фазе")
H.blinkOff(); s3.run(0)
ok(not H.filled(0, 37, 82, 27), "в тёмной фазе заливки нет — время видно всегда")

print("\n== 6. Машина состояний окна на кнопке SE ==")
H.files = {}
local s4 = H.load(); H.time = 0; H.swE = -1024; s4.init()
s4.run(0)
ok(has(scr(), "PAUSE"), "после загрузки окно на паузе -> PAUSE")
pressStart(s4); s4.run(0)
ok(not has(scr(), "PAUSE"), "нажатие SE запускает окно")
ok(has(scr(), "START"), "первым идёт преролл (подпись START)")
advance(s4, 10); s4.run(0)
ok(has(scr(), "WINDOW"), "преролл кончился -> пошло окно")
pressStart(s4); s4.run(0)
ok(has(scr(), "PAUSE"), "нажатие SE на ходу ставит паузу")
pressStart(s4); s4.run(0)
ok(has(scr(), "START"), "следующее нажатие снова запускает с преролла")
H.clearSounds(); advance(s4, 610)
ok(H.said("rend.wav"), "окно истекло -> звучит конец тура")
s4.run(0)
ok(has(scr(), "PAUSE"), "и окно само встаёт на паузу")
pressStart(s4); s4.run(0)
ok(has(scr(), "START"), "из автопаузы кнопка снова даёт преролл")
-- удержание: одно срабатывание, а не переключение туда-обратно
pressStart(s4); s4.run(0)                 -- обратно на паузу
ok(has(scr(), "PAUSE"), "перед проверкой удержания окно на паузе")
H.swE = 1024
s4.background(); s4.background(); advance(s4, 2)
s4.run(0)
ok(not has(scr(), "PAUSE"), "удержание запускает окно один раз и не гасит его обратно")
H.swE = -1024; s4.background(); s4.run(0)
ok(not has(scr(), "PAUSE"), "отпускание кнопки ничего не меняет")

print("\n== 7. Нет телеметрии и потеря связи ==")
local s5 = H.load(); H.telemetry = false; H.rssi = 0
H.time = 0; s5.init()
for i = 1, 30 do s5.background() end
s5.run(0)
ok(has(scr(), "NO") and has(scr(), "SIGNAL"), "планер не включён -> NO SIGNAL")
ok(has(scr(), "R--"), "RSSI без связи -> R--")
H.telemetry = true; H.rssi = 98
for i = 1, 30 do s5.background() end
s5.run(0)
ok(has(scr(), "8.1v"), "связь появилась -> батарея планера видна")
H.rssi = 0                                   -- связь пропала в полёте
for i = 1, 5 do s5.background() end
H.blinkOn(); s5.run(0)
ok(has(scr(), "8.1v"), "потеря связи: последние значения сохраняются")
ok(has(scr(), "R98"), "потеря связи: RSSI показывает последнее значение")
H.blinkOff(); s5.run(0)
ok(not has(scr(), "R98"), "потеря связи: RSSI мигает")

print("\n== 8. Пороги батарей ==")
local s6 = H.load(); H.telemetry = true; H.rssi = 98; H.time = 0; s6.init()
H.rxbt = 7.73                                 -- 2S LiPo ~ 59 %
for i = 1, 30 do s6.background() end
H.blinkOff(); s6.run(0)
ok(not has(scr(), "7.7v"), "планер ниже 60 % -> строки мигают")
H.blinkOn(); s6.run(0)
ok(has(scr(), "7.7v") and not H.filled(83, 46, 45, 18), "ниже 60 % — только мигание, без инверсии")
H.clearSounds(); H.rxbt = 7.5                 -- ~ 47 %
for i = 1, 5 do s6.background() end
H.blinkOn(); s6.run(0)
ok(H.filled(83, 46, 45, 18), "ниже 50 % -> блок батареи заливается")
ok(H.said("num:"), "ниже 50 % -> голосом названо напряжение, один раз")
H.clearSounds()
for i = 1, 20 do s6.background() end
ok(#H.sounds == 0, "оповещение не повторяется")
H.txv = 6.9; s6.run(0)                        -- аппа ~ 38 %
ok(H.filled(0, 0, 19, 8), "аппа ниже 40 % -> инверсия в шапке")

print("\n== 9. FAI по умолчанию и защита ==")
local s7 = H.load(); H.time = 0; s7.init(); s7.run(0)
ok(H.said("file:/SOUNDS/ru/f3k/fai.wav"), "при старте объявляется FAI")
s7.run(ENTER); s7.run(0)
ok(has(scr(), "SETTINGS"), "ENTER открывает настройки")
s7.run(LONG); s7.run(0)
ok(has(scr(), "SETTINGS"), "долгое нажатие игнорируется")
s7.run(ENTER); s7.run(0)
ok(has(scr(), "NOT ALLOWED IN FAI!"), "ENTER на MODE открывает предупреждение")
ok(H.hasFlag(" NO ", INVERS), "курсор по умолчанию на NO")
ok(not has(scr(), "SETTINGS"), "диалог полноэкранный, меню не просвечивает")
H.clearSounds(); s7.run(ENTER); s7.run(0)
ok(not H.said("train.wav"), "ENTER на NO не включает TRAIN")
s7.run(ENTER); s7.run(NEXT); s7.run(ENTER)
ok(H.said("train.wav"), "переход на YES + ENTER включает TRAIN")
s7.run(EXIT)
ok(not has(H.files["/SCRIPTS/f3k.cfg"] or "", "mode"), "режим не пишется в конфиг")
local s8 = H.load(); s8.init(); H.time = 600; s8.run(0)
ok(not trainBlock(), "после перезагрузки снова FAI")

print("\n== 10. Кнопки: одно нажатие = один шаг ==")
local s9 = H.load(); s9.init()
s9.run(EVT_VIRTUAL_ENTER); s9.run(EVT_ENTER_BREAK); s9.run(0)
ok(has(scr(), "SETTINGS") and H.hasFlag("MODE", INVERS), "двойное событие ENTER = один шаг")
s9.run(EVT_VIRTUAL_NEXT); s9.run(EVT_DOWN_BREAK); s9.run(0)
ok(H.hasFlag("WINDOW", INVERS), "вниз -> ровно один пункт")
local s10 = H.load(); s10.init()
s10.run(EVT_ENTER_BREAK); s10.run(0)
ok(not has(scr(), "SETTINGS"), "legacy-коды игнорируются: EdgeTX шлёт виртуальные")

print("\n== 11. Голос тура и запрос по SF ==")
H.files = {}
local s11 = H.load(); H.time = 0; H.swE, H.sw = -1024, -1024; s11.init()
pressStart(s11); H.clearSounds()
advance(s11, 11)                          -- 610 -> 599, пересекли 600
ok(H.said("rstart.wav"), "старт тура озвучен на отметке WINDOW")
H.clearSounds(); advance(s11, 54)         -- 599 -> 545
advance(s11, 65)                          -- 545 -> 480
ok(#H.sounds == 0, "поминутной болтовни нет")
advance(s11, 421); ok(H.said("dur:60"), "1 минута")
H.clearSounds(); advance(s11, 29); ok(H.said("dur:30"), "30 секунд")
H.clearSounds(); advance(s11, 15); ok(H.said("dur:15"), "15 секунд")
H.clearSounds(); advance(s11, 5);  ok(H.said("num:10/0"), "10 числом")
H.clearSounds(); advance(s11, 10)
ok(H.said("rend.wav") and H.said("tone"), "конец тура + тон")

pressStart(s11); advance(s11, 210)        -- новый тур, остаток 400
H.clearSounds()
H.sw = 1024; s11.background()
ok(H.said("dur:400"), "SF озвучивает остаток окна")
H.clearSounds(); s11.background(); s11.background()
ok(#H.sounds == 0, "удержание SF не повторяет озвучку")
H.sw = -1024; s11.background()

print("\n== 12. Худший случай: всё максимальной длины ==")
local s12 = H.load()
H.modelName = "SKYWALKER123"; H.txv = 8.4; H.rxbt = 8.4; H.rssi = 100
H.t1 = 512; H.t2 = 720; H.alt = 428; H.time = 0
s12.init(); for i = 1, 30 do s12.background() end
enableTrain(s12); H.time = 600; s12.run(0)
ok(has(scr(), "SKYWALKER123"), "имя модели 12 символов целиком")
ok(has(scr(), "8.4v") and has(scr(), "100%"), "8.4v 100% помещаются")
ok(has(scr(), "R100"), "RSSI 100")
ok(trainBlock(), "блок TRAIN на месте")


print("\n== 13. Крупные цифры: начертание из макета, по месту ==")
H.files = {}
local s13 = H.load(); H.time = 0; H.telemetry = true; H.rssi = 98
H.swE = -1024; H.t1 = 83
s13.init(); for i = 1, 30 do s13.background() end
s13.run(0)
local bx1, by1, bx2, by2 = H.fillBounds()
ok(bx1 == 1, "цифры начинаются с x=1")
ok(bx2 <= 81, "правый край " .. bx2 .. " не заходит за границу колонки x=82")
ok(by1 == 11, "верхний таймер начинается с y=11")
ok(H.fillsWith(ERASE) == 0, "в обычной фазе всё чёрным, ERASE не используется")
pressStart(s13); advance(s13, 15); s13.run(0)
local _, y1b, _, y2b = H.fillBounds()
ok(y2b <= 61, "нижний таймер укладывается в экран (низ " .. y2b .. ")")
advance(s13, 550); H.blinkOn(); s13.run(0)
ok(H.filled(0, 37, 82, 27), "последняя минута: зона залита")
ok(H.fillsWith(ERASE) > 0, "и цифры выводятся белым (ERASE) поверх неё")
H.blinkOff(); s13.run(0)
ok(not H.filled(0, 37, 82, 27), "в тёмной фазе заливки нет, время видно")

print("\n== 14. Меню задаёт время: настройка пишется в Timer2 радио ==")
H.t2start, H.t2beep, H.t2 = 610, 2, 610      -- в радио 10:10 и голос включён
local s14 = H.load(); H.time = 0; s14.init()
ok(H.t2beep == 2, "при загрузке Timer2 радио не трогается")
s14.run(ENTER); s14.run(NEXT)                -- пункт WINDOW
s14.run(ENTER)                               -- 10:00 -> 11:00
s14.run(EXIT)                                -- сохранение
local st = H.lastSetTimer()
ok(st ~= nil and st.i == 1, "при выходе из меню вызван model.setTimer(1, ...)")
ok(H.t2beep == 0, "и тогда же глушится Countdown радио")
ok(H.t2start == 670, "Timer2 в радио стал WINDOW+PREROLL = 660+10 = 670")
ok(H.resets > 0, "таймер сброшен, новое время видно сразу")
s14.run(ENTER); s14.run(NEXT); s14.run(NEXT) -- PREROLL
s14.run(ENTER); s14.run(EXIT)                -- 10 -> 15
ok(H.t2start == 675, "PREROLL тоже уходит в радио (660+15)")

print("\n== 15. Идущий тур скрипт не трогает ==")
H.t2start, H.t2 = 670, 300                   -- тур идёт: value между 0 и start
local s15 = H.load(); s15.init()
local n = #H.setTimers
s15.run(ENTER); s15.run(NEXT); s15.run(ENTER); s15.run(EXIT)
ok(#H.setTimers == n, "во время тура model.setTimer не вызывается")
ok(H.t2start == 670, "start в радио не изменился на ходу")

print("\n== 16. Преролл: крупный отсчёт, потом чистое окно ==")
H.files = {}                                 -- чистый конфиг: WINDOW 10:00, PREROLL 10s
H.rxbt = 8.1                                 -- здоровая батарея: без заливки блока
local s16 = H.load(); H.time = 0; H.swE = -1024; s16.init()
pressStart(s16); advance(s16, 5)             -- преролл: осталось 5 c до тура
s16.run(0)
ok(has(scr(), "START"), "во время преролла подпись START")
ok(not has(scr(), "WINDOW"), "подписи WINDOW в прероллe нет")
local cx1, cy1, cx2, cy2 = H.fillBounds(37)   -- только зона окна
ok(cx1 >= 25 and cx2 <= 57, "одна цифра отсчёта по центру зоны")
ok(cy1 == 39 and cy2 <= 61, "и по вертикали в зоне окна")
H.clearSounds(); advance(s16, 5); s16.run(0)
ok(has(scr(), "WINDOW"), "с отметки WINDOW идёт окно")
ok(H.said("rstart.wav"), "и ровно в этот момент звучит старт тура")

print("\n== 17. Пауза при включении и кнопка старта в меню ==")
H.files = {}
local s17 = H.load(); H.time = 0; H.swE = -1024; s17.init(); s17.run(0)
ok(has(scr(), "PAUSE"), "сразу после включения — пауза, ничего не тикает")
s17.run(ENTER)
for i = 1, 8 do s17.run(NEXT) end            -- доходим до START KEY
s17.run(0)
ok(has(scr(), "START KEY") and has(scr(), "SE"), "в меню есть пункт START KEY = SE")


print("\n== 18. Нет getTime(): скрипт не падает (часы просто стоят) ==")
H.files = {}; H.noGetTime = true
H.time = 0; H.swE = -1024
local s18 = H.load()
local okInit = pcall(s18.init)
ok(okInit, "init переживает отсутствие getTime()")
local okRun = pcall(s18.run, 0)
ok(okRun, "отрисовка не падает")
ok(has(scr(), "PAUSE"), "и показывает паузу")
local okPress = pcall(function() pressStart(s18) end)
ok(okPress, "НАЖАТИЕ КНОПКИ не валит скрипт (регресс строки 272)")
s18.run(0)
ok(not has(scr(), "PAUSE"), "окно запустилось")
ok(has(scr(), "START"), "и пошёл преролл")
advance(s18, 11); s18.run(0)
ok(pcall(function() s18.run(0) end), "экран продолжает рисоваться без часов")
H.noGetTime = false


print("\n== 19. Битый конфиг и живучесть ==")
H.files = { ["/SCRIPTS/f3k.cfg"] = "win=\npre=abc\nмусор\nt1step=999999\n" }
H.noGetTime = false; H.time = 0; H.swE = -1024
local s19 = H.load()
ok(pcall(s19.init), "битый конфиг не валит init")
ok(pcall(function() pressStart(s19) end), "и кнопка работает")
s19.run(0)
ok(not has(scr(), "PAUSE"), "окно запустилось на значениях по умолчанию")

H.files = {}
local s20 = H.load(); H.time = 0; s20.init()
H.breakGetValue = true                    -- имитируем сбой внутри опроса
ok(pcall(function() s20.run(0) end), "рантайм-ошибка не убивает скрипт")
ok(pcall(function() s20.background() end), "и не убивает фоновый опрос")
H.breakGetValue = false
H.blinkOn(); s20.run(0)
ok(string.find(H.screen(), "boom") ~= nil or string.find(H.screen(), "f3k") ~= nil,
   "текст ошибки выводится на экран")


print("\n== 20. Мигание вдвое медленнее: 1 Гц ==")
H.files = {}
local s21 = H.load(); H.time = 0; H.swE = -1024; s21.init()
pressStart(s21); advance(s21, 565)           -- остаток 45 c: зона окна мигает
local function litAt(t)
  H.time = t
  s21.run(0)
  return H.filled(0, 37, 82, 27)
end
local base = 56500
ok(litAt(base) and litAt(base + 40), "первые полсекунды периода зона горит")
ok(not litAt(base + 50) and not litAt(base + 90), "вторые полсекунды погашена")
ok(litAt(base + 100), "период ровно 1 секунда (100 тиков), а не 0.5")

print("\n== 21. Время тура озвучивается с хвостом ==")
H.files = {}
local s22 = H.load(); H.time = 0; H.swE, H.sw = -1024, -1024; s22.init()
pressStart(s22); advance(s22, 11); H.clearSounds()
advance(s22, 539)                            -- 599 -> 60
ok(H.said("dur:60") and H.said("file:/SOUNDS/ru/f3k/tur.wav"),
   "1 минута -> \"минута\" + \"до конца тура\"")
H.clearSounds(); advance(s22, 30)
ok(H.said("dur:30") and H.said("tur.wav"), "30 секунд -> тоже с хвостом")
H.clearSounds(); advance(s22, 15)
ok(H.said("dur:15") and H.said("tur.wav"), "15 секунд -> тоже с хвостом")
H.clearSounds(); advance(s22, 5)
ok(H.said("num:10/0") and not H.said("tur.wav"),
   "последние 10 секунд -- голые числа, хвост не мешает счёту")
H.clearSounds(); H.sw = 1024; s22.background()
ok(H.said("tur.wav"), "запрос по SF тоже с хвостом")
H.sw = -1024; s22.background()
H.clearSounds(); H.t1 = 30; s22.background(); H.t1 = 60; s22.background()
ok(H.said("dur:60") and not H.said("tur.wav"),
   "секундомер полёта озвучивается БЕЗ хвоста -- их теперь не спутать")


print("\n== 22. Озвучка преролла ==")
H.files = {}
local s23 = H.load(); H.time = 0; H.swE = -1024; s23.init()
H.clearSounds(); pressStart(s23)
ok(H.said("num:10/0"), "старт: сразу объявлено 10")
H.clearSounds(); advance(s23, 1); ok(H.said("num:9/0"), "9")
H.clearSounds(); advance(s23, 1); ok(H.said("num:8/0"), "8")
H.clearSounds(); advance(s23, 7); ok(H.said("num:1/0"), "1")
H.clearSounds(); advance(s23, 1)
ok(H.said("rstart.wav") and not H.said("num:"), "на нуле преролла — старт тура, без числа")
H.clearSounds(); advance(s23, 60)
ok(not H.said("num:"), "дальше окно идёт молча, счёта преролла нет")
-- повторный запуск снова считает
pressStart(s23); H.clearSounds(); pressStart(s23)
ok(H.said("num:10/0"), "после перезапуска преролл считается заново")

print("\n== 23. Звуки режимов полёта ==")
H.files = {}
local s24 = H.load(); H.fmIdx, H.fmName = 0, "Cruise"; s24.init()
s24.background()                       -- первый такт только запоминает режим
local function switchTo(idx, name)
  H.clearSounds(); H.fmIdx, H.fmName = idx, name; s24.background()
end
switchTo(1, "Start")
ok(H.said("file:/SOUNDS/ru/f3k/start.wav"), "Start -> start.wav")
switchTo(2, "Speed")
ok(H.said("speed.wav"), "Speed -> speed.wav")
switchTo(3, "therm")
ok(H.said("therm.wav"), "therm -> therm.wav")
switchTo(4, "Therm")
ok(H.said("therm.wav"), "Therm -> тот же therm.wav (одна озвучка на обе термы)")
switchTo(5, "Brake")
ok(H.said("brake.wav"), "Brake -> brake.wav")
switchTo(0, "Cruise")
ok(H.said("cruise.wav"), "Cruise -> cruise.wav")
switchTo(6, "Custom")
ok(H.said("Custom.wav"), "режим не из таблицы -> файл по имени режима")


print("\n== 24. Вибро при смене режима полёта ==")
H.files = {}
local s25 = H.load(); H.fmIdx, H.fmName = 0, "Cruise"; s25.init()
H.clearSounds(); s25.background()
ok(not H.said("haptic:"), "при загрузке модели не вибрирует")
H.clearSounds(); H.fmIdx, H.fmName = 1, "Start"; s25.background()
ok(H.said("haptic:10/0"), "смена режима -> импульс 10")
ok(H.said("start.wav"), "и звук режима следом")
H.clearSounds(); s25.background(); s25.background()
ok(not H.said("haptic:"), "без смены режима вибро молчит")
-- выключение в меню
s25.run(ENTER)
for i = 1, 10 do s25.run(NEXT) end            -- доходим до HAPTIC
s25.run(0)
ok(has(scr(), "HAPTIC"), "пункт HAPTIC есть в меню")
-- список 0,5,10,15,20: с 10 следующий шаг 15, крутим до 0
for i = 1, 3 do s25.run(ENTER) end
s25.run(EXIT)
ok(has(H.files["/SCRIPTS/f3k.cfg"] or "", "hapt=0"), "длительность сохраняется, 0 = выкл")
H.clearSounds(); H.fmIdx, H.fmName = 2, "Speed"; s25.background()
ok(not H.said("haptic:"), "выключено -> вибро нет")
ok(H.said("speed.wav"), "а звук режима остаётся")


print("\n== 25. Модуль получает таблицу через vararg ==")
-- EdgeTX передаёт в "..." ровно то, что передало ядро: chunk(t).
local scrChunk = assert(loadfile(H.SRC .. "f3kscr.lua"))
local m = scrChunk({ model = "ZZTOP", txv = 8.0, on = true, t1 = 0, rem = 0,
                     win = 600, idle = true, cells = 2, rx = 0, fai = true,
                     fm = "NORM", rssi = 98, linked = true, ever = true })
ok(m.setup == nil, "модуль больше не экспортирует setup()")
m.run()
ok(has(scr(), "ZZTOP"), "имя модели из vararg попало на экран")


print("\n== 26. В обычной работе ошибок быть не должно ==")
-- Раньше ошибка в cfgLoad ловилась защитой и молча жила на экране:
-- тесты её не видели. Теперь проверяем явно.
H.files = { ["/SCRIPTS/f3k.cfg"] =
  "win=600\npre=10\nminCall=0\nt1step=30\nlaunchAlt=1\nshowRx=1\n" ..
  "rxCells=2\nstartSw=5\naskSw=6\nsayMode=1\nhapt=20\n" }
H.telemetry, H.rssi, H.time, H.swE = true, 98, 0, -1024
local s27 = H.load(); s27.init()
local function noErr(what)
  ok(not string.find(H.screen(), "attempt", 1, true)
     and not string.find(H.screen(), "cfgLoad", 1, true)
     and not string.find(H.screen(), "nil value", 1, true), what)
end
for i = 1, 30 do s27.background() end
s27.run(0); noErr("после загрузки и опроса экран чист")
pressStart(s27); advance(s27, 15); s27.run(0); noErr("после старта окна чист")
s27.run(ENTER); s27.run(0); s27.run(NEXT); s27.run(ENTER); s27.run(EXIT)
s27.run(0); noErr("после захода в настройки и выхода чист")
H.fmIdx, H.fmName = 1, "Start"; s27.background(); s27.run(0)
noErr("после смены режима полёта чист")

print("\n== 27. Настройки переживают перезагрузку ==")
H.files = {}
local s28 = H.load(); s28.init()
s28.run(ENTER)
for i = 1, 4 do s28.run(NEXT) end        -- MODE -> WINDOW -> PREROLL -> CALLS -> FLT CALL
s28.run(ENTER)                            -- 30s -> 60s
for i = 1, 6 do s28.run(NEXT) end         -- до HAPTIC
s28.run(ENTER)                            -- 10 -> 15
s28.run(EXIT)
local saved = H.files["/SCRIPTS/f3k.cfg"] or ""
ok(has(saved, "t1step=60"), "шаг озвучки полёта записан")
ok(has(saved, "hapt=15"), "длительность вибро записана")
local s29 = H.load(); s29.init()
s29.run(ENTER)
for i = 1, 4 do s29.run(NEXT) end
s29.run(0)
ok(has(scr(), "60s"), "после перезагрузки FLT CALL = 60s (раньше терялся)")
for i = 1, 6 do s29.run(NEXT) end
s29.run(0)
ok(has(scr(), "15"), "после перезагрузки HAPTIC = 15")


print("\n== 28. Радио вернуло не строку вместо имени модели ==")
-- Ровно то, что случилось на аппе: в имени оказался системный объект и
-- на экран лез "rotable: 0x8...".
H.files = {}
local realGetInfo = _G.model.getInfo
_G.model.getInfo = function() return { name = _G.model } end   -- не строка
local s30 = H.load(); s30.init(); s30.run(0)
ok(not string.find(H.screen(), "rotable", 1, true), "мусор на экран не попадает")
ok(has(scr(), "N?"), "вместо него короткая подсказка о типе")
_G.model.getInfo = function() error("нет такой функции") end
local s31 = H.load(); s31.init(); s31.run(0)
ok(has(scr(), "N?info"), "если getInfo недоступна — тоже подсказка, без падения")
_G.model.getInfo = realGetInfo
local s32 = H.load(); H.modelName = "SNIPE 2"; s32.init(); s32.run(0)
ok(has(scr(), "SNIPE 2"), "нормальное имя по-прежнему показывается")

print("\n== 29. Датчики через getSourceIndex / getSourceValue ==")
H.files = {}
H.telemetry, H.rssi, H.time, H.swE = true, 98, 0, -1024
H.alt, H.rxbt = 42, 8.1
H.srcLookups = 0
local s30 = H.load(); s30.init()
ok(H.srcLookups > 0, "индексы источников ищутся через getSourceIndex")
local before = H.srcLookups
for i = 1, 60 do s30.background() end
ok(H.srcLookups == before, "после находки индексы повторно не ищутся")
-- потеря связи в полёте: RSSI = 0 при живой телеметрии
H.rssi = 0
s30.background(); s30.run(0)
ok(has(scr(), "R--") or has(scr(), "R98"), "экран без связи не разваливается")

print("\n== 39. RSSI, найденный позже остальных датчиков ==")
H.files = {}
H.telemetry, H.rssi, H.time, H.swE = true, 98, 0, -1024
H.noRssiSrc = true                -- Alt и RxBt есть, RSSI ещё нет
local s41 = H.load(); s41.init()
for i = 1, 60 do s41.background() end
H.noRssiSrc = false               -- RSSI появился
for i = 1, 60 do s41.background() end
s41.run(0)
ok(has(scr(), "R98"), "индекс RSSI дорезолвился после Alt и RxBt")
H.noRssiSrc = false

print("\n== 30. Кнопки: только существующие, хранятся именем ==")
H.files = {}
H.hasSwitch = { SA = true, SB = true, SC = true, SD = true, SE = true, SF = true }
H.telemetry, H.rssi, H.time, H.swE, H.sw = true, 98, 0, -1024, -1024
local s31 = H.load(); s31.init()
s31.run(ENTER)
for i = 1, 8 do s31.run(NEXT) end            -- доходим до START KEY
s31.run(0)
ok(has(scr(), "START KEY"), "пункт START KEY на месте")
ok(has(scr(), "SE"), "значение показывается именем кнопки")
s31.run(EXIT)
ok(has(H.files["/SCRIPTS/f3k.cfg"] or "", "startSw=SE"), "в файл пишется имя, не индекс")
ok(has(H.files["/SCRIPTS/f3k.cfg"] or "", "ver=2"), "в файл пишется версия конфига")

print("\n== 31. Кнопки, которых на аппе нет, в меню не попадают ==")
H.files = {}
H.hasSwitch = { SA = true, SB = true, SE = true, SF = true }
local s32 = H.load(); s32.init()
s32.run(ENTER)
for i = 1, 8 do s32.run(NEXT) end
-- список теперь SA,SB,SE,SF: четыре нажатия ENTER возвращают на исходное
for i = 1, 4 do s32.run(ENTER) end
s32.run(0)
ok(has(scr(), "SE"), "цикл по четырём существующим кнопкам вернулся к SE")
H.hasSwitch = { SA = true, SB = true, SC = true, SD = true, SE = true, SF = true }

print("\n== 32. Старый конфиг мигрирует ==")
H.files = { ["/SCRIPTS/f3k.cfg"] =
  "win=480\npre=10\nminCall=1\nt1step=30\nlaunchAlt=1\nshowRx=1\n" ..
  "rxCells=2\nstartSw=1\naskSw=6\nsayMode=1\nhapt=5\n" }
local s33 = H.load(); s33.init()
s33.run(ENTER); s33.run(EXIT)
local saved = H.files["/SCRIPTS/f3k.cfg"] or ""
ok(has(saved, "ver=2"), "после миграции файл версии 2")
ok(has(saved, "startSw=SA"), "индекс 1 -> имя SA")
ok(has(saved, "askSw=SF"), "индекс 6 -> имя SF")
ok(has(saved, "hapt=5"), "старое вибро 5 остаётся 5: шкала та же")
ok(has(saved, "win=480"), "остальные настройки уцелели")
ok(has(saved, "calls=2"), "minCall=1 -> профиль NORM")

print("\n== 32b. Старый конфиг с minCall=0 мигрирует в RARE ==")
H.files = { ["/SCRIPTS/f3k.cfg"] =
  "win=600\npre=10\nminCall=0\nt1step=30\nlaunchAlt=1\nshowRx=1\n" ..
  "rxCells=2\nstartSw=5\naskSw=6\nsayMode=1\nhapt=5\n" }
local s33b = H.load(); s33b.init()
s33b.run(ENTER); s33b.run(EXIT)
local saved32b = H.files["/SCRIPTS/f3k.cfg"] or ""
ok(has(saved32b, "calls=1"), "minCall=0 -> профиль RARE")

print("\n== 33. Профили озвучки окна ==")
H.files = {}
H.telemetry, H.rssi, H.time, H.swE = true, 98, 0, -1024
local s34 = H.load(); s34.init()
s34.run(ENTER); s34.run(NEXT); s34.run(NEXT); s34.run(NEXT)   -- CALLS
s34.run(0)
ok(has(scr(), "CALLS"), "пункт CALLS заменил MINUTES")
ok(has(scr(), "RARE"), "по умолчанию профиль RARE (сегодняшний MINUTES=OFF)")
s34.run(ENTER); s34.run(0)
ok(has(scr(), "NORM"), "следующий профиль NORM")
s34.run(ENTER); s34.run(0)
ok(has(scr(), "FULL"), "следующий профиль FULL")
s34.run(EXIT)
local savedCalls = H.files["/SCRIPTS/f3k.cfg"] or ""
ok(has(savedCalls, "calls=3"), "профиль сохраняется числом")
ok(not has(savedCalls, "minCall"), "ключ minCall больше не пишется")

print("\n== 34. FULL добавляет метки 90, 45, 20 ==")
H.files = { ["/SCRIPTS/f3k.cfg"] = "ver=2\nwin=600\npre=0\ncalls=3\n" }
local s35 = H.load(); H.time = 0; H.swE = -1024; s35.init()
pressStart(s35)
-- Подходим к метке за два шага: на первом опросе после старта t2prev ещё
-- nil, скрипт только запоминает остаток и ничего не озвучивает. Прыжок
-- сразу на 90 звука бы не дал.
advance(s35, 509)                 -- осталось 91
H.clearSounds()
advance(s35, 1)                   -- осталось 90
ok(H.said("dur:90"), "метка 90 c озвучена в профиле FULL")
H.clearSounds(); advance(s35, 45) -- осталось 45
ok(H.said("dur:45"), "метка 45 c озвучена в профиле FULL")

print("\n== 35. RARE молчит на целых минутах ==")
H.files = { ["/SCRIPTS/f3k.cfg"] = "ver=2\nwin=600\npre=0\ncalls=1\n" }
local s36 = H.load(); H.time = 0; H.swE = -1024; s36.init()
pressStart(s36)
advance(s36, 60); H.clearSounds()
advance(s36, 60)                  -- осталось 8:00, целая минута
ok(not H.said("dur:480"), "в RARE целые минуты не озвучиваются")

print("\n== 36. SAY FM гасит только голос режима ==")
H.files = { ["/SCRIPTS/f3k.cfg"] = "ver=2\nsayFm=0\nhapt=20\n" }
local s37 = H.load(); H.fmIdx, H.fmName = 0, "Cruise"; s37.init()
H.clearSounds(); s37.background()
H.fmIdx, H.fmName = 1, "Start"; s37.background()
ok(not H.said("start.wav"), "SAY FM выключен -> звука режима нет")
ok(H.said("haptic:20/0"), "но вибро остаётся: у него своя настройка")
H.files = { ["/SCRIPTS/f3k.cfg"] = "ver=2\nsayFm=1\nhapt=20\n" }
local s38 = H.load(); H.fmIdx, H.fmName = 0, "Cruise"; s38.init()
H.clearSounds(); s38.background()
H.fmIdx, H.fmName = 1, "Start"; s38.background()
ok(H.said("start.wav"), "SAY FM включён -> звук режима звучит")

print("\n== 37. Проценты считаются по кривой разряда ==")
H.files = {}
H.telemetry, H.rssi, H.time, H.swE = true, 98, 0, -1024
-- Аппа заведомо не 100 % и не 0 %: раньше здесь стояло 8.4, блок передатчика
-- сам рисовал "100%" на весь раздел, и поиск подстроки удовлетворялся им.
-- "0%" при этом находился ВНУТРИ строки "100%" и не мог покраснеть вообще.
-- Поэтому проверяем ПОЗИЦИЮ текста в блоке планера: вольты там в (86, 47),
-- проценты строкой ниже, в (86, 55).
H.txv, H.rxbt = 7.6, 8.4
local s39 = H.load(); s39.init()
for i = 1, 30 do s39.background() end
s39.run(0)
local fx39, fy39 = H.posOf("100%")
ok(fx39 == 86 and fy39 == 55, "полная батарея планера -> 100 % в блоке планера")
H.rxbt = 7.4                      -- 3.70 в на банку: около 12 % по кривой LiPo
s39.background(); s39.run(0)
local mx39, my39 = H.posOf("13%")
if mx39 == nil then mx39, my39 = H.posOf("12%") end
ok(mx39 == 86 and my39 == 55, "3.70 в на банку -> около 12 % в блоке планера")
H.rxbt = 6.4                      -- ниже нижнего якоря
s39.background(); s39.run(0)
local zx39, zy39 = H.posOf("0%")
ok(zx39 == 86 and zy39 == 55, "ниже нижней точки кривой -> 0 % в блоке планера")

print("\n== 38. Имя модели не подменяется остатком памяти ==")
H.files = {}
H.telemetry, H.rssi, H.time, H.swE = true, 98, 0, -1024
H.modelName = "SNIPE 2"
H.freeMem = 2608                  -- меньше старого порога в 4096
local s40 = H.load(); s40.init()
for i = 1, 30 do s40.background() end
s40.run(0)
ok(has(scr(), "SNIPE 2"), "имя модели на экране при любом остатке памяти")
ok(not has(scr(), "M2608"), "подмены остатком памяти больше нет")
H.freeMem = 12000

print("\n== 40. Прошивка не отдала индексы кнопок ==")
-- Скан вырождается: getSwitchIndex молчит на все восемь кандидатов. Скрипт
-- обязан продолжать работать, кнопка старта — работать через откат по имени,
-- а сохранённая владельцем кнопка НЕ должна быть перезаписана на SA.
H.files = { ["/SCRIPTS/f3k.cfg"] =
  "ver=2\nwin=600\npre=10\ncalls=1\nt1step=30\nlaunchAlt=1\nshowRx=1\n" ..
  "rxCells=2\nstartSw=SE\naskSw=SF\nsayMode=1\nsayFm=1\nhapt=100\n" }
H.telemetry, H.rssi, H.time = true, 98, 0
H.txv, H.rxbt = 8.0, 8.1
H.swE, H.sw = -1024, -1024
H.noSwitchIdx = true
local s45 = H.load()
ok(pcall(s45.init), "вырожденный скан кнопок не валит init")
s45.run(0)
ok(has(scr(), "PAUSE"), "экран рисуется, скрипт жив")
pressStart(s45); s45.run(0)
ok(not has(scr(), "PAUSE"), "кнопка старта работает через откат по имени")
s45.run(ENTER); s45.run(EXIT)                -- заход в меню и выход = запись
ok(has(H.files["/SCRIPTS/f3k.cfg"] or "", "startSw=SE"),
   "сохранённая кнопка не перезаписана вырожденным сканом")
ok(has(H.files["/SCRIPTS/f3k.cfg"] or "", "askSw=SF"),
   "вторая кнопка тоже уцелела")
H.noSwitchIdx = false

print("\n== 40b. Прошивка не дала CHAR_DOWN ==")
-- Конкатенация "SE"..CHAR_DOWN — АРГУМЕНТ pcall: Lua считает её ДО входа в
-- защищённый вызов. Битая константа роняла весь init, а с ним и события,
-- и SHARED, и чтение конфига — то есть и саму запасную ветку выше.
H.files = {}
H.time, H.swE, H.sw = 0, -1024, -1024
local realDown = _G.CHAR_DOWN
_G.CHAR_DOWN = nil
local s46 = H.load()
ok(pcall(s46.init), "отсутствие CHAR_DOWN не валит init")
s46.run(0)
ok(not has(scr(), "ERR init"), "баннера ERR init нет")
pressStart(s46); s46.run(0)
ok(has(scr(), "START"), "кнопка старта всё равно запускает окно")
s46.run(ENTER); s46.run(0)
ok(has(scr(), "SETTINGS"), "события построены, меню открывается")
s46.run(EXIT)
_G.CHAR_DOWN = realDown

print("\n== 41. Первая установка на аппе без кнопки SE ==")
-- Файла настроек нет, значит cfgLoad выходит сразу. Умолчание startSw=SE всё
-- равно обязано быть сверено с аппаратурой, иначе владелец получает скрипт
-- с неработающей кнопкой старта и без единой подсказки.
H.files = {}
H.hasSwitch = { SA = true, SB = true, SC = true, SD = true, SF = true }
H.telemetry, H.rssi, H.time, H.swE, H.sw = true, 98, 0, -1024, -1024
local s47 = H.load(); s47.init()
s47.run(ENTER)
for i = 1, 8 do s47.run(NEXT) end            -- доходим до START KEY
s47.run(0)
ok(H.posOf("START KEY") ~= nil, "пункт START KEY на экране")
ok(H.posOf("SE") == nil, "кнопки SE, которой на аппе нет, в настройке не осталось")
ok(H.posOf("SA") ~= nil, "выбрана существующая кнопка")
s47.run(EXIT)
H.hasSwitch = { SA = true, SB = true, SC = true, SD = true, SE = true, SF = true }

print("\n== 42. Настройки вне диапазона приводятся в норму ==")
-- rxCells=0 давало деление на ноль: процент уходил в бесконечность (вечные
-- 100 % на севшей батарее), а порог предупреждения не срабатывал никогда.
-- Негодное значение заменяется ОБЪЯВЛЕННЫМ умолчанием 2, а не ближайшей
-- границей: единица на реальном 2S-паке завысила бы процент вдвое и снова
-- показала бы полный заряд на разряженной батарее. При 3.6 в и двух банках
-- это 1.8 в на банку, то есть 0 % — ниже нижнего якоря кривой.
H.files = { ["/SCRIPTS/f3k.cfg"] =
  "ver=2\nwin=600\npre=10\ncalls=7\nt1step=30\nlaunchAlt=1\nshowRx=5\n" ..
  "rxCells=0\nstartSw=SE\naskSw=SF\nsayMode=1\nsayFm=1\nhapt=100\n" }
H.telemetry, H.rssi, H.time, H.swE = true, 98, 0, -1024
H.txv, H.rxbt = 7.6, 3.6                     -- банка одна и разряжена
local s48 = H.load(); s48.init()
H.clearSounds()
for i = 1, 30 do s48.background() end
s48.run(0)
local px48, py48 = H.posOf("0%")
ok(px48 == 86 and py48 == 55, "процент планера считается по двум банкам, а не по нулю или одной")
ok(H.said("num:"), "и голосовое предупреждение о разряде срабатывает")
s48.run(ENTER); s48.run(EXIT)
local saved48 = H.files["/SCRIPTS/f3k.cfg"] or ""
ok(has(saved48, "rxCells=2"), "негодный rxCells=0 заменён умолчанием 2")
ok(has(saved48, "calls=3"), "calls=7 прижат к 3")
ok(has(saved48, "showRx=1"), "переключатель ON/OFF вне 0/1 приведён к 1")
-- Единица — законное значение, а не «почти ноль»: подмена умолчанием
-- касается только негодного диапазона, иначе владелец 1S-планера потерял бы
-- свою настройку при каждой загрузке.
H.files = { ["/SCRIPTS/f3k.cfg"] =
  "ver=2\nwin=600\npre=10\ncalls=1\nt1step=30\nlaunchAlt=1\nshowRx=1\n" ..
  "rxCells=1\nstartSw=SE\naskSw=SF\nsayMode=1\nsayFm=1\nhapt=100\n" }
local s49 = H.load(); s49.init()
s49.run(ENTER); s49.run(EXIT)
ok(has(H.files["/SCRIPTS/f3k.cfg"] or "", "rxCells=1"),
   "законный rxCells=1 не подменяется умолчанием")
H.txv, H.rxbt = 8.0, 8.1


print("\n== 43. Длительность вибро приводится к допустимой ==")
-- Шкала playHaptic на этой аппаратуре крупная: 20 ощущается нормально.
-- Значения из промежуточной версии (50..300) и из старого списка (2, 3)
-- в допустимый набор 0/5/10/15/20 не входят и обязаны сниматься к нему.
local function haptAfterLoad(text)
  H.files = { ["/SCRIPTS/f3k.cfg"] = text }
  local s44 = H.load(); H.time = 0; H.swE, H.sw = -1024, -1024; s44.init()
  s44.run(ENTER); s44.run(EXIT)
  return H.files["/SCRIPTS/f3k.cfg"] or ""
end
-- Сравниваем со ЗАВЕРШАЮЩИМ переводом строки: has() ищет подстроку, и без
-- него "hapt=10" нашлось бы внутри "hapt=100", то есть проверка не смогла
-- бы упасть.
ok(has(haptAfterLoad("ver=2\nhapt=100\n"), "hapt=20\n"),
   "длинное значение промежуточной версии снимается к 20")
ok(has(haptAfterLoad("ver=2\nhapt=300\n"), "hapt=20\n"),
   "самое длинное значение тоже снимается к 20")
ok(has(haptAfterLoad("win=600\nhapt=2\n"), "hapt=5\n"),
   "короткое значение старого списка поднимается до 5")
ok(has(haptAfterLoad("ver=2\nhapt=0\n"), "hapt=0\n"),
   "выключено остаётся выключенным, а не поднимается до 5")
ok(has(haptAfterLoad("ver=2\nhapt=15\n"), "hapt=15\n"),
   "законное значение из списка не трогается")
ok(has(haptAfterLoad("ver=2\nhapt=abc\n"), "hapt=10\n"),
   "нечисловое значение уходит на умолчание 10")


print("\n== 44. Мгновенный ноль от датчика планера не объявляется голосом ==")
-- После перехода на getSourceValue отсутствующее показание возвращается
-- НУЛЁМ, а не nil. Без защиты ноль проходит порог разряда, и на туре
-- голос объявляет "ноль вольт" — звук, ради которого пилот отвлечётся
-- от планера на экран.
H.files = {}
H.telemetry, H.rssi, H.time, H.swE = true, 98, 0, -1024
H.rxbt = 8.0
local s45 = H.load(); s45.init()
for i = 1, 30 do s45.background() end
H.clearSounds()
H.rxbt = 0                                    -- датчик моргнул нулём
for i = 1, 5 do s45.background() end
ok(not H.said("num:"), "ноль от датчика не объявляется как напряжение")
H.rxbt = 7.5                                  -- настоящий разряд, ~47 %
for i = 1, 5 do s45.background() end
ok(H.said("num:"), "настоящий разряд по-прежнему объявляется")

print("\n== 45. Несвежее показание планера не объявляется ==")
H.files = {}
H.rxbt, H.rssi, H.time, H.swE = 8.0, 98, 0, -1024
local s46 = H.load(); s46.init()
for i = 1, 30 do s46.background() end
H.clearSounds()
H.rxStale = true; H.rxbt = 3.0                -- датчик потерян, показание застыло
for i = 1, 5 do s46.background() end
ok(not H.said("num:"), "несвежее показание не объявляется")
H.rxStale = false
for i = 1, 5 do s46.background() end
ok(H.said("num:"), "снова свежее -> объявляется")

print("\n== 47. Метка версии в шапке настроек ==")
-- По метке видно, что радио выполняет свежий код, а не старый .luac
local s47 = H.load(); s47.init(); s47.run(0)
s47.run(ENTER); s47.run(0)
ok(scr():find("v1.1 ", 1, true) ~= nil, "header shows v1.1")
ok(scr():find("v25", 1, true) == nil and scr():find("v1.0 ", 1, true) == nil,
   "no stale version label")
-- "SETTINGS" занимает x=2..38, "EXIT=SAVE" начинается с x=78; метка
-- "v1.1 12K" шириной 34 px в SMLSIZE стоит посередине: x=42, зазоры 4 и 3 px
local verX
for _, it in ipairs(H.items) do
  if it.s:find("^v1%.1 ") then verX = it.x end
end
ok(verX == 42, "version label starts at x=42")
-- трёхзначное число килобайт не помещается до EXIT=SAVE: показываем не больше 99K
H.freeMem = 150000
local s47b = H.load(); s47b.init(); s47b.run(0)
s47b.run(ENTER); s47b.run(0)
ok(scr():find("v1.1 99K", 1, true) ~= nil, "memory capped at 99K")
ok(scr():find("146K", 1, true) == nil, "no 3-digit memory")
H.freeMem = 12000

print("\n== 48. Язык фраз по голосу радио ==")
-- ru -> русские фразы, любой другой язык -> английские; без API -> ru, как в 1.0
local function voiceCase(v, mode)
  H.files = {}                                  -- настройки по умолчанию: SAY MODE вкл
  H.voice = v
  H.noGeneralSettings = mode == "none"
  H.breakGeneralSettings = mode == "break"
  local sv = H.load(); sv.init(); sv.run(0)
end
voiceCase("en"); ok(H.said("file:/SOUNDS/en/f3k/fai.wav"), "voice en -> en")
voiceCase("ru"); ok(H.said("file:/SOUNDS/ru/f3k/fai.wav"), "voice ru -> ru")
voiceCase("de"); ok(H.said("file:/SOUNDS/en/f3k/fai.wav"), "voice de -> en")
voiceCase("en", "none")
ok(H.said("file:/SOUNDS/ru/f3k/fai.wav"), "no getGeneralSettings -> ru")
voiceCase("en", "break")
ok(H.said("file:/SOUNDS/ru/f3k/fai.wav") and scr():find("ERR", 1, true) == nil,
   "settings error -> ru, init survives")
H.voice, H.noGeneralSettings, H.breakGeneralSettings = "ru", false, false
H.files = {}

print(string.format("\n%d passed, %d failed", pass, fail))
os.exit(fail == 0 and 0 or 1)
