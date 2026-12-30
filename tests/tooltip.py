"""Checks where docked tooltips land: python3 tests/tooltip.py (needs lupa)"""
import lupa.lua51 as L, itertools, os
lua=L.LuaRuntime(unpack_returned_tuples=True)
D=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','Forvender','Modules')
lua.execute(r'''
unpack=unpack; strsplit=function(d,s,n) local a,b=s:match("^(%S*)%s*(.*)$"); return a,b end
strlower=string.lower; strupper=string.upper; strtrim=function(s) return (s:gsub("^%s+",""):gsub("%s+$","")) end
SlashCmdList={}; GetBuildInfo=function() return "1.60.1","71619","",16001 end
SCREENW,SCREENH=1365,768
local F={}; F.__index=F
function MK(name,parent,w,h) local f=setmetatable({name=name,parent=parent,w=w,h=h,scale=1,shown=true,hooks={},pts={}},F); return f end
function F:GetParent() return self.parent end
function F:GetScale() return self.scale end
function F:SetScale(s) assert(s>0); self.scale=s end
function F:GetEffectiveScale() return self.scale*(self.parent and self.parent:GetEffectiveScale() or 1) end
function F:GetWidth() return self.w end
function F:GetHeight() return self.h end
function F:IsShown() return self.shown end
function F:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function F:fire(e,...) for _,h in ipairs(self.hooks[e] or {}) do h(self,...) end end
function F:HookScript(e,h) self.hooks[e]=self.hooks[e] or {}; table.insert(self.hooks[e],h) end
function F:SetScript(e,h) self.hooks[e]={h} end
function F:RegisterEvent() end
function F:Hide() if self.shown then self.shown=false; self:fire("OnHide") end end
function F:Show() if not self.shown then self.shown=true; self:fire("OnShow") end end
function F:Size(w,h) self.w,self.h=w,h; self:fire("OnSizeChanged") end
function F:ClearAllPoints() self.pts={} end
function F:SetPoint(p,rel,rp,x,y) self.pts={p,rel,rp,x,y} end
-- rect in absolute units l,r,t,b
function F:Abs() if self.fixed then local e=self:GetEffectiveScale(); local x=self.fixed; return x[1]*e,(x[1]+self.w)*e,x[2]*e,(x[2]-self.h)*e end
  local p,rel,rp,x,y=unpack(self.pts); local e=self:GetEffectiveScale(); local l,r,t,b=rel:Abs()
  local T=t+y*e; if p=="TOPLEFT" then assert(rp=="TOPRIGHT"); local X=r+x*e; return X,X+self.w*e,T,T-self.h*e
  else assert(p=="TOPRIGHT" and rp=="TOPLEFT"); local X=l+x*e; return X-self.w*e,X,T,T-self.h*e end end
function F:GetLeft() local l=self:Abs(); return l/self:GetEffectiveScale() end
function F:GetRight() local _,r=self:Abs(); return r/self:GetEffectiveScale() end
function F:GetTop() local _,_,t=self:Abs(); return t/self:GetEffectiveScale() end
function CreateFrame() local f=MK("x",nil,1,1); FRAMES=FRAMES or {}; table.insert(FRAMES,f); return f end
function hooksecurefunc(t,n,h) local o=t[n]; t[n]=function(...) local r={o(...)}; h(...); return unpack(r) end end
UIParent=MK("UI",nil,SCREENW,SCREENH); UIParent.fixed={0,SCREENH}
MerchantFrame=MK("M",UIParent,336,444); MerchantFrame.fixed={16,650}
item=MK("item",MerchantFrame,37,37); other=MK("other",UIParent,37,37)
GameTooltip=MK("GT",UIParent,1,1); ShoppingTooltip1=MK("S1",UIParent,1,1); ShoppingTooltip2=MK("S2",UIParent,1,1)
GameTooltip.shown=false;ShoppingTooltip1.shown=false;ShoppingTooltip2.shown=false
GameTooltip.shoppingTooltips={ShoppingTooltip1,ShoppingTooltip2}
function GameTooltip:SetOwner(o,a) self:Hide(); self.owner=o; self.anchor=a; self:ClearAllPoints() end
TooltipComparisonManager={AnchorShoppingTooltips=function(self,a,b) ShoppingTooltip1:SetPoint("TOPLEFT",GameTooltip,"TOPRIGHT",0,0); ShoppingTooltip1.shown=a; ShoppingTooltip2.shown=b end}
GameTooltip:HookScript("OnHide",function() ShoppingTooltip1.shown=false; ShoppingTooltip2.shown=false end)
CreateBaseTooltipInfo=function(g,...) return {getterName=g,getterArgs={...}} end
DATA={{250,200}}  -- main, cmps
function GameTooltip:ProcessInfo(info) LAST=info; if info.getterArgs[1]==0 then self:Hide(); return false end
  if info.compareItem then for i=2,3 do if DATA[i] then local t=self.shoppingTooltips[i-1]; t:Size(DATA[i][1],DATA[i][2]) end end
    TooltipComparisonManager.tooltip=self; TooltipComparisonManager:AnchorShoppingTooltips(DATA[2]~=nil,DATA[3]~=nil) end
  self:Size(DATA[1][1],DATA[1][2]); self:Show(); return true end
function TICK() for _,f in ipairs(FRAMES) do if f.shown then f:fire("OnUpdate",0.1) end end end
''')
lua.execute(open(os.path.join(D,'VendorTooltipDock.lua')).read())
lua.execute('VendorTooltipDock:Attach(MerchantFrame, { insets = { left = 20, right = 14 } })')
g=lua.globals()
lua.execute('for _,f in ipairs(FRAMES) do f:fire("OnEvent","PLAYER_LOGIN") end')
bad=[];n=0;small=set();hidden=0
def rects():
    out=[]
    for t in ('GameTooltip','ShoppingTooltip1','ShoppingTooltip2'):
        if g[t].shown: out.append(tuple(g[t].Abs(g[t])))
    return out
