# BeTrueCore Modular System
**Web3 Intuitive Symmetry Methodology (Web3-ISM) v1.2**

> *"AI acts as notary, not judge."*

---

## What is BeTrueCore?

BeTrueCore is an application with its own cryptographic protocol for collective decision-making.

The existing principle: transparent citizen — secret decision.

BeTrueCore: secret citizen — transparent decision.

Participant unnamed, collective decision verifiable — both at once. Outward, that means a community can put its decision in front of anyone and have the result recomputed, without a single participant being named.

Inward, the same record lets the community see its own judgement whole — no winners, no losers, self-knowledge. Through daily dilemmas: Option A or Option B, with silence recorded as a state of its own.

The protocol combines:
- Zero-Knowledge cryptography (ZK-SNARKs + anti-collusion protocol)
- State ID sovereignty (NIN-code + MPC)
- Time-locked voting (Lit Protocol)
- Cheap audit infrastructure (Celestia DA)
- AI as observer only — never as decision-maker

---

## Protocol Architecture

<img src="docs/protocol-architecture-l0-l5.png" width="650" alt="BeTrueCore — protocol architecture, L0 to L5"/>

<img src="docs/boundaries-panorama-736.png" width="650" alt="BeTrueCore — boundaries, result panorama and the 736 map"/>

The second diagram was drawn on 3 November 2026 and has not been redrawn. One line in it, that the traffic-light verdict is entered by the Harmony Agent alone, describes the code as it stood before 29 November 2026. Since that date `finalizeSession` calls `HarmonyAgent.computeFinalVerdict` and stores what the chain returned, the agent's conclusion is recorded beside it in `AgentConclusionRecorded`, and the verdict fields are gone from `SessionResult`. See `docs/AUTHORITY_CHAIN.md` section 14, the row marked established 29.11.2026.

## The Verifiable Digital Islands Concept

The concept of Verifiable Islands is embedded in BeTrueCore's architecture from the origin of the master document. The Ethereum Research discussion around agent trust networks (ERC-8004) confirmed its relevance: any on-chain reputation is merely a flat projection of real trust activity — not trust itself. Attempting to make all off-chain interaction fully visible on-chain produces enormous informational noise and vulnerability to manipulation by AGI agents.

BeTrueCore resolves this crisis through a conceptual shift: the design goal becomes not visibility but verifiability of coordination.

1. Verifiable Islands Principle: Small groups with rigid boundaries — local communities, consortiums, or sovereign cells — generate the cleanest reputation signal precisely because of their separateness, not despite it.

2. Legibility Without Exposure: Using zk-SNARKs, BeTrueCore proves the integrity of internal interactions without revealing their content. The protocol solves how to make small verifiable groups legible and legitimate to the global ecosystem while preserving their absolute autonomy from external observation.

3. Immune Pockets: In civic terms, Verifiable Digital Islands become immune pockets: NGOs, civic associations, and local governance groups — the first communities where media pressure, social campaigning, and network effects can be architecturally separated from the moment of authentic expression. Not through blocking external information — but through cryptographic separation of pressure and signal. Each such pocket will become a living proof of the protocol.
---

## Four-Layer Architecture

| Layer | Foundation |
|---|---|
| 1. Philosophical | Panopticon, Odyssey, Wabi-sabi, Sartre, Heidegger, Rogers, Gödel |
| 2. Mathematical | Bayes, Granovetter thresholds, Stochastic Resonance, Wiener Process, VWU model |
| 3. Methodological | Web3-ISM, Build-Measure-Learn, 3-6-9 model, Kintsugi Archiving |
| 4. Technical | zk-SNARKs, Circom/Groth16, Lit Protocol, Optimism L2, Celestia DA |

> *Note: The mathematical layer above lists the operational stack — instruments directly employed in the system's computational logic. Broader epistemic foundations (Gödel's incompleteness, Poincaré's intuition principle, Itô calculus for continuous-time extensions) are addressed in the preprint series on Zenodo.*

---

## Technical Stack

- **ZK Circuits:** circom 2.0+ / snarkjs v0.7+
- **Anti-collusion:** Circom/Groth16 (MACI-pattern)
- **Identity:** Web3Auth MPC Core Kit + NIN-code (ZK-transformed)
- **Time-lock:** Lit Protocol v6+
- **Data Availability:** Celestia DA
- **L2 Execution:** Optimism OP Stack
- **Smart Contracts:** Solidity ^0.8.24 + Foundry
- **Backend:** Node.js 20 LTS / TypeScript 5.4+
- **AI Agents:** Python 3.11+ / FastAPI

