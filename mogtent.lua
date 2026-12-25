-- Private South Gustaberg trial. Match with MC23A only.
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
                        text(r.body and a:getName() or a:getPacketName()),seat[3],stations[seat[3]],tostring(r.pose~=nil and r.pose.SQUAD_IDLE_SIT==1)))
                end
            end
        end
        local body=string.format('"source":"%s","tent":"0.2.14","owner":%s,"camp":%s,"style":"%s","style_name":%s,"zone":107,"ends":%d,'..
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
local GOODS={cook={{name='Snacks, 1-2 points',list={{id=4378,name='Selbina Milk',count=3,price=1,stack=12},{id=4409,name='Hard-boiled Egg',count=2,price=1,stack=12},{id=4405,name='Rice Ball',count=1,price=1,stack=12},{id=4371,name='Grilled Hare',count=1,price=1,stack=1},{id=4518,name='Sheep Jerky',count=1,price=1,stack=12},{id=4376,name='Meat Jerky',count=1,price=1,stack=12},{id=4422,name='Orange Juice',count=1,price=1,stack=1},{id=4493,name='Windurstian Tea',count=1,price=1,stack=1},{id=4410,name='Roast Mushroom',count=1,price=2,stack=12},{id=4423,name='Apple Juice',count=1,price=2,stack=1},{id=4442,name='Pineapple Juice',count=1,price=2,stack=1}}},{name='Meals, 3-7 points',list={{id=4381,name='Meat Mithkabob',count=1,price=3,stack=12},{id=4590,name='Salmon Rice Ball',count=1,price=3,stack=12},{id=4398,name='Fish Mithkabob',count=1,price=4,stack=12},{id=4424,name='Melon Juice',count=1,price=5,stack=1},{id=5718,name='Cream Puff',count=1,price=6,stack=12},{id=4416,name='Pea Soup',count=1,price=6,stack=1},{id=4420,name='Tomato Soup',count=1,price=6,stack=1},{id=5148,name='Squid Sushi',count=1,price=7,stack=12},{id=4558,name='Yagudo Drink',count=1,price=7,stack=1}}},{name='Feasts, 8-19 points',list={{id=5166,name='Coeurl Sub',count=1,price=8,stack=12},{id=4456,name='Boiled Crab',count=1,price=9,stack=12},{id=4517,name='Yellow Curry',count=1,price=10,stack=1},{id=4433,name='Dhalmel Stew',count=1,price=11,stack=1},{id=5174,name='Tavnazian Taco',count=1,price=12,stack=12},{id=5149,name='Sole Sushi',count=1,price=19,stack=12}}}},brewer={{name='Potions and ethers',list={{id=4112,name='Potion',count=1,price=3,stack=1},{id=4116,name='Hi-Potion',count=1,price=5,stack=1},{id=4120,name='X-Potion',count=1,price=8,stack=1},{id=4128,name='Ether',count=1,price=13,stack=1},{id=4132,name='Hi-Ether',count=1,price=20,stack=1},{id=4136,name='Super Ether',count=1,price=27,stack=1}}},{name='Medicine and supplies',list={{id=4148,name='Antidote',count=1,price=2,stack=12},{id=4166,name='Deodorizer',count=1,price=2,stack=12},{id=4150,name='Eye Drops',count=1,price=3,stack=12},{id=4154,name='Holy Water',count=1,price=3,stack=12},{id=4151,name='Echo Drops',count=1,price=4,stack=12},{id=4165,name='Silent Oil',count=1,price=6,stack=12},{id=4164,name='Prism Powder',count=1,price=7,stack=12},{id=4155,name='Remedy',count=1,price=10,stack=12}}}},geologist={{name='Crystals',list={{id=4096,name='Fire Crystal',count=3,price=2,stack=12},{id=4097,name='Ice Crystal',count=3,price=2,stack=12},{id=4098,name='Wind Crystal',count=3,price=2,stack=12},{id=4099,name='Earth Crystal',count=3,price=2,stack=12},{id=4100,name='Lightning Crystal',count=3,price=2,stack=12},{id=4101,name='Water Crystal',count=3,price=2,stack=12},{id=4102,name='Light Crystal',count=1,price=2,stack=12},{id=4103,name='Dark Crystal',count=1,price=2,stack=12}}}}}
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
local HELLO={
    cook={"Hungry? Have a look.","Something smells good, right? What'll it be?"},
    brewer={"Careful, some of these are still warm.","Potions, ethers, medicine. What do you need?"},
    geologist={"Crystals by the stack, all polished.","Need crystals? I sorted them by element."},
    blacksmith={"I'm still setting up the anvil. Upgrades come soon."},
    tanner={"I'm still stretching the hides. Upgrades come soon."},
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
        if camp.seatOf and camp.seatOf[a:getID()]==slot and a:getZoneID()==107 and a:isAlive() then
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
end
local shelf
local function goods(p,key,g,back)
    local rows={}
    for _,n in ipairs(g.count==3 and {1,4} or g.stack>1 and {1,3,12/g.count} or {1,3,5}) do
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
desk.shop=function(p,key)
    local rows={}
    for _,part in ipairs(GOODS[key]) do rows[#rows+1]={part.name,function(q) shelf(q,key,part) end} end
    rows[#rows+1]={'Show all prices',function(q)
        for _,part in ipairs(GOODS[key]) do
            local t={}
            for _,g in ipairs(part.list) do t[#t+1]=string.format('%s %d',plural(g,g.count),g.price) end
            lines(q,part.name..':',t)
        end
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
    local list=HELLO[key]
    if speak(p,key,list[math.random(#list)]) and GOODS[key] then desk.shop(p,key) end
end
local function traded(p,key,trade)
    -- Nothing leaves the bag here. The hearth asks first and takes it from the bag after a yes.
    if not able(p) then return end
    local junk,other={},false
    for i=0,7 do
        local id,n=trade:getItemId(i),trade:getSlotQty(i)
        if id and id>0 and n and n>0 then
            if JUNK[id] and id~=65535 then junk[id]=(junk[id] or 0)+n else other=true end
        end
    end
    if key=='hearth' then
        if not next(junk) then return say(p,'The Hungry Hearth only eats junk drops and simple crafting materials. You keep everything.') end
        if other then say(p,'Some of that is not junk. The Hungry Hearth leaves it alone.') end
        return feed(p,junk)
    end
    if key=='desk' then return say(p,'The Camp Desk takes no items. Click it to assign your squad.') end
    if next(junk) and not other then return speak(p,key,'Junk goes in the Hungry Hearth. I only take points.') end
    speak(p,key,(key=='cook' or key=='brewer') and "Keep it, I only take points. Click my station to see what I have." or "I can't upgrade anything yet. Hold on to it for now.")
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
        if npc and npc:getLocalVar('MOGTENT_OWNER')==c.owner and npc:getZoneID()==107 then fun(npc,q) end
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
            if c.inside and p and a and p:getID()==c.owner and a:getZoneID()==107 then
                local r=c.routes[a:getID()]
                if r and r.lease>os.time() and eligible(a,p,c) and not fighting(a) and not fighting(p) then return end
            end
            return original(a,p,...)
        end
        fun.tick=c.idle
    end
end
-- One that left the party or the owner's side still gets up.
local function standUp(id,r)
    if not r.body then return end
    local a=GetPlayerByID(id)
    if a and a:getZoneID()==107 then stop(a,r) end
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
    for id,r in pairs(c.routes) do pcall(standUp,id,r) end
    if p then
        for _,a in ipairs(p:getPartyWithTrusts()) do
            local r=c.routes[a:getID()]
            if r and not r.body and a:getZoneID()==107 then stop(a,r) end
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
                if a and a:getZoneID()==107 and not a:isEngaged() then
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
    if type(k)~='table' or k.zone~=107 or type(k.x)~='number' or type(k.z)~='number' then c.post=nil;return end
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
        if a:getZoneID()==107 and fighting(a) then return reset(c,p,'party combat or aggro') end
        if a:getID()~=p:getID() then
            local slot=c.seatOf and c.seatOf[a:getID()]
            if slot and a:getZoneID()==107 and eligible(a,p,c) then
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
        if r and seen[a:getID()]~=r.slot and a:getZoneID()==107 then stop(a,r) end
    end
    for id,r in pairs(c.routes) do if seen[id]~=r.slot then pcall(standUp,id,r);c.routes[id]=nil end end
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
                r.mind,r.spot=mind,{zone=107,cx=c.post.x,cz=c.post.z,x=x,y=a:getPos().y,z=z,tank=ok and tank and true or nil}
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
        local fine,oops=pcall(campHome,p,camp)
        if not fine then
            camp.door=nil
            if not camp.homeErr then camp.homeErr=true;trace('camp '..tostring(oops):sub(1,120)) end
        end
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
        desk.show(p,camp)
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
    if action=='points' then return say(p,string.format('You have %d Camp Points.',desk.points(p))) end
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

