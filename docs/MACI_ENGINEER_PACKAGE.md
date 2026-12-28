# BeTrueCore Anti-Collusion Engineer Package
## Circom/Groth16 Anti-Collusion Protocol — Integration Guide

**Version:** 0.3  

**Repository:** github.com/Dede-Qorqud/BeTrueCore  
**Proving system and toolchain:** Groth16 over BN254, circuits in Circom (MACI anti-collusion pattern)

> *Note: The MACI repository (appliedzkp/maci) was archived August 19, 2026. BeTrueCore builds independently on the Groth16 proving system and the Circom toolchain, implementing the MACI anti-collusion pattern, and depends on no MACI release or version.*

---

## Overview

This package describes how BeTrueCore implements the MACI anti-collusion pattern on the Groth16 proving system as the foundation for collusion-resistant collective decision-making. The protocol provides key rotation, ZK correctness proofs, and receipt-freeness inside the protocol perimeter — bounded as stated below.

**Core property:** A participant can change their binary choice up to the per-participant message limit, until the time lock. Only the final choice counts. No intermediate choice can serve as evidence of how the participant chose — because all are equally plausible.

**The bound on that property, stated here and not further down.** It holds for a participant who holds their own key. It does not hold against someone watching the participant at the moment of choosing, and it does not hold against someone who holds the message key: that person sends the last message himself, and key rotation serves him exactly as it would serve the participant. Neither premise is closed by any scheme in this package. The election literature closes the second with a fake key indistinguishable from a real one (Juels, Catalano and Jakobsson); no such primitive is built here. The full statement is in `docs/AUTHORITY_CHAIN.md`, §12, and in `WHITEPAPER.md`, 5.7.

---

## Architecture Integration

```
BeTrueCore L1 Layer
├── Anti-Collusion Protocol (Circom/Groth16)
│   ├── MessageProcessor.sol    — the session state tree, built by the chain, and
│                                 the verified transition over it [HALF WRITTEN:
│                                 the build of the state tree and the refusal to
│                                 move without a proof are under 34 tests as of
│                                 22.12.2026; the transition verifier and the
│                                 circuit behind it are not written]
│   ├── Poll.sol                — manages active session (three dilemmas + time window) [written]
│   ├── Tally.sol               — aggregates final results with ZK proof [NOT WRITTEN]
│   ├── Verifier.sol            — verifies the voting circuit's proofs on-chain, 3 public signals [written 25.11.2026]
│   ├── RegistrationVerifier.sol — verifies the registration circuit's proofs on-chain, 1 public signal [written 25.11.2026]
│   ├── ExitProofVerifier.sol   — verifies the exit circuit's proofs on-chain, 4 public signals
│                                 [written 24.12.2026; the circuit is not reviewed]
│   ├── BallotProofVerifier.sol — verifies the ballot circuit's proofs on-chain, 4 public signals
│                                 [written 26.12.2026; the circuit is not reviewed]
│   └── ExitRight.sol           — what a proof of the right to leave is held against,
│                                 stands between the core and ExitProofVerifier.sol [written]
├── Lit Protocol MPC            — threshold key management for coordinator [Phase 2]
├── ZK Nullifier Registry       — one entry per secret per session, and the only list
│                                 of spent labels
│                                 (contracts/NINNullifierRegistry.sol) [written]
└── CompositionTree.sol         — the community's composition, built on-chain from
                                  the core's queue; a session snapshots its root
                                  [written 27.11.2026]
```

---

## Session Lifecycle

### Phase 1: Session Open

```solidity
// BeTrueCoreCore.sol calls:
uint256 session_id = openSession(dilemma_hashes, duration_seconds); // three hashes

// Refused while the composition tree holds fewer than five places, at every
// opening and not only at the first. A community that falls below five waits
// until somebody joins. Entries and exits are written all the same.

// Each hash is dilemmaFingerprint of the text, src/IBeTrueCore.sol: SHA-256 over
// four lines, the question, Option A, Option B and a random line. Check the form
// here: the chain cannot, and a session whose text is wrong or lost never ends.

// Then the poll of that session. The order cannot be reversed:
uint256 poll_id = openPoll(config); // poll_id == session_id
// Poll.sol asks the core which session is open, takes its number, and refuses
// dilemmas that are not the session's three in the session's order. It closes
// when the session closes: openPoll takes no times of its own. Call it straight
// after openSession, because ballots are accepted only from then on.
```

### Phase 2: Choice Submission (during time window)

```
Participant → Poll.joinPoll(poll_id, nullifier, entry proof)        once
                ↓
Participant → Poll.publishMessage(poll_id, message, proven ballot)  each ballot
                ↓
         event MessagePublished: ciphertext, ephemeral key, seat_seal
         (choice hidden until coordinator processes)
                ↓ after the time lock
         MessageProcessor
```

