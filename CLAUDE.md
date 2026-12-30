# CLAUDE.md

Working notes for anyone — human or AI agent — editing this repository.

This file is public. Nothing from the master document belongs here.

---

## 1. What this repository is

BeTrueCore is a cryptographic protocol for collective decision-making in which
the participant is not named and the decision is verifiable. Six layers:

| Layer | What it does | State |
|---|---|---|
| L0 — Identity | NIN-code + MPC; the identifier never leaves the device | circuits drafted, MPC not integrated |
| L1 — Proofs | zk-SNARKs, Circom/Groth16, anti-collusion pattern | circuits v0.1 compiled; the voting and registration verifiers deployed to OP Sepolia 8.12.2026; the exit circuit and its verifier written 24.12.2026, not reviewed and not deployed |
| L2 — Execution | Optimism; session lifecycle and VWU accounting | contracts written and deployed to OP Sepolia 8.12.2026, demonstration only |
| L3 — Lock | Lit Protocol time-lock | not integrated |
| L4 — Archive | Celestia DA | not integrated |
| L5 — AI Agents | Analyst ×3, Strategist ×3, Sentinel ×3 — read-only | specified, not implemented |

Stage: TRL 2 → TRL 3. The contracts compile, the test suite passes, and ten of
them are on OP Sepolia as of 8 December 2026. That installation demonstrates
that the code runs on a public chain and is not a community's: one leaf built
from test data, every role on one address, and that address's key public. The
addresses and the four checks made on the chain are in `DEPLOYMENTS.md`. Of the
three gaps named in section 7, two closed in code, on 28 and 29 November 2026,
and one stands open. None of the three closes by being deployed.

What is here:

```
src/              IBeTrueCore, IBeTrueCoreAntiCollusion, BeTrueCoreCore,
                  Poll, MessageProcessor, EthicalMatrix, HarmonyAgent,
                  VWUEngine
contracts/        NINNullifierRegistry, Verifier, RegistrationVerifier,
                  ExitProofVerifier, BallotProofVerifier, CompositionTree,
                  ExitRight (outside src/ — separate build profile)
circuits/         NINCommitment.circom, NINIdentityProof.circom,
                  NINExitProof.circom, NINBallotProof.circom,
                  lib/BinaryMerkleTree.circom, COMPILE.md, README.md
test/             BeTrueCore.t.sol — 37 tests of mechanics
                  Assertions.t.sol — 36 tests of architectural promises
                  CompositionTree.t.sol — 21 tests of the tree itself, against
                  a real Poseidon
                  MessageProcessor.t.sol — 34 tests of the session state tree,
                  against a real Poseidon
                  ParticipantExit.t.sol — 32 tests of the way out
                  ExitRight.t.sol — 12 tests of what an exit proof is held
                  against, with a stand-in for the verifier
                  ExitProof.t.sol — 9 tests of a real exit proof, all the way
                  through the core
                  BallotProof.t.sol — 17 tests of whose ballot it is, with
                  real proofs
                  RegistrationProof.t.sol — 11 tests of the registration proof
                  VerifierRegistry.t.sol — 9 tests of the voting verifier
                  ThreeDilemmas.t.sol — 14 tests of a session of three
                  dilemmas and of the one ballot that answers them
                  DilemmaText.t.sol — 13 tests of the text behind a
                  fingerprint, of the poll that asks the session's own
                  questions, and of what a cell's record says about itself
                  CommunityCreation.t.sol — 11 tests of the five places a
                  session needs and of the community's fingerprint
                  RegistrationFixtures.sol — two real proofs, no tests of its own
                  CommunityFixtures.sol — a name and made-up members to fill
                  the five places with, no tests
                  DilemmaTexts.sol — the texts sessions are opened with, no tests
                  CompositionTreeStub.sol — a stand-in for the tree, no tests
                  BallotVerifierStub.sol — a stand-in for the ballot verifier,
                  no tests
                  PoseidonT3Bytecode.sol — circomlib's Poseidon, no tests
docs/             ARCHITECTURE_FOUNDATION, AUTHORITY_CHAIN, MAPPING_MODEL,
                  MACI_ENGINEER_PACKAGE, L5_MANAGED_AGENTS
```

---

## 2. Build and test

