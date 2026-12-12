
-- PVFINDER V3 | AUTO NODE | SIN PANEL
-- Registro automatico, sin keys manuales
-- Solo lectura de datos replicados en el cliente

local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local AREAS = {
    cherryblossom = "Cherry Blossom",
    lightdark = "Light Dark",
    angelsdemons = "Light Dark",
    titantemple = "Titan Temple",
    enchantedforest = "Enchanted Forest"
}

-- Todas las rarezas del catalogo; sin filtro TOP.
local function allRarity(asset)
    local r = type(asset) == "table" and asset.Rarity or nil
    if type(r) == "table" then
        return tostring(r.DisplayName or r._id or "Desconocida")
    elseif type(r) == "string" then
        return r
    end
    return "Desconocida"
end

local function norm(x)
    return tostring(x or ""):lower():gsub("[^%w]", "")
end

local function module(path)
    local node = RS
    for _, part in ipairs(path) do
        node = node:FindFirstChild(part)
        if not node then return nil end
    end
    if not node:IsA("ModuleScript") then return nil end
    local ok, value = pcall(require, node)
    return ok and value or nil
end

local EggState = module({"Client", "EggState"})
local Assets = module({"Data", "Assets"})
local Mutations = module({"Shared", "Modules", "Mutations"})
local EggRecords = module({"Shared", "Util", "EggRecords"})
local HalloweenPets = module({"Data", "HalloweenPets"})

local DIR = type(Assets) == "table"
    and type(Assets.Directory) == "table"
    and Assets.Directory or {}

local SPECS = type(HalloweenPets) == "table"
    and type(HalloweenPets.Specs) == "table"
    and HalloweenPets.Specs or {}

-- CATALOGO V3

local index = {}

local function addAlias(name, asset, id)
    local k = norm(name)
    if k == "" or type(asset) ~= "table" then return end

    local old = index[k]
    if old == nil then
        index[k] = {
            asset = asset,
            id = tostring(id)
        }
    elseif old ~= false and old.id ~= tostring(id) then
        index[k] = false
    end
end

for id, data in pairs(DIR) do
    if type(data) == "table" then
        addAlias(id, data, id)
        addAlias(data.DisplayName, data, id)
    end
end

for key, spec in pairs(SPECS) do
    if type(spec) == "table" then
        local id = tostring(spec.Id or key)
        local data = DIR[id] or DIR[key]

        if type(data) == "table" then
            addAlias(id, data, id)
            addAlias(key, data, id)
            addAlias(spec.EggSource, data, id)
            addAlias(spec.EggModel, data, id)
        end
    end
end

local function findAsset(source)
    local k = norm(source)

    if k == "" or k == "halloweenegg" then
        return nil
    end

    local match = index[k]

    if type(match) == "table" then
        return match.asset, match.id
    end

    local direct = DIR[tostring(source)]

    if type(direct) == "table" then
        return direct, tostring(source)
    end

    return nil
end

local function rarity(asset)
    return allRarity(asset)
end

local function scaleFactor(scale)
    if scale > 5 then
        return (scale / 5)^1.2 * 19.637875755794113
    end

    return scale^1.85
end

local function earnings(asset, scale, muts)
    local base = type(asset) == "table"
        and tonumber(asset.EarningRate) or nil

    if not base then return nil end

    local mult = 1

    if type(muts) == "table"
        and type(Mutations) == "table"
        and type(Mutations.EarningsFor) == "function" then

        local ok, value = pcall(Mutations.EarningsFor, muts)

        if ok and type(value) == "number" and value > 0 then
            mult = value
        end
    end

    return base * scaleFactor(scale) * mult
end

local function weight(id, scale)
    if type(EggRecords) == "table"
        and type(EggRecords.WeightKgForScale) == "function" then

        local ok, n = pcall(
            EggRecords.WeightKgForScale,
            id,
            scale
        )

        if ok then
            return tonumber(n)
        end
    end

    return nil
end

local function mutationNames(muts)
    if type(muts) ~= "table" then
        return "Sin datos"
    end

    local a = {}

    for k, v in pairs(muts) do
        if v == true then
            table.insert(a, tostring(k))
        elseif type(v) == "string" then
            table.insert(a, v)
        end
    end

    table.sort(a)

    return #a == 0 and "Ninguna"
        or table.concat(a, ", ")
