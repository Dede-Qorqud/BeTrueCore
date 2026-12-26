// SPDX-License-Identifier: GPL-3.0
pragma circom 2.0.0;

include "circomlib/circuits/poseidon.circom";

/*
 * ═════════════════════════════════════════════════════════════════════════════
 * BeTrueCore — NINBallotProof.circom
 * Circuit: whose ballot this is
 *
 * Author:  Farman Guliyev (Safarnur)
 * ORCID:   0009-0004-4841-594X
 * GitHub:  github.com/Dede-Qorqud/BeTrueCore
 * Version: 0.1
 * ═════════════════════════════════════════════════════════════════════════════
 *
 * STATUS: WRITTEN, NOT REVIEWED. Nobody but its author has read this circuit.
 * Until somebody who did not write it has, no text in this project may say
 * that a seat in a session is proven to be safe. The statement it was written
 * to is in docs/MACI_ENGINEER_PACKAGE.md, Ballot Circuit.
 *
 * PURPOSE
 * ───────
 * Entry into a session is a bearer paper: whoever copies the proof of entry
 * can send it first. This circuit makes the copy worthless. Every ballot
 * carries a proof of this circuit, and the proof can only be made by whoever
 * knows the secret behind the entry label. So a stranger who sends somebody
 * else's entry has entered that person and not himself.
 *
 * It runs on the participant's device, once for each ballot.
 *
 * WHAT IT PROVES
 *
 *   1. Whoever made the proof knows the secret this session label was made
 *      from.
 *   2. The seal hides a leaf made from that same secret.
 *   3. The proof was made for this ballot and no other: ballot_hash enters it.
 *
 * WHAT IT DOES NOT PROVE
 *
 *   - Who the person is. Whoever holds the secret can send a ballot, as
 *     whoever holds a key can use it.
 *   - That they were not leaned on.
 *   - That the label entered this session. src/Poll.sol asks the registry.
 *   - That the leaf under the seal is in the composition tree. This circuit
 *     has no tree, which is why it is small. The state transition circuit
 *     opens the seal and has to find that leaf in the state of the session.
 *     One secret behind two leaves gives one label, and its holder may seal
 *     either of them. That is no more than two secrets give, which is the
 *     limit named at ANTI-SYBIL in NINIdentityProof.circom.
 *   - That the ballot decrypts, holds three answers or will be counted. No
 *     signal here says anything about that, and none may be added: a public
 *     sign of which ballots count would tell a coercer whether he was obeyed.
 *   - That ballot_hash is the hash of a ballot. It is a number here. Poll.sol
 *     computes it from the call itself, and that is where its meaning is from.
 *
 * THE SEAL
 *
 *   The transition circuit has to know which leaf a ballot belongs to, and
 *   the public must not. The label does not say it, and a ballot whose text
 *   merely claimed a leaf could claim somebody else's. So the leaf goes out
 *   hidden: seat_seal = Poseidon(leaf, session, blinding). The blinding value
 *   travels inside the ciphertext, and the transition circuit recomputes the
 *   seal from it.
 *
 *   The blinding value is drawn anew for every ballot, full width. Used twice
 *   it gives one seal twice. Guessable, it gives the leaf away, because the
 *   leaves are public. This circuit can check neither: the client is trusted
 *   for it, an organisational guarantee and named as one.
 *
 *   Three inputs and not two, on purpose. The commitment and the state leaf in
 *   src/MessageProcessor.sol are both hashes of two, so a seal cannot be
 *   passed off as either.
 *
 * WHAT IS LEFT OUT ON PURPOSE
 *
 *   No sender address. The sender is to be hidden one day, and a circuit that
 *   named it would close that way for good.
 *   No new label of uniqueness. The label here is the one entry already
 *   published, and the seal is a fresh random number each time.
 *
 * ─────────────────────────────────────────────────────────────────────────────
 * PRIVATE INPUTS (never leave the device)
 *
 *   nin_preimage       the number as a field element, as at registration
 *   registration_salt  the salt of this community
 *   identity_secret    the secret of this community
 *   seal_blinding      random, drawn for this ballot (the one of the four
 *                      that does travel, encrypted, inside the ballot)
 *
 * PUBLIC SIGNALS, in the order the verifier takes them
 *
 *   [0] nullifier           output, the label this person entered under
 *   [1] seat_seal           output, the leaf, hidden
 *   [2] external_nullifier  the session number
 *   [3] ballot_hash         what Poll.ballotHash returns for this ballot
 *
 *   circom puts outputs first and then public inputs in the order they are
 *   declared in the template. Moving a declaration below moves a signal, and
 *   src/Poll.sol would then refuse every honest ballot.
 * ═════════════════════════════════════════════════════════════════════════════
 */
template NINBallotProof() {

    // ── Private inputs ───────────────────────────────────────────────────
    signal input nin_preimage;
    signal input registration_salt;
    signal input identity_secret;
    signal input seal_blinding;

    // ── Public inputs, in this order ─────────────────────────────────────
    signal input external_nullifier;
    signal input ballot_hash;

    // ── Public outputs, in this order ────────────────────────────────────
    signal output nullifier;
    signal output seat_seal;

    // ── The label, as NINIdentityProof.circom makes it ───────────────────
    // Written out a second time, because that file holds a main component of
    // its own and cannot be included. The two have to stay equal, and
    // test/BallotProof.t.sol enters with one and votes with the other.
    component nullifier_hasher = Poseidon(2);
    nullifier_hasher.inputs[0] <== identity_secret;
    nullifier_hasher.inputs[1] <== external_nullifier;
    nullifier <== nullifier_hasher.out;

    // ── The leaf, as NINCommitment.circom makes it ───────────────────────
    // The same identity_secret as above. That is the whole of the binding
    // between the label and the leaf. The leaf itself stays private.
    component nin_hasher = Poseidon(2);
    nin_hasher.inputs[0] <== nin_preimage;
    nin_hasher.inputs[1] <== registration_salt;

    component commitment_hasher = Poseidon(2);
    commitment_hasher.inputs[0] <== nin_hasher.out;
    commitment_hasher.inputs[1] <== identity_secret;

    // ── The seal over the leaf ───────────────────────────────────────────
    component seal_hasher = Poseidon(3);
    seal_hasher.inputs[0] <== commitment_hasher.out;
    seal_hasher.inputs[1] <== external_nullifier;
    seal_hasher.inputs[2] <== seal_blinding;
    seat_seal <== seal_hasher.out;

    // ── Which ballot the proof was made for ──────────────────────────────
    // The square is read by nothing and means nothing. It is here because a
    // public input that no constraint touches is one the circuit says nothing
    // about, and in Groth16 a proof could then be reused with another value in
    // its place. snarkjs adds a constraint per public input by itself today.
    // The binding is not rested on that.
    signal ballot_hash_square;
    ballot_hash_square <== ballot_hash * ballot_hash;
}

component main {public [external_nullifier, ballot_hash]} = NINBallotProof();