```bash
forge test            # src/ + test/ — 256 tests, all passing
forge build           # src/ + test/, compiled but not run
FOUNDRY_PROFILE=contracts forge build    # contracts/ — separate profile
```

`contracts/` is a source root only under its own profile in `foundry.toml`.
It is still reached by relative imports, and every test file imports from it,
so `forge test` compiles those contracts as dependencies of the suite. The
consequence: a file in `contracts/` that no test imports is not compiled by
`forge test` at all, and can be broken while the Assertions check passes.
The same rule is in `foundry.toml`.

Toolchain, fixed in `foundry.toml`: Solidity 0.8.24, EVM `shanghai`, optimizer
on at 200 runs. Every contract declares `pragma solidity ^0.8.24`.

**Before the first run.** The test suite imports `forge-std/Test.sol`, and
`forge-std` is not vendored here. Install it once in the clone:

```bash
forge install foundry-rs/forge-std
```

Without it the build stops at line 4 of `test/BeTrueCore.t.sol`. The version is
therefore not pinned by this repository; if a future `forge-std` breaks the
build, pin it here as a submodule.

Two `lib/` directories exist and they serve different toolchains. `lib/` at the
root is Foundry's, declared by `libs = ["lib"]` in `foundry.toml`, and holds
`forge-std`. `circuits/lib/` is circom's and holds `BinaryMerkleTree.circom`,
which `NINIdentityProof.circom` includes by the relative path
`./lib/BinaryMerkleTree.circom`. Neither toolchain sees the other's directory.

Circuits are compiled separately — see `circuits/COMPILE.md`. They need
`circomlib`, `circomlibjs` and `snarkjs` from npm. No JavaScript deployment
framework is used anywhere: deployment is `forge create` and `cast send`.

---

## 3. Boundaries a code change must not cross

These are not style preferences. Each one is load-bearing, and a change that
breaks one changes what the protocol claims.

**The verdict is not the AI's.** The decision is made of votes. An agent
observes and reports; its report is testimony the chain checks against the map.
The `Decides` column in every agent table reads `NEVER`, and that is
architectural, not a policy statement.

**L5 reads L4 and nothing else.** One read-only gateway over the archive. No
agent reaches another layer directly, and no agent holds a write path to any
layer. Giving an agent a second source, or any write endpoint, is out of scope
for a patch — it is a change of architecture. Two things stand beside this and
do not widen it. The texts of the dilemmas reach the agents before the result is
published, as `docs/MAPPING_MODEL.md` says. And the Formatter reads no layer at
all: it works on the participant's device, on a draft that does not leave it.

**The gateway answers from events, never from the arguments of a call.** The
arguments of `applySessionParticipation` name one commitment and one number per
person. Events that name a label are left out too. This is organisational, the
chain cannot check it, and no text may present it as proven.

**An agent shows, does not get in the way, and does not decide.** The Analysts
are the Notary, the Strategists the Mirror, the Sentinels the Matrix. A mark
stops nothing. No agent explains a colour or draws a conclusion for the
community, and none reads the conduct of one participant: contradictory choices
belong to the rational filter. The nine functions are in
`docs/L5_MANAGED_AGENTS.md`.

**No biometrics, anywhere.** Identity is proven by the national identifier
through a commitment computed on the device. The word does not belong in this
codebase, including in comments and examples.

**The weight floor is non-burnable.** `VWU_BASE` is the floor and
`VWUEngine._apply` enforces it. Nothing other than a negative session
contribution lowers a rating — see the rational filter below. Absence never
lowers one: it freezes.

**Silence is a recorded state.** Never an abstention, never missing data, never
a third button. It carries a count and a weight sum of its own in every result.

**The traffic light is applied separately to Option A and to Option B** — one
and the same map, one and the same thresholds, a colour of its own for each
side. Silence receives no colour, and the weight behind it is added to neither
side.

**The Harmony Agent is not given the counts.** It reads the text of the dilemma
and of each option that someone chose. How many chose Option A, chose Option B
or stayed silent has no bearing on a colour and is shown on the Panorama. The
chain cannot check this, so no text may present it as proven.

