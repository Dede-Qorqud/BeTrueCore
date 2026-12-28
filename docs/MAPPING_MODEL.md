# BeTrueCore Mapping Model
## Evidential Layer Boundary Definition

**Version:** 0.9 — aligned with the public-surface audit of 04.10.2026, the data-protection lens of 10.10.2026, the transaction side-channel lens of 10.10–13.10.2026, the statistical-disclosure lens of 14.10.2026, the prompt-injection lens of 20.10.2026 and the control-capture lens of 22.10.2026
**Repository:** github.com/Dede-Qorqud/BeTrueCore

---

## Overview

The Mapping Model defines the evidential layer boundary between BeTrueCore's internal architecture and external systems. It specifies what data crosses each layer boundary, in which direction, and under what cryptographic guarantees.

---

## Layer Architecture

```
L0  Identity Input          NIN-code ZK-commitment + session timing
     ↓
L1  Cryptographic Proof     ZK-SNARKs + anti-collusion protocol (Circom/Groth16) + ZK nullifier + Lit Protocol MPC
     ↓
L2  Execution               Optimism L2 — smart contract execution; the VWU
                            calculation runs in the protocol, L2 receives its
                            result (lens B5)
     ↓
L3  Lock                    Lit Protocol — time-lock, information symmetry until reveal
     ↓
L4  Data Availability       Celestia DA — public audit log (immutable, independent)
     ↓
L5  AI Agent Layer          Analyst × 3 + Strategist × 3 + Sentinel × 3
                            READ-ONLY — no write access to any data structure
```

---

## Boundary Definitions

### L0 → L1 Boundary

| Data | Direction | Format | Guarantee |
|------|-----------|--------|-----------|
| NIN-code ZK-commitment | L0 → L1 | bytes32 hash | State ID verified |
| Session timing | L0 → L1 | uint256 timestamp | Liveness proof |

**What does NOT cross:** Raw NIN-code, state identifier plaintext.  
**Guarantee:** No raw NIN-code or state identifier ever leaves L0.

**Withdrawn: behavioral channel.** An earlier design verified the participant
biometrically, and a behavioral-entropy field remained in this table after the
move to the NIN-code. It is removed. Three reasons, in order of weight. The
protocol cannot verify where a client-side measurement came from: a zero-
knowledge proof establishes knowledge of a value, never its provenance, so a
script can prove what a person proves. A stable per-participant feature vector
is itself a quasi-identifier — it would link the same actor across sessions,
which is exactly what L0 exists to prevent. And a behavioural signature used for
recognition is biometric data under EU law: it cannot be anonymised, because
recognition is its purpose. Admission is proved at L0 by the state identifier;
that a human sits behind a given session is not provable on-chain, here or
anywhere, and the architecture does not claim it.

### L1 → L2 Boundary

| Data | Direction | Format | Guarantee |
|------|-----------|--------|-----------|
| ZK identity proof | L1 → L2 | bytes (SNARK) | Valid registration |
| ZK nullifier | within L1 | bytes32 | One entry per secret per session. Kept in one list, the registry's |
| Encrypted ballot | within L1 | bytes (anti-collusion protocol), with a proof of whose it is and a seal over the leaf | Receipt-free inside the protocol perimeter. The core takes no ballot: `src/Poll.sol` is the one door |
| ZK correctness proof | L1 → L2 | bytes (SNARK) | Coordinator result valid |

**What does NOT cross:** Plaintext choice, participant address, intermediate choices.  
**Guarantee:** Receipt-freeness inside the protocol perimeter — a participant who holds their own key cannot produce a verifiable proof of their choice for a third party. Two premises lie outside that perimeter and are closed by no scheme in this architecture: someone watching the participant at the moment of choosing, and a key held by someone else. See "Receipt-Freeness Guarantee — and its limit" below.

### L2 → L4 Boundary (via L3)

