local QBCore = exports['qb-core']:GetCoreObject()

local hudVisible = false
local testActive = false
local testState = "idle" -- "idle", "ready", "measuring", "done"
local startTime = 0
local time0to100 = 0.0
local topSpeed = 0.0

-- Caching for vehicle theoretical limits
local currentVehicle = 0
local cachedDynoTime = 0.0
local cachedDynoTopSpeed = 0.0

-- Mathematical simulation of vehicle performance under ideal conditions
local function SimulateVehiclePerformance(veh)
    -- 1. Get handling values with sensible defaults
    local mass = GetVehicleHandlingFloat(veh, 'CHandlingData', 'fMass')
    if not mass or mass <= 0.0 then mass = 1500.0 end
    
    local driveForce = GetVehicleHandlingFloat(veh, 'CHandlingData', 'fInitialDriveForce')
    if not driveForce or driveForce <= 0.0 then driveForce = 0.25 end
    
    local drag = GetVehicleHandlingFloat(veh, 'CHandlingData', 'fInitialDragCoeff')
    if not drag or drag <= 0.0 then drag = 10.0 end
    
    local maxFlatVel = GetVehicleHandlingFloat(veh, 'CHandlingData', 'fInitialDriveMaxFlatVel')
    if not maxFlatVel or maxFlatVel <= 0.0 then 
        maxFlatVel = 50.0 
    else
        maxFlatVel = maxFlatVel / 3.6 -- Convert from handling.meta km/h to m/s
    end
    
    local gears = GetVehicleHandlingInt(veh, 'CHandlingData', 'nInitialDriveGears')
    if not gears or gears <= 0 then gears = 5 end
    
    local clutchScale = GetVehicleHandlingFloat(veh, 'CHandlingData', 'fClutchChangeRateScaleUpShift')
    if not clutchScale or clutchScale <= 0.0 then clutchScale = 5.0 end
    
    local tractionMax = GetVehicleHandlingFloat(veh, 'CHandlingData', 'fTractionCurveMax')
    if not tractionMax or tractionMax <= 0.0 then tractionMax = 2.0 end

    -- 2. Handle mods multipliers (approximate real-time game increases)
    local engineMod = GetVehicleMod(veh, 11)
    local transmissionMod = GetVehicleMod(veh, 13)
    local turboMod = IsToggleModOn(veh, 18)

    local modPower = 1.0
    if engineMod >= 0 then
        modPower = modPower + (engineMod + 1) * 0.05
    end
    if turboMod then
        modPower = modPower + 0.20
    end
    if transmissionMod >= 0 then
        modPower = modPower + (transmissionMod + 1) * 0.02
    end

    -- 3. Run step-by-step Euler physics integration loop (10ms steps)
    local v = 0.0 -- current speed in m/s
    local t = 0.0 -- current time in seconds
    local dt = 0.01
    local simulatedTime0to100 = nil
    local currentGear = 1
    local gearShiftTimer = 0.0

    local dragConst = drag * 0.00019 -- Aerodynamic drag constant (matches GTA V air resistance)
    local baseAccFactor = 25.5 * driveForce * modPower
    local tractionLimit = tractionMax * 9.81 * 0.9 -- Traction force limit (m/s^2)

    while t < 30.0 do
        local gearMaxVel = (currentGear / gears) * maxFlatVel
        local rpm = v / gearMaxVel
        if rpm > 1.0 then rpm = 1.0 end

        local wasShifting = (gearShiftTimer > 0.0001)

        -- Calculate drive acceleration
        local acc = 0.0
        if not wasShifting then
            gearShiftTimer = 0.0
            -- Engine force curve: peak torque at low-mid, drops off near redline
            local torqueCurve = 1.2 - 0.7 * (rpm * rpm)
            acc = baseAccFactor * torqueCurve
            
            -- Traction limit limits starting acceleration
            if v < 15.0 then
                acc = math.min(acc, tractionLimit)
            end
        else
            -- Clutched / Gear shifting delay
            gearShiftTimer = gearShiftTimer - dt
        end

        -- Aerodynamic drag acceleration (independent of mass in GTA V)
        local dragAcc = (v * v) * dragConst
        
        -- Net acceleration
        local netAcc = acc - dragAcc
        if netAcc < 0.0 then netAcc = 0.0 end

        -- Apply integration
        v = v + netAcc * dt
        t = t + dt

        -- Handle gear shifts
        if gearShiftTimer <= 0.0001 and currentGear < gears and v >= gearMaxVel * 0.95 then
            currentGear = currentGear + 1
            local shiftMultiplier = 1.0
            if transmissionMod >= 0 then
                shiftMultiplier = 1.0 - (transmissionMod + 1) * 0.15
            end
            gearShiftTimer = (1.0 / clutchScale) * shiftMultiplier
        end

        -- Record 0-100 km/h (27.778 m/s)
        if v >= 27.778 and not simulatedTime0to100 then
            simulatedTime0to100 = t
        end

        -- Stop if vehicle acceleration has stabilized
        if netAcc < 0.01 and not wasShifting and t > 5.0 then
            break
        end
    end

    -- Fallbacks
    local simulatedTopSpeedKMH = v * 3.6
    if not simulatedTime0to100 then
        if simulatedTopSpeedKMH < 100.0 then
            simulatedTime0to100 = -1.0 -- Cannot reach 100
        else
            simulatedTime0to100 = 99.9
        end
    end

    return {
        time0to100 = simulatedTime0to100,
        topSpeedKMH = simulatedTopSpeedKMH
    }
