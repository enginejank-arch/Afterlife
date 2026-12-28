--!strict
-- RUINED SEASON | Composition adapter for Phase A return transfer backend.
-- Preserves the existing attempt identity and transport implementation while
-- exposing the reconciliation method required by ReturnToHubCoordinator.
local Adapter = {}

function Adapter.new(backend: any)
	assert(typeof(backend) == "table", "ReturnTransferBackendRequired")
	assert(typeof(backend.LaunchReturn) == "function", "ReturnTransferLaunchRequired")
	assert(typeof(backend.GetAttemptStatus) == "function", "ReturnTransferAttemptStatusRequired")
	local instance = {}
	function instance:LaunchReturn(...)
		return backend:LaunchReturn(...)
	end
	function instance:GetAttemptStatus(returnId: string, returnAttemptId: string)
		return backend:GetAttemptStatus(returnId, returnAttemptId)
	end
	function instance:ReconcileReturnAttempt(returnId: string, returnAttemptId: string)
		return backend:GetAttemptStatus(returnId, returnAttemptId)
	end
	function instance:Destroy()
		if typeof(backend.Destroy) == "function" then return backend:Destroy() end
		return true, nil
	end
	return table.freeze(instance)
end

return table.freeze(Adapter)
