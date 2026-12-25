-- Mog Tent server side. Match with MC30A only.
require('modules/module_utils')
local m=Module:new('mogtent_camera')
local cmd={cmdprops={permission=0,parameters='s'}}
-- Two transaction slots, never fixed locations.
local sites={}
local camp,pending,mark
-- Where a tent may stand: name, script name, and how far from the middle (x low, x high, z). The far east of North Gustaberg
-- lies beyond what the game's ground grid can address with a number of its own.
local fields={
    [100]={'West Ronfaure','West_Ronfaure',-862,862,782},
    [101]={'East Ronfaure','East_Ronfaure',-862,862,782},
    [106]={'North Gustaberg','North_Gustaberg',-1182,826,1182},
    [107]={'South Gustaberg','South_Gustaberg',-782,782,902},
    [115]={'West Sarutabaruta','West_Sarutabaruta',-662,662,922},
    [116]={'East Sarutabaruta','East_Sarutabaruta',-702,702,902},
}
local function world(s,u,v)
    return s.x+s.cos*u-s.sin*v,s.z+s.sin*u+s.cos*v
end
local reasons={
    boundary='Too close to the zone edge. Move farther inland.',
    ground='No continuous walkable ground here. Move away from obstacles or ledges.',
    center='Ground height disagrees with your feet. Step onto open ground.',
    platform='Too much height change under the deck. Move off the slope.',
    reach='Ramp cannot reach the ground. Turn to put the entrance uphill.',
    path='Uneven ramp approach. Try another facing.',
}
local function survey(p,turn)
    local a=p:getPos()
    local field=fields[p:getZoneID()]
    if not (field and a.x>field[3] and a.x<field[4] and math.abs(a.z)<field[5] and math.abs(a.y)<508) then error('boundary',0) end
    local rot=(p:getRotPos()+64+(turn or 0))%256
    local angle=-rot*math.pi/128
    local s={zone=p:getZoneID(),x=a.x,z=a.z,rot=rot,cos=math.cos(angle),sin=math.sin(angle)}
    local zone=p:getZone()
    local function sample(u,v)
        local x,z=world(s,u,v)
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
                if seat and a:getZoneID()==c.zone then
                    table.insert(mates,string.format('{"name":%s,"seat":"%s","station":"%s","seated":%s}',
                        text(r.body and a:getName() or a:getPacketName()),seat[3],stations[seat[3]],tostring(r.pose~=nil and r.pose.SQUAD_IDLE_SIT==1)))
                end
            end
        end
        local body=string.format('"source":"%s","tent":"0.3.0","owner":%s,"camp":%s,"style":"%s","style_name":%s,"zone":%d,"ends":%d,'..
            '"owner_inside":%s,"trouble":%s,"posture":"%s","mates":[%s],"said":[%s],"moments":[%s],"end":true}',
            edition,text(g.owner),tostring(not gone),c.style.key,text(c.style[1]),c.zone,c.deadline,
            tostring(inside),tostring(not gone and c.fled==true),posture,table.concat(mates,','),table.concat(g.said or {},','),table.concat(g.moments,','))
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
-- The hearth and the furniture are solid (solid17.py draws the same line). Nobody walks into them, but a pull or a
-- warp could still leave someone inside. Whoever stands in one at deck height goes back to the rug by the door.
local front={{-2.35,-3.45},{-2.62,-2.95},{-2.6,-2.5},{-2.72,-1.95},{-3,-1.35},{-3.06,-0.18},{-2.87,0.93},{-2.54,2.22},{-2.44,2.38},{-1.27,2.38},{-1.05,3.3},{1.05,3.3},{1.27,2.38},{2.44,2.38},{2.54,2.22},{3.06,1.25},{3.05,-0.02},{2.95,-0.42},{2.95,-1.32},{2.84,-1.9},{2.38,-2.08},{2.33,-2.45},{2.58,-2.92},{2.35,-3.45}}
local function inside(u,v)
    if u*u+v*v<1 then return true end
    if u*u+v*v>4.1^2 or v< -3.3 then return false end
    local open,j=false,#front
    for i=1,#front do
        local a,b=front[i],front[j]
        if (a[2]>v)~=(b[2]>v) and u<(b[1]-a[1])*(v-a[2])/(b[2]-a[2])+a[1] then open=not open end
        j=i
    end
    return not open
end
local function free(p,c)
    local s=sites[c.site]
    if not s or c.stale or pending or not p:isAlive() or math.abs(p:getPos().y-s.y)>.25 or not inside(position(p,c.site)) then c.held=nil;return end
    c.held=(c.held or 0)+1
    if c.held<3 then return end
    c.held=nil
    local x,z=world(s,0,-2.72)
    p:setPos(x,s.y,z,(s.rot+192)%256)
    say(p,'You were stuck in the furniture. Back to the rug.')
    trace('freed '..p:getID(),s)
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
    local here=sites[new~=0 and new or old].zone
    if p:getZoneID()~=here or not p:isAlive() or p:isEngaged() or p:hasEnmity() or p:hasStatusEffect(xi.effect.MOUNTED) then return false end
    if onSite(p,old) or onSite(p,new) then return false end
    for _,a in pairs(p:getPartyWithTrusts()) do
        if a:getZoneID()==here and (a:isEngaged() or not a:isAlive() or onSite(a,old) or onSite(a,new)) then return false end
    end
    return true
end
-- Seat order follows five centered-body marks. Local v points away from the entrance.
local seats={{-1.997,-1.280,'packs'},{-1.906,1.007,'ledger'},{0.060,2.310,'rest'},{1.922,1.095,'tea'},{1.780,-1.123,'watch'}}
local atan=math.atan2 or math.atan
-- A mate can also be a character of its own: every mate on Forever v0.5, and v0.4.28's New mates.
-- The server's own bot controls walk those. A friend, an invited bot or another player's mate never qualifies.
local SIT,REST=47,33
local function body(a,p)
    if a:getObjType()~=xi.objType.PC or a:getID()==p:getID() then return false end
    local ok,mine=pcall(function()
        local mate,owner=xi.v2.member.cardOf(a)
        return mate~=nil and owner==p:getID() and BotIsBot(a:getID())
    end)
    return ok and mine==true
end
local function held(c,id)
    local r=c.routes[id]
    return c.inside==true and r~=nil and r.body==true and r.lease>os.time()
end
-- Two calls are answered for a mate while it has a seat: "run after the owner", and the catch-up that would
-- put a mate sitting a few yalms away behind its owner. Everything else its brain does stays its own.
local function hold(c,enable)
    local pace=type(xi.v2)=='table' and xi.v2.pace
    if not enable then
        if c.follow and BotFollow==c.follow then BotFollow=c.followed end
        if c.pace and pace and pace.tick==c.pace then pace.tick=c.paced end
        if c.move and BotMoveTo==c.move then BotMoveTo=c.moved end
        c.follow,c.followed,c.pace,c.paced,c.brains,c.move,c.moved=nil,nil,nil,nil,nil,nil,nil
    elseif not c.follow and pace and type(pace.tick)=='function' and type(BotFollow)=='function'
        and type(BotMoveTo)=='function' and type(BotStop)=='function' and type(BotIsMoving)=='function' then
        local followed,paced,brains=BotFollow,pace.tick,{}
        c.brains=brains
        c.follow=function(id,target,...)
            local ok,mine=pcall(function() return held(c,id) and target:getID()==c.owner end)
            if ok and mine then return true end
            return followed(id,target,...)
        end
        -- Its brain says here, once a second, whom it follows and whether it is free to.
        c.pace=function(a,st,leader,follows,...)
            pcall(function()
                local id=a:getID()
                brains[id]=leader and leader:getID()==c.owner and {st=st,follows=follows==true,at=os.time()} or nil
                if held(c,id) then follows=false end
            end)
            return paced(a,st,leader,follows,...)
        end
        -- With Forever's camp at the ramp its brain would walk it back out to that spot.
        local moved=BotMoveTo
        c.move=function(id,x,y,z,...)
            local ok,mine=pcall(function() if not c.door or not held(c,id) then return false end
                local q=c.routes[id].spot
                return (x-c.post.x)^2+(z-c.post.z)^2<4.3^2 or (q~=nil and (x-q.x)^2+(z-q.z)^2<1)
            end)
            if ok and mine then return true end
            return moved(id,x,y,z,...)
        end
        c.moved=moved
        BotMoveTo=c.move
        c.followed,c.paced=followed,paced
        BotFollow=c.follow
        pace.tick=c.pace
    end
end
-- This tent's own orders go past that answer.
local function walk(c,...) return (c.moved or BotMoveTo)(...) end
local function moving(a,r)
    if r.body then return BotIsMoving(a:getID()) end
    return a:isFollowingPath()
end
local function stop(a,r)
    if r.body then
        if r.walk and BotIsMoving(a:getID()) then BotStop(a:getID()) end
        if r.sat and a:getAnimation()==SIT then a:setAnimation(0) end
        if r.spot and r.mind.campSpot==r.spot then r.mind.campSpot=nil end
        r.spot=nil
        r.walk,r.sat,r.goal,r.points,r.pose,r.still=nil,nil,nil,nil,nil,nil
        return
    end
    if r.walk and a:isFollowingPath() then a:clearPath() end
    r.walk=nil
    for k,v in pairs(r.pose or r.target or {}) do
        if a:getLocalVar(k)==v then a:setLocalVar(k,0) end
    end
    r.pose,r.target,r.points,r.still=nil,nil,nil,nil
end
local function eligible(a,p,c)
    if body(a,p) then
        local b=c.brains and c.brains[a:getID()]
        local x,z=position(a,c.site)
        -- One far off, or with no way here, is Forever's to bring along as always.
        -- One that holds the camp at the ramp has a cushion too, until there is something to pull or fight.
        local holds=b~=nil and c.door==true and b.st.mode=='follow' and not b.st.hunt and not b.st.markHold and not b.st.arenaTold
        return b~=nil and (b.follows or holds) and b.at>=os.time()-4 and a:isAlive()
            and x*x+z*z<25^2 and (c.lost==nil or (c.lost[a:getID()] or 0)<os.time())
            and not b.st.pull and not b.st.markRun and not b.st.allyRecover
            and a:getLocalVar('SQUAD_IDLE')==0 and (holds or a:getLocalVar('SQUAD_CAMP')==0) and a:getLocalVar('ADDON_OWNED')==0
    end
    return a:getObjType()==xi.objType.TRUST and a:getLocalVar('SQUAD_ID')>0
        and a:getMaster() and a:getMaster():getID()==p:getID() and a:isAlive()
        and a:getLocalVar('SQUAD_IDLE')==0 and a:getLocalVar('SQUAD_CAMP')==0
        and a:getLocalVar('ADDON_OWNED')==0 and a:getLocalVar('SQUAD_PULL_PHASE')==0
end
local function fighting(a)
    return a:isEngaged() or a:hasEnmity() or a:getLocalVar('SQUAD_ATTACK_TARGET')~=0
