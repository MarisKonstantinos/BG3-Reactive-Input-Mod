-- SERVER SIDE
-- Damage mod: When an enemy starts an attack (not a spell) the combat pauses and a dodge window opens up
-- The server is waiting for input from client during this window and the combat resumes by either input (player dodging) or timeout

print("My SE mod is loaded successfully! Github files work flawlesly.")

---------------------------------------------------------------------------
-- CONFIG
---------------------------------------------------------------------------
local BAR_MS = 1500 --This is to sync server and client because they have a few frames of difference.
local Config = {
    TIMEOUT_MS              = BAR_MS + 250,    -- Add a small offset because client moves a few frames later.
    PAUSES_PER_TURN         = 1,        -- How many pauses the player gets per turn (he can only dodge one attack)
    DEBUG                   = true,      -- Set to false to silence all the log lines
    PERFECT_DODGE           = "INVULNERABLE",
    GOOD_DODGE              = "GOOD_DODGE",
    MISSED_DODGE            = "MISS_DODGE"
}

---------------------------------------------------------------------------
-- STATE
---------------------------------------------------------------------------
local State = {
    activeCombat    = nil,                      -- The UUID of current active combat
    pauseCombat     = nil,                      -- The UUID of the current active combat when it's paused
    pausesLeft      = Config.PAUSES_PER_TURN,   -- Counter to check how many times we paused each turn. Also, reset it each turn starts
    pauseID         = 0,                        -- Hold specific ID for every attack so we don't unfreeze other attacks
    waitForButton   = false,                    -- Boolean to check if the dodge window is open aka waiting for input
    dodgedAttack    = "miss",                     -- If the player successfully parried the attack
    defender        = nil
}

---------------------------------------------------------------------------
-- NETWORK CHANNELS
---------------------------------------------------------------------------
local ButtonChannel =   Ext.Net.CreateChannel(ModuleUUID,"Input channel")   -- client -> server
local DodgeWindow   =   Ext.Net.CreateChannel(ModuleUUID,"DodgeWindow")     -- server -> client

---------------------------------------------------------------------------
-- HELPERS
---------------------------------------------------------------------------
local function Log(...)
    if Config.DEBUG then _P(...) end
end

-- A shortcut to register listeners. this is the normal way: Ext.Osiris.RegisterListener(name, arity, timing, function(...)
--@param string     event name
--@param int        number of parameters of the event
--@param string     "before" or "after" Osiris own handling
--@param function   
local function ListenTo(name, arity, timing, handler)
    Ext.Osiris.RegisterListener(name, arity, timing, function(...)
        if handler then handler(...) end
    end)
end

-- Tells the client when the dodge window is open so SPACE only counts while the window is open. 
--@param _open boolean
local function DodgeWindowControl(_open)
    DodgeWindow:Broadcast({open = _open, duration = BAR_MS})
end

---------------------------------------------------------------------------
-- PAUSE/RESUME LOGIC
---------------------------------------------------------------------------
-- Resumes the pause combat and closes the dodge window
--@param string     Why it resumed "Dodged" | "Timeout"
local function ResumePausedCombat(reason)
    if not State.waitForButton then return end
    State.waitForButton = false
    DodgeWindowControl(false)
    Log("Resuming combat (" .. reason .. ")")
    Osi.ResumeCombat(State.pauseCombat)
    State.pauseCombat = nil
end

-- Resumes the combat after TIMEMOUT_MS, but only if this pause is still the current one.
--@param integer     the pauseID this timer belongs to
local function ScheduledTimeout(id)
    Ext.Timer.WaitForRealtime(Config.TIMEOUT_MS,function()
        if State.waitForButton and id == State.pauseID then
            Log("my ID: ", id, " pauseID: ", State.pauseID)
            ResumePausedCombat("Timeout")
        end
    end)
end


-- Pauses combat and opens the dodge window
local function StartDodgeWindow()
    Log("Pauses left: ", State.pausesLeft)
    State.pausesLeft = State.pausesLeft - 1
    State.waitForButton = true
    State.pauseCombat = State.activeCombat
    State.pauseID = State.pauseID + 1
    State.dodgedAttack = false
    DodgeWindowControl(true)
    Osi.PauseCombat(State.activeCombat)
    ScheduledTimeout(State.pauseID)
end

---------------------------------------------------------------------------
-- EVENT HANDLERS
---------------------------------------------------------------------------

-- Each enemy turn the player can only dodge once
local function OnTurnStarted()
    State.pausesLeft = Config.PAUSES_PER_TURN
end

local function OnTurnEnded()
    if not State.defender then return end -- no attack has happened yet

    if Osi.HasAppliedStatus(State.defender, Config.GOOD_DODGE) then
        Osi.RemoveStatus(State.defender, Config.GOOD_DODGE)
    end
    if Osi.HasAppliedStatus(State.defender, Config.PERFECT_DODGE) then
        Osi.RemoveStatus(State.defender, Config.PERFECT_DODGE)
    end
    if Osi.HasAppliedStatus(State.defender, Config.MISSED_DODGE) then
        Osi.RemoveStatus(State.defender, Config.MISSED_DODGE)
    end
end

local function OnEnteredCombat(object, combatGUID)
    State.activeCombat = combatGUID
end

-- Start Attack fires for enemy attacks (and again when the AI retries a paused one)
local function OnStartAttack(defender, AttackOwner, attacker, actionId)
    if Osi.IsPlayer(defender) ~= 1 then return end
    Log("Attack started.")
    if not State.activeCombat then return end
    if State.pausesLeft > 0 then
        State.defender = defender
        StartDodgeWindow()
    end
end

-- The client says the dodge key was pressed
local function OnDodgedPressed(data)
    if not State.waitForButton then return end -- ignore presses outside of the window
    --Log("Tier received: ", tostring(data and data.tier))
    if(data.tier == "good") then
        Osi.ApplyStatus(State.defender, Config.GOOD_DODGE,  -1)
        ResumePausedCombat("Good dodge")
    elseif(data.tier == "perfect") then
        Osi.ApplyStatus(State.defender, Config.PERFECT_DODGE, -1)
        ResumePausedCombat("Perfect Dodge")
    else
        Osi.ApplyStatus(State.defender, Config.MISSED_DODGE, -1)
        ResumePausedCombat("miss")
    end
end

-- Emergency exit: type !resume in the SE console.
local function OnResumeCommand()
    if State.activeCombat then ResumePausedCombat("Force resume.") end
end

---------------------------------------------------------------------------
-- WIRING (register everything here, after all functions exist)
---------------------------------------------------------------------------
ListenTo("TurnStarted", 1, "before", OnTurnStarted)
ListenTo("TurnEnded",1,"before",OnTurnEnded)
ListenTo("EnteredCombat", 2, "before", OnEnteredCombat)
ListenTo("StartAttack", 4, "before", OnStartAttack)
ButtonChannel:SetHandler(OnDodgedPressed)
Ext.RegisterConsoleCommand("resume", OnResumeCommand)

DodgeWindowControl(false) -- Start with the window closed on the client