end

local function getScale(model)
    if model:IsA("Model") then
        local ok, n = pcall(function()
            return model:GetScale()
        end)

        if ok and type(n) == "number" then
            return n
        end
    end

    return 1
end

local function halloweenZone(obj)
    local attr = obj:GetAttribute("Zone")

    if attr ~= nil then
        return tostring(attr)
    end

    local dimension = workspace:FindFirstChild("HalloweenDimension")
    local zones = dimension and dimension:FindFirstChild("Zones")

    if zones then
        local ok, pos = pcall(function()
            return obj:IsA("Model")
                and obj:GetPivot().Position or obj.Position
        end)

        if ok and typeof(pos) == "Vector3" then
            for i = 3, 1, -1 do
                local part = zones:FindFirstChild("Zone" .. i)

                if part and part:IsA("BasePart") then
                    local p = part.CFrame:PointToObjectSpace(pos)

                    if math.abs(p.X) <= part.Size.X / 2
                        and math.abs(p.Z) <= part.Size.Z / 2 then
                        return tostring(i)
                    end
                end
            end
        end
    end

    return "?"
end

-- ESCANER V3 ORIGINAL

local knownNames = {}
-- Cuando Halloween no expone UID, crear ID estable durante esta sesion.
-- No utilizar el indice de GetChildren, porque cambia al aparecer/desaparecer.
local localEggIDs = setmetatable({}, {__mode = "k"})

local function collect()
    local rows = {}
    local seen = {}
    local scopes = {}

    -- REGISTRO GLOBAL

    if type(EggState) == "table"
        and type(EggState.ReadFieldEggs) == "function" then

        local ok, snap = pcall(EggState.ReadFieldEggs)

        if ok and type(snap) == "table"
            and type(snap.Records) == "table" then

            table.insert(scopes, "G")
            for key, rec in pairs(snap.Records) do
                if type(rec) == "table" then
                    local zone = AREAS[norm(rec.AreaId)] or tostring(rec.AreaId or "Desconocido")
                    local state = tostring(rec.State or "?")
                    local uid = tostring(rec.Uid or key)

                    if zone
                        and (state == "Slot" or state == "Dropped")
                        and not seen["G/" .. uid] then

                        seen["G/" .. uid] = true

                        local asset, id = findAsset(rec.AssetCategory)
                        local r = rarity(asset)

                        if asset then
                            local scale = tonumber(rec.AssetScale) or 1
                            local muts = type(rec.Mutations) == "table"
                                and rec.Mutations or {}

                            table.insert(rows, {
                                name = tostring(asset.DisplayName or id),
                                rarity = r,
                                zone = zone,
                                uid = uid,
                                status = state,
                                cash = earnings(asset, scale, muts),
                                kg = weight(id, scale),
                                scale = scale,
                                muts = mutationNames(muts),
                                source = "GLOBAL"
                            })
                        end
                    end
                end
            end
        end
    end

    -- HALLOWEEN

    local dim = workspace:FindFirstChild("HalloweenDimension")
    local eggs = dim and dim:FindFirstChild("WorldEggs")

    if eggs then
        table.insert(scopes, "H")
        for idx, obj in ipairs(eggs:GetChildren()) do
            local rawUid = obj:GetAttribute("HalloweenEggUid")
            if not rawUid then
                if not localEggIDs[obj] then
                    localEggIDs[obj] = "local-" .. HttpService:GenerateGUID(false)
                end
                rawUid = localEggIDs[obj]
            end
            local uid = tostring(rawUid)

            local source = obj:GetAttribute("PreparedSourceName")

            if source and tostring(source) ~= "" then
                knownNames[uid] = tostring(source)
            else
                source = knownNames[uid]
            end

            if source and norm(source) ~= "halloweenegg" then
                local asset = findAsset(source)
                local r = rarity(asset)

                if asset and not seen["H/" .. uid] then
                    seen["H/" .. uid] = true

                    local scale = getScale(obj)

                    table.insert(rows, {
                        name = tostring(asset.DisplayName or source),
                        rarity = r,
                        zone = "Halloween Z" .. halloweenZone(obj),
                        uid = uid,
                        status = "WorldEgg",
                        cash = earnings(asset, scale, nil),
                        kg = nil,
                        scale = scale,
                        muts = "No expuestas",
                        source = "HALLOWEEN"
                    })
                end
            end
        end
    end

    table.sort(rows, function(a, b)
        if (a.cash or -1) == (b.cash or -1) then
            return a.uid < b.uid
        end

        return (a.cash or -1) > (b.cash or -1)
    end)

    return rows, scopes
