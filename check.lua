local prev = rawget(_G, "CheaterTagSelfCheck") or {}

CheaterTagSelfCheck = prev
CheaterTagSelfCheck.MAX_SKILL_POINTS = 120
CheaterTagSelfCheck.CHAT_CHANNEL = 1
CheaterTagSelfCheck.CHAT_TAG = "[CheaterCheck]"
CheaterTagSelfCheck.AUTO_CALL_ID = "CheaterTagSelfCheck_AutoCheck"

-- Default (vanilla) maximum limits per deployable category with all applicable skills
local VANILLA_DEPLOYABLE_MAX = {
	doctor_bag = 2,
	ammo_bag = 2,
	ecm_jammer = 2,
	bodybags_bag = 2,
	armor_kit = 1,
	first_aid_kit = 14,
	trip_mine = 14,
	shape_charge = 6,
	sentry_gun = 4,
	sentry_gun_silent = 4
}

-- Default (vanilla) maximum limits for known grenades / throwables
local VANILLA_PROJECTILE_MAX = {
	frag = 3,
	frag_com = 3,
	dada_com = 3,
	fir_com = 3,
	molotov = 3,
	dynamite = 3,
	concussion = 6,
	xmas_snowball = 6,
	poison_gas_grenade = 3,
	sticky_grenade = 3,
	electric_grenade = 3,
	wpn_prj_four = 10,
	wpn_prj_ace = 21,
	wpn_prj_jav = 3,
	wpn_prj_hur = 6,
	wpn_prj_target = 6,
	pocket_ecm_jammer = 2,
	chico_injector = 1,
	smoke_screen_grenade = 1,
	damage_control = 1,
	tag_team = 1,
	copr_ability = 1
}

local function add_reason(reasons, seen, text)
	if text and not seen[text] then
		seen[text] = true
		table.insert(reasons, text)
	end
end

local function safe_digest_number(val)
	if val == nil then
		return nil
	end
	if type(val) == "number" then
		return val
	end
	if Application and Application.digest_value then
		local ok, decoded = pcall(Application.digest_value, Application, val, false)
		if ok and type(decoded) == "number" then
			return decoded
		end
	end
	return tonumber(val)
end

local function localize_name(name_id, fallback)
	if type(name_id) == "string" and managers and managers.localization then
		if managers.localization.exists and managers.localization:exists(name_id) then
			local ok, text = pcall(managers.localization.text, managers.localization, name_id)
			if ok and type(text) == "string" and text ~= "" then
				return text
			end
		end
	end
	return tostring(fallback or name_id or "desconhecido")
end

local function resolve_dlc(dlc, global_value)
	if type(dlc) == "string" and dlc ~= "" and dlc ~= "normal" and dlc ~= "infamous" and dlc ~= "free" then
		return dlc
	end

	if type(global_value) == "string" and global_value ~= "" and global_value ~= "normal" and global_value ~= "infamous" and global_value ~= "free" then
		if managers and managers.dlc and managers.dlc.global_value_to_dlc then
			local ok, resolved = pcall(managers.dlc.global_value_to_dlc, managers.dlc, global_value)
			if ok and type(resolved) == "string" and resolved ~= "" then
				return resolved
			end
		end

		local gv_tweak = tweak_data
			and tweak_data.lootdrop
			and tweak_data.lootdrop.global_values
			and tweak_data.lootdrop.global_values[global_value]
		if gv_tweak and gv_tweak.dlc then
			return global_value
		end
	end

	return nil
end

local function is_dlc_locked(dlc_name)
	if type(dlc_name) ~= "string" or dlc_name == "" then
		return false
	end
	if dlc_name == "normal" or dlc_name == "infamous" or dlc_name == "free" then
		return false
	end

	local dlc_tweak = tweak_data and tweak_data.dlc and tweak_data.dlc[dlc_name]
	if dlc_tweak and dlc_tweak.free then
		return false
	end

	if not (managers and managers.dlc and managers.dlc.is_dlc_unlocked) then
		return false
	end

	local ok, unlocked = pcall(managers.dlc.is_dlc_unlocked, managers.dlc, dlc_name)
	if not ok then
		return false
	end

	return not unlocked
