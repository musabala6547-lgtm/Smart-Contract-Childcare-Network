# Summary

Add two independent Clarity contracts to support a decentralized childcare network:

- caregiver-verification-system: Registry and safety monitoring with background checks, incidents, and a clamped safety score.
- childcare-scheduling-optimization: Caregiver profiles, availability slots, parent requests, and deterministic matching on-chain.

# Context

This change initializes the core on-chain logic for verifying caregivers and coordinating care requests. There are no cross-contract calls or traits; each contract is self-contained for clarity and auditability.

# Implementation Notes

- Clarity version: v3 syntax (as configured in Clarinet.toml).
- No traits, no cross-contract calls.
- Conservatively bounded string sizes; all arithmetic is clamped or asserted.
- “block”/“appeal-block” metadata stored using monotonic counters to avoid non-portable block height introspection.
- Admin model (verification contract):
  - bootstrap-owner sets the owner once.
  - Owner may add/remove moderators; owner/moderators can flip verified flags.
- Matching model (scheduling contract):
  - Parents submit requests with region, time window, and budget.
  - Caregivers maintain profiles and availability slots.
  - match-request validates a candidate slot against the request deterministically.

# How to Test

- Type-check:
  - clarinet check
- Quick REPL sessions:
  - clarinet console
- Suggested happy path (pseudo-steps):
  1) In verification contract: bootstrap-owner; caregivers register; moderator/owner verifies caregivers.
  2) In scheduling contract: caregiver upsert-profile + add-slot; parent request-care; parent calls match-request with candidate slot; caregiver accept-match.

# Contract APIs (selected)

caregiver-verification-system
- register-caregiver(name, region)
- update-background-check(caregiver, hash)
- set-verified(caregiver, flag)
- report-incident(caregiver, code, weight, note)
- appeal-incident(id, appeal-note)
- get-caregiver(caregiver) -> (optional tuple)
- get-incident(id) -> (optional tuple)
- get-safety-score(caregiver) -> uint
- is-verified(caregiver) -> bool

childcare-scheduling-optimization
- upsert-profile(region, base-rate)
- add-slot(start, end, capacity)
- deactivate-slot(id)
- request-care(region, start, end, max-rate)
- match-request(req-id, slot-id)
- accept-match(req-id)
- cancel-request(req-id)
- get-profile(principal) -> (optional tuple)
- get-slot(id) -> (optional tuple)
- get-request(id) -> (optional tuple)

# Risks & Limitations

- Scheduling match is deterministic given a candidate slot-id; off-chain helpers can propose candidates.
- Safety scoring is simplistic by design (weights 1–10, linear penalty); adapt as needed.
- Owner bootstrap must be called once; contract does not hardcode deployer.

# Checklist

- [x] Two .clar contracts
- [x] clarinet check passes
- [x] No cross-contract calls or trait usage
- [x] README on main; contracts on development
- [x] Proper PR title and body