end

-- PVFINDER BOT HOP V1 | Registro, escaneo, snapshot, salto coordinado
-- Las mismas fuentes/ingresos de V3, sin panel.
-- REQUIERE /api/hop/start, /api/hop/next y /api/hop/snapshot.
local BASE = "https://pvfinder.onrender.com"
local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local player = Players.LocalPlayer
if not player then warn("[PVFINDER] No hay LocalPlayer");return end

local ENV = (type(getgenv)=="function" and getgenv()) or _G
if type(ENV.PVF_AUTO_NODE_STOP)=="function" then pcall(ENV.PVF_AUTO_NODE_STOP) end
if type(ENV.PVFINDER_V3_FEED_STOP)=="function" then pcall(ENV.PVFINDER_V3_FEED_STOP) end
if type(ENV.PVF_HOP_STOP)=="function" then pcall(ENV.PVF_HOP_STOP) end
local running=true
ENV.PVF_HOP_STOP=function() running=false end
local PLACE=tonumber(game.PlaceId)
local JOB=tostring(game.JobId or "")
local AUTH_FILE="PVFinder_Hop_Auth_"..tostring(player.UserId)..".txt"
local session=""
local retryDelay=3
local assignedJob=nil
local function status(message)
    ENV.PVF_HOP_STATUS=tostring(message)
    print("[PVFINDER HOP] "..tostring(message))
end
local function requestFunction()
    if type(request)=="function" then return request end
    if type(http_request)=="function" then return http_request end
    if type(syn)=="table" and type(syn.request)=="function" then return syn.request end
    if type(http)=="table" and type(http.request)=="function" then return http.request end
    return nil
end
local REQUEST=requestFunction()
if not REQUEST then status("SIN HTTP DELTA; no se puede coordinar ni enviar");return end
local function http(method,url,data,auth)
    local headers={["Accept"]="application/json"}
    local opt={Url=url,Method=method,Headers=headers,Timeout=20}
    if data~=nil then
        headers["Content-Type"]="application/json"
        opt.Body=HttpService:JSONEncode(data)
    end
    if auth and auth~="" then headers.Authorization="Bearer "..auth end
    local ok,res=pcall(REQUEST,opt)
    if not ok or type(res)~="table" then return 0,nil end
    local code=tonumber(res.StatusCode or res.Status or res.status_code) or 0
    local parsedOk,parsed=pcall(function()return HttpService:JSONDecode(tostring(res.Body or "{}"))end)
    return code,parsedOk and type(parsed)=="table" and parsed or nil
end
local function api(path,data)
    return http("POST",BASE..path,data,session)
end
local function loadSession()
    if type(ENV.PVF_HOP_TOKEN)=="string" then session=ENV.PVF_HOP_TOKEN end
    if session=="" and type(readfile)=="function" then
        local ok,value=pcall(readfile,AUTH_FILE)
        if ok and type(value)=="string" then session=value end
    end
    if type(session)~="string" or not session:match("^pvfa_[%w_%-]+$") then session="" end
end
local function saveSession(token)
    session=token
    ENV.PVF_HOP_TOKEN=token
    if type(writefile)=="function" then pcall(writefile,AUTH_FILE,token) end
end
local function enroll()
    if session~="" then return true end
    local code,res=http("POST",BASE.."/api/collector/register",{place_id=PLACE,server_id=JOB},nil)
    if code==201 and res and res.ok and type(res.session_token)=="string" then
        saveSession(res.session_token)
        status("Nodo registrado | "..tostring(res.label or "PVFINDER"))
        return true
    end
    status("REGISTRO HTTP "..tostring(code).." | verifica registro automatico en Render")
    return false
