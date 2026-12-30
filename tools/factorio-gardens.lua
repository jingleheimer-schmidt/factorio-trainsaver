-- Scenery for the practice saves. Everything is built once with native tiles and
-- entities. The generator is absent when the tester loads the save.
local east, south, west, north = defines.direction.east, defines.direction.south, defines.direction.west
local floor, sin, cos = math.floor, math.sin, math.cos
local palette = {
    k="black", w="refined-concrete", r="red", p="pink", b="blue", c="cyan", y="yellow",
    o="orange", v="purple", g="green", l="acid", h="brown", s="stone-path",
}
for code, name in pairs(palette) do
    if code ~= "w" and code ~= "s" then palette[code] = name .. "-refined-concrete" end
end

-- One square per tile. The dark seams and bright cheeks stay visible in chart view.
local art = {
    bunny = {
        "...kkk.....kkk...", "..kwwwk...kwwwk..", "..kwpwk...kwpwk..",
        "..kwpwk...kwpwk..", "..kwpwk...kwpwk..", "..kwwwkkkkkwwwk..",
        "..kwwwwwwwwwwwk..", ".kwwwwwwwwwwwwwk.", "kwwwwwwwwwwwwwwwk",
        "kwwwkkwwwwwkkwwwk", "kwwwkkwwwwwkkwwwk", "kwppwwwkkkwwwppwk",
        "kwppwwwwkwwwwppwk", ".kwwwwkkwkkwwwwk.", "..kkwwwwwwwwwkk..",
        "....kkkkkkkkk....",
    },
    cat = {
        ".kk...........kk.", ".kokk.......kkok.", ".kppokkkkkkkoppk.",
        ".kpoohohohoooopk.", ".kooohohohoooook.", "kooooooowoooooook",
        "koooooowwwooooook", "koowwwwwwwwwwwook", "kowwkkwwwwwkkwwok",
        "kowwkkwwwwwkkwwok", "kwppwwwkkkwwwppwk", "kwppwwwwkwwwwppwk",
        ".kwwwwkkwkkwwwwk.", "..kkwwwwwwwwwkk..", "....kkkkkkkkk....",
    },
    frog = {
        "...kkkk.....kkkk...", "..kggggk...kggggk..", ".kgwwwwgkkkgwwwwgk.",
        ".kgwkkwgggggwkkwgk.", ".kgwkkwgggggwkkwgk.", ".kgggggggggggggggk.",
        "kgggggggggggggggggk", "kgppgkgggggggkgppgk", "kgppggkkkkkkkggppgk",
        ".kggggglllllgggggk.", "..kkglllllllllgkk..", "....kkkkkkkkkkk....",
    },
    bee = {
        "....kkk..kkk.......", "...kwwwkkwwwk......", "...kwcckwccwk......",
        "....kcckccck...k..k", "...kkkkkkkkkk..k.k.", "..kyykkoykkoykkk...",
        ".kyyykkyykkoyyyyk..", ".kyyykkyykkyyyyyyk.", "koyyykkyykkyykyyyk.",
        ".kyyykkyykkyykyyyk.", ".koyykkyykkyppyykk.", "..kooykooykoyyyyk..",
        "...kkkkkkkkkkkkk...",
    },
    duck = {
        "........kkkkk....", ".......kyyyyyk...", "......kyyyyyyyk..",
        "......kywwwykyk..", "......kyyyyykykkk", "......kyyyppyoook",
        ".kk....kyyyyykkk.", ".kykkkkkyyyyyk...", ".kyyyyyyyyyyyyk..",
        ".kyyyooooyyyyyk..", "..kyyyyyoyyyyyk..", "..koyyyyyyyyyok..",
        "...kkoooooookk...", ".....kkkkkkk.....",
    },
    kitten = {
        "..kk.........kk.....", "..kpkk.....kkpk.....", "..kpppkkkkkpppk.....",
        "..kprppppppprpk.....", ".kpppppppppppppk....", ".kpppppppppppppkkk..",
        "kpppkkpppppkkpppppk.", "kppkppkpppkppkppppk.", "kprrppppkpppprrpppk.",
        ".kppppkkkkkpppppppk.", "..kkppppppppkkkkppk.", ".kwwkkkkkkkkppppkkk.",
        ".kwwwwwwkpppppppppk.", "..kkkkkkkkkkkkkkkk..",
    },
    moon = {
        "......kkkkk....", "....kkyyyk.....", "...kyyyyk......", "..kyyyyk.......",
        ".kyyyyyk.......", ".kyyyyyk.......", "kyykyyyk.......", "kykykyyyk......",
        "kyyyyyyyk.....k", "kyyppyyyykkkkyk", ".kyyyyyyyyyyyyk", "..koyyyyyyyyok.",
        "...kkoooooook..", ".....kkkkkkk...",
    },
    planet = {
        "......kkkkk......", "....kkvvvvvkk....", "...kvvpppppvvk.kk",
        "..kvpppppppppkkyk", "..kvvvvvvvvkkkyk.", ".kvvvpppkkkyyykk.",
        ".kvppkkkyyykvvvk.", ".kkkkyyykkkvvvvk.", "kyyyykkkvvppppk..",
        "kkkkppppppppvvk..", "...kkvvvvvvvkk...", ".....kkkkkkk.....",
    },
    letter = {
        "kkkkkkkkkkkkk", "kwwwwwwwwwwwk", "kkwwwwwwwwwkk", "kwkkwwwwwkkwk",
        "kwwwkrwrkwwwk", "kwwwwrrrwwwwk", "kwwkkwrwkkwwk", "kwkwwwwwwwkwk", "kkkkkkkkkkkkk",
    },
    cap = {
        "....kkkkk....", "...krrwwwk...", "..kwwrrwwrk..", ".krwwrrrrrrk.",
        ".krrrrrwwwrk.", "krwwrrrwwwrrk", "kwwrrrrrrrrrk", "kkkkkkkkkkkkk",
        "...kwwwwwk...", "...kwkwkwk...", "...kwwwwwk...", "....kkkkk....",
    },
    carrot = {
        ".....g.g..", "....lg.gg.", ".....gggll", "...kkkg...", "..koookk..",
        "..kyyoook.", ".koooook..", ".koyyok...", ".koook....", "kokkk.....", "kk........",
    },
    flower = {
        "...ppp...", "..pwwwp..", ".pwwwwwp.", "pwwyyywwp", "pwwyoywwp",
        "pwwyyywwp", ".pwwwwwp.", "..pwwwp..", "...ppp...",
    },
    heart = {".rr.rr.", "rpprrrr", "rprrrrr", ".rrrrr.", "..rrr..", "...r..."},
    chick = {"...yyy.", "...yky.", "y..yyyo", "yyyyyy.", ".oyyyo."},
    star = {"...y...", "...y...", "..ywy..", "yywwwyy", "..ywy..", "...y...", "...y..."},
    sparkle = {"..w..", "..y..", "wywyw", "..y..", "..w.."},
    tulip = {"p.p.p","prprp",".rrr.","..g..","l.g.l",".lgl.","..g.."},
    z = {"ccccc","...c.","..c..",".c...","ccccc"},
}