end

local function get_entry_locked_dlc(entry, extra_gv)
	if type(entry) == "table" then
		local dlc = resolve_dlc(entry.dlc, entry.global_value)
		if dlc and is_dlc_locked(dlc) then
			return dlc
		end
	end

	if extra_gv then
		local dlc = resolve_dlc(nil, extra_gv)
		if dlc and is_dlc_locked(dlc) then
			return dlc
		end
	end

	return nil
end

function CheaterTagSelfCheck:is_managers_ready()
	return managers ~= nil
		and tweak_data ~= nil
		and managers.blackmarket ~= nil
		and managers.dlc ~= nil
end

function CheaterTagSelfCheck:is_online_session()
	if not (managers and managers.network and managers.network.session) then
		return false
	end
	local session = managers.network:session()
	if not session then
		return false
	end
	if Global and Global.game_settings and Global.game_settings.single_player then
		return false
	end
	return true
end

function CheaterTagSelfCheck:has_chat_receiver()
	if not (managers and managers.chat) then
		return false
	end
	local receivers = managers.chat._receivers and managers.chat._receivers[self.CHAT_CHANNEL]
	if type(receivers) == "table" then
		for _ in pairs(receivers) do
			return true
		end
	end
	return false
end

function CheaterTagSelfCheck:send_local_message(message, color, manual)
	local final_color = color or Color.white
	local sent_to_chat = false

	if managers and managers.chat and managers.chat._receive_message then
		local ok = pcall(managers.chat._receive_message, managers.chat, self.CHAT_CHANNEL, self.CHAT_TAG, message, final_color)
		if ok and self:has_chat_receiver() then
			sent_to_chat = true
		end
	end

	if log then
		log(self.CHAT_TAG .. " " .. tostring(message))
	end

	-- Visual fallback only when triggered manually outside a lobby (no active chat window)
	if manual and not sent_to_chat and QuickMenu then
		pcall(function()
			QuickMenu:new(
				self.CHAT_TAG,
				message,
				{
					{ text = "OK", is_cancel_button = true }
				},
				true
			)
		end)
	end
end

-- (a) Skill points check in Global.skilltree_manager.trees
function CheaterTagSelfCheck:check_skill_points(reasons, seen)
	if not (Global and Global.skilltree_manager and type(Global.skilltree_manager.trees) == "table") then
		return
	end

	local total_spent = 0

	for tree_id, tree_data in pairs(Global.skilltree_manager.trees) do
		local spent = nil

		if type(tree_data) == "table" and tree_data.points_spent ~= nil then
			spent = safe_digest_number(tree_data.points_spent)
		end

		if spent == nil and managers and managers.skilltree and managers.skilltree.points_spent then
			local ok, val = pcall(managers.skilltree.points_spent, managers.skilltree, tree_id)
			if ok and type(val) == "number" then
				spent = val
			end
		end

		if type(spent) == "number" and spent > 0 then
			total_spent = total_spent + spent
		end
	end

	if total_spent > self.MAX_SKILL_POINTS then
		add_reason(
			reasons,
			seen,
			string.format("Pontos de habilidade excedem o limite (%d/%d)", total_spent, self.MAX_SKILL_POINTS)
		)
	end
end

