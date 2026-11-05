-- Shared tooltip switch and legacy RCC control descriptions.
local Help={}
local enabled
local hints={
  MUTE="Полностью выключить мониторный сигнал.",
  DIM="Временно уменьшить громкость мониторинга.",
  MONO="Суммировать левый и правый каналы в моно.",
  L="Слушать только левый канал.", R="Слушать только правый канал.",
  MID="Слушать центральную составляющую стереосигнала (L + R).",
  SIDE="Слушать боковую составляющую стереосигнала (L - R).",
  SUB="Прослушивание самого низкого диапазона.", LOW="Прослушивание низких частот.",
  MIDS="Прослушивание средних частот.", HIGH="Прослушивание высоких частот.",
  MIX="Переключить прослушивание на микс проекта.",
  REF="Переключить прослушивание на активный референс.",
  SYNC="Референс следует транспорту и позиции проекта.",
  FREE="Независимое воспроизведение референса.",
  LOOP="Включить или выключить цикл референса и связанный цикл проекта.",
  EASY="Компактное представление референс-плеера.",
  ADV="Расширенные органы управления референс-плеером.",
  AGM="Автоматическое выравнивание громкости референса.",
  MON="Мониторный режим референс-плеера.",
  ROOF="Коррекция наушников Roof Control.",
  SONARWORKS="Выбрать обработку Sonarworks.",
  REALPHONES="Выбрать обработку Realphones.",
  ["HP EQ"]="Включить или выключить эквализацию наушников.",
  ["TRUE ST"]="Режим True Stereo в Roof Control.",
  MAIN="Основной режим мониторинга Roof Control.",
  CUBES="Проверка микса на эмуляции компактных мониторов.",
  PHONE="Проверка микса на эмуляции телефонного динамика.",
  VINYL="Режим проверки Vinyl.", FULL="Полный диапазон мониторинга.",
  SLEW="Режим проверки Slew.", GUI="Открыть интерфейс выбранного эффекта.",
  SUM="Показывать суммарную форму волны.", STEREO="Показывать левый и правый каналы раздельно.",
  ["Update catalog"]="Обновить список рекомендованных профилей AutoEq через интернет.",
  ["Download / apply profile"]="Скачать профиль выбранных наушников и применить его в Roof Control.",
  ["After EQ"]="Показать расчётную АЧХ после параметрической коррекции. Preamp в график не включён.",
  ["..."]="Дополнительные действия с профилями и каталогом наушников.",
  Metering="Анализаторы, референсы и мониторный контроль.",
  Sample="Браузер сэмплов с предпрослушиванием.",
  ["LEVEL & LOUDNESS"]="Уровни и громкость. CMP сравнивает MIX и REF. Нажмите заголовок, чтобы свернуть блок.",
  WAVEFORM="Форма сигнала во времени. Доступны скорость, вертикальный масштаб и стереопредставление.",
  SPECTRUM="Частотный баланс. MIX/MAST — характер отображения; COMPARE — сравнение с референсом.",
  ["SPATIAL ANALYZER"]="Стереокартина, корреляция фазы и ширина сигнала.",
  REFERENCE="Слоты референсов. Перетащите аудиофайл на слот; исходный файл не копируется.",
  ["HP CORRECTION"]="Профили наушников и эмуляции систем прослушивания.",
  ["GUITAR TUNER"]="Монофонический тюнер мониторного сигнала. Используйте MIX и один инструмент.",
  ["Waveform Speed"]="Длительность видимого отрезка формы волны.",
  ["Vertical Zoom"]="Вертикальный масштаб формы волны; звук не меняется.",
}
-- English-only display for now. Russian originals remain intact above/below.
local english={
  ["Полностью выключить мониторный сигнал."]="Mute the monitoring signal.",
  ["Временно уменьшить громкость мониторинга."]="Temporarily reduce the monitoring level.",
  ["Суммировать левый и правый каналы в моно."]="Sum the left and right channels to mono.",
  ["Слушать только левый канал."]="Listen to the left channel only.",
  ["Слушать только правый канал."]="Listen to the right channel only.",
  ["Слушать центральную составляющую стереосигнала (L + R)."]="Listen to the mid component (L + R).",
  ["Слушать боковую составляющую стереосигнала (L - R)."]="Listen to the side component (L - R).",
  ["Прослушивание самого низкого диапазона."]="Monitor the sub-bass range.",
  ["Прослушивание низких частот."]="Monitor the low-frequency range.",
  ["Прослушивание средних частот."]="Monitor the midrange.",
  ["Прослушивание высоких частот."]="Monitor the high-frequency range.",
  ["Переключить прослушивание на микс проекта."]="Listen to the project mix.",
  ["Переключить прослушивание на активный референс."]="Listen to the active reference.",
  ["Референс следует транспорту и позиции проекта."]="Synchronize reference playback with the project transport and position.",
  ["Независимое воспроизведение референса."]="Play the reference independently of the project.",
  ["Включить или выключить цикл референса и связанный цикл проекта."]="Toggle the reference loop and linked project loop.",
  ["Компактное представление референс-плеера."]="Use the compact reference player layout.",
  ["Расширенные органы управления референс-плеером."]="Show advanced reference player controls.",
  ["Автоматическое выравнивание громкости референса."]="Automatically match the reference level.",
  ["Мониторный режим референс-плеера."]="Reference player monitoring mode.",
  ["Коррекция наушников Roof Control."]="Headphone correction with Roof Control.",
  ["Выбрать обработку Sonarworks."]="Select Sonarworks correction.",
  ["Выбрать обработку Realphones."]="Select Realphones correction.",
  ["Включить или выключить эквализацию наушников."]="Enable or disable headphone EQ.",
  ["Режим True Stereo в Roof Control."]="Roof Control True Stereo mode.",
  ["Основной режим мониторинга Roof Control."]="Roof Control main monitoring mode.",
  ["Проверка микса на эмуляции компактных мониторов."]="Check the mix using compact-monitor emulation.",
  ["Проверка микса на эмуляции телефонного динамика."]="Check the mix using phone-speaker emulation.",
  ["Режим проверки Vinyl."]="Vinyl monitoring check.",
  ["Полный диапазон мониторинга."]="Full-range monitoring.",
  ["Режим проверки Slew."]="Slew monitoring check.",
  ["Открыть интерфейс выбранного эффекта."]="Open the selected effect interface.",
  ["Показывать суммарную форму волны."]="Display the summed waveform.",
  ["Показывать левый и правый каналы раздельно."]="Display left and right waveforms separately.",
  ["Обновить список рекомендованных профилей AutoEq через интернет."]="Update the recommended AutoEq profile catalog online.",
  ["Скачать профиль выбранных наушников и применить его в Roof Control."]="Download the selected headphone profile and apply it in Roof Control.",
  ["Показать расчётную АЧХ после параметрической коррекции. Preamp в график не включён."]="Show the predicted response after parametric EQ. The graph excludes preamp gain.",
  ["Дополнительные действия с профилями и каталогом наушников."]="Additional headphone profile and catalog actions.",
  ["Анализаторы, референсы и мониторный контроль."]="Analyzers, references and monitoring controls.",
  ["Браузер сэмплов с предпрослушиванием."]="Sample browser with audio preview.",
  ["Уровни и громкость. CMP сравнивает MIX и REF. Нажмите заголовок, чтобы свернуть блок."]="Levels and loudness. CMP compares MIX and REF. Click the heading to collapse this module.",
  ["Форма сигнала во времени. Доступны скорость, вертикальный масштаб и стереопредставление."]="Waveform over time, with speed, vertical zoom and stereo display controls.",
  ["Частотный баланс. MIX/MAST — характер отображения; COMPARE — сравнение с референсом."]="Frequency balance. MIX/MAST change display ballistics; COMPARE overlays the reference.",
  ["Стереокартина, корреляция фазы и ширина сигнала."]="Stereo image, phase correlation and signal width.",
  ["Слоты референсов. Перетащите аудиофайл на слот; исходный файл не копируется."]="Reference slots. Drop an audio file onto a slot; the original file is not copied.",
  ["Профили наушников и эмуляции систем прослушивания."]="Headphone correction profiles and listening-system emulations.",
  ["Монофонический тюнер мониторного сигнала. Используйте MIX и один инструмент."]="Monophonic tuner for the monitor signal. Use MIX with one instrument.",
  ["Длительность видимого отрезка формы волны."]="Duration of the visible waveform.",
  ["Вертикальный масштаб формы волны; звук не меняется."]="Waveform vertical zoom; audio is unchanged.",
  ["Скорость формы волны: меняет видимый интервал времени. Звук не меняется; двойной клик по ползунку — сброс."]="Waveform speed changes the displayed time span, not the audio. Double-click the slider to reset.",
  ["Вертикальный масштаб формы волны. Не меняет уровень аудио. Двойной клик — сброс."]="Waveform vertical zoom does not change audio level. Double-click to reset.",
  ["Выбрать сохранённый профиль коррекции наушников."]="Select a saved headphone correction profile.",
  ["Выбрать пресет внешней системы коррекции."]="Select a preset for the external correction system.",
  ["Параметры коррекции наушников Realphones."]="Realphones headphone correction controls.",
  ["Параметры комнатной эмуляции Realphones."]="Realphones room emulation controls.",
  ["Нажмите, чтобы увеличить или уменьшить анализатор. Правый клик — доступные настройки."]="Click to expand or reduce the analyzer. Right-click for available settings.",
  ["MIX: быстрое отображение спектра для работы с миксом. Это не переключатель прослушивания."]="MIX: responsive spectrum display for mixing. This does not switch the audio source.",
  ["MAST: более плавное отображение спектра для мастеринга. Обработка звука не меняется."]="MAST: smoother spectrum display for mastering. Audio processing is unchanged.",
  ["Переключить вертикальный диапазон спектра: 30, 40, 60 или 90 дБ."]="Cycle the spectrum vertical range: 30, 40, 60 or 90 dB.",
  ["Слот референса. Перетащите сюда аудиофайл. Правый клик — действия со слотом."]="Reference slot. Drop an audio file here. Right-click for slot actions.",
  ["Всплывающие подсказки: включить / выключить. Настройка сохраняется."]="Enable or disable tooltips. This preference is saved.",
  ["Мониторный контроль. Нажмите Monitor, чтобы свернуть или развернуть секцию."]="Monitoring controls. Click Monitor to collapse or expand this section.",
}
function Help.Enabled()
  if enabled==nil then enabled=not reaper.GetExtState or reaper.GetExtState("RCC","tooltips_enabled")~="0" end
  return enabled
