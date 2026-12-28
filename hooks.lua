if not rawget(_G, "CheaterTagSelfCheck") then
	rawset(_G, "CheaterTagSelfCheck_SuppressAutoRun", true)
	dofile(ModPath .. "check.lua")
	rawset(_G, "CheaterTagSelfCheck_SuppressAutoRun", false)
end

CheaterTagSelfCheck._registered_hooks = CheaterTagSelfCheck._registered_hooks or {}

local req = RequiredScript and RequiredScript:lower() or ""

if req == "lib/network/base/basenetworksession" and not CheaterTagSelfCheck._registered_hooks[req] then
	CheaterTagSelfCheck._registered_hooks[req] = true

	if BaseNetworkSession then
		if BaseNetworkSession.create_local_peer then
			Hooks:PostHook(BaseNetworkSession, "create_local_peer", "CheaterTagSelfCheck_CreateLocalPeer", function(self)
				CheaterTagSelfCheck:reset_session_state()
				if CheaterTagSelfCheck:is_online_session() then
					CheaterTagSelfCheck:schedule_auto_check(1.5, true)
				end
			end)
		end

		if BaseNetworkSession.check_send_outfit then
			Hooks:PostHook(BaseNetworkSession, "check_send_outfit", "CheaterTagSelfCheck_CheckSendOutfit", function(self)
				if CheaterTagSelfCheck:is_online_session() then
					local force = not CheaterTagSelfCheck._session_announced
					CheaterTagSelfCheck:schedule_auto_check(0.6, force)
				end
			end)
		end

		if BaseNetworkSession.on_network_stopped then
			Hooks:PostHook(BaseNetworkSession, "on_network_stopped", "CheaterTagSelfCheck_OnNetworkStopped", function(self)
				CheaterTagSelfCheck:reset_session_state()
			end)
		end
	end

elseif req == "lib/network/base/clientnetworksession" and not CheaterTagSelfCheck._registered_hooks[req] then
	CheaterTagSelfCheck._registered_hooks[req] = true

	if ClientNetworkSession and ClientNetworkSession.on_join_request_reply then
		Hooks:PostHook(ClientNetworkSession, "on_join_request_reply", "CheaterTagSelfCheck_ClientJoinReply", function(self, reply)
			-- reply == 1 indicates the lobby join request was accepted
			if reply == 1 then
				CheaterTagSelfCheck:reset_session_state()
				if CheaterTagSelfCheck:is_online_session() then
					CheaterTagSelfCheck:schedule_auto_check(1.2, true)
				end
			end
		end)
	end

elseif req == "lib/network/base/hostnetworksession" and not CheaterTagSelfCheck._registered_hooks[req] then
	CheaterTagSelfCheck._registered_hooks[req] = true

	if HostNetworkSession and HostNetworkSession.on_load_complete then
		Hooks:PostHook(HostNetworkSession, "on_load_complete", "CheaterTagSelfCheck_HostLoadComplete", function(self)
			if CheaterTagSelfCheck:is_online_session() then
				local force = not CheaterTagSelfCheck._session_announced
				CheaterTagSelfCheck:schedule_auto_check(1.2, force)
			end
		end)
	end

elseif req == "lib/managers/jobmanager" and not CheaterTagSelfCheck._registered_hooks[req] then
	CheaterTagSelfCheck._registered_hooks[req] = true

	if JobManager and JobManager.activate_job then
		Hooks:PostHook(JobManager, "activate_job", "CheaterTagSelfCheck_ActivateJob", function(self)
			if CheaterTagSelfCheck:is_online_session() and Network and Network.is_server and Network:is_server() then
				local force = not CheaterTagSelfCheck._session_announced
				CheaterTagSelfCheck:schedule_auto_check(0.8, force)
			end
		end)
	end
end