> *Note: The MACI repository (appliedzkp/maci) was archived August 19, 2026. BeTrueCore builds independently on the Groth16 proving system and the Circom toolchain, implementing the MACI anti-collusion pattern, and depends on no MACI release or version.*

## MVP Priority

The MVP Pilot Programme "Immune Island" will move BeTrueCore from theoretical cryptography (TRL 2) to on-chain reality (TRL 3) within a closed ecosystem of 50–100 participants. The pilot puts three things to the test. The ZK commitment layer in practice — noting that resistance to an extra entry rests on the identifier checked at the e-government gateway and is an organisational guarantee, not a cryptographic one. How far unprovability of a choice reduces social pressure, which it narrows rather than removes ([WHITEPAPER.md](WHITEPAPER.md) 5.7). And the operation of VWU — a non-linear judgment weight mechanism that cannot be purchased or instantly reproduced. A fourth thing is on trial across the programme rather than inside any one session: the coordinating role itself. While an address holds that role, that it belongs to the community is disclosed and not proved — who holds the key is named publicly, and a reader is relied upon to look. It becomes proved by disappearing: by Trial 3 of the pilot the community governs through the protocol itself, and there is nothing left for anyone to hold ([AUTHORITY_CHAIN.md](docs/AUTHORITY_CHAIN.md) §14).
For further details, see the official **[BeTrueCore MVP Pilot Programme Document](docs/BeTrueCore_MVP%20PILOT.pdf)**.

## System Architecture (L0–L5)

| Layer | Technology | Function | Role |
|---|---|---|---|
| L0 — Identity | MPC + NIN-code + Web3Auth | State ID sovereignty, key fragmentation | SPOF elimination |
| L1 — Proofs | zk-SNARKs + anti-collusion protocol (Circom/Groth16) | Participant not named, anti-collusion, ZK-Proof generation | Mathematical shield |
| L2 — Execution | Optimism (L2) | Fast, low-cost operation execution | Performance layer |
| L3 — Lock | Lit Protocol | Time-locked voting, information symmetry | Transparency layer |
| L4 — Archive | Celestia (DA) | Storage of millions of proofs at low cost | Audit infrastructure |
| L5 — AI Agents | Analyst × 3 / Strategist × 3 / Sentinel × 3 | Observation of aggregates, reported as testimony the chain checks against the map | Observation — not decision |

> *Note: Sybil identification is not a function of this layer. An extra entry leaves no aggregate for an agent to notice; and though registration has verified a Groth16 proof on-chain since 25.11.2026, that proof shows knowledge of a commitment's preimages and not that one person holds one leaf, so resistance still rests on the identifier checked at the e-government gateway, outside the protocol. What the layer does read includes text written by participants — the dilemma of the session — and the boundary that follows is in [WHITEPAPER.md](WHITEPAPER.md) 5.8 and [AUTHORITY_CHAIN.md](docs/AUTHORITY_CHAIN.md) §13.*

Four non-negotiable components for system launch:
1. Anti-collusion smart contract (Circom/Groth16) — voting core · draft v0.1 ✓
2. ZK identity proof — circom circuit (NIN-code → ZK-Proof) · draft v0.1 ✓
3. On-chain verifier for the registration proof — `contracts/RegistrationVerifier.sol`; `register` checks the proof against the commitment being registered before the registry is touched · written 25.11.2026 ✓
4. VWU calculation contract — vote weight computation · v0.8 ✓

> Without these four components the system does not function.
> Celestia and Lit Protocol added in Phase 2.

**Implementation roadmap:**
- Phase 1 — Core: 1–2 months
- Phase 2 — Integration (evidential layer boundary defined, ERC-8281 L1+L3 identified): 2–3 months
- Phase 3 — Pilot (50–100 users): 1–2 months

## MVP Documentation

- [What Questions the MVP Solves and Proves](docs/WHAT%20QUESTIONS%20THE%20MVP%20SOLVES.pdf)
- [MVP Pilot Programme](docs/BeTrueCore_MVP%20PILOT.pdf)
- [Product Interface](docs/PRODUCT%20INTERFACE.pdf)

## Status

Architecture, mathematical model and technical specification
are complete and timestamp-protected (Zenodo DOI + SHA256).

**ZK Identity Layer (L0 → L1) — circuits written and compiled:**
ZK identity circuits (Circom 2.0) → see `circuits/`

