# AFTERLIFE Support, Refund and Incident Runbook — Design Draft

**Status:** Design-only. No support tooling, refund automation or operator console exists.

## Purchase / receipt
1. Capture issue category and approximate time; never request passwords or security answers.
2. Authorized operator locates PurchaseId in restricted receipt ledger.
3. Verify PlayerId, ProductId, ProductKey, CatalogVersion, GrantDefinitionVersion and payload fingerprint.
4. Check profile grant tombstone and result/outbox status.
5. Pending/unknown: reconcile the same PurchaseId. Never create a new grant ID.
6. Applied: confirm entitlement without exposing profile contents.
7. Fingerprint conflict: quarantine and escalate; never overwrite.
8. Refund/revocation/compensation follows approved Roblox/Creator Hub and owner policy; never promise automatic refund.
9. Compensation is a new audited versioned operation linked to original PurchaseId/GrantId.

## Match / reward / return
1. Locate ResultId/MatchId and participant record.
2. Verify immutable result fingerprint and participant outcome.
3. Check GrantId/profile tombstone.
4. Check ReturnId/latest attempt.
5. Reconcile same IDs; no new operation IDs.
6. Conflicting result fingerprint requires owner-authorized correction record.
7. Never manually mark Escaped/Victorious/rewarded without audit.

## Reliability incident
1. Classify: DataIntegrity, Transfer, MatchStart, Gameplay, Monetization, Safety, ClientPerformance.
2. Use kill switches to stop new exposure only.
3. Preserve pending results/receipts/returns/profile leases.
4. Roll back only to schema/lease-compatible build.
5. Record timeline and sanitized correlation references.
6. Close only after backlog reconciliation and owner review.

## Severity
- Critical: data corruption, duplicate grants, purchase loss, security exploit, cross-server match integrity.
- High: widespread match transfer failure, result/return backlog, core gameplay disabled.
- Medium: single map/system degraded with safe fallback.
- Low: cosmetic/UI/audio issue with no gameplay or data integrity impact.

Owner must approve escalation contacts, response windows, refund authority and support access.
