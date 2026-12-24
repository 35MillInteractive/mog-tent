-- South Gustaberg playtest. Match with MC23A only.
require('modules/module_utils')
local m=Module:new('mogtent_camera')
local cmd={cmdprops={permission=0,parameters='s'}}
-- Two transaction slots, never fixed locations.
local sites={}
local camp,pending,mark
local function world(s,u,v)
    return s.x+s.cos*u-s.sin*v,s.z+s.sin*u+s.cos*v
end
local reasons={
    boundary='Too close to the zone edge. Move farther inland.',
    reference='The test tent or its ramp is in the way. Move farther from it.',
    ground='No continuous walkable ground here. Move away from obstacles or ledges.',
    center='Ground height disagrees with your feet. Step onto open ground.',
    platform='Too much height change under the deck. Move off the slope.',
    reach='Ramp cannot reach the ground. Turn to put the entrance uphill.',
    path='Uneven ramp approach. Try another facing.',
}
local function survey(p,turn)
    local a=p:getPos()
    if not (math.abs(a.x)<782 and math.abs(a.z)<902 and math.abs(a.y)<508) then error('boundary',0) end
    local rot=(p:getRotPos()+64+(turn or 0))%256
    local angle=-rot*math.pi/128
    local s={x=a.x,z=a.z,rot=rot,cos=math.cos(angle),sin=math.sin(angle)}
    local zone=p:getZone()
    local function sample(u,v)
        local x,z=world(s,u,v)
        -- Avoid the separate reference tent and its ramp, including clearance.
        if (x-237.8)^2+(z+258.3)^2<6.4^2 or (math.abs(x-237.8)<2.3 and z> -274.6 and z< -258) then error('reference',0) end
        local q=zone:findClosestNavPoint({x=x,y=a.y,z=z})
        if not q or not q.y or not ((q.x-x)^2+(q.z-z)^2<.18^2 and math.abs(q.y-a.y)<4) then error('ground',0) end
        return q.y
    end
    local center=sample(0,0)
    if math.abs(center-a.y)>.55 then error("center",0) end
    local lo,hi=center-2.65,center-.32
    for j=1,10 do
        for i=1,j*6 do
            local b=i*math.pi/(3*j)
            local h=sample(j*.55*math.cos(b),j*.55*math.sin(b))
            lo=math.max(lo,h-2.65)
            hi=math.min(hi,h-.32)
        end
    end
    if lo>hi then error('platform',0) end
    local lanes={}
    for k=-2,2 do
        local row={}
        for j=0,48 do row[j]=sample(k*.75,-5.5-j*.25) end
        lo=math.max(lo,row[40]-2.38)
        hi=math.min(hi,row[0]-.32)
        lanes[k]=row
    end
    if lo>hi then error('reach',0) end
    -- Test several heights using the same samples. No new navigation lookups.
    local function fit(y)
        local toes={}
        local sides={[-2]=6,[2]=6}
        for k=-2,2 do
            local prev=y
            for j=0,48 do
                local h=lanes[k][j]
                local ramp=y+j/16
                local surface=j<=40 and math.min(h,ramp) or h
                if math.abs(surface-prev)>.24 or (j<=40 and toes[k] and h>ramp+.04) then return end
                if sides[k] and j<=40 and h-ramp>.16 then sides[k]=math.max(6,5.5+j*.25) end
                if j<=40 and not toes[k] and h<=ramp then toes[k]=5.5+j*.25 end
                prev=surface
            end
            if not toes[k] then return end
        end
        s.y=y
        s.left,s.right=sides[-2],sides[2]
        -- Center the body actor on the hearth. The ramp keeps its own pivot.
        s.ax,s.az=s.x,s.z
        s.rx,s.rz=world(s,1.38,-9.25)
        s.ry=s.y+.9375
        s.approach=lanes[0]
        s.toe=math.max(toes[-1],toes[0],toes[1])
        return s
    end
    local ideal=math.max(lo,math.min(hi,center-1.15))
    if fit(ideal) then return s end
    for j=0,8 do if fit(hi-(hi-lo)*j/8) then return s end end
    error('path',0)
end
local serial=0
local DAY=3456
local root='log/mogcamp023a'
local function trace(event,s)
    pcall(function()
        local f=io.open(root..'-server.log','ab')
        if not f then return end
        local line=os.date('%Y-%m-%d %H:%M:%S')..' '..event
        if s then
            local tx,tz=world(s,0,-s.toe)
            line=line..string.format(' X=%.5f Z=%.5f facing=%d rotation=%d deckY=%.5f toe=%.2f toeX=%.4f toeY=%.4f toeZ=%.4f',
                s.x,s.z,(s.rot+192)%256,s.rot,s.y,s.toe,tx,s.y+(s.toe-5.5)*.25,tz)
        end
        f:write(line..'\n')
        f:close()
    end)