**One session, three dilemmas, one ballot.** A session holds three dilemmas over
one roster and is credited once. A participant's message answers all three,
silence included, and a later one replaces it whole. Nothing outside the
ciphertext may say which dilemma a message was sent for: that would show which
one was passed over. A participant has at most twenty actions in a session over
all seven steps; `Poll` sees the ballots alone and refuses a poll allowing more.

**A result does not stand without its questions.** A dilemma is hashed one way,
by `dilemmaFingerprint` in `src/IBeTrueCore.sol`, over the question, both
options and a random line. `finalizeSession` takes the three texts, refuses the
result if one does not match (`"Text does not match"`) and publishes them. No
text goes into any event or argument before that call: while a session runs a
stranger sees fingerprints alone. `openPoll` refuses dilemmas that are not the
session's and gives the poll the session's number and its closing time: there is
one set of hours, and it is the session's.

**A cell's record names its side and its source.** `CellTriggered` says Option A
or Option B, which version of the map was in force, and that the score is agent
testimony. The type has no value for silence, and none is to be added.

**The Panorama accounts for the whole roster.** One head for the session, and
for each dilemma three rows — Option A, Option B, silence — whose sum is that
head, by people and by weight alike. The coordinator submits the two sides;
`finalizeSession` counts silence itself, as the roster less the two, and
refuses sides that hold more than the roster (`"Sides exceed the roster"`,
`"Weights exceed the roster"`). `applySessionParticipation` refuses a list that does not cover it
(`"List does not cover the roster"`). It also refuses a session it has
already credited (`"Already credited"`), because the same roster applied
twice would move every balance in it again. All these checks are tested; do
not relax any of them to make a fixture pass.

**Five places before a session, and no other limit.** `openSession` refuses
while the composition tree holds fewer than `COMMUNITY_THRESHOLD` places
(`"Fewer than five places"`), at every opening. The number is one for all
communities: do not turn it into an argument or give it a setter. It is a
threshold of the community's existence. It is not a quorum, and the protocol
sets no threshold of participation. It is not a limit on size, and none is to be
added. No text may say that five places are five people.

**A community has one fingerprint, for good.** One deployment of
`BeTrueCoreCore` is one community. The name, the kind and the country go into
the constructor, and `communityText` in `src/IBeTrueCore.sol` is the only place
that says how the five lines are made up. A name is a label and is not checked
for being taken: the address in the text tells communities of one name apart.

**Roles change hands in two steps.** The holder nominates, the nominee accepts.
`BeTrueCoreCore`, `Poll`, `EthicalMatrix`, `HarmonyAgent`, `VWUEngine` and
`NINNullifierRegistry` all follow this shape. A one-step setter would hand the
role to a mistyped address with no way back.

**The coordinator decides when, never who.** `commitRegistrationsToTree`
takes no list of commitments: the leaves come from the core's own queue, from
the front, in registration order, and `max_items` bounds a batch without
choosing its members. A parameter naming which entries go in would hand the
role the composition of the community — the one power this architecture says
it does not hold. The restriction to the coordinator is there for the entrant
and not for authority: open to everyone, the queue would be emptied after every
single registration and each batch would show one person entering alone. For
whoever leaves, the when has an end: `openSession` refuses while an exit is
waiting (`"An exit is waiting"`). Do not extend that to entries. Anybody can
register, so a stranger could then stop the community by registering.

**A new public value is recorded when it is added.** No public field, event or
getter goes in without a line in `CHANGELOG_VALUES.md` saying what it discloses
beside what is already published. Write it at the moment of adding, while the
answer is still obvious. Read a figure against its neighbours, never alone: two
counts under one session id subtract, and an exact weight sum over a known
roster narrows to its parts. Every figure now published was added for a good
reason; what their sum yields was asked only at the audit.

---

## 4. Vocabulary

`[PROTECTED]` marks a declaration whose name and type are public while the
operative value lives in the master document. The marker goes on the line it
applies to, because a number without one reads as operative. Do not call such a
place a stub, a placeholder, or a dummy — it is not unfinished, it is closed.

**Rational filter** is a rule, not a device and not data filtering: a negative
session contribution recorded against a participant who makes mutually
exclusive or purely chaotic choices within one goal and one time limit. It is
the only mechanism that lowers a rating. The name is fixed in the event
`RationalFilterApplied`, in `filterTotal`, in the test
`test_VWU_RationalFilterIsCounted`, in `README.md` and in `WHITEPAPER.md` —
renaming it means renaming all of them, and after deployment the event name
cannot be changed at all.