**One door.** Decided 26 December 2026. `submitChoice` in the core is gone, and
with it the core's own list of spent labels. It checked nothing, and nobody
compared the two lists, so one person could send a ballot through each.

**What the application does for each ballot.** It counts its own ballots, from
one. It draws a fresh random `seal_blinding` and puts it inside the ciphertext.
It asks `Poll.ballotHash(poll_id, number, message)` and proves the answer with
`circuits/NINBallotProof.circom`. It waits for one ballot to be taken before it
sends the next, because the numbers have to follow. And when `joinPoll` is
refused with `NullifierAlreadyUsed`, it goes on to the ballot: somebody carried
the entry, and the participant is in.

**Key rotation flow:**
```
Ballot 1 (T=0):    Participant submits EncMsg(key_1, [A, silent, silent])
Ballot 2 (T=30):   Participant rotates key: EncMsg(key_2, [B, silent, silent])
Ballot 3 (T=45):   Participant rotates key: EncMsg(key_3, [B, silent, A])
TIME LOCK (T=60):  Only Ballot 3 ([B, silent, A] via key_3) is valid
                   Ballots 1 and 2 are cryptographically invalidated
```

**One ballot, three answers.** Decided 25 December 2026. A session carries three
dilemmas, and a message is a ballot answering all of them: Option A, Option B or
silence for each, in the order of the session's hashes. The last ballot replaces
the one before it whole. Three separate polls were set aside, because an entry
is made in the open and staying out of one poll would show silence on that
dilemma. Three things follow for whoever writes the application and the circuit.
Every ballot has to encrypt to the same length, whatever it answers. The
application keeps the answers already given and repeats them in each new ballot,
or they become silence. And the state transition carries three answers per leaf,
not one.

### Phase 3: Finalization (after time lock)

```
Anti-Collusion Coordinator (Lit Protocol MPC quorum)
        ↓
1. Process all messages (decrypt with coordinator key)
2. Tally final ballots weighted by VWU, for each of the three
   dilemmas: a count and the sum of the weight behind it for
   OPTION_A and for OPTION_B. Do not submit silence. It covers
   those who took part without choosing AND those who did not
   take part at all, so it is the fixed roster less the two
   sides, and the core subtracts it itself. The roster total
   the Panorama shows is one for all three dilemmas.
   Do not pass which side is the majority: the chain must not know it
3. Generate ZK correctness proof (Groth16)
4. Publish result + proof on-chain
        ↓
Harmony Agent (one of the nine L5 agents) reads the text of the dilemma
and of each option that someone chose, for each of the three dilemmas,
determines off-chain which cells of the 736-point map the dilemma touches, applies the map to each side
separately, and reports the cells, their scores and its own conclusion —
one conclusion per side, none for silence. It is not given the
figures of the result: neither the counts nor the sums of weight
        ↓
BeTrueCoreCore.finalizeSession(session_id, tally, reports_a, reports_b, dilemma_texts)
   the three texts come with the result, byte for byte as they were
   hashed. One that does not match refuses the whole call; the rest
   are published as DilemmaPublished.
   two reports per dilemma travel in this call, six in all.
   finalizeSession hands each pair to HarmonyAgent.computeFinalVerdict, which recomputes the verdict from
   the reported cells by the map's own rule, and the verdicts it returns
   are what the session keeps. Both are archived side by side — the
   agent's conclusion and the chain's recomputation — so that any
   divergence stays visible to a reader. The verdict enum begins with
   the value for "no measurement was made"; green is a finding, never
   a default
        ↓
BeTrueCoreCore.applySessionParticipation(...)
   per-participant contribution submitted separately from the tally
        ↓
All events logged to Celestia DA
```

**Read the two middle steps as one.** Since 29.11.2026 the recomputation is a
step the package performs: `finalizeSession` takes the reported cells in its
own arguments, calls `computeFinalVerdict` and stores the verdicts it returns,
so the verdict a session carries is the chain's and the agent's conclusion is
the record beside it. An engineer wiring this is wiring one chain, not two
independent calls — and the coordinator of `HarmonyAgent` has to be the core
itself, or finalization reverts; see the deployment checklist. The requirements
table of `docs/AUTHORITY_CHAIN.md`, §14, carries this as `established
29.11.2026`. What it does not establish is that the cells are the right ones:
the chain applies the map's rule to what it was given, and naming the cells is
the agent's act.

---

## Disclosure Boundary: VWU Calculation

The VWU formula has a defined disclosure boundary: the inputs and the
composition weights are public, the coefficients are not.

**Where the calculation runs.** In the protocol, before the session is applied on-chain. This changed on 10.10.2026 and the change is the point of this section: the contract receives a computed contribution, bounds it against the non-burnable base and the cap, and credits it. It does not receive the values the contribution was computed from, and cannot reconstruct them.

