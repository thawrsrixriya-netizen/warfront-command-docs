-- UnitSlots (client): registry that links the hotbar slots (1-6) to the scripts that summon units.
-- A summon script registers its HOME slot: { Name, Mode, Call, Count?, BuildIcon?, IsActive?, LoadoutId? }
--   Mode      = InputMode name while placing (the slot lights up meanwhile)
--   Call      = start placing / summoning (hotbar click or number key)
--   Count     = optional function -> (current, max), shown on the slot
--   BuildIcon = optional function(viewportFrame) that puts a static model in the slot
--   IsActive  = optional function -> bool, used instead of Mode when two slots share one InputMode
--   LoadoutId = the lobby item Id (LobbyItemsConfig) of this unit; if missing it is guessed from Economy
-- Lobby loadout: UnitSlots.setLoadout({ "BMP", "T72", ... }) (from the SQUAD screen's START). Then hotbar slot i =
-- the i-th equipped unit; units that are not equipped are hidden; units without a lobby card yet stay available in
-- the first free slots. No loadout (e.g. Studio test without the lobby) = every unit on its home slot.
local UnitSlots = {}

local SLOTS = 6
local ITEM_BY_ECONOMY = { BMP = "BMP", Infantry = "Infantry", MBT = "T72" }

local defs = {} -- [home slot] = def
local loadout = nil -- { lobby item ids } or nil
local view = nil -- [hotbar slot] = def while a loadout is set
local changed = Instance.new("BindableEvent")
UnitSlots.Changed = changed.Event

function UnitSlots.itemOf(def)
	return def.LoadoutId or (def.Economy and ITEM_BY_ECONOMY[def.Economy]) or nil
end

local function rebuild()
	if not loadout then
		view = nil
	else
		view = {}
		local placed = {}
		for i, id in ipairs(loadout) do
			if i > SLOTS then break end
			for _, def in pairs(defs) do
				if UnitSlots.itemOf(def) == id and not placed[def] then
					view[i] = def
					placed[def] = true
					break
				end
			end
		end
		local homes = {}
		for slot in pairs(defs) do table.insert(homes, slot) end
		table.sort(homes)
		for _, slot in ipairs(homes) do
			local def = defs[slot]
			if not UnitSlots.itemOf(def) and not placed[def] then
				for i = 1, SLOTS do
					if not view[i] then
						view[i] = def
						placed[def] = true
						break
					end
				end
			end
		end
	end
	for i = 1, SLOTS do changed:Fire(i) end
end

function UnitSlots.register(slot, def)
	defs[slot] = def
	if loadout then rebuild() else changed:Fire(slot) end
end

function UnitSlots.get(slot)
	if view then return view[slot] end
	return defs[slot]
end

function UnitSlots.setLoadout(list)
	loadout = list and table.clone(list) or nil
	rebuild()
end

function UnitSlots.getLoadout()
	return loadout and table.clone(loadout) or nil
end

return UnitSlots