end
local function ensureStart()
    for attempt=1,3 do
        if not running then return nil end
        if enroll() then
            local code,res=api("/api/hop/start",{place_id=PLACE,server_id=JOB})
            if code==200 and res and res.ok then
                return res.scan==true
            end
            if code==401 then
                status("Sesion caducada; renovando")
                saveSession("")
            else
                status("RESERVA ACTUAL HTTP "..tostring(code))
            end
        end
        task.wait(math.min(2*attempt,6))
    end
    return nil
end
local function money(n)
    n=tonumber(n)
    if not n then return "N/D" end
    if n>=1e12 then return string.format("$%.2fT/s",n/1e12) end
    if n>=1e9 then return string.format("$%.2fB/s",n/1e9) end
    if n>=1e6 then return string.format("$%.2fM/s",n/1e6) end
    return string.format("$%.0f/s",n)
end
local function pack(rows,scopes)
    local items={}
    for _,r in ipairs(rows) do
        local cash=tonumber(r.cash)
        if cash and (cash<0 or cash~=cash or cash==math.huge) then cash=nil end
        items[#items+1]={
            place_id=PLACE, server_id=JOB,
            egg_id=(r.source=="HALLOWEEN" and "H/" or "G/")..tostring(r.uid),
            egg_name=tostring(r.name),rarity=r.rarity,biome=r.zone,
            income_per_second=cash,
            income_type=cash and "ESTIMADO" or "DESCONOCIDO",
            weight_kg=r.kg,
            mutation=(r.muts=="Sin datos" or r.muts=="No expuestas") and nil or r.muts
        }
    end
    return {place_id=PLACE,server_id=JOB,items=items,scopes=(#rows<=500) and scopes or {}}
end
local function scanAndSend()
    local rows,scopes=nil,nil
    local deadline=os.clock()+16
    while running and os.clock()<deadline do
        local ok,a,b=pcall(collect)
        if ok and type(a)=="table" and type(b)=="table" and #b>0 then
            -- Dejar que terminen de replicarse los datos de las fuentes.
            task.wait(1)
            local ok2,a2,b2=pcall(collect)
            if ok2 and type(a2)=="table" and type(b2)=="table" and #b2>0 then
                rows,scopes=a2,b2
            else rows,scopes=a,b end
            break
        end
        task.wait(0.6)
    end
    if not rows then
        status("SIN FUENTES: no enviamos ni marcamos el servidor; reintentando")
        return false
    end
    if #rows>500 then
        status("MAS DE 500 DETECCIONES; no enviamos datos truncados")
        return false
    end
    status("ESCANEO "..tostring(#rows).." | G/H: "..table.concat(scopes,","))
    if #rows>0 then status("TOP: "..tostring(rows[1].name).." "..money(rows[1].cash)) end
    local payload=pack(rows,scopes)
    for attempt=1,4 do
        if not running then return false end
        local code,res=api("/api/hop/snapshot",payload)
        if code==200 and res and res.ok then
            status("SNAPSHOT OK | "..tostring(res.accepted or #rows).." huevos | JobId "..JOB)
            return true
        elseif code==409 then
            status("JOBID ya reportado u ocupado; evitando duplicacion")
            return true
        elseif code==401 then
            status("AUTH 401; renovando y validando reserva")
            saveSession("")
            local scan=ensureStart()
            if scan==false then return true end
            if scan==nil then return false end
        else
            status("ENVIO HTTP "..tostring(code).." | intento "..attempt)
        end
        task.wait(attempt*2)
    end
    return false
end
local function serverPage(cursor)
    local url="https://games.roblox.com/v1/games/"..tostring(PLACE).."/servers/Public?sortOrder=Asc&limit=100"
    if cursor and cursor~="" then
        -- Las cursors suelen ser URL-safe pero se escapan por precaucion.
        local s=tostring(cursor):gsub("([^%w%-_%.~])",function(c)return string.format("%%%02X",string.byte(c)) end)
        url=url.."&cursor="..s
    end
    local code,data=http("GET",url,nil,nil)
    if code~=200 or not data or type(data.data)~="table" then
        return nil,nil,code
    end
    local candidates={}
    for _,item in ipairs(data.data) do
        local id=type(item)=="table" and item.id or nil
        local playing=type(item)=="table" and tonumber(item.playing) or nil
        local maxPlayers=type(item)=="table" and tonumber(item.maxPlayers) or nil
        if type(id)=="string" and id~=JOB and playing and maxPlayers
            and playing<maxPlayers then
            candidates[#candidates+1]=id
        end
    end
    return candidates,data.nextPageCursor,code
end
local function teleportTo(job)
    assignedJob=job
    -- Pedir a Delta que vuelva a ejecutar el bot al entrar al nuevo JobId.
    local queue=(type(queue_on_teleport)=="function" and queue_on_teleport)
        or (type(syn)=="table" and type(syn.queue_on_teleport)=="function" and syn.queue_on_teleport)
    if queue then
        local okQueue=pcall(queue,"loadstring(game:HttpGet('https://pvfinder.onrender.com/bot-hop.lua'))()")
        if not okQueue then status("No se pudo preparar el auto-inicio tras teleport") end
    else
        status("Delta no ofrece queue_on_teleport: activa Auto Execute para continuar tras el salto")
    end
    local failed=false
    local conn
    conn=TeleportService.TeleportInitFailed:Connect(function(plr,result,err)
        if plr==player then
            failed=true
            status("JOIN FALLIDO "..tostring(result).." | "..tostring(err))
            api("/api/hop/release",{place_id=PLACE,server_id=job})
            assignedJob=nil
        end
    end)
    -- Solo entrada a instancia especifica: no teletransportar a servidor aleatorio.
    local ok,err=pcall(function()
        TeleportService:TeleportToPlaceInstance(PLACE,job,player)
    end)
    if not ok then
        status("TELEPORT NO DISPONIBLE: "..tostring(err))
        api("/api/hop/release",{place_id=PLACE,server_id=job})
        if conn then conn:Disconnect() end
        assignedJob=nil
        return false
    end
    status("TELEPORT solicitado al JobId "..job)
    task.wait(8)
    if conn then conn:Disconnect() end
    if failed then return false end
    if game.JobId==JOB then
        -- Si la instancia no cambia, liberar reserva y continuar buscando.
        api("/api/hop/release",{place_id=PLACE,server_id=job})
        status("Roblox no cambio de servidor; buscando otro")
        assignedJob=nil
        return false
    end
    return true
end
local function hop()
    local cursor=nil
    for page=1,8 do
        if not running then return false end
        local candidates,nextCursor,code=serverPage(cursor)
        if not candidates then
            status("ROBLOX API HTTP "..tostring(code).."; buscando servidores en 12 s")
            return false
        end
        if #candidates>0 then
            local rc,choice=api("/api/hop/next",{
                place_id=PLACE,current_server=JOB,candidates=candidates
            })
            if rc==200 and choice and type(choice.server_id)=="string" then
                local job=choice.server_id
                status("RESERVA EXCLUSIVA "..job)
                if teleportTo(job) then return true end
            elseif rc~=200 then
                status("COORDINADOR HTTP "..tostring(rc))
                return false
            end
        end
        cursor=nextCursor
        if not cursor or cursor=="" then break end
    end
    status("No hay servidores nuevos disponibles (max 8 paginas)")
    return false
end
if not game:IsLoaded() then game.Loaded:Wait() end
if not PLACE or JOB=="" then status("SIN PLACEID / JOBID");return end
status("PVFinder Bot Hop V1 | servidor actual "..JOB)
loadSession()
task.spawn(function()
    while running do
        local scan=ensureStart()
        if scan==true then
            local delivered=scanAndSend()
            if not delivered then
                status("Sin confirmacion: reintentando mismo servidor, SIN HOP")
                task.wait(8)
            else
                if not hop() then task.wait(12) end
            end
        elseif scan==false then
            status("SERVIDOR OCUPADO O YA VISITADO; SIN REENVIO")
            if not hop() then task.wait(12) end
        else
            status("SIN COORDINADOR: evitando datos duplicados")
            task.wait(12)
        end
    end
end)