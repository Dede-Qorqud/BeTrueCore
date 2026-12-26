# BeTrueCore — ZK Identity Layer (L0 → L1)
## Circom Circuits — Draft v0.1

**Author:** Farman Guliyev (Safarnur) · ORCID: 0009-0004-4841-594X  
**Repository:** github.com/Dede-Qorqud/BeTrueCore  
**Status:** Compiled 24.11.2026, deployed to OP Sepolia 8.12.2026. See `COMPILE.md` and `../DEPLOYMENTS.md`.

---

## What is this folder

This folder contains the Circom 2.0 circuits for the ZK identity layer of BeTrueCore — the cryptographic bridge between L0 (Identity) and L1 (Proofs) in the six-layer architecture.

These circuits implement the core principle:

> **«My identity is my fortress.»**  
> The NIN code is the signature. The circuit is the seal. The chain sees only the proof.

---

## Files

```
circuits/
├── NINCommitment.circom        — Registration: NIN code → ZK commitment
├── NINIdentityProof.circom     — Voting:       Merkle membership + nullifier
├── NINExitProof.circom         — Exit:         the leaf, and who the proof was made for
├── NINBallotProof.circom       — Ballot:       whose it is, and which ballot
├── COMPILE.md                  — Step-by-step compilation and deployment guide
└── lib/
    └── BinaryMerkleTree.circom — Poseidon Merkle tree (helper library)

contracts/
├── CompositionTree.sol — On-chain: the community's composition.
│ Poseidon Merkle tree, filled by the core
│ from its own queue of registrations
├── ExitRight.sol — On-chain: what an exit proof is held against.
│ Takes the four public signals from the call
│ and hands them to the verifier below
├── ExitProofVerifier.sol — Groth16 verifier generated from NINExitProof
├── BallotProofVerifier.sol — Groth16 verifier generated from NINBallotProof
├── RegistrationVerifier.sol — Groth16 verifier generated from NINCommitment
├── Verifier.sol — Groth16 verifier generated from NINIdentityProof
└── NINNullifierRegistry.sol — On-chain: nullifier registry. Holds no root:
asks the session which root it opened with.
Accepts Groth16 ZK proofs from NINIdentityProof
```

---

## How these circuits connect to the Developer Package

`register` in `src/BeTrueCoreCore.sol` has checked a proof of `NINCommitment` since 25 November 2026, before the registry is touched:

```solidity
require(
    registrationVerifier.verifyProof(pA, pB, pC, public_signals),
    "Invalid registration proof"
);
```

Where each piece stands:

| Circuit | Fills which slot |
|---------|-----------------|
| `NINCommitment.circom` | Produces `identity_commitment` that `BeTrueCoreCore` stores |
| `NINIdentityProof.circom` | Runs once per voting session: proves the commitment is a leaf under the root the session opened with, and derives a session-bound nullifier. The registry holds no root of its own since 28 November 2026 — it asks the session — so registration is not frozen while a session runs. An entry or an exit asked for during a session waits in the queue and takes effect from the next one, and the application says so at the moment of asking |
| `NINExitProof.circom` | Run once, by a person leaving: proves knowledge of what their leaf was made from, for one address, one core and one chain. `requestExit` in the core asks for it through `contracts/ExitRight.sol`. Written 24 December 2026 and not reviewed |
| `NINBallotProof.circom` | Runs for every ballot: proves that its maker knows the secret behind the label that entered, and seals the leaf the ballot belongs to. `publishMessage` in `src/Poll.sol` checks it. Written 26 December 2026 and not reviewed |
| `NINNullifierRegistry.sol` | The only list of spent labels. The core kept a second one, with no proof behind it, until 26 December 2026 |

---

## What these circuits prove (simultaneously)

**NINCommitment.circom** — registration phase:
- NIN code is hashed client-side, never sent to any server
- Commitment = `Poseidon(Poseidon(NIN, salt), secret)` — two-layer binding
- Output: `identity_commitment` → a leaf of the composition tree, which is built ON CHAIN by `contracts/CompositionTree.sol` from a queue `BeTrueCoreCore` keeps itself. That the root carries exactly the commitments registered, and nothing else, was the primitive marked `not established` in the requirements table of `docs/AUTHORITY_CHAIN.md`, §14; it was established in code on 28 November 2026 and the table says so. A reader holding the event log and nothing else rebuilds the tree and arrives at the root. What a closed roster still rests on is a different thing entirely — that one commitment is one person, which no part of this rests on proof

**NINIdentityProof.circom** — voting phase. Each line states what the circuit
establishes, and the label names that and nothing wider:

- Prover knows the `(NIN, salt, secret)` behind a valid Merkle leaf → `MEMBERSHIP`. That one leaf corresponds to one person is not established by the circuit, and is not established anywhere else either: one human who generates two secrets holds two provable commitments. What has changed since this line was first written is what it no longer rests on — since 25 November 2026 `register` verifies a Groth16 proof on-chain, and since 28 November the root is computed on-chain. What remains is the identifier checked at the e-government gateway, in the client, and it is an organisational guarantee.
- Which leaf is used is not revealed → `LEAF PRIVACY`. Not anonymity in the legal sense — the tree of commitments is pseudonymisation, and pseudonymised data remains personal data (`docs/AUTHORITY_CHAIN.md`, §11).
- The same nullifier cannot be spent twice in one session → `ONE ENTRY PER SESSION`. Sybil resistance is a different property and rests elsewhere: on the identifier checked at the e-government gateway, in the client, outside this protocol. It is an organisational guarantee and is named as one.
- Different sessions → different nullifiers → `NULLIFIERS DO NOT LINK SESSIONS`. The link that remains is the sending address: one wallet links that person's sessions whatever the nullifier scheme does (§11, *No Linkage*, partial correspondence).
- Multiple choice changes within a session are **explicitly permitted** (key rotation via Poll.sol) → `EARLIER CHOICE UNPROVABLE`. This is not resistance to coercion. It makes an earlier choice prove nothing afterwards; a coercer who watches the moment of choosing, or who holds the message key, is untouched by it (`docs/AUTHORITY_CHAIN.md`, §12).