end
-- Facts for Squad Chatter's Tale Keeper, one small local file. Never a line of dialogue or chat.
-- No Squad Chatter beside this server when a tent is pitched: no file, nothing to read.
local edition='standalone'
local stations={packs='tanner',ledger='geologist',rest='brewer',tea='cook',watch='blacksmith'}
local session,seq,moments=os.time(),0,0
local function listener()
    local f=io.open('../Ashita/addons/squadchatter/squadchatter.lua','rb')
    if not f then return end
    f:close()
    return {moments={}}
end
local function moment(c,name)
    local g=c.signal
    if not g then return end
    moments=moments+1
    table.insert(g.moments,string.format('{"id":%d,"name":"%s","time":%d}',moments,name,os.time()))
    if #g.moments>8 then table.remove(g.moments,1) end
end
local function text(s)
    return '"'..tostring(s):gsub('[%c"\\]','')..'"'
end
-- Written when something changes, and every ten seconds so a reader can tell a live camp from an old file.
local function publish(c,p,seats,gone)
    local g=c.signal
    if not g then return end
    local ok,why=pcall(function()
        local inside=not gone and p and c.inside==true
        local posture='stand'
        if inside then
            local anim=p:getAnimation()
            if anim==33 then posture='heal' elseif anim==47 or (anim>=63 and anim<=83) then posture='sit' end
            g.owner=p:getName()
        elseif p and not g.owner then g.owner=p:getName() end
        local mates={}
        if inside then
            for _,a in ipairs(p:getPartyWithTrusts()) do
                local r=c.routes[a:getID()]
                local seat=r and seats[r.slot]
                if seat and a:getZoneID()==107 then
                    table.insert(mates,string.format('{"name":%s,"seat":"%s","station":"%s","seated":%s}',
                        text(a:getPacketName()),seat[3],stations[seat[3]],tostring(r.pose~=nil and r.pose.SQUAD_IDLE_SIT==1)))
                end
            end
        end
        local body=string.format('"source":"%s","tent":"0.2.6","owner":%s,"camp":%s,"style":"%s","style_name":%s,"zone":107,"ends":%d,'..
            '"owner_inside":%s,"trouble":%s,"posture":"%s","mates":[%s],"moments":[%s],"end":true}',
            edition,text(g.owner),tostring(not gone),c.style.key,text(c.style[1]),c.deadline,
            tostring(inside),tostring(not gone and c.fled==true),posture,table.concat(mates,','),table.concat(g.moments,','))
        local now=os.time()
        if body==g.body and now-g.time<10 then return end
        local f=assert(io.open('log/mogtent-signal.json','wb'))
        seq=seq+1
        f:write(string.format('{"v":1,"session":%d,"seq":%d,"time":%d,',session,seq,now)..body..'\n')
        f:close()
        g.body,g.time=body,now
    end)
    -- A signal may never disturb the camp itself.
    if not ok and not g.err then g.err=true;trace('signal '..tostring(why):sub(1,120)) end
end
local function say(p,msg) trace(msg);p:printToPlayer('[Mog Tent] '..msg) end
local function position(p,i)
    local a=p:getPos()
    local s=sites[i]
    local x,z=a.x-s.x,a.z-s.z
    return x*s.cos+z*s.sin,-x*s.sin+z*s.cos
end
local function onSite(p,i)
    if i==0 then return false end
    local u,v=position(p,i)
    return u*u+v*v<=36 or (math.abs(u)<=2 and v>=-16 and v<=-4.7)
end
local function info(p)
    if not camp then return say(p,'No camp. Face inward at the desired hearth and use !mogtent.') end
    local s=sites[camp.site]
    local x,z=world(s,0,-17.5)
    say(p,string.format('Hearth X %.2f Z %.2f | approach X %.2f Z %.2f',s.x,s.z,x,z))
    if camp then
        local sec=math.max(0,camp.deadline-os.time())
        say(p,string.format('Deck Y %.3f | %dm %02ds left. Walk everyone clear before !mogtent move or !mogtent pack.',s.y,math.floor(sec/60),sec%60))
    end
end
local function clear(p,old,new)
    if p:getZoneID()~=107 or not p:isAlive() or p:isEngaged() or p:hasEnmity() or p:hasStatusEffect(xi.effect.MOUNTED) then return false end
    if onSite(p,old) or onSite(p,new) then return false end
    for _,a in pairs(p:getPartyWithTrusts()) do
        if a:getZoneID()==107 and (a:isEngaged() or not a:isAlive() or onSite(a,old) or onSite(a,new)) then return false end
    end
    return true
