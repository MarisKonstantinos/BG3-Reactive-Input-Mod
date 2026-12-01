-- CLIENT SIDE --
local DodgeWindowChannel = Ext.Net.CreateChannel(ModuleUUID, "DodgeWindow")
local ButtonChannel = Ext.Net.CreateChannel(ModuleUUID, "Input channel")
local windowOpen = false
local KEY = "SPACE"

DodgeWindowChannel:SetHandler(function(data)
    windowOpen = data.open
end)

Ext.Events.KeyInput:Subscribe(function(e)
    if not windowOpen then return end
    if e.Event == "KeyDown" and e.Key == KEY and not e.Repeat then
        _P("Dodge key pressed, telling the server")
        windowOpen = false
        ButtonChannel:SendToServer({})
    end
end)