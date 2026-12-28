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

-- Alternative Steam DLC keys that legitimately unlock a given DLC
local STEAM_DLC_ALTERNATIVES = {
	armored_transport = { "career_criminal_edition", "preorder" }
}

-- Game-style cheater warning categories mirroring PAYDAY 2's anti-cheat chat reasons
local CHEAT_MESSAGES = {
	INVALID_SKILLS = {
		tag = "INVALID SKILLS",
		text = "You are using too many skill points"
	},
	INVALID_WEAPON = {
		tag = "INVALID WEAPON",
		text = "You are trying to use an invalid weapon"
	},
	INVALID_WEAPON_MOD = {
		tag = "INVALID WEAPON MOD",
		text = "You are trying to use an invalid weapon mod"
	},
	INVALID_WEAPON_SKIN = {
		tag = "INVALID WEAPON SKIN",
		text = "You are trying to use an invalid weapon skin/color"
	},
	INVALID_MASK = {
		tag = "INVALID MASK",
		text = "You are trying to use an invalid mask"
	},
	INVALID_MELEE = {
		tag = "INVALID MELEE",
		text = "You are trying to use an invalid melee weapon"
	},
	INVALID_THROWABLE = {
		tag = "INVALID THROWABLE",
		text = "You are trying to use an invalid throwable"
	},
	INVALID_CHARACTER = {
		tag = "INVALID CHARACTER",
		text = "You are trying to use an invalid character"
	},
	INVALID_JOB = {
		tag = "INVALID JOB",
		text = "You are trying to host an invalid contract"
	},
	INVALID_DEPLOYABLE = {
		tag = "INVALID DEPLOYABLE",
		text = "You are trying to use an invalid deployable"
	},
	MANY_DEPLOYABLES = {
		tag = "TOO MANY DEPLOYABLES",
		text = "You are trying to use too many deployables"
	},
	MANY_THROWABLES = {
		tag = "TOO MANY THROWABLES",
		text = "You are trying to use too many throwables"
	},
	SESSION_CHEATER = {
		tag = "SESSION CHEATER",
		text = "You are already marked as CHEATER in this session"
	}
}

local function add_reason(reasons, seen, reason_key, detail)
	local info = CHEAT_MESSAGES[reason_key]
	local line
	if info then
		if detail and detail ~= "" then
			line = string.format("[%s] %s (%s)", info.tag, info.text, detail)
		else
			line = string.format("[%s] %s", info.tag, info.text)
		end
	else
		line = tostring(detail or reason_key or "")
	end

	if line ~= "" and not seen[line] then
		seen[line] = true
		table.insert(reasons, line)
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
	return tostring(fallback or name_id or "unknown")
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

local function is_steam_distribution()
	if not Steam then
		return false
	end
	if SystemInfo and SystemInfo.distribution and Idstring then
		local ok, dist = pcall(SystemInfo.distribution, SystemInfo)
		if ok and dist ~= nil then
			return dist == Idstring("STEAM")
		end
	end
	return Steam.is_product_owned ~= nil
end

local function check_single_steam_dlc_data(dlc_data)
	if type(dlc_data) ~= "table" then
		return nil
	end

	if dlc_data.free or dlc_data.external then
		return true
	end

	if dlc_data.app_id then
		local checked = false
		local owned = false
		if Steam.is_product_owned then
			local ok_own, res_own = pcall(Steam.is_product_owned, Steam, dlc_data.app_id)
			if ok_own then
				checked = true
				if res_own then
					owned = true
				end
			end
		end
		if not owned and not dlc_data.no_install and Steam.is_product_installed then
			local ok_inst, res_inst = pcall(Steam.is_product_installed, Steam, dlc_data.app_id)
			if ok_inst then
				checked = true
				if res_inst then
					owned = true
				end
			end
		end
		if checked then
			return owned
		end
		return nil
	end

	if dlc_data.source_id and Steam.is_user_in_source and Steam.userid then
		local ok_uid, uid = pcall(Steam.userid, Steam)
		if ok_uid and uid then
			local ok_src, in_src = pcall(Steam.is_user_in_source, Steam, uid, dlc_data.source_id)
			if ok_src then
				return in_src and true or false
			end
		end
	end

	return nil