def check(tag):
    global n
    n+=1
    sw,sh=g.UIParent.w*g.UIParent.scale,g.UIParent.h*g.UIParent.scale
    ml,mr,mt,mb=g.MerchantFrame.Abs(g.MerchantFrame)
    R=rects(); e=1e-6
    if not R: bad.append((tag,'nothing shown'))
    for i,(l,r,t,b) in enumerate(R):
        if l<-e or r>sw+e or t>sh+e or b<-e: bad.append((tag,'offscreen',i,l,r,t,b))
        if l<mr-e and r>ml+e: bad.append((tag,'covers',i,l,r))
        for (l2,r2,_,_) in R[i+1:]:
            if l<r2-e and l2<r-e: bad.append((tag,'overlap',i))
import itertools
datas=['{{250,200}}','{{320,900}}','{{250,200},{260,300}}','{{250,200},{260,300},{240,260}}','{{330,740},{330,700},{330,800}}']
for ui,ms,x,top,d,side,mw in itertools.product((0.64,1,1.3),(0.8,1,1.4),(0,0.5,1),(300,700),datas,('AUTO','LEFT','RIGHT'),(336,700)):
    lua.execute(f'''
      UIParent.scale={ui}; UIParent.w=1365; MerchantFrame.scale={ms}; MerchantFrame.w={mw}
      MerchantFrame.fixed={{ (1365/{ms}-{mw})*{x}, {top}/{ms} }}; DATA={d}; VendorTooltipDock:SetSide("{side}")
      VendorTooltipDock:ShowMerchantItem(item,3); TICK()''')
    p=g.VendorTooltipDock.lastPlan
    if not p.fits: small.add((ms,x,mw)); 
    if p.fits: check((ui,ms,x,top,d,side,mw))
    lua.execute('VendorTooltipDock:Hide(item); TICK()')
    assert not g.GameTooltip.shown and g.GameTooltip.scale==1 and g.ShoppingTooltip1.scale==1