-- (b) DLC ownership checks for primary, secondary, weapon mods, mask, melee, throwable, and character
function CheaterTagSelfCheck:check_weapon_dlc(crafted, slot_label, reasons, seen)
	if type(crafted) ~= "table" then
		return
	end

	local weapon_id = crafted.weapon_id
	local factory_id = crafted.factory_id
	local weapon_locked_dlc = nil

	if weapon_id then
		local weapon_tweak = tweak_data.weapon and tweak_data.weapon[weapon_id]
		local bm_weapon_tweak = tweak_data.blackmarket and tweak_data.blackmarket.weapons and tweak_data.blackmarket.weapons[weapon_id]
		local upg_def = tweak_data.upgrades and tweak_data.upgrades.definitions and tweak_data.upgrades.definitions[weapon_id]

		local candidates = {
			upg_def and resolve_dlc(upg_def.dlc, upg_def.global_value) or nil,
			weapon_tweak and resolve_dlc(weapon_tweak.dlc, weapon_tweak.global_value) or nil,
			bm_weapon_tweak and resolve_dlc(bm_weapon_tweak.dlc, bm_weapon_tweak.global_value) or nil,
			resolve_dlc(nil, crafted.global_value)
		}

		for _, dlc in ipairs(candidates) do
			if dlc and is_dlc_locked(dlc) then
				weapon_locked_dlc = dlc
				break
			end
		end

		if weapon_locked_dlc then
			local weapon_name = localize_name(weapon_tweak and weapon_tweak.name_id, weapon_id)
			add_reason(
				reasons,
				seen,
				string.format("%s '%s' usa DLC nao desbloqueada (%s)", slot_label, weapon_name, weapon_locked_dlc)
			)
		end
	end

	-- Collect parts included by the equipped weapon skin (which do not require separate part DLC ownership)
	local cosmetic_parts = {}
	if type(crafted.cosmetics) == "table" and crafted.cosmetics.id then
		local skin_id = crafted.cosmetics.id
		local skin_tweak = tweak_data.blackmarket
			and tweak_data.blackmarket.weapon_skins
			and tweak_data.blackmarket.weapon_skins[skin_id]

		if not skin_tweak and tweak_data.blackmarket and tweak_data.blackmarket.weapon_colors then
			skin_tweak = tweak_data.blackmarket.weapon_colors[skin_id]
		end

		if skin_tweak then
			local skin_dlc = get_entry_locked_dlc(skin_tweak)
			if skin_dlc then
				local skin_name = localize_name(skin_tweak.name_id, skin_id)
				add_reason(
					reasons,
					seen,
					string.format("Skin/cor '%s' na %s usa DLC nao desbloqueada (%s)", skin_name, slot_label:lower(), skin_dlc)
				)
			end

			if type(skin_tweak.default_blueprint) == "table" then
				for _, part_id in ipairs(skin_tweak.default_blueprint) do
					cosmetic_parts[part_id] = true
				end
			end
		end
	end

	-- Factory default weapon parts
	local default_parts = {}
	local factory_data = factory_id
		and tweak_data.weapon
		and tweak_data.weapon.factory
		and tweak_data.weapon.factory[factory_id]
	if factory_data and type(factory_data.default_blueprint) == "table" then
		for _, part_id in ipairs(factory_data.default_blueprint) do
			default_parts[part_id] = true
		end
	end

	local factory_parts = tweak_data.weapon and tweak_data.weapon.factory and tweak_data.weapon.factory.parts
	local checked_parts = {}

	local function inspect_part(part_id, part_gv)
		if not part_id or checked_parts[part_id] or cosmetic_parts[part_id] then
			return
		end
		checked_parts[part_id] = true

		local part_tweak = factory_parts and factory_parts[part_id]
		local part_dlc = get_entry_locked_dlc(part_tweak, part_gv)

		if part_dlc then
			-- Avoid duplicate warning for a default part tied to the same DLC already reported for the weapon
			if default_parts[part_id] and weapon_locked_dlc == part_dlc then
				return
			end

			local part_name = localize_name(part_tweak and part_tweak.name_id, part_id)
			add_reason(
				reasons,
				seen,
				string.format("Mod '%s' na %s usa DLC nao desbloqueada (%s)", part_name, slot_label:lower(), part_dlc)
			)
		end
	end

	if type(crafted.blueprint) == "table" then
		for _, part_id in ipairs(crafted.blueprint) do
			local part_gv = type(crafted.global_values) == "table" and crafted.global_values[part_id] or nil
			inspect_part(part_id, part_gv)
		end
	end

	if type(crafted.global_values) == "table" then
		for part_id, part_gv in pairs(crafted.global_values) do
			inspect_part(part_id, part_gv)
		end
	end
end