end
-- Seat order follows five centered-body marks. Local v points away from the entrance.
local seats={{-1.997,-1.280,'packs'},{-1.906,1.007,'ledger'},{0.060,2.310,'rest'},{1.922,1.095,'tea'},{1.780,-1.123,'watch'}}
local atan=math.atan2 or math.atan
local function stop(a,r)
    if r.walk and a:isFollowingPath() then a:clearPath() end
    r.walk=nil
    for k,v in pairs(r.pose or r.target or {}) do
        if a:getLocalVar(k)==v then a:setLocalVar(k,0) end
    end
    r.pose,r.target,r.points,r.still=nil,nil,nil,nil
end
local function eligible(a,p)
    return a:getObjType()==xi.objType.TRUST and a:getLocalVar('SQUAD_ID')>0
        and a:getMaster() and a:getMaster():getID()==p:getID() and a:isAlive()
        and a:getLocalVar('SQUAD_IDLE')==0 and a:getLocalVar('SQUAD_CAMP')==0
        and a:getLocalVar('ADDON_OWNED')==0 and a:getLocalVar('SQUAD_PULL_PHASE')==0
end
local function fighting(a)
    return a:isEngaged() or a:hasEnmity() or a:getLocalVar('SQUAD_ATTACK_TARGET')~=0
end
-- Only suspend randomized idle wandering during a renewed tent reservation.
-- The normal pose publisher, combat AI and all other parties stay active.
local function idle(c,enable)
    local fun=rawget(_G,'SQUAD_IDLEFUN')
    if not fun or type(fun.tick)~='function' then return end
    if not enable then
        if fun.tick==c.idle then fun.tick=c.original end
        c.idle,c.original=nil,nil
    elseif not c.idle then
        local original=fun.tick
        c.original=original
        c.idle=function(a,p,...)
            if c.inside and p and a and p:getID()==c.owner and a:getZoneID()==107 then
                local r=c.routes[a:getID()]
                if r and r.lease>os.time() and eligible(a,p) and not fighting(a) and not fighting(p) then return end
            end
            return original(a,p,...)
        end
        fun.tick=c.idle
    end
end
local function reset(c,p,why)
    if not c.inside and not next(c.routes) then return end
    if c.inside and (why=='owner combat' or why=='party combat or aggro') then
        if not c.fled then moment(c,'trouble') end
        c.fled=true
    end
    c.inside,c.settled=false,nil
    idle(c,false)
    if p then
        for _,a in ipairs(p:getPartyWithTrusts()) do
            local r=c.routes[a:getID()]
            if r and a:getZoneID()==107 then stop(a,r) end
        end
    end
    c.routes={}
    trace('release '..why)
end
-- Give the normal follow controller the same next waypoint as the scripted path.
local function aim(a,r)
    local pos=a:getPos()
    local pts=r.points
    while #pts>1 and (pos.x-pts[1].x)^2+(pos.z-pts[1].z)^2<.65^2 do table.remove(pts,1) end
    local q=pts[1]
    r.target={SQUAD_RING_SX=math.floor((q.x+1000)*100),SQUAD_RING_SZ=math.floor((q.z+1000)*100),
        SQUAD_RING=os.time()+3}
    for k,v in pairs(r.target) do a:setLocalVar(k,v) end
end
local function sit(a,r,s,seat)
    r.target,r.points=nil,nil
    local x,z=world(s,seat[1],seat[2])
    local pos=a:getPos()
    local face=math.floor(-atan(s.z-pos.z,s.x-pos.x)*128/math.pi)%256
    local moved=r.still and (pos.x-r.still.x)^2+(pos.z-r.still.z)^2 or 0
    local was=r.pose and r.pose.SQUAD_IDLE_SIT==1
    -- Tolerate tiny corrections while seated. A larger displacement must settle again.
    if not r.still or moved>(was and .19 or .045)^2 then
        r.still={x=pos.x,z=pos.z,ticks=0}
    end
    local st=r.still
    st.ticks=math.min(10,st.ticks+1)
    -- One quiet interval for a precise arrival. Require two after jitter.
    if st.ticks==1 then
        st.wait=(moved==0 and (pos.x-x)^2+(pos.z-z)^2<.04^2) and 2 or 3
    end
    local ready=st.ticks>=st.wait
    local turn=math.abs((a:getRotPos()-face+128)%256-128)
    if st.ticks==1 or turn>3 then a:lookAt({x=s.x,y=s.y,z=s.z}) end
    r.pose={SQUAD_RING_SX=math.floor((x+1000)*100),SQUAD_RING_SZ=math.floor((z+1000)*100),
        SQUAD_RING_FACE=face+1,SQUAD_RING=os.time()+3,SQUAD_IDLE_SIT=ready and 1 or 0}
    for k,v in pairs(r.pose) do a:setLocalVar(k,v) end
    -- servermenu suppresses a moving sit until another pose message arrives.
    -- Request a snapshot on arrival and one after client interpolation settles.
    if st.ticks==st.wait or st.ticks==st.wait+3 then
        local shown=a:getLocalVar('SQUAD_REST_SHOWN')
        a:setLocalVar('SQUAD_REST_SHOWN',0)
        trace(string.format('%s %d slot=%d %s offset=%.3f facing=%d target=%d priorShown=%d',
            st.ticks==st.wait and 'sit-request' or 'sit-refresh',a:getID(),r.slot,seat[3],
            math.sqrt((x-pos.x)^2+(z-pos.z)^2),a:getRotPos(),face,shown))
    end