| Data | Direction | Format | Guarantee |
|------|-----------|--------|-----------|
| VWU update counter | L2 → L4 | uint256 | Running total of applied updates — no address, no value, no delta |
| Per-commitment session delta | L2 → L4 | int256 against bytes32 | Signed contribution for one session, in the open, against the commitment it belongs to — see the third-channel note below |
| Session result | L2 → L4 | SessionResult struct | Coordinator-verified |
| Verdict proposed by the Harmony Agent | L2 → L4 | Verdict enum per side of the dilemma, with the cells and the scores it rests on | The agent's own conclusion, archived as submitted. The enum begins with the value for "no measurement was made"; green is a finding, never a default |
| Verdict recomputed by the chain | L2 → L4 | Verdict enum per side of the dilemma | Computed by `HarmonyAgent.computeFinalVerdict` from the submitted cells, by the map's own rule, and archived beside the agent's conclusion so that any divergence between the two stays visible to a reader. On the finalization path since 29.11.2026: `finalizeSession` calls that function and stores what it returns, so what crosses this boundary as the session's verdict is the chain's recomputation, and the agent's conclusion is the record beside it. See `docs/AUTHORITY_CHAIN.md`, §14 |
| CellTriggered events | L2 → L4 | Event log | Immutable audit. Each names the side it was read on and the version of the map, and marks its score as agent testimony |
| Texts of the session's three dilemmas | L2 → L4 | string, one per dilemma, with the result | Matched with the commitment the session opened with. Written by participants, and permanent |
| Registration counter | L2 → L4 | uint256 | Running count of registered participants — no address, no commitment |

**What does NOT cross:** Individual choices, participant identities, VWU formula internals, individual support levels per dilemma, the moment at which a named participant changed status.  
A participant's VWU balance is not written across this boundary either, but it is no longer listed as withheld: it does not need to be written to be known. Every participant starts at the non-burnable base and every later change crosses as a per-commitment delta, so the balance held against any commitment follows by addition. Lens B4.  
**Guarantee:** Public verifiability without revealing individual choices.  
**Scope of this guarantee:** it covers the event log and the public API — the two channels that make bulk collection cheap. Solidity `private` is a compile-time visibility rule, not confidentiality: storage slots remain readable from an archive node. Plaintext-free storage of the balance is a Trial 2 design item, not a boundary this document can assert today.

**Third channel, and what was done about it (lens B5).** A boundary is crossed not only by events and getters but by the arguments of a call, which are visible on the peer-to-peer network before any block holds them and stay in the chain's history. Until 10.10.2026 the call that applies a session carried the inputs of the VWU calculation for each participant — completed steps, prompt flags, and the support level recorded for each of the three agenda dilemmas — against the commitment they belonged to. That is a per-person record of how someone responded, published after the reveal: the key rotation of L1 protects a choice up to that point and no further, and nothing in the line above held for it.

The calculation was moved out of the contract. The protocol computes each contribution and the call now carries one signed number per commitment. The per-session delta therefore still crosses this boundary, in the open, against a commitment — it is listed as crossing, not as withheld. What no longer crosses is the response it was computed from.

**What this costs, stated plainly.** With the formula outside the contract, a credit cannot be recomputed by a third party from on-chain data: correctness of a credit rests on the protocol today. A ZK proof of the credit closes this, and it belongs with plaintext-free storage of the balance — the same Trial 2 item, not a separate one. The guarantee of the counting itself is unaffected: the ZK correctness proof of the tally is independent of this change.

### L4 → L5 Boundary

This is the one boundary in this document where what crosses is not a number, a
hash or a proof, but text — and the text is written by participants.