end

local function is_steam_dlc_owned(dlc_name)
	if not is_steam_distribution() then
		return nil
	end

	local all_dlc = Global and Global.dlc_manager and Global.dlc_manager.all_dlc_data
	if type(all_dlc) ~= "table" then
		return nil
	end

	local dlc_data = all_dlc[dlc_name]
	if not dlc_data then
		local dlc_tweak = tweak_data and tweak_data.dlc and tweak_data.dlc[dlc_name]
		if type(dlc_tweak) == "table" and type(dlc_tweak.dlc) == "string" then
			local alt_key = dlc_tweak.dlc:match("^has_(.+)$")
			if alt_key then
				dlc_data = all_dlc[alt_key]
			end
		end
	end

	local owned = check_single_steam_dlc_data(dlc_data)
	if owned == false and STEAM_DLC_ALTERNATIVES[dlc_name] then
		for _, alt_name in ipairs(STEAM_DLC_ALTERNATIVES[dlc_name]) do
			if check_single_steam_dlc_data(all_dlc[alt_name]) == true then
				return true
			end
		end
	end

	return owned
end

local function format_dlc_label(dlc_name, steam_unowned)
	if steam_unowned then
		return tostring(dlc_name) .. " - not owned on Steam"
	end
	return tostring(dlc_name)
end

local function is_dlc_locked(dlc_name)
	if type(dlc_name) ~= "string" or dlc_name == "" then
		return false, false
	end
	if dlc_name == "normal" or dlc_name == "infamous" or dlc_name == "free" then
		return false, false
	end

	local dlc_tweak = tweak_data and tweak_data.dlc and tweak_data.dlc[dlc_name]
	if dlc_tweak and dlc_tweak.free then
		return false, false
	end

	if managers and managers.dlc and managers.dlc.is_dlc_unlocked then
		local ok, unlocked = pcall(managers.dlc.is_dlc_unlocked, managers.dlc, dlc_name)
		if ok and not unlocked then
			return true, false
		end
	end

	-- Cross-check real Steam ownership (catches cases where local is_dlc_unlocked is spoofed or stale)
	if is_steam_dlc_owned(dlc_name) == false then
		return true, true
	end

	return false, false
end

local function get_entry_locked_dlc(entry, extra_gv)
	if type(entry) == "table" then
		local dlc = resolve_dlc(entry.dlc, entry.global_value)
		if dlc then
			local locked, steam_unowned = is_dlc_locked(dlc)
			if locked then
				return dlc, steam_unowned
			end
		end
	end

	if extra_gv then
		local dlc = resolve_dlc(nil, extra_gv)
		if dlc then
			local locked, steam_unowned = is_dlc_locked(dlc)
			if locked then
				return dlc, steam_unowned
			end
		end
	end

	return nil, false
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

function CheaterTagSelfCheck:send_local_lines(lines, color, manual)
	local final_color = color or Color.white
	local has_receiver = self:has_chat_receiver()
	local sent_to_chat = false

	for _, message in ipairs(lines) do
		if managers and managers.chat and managers.chat._receive_message then
			local ok = pcall(managers.chat._receive_message, managers.chat, self.CHAT_CHANNEL, self.CHAT_TAG, message, final_color)
			if ok and has_receiver then
				sent_to_chat = true
			end
		end

		if log then
			log(self.CHAT_TAG .. " " .. tostring(message))
		end
	end

	-- Visual fallback only when triggered manually outside a lobby (no active chat window)
	if manual and not sent_to_chat and QuickMenu then
		pcall(function()
			QuickMenu:new(
				self.CHAT_TAG,
				table.concat(lines, "\n"),
				{
					{ text = "OK", is_cancel_button = true }
				},
				true
			)
		end)
	end
end

function CheaterTagSelfCheck:send_local_message(message, color, manual)
	self:send_local_lines({ message }, color, manual)
end