end
local function route(s,x,z,seat,slot)
    local path={}
    local function add(u,v)
        local wx,wz=world(s,u,v)
        table.insert(path,{x=wx,y=s.y+math.max(0,-v-5.5)*.25,z=wz})
    end
    local lane=slot==2 and .08 or (slot-3)*.18
    if z< -s.toe then add(lane,-s.toe) end
    if z< -5.5 then add(lane,-5.5) end
    if z< -3 then add(lane,-3);x,z=lane,-3 end
    -- Only arc when the straight chord would cut across the fire.
    local u,v=seat[1],seat[2]
    local dx,dz=u-x,v-z
    local k=math.max(0,math.min(1,-(x*dx+z*dz)/math.max(.001,dx*dx+dz*dz)))
    if (x+k*dx)^2+(z+k*dz)^2<1.36^2 then
        local t=atan(z,x)
        local delta=(atan(v,u)-t+math.pi)%(2*math.pi)-math.pi
        local n=math.ceil(math.abs(delta)/.5)
        for j=0,n do
            local theta=t+delta*j/math.max(1,n)
            add(1.55*math.cos(theta),1.55*math.sin(theta))
        end
    end
    add(u,v)
    return path
end
local function guide(p,c)
    local x,z=position(p,c.site)
    local s,now=sites[c.site],os.time()
    if now>=c.deadline or not p:isAlive() or x*x+z*z>5.5^2 or math.abs(p:getPos().y-s.y)>.45 then
        if now<c.deadline and p:isAlive() and (c.inside or c.fled) then moment(c,'left') end
        c.fled=nil
        return reset(c,p,'off deck or expired')
    end
    local party=p:getPartyWithTrusts()
    local slots,seen={},{}
    local index=0
    if fighting(p) then return reset(c,p,'owner combat') end
    for _,a in ipairs(party) do
        if a:getZoneID()==107 and fighting(a) then return reset(c,p,'party combat or aggro') end
        if a:getID()~=p:getID() then
            index=index+1
            if index<=5 and a:getZoneID()==107 and eligible(a,p) then
                slots[index]=a
                seen[a:getID()]=index
            end
        end
    end
    if not c.inside and not c.fled then moment(c,'entered') end
    c.inside=true
    for _,a in ipairs(party) do
        local r=c.routes[a:getID()]
        if r and seen[a:getID()]~=r.slot and a:getZoneID()==107 then stop(a,r) end
    end
    for id,r in pairs(c.routes) do if seen[id]~=r.slot then c.routes[id]=nil end end
    idle(c,next(slots)~=nil)
    local queue={}
    for slot=1,5 do
        local a=slots[slot]
        if a then
            local id,seat=a:getID(),seats[slot]
            local r=c.routes[id] or {slot=slot}
            c.routes[id]=r
            r.lease=now+3
            local u,v=position(a,c.site)
            -- Only the player has reliable client collision Y. Trusts report ground Y even on deck.
            local deck=u*u+v*v<=5.5^2
            local ramp=v<=-4 and v>=-17.5 and math.abs(u)<1.5
            if r.walk and not a:isFollowingPath() then
                if r.walk=='approach' and (deck or ramp) then r.retry=now end
                r.walk=nil
            end
            if r.walk=='approach' and (ramp or deck) then
                stop(a,r)
                r.retry=now
            elseif r.walk and now>=r.untilAt then stop(a,r) end
            local dist=(u-seat[1])^2+(v-seat[2])^2
            -- A transient follow-path flag alone is not a reason to stand a stationary mate.
            local held=r.pose and r.pose.SQUAD_IDLE_SIT==1 and r.still
            local quiet=held and (u-seat[1])^2+(v-seat[2])^2<.145^2
            if deck and dist<(r.pose and .225 or .145)^2 and (quiet or r.walk or not a:isFollowingPath()) then
                -- Finish the last waypoint before settling, even on short chords.
                if not r.walk then r.failures=0;sit(a,r,s,seat) end
            else
                if r.pose then stop(a,r) end
                if r.points then aim(a,r) end
                if a:getLocalVar('SQUAD_IDLE_SIT')==1 then a:setLocalVar('SQUAD_IDLE_SIT',0) end
                if not a:isFollowingPath() and now>=(r.retry or 0) then
                    table.insert(queue,{a=a,r=r,u=u,v=v,near=deck or ramp,rank=deck and 1 or ramp and 2 or 3})
                end
            end
        end
    end
    -- Everyone who has a cushion is on it. After trouble this is the calm.
    local down=true
    for slot,a in pairs(slots) do
        local r=c.routes[a:getID()]
        if not (r.pose and r.pose.SQUAD_IDLE_SIT==1) then down=false end
    end
    if down and not c.settled then
        c.settled=true
        if c.fled then moment(c,'calm') elseif next(slots) then moment(c,'all_seated') end
        c.fled=nil
    end
    -- File from nearest to farthest on the ramp. This never changes a seat number.
    table.sort(queue,function(a,b)
        if a.rank~=b.rank then return a.rank<b.rank end
        if a.rank==2 and a.v~=b.v then return a.v>b.v end
        return a.r.slot<b.r.slot
    end)
    local q=queue[1]
    if not q then return end
    local a,r=q.a,q.r
    local mode=q.near and 'enter' or 'approach'
    local d=q.near and math.sqrt((q.u-seats[r.slot][1])^2+(q.v-seats[r.slot][2])^2) or math.sqrt(q.u^2+(q.v+16.5)^2)
    r.failures=(r.mode==mode and d>=r.distance-.15) and math.min(4,(r.failures or 0)+1) or 0
    r.mode,r.distance=mode,d
    r.retry=now+math.min(20,(q.near and 1 or 3)*2^r.failures)
    local ok
    if q.near then
        local path=route(s,q.u,q.v,seats[r.slot],r.slot)
        r.points={}
        for j,pt in ipairs(path) do r.points[j]=pt end
        aim(a,r)
        -- SCRIPT + COORDS. Use SLIDE only for the short, straight last correction.
        local finish=d<.55 and #path==1
        ok=a:pathThrough(path,finish and 0x59 or 0x49)
    else
        -- Use normal zone navigation on terrain. No scripted chord through scenery.
        local tx,tz=world(s,0,-16.5)
        r.points={{x=tx,z=tz}}
        aim(a,r)
        ok=a:pathTo(tx,s.approach[44],tz,0x09)
    end
    if ok or a:isFollowingPath() then
        r.walk=mode
        r.untilAt=now+(q.near and 20 or 45)
    end
    trace(mode..' '..a:getID()..' slot='..r.slot..' '..(r.walk or 'retry')..
        string.format(' local=%.2f,%.2f dy=%.2f remaining=%.2f stalls=%d',q.u,q.v,a:getPos().y-s.y,d,r.failures))
