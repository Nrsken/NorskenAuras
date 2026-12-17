---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras

-- Commands --

NRSKNUI:RegisterCommands({ '/nauras', '/na', '/norskenauras' })

NRSKNUI:RegisterBindings({
    NORSKENAURAS_TOGGLE = 'Toggle Options',
})

function _G.NorskenAuras_OnCompartmentClick()
    NRSKNUI:ToggleOptions()
end