local function garden(surface, cx, cy, rx, ry)
    surface.request_to_generate_chunks({cx, cy}, math.ceil(math.max(rx, ry)/32) + 1)
    surface.force_generate_chunk_requests()
    local area = {{cx-rx,cy-ry}, {cx+rx+1,cy+ry+1}}
    -- Carve only the garden out of the generated wilderness.
    local function inside(x, y)
        return (x/rx)^4 + (y/ry)^4 < 0.93 + 0.035 * sin(x*0.28) * cos(y*0.31)
    end
    for _, entity in pairs(surface.find_entities_filtered{area=area, force={"neutral","enemy"}}) do
        if inside(entity.position.x-cx, entity.position.y-cy) then entity.destroy() end
    end
    surface.destroy_decoratives{area=area}
    local tiles, trees, fish, loops = {}, {}, {}, {}
    local function tile(x, y, name)
        local index = (y+ry)*(2*rx+1) + x+rx
        tiles[index] = {position={cx+x,cy+y}, name=palette[name] or name}
    end
    local function oval(x, y, a, b, name)
        for j = -b, b do
            local half = floor(a*math.sqrt(1-(j/b)^2))
            for i = -half, half do tile(x+i, y+j, name) end
        end
    end
    for y=-ry, ry do
        for x=-rx, rx do
            if inside(x,y) then
                local field = sin(x/7+cos(y/5)) + cos(y/6+sin(x/11))
                tile(x,y,field > 0.9 and "grass-2" or (field < -1.2 and "grass-3" or "grass-1"))
            end
        end
    end
    local function stamp(name, x, y, mirror, scale, colors)
        local rows = art[name]
        scale = scale or 1
        local width = #rows[1]
        for j, row in ipairs(rows) do
            assert(#row == width, "Uneven mosaic " .. name .. " line " .. j)
            for i=1,width do
                local c=row:sub(i,i)
                if c ~= "." then
                    local col = mirror and width-i or i-1
                    local dx = x + col*scale - floor(width*scale/2)
                    local dy = y + (j-1)*scale - floor(#rows*scale/2)
                    local fill = colors and colors[c] or c
                    for a=0,scale-1 do for b=0,scale-1 do tile(dx+a,dy+b,fill) end end
                end
            end
        end
    end
    local function pond(x,y,a,b)
        oval(x,y,a+2,b+2,"sand-1")
        oval(x,y,a,b,"water")
        oval(x,y,a-3,b-3,"deepwater")
        fish[#fish+1]={cx+x+0.5,cy+y+0.5}
    end
    local function grove(x,y,kind)
        for _,d in ipairs({{-2,1},{2,0},{0,-2},{1,3},{-3,-2}}) do
            trees[#trees+1]={name=kind or "tree-04",position={cx+x+d[1]+0.5,cy+y+d[2]+0.5}}
        end
    end
    local function platform(y, length, trim)
        for x=-length,length do
            for j=-3,3 do
                tile(x,y+j,math.abs(j)==3 and (x%8<5 and trim or "w") or (math.abs(j)<2 and "s" or "w"))
            end
        end
    end
    -- A little moving conveyor of treats around a heart, away from the track.
    local function carousel(x,y,item)
        stamp("heart",x,y)
        for dx=-5,5 do
            for dy=-5,5 do
                if math.max(math.abs(dx),math.abs(dy))==5 then
                    local dir = dy==-5 and dx<5 and east or dx==5 and dy<5 and south
                        or dy==5 and dx>-5 and west or north
                    tile(x+dx,y+dy,"w")
                    loops[#loops+1]={position={cx+x+dx+0.5,cy+y+dy+0.5}, direction=dir, item=item}
                end
            end
        end
    end
    local function finish()
        local batch = {}
        for _, t in pairs(tiles) do batch[#batch+1]=t end
        surface.set_tiles(batch, false, true, true, false)
        for _, spec in ipairs(trees) do
            if surface.can_place_entity(spec) then surface.create_entity(spec) end
        end
        for _, pos in ipairs(fish) do
            if surface.get_tile(pos).collides_with("water_tile") then surface.create_entity{name="fish",position=pos} end
        end
        for i, part in ipairs(loops) do
            local belt=assert(surface.create_entity{name="transport-belt",force="player",
                position=part.position,direction=part.direction})
            if i%3==0 then belt.get_transport_line(1).insert_at_back{name=part.item,count=1} end
        end
        game.forces.player.chart(surface, area)
    end
    return {tile=tile, oval=oval, stamp=stamp, pond=pond, grove=grove, platform=platform, carousel=carousel, finish=finish}
end

-- A consistent, walkable landmark for comparing character zoom on return.
local function plaza(g, color)
    g.oval(0,0,12,9,"s")
    g.oval(0,0,11,8,color)
    g.oval(0,0,10,7,"w")
    g.oval(0,0,8,6,"s")
    for _, x in ipairs({-7,7}) do g.stamp("sparkle",x,0) end
    for _, x in ipairs({-14,14}) do g.stamp("tulip",x,0) end
    g.tile(0,-6,color)
end

local function chest(surface)
    local box=assert(surface.create_entity{name="steel-chest",position={0.5,-5.5},force="player"})
    box.insert{name="raw-fish",count=8}
end

-- A ribbon of flowers and little ponds passes under the camera during the
-- long transitions to the remote gardens. Keep the centre open for walking.
local function trail(surface, direction, trim)
    local g = garden(surface,150*direction,0,130,26)
    for x=-129,129 do
        local y=math.abs(x)>99 and 0 or floor(3*sin(x/15))
        for i=-2,2 do g.tile(x,y+i,math.abs(i)==2 and "s" or "w") end
        if x%9==0 then g.tile(x,y,trim) end
    end
    for i=-3,3 do
        local x, side = i*32, i%2==0 and 1 or -1
        g.pond(x,14*side,10,6)
        g.grove(x-10,9*side)
        g.stamp(i%2==0 and "flower" or "heart",x,-13*side)
        g.grove(x+10,-14*side,"tree-02-red")
    end
    g.finish()
end

local function postOffice(surface, sign)
    local g = garden(surface,300*sign,0,66,52)
    local eastEnd = sign==1
    local trim = eastEnd and "p" or "o"
    for _, side in ipairs({-1,1}) do
        g.pond(39*side,-14,12,9)
        g.grove(52*side,-5,"tree-02-red")
        g.grove(30*side,21)
        g.grove(19*side,-34)
        g.grove(48*side,13)
        g.stamp("tulip",23*side,-10)
        g.stamp("heart",43*side,8)
        g.stamp("flower",19*side,14)
    end
    g.stamp(eastEnd and "bunny" or "cat",0,-22,false,2,eastEnd and {w="p",p="r"} or {w="y"})
    for x=18,65 do
        for y=-2,2 do g.tile(-x*sign,y,math.abs(y)==2 and "s" or "w") end
    end
    g.oval(0,16,13,10,"grass-2")
    g.stamp(eastEnd and "carrot" or "letter",0,16)
    g.platform(1,17,trim)
    g.finish()
end

local function lilyPond(surface)
    local g = garden(surface,300,0,70,55)
    g.pond(0,0,53,39)
    g.oval(0,-5,26,32,"grass-1")
    g.oval(0,0,10,9,"green-refined-concrete")
    g.oval(0,0,8,7,"l")
    for x=-69,-8 do
        for y=-2,2 do g.tile(x,y,math.abs(y)==2 and "s" or "w") end
    end
    g.stamp("frog",0,-21,false,2)
    g.stamp("heart",0,16)
    for _, side in ipairs({-1,1}) do
        for j=-1,1 do
            local x,y=side*(j==0 and 42 or 33), j*18
            g.oval(x,y,7,6,"grass-1")
            if side==1 or j~=0 then g.stamp(j==0 and "sparkle" or "flower",x,y) end
        end
        g.grove(54*side,13)
        g.grove(46*side,-29,"tree-02-red")
        g.grove(20*side,37)
        g.stamp("tulip",15*side,9)
    end
    g.finish()
end

local function moonBase(surface)
    local g = garden(surface,300,0,69,56)
    g.oval(0,0,59,45,"water")
    g.oval(0,0,56,42,"deepwater")
    g.oval(0,0,25,8,"sand-1")
    g.stamp("moon",-13,-21,false,2)
    g.stamp("planet",23,-14)
    for _,p in ipairs({{-36,-15},{9,-24},{38,10},{-22,21},{0,33},{-44,3}}) do
        g.stamp("star",p[1],p[2])
    end
    for _,p in ipairs({{-27,-26},{-8,-22},{6,-11},{42,-7},{-33,12},{27,20},{0,-31}}) do
        g.stamp("sparkle",p[1],p[2])
    end
    for i,c in ipairs({"v","b","c","p"}) do
        for x=-11,12 do g.tile(x,13+i+floor(5*sin((x+11)/15)),c) end
    end
    g.stamp("heart",16,20)
    g.platform(1,17,"v")
    g.finish()
end

local function welcome(surface, fixture)
    local g = garden(surface,0,0,48,41)
    local isPost = fixture=="Rail"
    local isPond = fixture=="Spider"
    local symbol = isPost and "letter" or isPond and "frog" or "planet"
    local trim = isPost and "p" or isPond and "l" or "v"
    for _, side in ipairs({-1,1}) do
        if isPost or (isPond and side==1) then
            for x=10,46 do
                for y=-2,2 do g.tile(x*side,y,math.abs(y)==2 and "s" or "w") end
            end
        end
        g.pond(side*26,-14,10,7)
        g.grove(side*18,-10)
        g.grove(side*33,9,"tree-02-red")
        g.grove(side*14,22)
        g.stamp(isPost and "tulip" or isPond and "flower" or "star",side*23,13)
    end
    g.stamp(symbol,0,-19,false,1,isPost and {w="c"} or nil)
    g.carousel(0,19,isPost and "copper-plate" or isPond and "raw-fish" or "electronic-circuit")
    plaza(g,trim)
    g.finish()
    chest(surface)
end

local function honeycomb(g,x,y)
    for dy=-6,6 do
        local a=math.min(7,10-math.abs(dy))
        for dx=-a,a do
            g.tile(x+dx,y+dy,(math.abs(dx)==a or math.abs(dy)==6) and "o" or "y")
        end
    end
end

local function shuttles(surface)
    local g=garden(surface,0,0,123,66)
    for _,side in ipairs({-1,1}) do
        for _,x in ipairs({-78,-26,26,78}) do
            local y = 39*side
            g.stamp("bee",x,y,x*side>0)
            g.stamp("flower",x+13,y-6*side)
            g.grove(x-14,y+4*side,"tree-04")
            g.stamp("sparkle",x-12,y-5*side)
        end
        for _,x in ipairs({-52,0,52}) do
            honeycomb(g,x,37*side)
            g.grove(x,50*side,"tree-02-red")
        end
        g.pond(43*side,0,16,11)
        g.grove(59*side,-6)
        g.grove(28*side,9)
        g.stamp("flower",45*side,-1)
        g.stamp("heart",92*side,0)
        g.carousel(76*side,0,"copper-plate")
        g.platform(21*side,94,side==1 and "o" or "c")
    end
    plaza(g,"y")
    g.finish()
    chest(surface)
end

local function wagons(surface, idle)
    local g=garden(surface,0,0,123,76)
    for _, side in ipairs({-1,1}) do
        g.grove(99*side,8,"tree-02-red")
        g.grove(94*side,39)
        g.grove(61*side,-18)
        g.grove(34*side,10)
        g.grove(18*side,-17,"tree-02-red")
        g.pond(42*side,-10,14,10)
        g.stamp(idle and "cap" or "flower",43*side,7)
        g.stamp("heart",24*side,1)
        g.stamp("sparkle",89*side,7)
        g.carousel(75*side,1,idle and "electronic-circuit" or "raw-fish")
        if idle then
            local fur = side==1 and {p="o",r="p",w="y"} or {p="c",w="b"}
            g.stamp("kitten",64*side,41,side==1,2,fur)
            g.stamp("z",48*side,29)
            g.stamp("z",42*side,36)
            g.grove(39*side,51,"tree-08-red")
            g.stamp("cap",29*side,42)
            g.stamp("tulip",23*side,31)
        else
            g.pond(57*side,44,42,16)
            g.stamp("duck",78*side,43,side==-1)
            for j=1,3 do
                g.stamp("chick",side*(75-j*14),45+(j%2)*2,side==-1)
            end
            g.stamp("flower",23*side,41)
            g.stamp("heart",55*side,35)
            g.grove(32*side,59)
        end
    end
    g.stamp(idle and "moon" or "duck",0,-20)
    g.stamp(idle and "kitten" or "duck",0,42,false,2)
    g.platform(21,94,idle and "p" or "c")
    plaza(g,idle and "v" or "y")
    g.finish()
    chest(surface)
end

-- An optional scavenger hunt on foot. All six wooden boxes are reachable
-- without crossing any active track or changing the trainsaver target pool.
local souvenirs = {
    Rail     = {-9,-19,"copper-plate"},
    Spider   = {300,20,"electronic-circuit"},
    Away     = {10,-21,"stone"},
    Shuttles = {-69,0,"sulfur"},
    Wagons   = {38,8,"raw-fish"},
    Idle     = {-35,9,"small-lamp"},
}

return function(fixture, home, away)
    -- Keep the freeplay wreck and its debris out of the landscaped spawn.
    remote.call("freeplay","set_disable_crashsite",true)
    remote.call("freeplay","set_skip_intro",true)
    home.always_day=true
    home.daytime=0
    if fixture=="Shuttles" then
        shuttles(home)
    elseif fixture=="Wagons" or fixture=="Idle" then
        wagons(home, fixture=="Idle")
    else
        if fixture=="Rail" then
            trail(home,-1,"o")
            trail(home,1,"p")
            postOffice(home,-1)
            postOffice(home,1)
        elseif fixture=="Spider" then
            trail(home,1,"l")
            lilyPond(home)
        else
            away.always_day=true
            away.daytime=0
            moonBase(away)
        end
        welcome(home,fixture)
    end
    local gift = souvenirs[fixture]
    local cache = assert(home.create_entity{
        name="wooden-chest", position={gift[1]+0.5,gift[2]+0.5}, force="player"
    })
    assert(cache.insert{name=gift[3],count=1}==1)
end