end
local request
-- A client drops its added floor whenever the zone loads. Only a request puts it back.
local function lost(c)
    if not c.stale then trace('floor lost, owner away or back in zone') end
    reset(c,nil,'zone')
    c.fled=nil
    c.stale,c.tries,c.near,c.told,c.nextSync=true,0,nil,nil,os.time()+4
end
local function resync(p,c)
    local now=os.time()
    if now<c.nextSync then return end
    c.nextSync=now+1
    local x,z=position(p,c.site)
    -- The client refuses beyond 48.
    if x*x+z*z>44^2 then c.near=nil;return end
    c.near=c.near or now
    local ready=clear(p,c.site,0)
    for _,a in pairs(p:getPartyWithTrusts()) do
        -- It also refuses while anyone sits, rests or fights.
        if a:getZoneID()==107 and (a:getAnimation()~=0 or a:getLocalVar('SQUAD_REST_SHOWN')>1) then ready=false end
    end
    if ready then
        c.nextSync=now+8
        return request(p,c.site,c.site,false,true)
    end
    if not c.told and (onSite(p,c.site) or now-c.near>=12) then
        c.told=true
        say(p,'The tent needs its floor set again. Stand clear of it with your squad up and out of combat.')
    end
end
local function rampFor(c)
    local r=GetNPCByID(c.ramp)
    if r and r:getLocalVar('MOGTENT_OWNER')==c.owner and r:getZoneID()==107 then return r end