print('layouts',n,'bad',len(bad),bad[:5]); print('too narrow to fit at all (scale,x,width):',small)
# behaviour
lua.execute('''
UIParent.scale=1; MerchantFrame.scale=1; MerchantFrame.w=336; MerchantFrame.fixed={16,650}; DATA={{250,200},{200,200}}; VendorTooltipDock:SetSide("AUTO")
-- Blizzard hover path, incl. repeated refresh
for i=1,3 do GameTooltip:SetOwner(item,"ANCHOR_RIGHT"); GameTooltip:ProcessInfo({getterArgs={1},compareItem=true}) end
assert(GameTooltip.anchor=="ANCHOR_NONE" and GameTooltip.pts[2]==MerchantFrame and ShoppingTooltip1.pts[2]==MerchantFrame)
GameTooltip:Hide(); TICK(); assert(not GameTooltip.shown)
-- outside owner left alone
GameTooltip:SetOwner(other,"ANCHOR_RIGHT"); assert(GameTooltip.anchor=="ANCHOR_RIGHT" and #GameTooltip.pts==0); GameTooltip:Hide()
-- interrupted focus comes back
assert(VendorTooltipDock:ShowMerchantItem(item,7)); GameTooltip:SetOwner(other,"ANCHOR_RIGHT"); GameTooltip:Show(); TICK()
assert(#GameTooltip.pts==0); GameTooltip:Hide(); TICK(); assert(GameTooltip.shown and LAST.getterArgs[1]==7)
-- pooled button, stale hide, empty item, hidden owner
assert(VendorTooltipDock:ShowMerchantItem(item,8) and LAST.getterArgs[1]==8)
VendorTooltipDock:Hide(other); assert(GameTooltip.shown)
assert(VendorTooltipDock:ShowMerchantItem(item,0)==false and not GameTooltip.shown); TICK(); assert(not GameTooltip.shown)
VendorTooltipDock:ShowMerchantItem(item,1); GameTooltip:SetOwner(other,"X"); GameTooltip:Show(); item.shown=false; GameTooltip:Hide(); TICK(); assert(not GameTooltip.shown); item.shown=true
-- secret sizes
issecretvalue=function(v) return type(v)=="number" end; VendorTooltipDock:ShowMerchantItem(item,1); TICK()
assert(GameTooltip.pts[2]==MerchantFrame and ShoppingTooltip1.pts[2]==GameTooltip); issecretvalue=nil; VendorTooltipDock:Hide()
''')

lua.execute("""
EQUIPPED="Equipped"; WORN={[11]={240,300},[12]={260,320},[13]={300,900}}
for _,t in ipairs(GameTooltip.shoppingTooltips) do
  t.CompareHeader=MK("h",t,1,1); t.CompareHeader.SetWidth=function() end
  t.CompareHeader.Label={SetText=function(_,x) t.head=x end,GetWidth=function() return 50 end}
  t.SetOwner=function(self,o,a) self:Hide(); self.owner=o; self:ClearAllPoints() end
  t.ClearLines=function(self) self.head=nil end
  t.HasDataInstanceID=function(_,id) return id==5 end
  t.ProcessInfo=function(self,info) CALLS=(CALLS or 0)+1; local d=WORN[info.getterArgs[2]]; assert(info.append and info.getterArgs[1]=="player")
    if not d then return false end self:Size(d[1],d[2]); self:Show(); return true end
end
M=TooltipComparisonManager
M.Clear=function(self,t) if self.tooltip and self.tooltip==t then for _,x in ipairs(t.shoppingTooltips) do x:Hide() end self.tooltip=nil end end
GameTooltip.hooks.OnHide[1]=function() M:Clear(GameTooltip) end
COMPARE=function(owner,a,b) GameTooltip:SetOwner(owner,"ANCHOR_RIGHT"); M.tooltip=GameTooltip
  for _,x in ipairs(GameTooltip.shoppingTooltips) do x:SetOwner(GameTooltip,"ANCHOR_NONE") end
  if a then ShoppingTooltip1:Show() end; M:AnchorShoppingTooltips(a,b); GameTooltip:Show() end
M.tooltip=nil; GameTooltip:Hide(); TICK()
""")
n0=n
for ui,ms,x,top,sl,side,mw in itertools.product((0.64,1,1.3),(0.8,1,1.4),(0,0.5,1),(300,700),('11','11,12','13,12'),('AUTO','LEFT','RIGHT'),(336,700)):
    lua.execute(f"""UIParent.scale={ui}; MerchantFrame.scale={ms}; MerchantFrame.w={mw}
      MerchantFrame.fixed={{ (1365/{ms}-{mw})*{x}, {top}/{ms} }}; VendorTooltipDock:SetSide("{side}")
      assert(VendorTooltipDock:ShowWorn(item,{sl})); TICK(); assert(not GameTooltip.shown and ShoppingTooltip1.head=="Equipped")""")
    if g.VendorTooltipDock.lastPlan.fits: check(('worn',ui,ms,x,top,sl,side,mw))
    lua.execute('VendorTooltipDock:Hide(item); TICK()')
    assert not rects() and g.ShoppingTooltip1.scale==1 and g.ShoppingTooltip2.scale==1
