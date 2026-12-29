-- English enUS and enGB localization file.
local L = select(2, ...):NewLocale('enUS')

-- Aura Filter Builder --
L['Trigger %d: %s'] = true
L['Cooldown Bar'] = true

-- CDM bars
L['Primary Power'] = true
L['Mana'] = true
L['Rage'] = true
L['Energy'] = true
L['Runic Power'] = true
L['Astral Power'] = true
L['Maelstrom'] = true
L['Maelstrom Weapon'] = true
L['Insanity'] = true
L['Fury'] = true
L['Cast Bar'] = true
L["It matches a group's width, so only its Y Offset moves."] = true

-- Aura Triggers & Displays --
L['Display %s'] = true
L['Triggers'] = true

-- Cooldown Manager
L['Description'] = true
L['Debug report for %s saved to BugSack.'] = true
L['Names'] = true
L['Size & Position'] = true
L['Group Arrangement'] = true
L['Meta Data'] = true
L['Add Missing Displays'] = true
L['Remove Obsolete Displays'] = true
L['The string is damaged.'] = true
L["%s has broken settings that couldn't be repaired, so it was set aside. Please report it."] = true
L["%s's group is gone, so it was moved to the top level."] = true
L["%s was in a group that can't hold it, so it was moved to the top level."] = true
L['%s was in a group inside itself, so it was moved to the top level.'] = true
L["%s has broken settings that couldn't be repaired, so it and the display in it were set aside. Please report it."] = true
L["%s has broken settings that couldn't be repaired, so it and the %d displays in it were set aside. Please report it."] = true
L['This is not a NorskenAuras string.'] = true
L['This string was made with a newer NorskenAuras; update to import it.'] = true
L['This string was made with an older NorskenAuras and can no longer be imported.'] = true
L['This group is empty.'] = true
L['No trigger in this rule has to be active, so the display never shows.'] = true
L['Trigger %d: spell ID %d does not exist.'] = true
L['Trigger %d: no spell chosen.'] = true
L['Trigger %d: no aura spell IDs.'] = true
L['Trigger %d: no aura chosen.'] = true
L['Trigger %d: no item ID.'] = true
L['Trigger %d: item ID %d does not exist.'] = true
L['Text %d reads trigger %d, which does not exist.'] = true
L["Text %d stays empty: an earlier text already shows the aura's timer, stacks, caster or name."] = true
L['Rune'] = true
L['Combo Point'] = true
L['Soul Shard'] = true
L['Arcane Charge'] = true
L['Icicle'] = true
L['Stack'] = true
L['Haste'] = true
L['Critical Strike'] = true
L['Mastery'] = true
L['Versatility'] = true
L['Leech'] = true
L['Avoidance'] = true
L['Highest Secondary'] = true
L['Lowest Secondary'] = true

-- CDM prey hunts
L['Prey Hunt'] = true
L['Cold'] = true
L['Warm'] = true
L['Hot'] = true
L['Final'] = true

-- CDM durability
L['Durability'] = true

-- CDM global cooldown
L['Global Cooldown'] = true

-- CDM factions
L['Faction'] = true

-- CDM currencies
L['Currency'] = true

-- CDM events
L['Enter Combat'] = true
L['Leave Combat'] = true
L['Unit Died'] = true

-- AuraGroup
L['Aura group "%s" had an unusable unit (%s), so it now watches the player.'] = true
L['Layout'] = true
L['Display'] = true
L['Focus'] = true
L['Trigger'] = true

-- CDM Cooldown Manager
L['Cooldown Manager'] = true
L['%s and %s'] = true
L["Blizzard's Cooldown Manager hides %s, so their charges can read wrong. Add them and reload?"] = true
L['Add and Reload'] = true
L['Edit Mode hides %s, so charges of %s can read wrong. Set its Visibility to Always and reload? It stays invisible.'] = true
L['Edit Mode hides %s, so charges of %s can read wrong. Copy your preset layout, then set its Visibility to Always.'] = true
L['Edit Mode hides %s, so charges of %s can read wrong. Set their Visibility to Always and reload? They stay invisible.'] = true
L['Edit Mode hides %s, so charges of %s can read wrong. Copy your preset layout, then set their Visibility to Always.'] = true
L['Set and Reload'] = true