First compiled 24 November 2026 with circom 2.2.3: 11,951 constraints at
LEVELS = 20, 5,191 at LEVELS = 7, no CA01 warning at either depth. Figures,
commands and the ceremony step: [`circuits/COMPILE.md`](circuits/COMPILE.md).

The architecture is open. The circuits compile.
The next step requires hands.
If yours are among them — you will recognize it in the code.

**Three issues carry acceptance criteria rather than a wish. The first of them is done:**

| Step | Issue | What | State |
|---|---|---|---|
| 1 | [#2](https://github.com/Dede-Qorqud/BeTrueCore/issues/2) | `Verifier.sol` — generate the Groth16 verifier and wire it to `NINNullifierRegistry` | done. All six acceptance criteria are met, the last of them by the deployment of 8.12.2026 ([`DEPLOYMENTS.md`](DEPLOYMENTS.md)). Do not start this one |
| 2 | [#3](https://github.com/Dede-Qorqud/BeTrueCore/issues/3) | `MessageProcessor.sol` — process encrypted messages with key rotation | open, and half of it stands. The contract builds the session state tree from the snapshot's own leaves, recomputes the composition root and refuses to build unless it equals the session's snapshot, and it moves no state without a proof. 34 tests cover that half. What is left is the transition circuit and its verifier: Requirement 2 of the engineer package lives in the circuit, not in a contract, and the tests on key rotation wait on it. Since 26 December 2026 every ballot arrives with a seal over the leaf it belongs to, and that circuit is what opens it |
| 3 | [#1](https://github.com/Dede-Qorqud/BeTrueCore/issues/1) | `Tally.sol` — aggregate the two sides of each of the three dilemmas with a blinded commitment and a ZK proof; the core counts silence itself | open. Waits on #3 |

→ Open an Issue · ethresear.ch: [Dede-Qorqud](https://ethresear.ch/u/Dede-Qorqud)

## Current Status (December 2026)

- On a network since 8 December 2026: ten contracts deployed to OP Sepolia, chain id 11155420. Addresses, what the run established on the chain and what it leaves open are in [`DEPLOYMENTS.md`](DEPLOYMENTS.md). This is a demonstration installation and not a community's
- 15 academic preprints published on Zenodo
- Technical partnerships initiated in the Ethereum ecosystem (Phase 2 pending)
- Evidential layer boundary defined (mapping model v0.9)
- ERC-8281 integration points identified at L1 and L3
- 23×32 ethical AI matrix (736 intersection points) formalized as the rule set by which a session outcome is read — applied to the result of a vote and to nothing else, by one agent of the nine

## What blocks TRL 3

TRL 3 closes when one session runs from registration to verdict on a testnet, and a third party recomputes the result from what was published without asking anyone. Three things stand between here and there.

**No session runs from end to end.** The protocol has been on a network since 8 December 2026. Ten contracts are deployed to OP Sepolia, chain id 11155420, and [`DEPLOYMENTS.md`](DEPLOYMENTS.md) carries the addresses and the four things the run established on the chain itself: the root was computed on chain by the tree and no address wrote it, a session took that root as its snapshot, a valid membership proof was accepted against it, and the same proof with one field element altered was refused. What the run does not do is run a session. There is no message processing, no tally with a proof of its own and no time lock, so the path stops after the entry. Nor does it say anything about a roster of people: the composition on chain holds one leaf built from test data, every role sits on one address, and that address's key is public. It shows that the code runs on a public chain, and it is not a community's installation.

**Three gaps the repository records.** They were not oversights, and the records of them are not untidiness to be cleaned up — least of all once one is closed. Two are closed in code, on 28.11.2026 and 29.11.2026, and their records stay here, because a reader who finds one cannot tell which three were meant.

| Gap | Where it is marked |
|---|---|
| **Closed 28.11.2026** — set equality: the root a vote verifies against is the Merkle root of exactly the commitments registered, and a reader holding the event log rebuilds the tree and arrives at it. It does not follow that one commitment is one person — see the row below | `established 28.11.2026` in the requirements table, `docs/AUTHORITY_CHAIN.md`; `CLAUDE.md` §7 |
| **Closed 29.11.2026** — the verdict recomputation is on the session path: `finalizeSession` hands the reported cells to `HarmonyAgent.computeFinalVerdict` and stores the verdicts it returns, so a submitted conclusion that disagrees with the map changes nothing. It does not follow that the cells are the right ones: an agent can still steer a result by naming different cells, and that is testimony too | `established 29.11.2026` in the requirements table, `docs/AUTHORITY_CHAIN.md`; `CLAUDE.md` §7 |
| `register` proves knowledge of a commitment, not a person. Since 25.11.2026 it verifies a Groth16 proof on chain, so an extra entry costs a proof rather than a call — but one human who generates two secrets holds two provable commitments, and nothing on chain tells those from two made by two people. Resistance to an extra person therefore still rests on the identifier checked at the e-government gateway, in the client — an organisational guarantee, and it is named as one wherever it is claimed. The five places a session needs in order to open do not change this: one person with five secrets fills them alone | `CLAUDE.md` §7 |

**One pair of hands.** What is left is Solidity and Circom work on an architecture that is already written down. The circuits compile, the contracts that exist pass 256 tests, the boundaries are specified, and the registration half of the protocol now runs on a public chain. What is missing is the person, and the issues above say what "done" means for each piece. The request that goes with this repository is no longer "a team is needed". It is "here is the half that runs on a network, and here is the state tree under tests; write the circuit behind it and the tally".

**How these are not closed.** By editing the text instead of the code — deleting a `not established` line, or writing that one commitment is one person because registration now verifies a proof. The gap survives and the warning does not (`CLAUDE.md` §7). The verdict stood here as the example until 29.11.2026, when it was closed in the code instead.

## Supplementary Data

- [BeTrueCore_EthicalPriorityMap_736.xlsx](https://github.com/Dede-Qorqud/BeTrueCore/blob/main/BeTrueCore_EthicalPriorityMap_736.xlsx) — 736-point ethical priority map: 23 Asilomar Principles × 32 TDSH parameters with CRITICAL / HIGH / MEDIUM / SUPERPOSITION weights

### Ethical Priority Map: Supplementary Data

| Priority | Analyst | Strategist | Sentinel | TOTAL |
|---|---|---|---|---|
| CRITICAL | 32 | 49 | 88 | 169 |
| HIGH | 124 | 135 | 256 | 515 |
| MEDIUM | 23 | 0 | 24 | 47 |
| SUPERPOSITION | 5 | 0 | 0 | 5 |
| **TOTAL** | **184** | **184** | **368** | **736** |

| Priority | Weight | Cell Count | % of Matrix |
|---|---|---|---|
| CRITICAL | 3 | 169 | 23.0% |
| HIGH | 2 | 515 | 70.0% |
| MEDIUM | 1 | 47 | 6.4% |
| SUPERPOSITION | 0 | 5 | 0.7% |
| **TOTAL** | — | **736** | **100%** |

## Developer Package v0.3

Smart contract suite for BeTrueCore implementation:

| File | Description |
|------|-------------|
| [PROJECT NARRATIVE.pdf](docs/PROJECT%20NARRATIVE.pdf) | Why the problem exists independently of BeTrueCore. From diagnosis to necessity. |
| [ARCHITECTURE_FOUNDATION.md](docs/ARCHITECTURE_FOUNDATION.md) | Architectural foundation — myth, cryptography, six-layer patterns |
| [AAA_document_EN.md](AAA_document_EN.md) | Applied Analogies in Architecture — analogy methodology |
| [IBeTrueCore.sol](src/IBeTrueCore.sol) | Core interface — enums, structs, events, functions |
| [BeTrueCoreCore.sol](src/BeTrueCoreCore.sol) | Main implementation — anti-collusion protocol, VWU, session lifecycle |
| [EthicalMatrix.sol](src/EthicalMatrix.sol) | 736-point ethical priority map — getCellWeight(), computeVerdict() |
| [HarmonyAgent.sol](src/HarmonyAgent.sol) | Ematch aggregation — computeFinalVerdict() |
| [VWUEngine.sol](src/VWUEngine.sol) | VWU computation — non-linear growth + rational filter |
| [IBeTrueCoreAntiCollusion.sol](src/IBeTrueCoreAntiCollusion.sol) | Anti-collusion interface — poll lifecycle, message publication, session-bound nullifiers |
| [Poll.sol](src/Poll.sol) | Poll contract — encrypted message publication and finalisation within a session |
| [MessageProcessor.sol](src/MessageProcessor.sol) | Session state tree, built from the composition snapshot — the transition circuit is not written |
| [MAPPING_MODEL.md](docs/MAPPING_MODEL.md) | Evidential layer boundary — L0–L5 data flow |
| [MACI_ENGINEER_PACKAGE.md](docs/MACI_ENGINEER_PACKAGE.md) | Anti-collusion protocol integration guide |
| [test/](test) | Foundry test suite, twelve test files — run: forge test |
| [circuits/NINCommitment.circom](circuits/NINCommitment.circom) | ZK registration: NIN → commitment (draft v0.1) |
| [circuits/NINIdentityProof.circom](circuits/NINIdentityProof.circom) | ZK voting: Merkle membership + nullifier (draft v0.1) |
| [circuits/NINExitProof.circom](circuits/NINExitProof.circom) | ZK exit: knowledge of the leaf, bound to one address, core and chain (v0.1, not reviewed) |
| [circuits/NINBallotProof.circom](circuits/NINBallotProof.circom) | ZK ballot: knowledge of the secret behind an entry, bound to one ballot (v0.1, not reviewed) |
| [contracts/NINNullifierRegistry.sol](contracts/NINNullifierRegistry.sol) | On-chain: ZK proof verification + nullifier registry |
| [contracts/CompositionTree.sol](contracts/CompositionTree.sol) | The community's composition — a Poseidon Merkle tree the chain builds from the core's own queue |
| [contracts/Verifier.sol](contracts/Verifier.sol) | Groth16 verifier of the voting circuit, generated by snarkjs |
| [contracts/RegistrationVerifier.sol](contracts/RegistrationVerifier.sol) | Groth16 verifier of the registration circuit, generated by snarkjs |
| [contracts/ExitProofVerifier.sol](contracts/ExitProofVerifier.sol) | Groth16 verifier of the exit circuit, generated by snarkjs — for tests, until somebody other than its author has read the circuit |
| [contracts/BallotProofVerifier.sol](contracts/BallotProofVerifier.sol) | Groth16 verifier of the ballot circuit, generated by snarkjs — for tests, until somebody other than its author has read the circuit |
| [contracts/ExitRight.sol](contracts/ExitRight.sol) | What a proof of the right to leave is held against: the leaf, the caller, the core and the chain |
| [docs/L5_MANAGED_AGENTS.md](docs/L5_MANAGED_AGENTS.md) | L5 AI agent layer — nine-agent architecture, Claude Managed Agents implementation spec |
| [docs/AUTHORITY_CHAIN.md](docs/AUTHORITY_CHAIN.md) | BeTrueCore positioning in agentic AI authority chain (M-Trust / eIDAS / NIST) |

Project stage: TRL 2 → TRL 3 · ZK Identity Layer: draft v0.1 · Authority Chain: specified · L5 Agent Layer: specified

## Build and Test

```bash
git clone https://github.com/Dede-Qorqud/BeTrueCore.git
cd BeTrueCore
forge install foundry-rs/forge-std
forge test
```

`forge-std` is not vendored in this repository — install it once, as above,
before the first run. Without it the build stops at the first import of
`test/BeTrueCore.t.sol`.

Contracts under `contracts/` sit outside `src/` and build under their own
profile: `FOUNDRY_PROFILE=contracts forge build`. The ZK circuits are compiled
separately — see [circuits/COMPILE.md](circuits/COMPILE.md).


## For Developers — Navigation Guide

If you are evaluating BeTrueCore for technical contribution,
start here:

**Understand the architecture**
→ [ARCHITECTURE_FOUNDATION.md](docs/ARCHITECTURE_FOUNDATION.md) — Six layers, design principles, constitutional constraints
→ [AUTHORITY_CHAIN.md](docs/AUTHORITY_CHAIN.md) — BeTrueCore in agentic AI authority chain discourse (M-Trust / eIDAS / NIST)

**Read the integration guides**
→ [MACI_ENGINEER_PACKAGE.md](docs/MACI_ENGINEER_PACKAGE.md) — Anti-collusion protocol integration guide
→ [MAPPING_MODEL.md](docs/MAPPING_MODEL.md) — L0–L5 data flow and evidential layer boundary

**See what is already written**
→ `circuits/` — ZK identity circuits (NINCommitment, NINIdentityProof, NINExitProof, NINBallotProof) v0.1
→ `src/` — Smart contracts (anti-collusion interface, Poll, MessageProcessor, Core, VWUEngine, EthicalMatrix, HarmonyAgent) · VWUEngine v0.8, the rest draft
→ `contracts/` — What the core checks proofs and composition with (CompositionTree, NINNullifierRegistry, ExitRight, four Groth16 verifiers)

**Understand the AI observation layer**
→ [L5_MANAGED_AGENTS.md](docs/L5_MANAGED_AGENTS.md) — Nine-agent architecture, read-only enforcement, production implementation

**What is needed next (Phase 2)**
- Lit Protocol time-lock integration (L3)
- Celestia DA layer (L4)
- Web3Auth MPC integration (L0)
- L5 read-only gateway to Celestia DA (the behavioural-channel model once listed here is withdrawn — see the L0 → L1 boundary in [MAPPING_MODEL.md](docs/MAPPING_MODEL.md))

Minimum team: 1 Solidity+Circom dev · 1 TypeScript fullstack · 1 Python/ML engineer

## Vote Weight Unit (VWU)

The system rests on a 3×6×9 model of the participant: three focal vectors of
intellect set the direction of judgement, six phase statuses record the level
reached, and nine spectral badges mark the intersection of the two — forming
the VWU profile.

VWU measures the activity and the usefulness of judgement — not token ownership.

Proprietary formula. Protected by timestamp.
**Formula specification: confidential (NDA required).**

---

## Academic Publications (Zenodo)

Fifteen papers are published; five are listed here. The full list is on ORCID, [0009-0004-4841-594X](https://orcid.org/0009-0004-4841-594X)

| Title | DOI |
|---|---|
| The Shadow of Institutions: A Triadic Model of Social Evolution in the Age of AI and DAOs | [10.5281/zenodo.25484297](https://doi.org/10.5281/zenodo.25484297) |
| Communities Without Legal Personality: Emergence, Structure, Multiplication | [10.5281/zenodo.24497600](https://doi.org/10.5281/zenodo.24497600) |
| What Leaves No Trace: Completeness of the Participant Set in Collective Decision-Making | [10.5281/zenodo.23924763](https://doi.org/10.5281/zenodo.23924763) |
| Threshold and Witness: From a Model of Collective Behavior to an Architecture of Collective Judgment | [10.5281/zenodo.22537058](https://doi.org/10.5281/zenodo.22537058) |
| From Coordination Collapse to Collective Wisdom: Extending the VWU Model | [10.5281/zenodo.22179301](https://doi.org/10.5281/zenodo.22179301) |

> Each paper carries the colophon of the source document:
> *«BeTrueCore» Modular System. Methodological Base: «Web3 Intuitive Symmetry Methodology» v1.2*
> *— timestamped via OpenTimestamps (SHA-256).*

## Core Principles

- **Wabi-sabi** — imperfection as creative resource
- **"Secret citizen, transparent decision"** — core privacy paradigm
- **Kintsugi** — errors as golden seams of evolution
- **"Existence itself is the signature"** — raw state identity never leaves device
- **"My identity is my fortress"** — state identity as signature
- **"AI as notary, not judge"** — ZK-proof, not AI decision
- **"The mirror reflects. The notary bears witness. The matrix measures."** — constitutional formula of BeTrueCore

---

## Author

Independent researcher.

Master Document and Technical Specification: available under NDA.
VWU formula: protected by Zenodo DOI timestamp + SHA-256 (OpenTimestamps).

---

## License

| What | License |
|---|---|
| Contracts and tests, `src/`, `contracts/`, `test/` | MIT, see [LICENSE](LICENSE), except the five generated files below |
| `contracts/Verifier.sol`, `contracts/RegistrationVerifier.sol`, `contracts/ExitProofVerifier.sol`, `contracts/BallotProofVerifier.sol` | GPL-3.0, generated by snarkjs |
| `test/PoseidonT3Bytecode.sol` | GPL-3.0, generated by circomlibjs |
| Circuits, `circuits/` | GPL-3.0, see [circuits/LICENSE](circuits/LICENSE) |
| [Ethical Priority Map](BeTrueCore_EthicalPriorityMap_736.xlsx), the full table of 736 cells | CC BY-NC 4.0. The [preprint](https://doi.org/10.5281/zenodo.21225420) that describes it is CC BY 4.0 |
| All other documents, including the [Whitepaper](WHITEPAPER.md), the [AAA Document](AAA_document_EN.md) and `docs/` | CC BY-NC 4.0 |

---

## Contact & Discussion
- **ethresear.ch:** [Dede-Qorqud](https://ethresear.ch/u/Dede-Qorqud)
- **ORCID:** [0009-0004-4841-594X](https://orcid.org/0009-0004-4841-594X)
- **Paragraph:** [BeTrueCore](https://paragraph.com/@betruecore)

---

*"Aut viam inveniam, aut faciam."*
*Either I shall find a way, or I shall make one.*