function CheaterTagSelfCheck:check_mask_dlc(reasons, seen)
	if not (managers.blackmarket and managers.blackmarket.equipped_mask) then
		return
	end

	local ok, mask = pcall(managers.blackmarket.equipped_mask, managers.blackmarket)
	if not ok or type(mask) ~= "table" then
		return
	end

	local mask_id = mask.mask_id
	local masks_tweak = tweak_data.blackmarket and tweak_data.blackmarket.masks
	local mask_tweak = mask_id and masks_tweak and masks_tweak[mask_id]

	local mask_dlc = get_entry_locked_dlc(mask_tweak, mask.global_value)
	if mask_dlc then
		local mask_name = localize_name(mask_tweak and mask_tweak.name_id, mask_id)
		add_reason(
			reasons,
			seen,
			string.format("Mascara '%s' usa DLC nao desbloqueada (%s)", mask_name, mask_dlc)
		)
	end

	-- Also check mask customizations (material, pattern, and colors)
	if type(mask.blueprint) == "table" then
		local bp_checks = {
			{ key = "material", label = "Material de mascara", tbl = tweak_data.blackmarket and tweak_data.blackmarket.materials },
			{ key = "pattern", label = "Estampa de mascara", tbl = tweak_data.blackmarket and tweak_data.blackmarket.textures },
			{ key = "color", label = "Cor de mascara", tbl = tweak_data.blackmarket and tweak_data.blackmarket.colors },
			{ key = "color_a", label = "Cor A de mascara", tbl = tweak_data.blackmarket and tweak_data.blackmarket.mask_colors },
			{ key = "color_b", label = "Cor B de mascara", tbl = tweak_data.blackmarket and tweak_data.blackmarket.mask_colors }
		}

		for _, info in ipairs(bp_checks) do
			local bp_part = mask.blueprint[info.key]
			if type(bp_part) == "table" and bp_part.id and bp_part.id ~= "nothing" and bp_part.id ~= "no_color_no_material" and bp_part.id ~= "no_color_full_material" then
				local entry = info.tbl and info.tbl[bp_part.id]
				local dlc = get_entry_locked_dlc(entry, bp_part.global_value)
				if dlc then
					local part_name = localize_name(entry and entry.name_id, bp_part.id)
					add_reason(
						reasons,
						seen,
						string.format("%s '%s' usa DLC nao desbloqueada (%s)", info.label, part_name, dlc)
					)
				end
			end
		end
	end
end

function CheaterTagSelfCheck:check_melee_dlc(reasons, seen)
	if not (managers.blackmarket and managers.blackmarket.equipped_melee_weapon) then
		return
	end

	local ok, melee_id = pcall(managers.blackmarket.equipped_melee_weapon, managers.blackmarket)
	if not ok or type(melee_id) ~= "string" then
		return
	end

	local melee_tweak = tweak_data.blackmarket
		and tweak_data.blackmarket.melee_weapons
		and tweak_data.blackmarket.melee_weapons[melee_id]
	local dlc = get_entry_locked_dlc(melee_tweak)

	if dlc then
		local melee_name = localize_name(melee_tweak and melee_tweak.name_id, melee_id)
		add_reason(
			reasons,
			seen,
			string.format("Arma corpo a corpo '%s' usa DLC nao desbloqueada (%s)", melee_name, dlc)
		)
	end
end

function CheaterTagSelfCheck:check_grenade_dlc(reasons, seen)
	if not (managers.blackmarket and managers.blackmarket.equipped_grenade) then
		return
	end

	local ok, grenade_id = pcall(managers.blackmarket.equipped_grenade, managers.blackmarket)
	if not ok or type(grenade_id) ~= "string" then
		return
	end

	local proj_tweak = tweak_data.blackmarket
		and tweak_data.blackmarket.projectiles
		and tweak_data.blackmarket.projectiles[grenade_id]
	local dlc = get_entry_locked_dlc(proj_tweak)

	if dlc then
		local proj_name = localize_name(proj_tweak and proj_tweak.name_id, grenade_id)
		add_reason(
			reasons,
			seen,
			string.format("Arremessavel '%s' usa DLC nao desbloqueada (%s)", proj_name, dlc)
		)
	end
end