end
local function hideRamp(c)
    local r=rampFor(c)
    if r then r:setStatus(xi.status.DISAPPEAR) end
end
local function rampMatches(r,s)
    local a=r:getPos()
    return math.abs(a.x-s.rx)<.04 and math.abs(a.y-s.ry)<.04 and math.abs(a.z-s.rz)<.04 and r:getRotPos()==s.rot
end
-- With no floor the client may have settled both models on the terrain.
-- Lift them slightly, then set them back, so it draws both positions again.
local function place(c,up)
    local s,npc,r=sites[c.site],GetNPCByID(c.id),rampFor(c)
    if not npc or npc:getLocalVar('MOGTENT_OWNER')~=c.owner or not r then return end
    npc:setPos(s.ax,s.y-up,s.az,s.rot)
    r:setPos(s.rx,s.ry-up,s.rz,s.rot)
end
local function redraw(c)
    trace('redraw',sites[c.site])
    c.lift=2
    place(c,.25)
end
local function tick(npc)
    if not camp or npc:getID()~=camp.id then return end
    if camp.lift then
        camp.lift=camp.lift-1
        if camp.lift==0 then camp.lift=nil;place(camp,0) end
    end
    if pending and os.time()-pending.time>8 then pending=nil end
    local p=GetPlayerByID(camp.owner)
    if p and p:getZoneID()==107 and camp.stale then
        if not pending and os.time()<camp.deadline then resync(p,camp) end
    elseif p and p:getZoneID()==107 and not pending then
        local ok,why=pcall(guide,p,camp)
        if not ok then reset(camp,p,"error") end
        if not ok and not camp.err then camp.err=true;say(p,'Route paused. '..tostring(why):sub(1,90)) end
    elseif not p or p:getZoneID()~=107 then lost(camp) end
    if os.time()>=camp.deadline then
        if not p or p:getZoneID()~=107 then
            hideRamp(camp)
            npc:setStatus(xi.status.DISAPPEAR)
            moment(camp,'expired')
            publish(camp,nil,seats,true)
            camp=nil
            return
        end
        if not pending and clear(p,camp.site,0) and os.time()>=camp.retry then
            camp.retry=os.time()+12
            request(p,camp.site,0,false)
        elseif not camp.warned then
            camp.warned=true
            say(p,'The day is up. Walk clear with the party for safe removal.')
        end
    end
    if camp and not camp.last and os.time()>=camp.deadline-300 and os.time()<camp.deadline then
        camp.last=true
        moment(camp,'last_light')
    end
    if camp then
        if p and p:getZoneID()==107 then publish(camp,p,seats) end
        npc:timer(600,tick)
    end
end
local function matched(npc,s)
    local a=npc:getPos()
    return math.abs(a.x-s.ax)<.04 and math.abs(a.y-s.y)<.04 and math.abs(a.z-s.az)<.04 and npc:getRotPos()==s.rot
end
local styles={
    cozy={'Cozy',1300,1293}, frost={'Frostveil',1295,1294}, briar={'Briarwood',1302,1287},
    rose={'Rosecourt',1268,1271}, bastok={'Bastok',1273,1274}, windy={'Windurst',1275,1283},
    sandy={"San d'Oria",1285,1286}
}
for key,style in pairs(styles) do style.key=key end
local aliases={frostveil='frost',briarwood='briar',rosecourt='rose',bast='bastok',windurst='windy',sandoria='sandy',["san_d'oria"]='sandy',san='sandy'}
local function modelLook(id)
    return string.format('0x0000%02X%02X',id%256,math.floor(id/256))..string.rep('0',32)