Other terms that are fixed and not to be paraphrased in code or docs:
*secret citizen — transparent decision*; *AI acts as notary, not judge*;
*the mirror reflects, the notary bears witness, the matrix measures*.

---

## 5. What is protected

The VWU formula and everything that enters it are held in the BeTrueCore master
document, timestamped with OpenTimestamps (SHA-256), available under NDA.

Public: the composition — Activity 40% + Utility 60% — and the non-burnable
base. The contract receives a computed signed contribution and bounds it; it
does not see what that contribution was computed from, and the inputs are
deliberately kept out of call arguments, which are public.

Do not reconstruct, approximate or illustrate the protected part in code,
comments, tests or documentation, and do not add a worked example that would
let it be inferred.

---

## 6. Numbers that must agree in several places

The 736-point map is 23 Asilomar principles × 32 TDSH parameters.

| Band | Agent | Cells |
|---|---|---|
| T01–T08 | Analyst | 184 |
| T09–T16 | Strategist | 184 |
| T17–T32 | Sentinel | 368 |

A canonical cell of an agent lies inside that agent's own band. The nine cells
used by the test fixture are `A06×T02`, `A12×T04`, `A10×T08` (Analyst),
`A17×T16`, `A16×T14`, `A14×T09` (Strategist), `A18×T29`, `A19×T26`, `A11×T30`
(Sentinel), and all nine are CRITICAL in the map.

Priorities and weights: CRITICAL 3 (169 cells), HIGH 2 (515), MEDIUM 1 (47),
SUPERPOSITION 0 (5).

Verdict thresholds live in `EthicalMatrix.computeVerdict` and nowhere else:
below 40 RED, 40–69 YELLOW, 70 and above GREEN. When no cell was measurable the
result is UNDETERMINED — reported by `HarmonyAgent`, never defaulted to GREEN. A
CRITICAL cell whose own score falls in the RED band forces that side's verdict
to RED whatever the weighted mean says; the mean is still reported.

**The status thresholds are held once.** All six are declared in `VWUEngine.sol`
and nowhere else. This section used to record them as a number held twice,
because `BeTrueCoreCore.sol` declared its own set under the same names and ran a
`_computeStatus` of its own over them, with nothing comparing the two. That copy
fed one private field that no function read, so on 22 December 2026 the field
and the copy went together rather than being wired to the engine. A class of its
own in the forbidden-words check keeps those six names out of the core, because
a threshold comes back under its own name or not at all.

Rule for all of the above: a number that appears in the code, in the test suite
and in a document changes in all three at once, in the same commit. Two places
holding one threshold is how they drift apart.

---

## 7. What is deliberately open

Three gaps are recorded in this repository. They were not oversights, and the
records of them are not untidiness to be cleaned up — least of all once one
is closed. Two closed in code, on 28 and 29 November 2026, and their records
stay where they were, saying what closed and what did not; a reader who finds
only the open ones cannot tell which of the three they are looking at.

1. **Set equality, where the vote checks it — CLOSED 28 November 2026.** The
   record stays, because what is closed has to be named as precisely as what
   is open, and because the two things it does NOT establish are still read
   out of it by mistake.

   What holds now. The root a session verifies membership proofs against is
   the Merkle root of exactly the commitments registered, in the order they
   were registered. `BeTrueCoreCore` appends every registration to a queue
   that nothing else writes to; `commitRegistrationsToTree` hands leaves to
   `contracts/CompositionTree.sol` from the front of that queue, in order,
   and is the only caller of `insertBatch`; the tree computes the root
   itself; `removeLeaf` is reachable from the exit path alone, where a leaf
   that `requestExit` queued is zeroed and the right to leave is checked
   through `contracts/ExitRight.sol`, whose circuit and verifier are written
   and which nobody but their author has read; `openSession` takes
   the root as the session's own snapshot; and
   `contracts/NINNullifierRegistry.sol` holds no root of its own and reads
   that snapshot. `updateMerkleRoot` is gone, and with it the one address
   that could decide what the set was.

   And it is checkable by a stranger from published records alone, which is
   the part that took two further commits. Every batch is announced with its
   leaves, every root transition with its root, and every session with the
   root it opened with. A reader holding the event log and nothing else —
   no archive node, no calldata, no view call — rebuilds the tree and
   arrives at the root, or fails to.
   `test_the_log_carries_the_batch_and_a_reader_rebuilds_the_root` is that
   reader.

   **What this does NOT establish, and what is still open because of it.**
   That the people in the composition are the people entitled to be there:
   one person generating two secrets holds two provable commitments, which
   is gap 3 below. And that an entry to a session is sound: with a single
   contributor to the Phase 2 ceremony, a membership proof can be forged for
   a leaf that is not in the tree, and a flawless root does not help against
   that. Of the three doors into the roster named in `circuits/COMPILE.md`,
   this closes the second. The first — the ceremony — is now the binding one.

   Still open, and not this: the same guarantee **without publishing the
   number of leaves**. The count is public, in the event and in `size()`.
   That is the second half of the item recorded in the Дорожная карта, and
   it is not ordinary engineering.
   
