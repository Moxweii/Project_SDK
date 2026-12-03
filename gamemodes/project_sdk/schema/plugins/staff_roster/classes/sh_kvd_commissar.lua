CLASS.name = "Комиссар внутренних дел"
CLASS.faction = ix.faction.GetIndex("gs")
CLASS.department = "kvd"

function CLASS:CanSwitchTo()
    return false
end