function CheaterTagSelfCheck:check_character_dlc(reasons, seen)
	local chars_tweak = tweak_data.blackmarket and tweak_data.blackmarket.characters
	if type(chars_tweak) ~= "table" then
		return
	end

	local char_candidates = {}
	local added = {}

	local function push_char(raw_name)
		if type(raw_name) ~= "string" or raw_name == "" or raw_name == "random" then
			return
		end

		local ids_to_try = { raw_name }

		if CriminalsManager and CriminalsManager.convert_old_to_new_character_workname then
			local ok, converted = pcall(CriminalsManager.convert_old_to_new_character_workname, raw_name)
			if ok and type(converted) == "string" and converted ~= "" then
				table.insert(ids_to_try, converted)
			end
		end

		if managers.blackmarket and managers.blackmarket.get_character_id_by_character_name then
			for _, id in ipairs({ unpack(ids_to_try) }) do
				local ok, mapped = pcall(managers.blackmarket.get_character_id_by_character_name, managers.blackmarket, id)
				if ok and type(mapped) == "string" and mapped ~= "" then
					table.insert(ids_to_try, mapped)
				end
			end
		end

		for _, id in ipairs(ids_to_try) do
			if not added[id] then
				added[id] = true
				table.insert(char_candidates, id)
			end
		end
	end

	-- Active character in the lobby (if in a network session)
	if managers.network and managers.network.session then
		local session = managers.network:session()
		local local_peer = session and session:local_peer()
		if local_peer and local_peer.character then
			local ok, peer_char = pcall(local_peer.character, local_peer)
			if ok then
				push_char(peer_char)
			end
		end
	end

	-- Equipped character in the menu/profile
	if managers.blackmarket and managers.blackmarket.equipped_character then
		local ok, eq_char = pcall(managers.blackmarket.equipped_character, managers.blackmarket)
		if ok then
			push_char(eq_char)
		end
	end

	local locked_table = type(chars_tweak.locked) == "table" and chars_tweak.locked or nil
	for _, char_id in ipairs(char_candidates) do
		local entry = (locked_table and locked_table[char_id]) or chars_tweak[char_id]
		if type(entry) == "table" then
			local dlc = get_entry_locked_dlc(entry)
			if dlc then
				local char_name = localize_name(entry.name_id, char_id)
				add_reason(
					reasons,
					seen,
					string.format("Personagem '%s' usa DLC nao desbloqueada (%s)", char_name, dlc)
				)
				return
			end
		end
	end
end

function CheaterTagSelfCheck:check_dlc_items(reasons, seen)
	if not (managers.blackmarket and managers.dlc) then
		return
	end

	if managers.blackmarket.equipped_primary then
		local ok, primary = pcall(managers.blackmarket.equipped_primary, managers.blackmarket)
		if ok and primary then
			self:check_weapon_dlc(primary, "Arma primaria", reasons, seen)
		end
	end

	if managers.blackmarket.equipped_secondary then
		local ok, secondary = pcall(managers.blackmarket.equipped_secondary, managers.blackmarket)
		if ok and secondary then
			self:check_weapon_dlc(secondary, "Arma secundaria", reasons, seen)
		end
	end

	self:check_mask_dlc(reasons, seen)
	self:check_melee_dlc(reasons, seen)
	self:check_grenade_dlc(reasons, seen)
	self:check_character_dlc(reasons, seen)
end