| Data | Direction | Format | Guarantee |
|------|-----------|--------|-----------|
| Session records | L4 → L5 | archive read, aggregate | Read-only gateway; its schema contains no write endpoint. Seven agents read after the tally and before finalization, because the Harmony Agent draws on the other six and `finalizeSession` takes its report. The Assistant reads finalised sessions. The Formatter reads nothing across this boundary: it works on the participant's device |
| Proof records | L4 → L5 | archive read | Read-only gateway. A proof one participant handed in is an argument of a call and is not returned |
| VWU snapshot | L4 → L5 | aggregate | No individual choice is reachable through this channel |
| Texts of the session's three dilemmas | off-chain → L5 | text | None at the moment of reading. While a session runs the chain holds a commitment to each text; the text is published with the result, after the agents that read before the verdict have read it. A reader can then hold the report against the text that was in force, and nothing proves that this is the text the agents were given |

**What does NOT cross:** individual choices, participant identities, the values the VWU calculation is composed of, and any write capability whatsoever. To the Harmony Agent two more things do not cross, the counts of the result and the sums of weight: how many chose Option A, chose Option B or stayed silent, and how much weight stands behind each. That is an organisational guarantee, kept by the coordinator and at the gateway, and the chain cannot check it.

**What the gateway answers from:** events, never the arguments of a call. The arguments of `applySessionParticipation` set one commitment beside one signed number per person, so an agent that could read them would see individuals. Events that name a label are left out as well: those of an entry, of a ballot and of the leaves of the composition tree. This is an organisational guarantee, kept by whoever runs the gateway, and the chain cannot check it. The full rule is in `docs/L5_MANAGED_AGENTS.md`.

**Guarantee:** an agent reads what the archive exposes and can change nothing. The orchestrating contract holds no write permission to L0–L4; the pre-built tool set is not declared on the agent, so no shell, file or network tool exists in its session; the gateway exposes read endpoints only.

**Scope of this guarantee:** it covers what an agent can *do*, not what an agent can be made to *say*. The text in the last row is authored by participants, and a language model draws no architectural line between an instruction and a datum — text placed there can steer what the agent reports. No current technique prevents this and the architecture does not claim to. Lens B1; the full position is in `docs/AUTHORITY_CHAIN.md`, §13.

### L5 → L2 Boundary

The agent layer writes to no data structure, but it does produce an output and that output crosses back. It is listed because a boundary document that omits it suggests the layer has no outward direction at all.

| Data | Direction | Format | Guarantee |
|------|-----------|--------|-----------|
| Reports of the other agents | within L5 | JSON, one per agent session | Do not cross. They go to the Harmony Agent through the relay, validated against a fixed schema in ordinary code. No contract receives them, so the chain can show neither that they were made nor that they were heeded |
| Cells the Harmony Agent found touched | L5 → L2 | uint8 per matrix cell | Determined by the agent off-chain, outside the chain's view. Coordinates bounded to the 23 × 32 matrix and scores to 0–100 by the receiving contract; refused entries are counted and published |
| Counts of the result, per side of the dilemma | L2 only | uint256 pairs | Not a crossing from L5 since 29.11.2026: the counts reach the chain in the session result, from the coordinator, and the agent's report carries the cells, their scores and its conclusion. The agent neither supplies the counts nor is given them: they have no bearing on a colour and are shown on the Panorama |
| The Harmony Agent's own conclusion | L5 → L2 | Verdict enum per side of the dilemma | Archived as submitted. It is not entered as the verdict: the chain recomputes and archives both |

**What does NOT cross:** any instruction, any write, any influence on a participant's weight, any access to an individual choice.

**Guarantee:** the contract aggregates the scores of the Harmony Agent's report by a fixed rule no agent can change, and refuses malformed entries before aggregation rather than skipping them silently. For the verdict the rule is stricter than aggregation: `HarmonyAgent.computeFinalVerdict` recomputes it from the submitted cells by the map's own rule and archives its own result beside the agent's conclusion, so that the two can be read against each other.