print('worn layouts',n-n0,'bad',len(bad),bad[:5])
lua.execute("""
local V,S1,S2=VendorTooltipDock,ShoppingTooltip1,ShoppingTooltip2
UIParent.scale=1; MerchantFrame.scale=1; MerchantFrame.w=336; MerchantFrame.fixed={16,650}; V:SetSide("AUTO")
assert(V:ShowWorn(item,99)==false and not S1.shown); TICK(); assert(not S1.shown)
assert(V:ShowWorn(item,99,12) and S1.shown and not S2.shown and S1.w==260)
assert(V:ShowWorn(item,11) and not S2.shown); V:Hide(other); assert(S1.shown)
-- switching both ways
DATA={{250,200}}; assert(V:ShowMerchantItem(item,1)); assert(GameTooltip.shown and not S1.shown); TICK(); assert(not S1.shown)
assert(V:ShowWorn(item,11,12) and not GameTooltip.shown and S1.shown and S2.shown); TICK(); assert(not GameTooltip.shown)
-- plain outside tooltip leaves worn alone
GameTooltip:SetOwner(other,"ANCHOR_RIGHT"); GameTooltip:Show(); TICK(); assert(S1.shown and S1.pts[2]==MerchantFrame and #GameTooltip.pts==0); GameTooltip:Hide(); TICK(); assert(S1.shown)
-- outside comparison borrows them, repeatedly, then they return
for i=1,3 do COMPARE(other,i~=2,false); TICK(); assert(S1.shown==(i~=2) and GameTooltip.shown) end
assert(S1.pts[2]==GameTooltip); GameTooltip:Hide(); TICK(); assert(S1.shown and S2.shown and S1.pts[2]==MerchantFrame and S1.w==240)
-- focus changes while borrowed
COMPARE(other,true,false); assert(V:ShowWorn(item,12)); assert(S1.pts[2]==GameTooltip); GameTooltip:Hide(); TICK(); assert(S1.w==260 and not S2.shown)
-- hide while borrowed: theirs stays, ours does not return
COMPARE(other,true,false); V:Hide(); assert(S1.shown); GameTooltip:Hide(); TICK(); assert(not S1.shown)
-- late item text: one rebuild per update
V:ShowWorn(item,11); TICK(); CALLS=0; WORN[11]={240,400}
for _,f in ipairs(FRAMES) do f:fire("OnEvent","TOOLTIP_DATA_UPDATE",5) end TICK(); TICK(); assert(S1.h==400 and CALLS==1)
for _,f in ipairs(FRAMES) do f:fire("OnEvent","TOOLTIP_DATA_UPDATE",6) end TICK(); assert(CALLS==1)
""")
# a tooltip from a button inside the window sits beside the worn ones
lua.execute('GameTooltip:SetOwner(item,"ANCHOR_RIGHT"); GameTooltip:Size(200,60); GameTooltip:Show(); TICK()'); check('mixed'); assert len(rects())==2
lua.execute('GameTooltip:Hide(); TICK()'); check('after'); assert len(rects())==1
lua.execute('VendorTooltipDock:Hide()'); assert not rects()
lua.execute("""
local V=VendorTooltipDock; DATA={{250,200},{260,300}}; ALWAYS=true
GameTooltip_SuppressAutomaticCompareItem=function(t) t.sup=true end
GameTooltip:HookScript("OnHide",function(t) t.sup=false end)
local P=GameTooltip.ProcessInfo
GameTooltip.ProcessInfo=function(self,info) local c=info.compareItem; if ALWAYS and not self.sup then info.compareItem=true end; local r=P(self,info); return r end
for i=1,2 do
V:Attach(MerchantFrame,{compare=false}); assert(V:ShowMerchantItem(item,1)); TICK(); assert(GameTooltip.shown and not ShoppingTooltip1.shown)
assert(V:ShowWorn(item,11)); assert(ShoppingTooltip1.shown); 
V:Attach(MerchantFrame,{compare=true}); assert(V:ShowMerchantItem(item,1)); TICK(); assert(ShoppingTooltip1.shown)
V:Attach(MerchantFrame,{}); assert(V:ShowBagItem(item,1,2) and ShoppingTooltip1.shown)
end
V:Hide(); assert(not ShoppingTooltip1.shown)
""")
assert not bad,bad
print('behaviour ok')