end

-- Run virtual dyno and display results
-- Command to toggle the speed test HUD
RegisterCommand('speedtest', function()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    
    if veh == 0 then
        QBCore.Functions.Notify('You must be inside a vehicle to use the speed test.', 'error')
        return
    end

    hudVisible = not hudVisible
    if hudVisible then
        testActive = true
        testState = "idle"
        topSpeed = 0.0
        time0to100 = 0.0

        -- Recalculate benchmark limits if vehicle changed
        if currentVehicle ~= veh then
            local results = SimulateVehiclePerformance(veh)
            cachedDynoTime = results.time0to100
            cachedDynoTopSpeed = results.topSpeedKMH
            currentVehicle = veh
        end

        SendNUIMessage({
            action = "show",
            visible = true
        })
    else
        testActive = false
        SendNUIMessage({
            action = "show",
            visible = false
        })
    end
end, false)

-- Register command suggestions
TriggerEvent('chat:addSuggestion', '/speedtest', 'Toggle the 0-100 km/h and Top Speed performance HUD')

-- Performance tracking thread
Citizen.CreateThread(function()
    while true do
        if testActive then
            local ped = PlayerPedId()
            local veh = GetVehiclePedIsIn(ped, false)
            
            if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
                -- Recalculate benchmark limits if vehicle changed while driving
                if currentVehicle ~= veh then
                    local results = SimulateVehiclePerformance(veh)
                    cachedDynoTime = results.time0to100
                    cachedDynoTopSpeed = results.topSpeedKMH
                    currentVehicle = veh
                end

                local speedMPS = GetEntitySpeed(veh)
                local speedKMH = speedMPS * 3.6
                
                -- State Machine
                if testState == "idle" then
                    topSpeed = 0.0
                    time0to100 = 0.0
                    if speedKMH < 0.5 then
                        testState = "ready"
                    end
                elseif testState == "ready" then
                    if speedKMH > 1.0 then
                        startTime = GetGameTimer()
                        testState = "measuring"
                    end
                elseif testState == "measuring" then
                    if speedKMH > topSpeed then
                        topSpeed = speedKMH
                    end
                    
                    if speedKMH >= 100.0 then
                        time0to100 = (GetGameTimer() - startTime) / 1000.0
                        testState = "done"
                    end
                    
                    if speedKMH < 0.5 then
                        testState = "ready"
                    end
                elseif testState == "done" then
                    if speedKMH > topSpeed then
                        topSpeed = speedKMH
                    end
                    
                    if speedKMH < 0.5 then
                        testState = "ready"
                        time0to100 = 0.0
                        topSpeed = 0.0
                    end
                end
                
                -- Calculate elapsed time live if measuring
                local liveTime = 0.0
                if testState == "measuring" then
                    liveTime = (GetGameTimer() - startTime) / 1000.0
                elseif testState == "done" then
                    liveTime = time0to100
                end
                
                SendNUIMessage({
                    action = "update",
                    speed = math.floor(speedKMH),
                    topSpeed = math.floor(topSpeed),
                    time = liveTime,
                    state = testState,
                    benchTime = cachedDynoTime,
                    benchSpeed = math.floor(cachedDynoTopSpeed)
                })
                Citizen.Wait(50) -- Smooth 20 FPS updates
            else
                -- Exited vehicle or not driver, turn off
                hudVisible = false
                testActive = false
                currentVehicle = 0
                cachedDynoTime = 0.0
                cachedDynoTopSpeed = 0.0
                SendNUIMessage({
                    action = "show",
                    visible = false
                })
                Citizen.Wait(1000)
            end
        else
            Citizen.Wait(500)
        end
    end
end)