**Wired since 29.11.2026, and what it leaves to the paragraph below.** `finalizeSession` in `BeTrueCoreCore.sol` hands the reported cells to that function and stores the verdicts it returns, so the verdict a session carries is the chain's, and a conclusion submitted beside the cells decides nothing. The function is `onlyCoordinator` and the core holds that role, so no binding verdict can be recorded by another route. It is recorded as `established 29.11.2026` in the requirements table of `docs/AUTHORITY_CHAIN.md`, §14. What it does not reach is the scope stated below: the rule is applied to the cells the agent named, and naming them is still the agent's act.

**Scope of this guarantee:** the arithmetic is exact over inputs that are testimony. The cells themselves are testimony too — which cells a result touches is determined by the agent, off-chain, and the chain recomputes from what it was given rather than finding the cells itself. A signal from L5 carries the standing of a witness statement, not of a measurement, and no text of this project should present it otherwise.

| Agent | Reads from | Writes to | Function |
|-------|-----------|-----------|----------|
| Analyst × 3, the Notary | Analyser and Indicator: the texts of the session's dilemmas. Formatter: the participant's own draft, on their device | NOTHING | Help with wording before a prompt is sent; marks on manipulation and on ethical standards, blocking nothing |
| Strategist × 3, the Mirror | The texts of the dilemmas and of the options someone chose. Harmony Agent: the findings of the other agents as well | NOTHING | Ethical reading, risk reading, and the Harmony Agent's verdict proposal, made without the counts |
| Sentinel × 3, the Matrix | Guard: the findings and the map. Observer: the map's version and past sessions. Assistant: past results | NOTHING | A check of the measuring, not of people: findings against the map, change over time, and the community's history laid out without comment |

**Constitutional principle:** AI agents have NO write access to any data structure. The principle holds for the register and not for the testimony: no mechanism lets an agent write the author's verdict, and none constrains what the agent says it saw.  
**"AI is the notary. The human is the author."**

---

## Anti-Collusion Protocol Integration Points

### Key Rotation Protocol

```
Session open
    ↓
Participant submits encrypted choice
    ↓
Participant may rotate key + submit new choice (up to the per-participant
message limit; once spent, it is spent for the rest of the session)
    ↓
TIME LOCK — session closes
    ↓
Only FINAL choice counts (previous keys invalidated)
    ↓
Coordinator publishes result + ZK correctness proof
    ↓
Today the proof is stored and not checked on chain (src/Poll.sol).
Once it is checked, a false result is refused
```

### Receipt-Freeness Guarantee — and its limit

Inside the protocol perimeter, a participant cannot demonstrate their final choice to any external party, because:
1. All intermediate choices are equally plausible
2. Final choice is cryptographically hidden until after time lock
3. Key-rotation invalidates all intermediate proofs

Two premises lie outside that perimeter and are closed by no scheme here: someone watching the participant at the moment of choosing, and a coercer holding the message key, who then sends the last message himself and is served by key rotation exactly as the participant would be. Re-choice is bounded as well, by the per-participant message limit named above. The full statement is in `docs/AUTHORITY_CHAIN.md`, §12, and in `WHITEPAPER.md`, 5.7.

### The Coordinator Role — a boundary of its own

The coordinator named in the tables above is a role held by an address, as is the address registered as the Harmony Agent in the matrix contract. A third stood here until 28 November 2026 — the address that wrote the Merkle root — and it is named as gone rather than struck out, because this section ends by saying that a role becomes proved by disappearing, and this is the one that did: the chain now computes the root itself from the core's own queue of registrations. The roles are named here rather than left implicit, because a boundary document that omits them describes a protocol with no holders.

**What holds.** A role is transferred in two steps and never in one: the current holder nominates, the nominee accepts, and nothing has moved until acceptance. Both steps emit events, so a change of hands is archived rather than silent. No role reads an individual choice, alters a record already written, or changes a participant's weight, and the bounds a contract places on the values it accepts hold against the role as against anyone else.

**What does not hold, and is not claimed.** That a role belongs to the community cannot be proved while an address holds it. It is disclosed, not proved: who holds the key is named publicly, and a reader is relied upon to look. No statute closes this — a community has no legal personality and needs none, and the statutes of the association that operates the application are the association's, not the community's. Resting the claim on those statutes would cut the root of authority this architecture starts from: the root of a mandate is the decision procedure itself, not a register entry.