end
-- Camp Points. Junk burns in the Hungry Hearth, points are spent at the stations, mates work them.
-- Everything here is one number per character and one per mate, kept on the owner's character.
local desk={}
do
local VAR,HOME,SEQ='MogTent_Points','MogTent_H','MogTent_Seq'
-- The client writes a worker's line in gold when it ends like this. Without the plugin it is a normal party line.
local GOLD='   '
local MENU=146
-- {name, points, per = how many of it for that, hand = only when it is traded in}
local JUNK={[856]={'Rabbit Hide',1},[768]={'Flint Stone',1},[882]={'Sheep Tooth',1},[834]={'Saruta Cotton',1},[841]={'Yagudo Feather',1},[847]={'Bird Feather',1},[926]={'Lizard Tail',2},[868]={'Pugil Scales',2},[880]={'Bone Chip',2},[884]={'Black Tiger Fang',3},[891]={'Bat Fang',3},[897]={'Scorpion Claw',3},[511]={'Goblin Mask',4},[852]={'Lizard Skin',4},[889]={'Beetle Shell',4},[858]={'Wolf Hide',5},[893]={'Giant Femur',5},[927]={'Coeurl Whisker',5},[896]={'Scorpion Shell',6},[2163]={'Imp Wing',6},[881]={'Crab Shell',8},[853]={'Raptor Skin',8},[954]={'Magic Pot Shard',8},[895]={'Ram Horn',10},[854]={'Cockatrice Skin',12},[1620]={'Taurus Horn',12},[1122]={'Wyvern Skin',12},[902]={'Demon Horn',12},[955]={'Golem Shard',20},[501]={'Quadav Helm',1},[846]={'Insect Wing',1},[922]={'Bat Wing',1},[498]={'Yagudo Necklace',1},[888]={'Seashell',1},[510]={'Goblin Armor',2},[507]={'Goblin Mail',2},[508]={'Goblin Helm',2},[497]={'Gigas Socks',2},[499]={'Gigas Necklace',2},[953]={'Treant Bulb',2},[940]={'Revival Root',2},[596]={'Quadav Backplate',3},[925]={'Giant Stinger',3},[894]={'Beetle Jaw',3},[924]={'Fiend Blood',3},[920]={'Malboro Vine',4},[939]={'Hecteyes Eye',4},[1624]={'Bugbear Mask',4},[1118]={'Antican Pauldron',4},[1121]={'Antican Robe',4},[921]={'Ahriman Tears',4},[842]={'Giant Bird Feather',4},[916]={'Cactuar Needle',5},[923]={'Dryad Root',5},[1162]={'Tonberry Lantern',5},[1638]={'Moblin Mask',5},[2542]={'Goblin Mess Tin',5},[2543]={'Goblin Weel',5},[930]={'Beastman Blood',6},[1119]={'Tonberry Coat',6},[935]={'Ahriman Wing',6},[1631]={'Moblin Armor',6},[2504]={'Heavy Quadav Chestplate',6},[2505]={'Heavy Quadav Backplate',6},[2510]={'Orc Helmet',6},[2520]={'Yagudo Kote',6},[2652]={'Gigas Helm',6},[2653]={'Gigas Gauntlets',6},[2160]={'Troll Pauldron',6},[2161]={'Troll Vambrace',6},[2162]={'Mamool Ja Helmet',6},[2167]={'Lamian Armlet',6},[640]={'Copper Ore',1,per=6,hand=true},[641]={'Tin Ore',1,per=2,hand=true},[642]={'Zinc Ore',1,hand=true},[736]={'Silver Ore',2,hand=true},[643]={'Iron Ore',3,hand=true},[698]={'Ash Log',1,hand=true},[688]={'Arrowwood Log',1,per=5,hand=true},[689]={'Lauan Log',1,per=2,hand=true},[691]={'Maple Log',1,per=2,hand=true},[695]={'Willow Log',1,hand=true},[696]={'Yew Log',2,hand=true},[693]={'Walnut Log',2,hand=true},[697]={'Holly Log',3,hand=true},[912]={'Beehive Chip',1,per=2,hand=true},[936]={'Rock Salt',1,per=5,hand=true},[505]={'Sheepskin',1,hand=true},[857]={'Dhalmel Hide',4,hand=true},[861]={'Black Tiger Hide',5,hand=true},[859]={'Ram Skin',5,hand=true},[839]={'Crawler Cocoon',1,hand=true},[833]={'Moko Grass',1,per=4,hand=true},[817]={'Grass Thread',1,per=2,hand=true},[818]={'Cotton Thread',1,hand=true},[824]={'Grass Cloth',2,hand=true},[825]={'Cotton Cloth',3,hand=true},[816]={'Silk Thread',4,hand=true},[937]={'Animal Glue',1,hand=true},[928]={'Bomb Ash',3,hand=true},[637]={'Slime Oil',4,hand=true},[624]={'Pamtam Kelp',1,per=3,hand=true},[572]={'Herb Seeds',1,hand=true},[573]={'Vegetable Seeds',1,hand=true},[574]={'Fruit Seeds',1,hand=true},[575]={'Grain Seeds',1,hand=true},[606]={'Quadav Fetich Head',3,hand=true},[607]={'Quadav Fetich Torso',3,hand=true},[608]={'Quadav Fetich Arms',3,hand=true},[609]={'Quadav Fetich Legs',3,hand=true}}
local GOODS={cook={{name='Snacks, 1-2 points',list={{id=4378,name='Selbina Milk',count=3,price=1,stack=12},{id=4409,name='Hard-boiled Egg',count=2,price=1,stack=12},{id=4405,name='Rice Ball',count=1,price=1,stack=12},{id=4371,name='Grilled Hare',count=1,price=1,stack=1},{id=4518,name='Sheep Jerky',count=1,price=1,stack=12},{id=4376,name='Meat Jerky',count=1,price=1,stack=12},{id=4422,name='Orange Juice',count=1,price=1,stack=1},{id=4493,name='Windurstian Tea',count=1,price=1,stack=1},{id=4410,name='Roast Mushroom',count=1,price=2,stack=12},{id=4423,name='Apple Juice',count=1,price=2,stack=1},{id=4442,name='Pineapple Juice',count=1,price=2,stack=1}}},{name='Meals, 3-7 points',list={{id=4381,name='Meat Mithkabob',count=1,price=3,stack=12},{id=4590,name='Salmon Rice Ball',count=1,price=3,stack=12},{id=4398,name='Fish Mithkabob',count=1,price=4,stack=12},{id=4424,name='Melon Juice',count=1,price=5,stack=1},{id=5718,name='Cream Puff',count=1,price=6,stack=12},{id=4416,name='Pea Soup',count=1,price=6,stack=1},{id=4420,name='Tomato Soup',count=1,price=6,stack=1},{id=5148,name='Squid Sushi',count=1,price=7,stack=12},{id=4558,name='Yagudo Drink',count=1,price=7,stack=1}}},{name='Feasts, 8-19 points',list={{id=5166,name='Coeurl Sub',count=1,price=8,stack=12},{id=4456,name='Boiled Crab',count=1,price=9,stack=12},{id=4517,name='Yellow Curry',count=1,price=10,stack=1},{id=4433,name='Dhalmel Stew',count=1,price=11,stack=1},{id=5174,name='Tavnazian Taco',count=1,price=12,stack=12},{id=5149,name='Sole Sushi',count=1,price=19,stack=12}}}},brewer={{name='Potions and ethers',list={{id=4112,name='Potion',count=1,price=3,stack=1},{id=4116,name='Hi-Potion',count=1,price=5,stack=1},{id=4120,name='X-Potion',count=1,price=8,stack=1},{id=4128,name='Ether',count=1,price=13,stack=1},{id=4132,name='Hi-Ether',count=1,price=20,stack=1},{id=4136,name='Super Ether',count=1,price=27,stack=1}}},{name='Medicine and supplies',list={{id=4148,name='Antidote',count=1,price=2,stack=12},{id=4166,name='Deodorizer',count=1,price=2,stack=12},{id=4150,name='Eye Drops',count=1,price=3,stack=12},{id=4154,name='Holy Water',count=1,price=3,stack=12},{id=4151,name='Echo Drops',count=1,price=4,stack=12},{id=4165,name='Silent Oil',count=1,price=6,stack=12},{id=4164,name='Prism Powder',count=1,price=7,stack=12},{id=4155,name='Remedy',count=1,price=10,stack=12}}}},geologist={{name='Crystals',list={{id=4096,name='Fire Crystal',count=3,price=2,stack=12},{id=4097,name='Ice Crystal',count=3,price=2,stack=12},{id=4098,name='Wind Crystal',count=3,price=2,stack=12},{id=4099,name='Earth Crystal',count=3,price=2,stack=12},{id=4100,name='Lightning Crystal',count=3,price=2,stack=12},{id=4101,name='Water Crystal',count=3,price=2,stack=12},{id=4102,name='Light Crystal',count=1,price=2,stack=12},{id=4103,name='Dark Crystal',count=1,price=2,stack=12}}}},tanner={{name='Quivers',list={{id=4219,name='Stone Quiver',count=1,price=2,stack=12},{id=4220,name='Bone Quiver',count=1,price=2,stack=12},{id=4221,name='Beetle Quiver',count=1,price=3,stack=12},{id=4225,name='Iron Quiver',count=1,price=4,stack=12},{id=4226,name='Silver Quiver',count=1,price=6,stack=12},{id=4223,name='Scorpion Quiver',count=1,price=8,stack=12},{id=4224,name='Demon Quiver',count=1,price=14,stack=12}}}},blacksmith={{name='Bolts and bullets',list={{id=4227,name='Bronze Bolt Quiver',count=1,price=2,stack=12},{id=4228,name='Mythril Bolt Quiver',count=1,price=12,stack=12},{id=5335,name='Acid Bolt Quiver',count=1,price=12,stack=12},{id=5337,name='Sleep Bolt Quiver',count=1,price=12,stack=12},{id=5339,name='Bloody Bolt Quiver',count=1,price=12,stack=12},{id=4229,name='Darksteel Bolt Quiver',count=1,price=18,stack=12},{id=17340,name='Bullet',count=33,price=7,stack=99},{id=17341,name='Silver Bullet',count=33,price=21,stack=99}}}}}
-- Beside its own furniture, in room units: across, and away from the entrance. slot: the cushion of who works there.
local PLACES={
    {key='hearth',name='Hungry Hearth',u=0,v=0},
    {key='desk',name='Camp Desk',u=-1.90,v=2.80},
    {key='geologist',name='Geologist',u=-3.25,v=1.76,slot=2},
    {key='brewer',name='Brewer',u=0,v=3.55,slot=3},
    {key='cook',name='Cook',u=3.08,v=1.92,slot=4},
    {key='blacksmith',name='Blacksmith',u=3.17,v=-2.10,slot=5},
    {key='tanner',name='Tanner',u=-3.18,v=-2.02,slot=1},
}
local STATION={}
for _,q in ipairs(PLACES) do STATION[q.key]=q end
local ORDER={'cook','brewer','geologist','blacksmith','tanner'}
-- What a mate says at the station, and after handing something over. The tent's own words, always there.
local TALK={
    cook={hello={"Hungry? Have a look.","Something smells good, right? What'll it be?","Sit a moment. A full belly makes a better fighter.","The pot is never far from the fire. What would you like?","You look like you skipped a meal. Pick something."},
        done={"Eat it while it's good.","Don't let it go to waste out there.","Come back when you're hungry again."}},
    brewer={hello={"Careful, some of these are still warm.","Potions, ethers, medicine. What do you need?","Every bottle has its label. I checked them myself.","Better to carry one too many than one too few. What will it be?","Mind the shelf. What are you running low on?"},
        done={"Keep the cork in until you need it.","Pack it where you can reach it.","I hope you won't need it, but take it anyway."}},
    geologist={hello={"Rings, earrings, necklaces, or crystals by the stack.","Need crystals? Or shall I look at your jewelry?","Look how the firelight sits in these. What can I do for you?","Hand me a ring and I'll tell you what is still hiding in it.","Crystals are sorted. Jewelry goes under the lens. Which is it?"},
        done={"See how it catches the light now?","Keep it away from the dust.","A good stone only needs a little patience."}},
    blacksmith={hello={"The anvil is hot. What needs work?","Weapons, armor, shields. Hand me a piece and I'll name the price.","Let me see that edge of yours.","If it is metal, I can make it better. Show me.","Dents, scratches, dull edges. Put it on the anvil."},
        done={"Try the weight of it.","That will hold.","Bring it back in one piece, will you?"}},
    tanner={hello={"Leather, cloth, capes, belts. What needs work?","Hand me a piece and I'll name the price. Quivers are fresh, too.","That gear has seen some road. Want me to look at it?","Good leather only gets better with care. Show me.","Loose seams? Worn straps? This is the place."},
        done={"It should sit better on the shoulders now.","Wear it in a little and it will feel like your own.","Keep it dry the first night."}},
}
local function points(p) return math.max(0,p:getCharVar(VAR)) end
local function guarded(p,fun,...)
    local ok,why=pcall(fun,p,...)
    if not ok then trace('points '..tostring(why):sub(1,160));say(p,'That did not work. Nothing more was taken.') end
end
-- Who may use a point, and when. Asked again after every menu.
local function able(p,quiet)
    local why
    if not camp or p:getID()~=camp.owner then why='This is not your camp.'
    elseif pending or mark or camp.stale then why='The tent is still being set. Try again in a moment.'
    elseif fighting(p) then why='Not during a fight.'
    elseif not camp.inside then why='Step inside the tent first.' end
    if why and not quiet then say(p,why) end
    return why==nil
end
local function bytes(title,rows)
    local n=#title+2
    for _,r in ipairs(rows) do n=n+#r[1]+2 end
    return n
