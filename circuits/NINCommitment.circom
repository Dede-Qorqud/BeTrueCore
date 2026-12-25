// SPDX-License-Identifier: GPL-3.0
pragma circom 2.0.0;

include "circomlib/circuits/poseidon.circom";

/*
 * ═════════════════════════════════════════════════════════════════════════════
 * BeTrueCore — NINCommitment.circom
 * Circuit: Registration Phase — «My identity is my fortress»
 *
 * «Mənim şəxsiyyətim — mənim qalam»
 *
 * Author:  Farman Guliyev (Safarnur)
 * ORCID:   0009-0004-4841-594X
 * GitHub:  github.com/Dede-Qorqud/BeTrueCore
 * Version: 0.1 — MVP Circuit
 * ═════════════════════════════════════════════════════════════════════════════
 *
 * PURPOSE
 * ───────
 * Transforms a citizen's NIN (National Identification Number) into a
 * cryptographic commitment that can be stored on-chain — without ever
 * exposing the raw NIN to any server, coordinator, or AI agent.
 *
 * This circuit is executed once for each community a citizen joins, at the
 * moment of registration in it.
 * The output (identity_commitment) becomes a leaf in the on-chain Merkle tree
 * of registered voters. The circuit proves: "I computed this commitment
 * correctly from the values I supplied" — without revealing what they are.
 *
 * ─────────────────────────────────────────────────────────────────────────────
 * WHAT THIS CIRCUIT PROVES — AND WHAT IT DOES NOT:
 *
 *   Proven: knowledge of three field elements whose two-layer Poseidon hash
 *   equals this commitment. A proof of knowledge of a preimage, nothing more.
 *
 *   NOT proven: that nin_preimage encodes a real National Identification
 *   Number; that the number was confirmed by the e-government gateway; that
 *   one citizen holds one leaf. No signal in this circuit originates outside
 *   the prover's device, so any three field elements yield a valid proof.
 *
 *   Gateway verification of the NIN exists in the architecture at L0, but it
 *   runs in the client, not here. Nothing cryptographic binds "the gateway
 *   confirmed this number" to "this leaf": that binding rests on the client
 *   software. Binding it inside the circuit would require an attestation
 *   signed by the gateway as a private input, with the gateway's public key
 *   as a public input. Until that is built, the guarantee must not be stated
 *   as proven anywhere in the project.
 *
 *   This proof has had a verifier since 25 November 2026:
 *   contracts/RegistrationVerifier.sol, generated from this circuit, and
 *   register() in src/BeTrueCoreCore.sol checks the proof against the
 *   commitment being registered before the registry is touched. The leaf then
 *   waits in a queue the chain itself empties into the composition tree. What
 *   the paragraph above says is untouched by either: a verified proof is
 *   knowledge of three preimages, not a check at the gateway.
 *
 *   COST OF AN EXTRA LEAF (lens B7, 17.10.2026): zero inside this circuit.
 *   All three inputs are free private values, so a second, tenth or thousandth
 *   commitment costs one more proof computation and nothing else. No work, no
 *   stake, no vouching, no synchronous ceremony and no human-versus-machine
 *   test stands between an operator and an extra leaf. This is not a new
 *   effect of AI agents: there is no test here for an agent to pass, so
 *   automation changes nothing about the cost. What limits the number of
 *   leaves lies entirely outside this circuit, and since 28 November 2026 in
 *   one place rather than two: the client, which is expected to run the
 *   gateway check before computing a commitment. The second place was
 *   whoever wrote the Merkle root on-chain, and nobody does — the chain
 *   computes it. What is left is an organisational guarantee, not a
 *   cryptographic one, and it must be named as such wherever Sybil
 *   resistance is claimed for L0.
 *
 * ─────────────────────────────────────────────────────────────────────────────
 * CLIENT-SIDE PRE-COMPUTATION (before the circuit runs):
 *
 *   nin_preimage = field_encode(NIN_string)
 *
 *   For Azerbaijani FIN (7-char alphanumeric):
 *     Each character is mapped to its ASCII value, then packed into
 *     a single 254-bit field element. This is done in the browser
 *     BEFORE any circuit call. The raw NIN never leaves the device.
 *
 *   REQUIRED OF THE CLIENT (not enforced here): the gateway check and this
 *   encoding are one unbroken step. nin_preimage must encode the very number
 *   the e-government gateway has just confirmed, and the client must offer no
 *   path that builds a commitment from a number which did not pass that check.
 *   This is an implementation obligation: nothing on-chain verifies it, and a
 *   modified or re-implemented client bypasses it completely. Stated here
 *   because an engineer reading this file as a specification would otherwise
 *   build a client that simply accepts a typed number.
 *
 * ─────────────────────────────────────────────────────────────────────────────
 * COMMITMENT SCHEME (two-layer Poseidon):
 *
 *   Layer 1 — Bind NIN to salt (prevents rainbow table attacks):
 *     nin_key = Poseidon(nin_preimage, registration_salt)
 *
 *   Layer 2 — Bind NIN key to the participant's secret:
 *     identity_commitment = Poseidon(nin_key, identity_secret)
 *
 *   Two layers are necessary because:
 *   - registration_salt: protects against precomputed NIN tables
 *     (even if salt leaks, attacker cannot link it to a NIN without secret).
 *     A separate salt for each community: one that leaks says nothing about
 *     the others.
 *   - identity_secret: keeps the commitment out of reach of anyone who knows
 *     the NIN and the salt. A separate secret for each community, so one NIN
 *     gives a different commitment in every community it joins.
 *
 *   One pair per community. The salt and the secret are drawn at random,
 *   independently of each other and of every pair used in another community.
 *   Neither is derived from a shared seed, and the client keeps one pair per
 *   membership. Two commitments of one person then do not reduce to each
 *   other (preprint [14], §5.5, the first of its four conditions).
 *
 *   This is an organisational guarantee, not a cryptographic one. The circuit
 *   accepts any three field elements. It cannot tell a pair drawn afresh from
 *   one reused in another community, and nothing in it ties either value to a
 *   community. The guarantee holds as far as the client does what it is
 *   specified to do, and it is named as organisational wherever it is claimed,
 *   in the same words as the number check in the client (preprint [14], §6.3).
 *
 * ─────────────────────────────────────────────────────────────────────────────
 * SECURITY PROPERTIES:
 *
 *   ✓ Hiding:   commitment reveals nothing about nin_preimage or secrets
 *   ✓ Binding:  no two different (NIN, salt, secret) triples produce the same
 *               commitment under Poseidon collision resistance. This binds
 *               the commitment to the triple, not the triple to a citizen:
 *               the circuit receives no gateway attestation and therefore
 *               does not prove that nin_preimage is anyone's real NIN.
 *               See WHAT THIS CIRCUIT PROVES above.
 *   ✓ Private:  NIN raw value never enters any server, log, or contract.
 *               The commitment does: it is written on-chain as a Merkle leaf,
 *               and if the citizen submits it themselves, the sending address
 *               is bound to it permanently. Registration is the single moment
 *               where that link is strongest.
 *   ⚠ Rotation: changing identity_secret yields a new commitment for the same
 *               NIN, and two live leaves for one NIN mean two nullifiers in one
 *               session, which is exactly what the anti-Sybil property of
 *               NINIdentityProof.circom rules out. A secret is therefore never
 *               swapped in place, and three cases take the place of a swap.
 *               The device is lost and the recovery codes are kept: the
 *               participant restores the same secret from codes held outside
 *               the device, one set per community, and nothing on chain
 *               changes. The codes are the client's work, and no client is in
 *               this repository.
 *               The secret is compromised: the participant leaves with a proof
 *               of NINExitProof.circom and enters again with a fresh pair. The
 *               weight starts from the non-burnable floor, and in a small
 *               community the timing may link the two leaves. That circuit has
 *               been read by nobody but its author, and no exit can be asked
 *               for on a network yet.
 *               The device and the codes are both lost: the leaf stays in the
 *               roster and is counted as silent in every session. Nobody else
 *               can retire it. A role able to would be able to retire anyone,
 *               and the architecture has none.
 *               Rotation is the narrow case of a wider one: the circuit binds
 *               a commitment to a triple of numbers, and nothing binds that
 *               triple to a person. Many live leaves can be built from freely
 *               chosen values, with or without a real NIN behind any of them.
 *               Reading this note alone leaves the impression that retiring
 *               old leaves would close the gap. It would not.
 *
 * ─────────────────────────────────────────────────────────────────────────────
 * PRIVATE INPUTS  (known only to the citizen, never disclosed):
 *
 *   nin_preimage       — NIN encoded as BN254 field element, client-side only
 *   registration_salt  — 254-bit random value, drawn afresh for each community
 *                        and independent of every other salt
 *   identity_secret    — 254-bit random value, owned by the user, drawn afresh
 *                        for each community and independent of every other
 *                        secret. The client stores one pair per community
 *
 * PUBLIC OUTPUT:
 *
 *   identity_commitment — a leaf of the composition tree, which
 *                         contracts/CompositionTree.sol builds on chain from
 *                         the core's own queue of registrations
 *
 * ═════════════════════════════════════════════════════════════════════════════
 */