**How it becomes proved.** By the role disappearing. By the third trial the community governs through the protocol itself and there is nothing left for anyone to hold. The full statement is in `docs/AUTHORITY_CHAIN.md`, §14.

---

## VWU Calculation Boundary

The VWU formula has a defined disclosure boundary: what it is composed of is
public, the coefficients are not, and — since 10.10.2026 — the values it is
computed from do not leave the protocol.

**Where the calculation runs.** In the protocol, before the session is applied
to L2. The contract receives the computed contribution, bounds it against the
non-burnable base and the cap, and credits it. It does not receive the values
below and cannot reconstruct them.

**What the calculation is composed of (public as a list, private as values):**
- `steps_completed` (uint8, 0–7) — depth of the seven-step participation cycle
- `prompt_submitted` (bool) — whether the participant submitted a prompt
- `prompt_in_agenda` (bool) — whether that prompt entered the TOP-3 agenda
- `dilemma_support` (uint8[3]) — support level recorded for each of the three
  agenda dilemmas, which are the same three for everyone; the value is the
  individual participant's, and the scale itself is protected

These four are named here so that the composition of the measure is open to
inspection. Their values are a per-person record of how someone responded, and
they are not published anywhere: not in an event, not in a getter, and not in
the arguments of a call. See the note on the third channel under the L2 → L4
boundary above.

**Output (public):**
- `vwu_delta` (int256) — signed change to the participant's VWU balance;
  the balance never falls below the non-burnable base of 1.00 VWU, stored as
  100 at the ×100 scale used throughout the engine
**Internal mechanics (protected):**
- Non-linear growth factor
- Component limits and the support-level scale
- Memory length and adaptation coefficients
- Full formula specification

**Open part of the composition:** Activity 40% + Utility 60%.

The Harmony Agent traffic-light verdict is not part of this calculation. It is
an ethical indication displayed by the Panorama, applied to each side of a
dilemma separately — Option A and Option B alike, by one and the same measure —
while silence receives no colour at all. It does not affect participant weight.

**Protection:** BeTrueCore master document, timestamped via OpenTimestamps SHA-256.

---

## External System Boundaries

### ReceiptOS Integration (Mapping v0)

| Interface point | BeTrueCore provides | ReceiptOS provides |
|----------------|--------------------|--------------------|
| Session result | Aggregated VWU-weighted outcome | Receipt verification |
| ZK proof | Correctness proof of counting | Audit confirmation |
| Celestia DA | Public log reference | Independent audit |

### Celestia DA Public Audit

All events written to Celestia DA are:
- **Immutable** — cannot be altered after writing
- **Public** — any independent observer can verify
- **Trustless** — no need to trust BeTrueCore backend

Events logged, in the form they take after the public-surface audit of
04.10.2026 — none of them names a participant:

| Event | Carries |
|-------|---------|
| `RegistryGrew` | running count of registered participants |
| `ParticipationApplied` | session id, number of records applied |
| `SessionOpened` | session id, the hash of each of the three dilemmas, the window, the composition root |
| `DilemmaPublished` | session id, dilemma, the text: the question, both options and the random line, byte for byte as they were hashed. Emitted with the result and never before it |
| `SessionFinalized` | session id; for each of the three dilemmas six values — a count and the sum of the weight behind it for OPTION_A, for OPTION_B and for silence, the silent pair counted by the core itself; and one tally proof hash. Since 29.11.2026 it carries no verdict at all: the verdicts of a session are emitted in the same transaction by `VerdictComputed`, and the agent's conclusion beside them by `AgentConclusionRecorded` |
| `CellTriggered` | session id, dilemma, side (Option A or Option B, never silence), matrix cell, version of the map its priority was taken from, Ematch score, the mark `agent testimony` on that score, verdict |
| `VerdictComputed` | session id, dilemma; per side, aggregate score, verdict, cells activated |
| `AgentConclusionRecorded` | session id, dilemma; per side, the conclusion the agent submitted and the verdict the chain computed; and a flag where the two disagree |
| `ReportEntriesRejected` | session id, dilemma; per side, how many cell coordinates and how many scores were refused before aggregation. Emitted on every computation, including when both counts are zero, so a dilemma where nothing was refused says so |
| `VWUUpdated` | running count of updates — no address, no value |
| `StatusAdvanced` | status level and how many participants hold it |
| `PollOpened`, `ParticipantJoined`, `MessagePublished`, `PollFinalized` | poll id, session-bound nullifier at entry, encrypted payloads each with a seal over the leaf it belongs to, aggregated totals. The record of a ballot does not carry the nullifier. The call that sent it does |