end
-- One menu travels in 150 bytes. Longer lists go on behind More.
local function menu(p,title,rows,back)
    local pages,at={},1
    while at<=#rows do
        local page={}
        while at<=#rows and #page<4 do
            page[#page+1]=rows[at]
            if bytes(title,page)+16>MENU then page[#page]=nil;break end
            at=at+1
        end
        assert(#page>0,'menu row too long')
        pages[#pages+1]=page
    end
    local visit=camp
    local function show(n)
        local list={}
        local function row(label,fun)
            list[#list+1]={label,function(q)
                camp.busy=os.time()+60
                q:timer(100,function(z)
                    if camp~=visit then return end
                    camp.busy=nil
                    if fun and able(z) then guarded(z,fun) end
                end)
            end}
        end
        for _,r in ipairs(pages[n]) do row(r[1],r[2]) end
        if n<#pages then row('More...',function() show(n+1) end) end
        if n>1 then row('Back.',function() show(n-1) end) elseif back then row('Back.',back) end
        camp.busy=os.time()+60
        p:customMenu({title=title,options=list,onCancelled=function() if camp then camp.busy=nil end end})
    end
    show(1)
end
local function lines(p,head,list)
    local text=head
    for i,x in ipairs(list) do
        local add=(i>1 and ', ' or ' ')..x
        if #text+#add>125 then say(p,text);text=x else text=text..add end
    end
    say(p,text)
end
-- Mates --------------------------------------------------------------------------------------------------------
local function mateId(a,p)
    if a:getObjType()==xi.objType.TRUST then
        local id=a:getLocalVar('SQUAD_ID')
        if id>0 and a:getMaster() and a:getMaster():getID()==p:getID() then return id end
    elseif body(a,p) then return (xi.v2.member.cardOf(a)) end
end
local function mateOf(a,p)
    local id=mateId(a,p)
    if id then return id,a:getObjType()==xi.objType.TRUST and a:getPacketName() or a:getName() end
end
local function home(p,id,c)
    c=c or camp
    c.homes=c.homes or {}
    if not c.homes[id] then c.homes[id]=p:getCharVar(HOME..id) end
    return c.homes[id]
end
local function setHome(p,id,station)
    local n=0
    if station then
        n=p:getCharVar(SEQ)+1
        p:setCharVar(SEQ,n)
        for i,k in ipairs(ORDER) do if k==station then n=n*10+i end end
    end
    p:setCharVar(HOME..id,n)
    camp.homes=camp.homes or {}
    camp.homes[id]=n
    camp.busy=nil
end
local function stationOf(n) return n>0 and ORDER[n%10] or nil end
-- Which cushion everyone gets. A mate's own station first, the newest assignment before an older one.
-- Everyone else keeps the cushion they have, or that of their place in the party, or takes any that is left.
desk.arrange=function(p,c,party)
    local list,sign={},{}
    for _,a in ipairs(party) do
        if a:getID()~=p:getID() and #list<5 then
            local id=mateId(a,p)
            local e={id=a:getID(),home=id and home(p,id,c) or 0,own=#list+1}
            list[#list+1]=e
            sign[#sign+1]=e.id..':'..e.home
        end
    end
    sign=table.concat(sign,' ')
    if sign==c.sign then return end
    local seat,taken={},{}
    local function give(e,slot) if slot and not taken[slot] and not seat[e.id] then seat[e.id]=slot;taken[slot]=true end end
    -- Nobody changes places while a menu is open.
    local busy=c.busy and os.time()<c.busy and c.seatOf
    if busy then for _,e in ipairs(list) do give(e,c.seatOf[e.id]) end end
    local homes={}
    for _,e in ipairs(list) do if e.home>0 then homes[#homes+1]=e end end
    table.sort(homes,function(x,y) return x.home>y.home end)
    for _,e in ipairs(homes) do give(e,STATION[stationOf(e.home)].slot) end
    -- Nobody shuffles along when somebody leaves.
    for _,e in ipairs(list) do give(e,c.seatOf and c.seatOf[e.id]) end
    for _,e in ipairs(list) do give(e,e.own) end
    for _,e in ipairs(list) do for slot=1,5 do give(e,slot) end end
    c.seatOf=seat
    c.sign=not busy and sign or nil
    if not busy then c.settled=nil end
end
local function worker(p,key)
    local slot=STATION[key].slot
    for _,a in ipairs(p:getPartyWithTrusts()) do
        if camp.seatOf and camp.seatOf[a:getID()]==slot and a:getZoneID()==camp.zone and a:isAlive() then
            local id,name=mateOf(a,p)
            if id then return name,id end
        end
    end
end
local function speak(p,key,text)
    local name=worker(p,key)
    if name then p:printToPlayer(text..GOLD,xi.msg.channel.PARTY,name);return true end
    say(p,'No one is working the '..STATION[key].name..' station right now. Go to the Camp Desk and assign someone here.')
end
-- Squad Chatter's Tale Keeper may have written a few lines for whoever works here, in their own words and out of their own story.
-- Each line is said once. No Squad Chatter, no model, an old file, another mate or odd text: the tent's own words are used.
-- Prices and what was handed over are never in there. Those always come from the tent.
local TALES='../Ashita/addons/squadchatter/bridge/mogtent-lines.txt'
local function tale(p,key,kind)
    local g=camp.signal
    if not g then return end
    local f=io.open(TALES,'rb')
    if not f then return end
    local all=f:read(16384) or ''
    f:close()
    local t,owner,list=all:match('^SC%-STATION 1 (%d+) (%S+)\n(.*)\nend\n$')
    if not t or owner~=p:getName() or math.abs(os.time()-tonumber(t))>40 then return end
    local name=worker(p,key)
    g.said=g.said or {}
    for id,k,what,who,line in (list..'\n'):gmatch('(%d+)|(%l+)|(%l+)|([^|\n]+)|([^\n]+)\n') do
        if k==key and what==kind and who==name and #id<=12 and #line<=120 and not line:find('[^ -~]') and not line:find('%d') then
            local new=true
            for _,x in ipairs(g.said) do if x==id then new=false end end
            if new then
                g.said[#g.said+1]=id
                if #g.said>24 then table.remove(g.said,1) end
                return line
            end
        end
    end
end
local spoken={}
local function talk(p,key,kind)
    local ok,line=pcall(tale,p,key,kind)
    if not ok then trace('tale '..tostring(line):sub(1,120));line=nil end
    if not line then
        local list,k=TALK[key][kind],key..kind
        local n=math.random(#list)
        if n==spoken[k] then n=n%#list+1 end
        spoken[k]=n
        line=list[n]
    end
    return speak(p,key,line)
end
-- A word along with the goods, not with every single one.
local function thanks(p,key)
    camp.thanked=camp.thanked or {}
    if os.time()<(camp.thanked[key] or 0) then return end
    camp.thanked[key]=os.time()+90
    talk(p,key,'done')
end
-- Bag -----------------------------------------------------------------------------------------------------------
local BAG=0 -- the main bag
local function each(p,fun)
    for slot=1,p:getContainerSize(BAG) do
        local item=p:getStorageItem(BAG,slot,255)
        if item then fun(item:getID(),item:getQuantity(),slot) end
    end
end
local function have(p,want)
    local n=0
    each(p,function(id,qty) if id==want then n=n+qty end end)
    return n
end
local function take(p,want,many)
    local before,left=have(p,want),many
    each(p,function(id,qty,slot)
        if id==want and left>0 then
            local n=math.min(qty,left)
            if p:delItemAt(want,n,BAG,slot) then left=left-n end
        end
    end)
    return math.max(0,before-have(p,want))
end
-- Hungry Hearth -------------------------------------------------------------------------------------------------
local function value(id,n) return math.floor(n/(JUNK[id].per or 1))*JUNK[id][2] end
local function worth(list)
    local sum=0
    for id,n in pairs(list) do sum=sum+value(id,n) end
    return sum
end
local function whole(list)
    -- Cheap things burn in bundles. What does not fill a bundle stays in the bag.
    local out,short={},nil
    for id,n in pairs(list) do
        local per=JUNK[id].per or 1
        if n>=per then out[id]=n-n%per else short=string.format('%s: %d for %s',JUNK[id][1],per,JUNK[id][2]==1 and '1 point' or JUNK[id][2]..' points') end
    end
    return out,short
end
local function told(list)
    local t={}
    for id,n in pairs(list) do t[#t+1]={id=id,n=n} end
    table.sort(t,function(x,y) local a,b=JUNK[x.id],JUNK[y.id];if a[2]~=b[2] then return a[2]>b[2] end return a[1]<b[1] end)
    for i,x in ipairs(t) do t[i]=string.format('%s x%d (%d)',JUNK[x.id][1],x.n,value(x.id,x.n)) end
    return t
end
-- The tent plays 'mtfu' from its own model file: light and flames rise and settle in about three seconds.
-- Only for show, so it never stops a feeding, and never twice at once.
local flared=0
local function flare()
    if not camp or os.time()-flared<4 then return end
    pcall(function()
        local npc=GetNPCByID(camp.id)
        if npc and npc:getStatus()~=xi.status.DISAPPEAR then npc:entityAnimationPacket('mtfu');flared=os.time() end
    end)
end
local function burn(p,list)
    local got=0
    for id,n in pairs(list) do
        n=math.min(n,have(p,id));n=n-n%(JUNK[id].per or 1)
        local gone=n>0 and math.min(n,take(p,id,n)) or 0
        if gone>0 then
            p:setCharVar(VAR,points(p)+value(id,gone))
            got=got+value(id,gone)
        end
    end
    trace('burned for '..got..', now '..points(p))
    if got==0 then return say(p,'The Hungry Hearth finds nothing to eat. Nothing was taken.') end
    flare()
    say(p,string.format('The Hungry Hearth crackles happily. +%d Camp Points. You have %d.',got,points(p)))
end
local function feed(p,list)
    local short
    list,short=whole(list)
    if not next(list) then return say(p,'The Hungry Hearth wants a bit more of that. '..short..'.') end
    local sum=worth(list)
    lines(p,'The Hungry Hearth would like:',told(list))
    menu(p,string.format('Burn it for %d Camp Points?',sum),{
        {'Yes, burn it.',function(q) burn(q,list) end},
        {'No, keep it.'},
    })
end
local function hearth(p)
    local list={}
    local kept
    each(p,function(id,qty)
        -- Ore, logs and cloth may be meant for crafting: a click never offers to burn those.
        if JUNK[id] and JUNK[id].hand then kept=true elseif JUNK[id] then list[id]=(list[id] or 0)+qty end
    end)
    if not next(list) then
        if kept then return say(p,string.format('You carry only crafting materials. Trade them to the Hungry Hearth if you want them burned. You have %d Camp Points.',points(p))) end
        return say(p,string.format('The Hungry Hearth eats junk drops like hides, horns, shells and beastman gear. You carry none. You have %d Camp Points.',points(p)))
    end
    feed(p,list)
end
-- Shops ---------------------------------------------------------------------------------------------------------
local function cost(n) return n==1 and '1 point' or n..' points' end
local function plural(g,n) return (n>1 and n..' ' or '')..g.name end
local function buy(p,key,g,n)
    local due,total,now=g.price*n,g.count*n,points(p)
    if not worker(p,key) then return speak(p,key,'') end
    if now<due then return speak(p,key,string.format("That's %s and you have %d. Feed the Hungry Hearth some junk first.",cost(due),now)) end
    if p:getFreeSlotsCount()<math.ceil(total/g.stack) then return speak(p,key,'Your bag is full. Make some room and come back.') end
    local before,left=have(p,g.id),total
    p:setCharVar(VAR,now-due)
    while left>0 do
        local part=math.min(g.stack,left)
        if not p:addItem(g.id,part) then break end
        left=left-part
    end
    local got=have(p,g.id)-before
    if got<total then
        -- Pay only for what arrived.
        p:setCharVar(VAR,now-math.ceil(due*math.max(0,got)/total))
        trace('short delivery of '..g.id..' '..got..'/'..total)
        if got<=0 then return speak(p,key,"I couldn't hand that over. You keep your points.") end
    end
    trace('sold '..g.id..' x'..got..' for '..(now-points(p))..', now '..points(p))
    speak(p,key,string.format('Here you go: %s. You have %s left.',plural(g,got),cost(points(p))))
    thanks(p,key)
end
local shelf
local function goods(p,key,g,back)
    local rows={}
    for _,n in ipairs(g.count==3 and {1,4} or g.count==33 and {1,3} or g.stack>1 and {1,3,12/g.count} or {1,3,5}) do
        rows[#rows+1]={string.format('%d for %s',g.count*n,cost(g.price*n)),function(q) buy(q,key,g,n) end}
    end
    menu(p,string.format('%s (you have %d)',g.name,points(p)),rows,back)
end
shelf=function(p,key,part)
    local rows={}
    for _,g in ipairs(part.list) do
        rows[#rows+1]={string.format('%s: %d',plural(g,g.count),g.price),function(q) goods(q,key,g,function(z) shelf(z,key,part) end) end}
    end
    menu(p,part.name,rows,function(q) desk.shop(q,key) end)
end
-- Upgrades ------------------------------------------------------------------------------------------------------
-- "id:new id:points:Name[>New name]". Items with a real +1, the same on every supported Forever version.
local UP,DONE,UPROW={},{},{blacksmith='Upgrade a weapon or armor',tanner='Upgrade my gear',geologist='Upgrade my jewelry'}
for key,text in pairs({blacksmith="12289:12333:3:Lauan Shield;12290:12330:3:Maple Shield;12291:12319:3:Elm Shield;12292:12334:8:Mahogany Shield>Strong Shield;12293:12331:18:Oak Shield;12294:12329:35:Leather Shield;12295:12352:75:Round Shield;12299:12325:3:Aspis;12300:12335:18:Targe;12301:12327:18:Buckler;12302:12347:35:Darksteel Buckler>Spiked Buckler;12303:12353:75:Gold Buckler>Gilt Buckler;12305:12357:75:Ice Shield;12306:12326:10:Kite Shield;12307:12328:18:Heater Shield;12308:12346:35:Darksteel Shield;12309:12358:75:Ritter Shield;12310:12355:75:Diamond Shield;12311:12412:78:Hoplon;12312:12368:35:Royal Knight Army Shield;12313:12376:35:Temple Knight Army Shield;12323:12339:35:Scutum;12324:12354:75:Tower Shield;12336:12366:18:Royal Squire's Shield;12364:12365:18:Nymph Shield;12372:12373:13:Bastokan Targe>Republic Targe;12379:12380:59:Holy Shield>Divine Shield;12383:12384:75:General's Shield>Admiral's Shield;12385:12386:152:Acheron Shield;12387:12388:75:Koenig Shield>Kaiser Shield;12409:12410:75:Numinous Shield;12414:12413:8:Turtle Shield;12416:13831:18:Sallet;12417:13847:35:Mythril Sallet;12418:13848:35:Gold Armet>Gilt Armet;12419:12423:75:Darksteel Armet;12420:13941:75:Adaman Barbuta>Gem Barbuta;12422:13893:18:Iron Musketeer's Armet;12424:12524:9:Iron Mask;12425:12533:18:Silver Mask;12426:13832:35:Banded Helm;12427:12439:35:Bascinet;12428:13845:75:Celata;12432:12487:3:Faceguard;12433:12532:8:Brass Mask;12448:12463:3:Bronze Cap;12449:12528:3:Brass Cap;12450:12525:24:Padded Cap>Strong Cap;12452:13863:75:Darksteel Cap;12459:13865:21:Zunari Kabuto;12472:12527:3:Circlet;12473:12530:6:Poet's Circlet>Sage's Circlet;12477:12483:75:Noble's Crown>Aristocrat's Crown;12490:15192:75:Yasha Jinpachi;12494:13849:35:Gold Hairpin;12495:12531:8:Silver Hairpin;12496:12526:3:Copper Hairpin;12497:12529:3:Brass Hairpin;12544:13724:31:Breastplate;12545:13737:42:Mythril Breastplate;12546:13738:89:Gold Cuirass>Gilt Cuirass;12547:13756:75:Darksteel Cuirass;12548:13746:75:Adaman Cuirass>Gem Cuirass;12550:14342:35:Iron Musketeer's Cuirass;12552:12662:14:Chainmail;12553:12666:22:Silver Mail;12554:12667:58:Banded Mail;12555:13735:35:Haubergeon;12556:13793:75:Hauberk;12559:14340:18:Royal Squire's Chainmail;12560:12661:3:Scale Mail>Solid Mail;12561:12665:8:Brass Scale Mail;12576:12607:3:Bronze Harness;12577:12664:3:Brass Harness;12578:12663:18:Padded Armor>Strong Harness;12580:13765:75:Darksteel Harness;12587:13769:70:Hara-ate;12672:12791:18:Gauntlets;12673:13958:35:Mythril Gauntlets;12674:13959:35:Gold Gauntlets>Gilt Gauntlets;12675:13989:75:Darksteel Gauntlets;12676:14828:75:Adaman Gauntlets>Gem Gauntlets;12678:14035:18:Iron Musketeer's Gauntlets;12680:12769:8:Chain Mittens;12681:12772:18:Silver Mittens;12682:12792:35:Mufflers;12683:13976:35:Darksteel Mufflers;12684:14012:75:Thick Mufflers;12686:14029:35:Royal Knight's Mufflers;12688:12768:9:Scale Finger Gauntlets>Solid Finger Gauntlets;12689:12771:11:Brass Finger Gauntlets;12704:12695:3:Bronze Mittens;12705:12770:3:Brass Mittens;12706:12718:18:Iron Mittens;12708:13994:75:Darksteel Mittens;12715:13996:35:Kote;12800:12916:18:Cuisses;12801:14211:35:Mythril Cuisses;12802:14212:39:Gold Cuisses>Gilt Cuisses;12803:14229:75:Darksteel Cuisses;12804:14312:75:Adaman Cuisses>Gem Cuisses;12806:14263:35:Iron Musketeer's Cuisses;12808:12890:11:Chain Hose;12809:12894:20:Silver Hose;12810:12895:35:Breeches;12811:14209:35:Darksteel Breeches;12812:14252:75:Thick Breeches;12815:14261:18:Royal Squire's Breeches;12816:12863:3:Scale Cuisses>Solid Cuisses;12817:12893:8:Brass Cuisses;12832:12823:3:Bronze Subligar;12833:12892:3:Brass Subligar;12836:12891:18:Iron Subligar;12839:14234:75:Darksteel Subligar;12843:14236:18:Haidate;12928:13046:18:Plate Leggings;12929:14086:35:Mythril Leggings;12930:14087:35:Gold Sabatons>Gilt Sabatons;12931:14105:75:Darksteel Sabatons;12932:14193:75:Adaman Sabatons>Gem Sabatons;12934:14143:18:Iron Musketeer's Sabatons;12936:13025:8:Greaves;12937:13029:30:Silver Greaves;12938:13047:35:Sollerets;12939:14084:35:Darksteel Sollerets;12940:14127:75:Thick Sollerets;12942:14137:35:Royal Knight's Sollerets;12944:13024:9:Scale Greaves>Solid Greaves;12945:13028:8:Brass Greaves;12960:12951:3:Bronze Leggings;12961:13027:3:Brass Leggings;12962:13026:18:Leggings;12964:14110:75:Darksteel Leggings;12974:14112:35:Sune-ate;13185:13279:75:Muscle Belt;13196:13223:18:Silver Belt;13209:13213:8:Chain Belt;13757:13758:75:Lord's Cuirass>King's Cuirass;13783:13784:18:Iron Scale Mail;13785:13786:39:Steel Scale Mail;13812:13813:18:Holy Breastplate>Divine Breastplate;13871:13872:18:Iron Visor;13873:13874:35:Steel Visor;13887:13888:75:Black Sallet>Onyx Sallet;13889:13890:3:Bastokan Cap>Republic Cap;13891:13892:18:San D'Orian Helm>Kingdom Helm;13897:13898:18:Bastokan Visor>Republic Visor;13899:13900:18:Bastokan Circlet>Republic Circlet;13979:13980:18:Silver Bangles;13983:13984:35:Gold Bangles;13985:13986:75:Platinum Bangles;14001:14002:18:Iron Finger Gauntlets;14003:14004:35:Steel Finger Gauntlets;14010:14011:75:Black Gadlings>Onyx Gadlings;14031:14032:3:Bastokan Mittens>Republic Mittens;14033:14034:18:San D'Orian Mufflers>Kingdom Mufflers;14039:14040:18:Bastokan Finger Gauntlets>Republic Finger Gauntlets;14051:14052:18:Alumine Moufles>Luisant Moufles;14065:14066:75:Garden Bangles>Feronia's Bangles;14118:14119:18:Iron Greaves;14120:14121:35:Steel Greaves;14139:14140:3:Bastokan Leggings>Republic Leggings;14141:14142:18:San D'Orian Sollerets>Kingdom Sollerets;14147:14148:18:Bastokan Greaves>Republic Greaves;14243:14244:18:Iron Cuisses;14245:14246:35:Steel Cuisses;14259:14260:8:Bastokan Subligar>Republic Subligar;14267:14268:23:Bastokan Cuisses>Republic Cuisses;14329:14332:8:Eisendiechlings>Kampfdiechlings;14338:14339:41:Bastokan Harness>Republic Harness;14346:14347:40:Bastokan Scale Mail>Republic Scale Mail;14382:14383:75:Plastron;14414:14415:75:Sha'ir Manteel>Sheikh Manteel;14416:14417:75:Barone Corazza>Conte Corazza;14431:14435:8:Eisenbrust>Kampfbrust;14437:14439:75:Hachiman Domaru;14444:14445:18:Alumine Haubert>Luisant Haubert;14848:14849:75:Barone Manopolas>Conte Manopolas;14860:14863:8:Eisenhentzes>Kampfhentzes;14876:14878:75:Hachiman Kote;14879:14883:75:Lord's Gauntlets>King's Gauntlets;14934:14939:37:Jaridah Bazubands>Akinji Bazubands;15155:15156:75:Barone Zucchetto>Conte Zucchetto;15167:15171:8:Eisenschaller>Kampfschaller;15188:15187:75:Hachiman Jinpachi;15189:15193:75:Lord's Armet>King's Armet;15205:15206:18:Alumine Salade>Luisant Salade;15305:15306:75:Barone Gambieras>Conte Gambieras;15317:15321:8:Eisenschuhs>Kampfschuhs;15330:15332:75:Hachiman Sune-ate;15333:15337:75:Lord's Sabatons>King's Sabatons;15339:15340:75:Black Sollerets>Onyx Sollerets;15341:15342:18:Alumine Sollerets>Luisant Sollerets;15395:15399:75:Lord's Cuisses>King's Cuisses;15400:15401:75:Black Cuisses>Onyx Cuisses;15402:15403:18:Alumine Brayettes>Luisant Brayettes;15687:15693:35:Sipahi Boots>Abtal Boots;15689:15694:35:Jaridah Nails>Akinji Nails;15939:15947:8:Griot Belt;16132:16133:8:Dandy Spectacles>Fancy Spectacles;16161:16163:75:Januwiyah;16162:16164:75:Tariqah;16170:16171:35:Wivre Shield;16385:16690:5:Cesti;16386:16398:5:Lizard Cesti>Burning Cesti;16387:16700:15:Poison Cesti;16388:16699:35:Himantes;16389:17473:70:Coeurl Cesti>Torama Cesti;16390:16440:5:Bronze Knuckles;16391:16689:5:Brass Knuckles;16392:16437:15:Metal Knuckles;16393:16446:35:Mythril Knuckles;16394:16698:70:Darksteel Knuckles;16395:17480:150:Diamond Knuckles;16396:17481:150:Koenigs Knuckles>Kaiser Knuckles;16397:17479:150:Behemoth Cesti;16399:16695:35:Katars;16400:17475:70:Darksteel Katars;16401:17482:150:Jamadhars;16403:16693:35:Poison Katars;16404:17483:150:Venom Katars;16405:17476:5:Cat Baghnakhs;16406:16444:15:Baghnakhs;16407:16441:5:Brass Baghnakhs;16410:16692:42:Poison Baghnakhs;16411:16445:15:Claws;16412:16688:35:Mythril Claws;16413:16697:70:Darksteel Claws;16414:17488:70:Cermet Claws;16416:17485:150:Dragon Claws;16417:16439:35:Poison Claws;16418:16425:70:Venom Claws;16419:16696:70:Patas;16420:17477:70:Bone Patas;16421:17489:150:Gold Patas;16422:17490:150:Tigerfangs>Feral Fangs;16423:17518:150:Manoples;16429:16438:15:Silence Baghnakhs;16430:17487:35:Acid Claws>Corrosive Claws;16431:17486:150:Stun Claws;16432:17484:150:Stun Jamadhars;16448:16492:5:Bronze Dagger;16449:16740:5:Brass Dagger;16450:16736:5:Dagger;16451:16738:15:Mythril Dagger;16452:17620:150:Misericorde;16453:17992:150:Orichalcum Dagger>Triton's Dagger;16454:16493:5:Blind Dagger;16455:16737:15:Baselard;16456:16752:35:Mythril Baselard>Fine Baselard;16457:16758:70:Darksteel Baselard;16458:16743:21:Poison Baselard>Python Baselard;16459:17607:35:Acid Baselard>Corrosive Baselard;16460:16749:15:Kris;16461:18022:150:Adaman Kris;16463:17990:35:Combat Caster's Dagger;16465:16491:5:Bronze Knife;16466:16614:5:Knife;16467:16739:35:Mythril Knife;16468:16751:85:Darksteel Knife;16469:17609:70:Cermet Knife;16470:17621:150:Gully;16471:16490:5:Blind Knife;16472:16742:15:Poison Knife;16473:16748:15:Kukri;16475:16750:35:Mythril Kukri;16476:16763:70:Darksteel Kukri;16477:17603:150:Cermet Kukri;16478:16489:15:Poison Kukri;16479:16494:35:Acid Kukri>Corrosive Kukri;16495:16508:5:Silence Dagger;16496:16741:15:Poison Dagger;16499:16761:70:Venom Kris;16501:17608:35:Acid Knife>Corrosive Knife;16502:16762:70:Venom Knife;16503:17600:150:Stun Knife;16505:17604:150:Venom Kukri;16506:17614:150:Stun Kukri;16507:16510:150:Venom Baselard;16512:16632:5:Bilbo;16513:16617:15:Tuck;16514:16618:150:Mailbreaker;16515:17632:150:Colichemarde;16516:17666:35:Junior Musketeer's Tuck;16517:16633:36:Degen;16518:16815:65:Mythril Degen;16519:16813:70:Schlaeger;16520:17656:150:Verdun;16521:17633:150:Rapier;16522:16823:35:Flame Degen;16523:16817:46:Holy Degen;16524:16803:63:Fleuret;16525:17634:150:Hornet Fleuret>Wasp Fleuret;16526:17635:150:Schwert;16527:16619:150:Epee;16528:16824:70:Bloody Rapier>Carnage Rapier;16529:17680:70:Musketeer's Sword;16530:16624:5:Xiphos;16531:16802:5:Brass Xiphos;16532:16608:22:Gladius>Gladiator;16535:16623:5:Bronze Sword;16536:16626:15:Iron Sword;16537:16635:35:Mythril Sword;16538:16811:70:Darksteel Sword;16539:16825:70:Cermet Sword;16541:17636:150:Jagdplaute;16542:17637:150:Wing Sword;16543:16621:15:Fire Sword>Flame Sword;16545:16634:39:Broadsword;16546:17638:150:Katzbalger;16547:17657:150:Anelace;16548:16620:150:Coral Sword>Merman's Sword;16549:16826:35:Divine Sword;16551:16801:5:Sapara;16552:16625:5:Scimitar;16553:16636:35:Tulwar;16554:17642:70:Hanger;16556:16827:70:Bloody Blade>Carnage Blade;16558:16615:37:Falchion;16559:16814:70:Darksteel Falchion>Crescent Sword;16560:17639:150:Cutlass;16562:17640:150:Platinum Cutlass;16564:16804:70:Flame Blade;16565:16627:5:Spatha;16566:16628:15:Longsword;16567:16800:70:Knight's Sword;16568:16612:70:Saber;16569:17641:150:Gold Sword;16571:17670:70:Temple Knight Army Sword;16572:16611:5:Bee Spatha;16576:16812:35:Hunting Sword>War Sword;16577:16828:70:Bastard Sword;16578:17645:150:Espadon;16579:17712:150:Kaskara;16581:16816:41:Holy Sword;16583:16638:5:Claymore;16584:16639:35:Mythril Claymore>Fine Claymore;16585:16933:70:Darksteel Claymore;16587:16598:150:Gold Algol;16588:16929:5:Flame Claymore>Burning Claymore;16589:16931:15:Two-handed Sword;16590:16932:35:Greatsword;16591:16616:70:Zweihander;16594:16928:15:Inferno Sword>Hellfire Sword;16595:16939:70:Ram-dao;16596:16941:150:Flamberge;16597:16955:150:Nagan;16600:16610:5:Wax Sword;16601:16948:35:Royal Swordsman's Blade;16609:17646:150:Bloody Sword>Carnage Sword;16640:16646:5:Bronze Axe;16641:16661:5:Brass Axe;16642:16666:16:Bone Axe;16643:16663:15:Battleaxe;16644:16665:35:Mythril Axe;16645:16677:70:Darksteel Axe;16649:16668:15:Bone Pick;16650:16664:35:War Pick;16651:16670:70:Mythril Pick;16652:16682:150:Darksteel Pick;16653:16685:150:Nadziak;16657:16671:35:Tabar;16658:16683:150:Darksteel Tabar;16659:17935:150:Tabarzin;16669:17931:35:Combat Caster's Axe;16694:17501:70:Tactician Magician's Hooks;16704:16716:5:Butterfly Axe;16705:16717:5:Greataxe;16706:16718:35:Heavy Axe;16707:18197:150:Bhuj;16709:16713:15:Inferno Axe>Hellfire Axe;16724:16725:70:Heavy Darksteel Axe>Massive Darksteel Axe;16730:16731:150:Colossal Axe;16732:16733:35:Bastokan Greataxe>Republic Greataxe;16759:16760:70:Darksteel Kris;16768:16778:5:Bronze Zaghnal;16769:16772:9:Brass Zaghnal;16770:16779:18:Zaghnal;16774:16781:15:Scythe;16775:16782:35:Mythril Scythe;16777:16791:150:Death Scythe;16789:16790:150:Darksteel Scythe;16794:16795:70:Bone Scythe;16796:16797:35:Mythril Zaghnal;16807:17674:35:Combat Caster's Scimitar;16810:17676:70:Tactician Magician's Espadon;16832:16862:5:Harpoon;16833:16859:5:Bronze Spear;16834:16864:5:Brass Spear;16835:16865:15:Spear;16836:16866:35:Halberd;16839:16874:87:Partisan;16840:16894:150:Ox Tongue;16841:16873:150:Wyvern Spear;16842:16875:150:Golden Spear;16845:16876:50:Lance;16846:16881:150:Bloody Lance>Carnage Lance;16847:16877:70:Mythril Lance;16848:16878:70:Darksteel Lance;16849:16879:150:Cermet Lance;16851:18072:70:Royal Knight Army Lance;16860:16880:70:Holy Lance;16861:16895:150:Ice Lance;16871:16872:70:Kamayari;16888:16889:70:Battle Fork;16890:16891:66:Obelisk Lance;16896:16914:5:Kunai;16900:16918:5:Wakizashi;16901:16921:35:Kodachi;16902:16922:35:Sakurafubuki;16903:16923:150:Kabutowari;16905:16926:35:Bokuto;16906:16925:15:Mokuto;16907:16927:15:Busuto;16908:17768:70:Yoto;16909:17769:150:Kororito;16910:17770:150:Mamushito;16915:16916:70:Hien;16919:16920:5:Shinobi-gatana;16946:16947:38:Windurstian Sword>Federation Sword;16950:16951:150:Mythril Heart;16957:16958:70:Faussar;16960:16978:5:Uchigatana;16962:16979:35:Ashura;16964:17803:150:Zanbato;16966:16981:5:Tachi;16967:16989:35:Mikazuki;16970:17800:35:Hosodachi;16972:17805:150:Kazaridachi;16973:16986:35:Homura;16975:17818:150:Kanesada;16982:16983:15:Nodachi;16984:16985:70:Jindachi;16988:17816:150:Kotetsu;17024:17137:5:Ash Club;17025:17139:15:Chestnut Club>Solid Club;17026:17033:15:Bone Cudgel;17027:17142:35:Oak Cudgel;17030:17408:35:Great Club;17034:17086:5:Bronze Mace;17035:17145:15:Mace;17036:17147:35:Mythril Mace;17037:17428:70:Darksteel Mace;17038:17460:150:Buzdygan;17039:17431:150:Platinum Mace;17041:17411:35:Holy Mace;17042:17144:5:Bronze Hammer;17043:17149:5:Brass Hammer;17044:17115:15:Warhammer;17045:17121:35:Maul;17046:17432:150:Darksteel Maul;17049:17087:5:Maple Wand;17050:17138:5:Willow Wand;17051:17140:15:Yew Wand;17052:17141:35:Chestnut Wand>Solid Wand;17053:17143:70:Rose Wand;17054:17427:70:Ebony Wand;17056:17433:150:Mythic Wand;17059:17111:5:Bronze Rod;17060:17146:15:Rod;17061:17409:35:Mythril Rod;17062:17410:35:Bone Rod;17063:17435:150:Darksteel Rod;17064:17459:150:Scepter;17065:17436:150:Platinum Rod;17080:17114:35:Holy Maul;17081:17148:5:Brass Rod;17085:17434:150:Holy Wand;17088:17123:5:Ash Staff;17089:17125:5:Holly Staff;17090:17126:15:Elm Staff;17091:17127:35:Oak Staff;17092:17520:70:Mahogany Staff>Heavy Staff;17095:17122:5:Ash Pole;17096:17124:15:Holly Pole;17097:17119:97:Elm Pole;17098:17120:35:Oak Pole;17099:17521:70:Mahogany Pole;17100:17525:150:Ebony Pole;17101:17526:150:Mythic Pole;17102:17568:150:Eight-sided Pole;17129:17539:70:Musketeer's Pole;17152:17175:5:Shortbow;17153:17176:5:Self Bow;17154:17172:15:Wrapped Bow;17155:17179:35:Composite Bow;17156:17182:70:Kaman;17157:17189:70:Rapid Bow;17160:17177:5:Longbow;17161:17178:15:Power Bow;17162:17180:15:Great Bow;17163:17181:35:Battle Bow;17164:17173:70:War Bow;17166:18682:150:Lamian Kaman;17193:17194:35:Shadow Bow;17195:17196:5:Windurstian Bow>Federation Bow;17197:17198:8:San D'Orian Bow>Kingdom Bow;17200:17201:150:Rosenbogen;17205:17206:150:Gendawa;17213:17214:150:Staurobow;17216:17228:5:Light Crossbow;17217:17225:5:Crossbow;17218:17229:15:Zamburak;17219:17226:70:Arbalest;17220:17227:70:Heavy Crossbow;17221:17233:150:Repeating Crossbow>Machine Crossbow;17222:18687:150:Hexagun;17236:17237:70:Leo Crossbow;17238:17239:16:Bastokan Crossbow>Republic Crossbow;17240:17241:70:Lightning Bow;17242:17243:150:Velocity Bow;17248:17254:15:Arquebus;17250:17261:70:Matchlock Gun;17251:17264:150:Hellfire;17252:18147:150:Culverin;17253:17269:70:Musketeer Gun;17257:17258:5:Bandit's Gun;17259:17260:15:Pirate's Gun;17262:17263:150:Corsair's Gun;17265:17266:15:Tanegashima;17267:17268:35:Negoroshiki;17280:17287:5:Boomerang;17281:17288:15:Wingedge;17282:18132:35:Combat Caster's Boomerang;17283:18134:35:Junior Musketeer's Chakram;17284:17289:15:Chakram;17285:17279:70:Moonring Blade;17286:17295:150:Rising Sun;17344:17369:5:Cornette;17345:17372:5:Flute;17347:17368:5:Piccolo;17348:17375:35:Traversiere;17350:17378:70:Angel's Flute;17351:17370:15:Gemshorn;17352:17371:35:Horn;17353:17373:5:Maple Harp;17354:17374:5:Harp;17355:17376:35:Rose Harp;17357:17833:70:Ebony Harp;17359:17834:150:Mythic Harp;17361:17377:70:Crumhorn;17362:17832:150:Shofar;17364:17837:150:Cythara Anglica;17424:17425:15:Spiked Club;17441:17442:15:Eremite's Wand;17444:17445:5:Windurstian Club>Federation Club;17448:17449:35:San D'Orian Mace>Kingdom Mace;17452:17453:15:Bastokan Hammer>Republic Hammer;17493:17494:5:Tropical Punches;17495:17496:5:San D'Orian Cesti>Kingdom Cesti;17497:17498:5:Windurstian Baghnakhs>Federation Baghnakhs;17499:17500:5:Bastokan Knuckles>Republic Knuckles;17505:17506:150:Narasimha's Cesti>Vishnu's Cesti;17512:17513:5:Hydro Baghnakhs;17514:17515:21:Hydro Claws;17516:17517:70:Hydro Patas;17523:17524:113:Quarterstaff>Footman's Staff;17533:17534:35:Whale Staff;17535:17536:61:Windurstian Pole>Federation Pole;17537:17538:52:Windurstian Staff>Federation Staff;17541:17542:5:Bastokan Staff>Republic Staff;17543:17544:70:Battle Staff;17545:17546:70:Fire Staff>Vulcan's Staff;17547:17548:70:Ice Staff>Aquilo's Staff;17549:17550:70:Wind Staff>Auster's Staff;17551:17552:70:Earth Staff>Terra's Staff;17553:17554:70:Thunder Staff>Jupiter's Staff;17555:17556:70:Water Staff>Neptune's Staff;17557:17558:70:Light Staff>Apollo's Staff;17559:17560:70:Dark Staff>Pluto's Staff;17561:17562:70:Revenging Staff;17569:17570:150:Iron-splitter;17590:17591:156:Primate Staff;17601:17602:150:Demon's Knife;17605:17606:15:Acid Dagger>Corrosive Dagger;17610:17611:70:Bone Knife;17612:17613:70:Beetle Knife;17628:17629:150:Behemoth Knife;17630:17631:15:Hawker's Knife;17660:17663:70:Kilij;17672:17673:35:Bastokan Sword>Republic Sword;17678:17679:7:San D'Orian Sword>Kingdom Sword;17686:17687:5:Spark Bilbo;17688:17689:66:Spark Degen;17690:17691:150:Spark Rapier;17701:17702:35:Shotel;17713:17714:150:Macuahuitl;17724:17725:150:Darksteel Kilij;17727:17728:150:Adaman Kilij;17729:17730:150:Vermin Slayer>Insect Slayer;17731:17732:150:Aquan Slayer>Marine Slayer;17733:17734:150:Dragon Slayer>Wyrm Slayer;17735:17736:150:Demon Slayer>Devil Slayer;17739:17740:15:Steel Kilij;17746:17747:70:Cermet Kilij;17776:17777:15:Hibari;17778:17779:70:Muketsu;17780:17781:10:Kyofu;17782:17783:35:Reppu;17784:17785:70:Keppu;17795:17796:70:Sai;17835:17836:15:San D'Orian Horn>Kingdom Horn;17849:17850:150:Hellish Bugle;17929:17930:5:Bastokan Axe>Republic Axe;17942:17943:15:Tomahawk;17968:18531:35:Veldt Axe;17972:17973:35:San D'Orian Dagger>Kingdom Dagger;17974:17975:15:Bastokan Dagger>Republic Dagger;17976:17977:15:Windurstian Knife>Federation Knife;17978:17979:35:Windurstian Kukri>Federation Kukri;17984:17985:5:Spark Dagger;17986:17987:35:Spark Baselard;17988:17989:70:Spark Kris;18023:18024:150:Jambiya;18030:18031:150:Khimaira Jambiya>Amir Jambiya;18032:18033:150:Adder Jambiya;18036:18037:35:Windurstian Scythe>Federation Scythe;18038:18039:32:Bastokan Scythe>Republic Scythe;18050:18051:70:Mandibular Sickle>Antlion Sickle;18054:18055:70:Ivory Sickle;18058:18059:150:Orichalcum Scythe>Triton's Scythe;18068:18069:15:San D'Orian Spear>Kingdom Spear;18070:18071:35:San D'Orian Halberd>Kingdom Halberd;18076:18077:5:Spark Spear;18078:18079:52:Spark Lance;18080:18081:70:Spark Fork;18082:18083:150:Barchha;18093:18094:70:Couse;18105:18106:150:Orichalcum Lance>Triton's Lance;18110:18111:150:Mezraq;18115:18116:150:Engetsuto;18118:18119:70:Dark Mezraq;18123:18124:150:Thalassocrat;18129:18130:150:Dabo;18142:18143:150:Shigeto Bow;18168:18169:150:Imperial Egg>Tsar's Egg;18200:18201:14:Hydro Axe;18202:18203:35:Hydro Cutter;18204:18205:70:Hydro Chopper;18207:18208:35:Kheten;18214:18215:35:Voulge;18218:18219:70:Leucous Voulge;18223:18224:150:Toporok;18226:18227:70:Darksteel Voulge;18353:18354:70:Adargas;18362:18363:70:Sainti;18366:18367:9:Gust Claymore;18368:18369:35:Gust Sword;18370:18371:150:Gust Tongue;18375:18376:35:Falx;18382:18383:70:Darksteel Falx;18405:18406:150:Jadagna;18413:18414:150:Hirenjaku;18420:18421:150:Hayabusa;18423:18424:150:Izayoi;18431:18432:150:Butachi;18439:18440:150:Shirogatana;18482:18483:150:Amood;18489:18490:150:Dark Amood;18495:18496:150:Wootz Amood;18506:18509:35:Tewhatewha;18606:18615:35:Passaddhi Staff;18611:18616:35:Qi Staff;18695:18701:150:Cerberus Bow;18704:18705:35:Darksteel Hexagun;18708:18709:150:Snakeeye;18710:18711:70:Seadog Gun;18715:18716:17:Mars's Hexagun;18743:18744:150:Darksteel Sainti;18745:18746:150:Adaman Sainti>Gem Sainti;18748:18749:150:Hades Sainti;18750:18751:70:Black Adargas;18757:18758:70:Gnole Sainti;18766:18772:35:Tyro Katars;18769:18773:150:Severus Claws;18848:18849:150:Brass Jadagna;18858:18860:150:Flanged Mace;18868:18869:5:Lady Bell;18873:18874:150:Brise-os;18941:18942:150:Naigama;18956:18959:5:Serpette;18957:18960:70:Smiting Scythe;19009:19010:8:Brass Grip;19013:19014:35:Mythril Grip;19019:19020:75:Platinum Grip;19046:19047:86:Reaver Grip;19103:19104:70:Darksteel Jambiya;19105:19106:15:Thug's Jambiya;19119:19127:15:Ranging Knife;19151:19152:150:Bahadur;19206:19207:150:Silver Cassandra>Great Cassandra;19224:19225:7:Musketoon;19226:19227:150:Blunderbuss;19231:19241:35:Tracker's Bow;19276:19281:35:Midare;20783:20784:150:Uruz Blade;21923:21924:5:Debahocho",geologist="11579:11580:150:Fylgja Torque;11581:11582:150:Ire Torque;11583:11584:150:Lemegeton Medallion;13075:13060:5:Feather Collar;13076:13061:15:Fang Necklace>Spike Necklace;13079:13131:150:Darksteel Gorget;13080:13065:35:Gorget;13081:13069:5:Leather Gorget;13082:13059:15:Chain Gorget>Fine Gorget;13083:13066:15:Chain Choker>Red Choker;13084:13067:70:Mythril Gorget>Noble's Gorget;13085:13068:15:Hemp Gorget;13087:13130:150:Jeweled Collar;13088:13133:150:Darksteel Nodowa;13089:13070:15:Wolf Gorget;13090:13062:16:Beetle Gorget>Green Gorget;13091:13063:35:Carapace Gorget>Blue Gorget;13092:13132:150:Coeurl Gorget>Torama Gorget;13097:13162:150:Brisingamen;13108:13123:70:Coral Gorget>Merman's Gorget;13111:13124:70:Nodowa;13125:13126:70:Torque;13280:13281:35:Sniper's Ring;13282:13283:5:Saintly Ring;13284:13285:5:Eremite's Ring;13304:14617:150:Nimble Ring;13305:14618:150:Triumph Ring;13306:14619:150:Omniscient Ring;13307:14620:150:Adroit Ring;13308:14621:150:Communion Ring;13309:14622:150:Robust Ring;13310:14623:150:Hades Ring;13311:14624:150:Heavens Ring;13312:13406:150:Coral Earring>Merman's Earring;13313:13314:5:Shell Earring;13315:13372:35:Gold Earring;13316:13397:70:Platinum Earring;13317:13388:35:Pearl Earring>Loyalty Earring;13318:13412:150:Topaz Earring>Robust Earring;13319:13381:35:Peridot Earring>Alacrity Earring;13320:13387:35:Black Earring>Aura Earring;13321:13362:15:Bone Earring;13322:13361:35:Wing Earring>Drone Earring;13323:13326:15:Beetle Earring;13324:13363:35:Tortoise Earring;13325:13369:70:Fang Earring>Spike Earring;13327:13370:5:Silver Earring;13328:13371:15:Mythril Earring;13329:13434:150:Orichalcum Earring>Triton Earring;13330:13373:6:Tourmaline Earring>Reflex Earring;13331:13374:6:Sardonyx Earring>Courage Earring;13332:13375:6:Clear Earring>Knowledge Earring;13333:13376:6:Amethyst Earring>Balance Earring;13334:13377:6:Lapis Lazuli Earring>Tranquility Earring;13335:13378:6:Amber Earring>Stamina Earring;13336:13379:5:Onyx Earring>Energy Earring;13337:13380:5:Opal Earring>Hope Earring;13338:13382:35:Blood Earring>Puissance Earring;13339:13383:35:Goshenite Earring>Wisdom Earring;13340:13384:35:Ametrine Earring>Deft Earring;13341:13385:35:Turquoise Earring>Solace Earring;13342:13386:35:Sphene Earring>Verve Earring;13343:13389:70:Green Earring>Celerity Earring;13344:13390:70:Sun Earring>Victory Earring;13345:13391:70:Zircon Earring>Genius Earring;13346:13392:70:Purple Earring>Grace Earring;13347:13393:70:Aquamarine Earring>Serenity Earring;13348:13394:70:Yellow Earring>Vigor Earring;13349:13395:70:Night Earring>Mana Earring;13350:13396:70:Moon Earring>Allure Earring;13351:13407:150:Emerald Earring>Nimble Earring;13352:13408:150:Ruby Earring>Triumph Earring;13353:13409:150:Diamond Earring>Omniscient Earring;13354:13410:150:Spinel Earring>Adroit Earring;13355:13411:150:Sapphire Earring>Communion Earring;13356:13413:150:Death Earring>Hades Earring;13357:13414:150:Angel's Earring>Heavens Earring;13373:14688:5:Reflex Earring;13374:14689:5:Courage Earring;13375:14690:5:Knowledge Earring;13376:14691:5:Balance Earring;13377:14692:5:Tranquility Earring;13378:14693:5:Stamina Earring;13379:14694:5:Energy Earring;13380:14695:5:Hope Earring;13381:14696:35:Alacrity Earring;13382:14697:35:Puissance Earring;13383:14698:35:Wisdom Earring;13384:14699:35:Deft Earring;13385:14700:35:Solace Earring;13386:14701:35:Verve Earring;13387:14702:35:Aura Earring;13388:14703:35:Loyalty Earring;13389:14704:70:Celerity Earring;13390:14705:70:Victory Earring;13391:14706:70:Genius Earring;13392:14707:70:Grace Earring;13393:14708:70:Serenity Earring;13394:14709:70:Vigor Earring;13395:14710:70:Mana Earring;13396:14711:70:Allure Earring;13407:14712:150:Nimble Earring;13408:14713:150:Triumph Earring;13409:14714:150:Omniscient Earring;13410:14715:150:Adroit Earring;13411:14716:150:Communion Earring;13412:14717:150:Robust Earring;13413:14718:150:Hades Earring;13414:14719:150:Heavens Earring;13417:13418:70:Eris' Earring;13441:13500:15:Bone Ring;13442:13494:5:Shell Ring;13443:13528:5:Opal Ring>Hope Ring;13444:13522:5:Sardonyx Ring>Courage Ring;13445:13520:35:Gold Ring;13446:13519:15:Mythril Ring;13447:13498:70:Platinum Ring;13448:13304:150:Emerald Ring>Nimble Ring;13449:13305:150:Ruby Ring>Triumph Ring;13450:13306:150:Diamond Ring>Omniscient Ring;13451:13307:150:Spinel Ring>Adroit Ring;13452:13308:150:Sapphire Ring>Communion Ring;13453:13309:150:Topaz Ring>Robust Ring;13454:13492:5:Copper Ring;13455:13504:150:Coral Ring>Merman's Ring;13456:13518:5:Silver Ring;13457:13501:15:Beetle Ring;13458:13513:70:Scorpion Ring;13459:13502:35:Horn Ring;13460:13556:150:Behemoth Ring;13461:13503:35:Carapace Ring;13462:13310:150:Death Ring>Hades Ring;13463:13311:150:Angel's Ring>Heavens Ring;13464:13545:70:Demon's Ring;13465:13493:5:Brass Ring;13466:14616:150:Orichalcum Ring>Triton Ring;13467:14627:150:Dragon Ring;13468:13521:5:Tourmaline Ring>Reflex Ring;13469:13499:5:Leather Ring;13470:13523:5:Clear Ring>Knowledge Ring;13471:13524:5:Amethyst Ring>Balance Ring;13472:13525:5:Lapis Lazuli Ring>Tranquility Ring;13473:13526:5:Amber Ring>Stamina Ring;13474:13527:5:Onyx Ring>Energy Ring;13476:13529:35:Peridot Ring>Alacrity Ring;13477:13530:35:Garnet Ring>Puissance Ring;13478:13531:35:Goshenite Ring>Wisdom Ring;13479:13532:35:Ametrine Ring>Deft Ring;13480:13533:35:Turquoise Ring>Solace Ring;13481:13534:35:Sphene Ring>Verve Ring;13482:13535:35:Black Ring>Aura Ring;13483:13536:35:Pearl Ring>Loyalty Ring;13484:13537:70:Jadeite Ring>Celerity Ring;13485:13538:70:Sun Ring>Victory Ring;13486:13539:70:Zircon Ring>Genius Ring;13487:13540:70:Fluorite Ring>Grace Ring;13488:13541:70:Aquamarine Ring>Serenity Ring;13489:13542:70:Chrysoberyl Ring>Vigor Ring;13490:13543:70:Painite Ring>Mystic Ring;13491:13544:70:Moon Ring>Allure Ring;13521:14592:5:Reflex Ring;13522:14593:5:Courage Ring;13523:14594:5:Knowledge Ring;13524:14595:5:Balance Ring;13525:14596:5:Tranquility Ring;13526:14597:5:Stamina Ring;13527:14598:5:Energy Ring;13528:14599:5:Hope Ring;13529:14600:35:Alacrity Ring;13530:14601:35:Puissance Ring;13531:14602:35:Wisdom Ring;13532:14603:35:Deft Ring;13533:14604:35:Solace Ring;13534:14605:35:Verve Ring;13535:14606:35:Aura Ring;13536:14607:35:Loyalty Ring;13537:14608:70:Celerity Ring;13538:14609:70:Victory Ring;13539:14610:70:Genius Ring;13540:14611:70:Grace Ring;13541:14612:70:Serenity Ring;13542:14613:70:Vigor Ring;13543:14614:70:Mystic Ring;13544:14615:70:Allure Ring;13546:13547:70:Hard Leather Ring>Tiger Ring;14720:14721:15:Morion Earring;14722:14723:35:Pigeon Earring;14725:14726:70:Melody Earring;14727:14728:70:Phantom Earring;15539:15540:150:Orochi Nodowa;15771:15772:150:Shining Ring>Scintillant Ring;15780:15781:150:Cerberus Ring;15788:15789:150:Marid Ring;15801:15802:35:Tigereye Ring>Feral Ring;15803:15804:150:Crimson Ring>Harmonius Ring;15805:15806:150:Star Ring>Celestial Ring;15811:15812:150:Wivre Ring;15813:15814:70:Trumpet Ring>Nereid Ring;15815:15816:150:Ladybug Ring;15836:15837:35:Smilodon Ring;15849:15855:150:Krousis Ring;15991:15992:150:Star Earring>Celestial Earring;15993:15994:150:Crimson Earring>Harmonius Earring;15996:15997:150:Ladybug Earring;16009:16010:150:Pennon Earring;16052:16053:150:Incubus Earring;16261:16262:35:Mohbwa Scarf;16263:16264:70:Beak Necklace;16265:16266:150:Wivre Gorget;16281:16282:7:Buffoon's Collar;16301:16304:15:Focus Collar",tanner="10647:10648:8:Areion Boots;11310:11311:18:Argent Coat>Platino Coat;11340:11348:18:Salutary Robe;11341:11349:35:Vivacity Coat;11344:11350:75:Styrne Byrnie;11345:11351:75:Alacer Aketon;11346:11352:75:Vela Justaucorps;11347:11353:75:Menetrier's Alb;11372:11373:35:Junrenshi Habaki>Seirenshi Habaki;11374:11375:75:Junhanshi Habaki>Seihanshi Habaki;11379:11380:75:Hermes' Sandals;11407:11412:8:Mettle Leggings;11495:11498:35:Zeal Cap;11530:11539:8:Exactitude Mantle;11532:11540:35:Accura Cape;11535:11541:75:Fowler's Mantle;11537:11542:35:Kinesis Mantle;12435:13859:75:Coral Visor;12436:13860:75:Dragon Mask;12437:13944:75:Gavial Mask;12440:12542:3:Leather Bandana;12441:12480:8:Lizard Helm;12442:13824:13:Studded Bandana>Strong Bandana;12443:12481:18:Cuir Bandana;12444:13835:35:Raptor Helm>Dino Helm;12445:13938:75:Dusk Mask;12446:13861:75:Tiger Helm>Feral Helm;12447:13862:75:Coeurl Mask>Torama Mask;12451:12482:35:Scorpion Mask;12453:13864:75:Coral Cap>Merman's Cap;12454:13826:8:Bone Mask;12455:13827:8:Beetle Mask;12456:12534:3:Hachimaki;12457:12537:8:Cotton Hachimaki;12458:12539:8:Soil Hachimaki;12460:13844:35:Shinobi Hachigane;12464:12471:4:Headgear;12465:12535:8:Cotton Headgear>Great Headgear;12466:12538:18:Red Cap;12467:12541:79:Wool Cap;12468:13866:75:Green Beret;12469:13867:75:War Beret;12474:12479:9:Wool Hat;12475:13834:18:Velvet Hat>Mage's Hat;12476:13843:35:Silk Hat;12478:13905:35:Tactician Magician's Hat;12498:12536:3:Cotton Headband>Erudite's Headband;12499:12540:18:Flax Headband>Alluring Headband;12503:13851:35:Silk Headband;12504:13858:75:Rainbow Headband>Prism Headband;12505:13825:3:Bone Hairpin;12506:13836:4:Shell Hairpin;12507:13828:8:Horn Hairpin;12508:13850:35:Coral Hairpin>Merman's Hairpin;12563:13761:87:Coral Scale Mail;12564:13762:75:Dragon Mail;12565:13747:75:Gavial Mail;12568:12599:3:Leather Vest;12569:13697:8:Lizard Jerkin>Fine Jerkin;12570:13707:54:Studded Vest>Strong Vest;12571:13709:18:Cuir Bouilli;12572:13727:129:Raptor Jerkin>Dino Jerkin;12573:14391:75:Dusk Jerkin;12574:13763:177:Tiger Jerkin>Feral Jerkin;12575:13764:174:Coeurl Jerkin>Torama Jerkin;12579:13734:35:Scorpion Harness;12581:13766:102:Coral Harness>Merman's Harness;12582:13716:8:Bone Harness;12583:13717:8:Beetle Harness;12584:12668:3:Kenpogi;12585:12624:8:Cotton Dogi;12586:12671:84:Soil Gi;12588:13733:71:Shinobi Gi;12592:12591:3:Doublet;12593:12669:59:Cotton Doublet>Great Doublet;12594:12625:99:Gambison;12595:13696:74:Wool Gambison;12596:12628:75:Battle Jupon;12597:13771:75:War Aketon;12600:12615:3:Robe;12601:12626:3:Linen Robe;12602:12627:64:Wool Robe;12603:13726:18:Velvet Robe>Mage's Robe;12604:12652:79:Silk Coat;12605:13774:75:Noble's Tunic>Aristocrat's Coat;12606:14362:35:Tactician Magician's Coat;12608:12616:3:Tunic;12609:13725:32:Black Tunic>Mage's Tunic;12610:12670:18:Cloak;12611:12651:43:White Cloak;12612:13777:137:Silk Cloak;12614:14354:18:Combat Caster's Cloak;12617:13770:75:War Shinobi Gi;12618:14442:75:Yasha Samue;12621:12589:75:Scorpion Breastplate;12691:13990:75:Coral Finger Gauntlets;12692:13991:75:Dragon Finger Gauntlets;12693:14829:75:Gavial Finger Gauntlets;12696:12784:3:Leather Gloves;12697:12785:8:Lizard Gloves>Fine Gloves;12698:12786:8:Studded Gloves>Strong Gloves;12699:12787:18:Cuir Gloves;12700:12795:35:Raptor Gloves>Dino Gloves;12701:14825:75:Dusk Gloves;12702:13992:75:Tiger Gloves>Feral Gloves;12703:13993:75:Coeurl Gloves>Torama Gloves;12707:13956:35:Scorpion Mittens;12709:13995:75:Coral Mittens>Merman's Mittens;12710:12788:8:Bone Mittens;12711:12789:8:Beetle Mittens;12712:12774:3:Tekko;12713:12777:8:Cotton Tekko;12714:12781:8:Soil Tekko;12716:13955:35:Shinobi Tekko;12720:12773:3:Gloves;12721:12776:25:Cotton Gloves>Great Gloves;12722:12779:56:Bracers;12723:12783:35:Wool Bracers;12724:13997:75:Battle Bracers;12725:13998:75:War Gloves;12728:12744:3:Cuffs;12729:12778:3:Linen Cuffs;12730:12782:8:Wool Cuffs;12731:12793:18:Velvet Cuffs>Mage's Cuffs;12732:13954:38:Silk Cuffs;12733:13999:75:Noble's Mitts>Aristocrat's Mitts;12734:14049:35:Tactician Magician's Cuffs;12736:12775:3:Mitts;12737:13953:8:White Mitts;12738:12780:42:Linen Mitts;12739:12794:35:Black Mitts>Mage's Mitts;12740:14000:75:Silk Mitts;12743:14047:18:Combat Caster's Mitts;12751:12717:75:Scorpion Gauntlets;12819:14230:75:Coral Cuisses;12820:14231:75:Dragon Cuisses;12821:14313:75:Gavial Cuisses;12824:12908:3:Leather Trousers;12825:12909:8:Lizard Trousers>Fine Trousers;12826:12910:50:Studded Trousers>Strong Trousers;12827:12911:22:Cuir Trousers;12828:12919:51:Raptor Trousers>Dino Trousers;12829:14213:35:Beak Trousers;12830:14232:83:Tiger Trousers>Feral Trousers;12831:14233:75:Coeurl Trousers>Torama Trousers;12834:12912:8:Bone Subligar;12835:12913:8:Beetle Subligar;12837:12914:18:Carapace Subligar;12838:14208:35:Scorpion Subligar;12840:12899:3:Sitabaki;12841:12902:8:Cotton Sitabaki;12842:12905:13:Soil Sitabaki;12844:12925:51:Shinobi Hakama;12847:15398:75:Yasha Hakama;12848:12896:3:Brais;12849:12900:8:Cotton Brais>Great Brais;12850:12903:53:Hose;12851:12907:35:Wool Hose;12852:14237:76:Battle Hose;12853:14238:75:War Brais;12856:12897:3:Slops;12857:12901:3:Linen Slops;12858:12906:10:Wool Slops;12859:12918:18:Velvet Slops>Mage's Slops;12860:12927:35:Silk Slops;12861:14239:75:Noble's Slacks>Aristocrat's Slacks;12862:14277:35:Tactician Magician's Slops;12864:12898:3:Slacks;12865:12917:8:Black Slacks>Mage's Slacks;12866:12904:18:Linen Slacks;12867:12926:35:White Slacks;12868:14240:75:Silk Slacks;12870:14275:18:Combat Caster's Slacks;12878:14235:75:Coral Subligar>Merman's Subligar;12879:14307:75:Dusk Trousers;12880:14279:75:Ogre Trousers;12947:14106:75:Coral Greaves;12948:14107:75:Dragon Greaves;12949:14194:79:Gavial Greaves;12952:12971:3:Leather Highboots;12953:13038:11:Lizard Ledelsens>Fine Ledelsens;12954:13039:8:Studded Boots>Strong Boots;12955:13041:18:Cuir Highboots;12956:13049:35:Raptor Ledelsens>Dino Ledelsens;12957:14188:75:Dusk Ledelsens;12958:14108:75:Tiger Ledelsens>Feral Ledelsens;12959:14109:75:Coeurl Ledelsens>Torama Ledelsens;12963:14083:35:Scorpion Leggings;12965:14111:75:Coral Leggings>Merman's Leggings;12966:13042:8:Bone Leggings;12967:13043:16:Beetle Leggings;12968:13031:3:Kyahan;12969:13033:8:Cotton Kyahan;12970:13035:11:Soil Kyahan;12972:14082:35:Shinobi Kyahan;12976:13030:3:Gaiters;12977:13032:20:Cotton Gaiters>Great Gaiters;12978:13034:18:Socks;12979:13036:35:Wool Socks;12980:14104:35:Battle Boots;12981:14113:75:War Boots;12984:12983:3:Ash Clogs;12985:12991:3:Holly Clogs;12986:13022:8:Chestnut Sabots;12987:13023:18:Ebony Sabots;12988:14081:35:Pigaches;12989:14114:75:Noble's Pumps>Aristocrat's Pumps;12990:14157:35:Tactician Magician's Pigaches;12992:13037:3:Solea;12993:13048:8:Sandals>Mage's Sandals;12994:13040:18:Shoes;12995:13050:35:Moccasins;12996:14115:75:Silk Pumps;12998:14155:18:Combat Caster's Shoes;13002:15336:75:Yasha Sune-ate;13192:13210:3:Leather Belt;13193:13191:8:Lizard Belt;13194:13240:3:Warrior's Belt;13195:13219:8:Magic Belt;13197:13239:75:Koenigs Belt>Kaiser Belt;13198:13232:18:Swordbelt;13199:13226:3:Blood Stone;13200:13214:18:Waistbelt;13203:13225:8:Barbarian's Belt>Brave Belt;13204:13190:3:Heko Obi;13205:13224:8:Silver Obi;13206:13233:18:Gold Obi;13207:13234:35:Brocade Obi;13208:13235:75:Rainbow Obi>Prism Obi;13212:13188:75:Tarutaru Sash>Star Sash;13220:13277:35:Royal Knight's Belt;13249:13250:75:Sonic Belt;13271:13272:18:Corsette;13273:13274:55:Twinthread Obi;13275:13276:75:Arachne Obi;13568:13833:3:Scarlet Ribbon>Noble's Ribbon;13570:13575:18:Ram Mantle;13571:13609:8:Wolf Mantle;13577:13610:18:Black Cape;13578:13626:75:Blue Cape;13579:13620:35:Jester's Cape;13583:13605:3:Cape;13584:13601:8:Cotton Cape;13585:13618:18:White Cape;13586:13611:18:Red Cape;13587:13627:75:Rainbow Cape>Prism Cape;13588:13600:8:Dhalmel Mantle;13589:13602:144:Tiger Mantle>Feral Mantle;13590:13854:35:Green Ribbon;13591:13604:35:Behemoth Mantle;13592:13608:8:Lizard Mantle;13593:13612:35:Raptor Mantle>Dino Mantle;13594:13599:3:Rabbit Mantle;13595:13603:142:Coeurl Mantle>Torama Mantle;13597:13621:35:Beak Mantle;13629:13630:119:Peace Cape;13631:13632:8:Nomad's Mantle;13633:13634:117:Empowering Mantle;13635:13636:62:Cavalier's Mantle;13637:13638:104:Gaia Mantle;13639:13640:18:Aurora Mantle;13641:13642:75:Black Mantle;13643:13644:73:Sarcenet Cape>Midnight Cape;13645:13646:75:Amemet Mantle;13649:13650:171:Taffeta Cape;13651:13652:75:Cheviot Cape>Umbra Cape;13653:13654:75:Desert Mantle;13656:13657:75:Errant Cape>Mahatma Cape;13698:13701:35:Beak Helm;13699:13739:35:Beak Jerkin;13700:13960:35:Beak Gloves;13702:14088:35:Beak Ledelsens;13703:13710:18:Brigandine Armor;13704:13907:75:Ogre Mask;13705:14366:75:Ogre Jerkin;13706:14057:75:Ogre Gloves;13708:14159:75:Ogre Ledelsens;13711:13829:18:Carapace Mask;13712:13714:18:Carapace Harness;13713:12790:18:Carapace Mittens;13715:13044:18:Carapace Leggings;13719:14358:18:Royal Squire's Robe;13720:14360:35:Royal Knight's Cloak;13721:14356:18:Iron Musketeer's Gambison;13740:13741:50:Byrnie;13742:13743:73:Aketon;13744:13745:35:Justaucorps;13748:13749:35:Vermillion Cloak>Royal Cloak;13750:13751:18:Linen Doublet;13752:13753:74:Wool Doublet;13754:13755:35:Black Cotehardie>Flora Cotehardie;13767:13768:78:Demon's Harness;13772:13773:75:Bloody Aketon>Carnage Aketon;13775:13776:75:Blue Cotehardie;13779:13780:75:Black Cloak>Demon's Cloak;13789:13790:76:Carapace Breastplate;13795:13802:75:Arhat's Gi;13796:13797:18:Bishop's Robe;13798:13799:43:Gaia Doublet;13800:13801:100:Master's Gi;13806:13807:48:Vagabond's Tunica>Nomad's Tunica;13808:13809:11:Fisherman's Tunica>Angler's Tunica;13810:13811:24:Chocobo Jack Coat>Rider's Jack Coat;13814:13815:35:Austere Robe>Penance Robe;13816:13817:125:Narasimha's Vest>Vishnu's Vest;13846:12461:75:Scorpion Helm;13878:13879:75:Carapace Helm;13881:13886:75:Arhat's Jinpachi;13882:13883:18:Corsair's Hat;13884:13885:35:Jester's Headband>Juggler's Headband;13895:13896:3:San D'Orian Bandana>Kingdom Bandana;13901:13902:13:Windurstian Hachimaki>Federation Hachimaki;13903:13904:18:Windurstian Headgear>Federation Headgear;13910:13949:75:Roshi Jinpachi;13918:13919:75:Tiger Mask>Feral Mask;13920:13921:75:Wyvern Helm;13922:13923:75:Demon Helm;13925:13926:75:Rasetsu Jinpachi;13929:13930:75:Errant Hat>Mahatma Hat;13931:13932:18:Lilac Corsage>Gala Corsage;13936:13937:75:Dragon Cap;13939:13940:35:Austere Hat>Penance Hat;13942:13943:75:Panther Mask;13950:13951:75:Elite Beret;13957:14882:75:Yasha Tekko;13981:13982:35:Turtle Bangles;13987:13988:35:Coral Bangles>Merman's Bangles;14008:14009:75:Carapace Gauntlets;14023:14028:75:Arhat's Tekko;14024:14025:8:Devotee's Mitts;14026:14027:35:Hailstorm Tekko;14037:14038:3:San D'Orian Gloves>Kingdom Gloves;14043:14044:8:Windurstian Tekko>Federation Tekko;14045:14046:18:Windurstian Gloves>Federation Gloves;14053:14054:8:Trader's Cuffs>Baron's Cuffs;14055:14056:75:Unicorn Mittens;14067:14074:75:Tarasque Mitts;14068:14069:20:Vagabond's Gloves>Nomad's Gloves;14070:14071:14:Fisherman's Gloves>Angler's Gloves;14072:14073:3:Chocobo Gloves>Rider's Gloves;14078:14079:75:Errant Cuffs>Mahatma Cuffs;14116:14125:18:Opaline Boots>Ceremonial Boots;14129:14136:75:Arhat's Sune-ate;14130:14131:94:Wulong Shoes;14132:14133:8:Winged Boots;14134:14135:10:Air Solea;14145:14146:20:San D'Orian Boots>Kingdom Boots;14149:14150:19:San D'Orian Clogs>Kingdom Clogs;14151:14152:8:Windurstian Kyahan>Federation Kyahan;14153:14154:18:Windurstian Gaiters>Federation Gaiters;14164:14165:18:Inferno Sabots;14166:14167:75:Desert Boots;14169:14170:19:Vagabond's Boots>Nomad's Boots;14171:14172:7:Fisherman's Boots>Angler's Boots;14173:14174:10:Chocobo Boots>Rider's Boots;14176:14177:11:Field Boots>Worker Boots;14178:14179:75:Rasetsu Sune-ate;14182:14183:75:Errant Pigaches>Mahatma Pigaches;14186:14187:75:Dragon Leggings;14189:14190:35:Austere Sabots>Penance Sabots;14191:14192:75:Heroic Boots;14196:14197:75:Dance Shoes;14249:14250:18:Opaline Hose>Ceremonial Hose;14253:14256:75:Arhat's Hakama;14254:14255:35:Master's Sitabaki;14265:14266:8:San D'Orian Trousers>Kingdom Trousers;14269:14270:33:Windurstian Sitabaki>Federation Sitabaki;14271:14272:18:Windurstian Brais>Federation Brais;14273:14274:3:Windurstian Slops>Federation Slops;14284:14285:75:Northern Jerkin>Tundra Jerkin;14288:14289:133:Clown's Subligar;14290:14291:28:Vagabond's Hose>Nomad's Hose;14292:14293:26:Fisherman's Hose>Angler's Hose;14294:14295:11:Chocobo Hose>Rider's Hose;14297:14298:3:Field Hose>Worker Hose;14299:14300:75:Rasetsu Hakama;14301:14302:75:Errant Slops>Mahatma Slops;14305:14306:75:Dragon Subligar;14310:14311:35:Austere Slops>Penance Slops;14315:14316:75:Sha'ir Seraweels>Sheikh Seraweels;14317:14318:75:Barone Cosciales>Conte Cosciales;14319:14320:75:Bison Kecks>Brave's Kecks;14321:14322:75:Igqira Lappas>Genie Lappas;14323:14333:8:Noct Brais;14325:14328:8:Seer's Slacks;14326:14330:21:Garish Slacks>Rubious Slacks;14327:14331:8:Shade Tights;14344:14345:3:San D'Orian Vest>Kingdom Vest;14348:14349:3:San D'Orian Tunic>Kingdom Tunic;14350:14351:8:Windurstian Gi>Federation Gi;14352:14353:72:Windurstian Doublet>Federation Doublet;14372:14373:146:Cardinal Vest>Bachelor Vest;14374:14375:3:Field Tunica>Worker Tunica;14376:14377:75:Rasetsu Samue;14380:14381:75:Errant Houppelande>Mahatma Houppelande;14384:14385:18:Opaline Dress>Ceremonial Dress;14389:14390:75:Dragon Harness;14418:14419:75:Bison Jacket>Brave's Jacket;14420:14421:75:Igqira Weskit>Genie Weskit;14422:14434:8:Noct Doublet;14424:14427:8:Seer's Tunic;14425:14432:47:Garish Tunic>Rubious Tunic;14426:14433:8:Shade Harness;14436:14438:75:Blessed Bliaut;14440:14441:148:Chasuble;14446:14447:8:Trader's Saio>Baron's Saio;14448:14449:75:Unicorn Harness;14498:14499:104:Crow Jupon>Raven Jupon;14524:14528:35:Sipahi Jawshan>Abtal Jawshan;14526:14529:64:Jaridah Peti>Akinji Peti;14537:14538:75:Hydra Mail;14539:14540:75:Kyudogi;14542:14543:91:Silken Coat>Magi Coat;14544:14545:75:Corselet;14566:14567:75:Khimaira Jacket>Stout Jacket;14571:14572:75:Tabin Jupon;14817:14818:6:Field Gloves>Worker Gloves;14819:14820:75:Rasetsu Tekko;14823:14824:75:Dragon Mittens;14826:14827:35:Austere Cuffs>Penance Cuffs;14846:14847:75:Sha'ir Gages>Sheikh Gages;14850:14851:75:Bison Wristbands>Brave's Wristbands;14852:14853:75:Igqira Manillas>Genie Manillas;14854:14865:8:Noct Gloves;14856:14859:8:Seer's Mitts;14857:14861:25:Garish Mitts>Rubious Mitts;14858:14862:8:Shade Mittens;14875:14877:75:Blessed Mitts;14880:14881:101:Wise Gloves;14907:14908:35:Crow Bracers>Raven Bracers;14932:14938:35:Sipahi Dastana>Abtal Dastanas;14941:14942:97:Marid Mittens;14949:14950:83:Hydra Finger Gauntlets;14955:14956:35:Silken Cuffs>Magi Cuffs;14981:14982:75:Khimaira Wristbands>Stout Wristbands;14993:14994:75:Tabin Bracers;15053:15058:8:Combat Mittens;15055:15059:75:Finesse Gloves;15153:15154:75:Sha'ir Turban>Sheikh Turban;15157:15158:75:Bison Warbonnet>Brave's Warbonnet;15159:15160:75:Igqira Tiara>Genie Tiara;15161:15172:29:Noct Beret;15163:15166:8:Seer's Crown;15164:15168:26:Garish Crown>Rubious Crown;15165:15169:8:Shade Tiara;15190:15191:75:Wise Cap;15207:15208:8:Trader's Chapeau>Baron's Chapeau;15209:15210:75:Unicorn Cap;15242:15243:35:Crow Beret>Raven Beret;15303:15304:75:Sha'ir Crackows>Sheikh Crackows;15307:15308:75:Bison Gamashes>Brave's Gamashes;15309:15310:75:Igqira Huaraches>Genie Huaraches;15311:14207:8:Noct Gaiters;15313:15316:8:Seer's Pumps;15314:15318:15:Garish Pumps>Rubious Pumps;15315:15319:8:Shade Leggings;15329:15331:75:Blessed Pumps;15334:15335:75:Wise Pigaches;15343:15344:20:Trader's Pigaches>Baron's Pigaches;15345:15346:75:Unicorn Leggings;15391:15393:75:Blessed Trousers;15392:15394:75:Hachiman Hakama;15396:15397:75:Wise Braconi;15404:15405:8:Trader's Slops>Baron's Slops;15406:15407:75:Unicorn Subligar;15578:15579:41:Crow Hose>Raven Hose;15603:15607:35:Sipahi Zerehs>Abtal Zerehs;15605:15608:77:Jaridah Salvars>Akinji Salvars;15615:15616:75:Hydra Cuisses;15618:15619:91:Vendor's Slops>Prince's Slops;15620:15621:35:Silken Slops>Magi Slops;15645:15646:75:Khimaira Kecks>Stout Kecks;15653:15654:75:Tabin Hose;15663:15664:35:Crow Gaiters>Raven Gaiters;15696:15697:90:Marid Leggings;15703:15704:75:Hydra Greaves;15706:15707:35:Silken Pigaches>Magi Pigaches;15731:15732:75:Khimaira Gamashes>Stout Gamashes;15738:15739:35:Tabin Boots;15890:15893:75:Marid Belt;15891:15892:75:Al Zahbi Sash>Moon Sash;15905:15906:8:Mohbwa Sash;15907:15908:18:Qiqirn Sash;15913:15914:60:Peiste Belt;15949:15950:75:Pythia Sash;15951:15952:75:Toxon Belt;16061:16067:35:Sipahi Turban>Abtal Turban;16063:16068:35:Jaridah Khud>Akinji Khud;16073:16074:75:Hydra Mask;16079:16080:35:Silken Hat>Magi Hat;16104:16105:75:Khimaira Bonnet>Stout Bonnet;16111:16112:75:Tabin Beret;16128:16129:75:Wivre Hairpin;16130:16131:75:Wivre Mask;16211:16215:75:Marid Mantle;16212:16216:75:Cerberus Mantle;16213:16214:75:Lamia Mantle;16231:16232:75:Smilodon Mantle;16233:16234:35:Peiste Mantle;16235:16236:199:Lynx Mantle;16365:16366:18:Argent Hose>Platino Hose;16373:16377:35:Kyoshu Sitabaki;19011:19012:8:Lizard Leather Strap;19015:19016:35:Raptor Leather Strap;19017:19018:35:Bugard Leather Strap;19049:19051:75:Vivid Strap;19240:19242:75:Aumoniere"}) do
    for id,to,due,name in text:gmatch('(%d+):(%d+):(%d+):([^;]+)') do
        local old,new=name:match('^(.-)>(.+)$')
        id,to=tonumber(id),tonumber(to)
        UP[id]={key=key,to=to,price=tonumber(due),name=old or name,new=new or name..' +1',named=new~=nil}
        DONE[to]=true
    end
end
local RATES={
    blacksmith={'Weapon to +1: 5 points up to level 15, then 15, 35, 70 and 150.','Metal armor or shield: 3 points up to level 15, then 8, 18, 35 and 75.'},
    tanner={'Leather, cloth, bone, capes and belts to +1: 3 points up to level 15, then 8, 18, 35 and 75.'},
    geologist={'Ring, earring or necklace to +1: 5 points up to level 15, then 15, 35, 70 and 150.'},
}
-- Another mod may give a number to a different item. Then it stays as it is.
local function known(id,name)
    local ok,item=pcall(GetReadOnlyItem,id)
    if not ok or not item then return false end
    local a,b=item:getName():lower():gsub("['.]",''),name:lower():gsub("['.]",''):gsub(' ','_')
    return a==b
end
-- Why this very piece cannot be worked on, or nil.
local function unfit(p,item)
    for s=0,15 do
        local worn=p:getEquippedItem(s)
        if worn and worn:getLocationID()==BAG and worn:getSlotID()==item:getSlotID() then return "You're wearing it. Take it off first." end
    end
    -- The first half of an item's own data holds augments and trials. The crafter's name comes after it.
    local raw=item:getExDataRaw()
    for i=0,11 do if (raw[i] or 0)~=0 then return 'That piece is augmented. I would ruin it, so better keep it.' end end
end
local function piece(p,id,slot)
    local why
    local function try(s)
        local item=p:getStorageItem(BAG,s,255)
        if not item or item:getID()~=id then return end
        local bad=unfit(p,item)
        if bad then why=bad else return item end
    end
    local item=slot and try(slot)
    if item or why then return item,why end
    for s=1,p:getContainerSize(BAG) do
        item=try(s)
        if item then return item end
    end
    return nil,why
end
local function upgrade(p,key,id,slot)
    local g,now=UP[id],points(p)
    if not worker(p,key) then return speak(p,key,'') end
    local item,why=piece(p,id,slot)
    if not item then return speak(p,key,why or "I can't find it in your bag any more. You keep your points.") end
    if now<g.price then return speak(p,key,string.format("That's %s and you have %d. Feed the Hungry Hearth some junk first.",cost(g.price),now)) end
    local by=item:getSignature()
    local function add(what)
        local n=have(p,what)
        p:addItem(by and by~='' and {id=what,quantity=1,exdata={signature=by}} or {id=what,quantity=1})
        return have(p,what)>n
    end
    slot=item:getSlotID()
    item=nil
    if not p:delItemAt(id,1,BAG,slot) then return speak(p,key,"I couldn't get hold of it. You keep everything.") end
    if not add(g.to) then
        local back=add(id)
        trace('upgrade failed '..id..' to '..g.to..' returned '..tostring(back))
        return speak(p,key,"That didn't work. Here it is back, and you keep your points.")
    end
    p:setCharVar(VAR,now-g.price)
    trace('upgraded '..id..' to '..g.to..' for '..g.price..', now '..points(p))
    speak(p,key,string.format('All done: %s! You have %s left.',g.new,cost(points(p))))
    thanks(p,key)
end
local function offer(p,key,id,slot)
    local g,now=UP[id],points(p)
    if not worker(p,key) then return speak(p,key,'') end
    if not known(id,g.name) or not known(g.to,g.new) then return speak(p,key,"I don't know this one. Better leave it as it is.") end
    local item,why=piece(p,id,slot)
    if not item then return speak(p,key,why or "I can't find it in your bag any more.") end
    slot=item:getSlotID()
    local ask=g.named and g.name..' into '..g.new..'?' or g.name..' to +1?'
    if now<g.price then return speak(p,key,string.format("%s That's %s and you have %d. Feed the Hungry Hearth first.",ask,cost(g.price),now)) end
    speak(p,key,string.format("%s That's %s. You have %d.",ask,cost(g.price),now))
    if p:canEquipItem(id,true) and not p:canEquipItem(g.to,true) then speak(p,key,"Careful: you couldn't use the new one yourself right now.") end
    menu(p,string.format('Upgrade it for %d Camp Points?',g.price),{
        {'Yes, go ahead.',function(q) upgrade(q,key,id,slot) end},
        {'No, keep it.'},
    })
end
local function mine(p,key)
    local list,seen,worn={},{},false
    each(p,function(id,_,slot)
        local g=UP[id]
        if g and g.key==key and not seen[id] then
            if unfit(p,p:getStorageItem(BAG,slot,255)) then worn=true else seen[id]=true;list[#list+1]={id=id,slot=slot,g=g} end
        end
    end)
    if #list==0 then return speak(p,key,worn and "Take off what you want upgraded, then ask me again. I can't work on augmented gear." or 'Nothing in your bag that I can make better.') end
    table.sort(list,function(a,b) if a.g.price~=b.g.price then return a.g.price<b.g.price end return a.g.name<b.g.name end)
    local rows={}
    for _,e in ipairs(list) do rows[#rows+1]={e.g.name..': '..e.g.price,function(q) offer(q,key,e.id,e.slot) end} end
    menu(p,string.format('Upgrade what? (you have %d)',points(p)),rows,function(q) desk.shop(q,key) end)
end
-- Gear in a trade: {id, slot}. True when this answered it.
local function gear(p,key,list)
    local first,count,far,done
    for _,e in ipairs(list) do
        local g=UP[e.id]
        if g and g.key==key then first=first or e;count=(count or 0)+1 elseif g then far=g.key elseif DONE[e.id] then done=true end
    end
    if first then
        if count>1 then speak(p,key,'One piece at a time, please.') end
        offer(p,key,first.id,first.slot)
    elseif far then speak(p,key,"That's a job for the "..STATION[far].name..'.')
    elseif done then speak(p,key,"That one is already as good as it gets.")
    else return false end
    return true
end
desk.shop=function(p,key)
    local rows={}
    if UPROW[key] then rows[1]={UPROW[key],function(q) mine(q,key) end} end
    for _,part in ipairs(GOODS[key]) do rows[#rows+1]={part.name,function(q) shelf(q,key,part) end} end
    rows[#rows+1]={'Show all prices',function(q)
        for _,part in ipairs(GOODS[key]) do
            local t={}
            for _,g in ipairs(part.list) do t[#t+1]=string.format('%s %d',plural(g,g.count),g.price) end
            lines(q,part.name..':',t)
        end
        for _,l in ipairs(RATES[key] or {}) do say(q,l) end
        desk.shop(q,key)
    end}
    menu(p,string.format('%s: %d Camp Points',STATION[key].name,points(p)),rows)
end
-- Camp Desk -----------------------------------------------------------------------------------------------------
local function out(p)
    local t={}
    for _,a in ipairs(p:getPartyWithTrusts()) do
        if a:getID()~=p:getID() then
            local id,name=mateOf(a,p)
            if id and #t<5 then t[#t+1]={id=id,name=name} end
        end
    end
    return t
end
-- Every mate this player has, also those who stayed home.
local function roster(p)
    local t={}
    local ok,all=pcall(function() return GetSquad(p:getID()) end)
    for _,m in ipairs(ok and type(all)=='table' and all or {}) do if m.id and m.name then t[#t+1]={id=m.id,name=m.name} end end
    return #t>0 and t or out(p)
end
local function assign(p,mate,key)
    setHome(p,mate.id,key)
    local title=STATION[key].name
    trace('desk '..mate.id..' '..key)
    local other
    for _,m in ipairs(roster(p)) do
        if m.id~=mate.id and stationOf(home(p,m.id))==key and (not other or home(p,m.id)>home(p,other.id)) then other=m end
    end
    if not other then
        say(p,mate.name..' works as '..title..' from now on.')
        return desk.open(p)
    end
    say(p,string.format('%s is also a %s. When both are here, %s goes first and %s covers a free station.',other.name,title,mate.name,other.name))
    menu(p,'Who goes first as '..title..'?',{
        {mate.name,desk.open},
        {other.name,function(q)
            setHome(q,other.id,key)
            say(q,other.name..' goes first as '..title..'.')
            desk.open(q)
        end},
    })
end
local function choose(p,key)
    local mates,rows=out(p),{}
    if #mates==0 then return say(p,'None of your squad is here. Call a mate first.') end
    for _,m in ipairs(mates) do rows[#rows+1]={m.name,function(q) assign(q,m,key) end} end
    menu(p,'Who works as '..STATION[key].name..'?',rows,desk.open)
end
desk.open=function(p)
    local now=worker
    local rows,t={},{}
    for _,key in ipairs(ORDER) do
        t[#t+1]=STATION[key].name..': '..(now(p,key) or 'nobody')
        rows[#rows+1]={STATION[key].name,function(q) choose(q,key) end}
    end
    rows[#rows+1]={'Let them choose',function(q)
        for _,m in ipairs(roster(q)) do if home(q,m.id)>0 then setHome(q,m.id) end end
        say(q,'Your squad picks its own stations now.')
    end}
    lines(p,'At work now -',t)
    menu(p,'Camp Desk: choose a station',rows)
end
-- The points themselves -----------------------------------------------------------------------------------------
local function click(p,key)
    if not able(p) then return end
    if key=='hearth' then return hearth(p) end
    if key=='desk' then return desk.open(p) end
    if talk(p,key,'hello') and GOODS[key] then desk.shop(p,key) end
end
local function traded(p,key,trade)
    -- Nothing leaves the bag here. The hearth asks first and takes it from the bag after a yes.
    if not able(p) then return end
    local junk,other,list={},false,{}
    for i=0,7 do
        local id,n=trade:getItemId(i),trade:getSlotQty(i)
        if id and id>0 and n and n>0 then
            if JUNK[id] and id~=65535 then junk[id]=(junk[id] or 0)+n else other=true end
            local item=trade:getItem(i)
            if item and id~=65535 then list[#list+1]={id=id,slot=item:getSlotID()} end
        end
    end
    if key=='hearth' then
        if not next(junk) then return say(p,'The Hungry Hearth only eats junk drops and simple crafting materials. You keep everything.') end
        if other then say(p,'Some of that is not junk. The Hungry Hearth leaves it alone.') end
        return feed(p,junk)
    end
    if key=='desk' then return say(p,'The Camp Desk takes no items. Click it to assign your squad.') end
    if gear(p,key,list) then return end
    if next(junk) and not other then return speak(p,key,'Junk goes in the Hungry Hearth. I only take points.') end
    speak(p,key,(key=='cook' or key=='brewer') and "Keep it, I only take points. Click my station to see what I have." or "I can't make that any better. You keep it.")
end
desk.show=function(p,c)
    c.points={}
    local s=sites[c.site]
    for _,q in ipairs(PLACES) do
        local key=q.key
        local x,z=world(s,q.u,q.v)
        local ok,npc=pcall(function()
            return assert(p:getZone():insertDynamicEntity({
                objtype=xi.objType.NPC,name='MogPoint_'..key,packetName=q.name,
                -- The game's own invisible examine point, so the furniture stays what you see.
                look='0x00003200'..string.rep('0',32),
                x=x,y=s.y,z=z,rotation=s.rot,widescan=0,releaseIdOnDisappear=true,
                onTrigger=function(who) guarded(who,click,key) end,
                onTrade=function(who,_,trade) guarded(who,traded,key,trade) end,
            }))
        end)
        if ok then
            npc:setLocalVar('MOGTENT_OWNER',c.owner)
            c.points[key]=npc:getID()
        else trace('point '..key..' '..tostring(npc):sub(1,100)) end
    end
end
local function every(c,fun)
    for _,q in ipairs(PLACES) do
        local id=c.points and c.points[q.key]
        local npc=id and GetNPCByID(id)
        if npc and npc:getLocalVar('MOGTENT_OWNER')==c.owner and npc:getZoneID()==c.zone then fun(npc,q) end
    end
end
desk.place=function(c,up)
    local s=sites[c.site]
    every(c,function(npc,q) local x,z=world(s,q.u,q.v);npc:setPos(x,s.y-up,z,s.rot) end)
end
desk.hide=function(c)
    every(c,function(npc) npc:setStatus(xi.status.DISAPPEAR) end)
    c.points=nil
end
desk.able,desk.points=able,points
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
            if c.inside and p and a and p:getID()==c.owner and a:getZoneID()==c.zone then
                local r=c.routes[a:getID()]
                if r and r.lease>os.time() and eligible(a,p,c) and not fighting(a) and not fighting(p) then return end
            end
            return original(a,p,...)
        end
        fun.tick=c.idle
    end
end
-- One that left the party or the owner's side still gets up.
local function standUp(id,r,zone)
    if not r.body then return end
    local a=GetPlayerByID(id)
    if a and a:getZoneID()==zone then stop(a,r) end
end
local function reset(c,p,why)
    if not c.inside and not next(c.routes) then return hold(c,false) end
    if c.inside and (why=='owner combat' or why=='party combat or aggro') then
        if not c.fled then moment(c,'trouble') end
        c.fled=true
    end
    c.inside,c.settled=false,nil
    idle(c,false)
    hold(c,false)
    for id,r in pairs(c.routes) do pcall(standUp,id,r,c.zone) end
    if p then
        for _,a in ipairs(p:getPartyWithTrusts()) do
            local r=c.routes[a:getID()]
            if r and not r.body and a:getZoneID()==c.zone then stop(a,r) end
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
-- The same quiet arrival for a character. Its sit is the game's own.
local function settle(a,r,s)
    r.points,r.goal=nil,nil
    local pos=a:getPos()
    local moved=r.still and (pos.x-r.still.x)^2+(pos.z-r.still.z)^2 or 0
    if not r.still or moved>.045^2 then r.still={x=pos.x,z=pos.z,ticks=0} end
    local st=r.still
    st.ticks=math.min(10,st.ticks+1)
    local face=math.floor(-atan(s.z-pos.z,s.x-pos.x)*128/math.pi)%256
    if st.ticks==1 or math.abs((a:getRotPos()-face+128)%256-128)>3 then a:lookAt({x=s.x,y=s.y,z=s.z}) end
    if st.ticks>=3 and a:getAnimation()==0 then
        a:setAnimation(SIT)
        r.sat=true
        trace(string.format('sit %d slot=%d character facing=%d target=%d',a:getID(),r.slot,a:getRotPos(),face))
    end
    r.pose={SQUAD_IDLE_SIT=a:getAnimation()==SIT and 1 or 0}
end
local function route(s,x,z,seat,slot)
    local path={}
    local function add(u,v)
        local wx,wz=world(s,u,v)
        table.insert(path,{x=wx,y=s.y+math.max(0,-v-5.5)*.25,z=wz,u=u,v=v})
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
-- Walk a character through the same points. Aim for the farthest one in plain sight of it, never across the fire.
local function lead(a,r,c)
    local u,v=position(a,c.site)
    local pts=r.points
    local j=r.goal or 1
    while pts[j+1] do
        local q,n=pts[j],pts[j+1]
        local near=(u-q.u)^2+(v-q.v)^2<1.1^2
        if v< -3.3 then
            -- In file up the ramp and through the entrance.
            if not near or q.v>=-3.01 then break end
        else
            local du,dv=n.u-u,n.v-v
            local k=math.max(0,math.min(1,-(u*du+v*dv)/math.max(.001,du*du+dv*dv)))
            if (u+k*du)^2+(v+k*dv)^2<1.34^2 and (u-q.u)^2+(v-q.v)^2>=.2^2 then break end
        end
        j=j+1
    end
    local id=a:getID()
    if j~=r.goal or not BotIsMoving(id) then
        r.goal=j
        local q=pts[j]
        local ok=walk(c,id,q.x,q.y,q.z)
        if not ok and not pts[j+1] then r.walk=nil end
        return ok
    end
    return true
end
local function stride(npc)
    local c=camp
    if not c or npc:getID()~=c.id then return end
    local more=false
    if c.inside then
        for id,r in pairs(c.routes) do
            if r.body and r.walk=='enter' and r.points then
                local a=GetPlayerByID(id)
                if a and a:getZoneID()==c.zone and not a:isEngaged() then
                    local ok=pcall(lead,a,r,c)
                    if not ok then r.walk=nil end
                    more=more or r.walk~=nil
                end
            end
        end
    end
    c.striding=more or nil
    if more then npc:timer(200,stride) end
end
-- Forever's squad camp is one point on the ground, and the server knows no tent floor. On the tent that point, its mates
-- (up to 4 yalms around it), its puller and what it brings would all stand under the deck. Then it moves to the ramp's foot.
local function campHome(p,c)
    c.door=nil
    local squad=type(xi.squad)=='table' and xi.squad
    if not squad or type(squad.campInfo)~='function' then return end
    local k=squad.campInfo(p)
    if type(k)~='table' or k.zone~=c.zone or type(k.x)~='number' or type(k.z)~='number' then c.post=nil;return end
    local s=sites[c.site]
    local dx,dz=k.x-s.x,k.z-s.z
    local u,v=dx*s.cos+dz*s.sin,-dx*s.sin+dz*s.cos
    if u*u+v*v<9.5^2 or (math.abs(u)<5.5 and v<0 and v>-(s.toe+4)) then
        local zone,spot=p:getZone(),nil
        for _,q in ipairs({{0,4.5},{0,6},{3,6},{-3,6},{0,8},{4,8},{-4,8}}) do
            local x,z=world(s,q[1],-s.toe-q[2])
            local g=zone:findClosestNavPoint({x=x,y=s.y+math.max(0,s.toe-5.5)*.25,z=z})
            if g and (g.x-x)^2+(g.z-z)^2<.5^2 and math.abs(g.y-s.y)<6 then spot=g;break end
        end
        if not spot then
            if not c.noDoor then c.noDoor=true;trace('camp stays, no ground at the ramp') end
            return
        end
        trace(string.format('camp %.2f,%.2f to the ramp X=%.2f Y=%.2f Z=%.2f',u,v,spot.x,spot.y,spot.z))
        k.x,k.y,k.z=spot.x,spot.y,spot.z
        c.post={x=k.x,z=k.z}
        -- Told on, as Forever does after its own camp move.
        if type(squad.campApply)=='function' then
            for _,a in ipairs(p:getPartyWithTrusts()) do
                if a:getObjType()==xi.objType.TRUST and a:getLocalVar('SQUAD_ID')>0 and a:getMaster() and a:getMaster():getID()==p:getID() then pcall(squad.campApply,p,a) end
            end
        end
        local marks=type(rawget(xi,'alliance'))=='table' and xi.alliance.marks
        if type(marks)=='table' and type(marks.campPlaced)=='function' then pcall(marks.campPlaced,p) end
        say(p,'Your squad camp is at the foot of the ramp now, so nobody ends up under the floor.')
    end
    c.door=c.post~=nil and c.post.x==k.x and c.post.z==k.z or nil
end
-- A mage keeps its distance from the monster. With a fight at the ramp's foot that distance can end under the deck, and there it
-- would stand and cast. It goes round the monster instead: as far away as before, but beside the tent.
-- A mate that got up from its cushion or came up the ramp stands on the floor and stays. Under it is only who crossed the edge elsewhere.
local EDGE=5.6
local function below(c,id,u,v)
    c.trail,c.low=c.trail or {},c.low or {}
    local o,r=c.trail[id],c.routes[id]
    c.trail[id]={u,v}
    if u*u+v*v>=EDGE^2 or (r and r.pose) then c.low[id]=nil
    elseif o and o[1]^2+o[2]^2>=EDGE^2 then
        local a,b=0,1
        for _=1,12 do
            local h=(a+b)/2
            local x,y=o[1]+(u-o[1])*h,o[2]+(v-o[2])*h
            if x*x+y*y<EDGE^2 then b=h else a=h end
        end
        c.low[id]=(math.abs(o[1]+(u-o[1])*b)>1.8 or o[2]+(v-o[2])*b>0) or nil
    end
    return c.low[id]
end
local function aside(p,c)
    local s,now=sites[c.site],os.time()
    local under=c.under or {}
    c.under={}
    for _,a in ipairs(p:getPartyWithTrusts()) do
        local id=a:getID()
        local u,v=position(a,c.site)
        local o=c.trail and c.trail[id]
        if a:getZoneID()==c.zone and a:isAlive() and id~=p:getID() and body(a,p) and below(c,id,u,v) and a:isEngaged()
            and not (xi.bots and xi.bots.isCasting and xi.bots.isCasting(a)) then
            local foe=a:getTarget()
            if foe and foe:isAlive() then
                local n=(under[id] or 0)+1
                local fu,fv=position(foe,c.site)
                local du,dv=u-fu,v-fv
                local d=math.sqrt(du*du+dv*dv)
                local moving=BotIsMoving(id)
                local back=moving and o~=nil and d>math.sqrt((o[1]-fu)^2+(o[2]-fv)^2)+.3
                if back or not moving or n<=0 then c.under[id]=n end
                -- Up close it belongs where the monster is.
                if (back and n>=1 or not moving and n>=2) and d>6 and fu*fu+fv*fv>7^2 then
                    c.under[id]=-4
                    local zone=p:getZone()
                    local function try(turn,far)
                        local e,f=math.cos(turn)*far/d,math.sin(turn)*far/d
                        local cu,cv=fu+du*e-dv*f,fv+du*f+dv*e
                        if cu*cu+cv*cv<6.8^2 or (math.abs(cu)<2 and cv<0 and cv>-s.toe-1) then return end
                        local x,z=world(s,cu,cv)
                        local g=zone:findClosestNavPoint({x=x,y=s.y+1.2,z=z})
                        if not g or (g.x-x)^2+(g.z-z)^2>.6^2 or math.abs(g.y-s.y)>4 then return end
                        if walk(c,id,g.x,g.y,g.z)==false then return end
                        trace(string.format('aside %.1f,%.1f to %.1f,%.1f',u,v,cu,cv))
                        return true
                    end
                    for _,far in ipairs({d,d-2.5}) do
                        for i=1,12 do
                            if try(i*math.pi/18,far) or try(-i*math.pi/18,far) then return end
                        end
                    end
                end
            end
        end
    end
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
    if fighting(p) then return reset(c,p,'owner combat') end
    desk.arrange(p,c,party)
    for _,a in ipairs(party) do
        if a:getZoneID()==c.zone and fighting(a) then return reset(c,p,'party combat or aggro') end
        if a:getID()~=p:getID() then
            local slot=c.seatOf and c.seatOf[a:getID()]
            if slot and a:getZoneID()==c.zone and eligible(a,p,c) then
                slots[slot]=a
                seen[a:getID()]=slot
            end
        end
    end
    if not c.inside and not c.fled then moment(c,'entered') end
    c.inside=true
    hold(c,true)
    for _,a in ipairs(party) do
        local r=c.routes[a:getID()]
        if r and seen[a:getID()]~=r.slot and a:getZoneID()==c.zone then stop(a,r) end
    end
    for id,r in pairs(c.routes) do if seen[id]~=r.slot then pcall(standUp,id,r,c.zone);c.routes[id]=nil end end
    idle(c,next(slots)~=nil)
    local queue={}
    for slot=1,5 do
        local a=slots[slot]
        if a then
            local id,seat=a:getID(),seats[slot]
            local r=c.routes[id] or {slot=slot}
            c.routes[id]=r
            if not r.lease and body(a,p) then
                r.body=true
                BotStop(id)
            end
            r.lease=now+3
            local u,v=position(a,c.site)
            -- Only the player has reliable client collision Y. Trusts report ground Y even on deck.
            local deck=u*u+v*v<=5.5^2
            local ramp=v<=-4 and v>=-17.5 and math.abs(u)<1.5
            if r.walk and not moving(a,r) and not (r.body and r.walk=='enter' and now<r.untilAt) then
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
            local mind=r.body and c.brains[id].st
            -- Named from the first step. It never settles for less on the way, and rests only there.
            if r.body and c.door and (not r.spot or r.spot.stuck or mind.campSpot~=r.spot) then
                local x,z=world(s,seat[1],seat[2])
                local ok,tank=pcall(function() return xi.bots.campTank(a) end)
                r.mind,r.spot=mind,{zone=c.zone,cx=c.post.x,cz=c.post.z,x=x,y=a:getPos().y,z=z,tank=ok and tank and true or nil}
                mind.campSpot,mind.campNear,mind.campStuck=r.spot,nil,0
            end
            if r.body and dist>=.3^2 and p:getAnimation()~=REST then
                -- First the cushion, then the rest: nobody low on MP kneels halfway up the ramp.
                mind.stillSince=now
                if mind.resting and type(BotHeal)=='function' then
                    mind.resting=nil
                    BotHeal(id,false)
                end
            end
            if r.body and (mind.resting or a:getAnimation()==REST or (mind.requestUntil or 0)>now or (mind.requestWalk or 0)>now
                or (xi.bots and xi.bots.isCasting and xi.bots.isCasting(a))) then
                -- Resting with its owner, casting or doing what it was asked comes first. It sits again after.
                if r.sat and a:getAnimation()==SIT then a:setAnimation(0) end
                r.walk,r.sat,r.goal,r.points,r.still=nil,nil,nil,nil,nil
                r.pose={SQUAD_IDLE_SIT=(deck and dist<.3^2 and a:getAnimation()==REST) and 1 or 0}
            elseif r.body and deck and dist<.3^2 and not moving(a,r) then
                r.walk,r.failures=nil,0
                settle(a,r,s)
            elseif r.body then
                if r.pose then stop(a,r) end
                if not r.walk and now>=(r.retry or 0) then
                    table.insert(queue,{a=a,r=r,u=u,v=v,near=deck or ramp,rank=deck and 1 or ramp and 2 or 3})
                end
            elseif deck and dist<(r.pose and .225 or .145)^2 and (quiet or r.walk or not a:isFollowingPath()) then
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
    if r.body and r.failures>=3 then
        c.lost=c.lost or {}
        c.lost[a:getID()]=now+12
        trace(mode..' '..a:getID()..' no way, left to follow')
        stop(a,r)
        c.routes[a:getID()]=nil
        return
    end
    r.retry=now+math.min(20,(q.near and 1 or 3)*2^r.failures)
    local ok
    if r.body then
        -- Characters walk on the ground the server knows. The client draws the deck under them.
        local y=a:getPos().y
        local zone=p:getZone()
        local function ground(pt)
            local g=zone:findClosestNavPoint({x=pt.x,y=y,z=pt.z})
            pt.y=g and g.y or y
            return pt
        end
        r.goal=nil
        r.untilAt=now+(q.near and 20 or 45)
        if q.near then
            r.points=route(s,q.u,q.v,seats[r.slot],r.slot)
            for _,pt in ipairs(r.points) do ground(pt) end
            r.walk=mode
            ok=lead(a,r,c)
            if not c.striding then
                local npc=GetNPCByID(c.id)
                if npc then c.striding=true;npc:timer(200,stride) end
            end
        else
            local tx,tz=world(s,0,-16.5)
            ok=walk(c,a:getID(),tx,s.approach[44],tz)
            r.walk=ok and mode or nil
        end
    elseif q.near then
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
    if not r.body and (ok or a:isFollowingPath()) then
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
        if a:getZoneID()==c.zone and (a:getAnimation()~=0 or a:getLocalVar('SQUAD_REST_SHOWN')>1) then ready=false end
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
    if r and r:getLocalVar('MOGTENT_OWNER')==c.owner and r:getZoneID()==c.zone then return r end
end
local function hideRamp(c)
    local r=rampFor(c)
    if r then r:setStatus(xi.status.DISAPPEAR) end
    desk.hide(c)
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
    desk.place(c,up)
end
local function redraw(c)
    trace('redraw',sites[c.site])
    c.lift=2
    place(c,.25)
end
-- The owner is in another zone, so there is no floor on any client. Only the models have to go.
local function away(why)
    lost(camp)
    local npc=GetNPCByID(camp.id)
    if npc and npc:getLocalVar('MOGTENT_OWNER')==camp.owner and npc:getZoneID()==camp.zone then npc:setStatus(xi.status.DISAPPEAR) end
    hideRamp(camp)
    moment(camp,why)
    publish(camp,nil,seats,true)
    trace('gone '..why)
    camp=nil
end
local function tick(npc)
    if not camp or npc:getID()~=camp.id then return end
    if camp.lift then
        camp.lift=camp.lift-1
        if camp.lift==0 then camp.lift=nil;place(camp,0) end
    end
    if pending and os.time()-pending.time>8 then pending=nil end
    local p=GetPlayerByID(camp.owner)
    if p and p:getZoneID()==camp.zone and camp.stale then
        if not pending and os.time()<camp.deadline then resync(p,camp) end
    elseif p and p:getZoneID()==camp.zone and not pending then
        local fine,oops=pcall(campHome,p,camp)
        if not fine then
            camp.door=nil
            if not camp.homeErr then camp.homeErr=true;trace('camp '..tostring(oops):sub(1,120)) end
        end
        if type(BotIsMoving)=='function' then
            local good,oh=pcall(aside,p,camp)
            if not good and not camp.asideErr then camp.asideErr=true;trace('aside '..tostring(oh):sub(1,120)) end
        end
        local ok,why=pcall(guide,p,camp)
        if not ok then reset(camp,p,"error") end
        if not ok and not camp.err then camp.err=true;say(p,'Route paused. '..tostring(why):sub(1,90)) end
    elseif not p or p:getZoneID()~=camp.zone then lost(camp) end
    if os.time()>=camp.deadline then
        if not p or p:getZoneID()~=camp.zone then
            return away('expired')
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
        if p and p:getZoneID()==camp.zone then pcall(free,p,camp);publish(camp,p,seats) end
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
        camp={style=s.style,site=new,zone=s.zone,ramp=ramp:getID(),owner=p:getID(),id=npc:getID(),deadline=os.time()+DAY,routes={},retry=0,signal=listener()}
        desk.show(p,camp)
        moment(camp,'pitched')
        publish(camp,p,seats)
        say(p,s.style[1]..' pitched for one full game day.')
    else
        local npc=GetNPCByID(camp.id)
        assert(npc and npc:getLocalVar('MOGTENT_OWNER')==p:getID() and npc:getZoneID()==camp.zone and (new==0 or s.zone==camp.zone),'tent missing')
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
        camp.post,camp.door,camp.noDoor=nil,nil,nil
        camp.site=new
        desk.place(camp,0)
        camp.busy=nil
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
    local zone=sites[new~=0 and new or old].zone
    local text=string.format('MC30A %d %d %d %d %s %s',t,owner,serial,zone,pose(old),pose(new))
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
        if player:getZoneID()~=zone then pending=nil;return end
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
            say(player,recover and 'Recovery failed. Zone out, then use !mogtent status.' or 'No tent here. The line above says why.')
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
    local action=string.lower(arg or '')
    if pending and os.time()-pending.time>8 then pending=nil end
    local zone=p:getZoneID()
    if camp and camp.owner==p:getID() and zone~=camp.zone then
        local where=fields[camp.zone][1]
        if action=='pack' then away('packed');return say(p,'Your tent in '..where..' is packed up.') end
        if action~='points' then return say(p,'Your tent is still in '..where..'. Use !mogtent pack first. It works from here.') end
    end
    if action=='points' then return say(p,string.format('You have %d Camp Points.',desk.points(p))) end
    if not fields[zone] then return say(p,'You can camp in East and West Ronfaure, North and South Gustaberg, and East and West Sarutabaruta.') end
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
    if action=='desk' then if desk.able(p) then desk.open(p) end return end
    local style=styles[aliases[action] or action]
    if style then
        if camp then return say(p,camp.style[1]..' is out. Use !mogtent pack before changing tents.') end
        action='pitch'
    end
    if action=='' and camp then info(p);return end
    if action~='' and action~='pitch' and action~='move' and action~='pack' then
        return say(p,'Use !mogtent [cozy|frost|briar|rose|bastok|windy|sandy] or status, move, cancel, pack, desk, points.')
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
        if player:getID()~=chosen.owner or player:getZoneID()~=s.zone or camp~=chosen.before or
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
for _,field in pairs(fields) do
    m:addOverride('xi.zones.'..field[2]..'.Zone.onZoneIn',function(player,prevZone)
        local cs=super(player,prevZone)
        if camp and camp.owner==player:getID() then lost(camp) end
        return cs
    end)
end
return m
