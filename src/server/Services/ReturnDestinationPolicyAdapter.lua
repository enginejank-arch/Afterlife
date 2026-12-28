--!strict
-- RUINED SEASON | Composition adapter for the canonical ReturnDestinationPolicy.
-- Bridges the policy's deterministic ResolveDestination contract to the
-- Approved/ValidateArrival contract consumed by return transport and arrival.
local Adapter = {}

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function positiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value and value > 0
		and value ~= math.huge and value ~= -math.huge and value % 1 == 0
end

function Adapter.new(basePolicy: any)
	assert(typeof(basePolicy) == "table", "BaseReturnDestinationPolicyRequired")
	assert(nonEmpty(basePolicy.Version), "ReturnDestinationPolicyVersionRequired")
	assert(basePolicy.Deterministic == true, "ReturnDestinationPolicyMustBeDeterministic")
	assert(typeof(basePolicy.ResolveDestination) == "function", "ReturnDestinationResolverRequired")
	assert(positiveInteger(basePolicy._LobbyPlaceId), "LobbyPlaceIdRequired")
	assert(positiveInteger(basePolicy._MatchPlaceId), "MatchPlaceIdRequired")

	local instance = {
		Version = basePolicy.Version,
		Deterministic = true,
	}
	function instance:ResolveDestination(matchRecord: any, participant: any, aggregate: any)
		local ok, destination, reason = pcall(function()
			return basePolicy:ResolveDestination(matchRecord, participant, aggregate)
		end)
		if not ok or typeof(destination) ~= "table"
			or destination.PolicyVersion ~= self.Version
			or destination.DestinationPlaceId ~= basePolicy._LobbyPlaceId then
			return nil, reason or "ReturnDestinationNotApproved"
		end
		local approved = table.clone(destination)
		approved.Approved = true
		return table.freeze(approved), nil
	end

	function instance:ValidateArrival(context: any, entry: any, aggregate: any)
		if typeof(context) ~= "table" or typeof(entry) ~= "table" or typeof(aggregate) ~= "table"
			or not nonEmpty(context.MatchId) or not nonEmpty(context.ResultId)
			or not nonEmpty(context.ReturnId) or not nonEmpty(context.ReturnAttemptId)
			or not positiveInteger(context.UserId)
			or context.DestinationPlaceId ~= basePolicy._LobbyPlaceId
			or context.DestinationPolicyVersion ~= self.Version
			or aggregate.ReturnPolicyVersion ~= self.Version
			or typeof(aggregate.Result) ~= "table"
			or aggregate.Result.MatchId ~= context.MatchId
			or aggregate.Result.ResultId ~= context.ResultId
			or entry.MatchId ~= context.MatchId
			or entry.ResultId ~= context.ResultId
			or entry.ReturnId ~= context.ReturnId
			or entry.UserId ~= context.UserId
			or entry.ReturnAttemptId ~= context.ReturnAttemptId
			or entry.TargetDestinationPolicyVersion ~= self.Version then
			return false, "ReturnDestinationArrivalIdentityMismatch"
		end
		local destination, reason = self:ResolveDestination(
			{ MatchId = context.MatchId, LobbyPlaceId = context.DestinationPlaceId, MatchPlaceId = basePolicy._MatchPlaceId },
			{ UserId = context.UserId },
			aggregate
		)
		if destination == nil or destination.Approved ~= true then
			return false, reason or "ReturnDestinationNotApproved"
		end
		return true, nil
	end
	return table.freeze(instance)
end

return table.freeze(Adapter)