**Legal status of what is archived.** Most of these events carry nothing bound to a participant: session ids, matrix cells, Ematch scores, verdicts, aggregated results. Five need care. `DilemmaPublished` carries text written by a participant. It names no author, but whatever the text says about anyone stays in the log, and no contract can judge that; the check belongs to the application, before the text enters the agenda. `ParticipantJoined` carries a session-bound nullifier — it names nobody, but within one session it distinguishes one participant from the rest, and that is what a pseudonym does; under EU data protection law a pseudonym is an identifier, not the absence of one. `RegistryGrew` and `StatusAdvanced` carry counts over the community, and the assessment once deferred was made by the lens B4 audit of 14.10.2026: each is published on every event that moves it, so what the log holds is a numbered notice rather than an aggregate — consecutive values differ by one participant, and the transaction that caused the move stands beside them. `SessionFinalized` is the widest of the five, and its width is a decision rather than a leak: six values go out for each of the three dilemmas, and the roster total the Panorama shows at its head is the sum of the three, by people and by weight alike, so the chain stores six values per dilemma and no seventh; and because silence covers those who did not take part at all as well as those who chose nothing, the three rows account for the whole roster exactly. So the three-way split of a session is not something an arithmetician reconstructs; it is something the protocol states. Note what the event does not carry: which side was the majority. The chain records OPTION_A and OPTION_B, never which of them was larger, and reading the numbers is what makes one of them the majority — so a verdict can never have been issued on the strength of that. What is protected is not the figures but which participant stands behind which value, and that is the work of L0 and L1. The weight sums carry further than the counts, because weight is individual and changes slowly: in a small and stable community a sum over a series of sessions is a narrower fact than a count, and that series is the part not yet assessed.

Because the archive is immutable by design, a record written here cannot be removed afterwards. The architecture answers this by not writing what would have to be removed: no address, no balance, no delta, no participant-bound value beyond the session-scoped nullifier. The text of a dilemma is the one exception to that answer, accepted because a result nobody can read against its question is not checkable. The published guidance on anonymisation does not address immutable public ledgers at all, so nothing in this paragraph rests on it. The full data-protection position, with its sources, is in `docs/AUTHORITY_CHAIN.md`, §11.

---

## Glossary

| Term | Definition |
|------|-----------|
| Receipt-freeness | Property that prevents a participant who holds their own key from proving their choice to a third party, inside the protocol perimeter. It does not hold against observation at the moment of choosing, nor against a key held by someone else |
| Time lock | Session close — after which no choice changes are accepted |
| ZK nullifier | Cryptographic token preventing double-voting |
| VWU | Vote Weight Unit — non-transferable, non-marketable participation weight |
| Anti-collusion protocol | Circom/Groth16 implementation of the MACI pattern for collusion-resistant voting. The MACI repository (appliedzkp/maci) was archived August 19, 2026. BeTrueCore builds independently on the Groth16 proving system and the Circom toolchain, and depends on no MACI release or version |
| Ematch | Ethical match score (0–1) for each intersection cell in the 736-point matrix |