end
function Help.SetEnabled(value)
  enabled=value==true
  if reaper.SetExtState then reaper.SetExtState("RCC","tooltips_enabled",enabled and "1" or "0",true) end
end
function Help.Show(ctx,text)
  text=english[text] or text
  if Help.Enabled() and reaper.ImGui_SetTooltip and text and text~="" then reaper.ImGui_SetTooltip(ctx,text) end
end
function Help.Hover(ctx,key)
  if not Help.Enabled() or not reaper.ImGui_IsItemHovered or not reaper.ImGui_IsItemHovered(ctx) then return end
  local id=tostring(key or "")
  key=id:gsub("##.*$","")
  local text=hints[key]
  if id:find("waveform_speed",1,true) then text="Скорость формы волны: меняет видимый интервал времени. Звук не меняется; двойной клик по ползунку — сброс." end
  if id:find("waveform_zoom",1,true) or id:find("vertical_zoom",1,true) or id:find("waveform_vzoom",1,true) then text="Вертикальный масштаб формы волны. Не меняет уровень аудио. Двойной клик — сброс." end
  if id:find("roof_profile_select",1,true) then text="Выбрать сохранённый профиль коррекции наушников." end
  if id:find("vst_preset_select",1,true) then text="Выбрать пресет внешней системы коррекции." end
  if id:find("realphones_corr",1,true) then text="Параметры коррекции наушников Realphones." end
  if id:find("real_room",1,true) then text="Параметры комнатной эмуляции Realphones." end
  if id:find("waveform_expand",1,true) or id:find("spatial_expand",1,true) then text="Нажмите, чтобы увеличить или уменьшить анализатор. Правый клик — доступные настройки." end
  if id:find("spectrum_preset_mix",1,true) then text="MIX: быстрое отображение спектра для работы с миксом. Это не переключатель прослушивания." end
  if id:find("spectrum_preset_master",1,true) then text="MAST: более плавное отображение спектра для мастеринга. Обработка звука не меняется." end
  if id:find("spectrum_db_range",1,true) then text="Переключить вертикальный диапазон спектра: 30, 40, 60 или 90 дБ." end
  if not text and key:match("^%d+$") then text="Слот референса. Перетащите сюда аудиофайл. Правый клик — действия со слотом." end
  if text then Help.Show(ctx,text) end
