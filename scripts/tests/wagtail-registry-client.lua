-- Проверка клиентского окна с задержкой репликации энтити и обоими способами ввода PIN.
local root = "gamemodes/project_sdk/schema/plugins/city78_registry/"
SERVER = false
PLUGIN = {}
local noop = function() end
local callbacks, packet, sent, drawn, audio = {}, {}, {}, {}, {}
local time, clicker, pressed = 0, false, false
local x, y = 0, 0
local popup
local function read() return table.remove(packet, 1) end
function IsValid(value) return value and not value.invalid end
function Color(r,g,b,a) return {r=r,g=g,b=b,a=a or 255} end
function Material() return {IsError=function() return false end} end
function ScrW() return 1280 end
function ScrH() return 720 end
function Matrix() return {Identity=noop, SetTranslation=noop, SetScale=noop} end
vgui = {Create = function(kind)
	assert(kind == "DPanel")
	popup = {w = 0, h = 0}
	function popup:GetWide() return self.w end
	function popup:GetTall() return self.h end
	function popup:SetSize(w, h) self.w, self.h = w, h end
	function popup:CursorPos() return x, y end
	function popup:MakePopup() clicker = true end
	function popup:Remove() clicker = false; self.invalid = true end
	popup.SetPos, popup.RequestFocus = noop, noop
	return popup
end}
function RealTime() return time end
CurTime = RealTime
function math.Clamp(n,a,b) return math.min(b,math.max(n,a)) end
function math.Approach(a,b,d) return a < b and math.min(a+d,b) or math.max(a-d,b) end
function Lerp(n,a,b) return a+(b-a)*n end
local vec = {}
vec.__index = vec
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},vec) end
function vec.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function vec.__unm(v) return Vector(-v.x,-v.y,-v.z) end
function vec.__mul(v,n) return Vector(v.x*n,v.y*n,v.z*n) end
function vec:AngleEx(up) return {face=self,up=up} end
function vec:Dot(v) return self.x*v.x+self.y*v.y+self.z*v.z end
function vec:DistToSqr(v) return (self.x-v.x)^2+(self.y-v.y)^2+(self.z-v.z)^2 end
function LerpVector(n,a,b) return a*(1-n)+b*n end
function LerpAngle(n,a,b) if n==0 then return a end return b end
angle_zero={}
function EyePos() return Vector() end
function LocalToWorld(pos,_,origin) return pos+origin end
function WorldToLocal() return Vector(x*ix.cityRegistry.scale,-y*ix.cityRegistry.scale,0) end
function string:utf8sub(a,b) return self:sub(a,b) end
file={Exists=function() return true end}
net={Receive=function(channel,fn) callbacks[channel]=fn end,ReadUInt=read,ReadEntity=read,ReadBool=read,ReadFloat=read,ReadString=read,ReadInt=read,
	Start=function(channel) sent[#sent+1]={channel} end,WriteUInt=function(n) table.insert(sent[#sent],n) end,SendToServer=noop}
ix={util={Include=function(name) if name~="sv_plugin.lua" then dofile(root..name) end end},option={Get=function(_,default) return default end},gui={}}
gui={MousePos=function() return x,y end,ScreenToVector=function() return Vector(-1,0,0) end,EnableScreenClicker=function(v) clicker=v end}
input={LookupBinding=function() return "e" end,GetKeyCode=function() return 5 end,IsButtonDown=function() return pressed end,IsKeyDown=function() return false end}
util={IntersectRayWithPlane=function() return {} end, TraceLine=function() return {Hit=false} end}
surface={CreateFont=noop,SetDrawColor=noop,DrawRect=noop,DrawLine=noop,DrawPoly=noop,SetMaterial=noop,DrawTexturedRect=noop,
	GetAlphaMultiplier=function() return 1 end,SetAlphaMultiplier=noop,PlaySound=function(path) audio[#audio+1]=path end}
draw={NoTexture=noop,SimpleText=function(value) assert(type(value)=="string"); drawn[value]=true end}
cam={Start3D2D=noop,End3D2D=noop,PushModelMatrix=noop,PopModelMatrix=noop}
local playerPos = Vector(500,0,0)
local player={GetPos=function() return playerPos end,Alive=function() return true end}
function LocalPlayer() return player end
MOUSE_LEFT, KEY_ESCAPE, KEY_ENTER, KEY_BACKSPACE, KEY_DELETE = 107, 70, 64, 66, 73
KEY_0, KEY_9, KEY_PAD_0, KEY_PAD_9, KEY_PAD_ENTER = 1, 10, 37, 46, 51
dofile(root.."sh_plugin.lua")
local registry=ix.cityRegistry
local status=registry.states
local terminal={GetDepartment=function() return 1 end,GetClass=function() return registry.entity end,GetPos=function() return Vector() end}
local panelAngle={Up=function() return Vector(1,0,0) end,Right=function() return Vector(0,0,-1) end}
registry.Surface=function() return Vector(),panelAngle end
local function receive(code,id,...)
	packet={code,terminal,id,1,...}
	callbacks[registry.state]()
	assert(#packet==0)
end
local function click(px,py)
	local scale = math.min(ScrW() * 0.89 / registry.width, ScrH() * 0.82 / registry.height, 1.65)
	x, y = (ScrW() - registry.width * scale) / 2 + px * scale, (ScrH() - registry.height * scale) / 2 + py * scale
	popup:OnMousePressed(MOUSE_LEFT)
end

registry.Draw(terminal)
assert(terminal.wagtailLight == 0)
playerPos = Vector()
time = 0.1
registry.Draw(terminal)
assert(terminal.wagtailLight > 0 and terminal.wagtailLight < 1)
playerPos = Vector(500,0,0)
time = 0.2
registry.Draw(terminal)
assert(terminal.wagtailLight == 0)
playerPos = Vector()
terminal.wagtailLightTime = nil
time = 0
PLUGIN:RenderScene(Vector(-60,10,5), angle_zero, 90)
pressed=true
receive(status.pin,21)
assert(clicker and PLUGIN:HUDShouldDraw()==false and PLUGIN:PreDrawViewModel()==true)
local initial=PLUGIN:CalcView(player,Vector(-60,10,5),angle_zero,90)
assert(initial.origin.x==-60 and initial.fov==90)
time=0.31
local front=PLUGIN:CalcView(player,Vector(-60,10,5),angle_zero,90)
assert(front.origin.x>55 and front.angles.face.x==-1 and front.angles.up.z==1)
PLUGIN:Think()
assert(clicker,"holding the opening key cannot close the screen")
pressed=false
PLUGIN:Think()
time = 0.44
popup:Paint(1280,720)
assert(drawn["ВВЕДИТЕ PIN"])
time=1.1
click(110,235); popup:OnKeyCodePressed(KEY_PAD_0); popup:OnKeyCodePressed(KEY_0 + 4); click(42,87); popup:OnKeyCodePressed(KEY_ENTER)
assert(table.concat(sent[#sent],"/")==registry.input.."/1/21/41")
receive(status.deniedPIN,21)
popup:Paint(1280,720)
assert(drawn["ОТКАЗАНО"] and audio[#audio]=="buttons/button10.wav")
receive(status.locked,21,60,true)
popup:Paint(1280,720)
assert(drawn["БЛОКИРОВКА · 60 С"])
receive(status.granted,21,"Оператор","Инспектор","ГИК",3,false)
popup:Paint(1280,720)
assert(drawn["ДОСТУП РАЗРЕШЁН"] and drawn["ОПЕРАТОР: Оператор"])
receive(status.records,21,1,77,"Лев","Г1",5,true,1,-1,96,26,10,8,2)
popup:Paint(1280,720)
assert(drawn["СИГНАЛЫ"] and drawn["Вне карты"] and drawn["Последний сигнал · 96 с"])
click(156,80)
popup:Paint(1280,720)
assert(drawn["01   ОЛ"] and drawn["26"])
pressed=true
PLUGIN:Think()
assert(not clicker and registry.IsFocused() and sent[#sent][2]==0)
time=2
PLUGIN:Think()
assert(not registry.IsFocused() and PLUGIN:HUDShouldDraw()==nil)

pressed=false
terminal.invalid = true
receive(status.reading,22,time+1.5)
time = 2.4
popup:Paint(1280,720)
assert(clicker and registry.IsFocused(), "the window must work before the entity is replicated")
assert(drawn["СЧИТЫВАНИЕ ЧИПА…"])
receive(status.denied,22,5)
popup:Paint(1280,720)
assert(drawn["СИГНАЛ ПОТЕРЯН"])
popup:OnKeyCodePressed(KEY_ESCAPE)
assert(sent[#sent][2]==0 and sent[#sent][3]==22)
PLUGIN:OnUnload()
assert(not clicker and not registry.IsFocused())
print("Wagtail screen: proximity fade, late entity, camera, mouse and keyboard PIN, Esc, chip phases and registry passed.")