**NINExitProof.circom** — on the way out. Written 24 December 2026, read by
nobody but its author, and until somebody else has read it the right to leave
is not to be called proven:

- Prover knows the `(NIN, salt, secret)` this leaf was made from → `KNOWLEDGE OF THE LEAF`. Not who they are, and not that they were not leaned on: whoever holds the three values can leave by that leaf.
- The proof was made for this address, this core and this chain → `BOUND TO ONE REQUEST PATH`. A copy read off the chain is of no use from another address, in another installation or on another chain. The registration proof shows the same knowledge and is bound to nothing, which is why it is refused here.
- The proof has no date and cannot be called back. Made for the address of somebody who carries the request, it stays good in that person's hands until it is used.
- The leaf is named openly. Taking part does not tie a choice to a leaf; leaving does name the leaf that leaves.

**NINBallotProof.circom** — with every ballot. Written 26 December 2026, read by
nobody but its author, and until somebody else has read it a seat in a session
is not to be called proven safe:

- Prover knows the secret behind the label this ballot is sent under → `WHOSE BALLOT`. A stranger who copies the proof of entry and sends it first enters the person who made it, and cannot send a ballot. Not who that person is, and not that they were not leaned on.
- The proof was made for this ballot → `BOUND TO ONE BALLOT`. The number it is made for covers the chain, the poll, the session, the number of the ballot and its whole content. A copy delivers the same ballot once and nothing more.
- The leaf goes out under a seal → `LEAF SEALED`. The state transition circuit, not written yet, opens it. The value that hides it is drawn on the device, and no circuit can check that it was drawn well.
- The ballots of one label are seen to belong together within a session. Which of them counts is not said, here or anywhere on chain.

---

## Architecture position

```
[CITIZEN DEVICE]
  NIN (raw) — never leaves the device
    ↓ Poseidon(NIN, salt)
  nin_key
    ↓ Poseidon(nin_key, secret)
  identity_commitment ──────────────────────→ [COMPOSITION TREE — ON CHAIN]
                                               CompositionTree.sol, filled by
                                               the core from its own queue
                                                      ↓ root, snapshotted when
                                                        a session opens
[DEVICE, per SESSION]                         NINNullifierRegistry.sol
  NINIdentityProof circuit                          ↓ verifyAndRegister()
    ↓ Groth16 proof                           proof valid + nullifier fresh
  (nullifier, merkle_root, session_id) ──→          ↓
                                             BeTrueCoreCore.sol
                                                      ↓
  NINBallotProof, per BALLOT ────────→       Poll.sol → ballot accepted
                                                      ↓ (time lock)
                                             VWUEngine.sol → weight updated
```

---

## Status and next steps

| Step | Status |
|------|--------|
| Circuit design | ✅ Complete |
| Circom 2.0 code | ✅ Written (v0.1) |
| Compilation (`circom --r1cs --wasm`) | ✅ 24.11.2026, circom 2.2.3. Figures in `COMPILE.md` |
| Trusted setup (ptau + phase 2) | ✅ Run. Phase 2 has one contributor, which `COMPILE.md` step 3 allows only for a test deployment. It is run again, with its entry open to anyone, before a first session with real participants |
| `Verifier.sol` generation (snarkjs) | ✅ Four verifiers generated. The voting one was reissued 8.12.2026 with the ceremony, the exit one is of 24.12.2026 and the ballot one of 26.12.2026 |
| Exit circuit (`NINExitProof.circom`) | Written and under tests, 24.12.2026. Not reviewed and not on a network |
| Ballot circuit (`NINBallotProof.circom`) | Written and under tests, 26.12.2026. Not reviewed and not on a network |
| Testnet deployment | ✅ OP Sepolia 8.12.2026, chain id 11155420. Addresses in `../DEPLOYMENTS.md` |
| Integration test with `BeTrueCoreCore.sol` | ✅ On chain: a valid membership proof accepted against the session's root, an altered one refused. `../DEPLOYMENTS.md` |

See `circuits/COMPILE.md` for the full compilation and deployment guide.

---

## Dependencies

```bash
npm install circomlib circomlibjs snarkjs
```

- `circomlib` — Poseidon hash, Mux1 selector (used in BinaryMerkleTree); a `.circom` library, reached at compile time through `-l node_modules`
- `circomlibjs` — the JavaScript implementation of Poseidon, used by the test script. It is a separate package on purpose: `circomlib` exports nothing from JavaScript, so `require("circomlib").poseidon` is undefined
- `snarkjs` — proof generation, verification, Verifier.sol export
- Circom 2.0 compiler — [docs.circom.io](https://docs.circom.io/getting-started/installation/)

---

*THE MIRROR REFLECTS • THE NOTARY BEARS WITNESS • THE MATRIX MEASURES*