**What crosses the call to VWUEngine:** one signed contribution per commitment — the identity commitment it belongs to, the signed delta, and the session timestamp. Nothing else. Build nothing that passes more: the arguments of a call are visible on the peer-to-peer network before any block holds them and remain in the chain's history, so a per-person record of how someone responded, passed here, would be published after the reveal. Key rotation at L1 protects a choice up to the time lock and no further. See the third-channel note under the L2 → L4 boundary in `docs/MAPPING_MODEL.md`.

struct SessionResult {
    address participant;
    int256  delta;              // the computed contribution, VWU units ×100,
                                // signed: the rational filter yields a negative
    uint256 session_timestamp;
}

Note the name: three different structs in this package are called `SessionResult` — the tally of a session in `IBeTrueCore.sol`, one participant's contribution here, and the poll result at L1. The code tells them apart by their contract; a reader has to be told.

**What the contribution is computed from (public as a list, never as values):** depth of the seven-step cycle (0–7); whether a prompt was submitted; whether that prompt entered the TOP-3 agenda; the support level recorded for each of the three agenda dilemmas. These four are named so that the composition of the measure is open to inspection. Their values appear in no event, no getter, and no call argument.

**VWUEngine returns:** `delta_applied` (int256) — the delta applied to this participant's rating in this session. Accumulated balances are readable by no one on-chain: the personal getters were removed from `VWUEngine.sol`, because the record is keyed by an address derived from the commitment and nobody holds the private key to that address. A participant sees their own colours and points in the application; on-chain personal reading returns later, served by a proof of ownership rather than by the caller's address.

**Composition (public):** Activity 40% + Utility 60%.

**What the coordinator does NOT see:** VWU formula internals, component limits, the support-level scale, memory and adaptation coefficients, the non-linear growth factor.

**What this costs, stated plainly.** With the formula outside the contract, a third party cannot recompute a credit from on-chain data: correctness of a credit rests on the protocol today. A ZK proof of the credit closes this, together with plaintext-free storage of the balance — one item, not two. The guarantee of the counting itself is unaffected: the ZK correctness proof of the tally is independent of this change.

The Harmony Agent traffic-light verdict is not an input to this computation. It is an ethical indication displayed by the Panorama, applied to each side of a dilemma separately — OPTION_A and OPTION_B alike, by one and the same measure — while silence receives no colour at all. It does not affect participant weight.

---

## ZK Circuit Requirements

### Registration Circuit — `circuits/NINCommitment.circom`

Inputs (private):

nin_preimage (NIN encoded as a BN254 field element, client-side)
registration_salt (254-bit random, drawn afresh for each community)
identity_secret (254-bit random, held by the participant, drawn afresh for each community)

One pair per community: the client draws a new salt and a new secret for every community the participant joins, independently of each other and of every other pair, and keeps one pair per membership. The circuit cannot check any of this. It is an organisational guarantee, not a cryptographic one, and is named as organisational wherever it is claimed, as the number check in the client is (preprint [14], §6.3).

Inputs (public):

none

Output (public):

identity_commitment

Constraints:
nin_key = Poseidon(nin_preimage, registration_salt)
identity_commitment = Poseidon(nin_key, identity_secret)

What this circuit does NOT prove — state it this way wherever it is described.
The circuit proves knowledge of three field elements whose two-layer Poseidon
hash is this commitment: a proof of knowledge of a preimage, nothing more. It
does not prove that nin_preimage is a real National Identification Number, that
the number was confirmed by the e-government gateway, or that one citizen holds
one leaf. No signal in this circuit comes from outside the prover's device, so
any three field elements produce a valid proof. Gateway verification exists at
L0 but runs in the client, and nothing cryptographic ties "the gateway confirmed
this number" to "this leaf". Binding it inside the circuit would require an
attestation signed by the gateway as a private input, with the gateway's public
key as a public input — that is unbuilt work, not an existing property.

Also note, and the note is now the opposite of what it said: this proof has a
verifier. `contracts/RegistrationVerifier.sol` was generated on 25.11.2026 and
`register` checks the proof against the commitment being registered before the
registry is touched. The tree root is no longer written by any address — the
chain computes it from the core's own queue — and the leaves are on chain in
the insertion log. What stays unbuilt is the paragraph above: nothing
cryptographic ties the gateway's confirmation to a leaf.


No behavioural input exists. An earlier design verified the participant
biometrically; that channel was withdrawn when the project moved to the
NIN-code, and nothing in the circuits reads behaviour. See the withdrawal note
in `docs/MAPPING_MODEL.md` for the reasons.

### Session Circuit — `circuits/NINIdentityProof.circom`

Inputs (private):