3. **The verdict recomputation, where finalization uses it — CLOSED
   29 November 2026.** The record stays, because the limit it leaves standing
   is read as closed along with it by mistake.

   What holds now. `finalizeSession` in `BeTrueCoreCore.sol` hands the cells
   the agent reported to `HarmonyAgent.computeFinalVerdict` and stores the
   verdicts it returns, so a conclusion submitted beside them decides nothing
   and a coordinator can no longer finalize a verdict of its own choosing.
   That function is `onlyCoordinator` and the core holds the role, so there is
   no second way to record a binding verdict. The agent's conclusion is kept
   beside the computed one by `AgentConclusionRecorded`, with a flag where the
   two disagree.

   Still open, and not this: the chain checks that the map's rule was applied
   to the cells it was given, never that those cells are the right ones. A
   steered agent can still move a result by naming different cells. The cells
   are testimony for the same reason the conclusion is, and that limit belongs
   to the reading of a dilemma, not to the finalization path.

4. **`register` proves knowledge of a commitment, not a person.** Closed in
   part on 25 November 2026, and the part that is closed is named precisely, so
   that the rest is not read as closed with it. What was open: the function was
   external and unguarded, the proof argument was accepted and never read, and
   the number of calls was bounded by nothing. What holds now: a proof of
   `NINCommitment` is verified on chain against the commitment being
   registered, before the registry is touched, so an extra entry costs a proof.
   No ceiling on the roster stands behind it and none is to be added: a limit
   on the size of a community would turn size from a reading into a norm, and
   what keeps an extra entry from being worth making is the rule by which
   weight arises — everyone enters at the same non-burnable floor score. What
   stays open, and what no version of this function could close: one person who
   generates two secrets holds two provable commitments, and nothing here tells
   two commitments made by one person from two made by two people. Resistance to
   an extra person therefore still rests on the identifier checked at the
   e-government gateway, in the client — an organisational guarantee, and it is
   named as one wherever it is claimed. Binding the leaf to the gateway's
   confirmation is not the missing step but the step the architecture refuses:
   the party issuing numbers would then link a person to a record.

**How not to close them.** The failure mode here is editing the text rather than
the code: deleting `not established`, or writing that one commitment is one
person because registration now verifies a proof. The gap survives and the
warning does not, and the next reader no longer knows where to look. Close these
in code, or leave the wording as it stands. The verdict stood here as the second
example until 29.11.2026, when it was closed in the code instead.

---

## 8. Where things are written down

| Question | File |
|---|---|
| What the protocol claims, and what it does not | `WHITEPAPER.md` |
| What a role can reach; the requirements table | `docs/AUTHORITY_CHAIN.md` |
| L0–L5 data flow, the evidential boundary | `docs/MAPPING_MODEL.md` |
| The nine agents, read-only enforcement | `docs/L5_MANAGED_AGENTS.md` |
| Anti-collusion integration | `docs/MACI_ENGINEER_PACKAGE.md` |
| Compiling and deploying the circuits | `circuits/COMPILE.md` |
| What is deployed, where, and what the deployment does not show | `DEPLOYMENTS.md` |

---

*THE MIRROR REFLECTS • THE NOTARY BEARS WITNESS • THE MATRIX MEASURES*
