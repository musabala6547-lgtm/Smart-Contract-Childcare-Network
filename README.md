# Smart-Contract-Childcare-Network

Decentralized childcare provider verification and parent coordination built with Clarity and Clarinet. The system comprises two independent smart contracts (no cross-contract calls) that focus on:

- caregiver-verification-system: Background check verification and ongoing safety monitoring for childcare providers.
- childcare-scheduling-optimization: Automated childcare matching based on location, availability, and parent preferences.

Both contracts are designed to be simple, auditable, and to use only the features necessary for their core responsibilities.

## Repository layout

This repository was bootstrapped with Clarinet and follows a simple branching model:

- main: Initialization files and documentation only (no contract sources committed here).
- development: Active smart contract development (contracts/*.clar and related changes).

Clarinet scaffolding includes:
- Clarinet.toml: Project configuration.
- contracts/: Contract sources (only on development after branching).
- tests/: Test harness scaffolding (TypeScript/Vitest).
- package.json: Node tooling to run tests.

## Contract 1: caregiver-verification-system

Purpose: Provide an on-chain registry for caregivers, with basic identity attributes, verification status, background check metadata, incident reporting, and a transparent safety score.

Key data structures:
- Caregiver map (principal -> struct) capturing name, region, verified?, background-check-hash, last-check-height, total-incidents, safety-score (uint 0–100).
- Incident map (uint id -> struct) with reporter, caregiver, code, weight, block-height, note (string-ascii).
- Auto-incrementing counters stored in data vars for global ids and totals.

Core functions:
- register-caregiver (public): A caregiver self-registers with display name and region. Prevents duplicates.
- update-background-check (public): Caregiver updates an off-chain background-check-hash and the chain stores the block height. Moderators may also update.
- set-verified (public): Contract owner (or moderator) sets verified true/false.
- report-incident (public): Any caller can file an incident against a caregiver. This increases incident totals and reduces safety-score with a clamped floor.
- appeal-incident (public): Caregiver can appeal their incidents by posting an appeal-note to be recorded; optionally allows partial score recovery.

Read-only helpers:
- get-caregiver, get-incident, get-safety-score, is-verified.

Invariants and constraints:
- No cross-contract calls or traits.
- Scores are clamped: 0 ≤ score ≤ 100.
- Only owner/moderator can flip verified.

## Contract 2: childcare-scheduling-optimization

Purpose: A simple scheduling and matching registry. Caregivers publish availability slots; parents post requests. Matching is an on-chain filter that finds caregivers compatible by region and overlapping time windows, then picks the earliest-available (deterministic rule).

Key data structures:
- CaregiverProfile map (principal -> struct) with region and base-hourly-rate.
- Slots map (uint slot-id -> struct) with caregiver, start-block, end-block, capacity, and active?.
- Requests map (uint req-id -> struct) with parent, region, start-block, end-block, max-rate, matched-caregiver?, and status enum.

Core functions:
- upsert-profile (public): Caregiver sets region and base rate.
- add-slot / deactivate-slot (public): Manage availability.
- request-care (public): Parent posts a request with desired window and constraints.
- match-request (public): Deterministic on-chain matcher picks a single caregiver whose slot overlaps and fits budget; records the match.
- cancel-request / accept-match (public): Simple lifecycle updates.

Read-only helpers:
- get-profile, get-slot, get-request, find-match (pure read-only simulation of the matching rule).

Invariants and constraints:
- No cross-contract calls or traits.
- Deterministic selection by ascending slot-id.

## Development

Prerequisites:
- Clarinet (3.x)
- Node.js (for the test harness)

Common commands:
- clarinet check: Type-check and lint all Clarity contracts.
- clarinet console: Local REPL to interact with contracts.
- npm test: Run generated tests (you can expand with your own).

## Branching model

- main contains project initialization and documentation.
- Create and work on development for contract sources and PRs.

## Security considerations

- This is a reference implementation. Review thoroughly before any real-world use.
- All strings are bounded (string-ascii limits); numeric ranges are clamped.
- Administrative functions restricted to contract owner or moderators.

## License

MIT