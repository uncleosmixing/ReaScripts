local Help=require("RCCHelp")
local ResponsePlot = {}

function ResponsePlot.ParseCSV(text)
  local rows, columns = {}, {}
  local header = text:match("([^\r\n]+)")
  if not header then return nil end
  local n=0
  for name in header:gmatch("[^,]+") do n=n+1; columns[name:gsub('["%s]','')]=n end
  local fi,ri,ei=columns.frequency,columns.smoothed or columns.raw,columns.parametric_eq
  if not fi or not ri or not ei then return nil end
  for line in text:gmatch("[^\r\n]+") do
    if line~=header then
      local values={}
      for token in (line..","):gmatch("(.-),") do values[#values+1]=tonumber(token) or false end
      local f,r,e=values[fi],values[ri],values[ei]
      if f and r and e and f>=20 and f<=20000 and math.abs(r)<200 and math.abs(e)<200
          and (#rows==0 or f>rows[#rows].frequency) then
        rows[#rows+1]={frequency=f,raw=r,eq=e,after=r+e}
      end
    end
  end
  return #rows>2 and rows or nil
end

function ResponsePlot.Draw(ctx,rows,width,height,after)
  local x,y=reaper.ImGui_GetCursorScreenPos(ctx)
  local dl=reaper.ImGui_GetWindowDrawList(ctx)
  reaper.ImGui_DrawList_AddRectFilled(dl,x,y,x+width,y+height,0x0B0D11FF,6)
  local left,right,top,bottom=x+34,x+width-8,y+10,y+height-22
  local minimum,maximum=-12,12
  for _,p in ipairs(rows) do
    minimum=math.min(minimum,p.raw,p.eq,after and p.after or 0)
    maximum=math.max(maximum,p.raw,p.eq,after and p.after or 0)
  end
  minimum=math.floor(minimum/6)*6; maximum=math.ceil(maximum/6)*6
  local function py(db) return bottom-(db-minimum)/(maximum-minimum)*(bottom-top) end
  local function px(f) return left+math.log(f/20)/math.log(1000)*(right-left) end
  for db=minimum,maximum,6 do
    local gy=py(db)
    reaper.ImGui_DrawList_AddLine(dl,left,gy,right,gy,db==0 and 0x47534D88 or 0x242A3088,1)
    reaper.ImGui_DrawList_AddText(dl,x+3,gy-6,0x8C94A0AA,tostring(db))
  end
  for _,f in ipairs({20,100,1000,10000,20000}) do
    local gx=px(f)
    reaper.ImGui_DrawList_AddLine(dl,gx,top,gx,bottom,0x242A3088,1)
    local label=f>=1000 and tostring(math.floor(f/1000)).."k" or tostring(f)
    local tw=reaper.ImGui_CalcTextSize(ctx,label)
    reaper.ImGui_DrawList_AddText(dl,gx-tw/2,bottom+4,0x8C94A0AA,label)
  end
  for _,curve in ipairs({{"raw",0xA6AFBBDD},{"eq",0x5CFFB6FF},{"after",0xD4B16CFF}}) do
    if curve[1]~="after" or after then
      local last_x,last_y
      for _,p in ipairs(rows) do
        local gx,gy=px(p.frequency),py(p[curve[1]])
        if last_x then reaper.ImGui_DrawList_AddLine(dl,last_x,last_y,gx,gy,curve[2],1.3) end
        last_x,last_y=gx,gy
      end
    end
  end
  reaper.ImGui_Dummy(ctx,width,height)
  if reaper.ImGui_IsItemHovered(ctx) then
    local mx=reaper.ImGui_GetMousePos(ctx)
    local frequency=20*1000^math.max(0,math.min(1,(mx-left)/math.max(1,right-left)))
    local nearest=rows[1]
    for _,p in ipairs(rows) do
      if math.abs(math.log(p.frequency/frequency))<math.abs(math.log(nearest.frequency/frequency)) then nearest=p end
    end
    Help.Show(ctx,string.format("%.0f Hz | Measured %+.1f dB | EQ %+.1f dB | After %+.1f dB\nRelative response; profile preamp excluded.",
      nearest.frequency,nearest.raw,nearest.eq,nearest.after))
  end
end

return ResponsePlot