function CheaterTagSelfCheck:report_result(reasons, manual)
	if #reasons > 0 then
		local lines = { "YOU HAVE THE CHEATER TAG! Trigger(s) detected:" }
		for _, reason in ipairs(reasons) do
			table.insert(lines, reason)
		end
		self:send_local_lines(lines, Color.red, manual)
		return true
	end

	self:send_local_lines({ "YOU DO NOT HAVE THE CHEATER TAG." }, Color.green, manual)
	return false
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
			"INVALID_SKILLS",
			string.format("%d/%d skill points spent", total_spent, self.MAX_SKILL_POINTS)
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

		local candidates = {}
		local function push_candidate(val)
			if val then
				table.insert(candidates, val)
			end
		end

		push_candidate(upg_def and resolve_dlc(upg_def.dlc, upg_def.global_value) or nil)
		push_candidate(weapon_tweak and resolve_dlc(weapon_tweak.dlc, weapon_tweak.global_value) or nil)
		push_candidate(bm_weapon_tweak and resolve_dlc(bm_weapon_tweak.dlc, bm_weapon_tweak.global_value) or nil)
		push_candidate(resolve_dlc(nil, crafted.global_value))

		local weapon_steam_unowned = false
		for _, dlc in ipairs(candidates) do
			local locked, steam_unowned = is_dlc_locked(dlc)
			if locked then
				weapon_locked_dlc = dlc
				weapon_steam_unowned = steam_unowned
				break
			end
		end

		if weapon_locked_dlc then
			local weapon_name = localize_name(weapon_tweak and weapon_tweak.name_id, weapon_id)
			add_reason(
				reasons,
				seen,
				"INVALID_WEAPON",
				string.format("%s '%s' - unowned DLC: %s", slot_label, weapon_name, format_dlc_label(weapon_locked_dlc, weapon_steam_unowned))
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
			local skin_dlc, skin_steam_unowned = get_entry_locked_dlc(skin_tweak)
			if skin_dlc then
				local skin_name = localize_name(skin_tweak.name_id, skin_id)
				add_reason(
					reasons,
					seen,
					"INVALID_WEAPON_SKIN",
					string.format("'%s' on %s - unowned DLC: %s", skin_name, slot_label:lower(), format_dlc_label(skin_dlc, skin_steam_unowned))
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
		local part_dlc, part_steam_unowned = get_entry_locked_dlc(part_tweak, part_gv)

		if part_dlc then
			-- Avoid duplicate warning for a default part tied to the same DLC already reported for the weapon
			if default_parts[part_id] and weapon_locked_dlc == part_dlc then
				return
			end

			local part_name = localize_name(part_tweak and part_tweak.name_id, part_id)
			add_reason(
				reasons,
				seen,
				"INVALID_WEAPON_MOD",
				string.format("'%s' on %s - unowned DLC: %s", part_name, slot_label:lower(), format_dlc_label(part_dlc, part_steam_unowned))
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

	local mask_dlc, mask_steam_unowned = get_entry_locked_dlc(mask_tweak, mask.global_value)
	if mask_dlc then
		local mask_name = localize_name(mask_tweak and mask_tweak.name_id, mask_id)
		add_reason(
			reasons,
			seen,
			"INVALID_MASK",
			string.format("Mask '%s' - unowned DLC: %s", mask_name, format_dlc_label(mask_dlc, mask_steam_unowned))
		)
	end

	-- Also check mask customizations (material, pattern, and colors)
	if type(mask.blueprint) == "table" then
		local bp_checks = {
			{ key = "material", label = "Mask material", tbl = tweak_data.blackmarket and tweak_data.blackmarket.materials },
			{ key = "pattern", label = "Mask pattern", tbl = tweak_data.blackmarket and tweak_data.blackmarket.textures },
			{ key = "color", label = "Mask color", tbl = tweak_data.blackmarket and tweak_data.blackmarket.colors },
			{ key = "color_a", label = "Mask color A", tbl = tweak_data.blackmarket and tweak_data.blackmarket.mask_colors },
			{ key = "color_b", label = "Mask color B", tbl = tweak_data.blackmarket and tweak_data.blackmarket.mask_colors }
		}

		for _, info in ipairs(bp_checks) do
			local bp_part = mask.blueprint[info.key]
			if type(bp_part) == "table" and bp_part.id and bp_part.id ~= "nothing" and bp_part.id ~= "no_color_no_material" and bp_part.id ~= "no_color_full_material" then
				local entry = info.tbl and info.tbl[bp_part.id]
				local dlc, steam_unowned = get_entry_locked_dlc(entry, bp_part.global_value)
				if dlc then
					local part_name = localize_name(entry and entry.name_id, bp_part.id)
					add_reason(
						reasons,
						seen,
						"INVALID_MASK",
						string.format("%s '%s' - unowned DLC: %s", info.label, part_name, format_dlc_label(dlc, steam_unowned))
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
	local dlc, steam_unowned = get_entry_locked_dlc(melee_tweak)

	if dlc then
		local melee_name = localize_name(melee_tweak and melee_tweak.name_id, melee_id)
		add_reason(
			reasons,
			seen,
			"INVALID_MELEE",
			string.format("'%s' - unowned DLC: %s", melee_name, format_dlc_label(dlc, steam_unowned))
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
	local dlc, steam_unowned = get_entry_locked_dlc(proj_tweak)

	if dlc then
		local proj_name = localize_name(proj_tweak and proj_tweak.name_id, grenade_id)
		add_reason(
			reasons,
			seen,
			"INVALID_THROWABLE",
			string.format("'%s' - unowned DLC: %s", proj_name, format_dlc_label(dlc, steam_unowned))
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
			local dlc, steam_unowned = get_entry_locked_dlc(entry)
			if dlc then
				local char_name = localize_name(entry.name_id, char_id)
				add_reason(
					reasons,
					seen,
					"INVALID_CHARACTER",
					string.format("'%s' - unowned DLC: %s", char_name, format_dlc_label(dlc, steam_unowned))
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
			self:check_weapon_dlc(primary, "Primary weapon", reasons, seen)
		end
	end

	if managers.blackmarket.equipped_secondary then
		local ok, secondary = pcall(managers.blackmarket.equipped_secondary, managers.blackmarket)
		if ok and secondary then
			self:check_weapon_dlc(secondary, "Secondary weapon", reasons, seen)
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
				"INVALID_DEPLOYABLE",
				string.format("Secondary deployable '%s' without Jack of All Trades Aced", secondary_dep)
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
				local slot_label = (slot == 1) and "Primary deployable" or "Secondary deployable"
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
							"MANY_DEPLOYABLES",
							string.format("%s '%s': %d/%d vanilla max", slot_label, eq_name, skill_allowed, hard_cap)
						)
						effective_max = hard_cap
					end
					if tweak_cap and effective_max > tweak_cap then
						add_reason(
							reasons,
							seen,
							"MANY_DEPLOYABLES",
							string.format("%s '%s': %d/%d max", slot_label, eq_name, skill_allowed, tweak_cap)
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
								"MANY_DEPLOYABLES",
								string.format("%s '%s' in loadout: %d/%d", slot_label, eq_name, num_outfit_amt, limit)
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
									"MANY_DEPLOYABLES",
									string.format("%s '%s' in loadout: %d/%d", slot_label, eq_name, num_amt, limit)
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
									"MANY_DEPLOYABLES",
									string.format("%s '%s' in game: %d/%d", slot_label, eq_name, cur_amt, limit)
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
					"MANY_THROWABLES",
					string.format("'%s' max cap modified: %d/%d", proj_name, tweak_max, vanilla_max)
				)
			end

			if effective_max then
				local eq_num = tonumber(equipped_amt)
				if eq_num and eq_num > effective_max then
					add_reason(
						reasons,
						seen,
						"MANY_THROWABLES",
						string.format("'%s' equipped: %d/%d", proj_name, eq_num, effective_max)
					)
				end

				if managers.player.get_max_grenades then
					local ok_pm, player_max = pcall(managers.player.get_max_grenades, managers.player, grenade_id)
					if ok_pm and type(player_max) == "number" and player_max > effective_max then
						add_reason(
							reasons,
							seen,
							"MANY_THROWABLES",
							string.format("'%s' max amount: %d/%d", proj_name, player_max, effective_max)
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
							"MANY_THROWABLES",
							string.format("'%s' in game: %d/%d", proj_name, synced_amt, effective_max)
						)
					end
				end
			end
		end
	end
end

-- Hosted contract / heist DLC check (mirrors NetworkPeer:verify_job when acting as host)
function CheaterTagSelfCheck:check_hosted_job(reasons, seen)
	if not (Network and Network.is_server and Network:is_server()) then
		return
	end
	if not (managers and managers.job and managers.job.current_job_id and tweak_data and tweak_data.narrative) then
		return
	end

	-- Crime Spree and Holdout do not enforce individual heist DLC ownership
	if managers.crime_spree and managers.crime_spree.is_active then
		local ok_cs, is_cs = pcall(managers.crime_spree.is_active, managers.crime_spree)
		if ok_cs and is_cs then
			return
		end
	end
	if managers.skirmish and managers.skirmish.is_skirmish then
		local ok_sk, is_sk = pcall(managers.skirmish.is_skirmish, managers.skirmish)
		if ok_sk and is_sk then
			return
		end
	end

	local ok_job, job_id = pcall(managers.job.current_job_id, managers.job)
	if not ok_job or type(job_id) ~= "string" or job_id == "" then
		return
	end

	local narrative = tweak_data.narrative
	local raw_job = type(narrative.jobs) == "table" and narrative.jobs[job_id] or nil
	local resolved_job = nil
	if narrative.job_data then
		local ok_jd, jd = pcall(narrative.job_data, narrative, job_id)
		if ok_jd and type(jd) == "table" then
			resolved_job = jd
		end
	end

	local job_entries = {}
	if type(resolved_job) == "table" then
		table.insert(job_entries, resolved_job)
	end
	if type(raw_job) == "table" and raw_job ~= resolved_job then
		table.insert(job_entries, raw_job)
	end
	if type(raw_job) == "table" and type(raw_job.job_wrapper) == "table" and type(narrative.jobs) == "table" then
		local wrapped_id = raw_job.job_wrapper[1]
		if wrapped_id and type(narrative.jobs[wrapped_id]) == "table" then
			table.insert(job_entries, narrative.jobs[wrapped_id])
		end
	end

	for _, entry in ipairs(job_entries) do
		local job_dlc, steam_unowned = get_entry_locked_dlc(entry)
		if job_dlc then
			local job_name = localize_name(
				(resolved_job and resolved_job.name_id) or (raw_job and raw_job.name_id) or entry.name_id,
				job_id
			)
			add_reason(
				reasons,
				seen,
				"INVALID_JOB",
				string.format("Contract '%s' - unowned DLC: %s", job_name, format_dlc_label(job_dlc, steam_unowned))
			)
			return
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
			add_reason(reasons, seen, "SESSION_CHEATER")
		end
	end
end

function CheaterTagSelfCheck:evaluate_profile()
	local reasons = {}
	local seen = {}

	self:check_skill_points(reasons, seen)
	self:check_dlc_items(reasons, seen)
	self:check_hosted_job(reasons, seen)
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

	local hosted_job_id = ""
	if Network and Network.is_server and Network:is_server() and managers and managers.job and managers.job.current_job_id then
		local ok, jid = pcall(managers.job.current_job_id, managers.job)
		if ok and type(jid) == "string" then
			hosted_job_id = jid
		end
	end

	return outfit_str .. "|" .. hosted_job_id .. "|" .. table.concat(reasons, ";")
end

function CheaterTagSelfCheck:run_check(manual)
	if not self:is_managers_ready() then
		if manual then
			self:send_local_message(
				"Please wait for the game menus to finish loading before running the check.",
				Color.yellow,
				true
			)
		end
		return
	end

	local reasons = self:evaluate_profile()
	local is_cheater = self:report_result(reasons, manual)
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

		CheaterTagSelfCheck:report_result(reasons, false)
	end)
end

-- When executed directly via the SuperBLT keybind, run the manual check immediately
if not rawget(_G, "CheaterTagSelfCheck_SuppressAutoRun") then
	CheaterTagSelfCheck:run_check(true)
end