end
function Help.Button(ctx,id,width,height)
  local clicked=reaper.ImGui_InvisibleButton(ctx,id,width,height)
  Help.Hover(ctx,id)
  return clicked
end
function Help.DrawToggle(ctx,x,y,font,size)
  local dl=reaper.ImGui_GetWindowDrawList(ctx)
  reaper.ImGui_SetCursorScreenPos(ctx,x,y+1)
  if reaper.ImGui_InvisibleButton(ctx,"##rcc_tooltips",18,20) then Help.SetEnabled(not Help.Enabled()) end
  local hovered=reaper.ImGui_IsItemHovered(ctx)
  reaper.ImGui_DrawList_AddRectFilled(dl,x,y+3,x+18,y+21,hovered and 0x24322EFF or 0x151D23FF,4)
  reaper.ImGui_DrawList_AddRect(dl,x+0.5,y+3.5,x+17.5,y+20.5,Help.Enabled() and 0x5CFFB666 or 0x59636E66,4)
  reaper.ImGui_PushFont(ctx,font,12)
  local w,h=reaper.ImGui_CalcTextSize(ctx,"?")
  reaper.ImGui_DrawList_AddText(dl,math.floor(x+(18-w)/2+0.5),math.floor(y+3+(18-h)/2+0.5),
    Help.Enabled() and 0x5CFFB6FF or 0x8C94A0FF,"?")
  reaper.ImGui_PopFont(ctx)
  if hovered then Help.Show(ctx,"Всплывающие подсказки: включить / выключить. Настройка сохраняется.") end
end
return Help