-- (c) Deployable and grenade quantity checks against current skills
function CheaterTagSelfCheck:check_deployables_and_grenades(reasons, seen)
	if not (managers.blackmarket and managers.player and tweak_data) then
		return
	end

	-- 1) Check if a secondary deployable is equipped without Jack of All Trades Aced
	local secondary_dep = nil
	if managers.blackmarket.equipped_deployable then
		local ok, dep2 = pcall(managers.blackmarket.equipped_deployable, managers.blackmarket, 2)
		if ok and type(dep2) == "string" and dep2 ~= "" and dep2 ~= "nil" then
			secondary_dep = dep2
		end
	end

	if secondary_dep then
		local has_joat = false
		if managers.player.has_category_upgrade then
			local ok, val = pcall(managers.player.has_category_upgrade, managers.player, "player", "second_deployable")
			has_joat = ok and val and true or false
		end

		if not has_joat then
			add_reason(
				reasons,
				seen,
				string.format("Equipamento secundario (%s) sem a habilidade Jack of All Trades Aced", secondary_dep)
			)
		end
	end

	-- Unpack the current outfit_string (same data sent over the network) to validate configured quantities
	local outfit = nil
	if managers.blackmarket.outfit_string and managers.blackmarket.unpack_outfit_from_string then
		local ok_str, outfit_str = pcall(managers.blackmarket.outfit_string, managers.blackmarket)
		if ok_str and type(outfit_str) == "string" and outfit_str ~= "" then
			local ok_unp, unpacked = pcall(managers.blackmarket.unpack_outfit_from_string, managers.blackmarket, outfit_str)
			if ok_unp and type(unpacked) == "table" then
				outfit = unpacked
			end
		end
	end

	-- 2) Check deployable quantities in slots 1 and 2
	local equipments_tweak = tweak_data.equipments
	if type(equipments_tweak) == "table" then
		local max_amount_tweak = type(equipments_tweak.max_amount) == "table" and equipments_tweak.max_amount or {}

		for slot = 1, 2 do
			local eq_id = nil
			if managers.blackmarket.equipped_deployable then
				local ok, val = pcall(managers.blackmarket.equipped_deployable, managers.blackmarket, slot)
				if ok and type(val) == "string" and val ~= "" and val ~= "nil" then
					eq_id = val
				end
			end

			local eq_tweak = eq_id and equipments_tweak[eq_id]
			if eq_id and type(eq_tweak) == "table" and type(eq_tweak.quantity) == "table" then
				local slot_label = (slot == 1) and "Equipamento primario" or "Equipamento secundario"
				local eq_name = localize_name(eq_tweak.text_id, eq_id)
				local allowed_per_idx = {}

				for i = 1, #eq_tweak.quantity do
					local cat = (type(eq_tweak.upgrade_name) == "table" and eq_tweak.upgrade_name[i])
						or (type(eq_tweak.upgrade_name) == "string" and eq_tweak.upgrade_name)
						or eq_id
					local base_qty = tonumber(eq_tweak.quantity[i]) or 0
					local skill_bonus = 0

					if managers.player.equiptment_upgrade_value then
						local ok_upg, upg_val = pcall(managers.player.equiptment_upgrade_value, managers.player, cat, "quantity", 0)
						if ok_upg and type(upg_val) == "number" then
							skill_bonus = upg_val
						end
					end

					local skill_allowed = base_qty + skill_bonus
					if slot == 2 and skill_allowed > 0 then
						skill_allowed = math.ceil(skill_allowed / 2)
					end

					-- Hard vanilla cap (catches mods that inflate tweak_data.equipments or upgrades.values)
					local hard_cap = VANILLA_DEPLOYABLE_MAX[cat]
					if hard_cap and slot == 2 then
						hard_cap = math.ceil(hard_cap / 2)
					end

					local tweak_cap = tonumber(max_amount_tweak[cat])
					if tweak_cap and slot == 2 then
						tweak_cap = math.ceil(tweak_cap / 2)
					end

					local effective_max = skill_allowed
					if hard_cap and effective_max > hard_cap then
						add_reason(
							reasons,
							seen,
							string.format("%s '%s' excede o limite padrao (%d/%d)", slot_label, eq_name, skill_allowed, hard_cap)
						)
						effective_max = hard_cap
					end
					if tweak_cap and effective_max > tweak_cap then
						add_reason(
							reasons,
							seen,
							string.format("%s '%s' excede o limite maximo (%d/%d)", slot_label, eq_name, skill_allowed, tweak_cap)
						)
						effective_max = tweak_cap
					end

					allowed_per_idx[i] = effective_max
				end

				-- Compare quantity packed in outfit_string
				if outfit then
					local outfit_amt = (slot == 1) and outfit.deployable_amount or outfit.secondary_deployable_amount
					local num_outfit_amt = (type(outfit_amt) == "number" or type(outfit_amt) == "string") and tonumber(outfit_amt) or nil
					if num_outfit_amt then
						local limit = allowed_per_idx[1]
						if limit and num_outfit_amt > limit then
							add_reason(
								reasons,
								seen,
								string.format("%s '%s' no loadout excede o limite das skills (%d/%d)", slot_label, eq_name, num_outfit_amt, limit)
							)
						end
					elseif type(outfit_amt) == "table" then
						for i, amt in ipairs(outfit_amt) do
							local num_amt = tonumber(amt)
							local limit = allowed_per_idx[i]
							if num_amt and limit and num_amt > limit then
								add_reason(
									reasons,
									seen,
									string.format("%s '%s' no loadout excede o limite das skills (%d/%d)", slot_label, eq_name, num_amt, limit)
								)
							end
						end
					end
				end

				-- Compare live in-game quantity (if currently in a heist)
				local selections = managers.player._equipment and managers.player._equipment.selections
				if type(selections) == "table" then
					local sel = selections[slot]
					if type(sel) ~= "table" or sel.equipment ~= eq_id then
						sel = nil
						for _, candidate in ipairs(selections) do
							if type(candidate) == "table" and candidate.equipment == eq_id then
								sel = candidate
								break
							end
						end
					end

					if sel and type(sel.amount) == "table" then
						for i, raw_amt in ipairs(sel.amount) do
							local cur_amt = safe_digest_number(raw_amt)
							local limit = allowed_per_idx[i]
							if cur_amt and limit and cur_amt > limit then
								add_reason(
									reasons,
									seen,
									string.format("%s '%s' em uso excede o limite das skills (%d/%d)", slot_label, eq_name, cur_amt, limit)
								)
							end
						end
					end
				end
			end
		end
	end

	-- 3) Check grenade / throwable quantities
	if managers.blackmarket.equipped_grenade then
		local ok_g, grenade_id, equipped_amt = pcall(managers.blackmarket.equipped_grenade, managers.blackmarket)
		if ok_g and type(grenade_id) == "string" and grenade_id ~= "" then
			local proj_tweak = tweak_data.blackmarket
				and tweak_data.blackmarket.projectiles
				and tweak_data.blackmarket.projectiles[grenade_id]
			local proj_name = localize_name(proj_tweak and proj_tweak.name_id, grenade_id)

			local tweak_max = proj_tweak and tonumber(proj_tweak.max_amount) or nil
			local vanilla_max = VANILLA_PROJECTILE_MAX[grenade_id]

			local effective_max = tweak_max
			if vanilla_max then
				if effective_max then
					effective_max = math.min(effective_max, vanilla_max)
				else
					effective_max = vanilla_max
				end
			end

			if tweak_max and vanilla_max and tweak_max > vanilla_max then
				add_reason(
					reasons,
					seen,
					string.format("Limite de arremessavel '%s' alterado acima do padrao (%d/%d)", proj_name, tweak_max, vanilla_max)
				)
			end

			if effective_max then
				local eq_num = tonumber(equipped_amt)
				if eq_num and eq_num > effective_max then
					add_reason(
						reasons,
						seen,
						string.format("Quantidade de arremessavel '%s' excede o limite (%d/%d)", proj_name, eq_num, effective_max)
					)
				end

				if managers.player.get_max_grenades then
					local ok_pm, player_max = pcall(managers.player.get_max_grenades, managers.player, grenade_id)
					if ok_pm and type(player_max) == "number" and player_max > effective_max then
						add_reason(
							reasons,
							seen,
							string.format("Maximo de arremessavel '%s' excede o limite (%d/%d)", proj_name, player_max, effective_max)
						)
					end
				end

				-- Check synced throwable count in-game for the local peer
				local local_peer_id = nil
				if managers.network and managers.network.session then
					local session = managers.network:session()
					local local_peer = session and session:local_peer()
					local_peer_id = local_peer and local_peer:id() or nil
				end

				local synced = local_peer_id
					and Global
					and Global.player_manager
					and Global.player_manager.synced_grenades
					and Global.player_manager.synced_grenades[local_peer_id]
				if type(synced) == "table" and synced.amount ~= nil then
					local synced_amt = safe_digest_number(synced.amount)
					if synced_amt and synced_amt > effective_max then
						add_reason(
							reasons,
							seen,
							string.format("Arremessavel '%s' em partida excede o limite (%d/%d)", proj_name, synced_amt, effective_max)
						)
					end
				end
			end
		end
	end