nin_preimage, registration_salt, identity_secret
path_elements[LEVELS], path_indices[LEVELS] (Merkle path)

Inputs (public):

merkle_root (the composition root the session opened with — not the tree's current root)
external_nullifier (session id, supplied by Poll.sol)

Output (public):

nullifier = Poseidon(identity_secret, external_nullifier)

Constraints — five, all enforced simultaneously:
1. nin_key = Poseidon(nin_preimage, registration_salt)
2. identity_commitment = Poseidon(nin_key, identity_secret)
3. identity_commitment is a leaf under merkle_root
4. nullifier = Poseidon(identity_secret, external_nullifier)
5. every path_indices[i] is 0 or 1 — enforced inside lib/BinaryMerkleTree.circom,
   not in this circuit. Without it (3) does not hold: the multiplexers are
   linear in that selector, so a non-binary value would let a prover steer the
   computed root.

The leaf is NOT an input: it is recomputed by (1) and (2), which is why
membership cannot be claimed for the filler values of the tree's empty slots.

Public signal order, as circom lays it out and snarkjs keeps it — outputs
first, then public inputs in the order they are declared. Read off the source
of `circuits/NINIdentityProof.circom`, which declares one output, `nullifier`,
and two public inputs, `merkle_root` then `external_nullifier`: [0] nullifier,
[1] merkle_root, [2] external_nullifier. This no longer rests on the language
rule and the source alone: the circuits were compiled on 24 November 2026, and
the order was checked against `build20/NINIdentityProof.sym` before
`contracts/Verifier.sol` was wired to the registry. Re-check it against the
`.sym` of any rebuild.
Any contract or script that passes them in another order verifies a different
statement and rejects every honest proof.

What this circuit enforces about uniqueness is one entry per SECRET, not one
per citizen: two leaves with two different secrets yield two nullifiers in one
session, and nothing binds a citizen to a single live leaf.


The choice is not an input to this circuit and is not encrypted by it. The
circuit proves membership and derives a session-bound nullifier; encryption of
the choice happens on the participant's device, and `Poll.sol` carries the
ciphertext. Nullifier freshness is checked on-chain, not in the circuit.

### Exit Circuit — the right to leave [WRITTEN 24.12.2026, NOT REVIEWED]

`circuits/NINExitProof.circom`, with `contracts/ExitProofVerifier.sol` exported
from it. `requestExit` in `src/BeTrueCoreCore.sol` hands the leaf, the caller
and the proof to `contracts/ExitRight.sol`, which hands that verifier the proof
and four public signals. This section said what the circuit had to be before it
was written, and it is what a reviewer holds it against. Nobody but its author
has read it. Until somebody else has, the right to leave is not proven.

Inputs (private):

nin_preimage, registration_salt, identity_secret — the same three values, of this community, that the leaf was made from

Output (public):

identity_commitment (the leaf to be zeroed)

Inputs (public), declared in this order:

caller (the address the request is sent from)
core (the address of BeTrueCoreCore the request is sent to)
chain_id

Constraints:
1. nin_key = Poseidon(nin_preimage, registration_salt)
2. identity_commitment = Poseidon(nin_key, identity_secret)
3. caller, core and chain_id each enter a constraint of their own, a square is
   enough. A public input that no constraint touches is one the circuit says
   nothing about. Do not rest this on what the toolchain adds.

Public signal order: [0] identity_commitment, [1] caller, [2] core,
[3] chain_id. `contracts/ExitRight.sol` is written to it and
`test/ExitRight.t.sol` holds it. Check it against the `.sym` of the build
before the verifier is wired.

What it proves: that whoever made the proof knows the three values behind this
leaf, and made it for this address, this core and this chain.

What it does NOT prove, and must not be described as proving: who the person
is, or that they were not leaned on. Whoever holds the three values can leave
by that leaf, as whoever holds a key can use it. Nor that the person still wants
to leave: the proof has no date and cannot be called back, so one made for the
address of somebody who carries the request stays good in that person's hands
until it is used.

What must not be built into it:

- No approval. Nobody grants an exit: not the coordinator, not the gateway,
  not another participant. Entry has no gatekeeper here and neither has the
  way out.
- No reason, no reading of the participant's weight or history, and no charge.
- No nullifier and no other published label. The leaf is already named by the
  request, one exit per commitment is already held by the core, and a label
  that outlives the request would be a new way to recognise a person.
- No intermediate value among the public signals. `nin_key` in particular
  stays private.

What it is not to be replaced with. The registration proof shows knowledge of
the same three values, and it lies open in the calldata of `register`. A check
that accepted it would let any reader of the chain queue another person's
exit. The exit circuit therefore has a key of its own, and a Phase 2 ceremony
of its own on the terms of `circuits/COMPILE.md`: one contributor is enough
for a test network and not for a community.

Done means:

- [x] The circuit compiles under `--inspect` with no CA01 warning, and its constraint count is recorded in `circuits/COMPILE.md` — 24.12.2026, 1,037 constraints
- [x] The commitment it computes equals the one `circuits/NINCommitment.circom` computes from the same three values — 24.12.2026, 227 triples, `circuits/COMPILE.md` Step 2c
- [x] The verifier exported from it stands behind `contracts/ExitRight.sol` in a test, and a real proof queues an exit — `test/ExitProof.t.sol`
- [x] The same proof is refused when any one of the four signals is changed, one test for each — `test/ExitProof.t.sol`
- [x] The registration proof of the same person is refused — `test/ExitProof.t.sol`
- [ ] The circuit is read by somebody who did not write it

### Ballot Circuit — whose ballot this is [WRITTEN 26.12.2026, NOT REVIEWED]

`circuits/NINBallotProof.circom`, with `contracts/BallotProofVerifier.sol`
exported from it. `publishMessage` in `src/Poll.sol` checks a proof of it for
every ballot. Nobody but its author has read it. Until somebody else has, a seat
in a session is not proven to be safe.

What it is for. The proof of entry names no sender, so whoever copies it can
send it first. Until 26 December 2026 that took the seat, because the right to
publish went to the sending address. Now no address is recorded, and a ballot is
taken only from whoever knows the secret behind the label.

Inputs (private):

nin_preimage, registration_salt, identity_secret — as at registration
seal_blinding — random, full width, drawn anew for this ballot

Outputs (public), in this order:

nullifier, seat_seal

Inputs (public), declared in this order:

external_nullifier (the session number)
ballot_hash (what `Poll.ballotHash` returns: the chain, the poll, the session, the number of the ballot and the whole message)

Constraints:
1. nullifier = Poseidon(identity_secret, external_nullifier), the same as at entry
2. leaf = Poseidon(Poseidon(nin_preimage, registration_salt), identity_secret), the same as at registration, and private
3. seat_seal = Poseidon(leaf, external_nullifier, seal_blinding)
4. ballot_hash enters a constraint of its own, a square is enough

Public signal order: [0] nullifier, [1] seat_seal, [2] external_nullifier,
[3] ballot_hash.

What it does NOT prove, and must not be described as proving: who the person is
or that they were not leaned on; that the label entered, which the registry
answers; that the leaf is in the tree, which the state transition circuit has to
find; that the ballot is well formed or will be counted.

What must not be built into it:

- No sender address. The sender is to be taken out of view one day.
- No new label of uniqueness. The label is the one entry already published.
- No sign of whether the ballot is valid. A coercer who could see which ballots
  count would know whether he was obeyed.

**What the state transition circuit owes to it.** Four things, and none of them
is about the registry. It reads the ballots in the order of `MessagePublished`,
from this one log. It takes `seal_blinding` out of the ciphertext and checks
that seat_seal = Poseidon(leaf, session, seal_blinding) for the leaf it applies
the ballot to, before any test of validity, and a ballot whose seal does not
open to that leaf counts for nothing. It carries three answers per leaf. And it
publishes nothing about which ballots were set aside.

Done means:

- [x] The circuit compiles under `--inspect` with no CA01 warning, and its constraint count is recorded in `circuits/COMPILE.md` — 26.12.2026, 2,157 constraints
- [x] The label and the leaf equal those of the entry and the registration circuits — 26.12.2026, `circuits/COMPILE.md` Step 2d and `test/BallotProof.t.sol`
- [x] A copied entry gives the copier no ballot and costs the participant none — `test/BallotProof.t.sol`
- [x] A copied, repeated or changed ballot is refused, one test for each case — `test/BallotProof.t.sol`
- [ ] The circuit is read by somebody who did not write it

### Tally Proof Circuit (Groth16)
```
Proves: the published tally correctly aggregates all final choices
        without revealing any individual choice
Used by: Verifier.sol (on-chain verification)
```

**Requirement 1 — the tally commitment must be blinded.** The hash published as
the commitment to the counted choices must be taken over the counted choices
TOGETHER WITH a random blinding value, which the coordinator keeps and reveals
only if the result is disputed. An unblinded hash hides only what cannot be
guessed, and here almost nothing needs guessing: the Panorama publishes the
roster total at its head, and three counts with three weight sums beneath it,
so in a small community the possible splits can be enumerated, hashed, and
compared against the published value. An unblinded commitment stops being a
seal and becomes an oracle that confirms a guess. The blinding value must be a
PRIVATE input of this circuit — if the commitment is passed as a public input,
a blinding value passed publicly alongside it would be revealed by the proof
itself.

**Requirement 2 — a message must be bound to its state leaf before it can be
marked invalid.** This is a known under-constrained circuit, not a theoretical
worry: in MACI 1.0 the coordinator ordered the state leaves, so a message could
be applied to someone else's public key, be marked invalid for not matching,
and never reach the check that would have caught the mismatch — the coordinator
could censor any chosen response and still produce a passing proof. The fix was
one constraint, binding each message to the index it claims before any
invalidity test runs. BeTrueCore does not inherit that fix: the MACI repository
was archived on 19.08.2026 and this project builds its own circuits on the same
pattern. Whoever writes the message-processing circuit must carry the
constraint, and a reviewer must look for it by name. What it binds by is the
seal: see the Ballot Circuit above. Censorship of a response
by the coordinator defeats completeness of the set, which is the property this
protocol exists to defend.

---

## Coordinator Security Model

In the design the coordinator is protected by Lit Protocol threshold MPC. This is not wired yet: at the first trial the role is one address, held by a human operator. The scheme below describes the design, and the line marked Today says what holds now.

```
Coordinator key = distributed across N Lit Protocol nodes
Threshold: k-of-N nodes must agree to decrypt (k < N)

Attack scenario: Coordinator captured
Today:  Coordinator can DENY SERVICE (withhold result)
        Coordinator can FALSIFY the result
        (src/Poll.sol stores the tally proof and does not check it)
Target: the tally verifier is wired and a false result is refused
        integrity attack → availability attack
```

**Who holds the role.** The threshold scheme above bounds what a captured coordinator can do. It says nothing about who the coordinator is, and that question is answered separately. The coordinator is a role held by an address, as is the address registered as the Harmony Agent in the matrix contract. A third stood beside them until 28 November 2026, the address that wrote the Merkle root; it is gone because the chain now computes the root itself from the core's own queue of registrations, and the deployment checklist below already says there is no step for writing a root and no function to call.

Transfer runs in two steps and never in one: the current holder nominates, the nominee accepts, and nothing has moved until acceptance. Both steps emit events, so a change of hands is archived rather than silent.

That the role belongs to the community cannot be proved while an address holds it. It is disclosed, not proved: who holds the key is named publicly, and a reader is relied upon to look. No statute closes this — a community has no legal personality and needs none, and the statutes of the association that operates the application are the association's, not the community's. Resting the claim on those statutes would cut the root of authority this architecture starts from: the root of a mandate is the decision procedure itself, not a register entry. The role becomes proved by disappearing: by the third trial the community governs through the protocol itself and there is nothing left for anyone to hold. The full statement is in `docs/AUTHORITY_CHAIN.md`, §14.

---

## Sybil Resistance

Sybil resistance in this architecture is not three independent cryptographic layers. It rests on one organisational guarantee, and the table says which:

| Layer | Mechanism | What an extra entry costs |
|-------|-----------|---------------------------|
| L0 | NIN-code checked at the e-government gateway — in the client, not on-chain | A leaf, and a Groth16 proof to go with it. Since 25 November 2026 `register` verifies a proof of NINCommitment on-chain against the commitment being registered, before the registry is touched, so an extra entry is no longer one free call. It is still not a person: one human who generates two secrets holds two provable commitments, and nothing on-chain tells two commitments made by one from two made by two. Since 28 November the root the voting circuit verifies against is the composition root itself — built on-chain from the core's own queue, snapshotted by the session, and read by a registry that holds no root of its own. A root carrying a leaf nobody chose can no longer be produced, let alone pass. What remains at this layer is therefore the one thing above: a proof of a commitment is not a proof of a person, and that rests on the client at the gateway |
| L1 | ZK nullifier chain | A secret behind one leaf. What this enforces is one entry per SECRET, not one per citizen: two leaves with two secrets yield two nullifiers in one session |
| L5 | — | Nothing. Sybil identification is not a function of this layer: an extra participant leaves no aggregate for an agent to read, and no agent decides anything in any case |

**Where the guarantee actually sits.** With the identifier checked in the client, the substrate of this resistance is a state register record rather than a test distinguishing a human from a machine — forging it means forging the register, not passing a test, and cheaper imitation of a human does not move this boundary. It is an organisational guarantee and is named as one wherever this project claims it. The cryptographic part that is missing is named too: a third-party-verifiable proof that a root transition inserted exactly the announced commitments and nothing else. It is the `not established` row of the requirements table, and it is the one place where outside specialist work is needed.

---

## Anti-Vote-Buying Properties

Buying a *stated* choice is pointless. Buying the *key* is not, and the difference is the whole of this section.

**No verifiable commodity:**  
A participant can show any intermediate choice as "proof" of how they voted.  
All intermediate choices are cryptographically equally valid.  
The final choice is hidden until the time lock — a buyer cannot verify it.  
So a seller can state one thing and silently override it afterwards, and the buyer has bought nothing.

**Nothing inside the protocol to pay with:**  
VWU is non-transferable and non-marketable, and cannot be sold — it is not alienable.  
There is no unit inside the protocol in which such a bargain could be settled. Payment outside the protocol is of course not prevented by this.

**What this does not reach, stated rather than left out:**  
A buyer who obtains the message key does not need the seller's word: he sends the last message himself, and key rotation serves him exactly as it would serve the participant.  
Entry is visible even where the choice is not — a transaction is sent from the participant's own address, so a demand to abstain is checkable by looking.  
Re-choice is bounded by the per-participant message limit; once spent within a session, it is spent for the rest of it.  
The shape of the claim: whoever can punish everyone needs to identify no one. The protocol does not make vote buying or coercion fail — it removes the evidence a buyer would need to tell compliance from defection inside the perimeter (`WHITEPAPER.md` 5.7, `docs/AUTHORITY_CHAIN.md` §12).

---

## Engineer Notes

### Anti-Collusion Protocol Parameters

```typescript
// Recommended session configuration
// The contract adds the length to the minute of opening, so the length is worked
// out at every opening: what is left until the next 20:00. That is 86100 seconds
// when the session opens at 20:05 and less when it opens later. A fixed 86100
// would carry every delay over into the closing hour, and the delays would add up.
// The contract does not check the hour. Whoever opens the session keeps it.
const closesAt = nextClosingHour();    // Unix time of the next 20:00, local time
const sessionDuration = closesAt - Math.floor(Date.now() / 1000);    // seconds; goes to
                                  // openSession, and the poll takes its hours from there
const maxMessages = 20;           // max ballots PER PARTICIPANT per session, not per dilemma;
                                  // twenty actions over all seven steps, and only ballots reach Poll
const dilemmasPerBallot = 3;      // one ballot answers the whole agenda
const maxVoteOptions = 2;         // per dilemma: OPTION_A / OPTION_B, or silence
const intStateTreeDepth = 10;
const messageTreeDepth = 20;
const voteOptionTreeDepth = 2;
```

### Deployment Checklist

- [ ] Deploy the anti-collusion contracts: `src/Poll.sol`, then `src/MessageProcessor.sol` once its transition verifier exists, and `Tally.sol` once it is written. There are no factories here and the three names this line used to carry were a leftover from MACI's own layout: Poll holds every poll in one contract, and MessageProcessor keeps one state per session in one contract. MessageProcessor takes the Poseidon below, the core, its transition verifier and the coordinator, all at deployment and none of them with a setter, so it is deployed after the core and after that verifier
- [ ] Configure Lit Protocol MPC for coordinator key
- [ ] Deploy ZK verifier contracts (Groth16) — there are four, and they are not interchangeable: `contracts/Verifier.sol` for the voting circuit, three public signals, `contracts/RegistrationVerifier.sol` for the registration circuit, one, `contracts/ExitProofVerifier.sol` for the exit circuit, four, and `contracts/BallotProofVerifier.sol` for the ballot circuit, four as well, so those two are told apart by name and not by shape. See `circuits/COMPILE.md`, Steps 4, 4b, 4c and 4d
- [ ] Deploy BeTrueCoreCore with the coordinator address and the address of `contracts/RegistrationVerifier.sol` — the verifier is a constructor argument with no setter behind it, so it is deployed first and cannot be changed afterwards; a zero address is refused at deployment rather than at the first registration
- [ ] The same deployment creates the community, so the core also takes its name, its kind (public or professional) and its country as two capital letters. None of the three can be changed afterwards. Check the name before sending: the composed form (NFC), and no person's name in it, because it is public for good. A line break or another control character is refused
- [ ] Check the community's fingerprint from outside. Write the five lines `getCommunityText` returns to a file, with a single line feed between them and none at the end, and compare `sha256sum` of it with `communityFingerprint`. The lines are described at `communityText` in `src/IBeTrueCore.sol`. The address in them is printed in lowercase, while explorers show it in mixed case
- [ ] Deploy circomlib's two-input Poseidon from its generated bytecode — the tree below hashes with it, and it must be the same Poseidon the circuits use. The recipe is in `test/PoseidonT3Bytecode.sol`
- [ ] Deploy `contracts/CompositionTree.sol` with that hasher and with BeTrueCoreCore as its registrar — the core's address is a constructor argument, so the core is deployed first and this order cannot be reversed
- [ ] Wire the tree into the core (setCompositionTree). It can be set ONCE and is refused unless the tree names this core as registrar, so a mistyped address cannot be wired. Until it is set, openSession reverts: a deployment that forgets this step cannot quietly run a session against an empty root. What the check cannot establish is that the tree offered is the community's own rather than an empty one built to pass it — the published address is what a reader checks, and this step belongs to the same continuous run as the deployments above
- [ ] Deploy NINNullifierRegistry with the verifier address and the address of BeTrueCoreCore. IT TAKES NO ROOT and holds none: it asks the session which root that session opened with. The core must therefore already exist, which is why this step moved below the three above it. Both addresses are refused as zero at deployment rather than at the first entry
- [ ] Deploy Poll.sol with four addresses: the registry, the coordinator, BeTrueCoreCore and `contracts/BallotProofVerifier.sol`, which is therefore deployed before it. An address with no code is refused, and the exit verifier put there by mistake refuses every ballot. The core is a constructor argument with no setter behind it, because a poll belongs to a session of that core and to no other
- [ ] Point the registry at Poll.sol (setPoll) — until this is done, verifyAndRegister reverts with OnlyPoll and nobody can enter a session
- [ ] THERE IS NO STEP FOR WRITING A ROOT, and no function to call: `updateMerkleRoot` was removed on 28 November 2026 together with the root it wrote. Nothing has to be done after a registration batch for proofs to keep verifying, and REGISTRATION IS NOT FROZEN for the duration of a session — asking stays open and the request waits in the queue, the tree is written once the session has been finalized and credited, and a proof built at the start of a session is as good at its end
- [ ] Carry the rule through to the participant, at both ends, which is a different thing from the freeze that used to be here: someone who registers while a session is open is registered at once and joins from the next session, and someone who asks to leave stays a participant of this session and leaves from the next one. The application tells them so at the moment of asking — both are confirmed when the current session ends. This is not a limitation of the chain but the shape of the architecture: the roster is fixed when a session opens (`src/IBeTrueCore.sol`, Session) because a set must be closed before mutual observation begins. Do not let a late registrant be counted into a session whose roster was already taken, and do not drop a leaver from the roster of a session that is still owed its credit
- [ ] Wire the right to leave into the core (setExitVerifier). Deploy `contracts/ExitProofVerifier.sol` first, then `contracts/ExitRight.sol` with its address, then wire the address of ExitRight and not of the verifier. It can be set ONCE, and an address with no code behind it is refused. Until it is set nobody can ask to leave, so a community is not opened to real participants before this step is done. It waits on two things: a reader of the exit circuit who did not write it, and a Phase 2 ceremony open to anyone, because the one contributor of the test key could ask for the exit of anybody
- [ ] Write the queue into the tree on a cadence, not after each request. While only entries wait, commitRegistrationsToTree does it. Once an exit is among them that call reverts with "Exit path missing", and commitQueueToTree is the one to use: it takes the Merkle path of each leaving leaf, in queue order. Neither call takes a list of people: the places are drawn from the core's own queue, from the front, in the order they were asked for, so the role chooses when and never who. Write it before every opening: openSession reverts with "An exit is waiting" until each exit is in the tree, while a waiting entry holds nothing. A call per request would show an observer one person entering or leaving alone, which is what the batching is for
- [ ] Deploy EthicalMatrix and populate 736 cells
- [ ] Deploy HarmonyAgent connected to EthicalMatrix, then register it in EthicalMatrix (setHarmonyAgent)
- [ ] Set BeTrueCoreCore as the coordinator in HarmonyAgent (setCoordinator) — it has to be the core and not a person: since 29.11.2026 finalizeSession is what calls computeFinalVerdict, so with any other address every finalization reverts. Without this step no verdict can be issued at all
- [ ] Deploy VWUEngine, then set BeTrueCoreCore as its coordinator (setCoordinator)
- [ ] NOTE ON EVERY ROLE ASSIGNMENT ABOVE: each one is two steps, not one. The current holder nominates, the nominee accepts, and the role has not moved until acceptance — a deployment that stops after the nomination leaves the contract without a holder and the next step reverting. Both steps emit events; check the events rather than the storage slot
- [ ] Configure Celestia DA indexer for event logging
- [ ] Run Foundry tests (see BeTrueCore.t.sol)

### Known Constraints

1. **Coordinator availability:** The coordinator must be online to process sessions. Lit Protocol MPC mitigates single point of failure but does not eliminate availability risk.

2. **ZK proof generation time:** Tally proof generation takes 2–10 minutes depending on session size. Plan coordinator infrastructure accordingly.

3. **Gas costs:** A ballot takes about 256,000 gas and the first one of a participant about 302,000, measured in the test suite on 26 December 2026 with a ciphertext of four bytes. A real ciphertext adds to that. Checking the proof is most of it. The figure here was ~50k before ballots were proved, and that was an estimate. For 100 participants with three ballots each it comes to about 80M gas a session. The cost of publishing the call data on L2 is not in these figures.

4. **Nullifier storage:** ZK nullifiers accumulate over time. Plan for nullifier registry pruning strategy after MVP phase.