end
local function commit(p,old,new)
    if old==new then
        if not camp then return end
        local back=camp.stale
        camp.stale=nil
        if back or clear(p,old,0) then redraw(camp) end
        if back then return say(p,'Welcome back. The tent floor is set.') end
        return info(p)
    end
    local s=sites[new]
    if old==0 then
        local npc=p:getZone():insertDynamicEntity({
            objtype=xi.objType.NPC,name='MogTentCamera',packetName='Mog Tent',
            look=modelLook(s.style[2]),
            x=s.ax,y=s.y,z=s.az,rotation=s.rot,widescan=0,releaseIdOnDisappear=true
        })
        assert(npc,'model unavailable')
        local ramp
        local ok=pcall(function()
            assert(matched(npc,s))
            npc:setLocalVar('MOGTENT_OWNER',p:getID())
            npc:hideName(true)
            npc:setUntargetable(true)
            ramp=p:getZone():insertDynamicEntity({
                objtype=xi.objType.NPC,name='MogRamp',packetName='Mog Ramp',
                look=modelLook(s.style[3]),
                x=s.rx,y=s.ry,z=s.rz,rotation=s.rot,widescan=0,releaseIdOnDisappear=true
            })
            assert(ramp and rampMatches(ramp,s),'ramp unavailable')
            ramp:setLocalVar('MOGTENT_OWNER',p:getID())
            ramp:hideName(true)
            ramp:setUntargetable(true)
            npc:timer(600,tick)
        end)
        if not ok then
            if ramp then ramp:setStatus(xi.status.DISAPPEAR) end
            npc:setStatus(xi.status.DISAPPEAR);error('NPC setup failed') end
        camp={style=s.style,site=new,ramp=ramp:getID(),owner=p:getID(),id=npc:getID(),deadline=os.time()+DAY,routes={},retry=0,signal=listener()}
        moment(camp,'pitched')
        publish(camp,p,seats)
        say(p,s.style[1]..' pitched for one full game day.')
    else
        local npc=GetNPCByID(camp.id)
        assert(npc and npc:getLocalVar('MOGTENT_OWNER')==p:getID() and npc:getZoneID()==107,'tent missing')
        reset(camp,p,'switch')
        if new==0 then
            hideRamp(camp)
            npc:setStatus(xi.status.DISAPPEAR)
            moment(camp,os.time()>=camp.deadline and 'expired' or 'packed')
            publish(camp,p,seats,true)
            camp=nil
            return say(p,'Packed up. Terrain restored.')
        end
        local ramp=assert(rampFor(camp),'ramp missing')
        local ok=pcall(function()
            ramp:setPos(s.rx,s.ry,s.rz,s.rot)
            assert(rampMatches(ramp,s))
            npc:setPos(s.ax,s.y,s.az,s.rot)
            assert(matched(npc,s))
        end)
        if not ok then
            local b=sites[old]
            ramp:setPos(b.rx,b.ry,b.rz,b.rot)
            npc:setPos(b.ax,b.y,b.az,b.rot)
            error('model move unconfirmed')
        end
        camp.inside,camp.stale,camp.lift=nil,nil,nil
        camp.site=new
        camp.routes={}
        camp.fled=nil
        moment(camp,'moved')
        publish(camp,p,seats)
        say(p,'Moved. The original timer is still running.')
    end
    info(p)
end
request=function(p,old,new,recover,quiet)
    serial=serial+1
    local t=os.time()
    local owner=p:getID()
    local function pose(id)
        if id==0 then return 'none' end
        local s=sites[id]
        return string.format('%.7f,%.7f,%.7f,%d,%.2f,%.2f',s.x,s.y,s.z,s.rot,s.left,s.right)
    end
    local text=string.format('MC23A %d %d %d %s %s',t,owner,serial,pose(old),pose(new))
    trace((recover and 'recover ' or 'request ')..text,sites[new~=0 and new or old])
    local f=io.open(root..'.req','wb')
    if not f then say(p,'Could not open local sync file.') return end
    local wrote=f:write(text..' END\n')
    if not f:close() or not wrote then say(p,'Local request failed.') return end
    pending={key=text,time=t}
    -- An automatic floor request retries by itself and only speaks up when it keeps failing.
    local function again(player)
        if not camp or not camp.stale then return end
        camp.tries=camp.tries+1
        camp.nextSync=os.time()+math.min(30,3*2^camp.tries)
        if camp.tries==3 then say(player,'The tent floor is still missing. Stand clear with your squad and use !mogtent status.') end
    end
    local function poll(player)
        if not pending or pending.key~=text or player:getID()~=owner then return end
        local ack=io.open(root..'.ack','rb')
        local line
        if ack then line=ack:read('*l');ack:close();if line then line=line:gsub('\r$','') end end
        if player:getZoneID()~=107 then pending=nil;return end
        if line==text..' 1 END' then
            pending=nil
            trace('ack verified '..text)
            if recover then return say(player,'Previous collision restored.') end
            local ok,err=pcall(function()
                if old~=new and new~=0 then
                    assert(clear(player,old,new) and (not camp or os.time()<camp.deadline))
                end
                commit(player,old,new)
            end)
            if not ok then
                say(player,'Could not commit. Restoring prior site. '..tostring(err):sub(1,70))
                request(player,new,old,true)
            end
        elseif line==text..' 0 END' then
            pending=nil
            trace('ack refused '..text)
            if quiet then return again(player) end
            say(player,recover and 'Recovery failed. Zone out, then use !mogtent status.' or 'Client refused. Check MogCamp output.')
        elseif os.time()>t+6 then
            pending=nil
            trace('timeout '..text)
            if quiet then return again(player) end
            say(player,'Sync timeout. Check /load MogCamp and !mogtent status.')
            if not recover and old~=new then request(player,new,old,true) end
        else player:timer(250,poll) end
    end
    p:timer(250,poll)