end

-- Check whether the local peer is already flagged as a cheater in the current session
function CheaterTagSelfCheck:check_local_peer_flag(reasons, seen)
	if not (managers and managers.network and managers.network.session) then
		return
	end
	local session = managers.network:session()
	local local_peer = session and session:local_peer()
	if local_peer and local_peer.is_cheater then
		local ok, flagged = pcall(local_peer.is_cheater, local_peer)
		if ok and flagged then
			add_reason(reasons, seen, "Peer local ja marcado como CHEATER na sessao")
		end
	end
end

function CheaterTagSelfCheck:evaluate_profile()
	local reasons = {}
	local seen = {}

	self:check_skill_points(reasons, seen)
	self:check_dlc_items(reasons, seen)
	self:check_deployables_and_grenades(reasons, seen)
	self:check_local_peer_flag(reasons, seen)

	return reasons
end

function CheaterTagSelfCheck:build_auto_signature(reasons)
	local outfit_str = ""
	if managers and managers.blackmarket and managers.blackmarket.outfit_string then
		local ok, str = pcall(managers.blackmarket.outfit_string, managers.blackmarket)
		if ok and type(str) == "string" then
			outfit_str = str
		end
	end
	return outfit_str .. "|" .. table.concat(reasons, ";")
end

function CheaterTagSelfCheck:run_check(manual)
	if not self:is_managers_ready() then
		if manual then
			self:send_local_message(
				"Aguarde o jogo terminar de carregar os menus antes de executar a verificacao.",
				Color.yellow,
				true
			)
		end
		return
	end

	local reasons = self:evaluate_profile()
	local is_cheater = #reasons > 0
	local message
	local color

	if is_cheater then
		message = "VOCE ESTA COM TAG DE CHEATER! Motivo(s): " .. table.concat(reasons, "; ")
		color = Color.red
	else
		message = "VOCE NAO ESTA COM TAG DE CHEATER."
		color = Color.green
	end

	self:send_local_message(message, color, manual)
	return is_cheater, reasons