template NINCommitment() {

    // ── Private inputs — NEVER disclosed outside the prover's device ─────
    signal input nin_preimage;       // encode(NIN_raw) — computed client-side
    signal input registration_salt;  // random 254-bit, generated at registration
    signal input identity_secret;    // random 254-bit, owned by user

    // ── Public output — stored on-chain as Merkle leaf ───────────────────
    signal output identity_commitment;

    // ── Step 1: nin_key = Poseidon(nin_preimage, registration_salt) ───────
    // Binds the NIN to a random salt → rainbow table attacks impossible
    component nin_hasher = Poseidon(2);
    nin_hasher.inputs[0] <== nin_preimage;
    nin_hasher.inputs[1] <== registration_salt;

    signal nin_key;
    nin_key <== nin_hasher.out;

    // ── Step 2: commitment = Poseidon(nin_key, identity_secret) ──────────
    // Binds nin_key to this community's secret: one new secret per community
    component commitment_hasher = Poseidon(2);
    commitment_hasher.inputs[0] <== nin_key;
    commitment_hasher.inputs[1] <== identity_secret;

    identity_commitment <== commitment_hasher.out;

    // ── What the Poseidon template does and does not give us: ────────────
    //   Output is deterministic: same inputs → same commitment
    //   Collision resistance inherited from Poseidon security proof
    //
    //   NOT a guarantee: "all inputs are valid BN254 field elements (< p)".
    //   In Circom every signal is a field element by definition of the
    //   language, so that statement is true but empty: Poseidon adds nothing
    //   to it.
    //
    //   MISSING CONSTRAINT: the range of nin_preimage is not constrained at
    //   all. The client packs a 7-character FIN into one field element, using
    //   about 56 of its 254 bits, and this circuit accepts any field element
    //   in its place. A range check (Num2Bits) is deliberately NOT added
    //   here: it would fix the shape of the encoding without making the value
    //   a verified number, and any fixed width would also have to hold for
    //   the residence code of lawfully resident foreigners, who register
    //   through the same gateway. The width belongs to the encoding
    //   specification, not to this circuit.
}

// ── Main component ────────────────────────────────────────────────────────
// No public inputs — the commitment is the only public value.
// The prover generates the commitment locally and sends it to the registry.
// The public list is omitted on purpose: circom's grammar requires at least
// one identifier inside {public [...]}, so an empty list does not parse. An
// output signal is public in any case, by the definition of the language.
component main = NINCommitment();
