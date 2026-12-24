// SPDX-License-Identifier: GPL-3.0
pragma circom 2.0.0;

include "circomlib/circuits/poseidon.circom";

/*
 * ═════════════════════════════════════════════════════════════════════════════
 * BeTrueCore — NINExitProof.circom
 * Circuit: the right to leave
 *
 * Author:  Farman Guliyev (Safarnur)
 * ORCID:   0009-0004-4841-594X
 * GitHub:  github.com/Dede-Qorqud/BeTrueCore
 * Version: 0.1
 * ═════════════════════════════════════════════════════════════════════════════
 *
 * STATUS: WRITTEN, NOT REVIEWED. Nobody but its author has read this circuit.
 * Until somebody who did not write it has, no text in this project may say
 * that the right to leave is proven. The statement it was written to is in
 * docs/MACI_ENGINEER_PACKAGE.md, Exit Circuit.
 *
 * PURPOSE
 * ───────
 * A person leaves a community by asking for their own leaf to be zeroed. This
 * circuit is what lets the chain tell that request from one made by somebody
 * else who has merely read the leaf off the chain. It is run once, on the
 * device of the person leaving.
 *
 * WHAT IT PROVES
 *
 *   That whoever made the proof knows the three values this leaf was made
 *   from, and made the proof for this address, this core and this chain.
 *
 * WHAT IT DOES NOT PROVE
 *
 *   - Who the person is. Whoever holds the three values can leave by that
 *     leaf, as whoever holds a key can use it.
 *   - That they were not leaned on.
 *   - That the leaf is in the tree, or was ever registered. The core looks
 *     that up itself before it asks for a proof.
 *   - That the caller, the core and the chain id are real ones. They are three
 *     numbers here. contracts/ExitRight.sol takes them from the call and not
 *     from the person asking, and that is where their meaning comes from.
 *   - That the person still wants to leave. The proof carries no date and
 *     cannot be called back. Made for the leaver's own address it is of use to
 *     nobody else. Made for the address of somebody who carries the request,
 *     it stays good in that person's hands until it is used.
 *
 * WHY THE REGISTRATION PROOF CANNOT DO THIS JOB
 *
 *   It shows knowledge of the same three values, and it has been public since
 *   the day it was sent to register(). It names no address, so any reader of
 *   the chain could send it again. This circuit differs from NINCommitment in
 *   that alone: the proof names who it was made for. It has a key of its own,
 *   and a proof made under one key does not verify under the other.
 *
 * WHAT IS LEFT OUT ON PURPOSE
 *
 *   No approval, because nobody grants an exit. No reason, no weight, no
 *   history, no charge. No nullifier and no other label: the request already
 *   names the leaf, the core already takes one exit per commitment, and a
 *   label that outlived the request would be a new way to recognise a person.
 *
 * ─────────────────────────────────────────────────────────────────────────────
 * PRIVATE INPUTS (never leave the device)
 *
 *   nin_preimage       the number as a field element, as at registration
 *   registration_salt  the salt of this community
 *   identity_secret    the secret of this community
 *
 * PUBLIC SIGNALS, in the order the verifier takes them
 *
 *   [0] identity_commitment  output, the leaf to be zeroed
 *   [1] caller               the address the request is sent from
 *   [2] core                 the address of the BeTrueCoreCore it is sent to
 *   [3] chain_id             the chain that core stands on
 *
 *   circom puts outputs first and then public inputs in the order they are
 *   declared in the template. Moving a declaration below moves a signal, and
 *   contracts/ExitRight.sol would then refuse every honest proof.
 * ═════════════════════════════════════════════════════════════════════════════
 */
template NINExitProof() {

    // ── Private inputs ───────────────────────────────────────────────────
    signal input nin_preimage;
    signal input registration_salt;
    signal input identity_secret;

    // ── Public inputs, in this order ─────────────────────────────────────
    signal input caller;
    signal input core;
    signal input chain_id;

    // ── Public output ────────────────────────────────────────────────────
    signal output identity_commitment;

    // ── The leaf, from the three values ──────────────────────────────────
    // The same two layers as NINCommitment.circom. That file holds a main
    // component of its own and cannot be included here, so the two layers are
    // written twice and have to stay equal: Step 2c of COMPILE.md compares
    // what the two circuits compute, and test/ExitProof.t.sol leaves by a leaf
    // the registration circuit made.
    component nin_hasher = Poseidon(2);
    nin_hasher.inputs[0] <== nin_preimage;
    nin_hasher.inputs[1] <== registration_salt;

    component commitment_hasher = Poseidon(2);
    commitment_hasher.inputs[0] <== nin_hasher.out;
    commitment_hasher.inputs[1] <== identity_secret;

    identity_commitment <== commitment_hasher.out;

    // ── Who the proof was made for ───────────────────────────────────────
    // Each of the three enters a constraint of its own. The squares are read
    // by nothing and mean nothing. They are here because a public input that
    // no constraint touches is one the circuit says nothing about, and in
    // Groth16 a proof could then be reused with another value in its place.
    // snarkjs adds a constraint per public input by itself today. The binding
    // is not rested on that.
    signal caller_square;
    signal core_square;
    signal chain_id_square;
    caller_square   <== caller * caller;
    core_square     <== core * core;
    chain_id_square <== chain_id * chain_id;

    // No range check on the three. The chain supplies them: two are addresses
    // and one is block.chainid, and the exported verifier refuses any public
    // signal that is not below the field order, so no value has a second form.
}

component main {public [caller, core, chain_id]} = NINExitProof();