end

cmd.onTrigger=function(p,arg)
    if p:getZoneID()~=107 then return say(p,'Mog Tent playtest is in South Gustaberg only.') end
    local action=string.lower(arg or '')
    if pending and os.time()-pending.time>8 then pending=nil end
    if mark and os.time()>=mark.untilAt then mark=nil end
    if mark then
        if mark.owner==p:getID() and action=='cancel' then mark=nil;return say(p,'Mark cancelled.') end
        return say(p,'Walk clear or use !mogtent cancel.')
    end
    if pending then return say(p,'Finishing the previous request.') end
    if camp and camp.owner~=p:getID() then return say(p,'Only the owner can change camp.') end
    if action=='status' or action=='check' then
        info(p)
        if camp and camp.owner==p:getID() then request(p,camp.site,camp.site,false) end
        return
    end
    local style=styles[aliases[action] or action]
    if style then
        if camp then return say(p,camp.style[1]..' is out. Use !mogtent pack before changing tents.') end
        action='pitch'
    end
    if action=='' and camp then info(p);return end
    if action~='' and action~='pitch' and action~='move' and action~='pack' then
        return say(p,'Use !mogtent [cozy|frost|briar|rose|bastok|windy|sandy] or status, move, cancel, pack.')
    end
    if not camp and (action=='move' or action=='pack') then return say(p,'Pitch with !mogtent first.') end
    if camp and action=='pitch' then return info(p) end
    local old=camp and camp.site or 0
    local new=action=='pack' and 0 or (old==1 and 2 or 1)
    if new>0 and camp and os.time()>=camp.deadline then return say(p,'The day has ended. Walk clear for removal.') end
    if new==0 then
        if not clear(p,old,0) then return say(p,'Walk clear with your squad first.') end
        return request(p,old,0,false)
    end
    if p:isEngaged() or p:hasEnmity() or not p:isAlive() or p:hasStatusEffect(xi.effect.MOUNTED) then return say(p,'Wait until idle.') end
    if onSite(p,old) then return say(p,'Choose ground outside the old tent.') end
    local ok,s=pcall(survey,p)
    if not ok or not s then
        local why=tostring(s)
        local a=p:getPos()
        trace(string.format('rejected '..(reasons[why] and why or 'unknown')..' X=%.4f Y=%.4f Z=%.4f facing=%d',a.x,a.y,a.z,p:getRotPos()))
        return say(p,reasons[why] or 'Ground survey failed. Try open ground.') end
    trace(string.format('barrier ends %.2f %.2f art X %.4f Z %.4f',s.left,s.right,s.ax,s.az))
    s.style=camp and camp.style or style or styles.cozy
    sites[new]=s
    trace('marked',s)
    local chosen={owner=p:getID(),untilAt=os.time()+45,before=camp}
    mark=chosen
    local x,z=world(s,0,-17.5)
    say(p,string.format('Marked X %.2f Z %.2f. Step clear with everyone within 45s. Approach X %.2f Z %.2f.',s.x,s.z,x,z))
    local function waitClear(player)
        if mark~=chosen then return end
        if player:getID()~=chosen.owner or player:getZoneID()~=107 or camp~=chosen.before or
           os.time()>=chosen.untilAt or pending or (camp and os.time()>=camp.deadline) or player:isEngaged() or player:hasEnmity() then
            mark=nil
            return say(player,'Mark expired or cancelled.')
        end
        if not clear(player,old,new) then player:timer(400,waitClear);return end
        mark=nil
        local u,v=position(player,new)
        if u*u+v*v>46^2 then return say(player,'Too far from the mark.') end
        for _,mob in pairs(player:getZone():getMobs()) do
            if mob:isSpawned() and mob:isAlive() and onSite(mob,new) and math.abs(mob:getPos().y-s.y)<5 then
                return say(player,'Monster on the mark. Try again when clear.')
            end
        end
        request(player,old,new,false)
    end
    p:timer(400,waitClear)
end
xi.module.registerCommand('mogtent',cmd)
-- Nothing ticks in an empty zone, so the return itself is the only sure sign.
m:addOverride('xi.zones.South_Gustaberg.Zone.onZoneIn',function(player,prevZone)
    local cs=super(player,prevZone)
    if camp and camp.owner==player:getID() then lost(camp) end
    return cs
end)
return m