end

function CheaterTagSelfCheck:reset_session_state()
	self._session_announced = false
	self._last_auto_signature = nil
	if DelayedCalls and DelayedCalls.Remove then
		DelayedCalls:Remove(self.AUTO_CALL_ID)
	end
end

function CheaterTagSelfCheck:schedule_auto_check(delay, force, attempt)
	if not (DelayedCalls and DelayedCalls.Add) then
		return
	end

	local wait_time = delay or 0.8
	local current_attempt = attempt or 1

	DelayedCalls:Add(self.AUTO_CALL_ID, wait_time, function()
		if not CheaterTagSelfCheck:is_online_session() then
			return
		end
		if not CheaterTagSelfCheck:is_managers_ready() then
			return
		end

		-- Wait for the lobby chat UI to mount before posting the initial automatic message
		if not CheaterTagSelfCheck:has_chat_receiver() then
			if current_attempt < 10 then
				CheaterTagSelfCheck:schedule_auto_check(0.5, force, current_attempt + 1)
			end
			return
		end

		local reasons = CheaterTagSelfCheck:evaluate_profile()
		local signature = CheaterTagSelfCheck:build_auto_signature(reasons)

		if not force and CheaterTagSelfCheck._session_announced and CheaterTagSelfCheck._last_auto_signature == signature then
			return
		end

		CheaterTagSelfCheck._session_announced = true
		CheaterTagSelfCheck._last_auto_signature = signature

		if #reasons > 0 then
			CheaterTagSelfCheck:send_local_message(
				"VOCE ESTA COM TAG DE CHEATER! Motivo(s): " .. table.concat(reasons, "; "),
				Color.red,
				false
			)
		else
			CheaterTagSelfCheck:send_local_message(
				"VOCE NAO ESTA COM TAG DE CHEATER.",
				Color.green,
				false
			)
		end
	end)
end

-- When executed directly via the SuperBLT keybind, run the manual check immediately
if not rawget(_G, "CheaterTagSelfCheck_SuppressAutoRun") then
	CheaterTagSelfCheck:run_check(true)
end
