// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {SESSION_DILEMMAS} from "./IBeTrueCore.sol";

/*
 * ═════════════════════════════════════════════════════════════════════════════
 * BeTrueCore — IBeTrueCoreAntiCollusion.sol
 * Interface: Anti-Collusion Layer (L1)
 *
 * Author:  Farman Guliyev (Safarnur)
 * ORCID:   0009-0004-4841-594X
 * GitHub:  github.com/Dede-Qorqud/BeTrueCore
 * Version: 0.1
 * ═════════════════════════════════════════════════════════════════════════════
 *
 * PURPOSE
 * ───────
 * This interface defines the contract boundary of BeTrueCore's L1 anti-collusion
 * layer. It is implemented by Poll.sol and consumed by BeTrueCoreCore.sol.
 *
 * POSITION IN ARCHITECTURE
 * ────────────────────────
 *
 *   L0 (Identity)
 *     NINIdentityProof.circom → nullifier + ZK proof
 *         ↓
 *   L1 (Proofs) ← THIS INTERFACE
 *     NINNullifierRegistry.sol  — verifies ZK identity proof, registers nullifier
 *     Poll.sol                  — accepts encrypted messages, each with a proof
 *                                 of whose it is (NINBallotProof.circom),
 *                                 enforces time lock
 *     IBeTrueCoreAntiCollusion  — contract boundary between L1 and L2
 *         ↓
 *   L2 (Execution)
 *     BeTrueCoreCore.sol — session lifecycle
 *     VWUEngine.sol      — vote weight computation
 *
 * CORE PROPERTY — RECEIPT-FREENESS
 * ─────────────────────────────────
 * One message is one ballot: an answer to each of the session's three
 * dilemmas, silence included. A later ballot replaces the earlier one whole.
 * A participant can change their ballot before the time lock, up to
 * the per-participant cap in PollConfig.max_messages — not without bound. The
 * cap is part of this property and not a detail beside it: once it is spent,
 * the ballot standing at that moment is the final one. Only the final ballot
 * counts. No intermediate choice can serve as proof of what was chosen — all
 * intermediate states are equally plausible. Buying a STATED choice is
 * therefore pointless while the cap lasts: the seller can state anything and
 * change it afterwards. Buying the MESSAGE KEY is not — see the limit below.
 *
 *   Ballot 1 (T=0):   EncMsg(key_1, [A, silent, silent])
 *   Ballot 2 (T=30):  EncMsg(key_2, [B, silent, silent])  ← key_1 invalidated
 *   Ballot 3 (T=45):  EncMsg(key_3, [B, silent, A])       ← key_2 invalidated
 *   TIME LOCK (T=60): only [B, silent, A] via key_3 counted
 *
 * Why one ballot and not three votes. Three votes would mean three entries,
 * each in the open, and whoever stayed out of one of them would be seen to
 * have stayed silent on that dilemma. A ballot always has all three answers in
 * it, so the chain shows that a ballot came and not what it left unanswered.
 * The silence of someone who sent no ballot at all is visible as before.
 *
 * The limit of this property, stated plainly. What it hides is the content
 * of each message. What it does not hide is the diagram above: three calls
 * at T=0, T=30 and T=45, each sent from the participant's own address and
 * visible on the network before any block holds it. A coercer does not need
 * the content. "Send it while I watch, and do not come back to it" is a
 * demand he can check by looking — the absence of a later message is as
 * visible as its presence. Rotation protects what was chosen; it does not
 * protect the fact of rotating, and that is what this demand rests on.
 * The second demand it does not answer is "hand me the key". A coercer
 * holding the message key sends the last message himself, and rotation then
 * works for him exactly as it would for the participant. The literature
 * closes this with a fake key the coercer cannot tell from a real one
 * (Juels, Catalano and Jakobsson, coercion-resistant elections); no such
 * primitive is established here. What the protocol holds is therefore
 * narrower than resistance to coercion: a defector is not identified,
 * inside the protocol perimeter, provided each participant chooses once and
 * with their own key. Being watched at the moment of choosing, and handing
 * the key over, lie outside it. Audit lens B6.
 * Submitting through a third-party relayer does not remove the sender from
 * view. Under ERC-4337 the submitted object carries the originating account
 * in its `sender` field — present in the public mempool, in the on-chain
 * PackedUserOperation, and in the signed hash — so relaying moves the
 * observable identifier to the account, where it persists across sessions,
 * rather than removing it. The role that carries the cost of submission in
 * ERC-4337 has no counterpart here: a BeTrueCore participant pays nothing to
 * enter a session or to send a message. No primitive closing this is
 * established here. See the
 * note at MessagePublished below, and AUTHORITY_CHAIN.md §11. Audit lens B5.
 *
 * ERC-8281 INTEGRATION POINT (Damon Zwicker, OCP)
 * ─────────────────────────────────────────────────
 * ERC-8281 (Observation Commitment Protocol) attaches to two points:
 *
 *   L1 attachment: the VoteProof observation envelope
 *     When a participant joins a poll, ERC-8281 wraps the moment of
 *     entry with an independently verifiable commitment — without
 *     accessing BeTrueCore's private VWU inputs or protocol semantics.
 *     What it does commit to is the moment itself: this nullifier, this
 *     poll, this point in time, recorded a second time and outside our
 *     chain. That is the purpose of the envelope, and it is also the
 *     material lens B5 is about — timing and order. Neither record adds
 *     anything the join call does not already show in the open; the point
 *     worth stating is that the exposure exists in two places, so any
 *     later decision about it has to cover both.
 *
 *   L3 attachment: the two-point time-lock commitment
 *     Before lock + after reveal = two ERC-8281 commitments.
 *     Any external observer can verify the time-lock was honored.
 *
 * See: docs/MACI_ENGINEER_PACKAGE.md for full integration guide.
 * ═════════════════════════════════════════════════════════════════════════════
 */

// The most actions one participant has in a session, over all seven steps: the
// prompt, the three agenda choices and the three dilemma choices, changes of
// mind included. Poll refuses a poll that would allow more ballots than this.
uint256 constant MAX_SESSION_ACTIONS = 20;

/// @title IBeTrueCoreAntiCollusion
/// @notice Interface for BeTrueCore's L1 anti-collusion layer (Circom/Groth16 MACI pattern)
interface IBeTrueCoreAntiCollusion {

    // ══════════════════════════════════════════════════════════════════════
    // ENUMS
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Current state of a poll
    /// @dev Only two of these are ever written to storage: openPoll writes
    ///      ACTIVE, finalizePoll writes FINALIZED. PENDING and LOCKED are
    ///      never written: PENDING is the zero value, what a number reads as
    ///      before any poll was opened under it, and LOCKED is how a stored
    ///      ACTIVE reads once the session's time is over.
    ///      Reordering the members was free while nothing was deployed. Since
    ///      8.12.2026 a Poll is on OP Sepolia with stored values behind it, so
    ///      reordering now invalidates them. That installation is disposable,
    ///      see DEPLOYMENTS.md, so the cost today is one redeployment and the
    ///      cost once a community is behind it would be a migration.
    enum PollState {
        PENDING,    // no poll opened under this number yet
        ACTIVE,     // the session is running, joins and messages accepted
        LOCKED,     // the session's time is over, awaiting finalization
        FINALIZED   // result published with ZK correctness proof
    }

    // ══════════════════════════════════════════════════════════════════════
    // STRUCTS
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Encrypted message submitted by a participant
    /// @dev Stored as events only — not in contract storage.
    ///      Choice is hidden until coordinator decrypts off-chain.
    struct Message {
        /// @dev Ciphertext: the ballot, encrypted with coordinator's public key
        ///      Coordinator decrypts off-chain after time lock
        ///
        ///      The ballot is SESSION_DILEMMAS answers in the order of
        ///      dilemma_hashes, and each answer is one of three values: Option
        ///      A, Option B or silence. All of them are always present. An
        ///      unanswered dilemma is written as silence and never left out,
        ///      and every ballot has to encrypt to one and the same length:
        ///      a shorter ciphertext would say what the encryption hides. The
        ///      contract cannot check either, so both are obligations of the
        ///      application that writes the ballot. It also has to keep the
        ///      answers already given: the last ballot replaces the one before
        ///      it whole, and an answer it does not repeat becomes silence.
        ///
        ///      The field is `bytes` because a ciphertext is, not
        ///      because the content is open — a participant can place any
        ///      payload here and the chain cannot tell. The obligation is
        ///      therefore on the off-chain processing, in two parts. A
        ///      plaintext that is not such a ballot is discarded whole at
        ///      decryption and counts as no message. And no payload from this
        ///      field, decrypted or raw, is ever passed to a language model.
        ///      The first part keeps a malformed payload out of the tally. The
        ///      second keeps this field from becoming an input surface for the
        ///      L5 observation agents — which is the one exposure a closed
        ///      channel is otherwise free of, and the reason this layer is not
        ///      where the injection boundary sits. Audit lens B1.
        bytes   encrypted_data;

        /// @dev Participant's ephemeral public key for this message.
        ///      Key rotation: each new message may use a different ephemeral key.
        ///      Only the last valid key's message is counted.
        uint256[2] ephemeral_pk;
    }

    /// @notice What comes with every ballot and shows whose it is
    /// @dev Made on the participant's device by circuits/NINBallotProof.circom,
    ///      anew for each ballot. The number the proof is made for comes from
    ///      ballotHash below.
    struct ProvenBallot {
        /// @dev The label this participant entered the session under. Public
        ///      since entry. It ties the ballots of one participant in one
        ///      session together for anyone who reads the calls, and ties
        ///      nothing across sessions.
        bytes32 nullifier;

        /// @dev Poseidon(leaf, session, blinding): the leaf of this participant
        ///      in the composition tree, hidden. The state transition circuit
        ///      opens it, and has to, because the encrypted text alone could
        ///      claim anybody's leaf.
        ///
        ///      The blinding value goes inside encrypted_data. It is drawn anew
        ///      for each ballot and at full width. The leaves are public, so a
        ///      value that can be guessed gives the leaf away, and one used
        ///      twice shows two ballots to be of one person. No contract and no
        ///      circuit can check that: it is an obligation of the application.
        uint256 seat_seal;

        uint256[2]    proof_a;
        uint256[2][2] proof_b;
        uint256[2]    proof_c;
    }

    /// @notice Poll configuration set at opening
    /// @dev No times are given here. A poll keeps the hours of its session, and
    ///      openPoll reads them from the core. Two sets of hours could differ,
    ///      and either way it cost someone: a poll that outlived its session
    ///      took ballots nobody would count, and one that ended first turned
    ///      into silence the choice of whoever meant to choose later.
    struct PollConfig {
        /// @dev One 32-byte commitment to each of the three dilemma texts, in the
        ///      order the session holds them. They have to be the session's own:
        ///      openPoll compares them with the core and refuses any other.
        ///      What follows is said of each.
        ///      A 32-byte commitment to the dilemma text, taken the way
        ///      dilemmaFingerprint in IBeTrueCore.sol says. The text itself is
        ///      written by participants — it is a prompt the community
        ///      selected into the session agenda — and while the session runs
        ///      it lives off-chain, where the L5 observation agents read it.
        ///      The core publishes it with the result. That makes it the
        ///      input surface set out in docs/AUTHORITY_CHAIN.md, §13: text an
        ///      outsider can place in front of a language model by taking
        ///      part. What this field contributes is worth stating exactly: it
        ///      binds which text was in force for this poll, so a report about
        ///      the session can afterwards be checked against the text that
        ///      was actually read, and a text substituted later does not
        ///      match. It does not make the text safe to read.
        ///      Audit lens B1.
        bytes32[SESSION_DILEMMAS] dilemma_hashes;
        /// @dev Anti-spam cap PER PARTICIPANT (at most 20), counted over the
        ///      session and not per dilemma: a ballot answers all three, and
        ///      the contract does not see which answer in it changed.
        ///      Twenty is the number of actions one participant has in a
        ///      session over all seven steps — the prompt, the three agenda
        ///      choices and the three dilemma choices. Only ballots reach this
        ///      contract, so what it holds is the upper bound; the other steps
        ///      are counted by the application.
        ///      Note the second thing it caps: re-choice. Receipt-freeness
        ///      rests on being able to send a later message, and after the twentieth that ability
        ///      is gone for the rest of the window — a coercer who demands the
        ///      cap be spent in front of him leaves the participant holding a
        ///      final ballot the coercer picked, on all three dilemmas at
        ///      once. The cap is needed against spam and twenty is the number
        ///      the design set; a poll may set fewer and not more. The cost is
        ///      stated here so the trade-off is visible rather than discovered.
        ///      Audit lens B6.
        uint256 max_messages;
        uint256 coordinator_pk_x; // coordinator's ECDH public key (x)
        uint256 coordinator_pk_y; // coordinator's ECDH public key (y)
    }

    /// @notice Result published by coordinator after time lock
    /// @dev Includes ZK correctness proof — verifiable by anyone on-chain
    struct PollResult {
        uint256 poll_id;

        /// @dev VWU-weighted vote totals (scaled ×100 to match VWUEngine).
        ///      These are sums, not counts: one participant moves a sum by
        ///      their own weight. What a run of exact sums over a known roster
        ///      yields is set out once, at SessionResult in IBeTrueCore.sol, and
        ///      holds here unchanged. Audit lens B4.
        ///      One figure per dilemma, in the order of dilemma_hashes; the same
        ///      holds for the counts below.
        uint256[SESSION_DILEMMAS] weight_option_a;
        uint256[SESSION_DILEMMAS] weight_option_b;

        /// @dev Per dilemma: participants whose final ballot chose a side of it.
        ///      This figure is published — in PollFinalized and in the archive.
        ///      What it equals, restated after lens B8: those who chose Option A
        ///      or Option B. Silence is now a recorded state of its own —
        ///      Choice.SILENT in IBeTrueCore.sol, replacing the former NONE,
        ///      which meant "has not chosen yet" and published no data as if it
        ///      were data. So this figure is turnout, and the roster is turnout
        ///      plus those who stayed silent. At L2 both are published in full:
        ///      SessionResult in IBeTrueCore.sol carries a count and a sum of
        ///      weight for Option A, for Option B and for silence — the three
        ///      rows the Panorama shows beneath the roster total it carries at
        ///      its head, which is their sum and is stored nowhere. This figure
        ///      is the L1 counterpart of the first two of those counts added
        ///      together, and the two layers are not compared by any function.
        ///      Lens B4 adds what it yields beside its neighbours: the number of
        ///      ParticipantJoined events for the same poll is the number who
        ///      entered, and the difference between that and this figure is the
        ///      number who entered and chose neither side of that dilemma. Neither event
        ///      publishes that difference; subtraction does. That difference is
        ///      not the same quantity as the silence published at L2: this one
        ///      counts those who entered the poll and did not complete a choice,
        ///      while L2 counts silence against the fixed set. See
        ///      docs/AUTHORITY_CHAIN.md, §11 and §14.
        uint256[SESSION_DILEMMAS] participant_count;

        /// @dev Commitment to the full tally, all three dilemmas in one.
        ///      REQUIRED: blinded.
        ///
        ///      Compute it as the hash of the counted choices together with a
        ///      random blinding value drawn per poll. The blinding value is
        ///      never published: the coordinator retains it and reveals it only
        ///      if the tally is disputed, at which point the commitment is
        ///      recomputed and must match. Nothing is added to this struct —
        ///      what crosses on-chain is the same single hash.
        ///
        ///      Why it is required. A hash binds, but it hides only what cannot
        ///      be guessed, and what is committed to here is small: with the
        ///      roster known and the two weight sums above published, the
        ///      candidate assignments of choices to participants are few enough
        ///      to enumerate in a small community. Hashing each candidate and
        ///      comparing would then confirm which one is right. Unblinded, the
        ///      commitment stops being a seal and becomes an oracle. Blinding
        ///      removes that use and weakens the binding not at all.
        ///
        ///      Where it is enforced: nowhere on-chain. The contract cannot tell
        ///      a blinded hash from an unblinded one, so this is an obligation
        ///      on the implementation, checkable only at the moment of dispute.
        ///      It is stated here because this is where an implementer reads
        ///      what the field is. Audit lens B4.
        bytes32 tally_commitment;

        /// @dev Groth16 ZK proof that the tally is correct. Not verified on
        ///      chain yet: neither the tally circuit nor its verifier is
        ///      written, and src/Poll.sol stores this field as it arrives.
        ///      Verifier.sol belongs to the voting circuit and does not read
        ///      it. What this leaves open is at finalizePoll below.
        bytes   zk_tally_proof;
    }

    // ══════════════════════════════════════════════════════════════════════
    // EVENTS
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Emitted when a new poll is opened
    /// @dev start_time and end_time are the session's own.
    event PollOpened(
        uint256 indexed poll_id,
        bytes32[SESSION_DILEMMAS] dilemma_hashes,
        uint256 start_time,
        uint256 end_time
    );

    /// @notice Emitted when a participant joins a poll (ZK identity verified)
    /// @dev ERC-8281 L1 hook: this event is the observation envelope entry point.
    ///      The identity commitment is not emitted, and the nullifier is bound
    ///      to one poll, so nullifiers do not link a person across sessions.
    ///      What this event does not hide is the sending address: the join
    ///      transaction carries it, and one wallet reused across sessions links
    ///      those nullifiers after all. Submitting through a third-party relayer
    ///      does not close that link — under ERC-4337 the submitted object
    ///      carries the originating account in its `sender` field, so the
    ///      identifier moves to the account and persists across sessions. No
    ///      primitive closing it is established here, and no change to this
    ///      event closes it either. Note also what the nullifier is: a pseudonym
    ///      that distinguishes one participant within one poll, and under EU
    ///      data protection law a pseudonym is an identifier, not the absence
    ///      of one. It is indexed, and it reaches the permanent archive.
    ///      Indexed by poll, these events are also collected by one query,
    ///      and their number is the count of entrants — read beside
    ///      participant_count in PollFinalized; see the note there.
    ///      Audit lens B4.
    event ParticipantJoined(
        uint256 indexed poll_id,
        bytes32 indexed nullifier,    // session-specific, from NINIdentityProof
        uint256 timestamp
    );

    /// @notice Emitted for each encrypted message (vote or key rotation)
    /// @dev Choice is NOT emitted — stored in encrypted_data only.
    ///      This event is the coordinator's input for off-chain processing.
    ///      Receipt-freeness: all messages are equally plausible to observers.
    event MessagePublished(
        uint256 indexed poll_id,
        uint256         message_index,
        bytes           encrypted_data,
        uint256[2]      ephemeral_pk,
        uint256         seat_seal,
        uint256         timestamp
        // seat_seal hides the leaf the ballot belongs to and is a fresh random
        // number each time, so it neither names a participant nor shows that
        // two ballots are of one. Whoever drew the blinding value can open it,
        // and the coordinator can, who has to know the leaf in any case.
        // No participant identifier is included. That is not anonymity: the
        // message arrives in a transaction sent from the participant's own
        // address, and message_index together with timestamp gives the order
        // and the rhythm of one person's messages to anyone reading the chain.
        // A third-party relayer does not close this: under ERC-4337 the
        // submitted object carries the originating account in its `sender`
        // field, so the identifier moves to the account and persists across
        // sessions. No primitive closing it is established here, and the event
        // cannot close it either.
    );

    /// @notice Emitted when the poll is finalized with ZK correctness proof
    event PollFinalized(
        uint256 indexed poll_id,
        uint256[SESSION_DILEMMAS] weight_option_a,
        uint256[SESSION_DILEMMAS] weight_option_b,
        uint256[SESSION_DILEMMAS] participant_count,
        bytes32         tally_commitment
    );

    // ══════════════════════════════════════════════════════════════════════
    // COORDINATOR FUNCTIONS
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Open one poll for the three binary dilemmas of a session
    /// @dev Called by the coordinator. In the design that is a threshold quorum
    ///      on the Lit Protocol network, no person and no single key holder —
    ///      and that is the second trial, not today. Poll.sol lists the Lit
    ///      Protocol MPC coordinator key among the parts not implemented, so at
    ///      the first trial the role is one address, held by a human operator as
    ///      scaffolding. An interface is not to describe the later arrangement
    ///      as the present one. What the quorum is, what it costs us, and why
    ///      the requirements table marks it an external dependency: see the
    ///      note at the coordinator field in Poll.sol.
    ///      The poll closes when its session does; the hours are the core's.
    /// @param config Full poll configuration including coordinator public key
    /// @return poll_id Number of the session this poll belongs to
    function openPoll(PollConfig calldata config)
        external
        returns (uint256 poll_id);

    /// @notice Finalize a poll after the time lock
    /// @dev Called by the coordinator after processing all messages off-chain.
    ///      Publishes the result with a ZK correctness proof.
    ///      The coordinator can deny service by withholding the result. The
    ///      design refuses a false result by checking the proof on chain. That
    ///      check is not wired: src/Poll.sol stores the proof as it arrives,
    ///      so today a false result would be accepted. See the SECURITY note
    ///      at finalizePoll in that file.
    /// @param result Poll result including ZK tally proof
    function finalizePoll(PollResult calldata result) external;

    // ══════════════════════════════════════════════════════════════════════
    // PARTICIPANT FUNCTIONS
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Join a poll by proving ZK identity
    /// @dev Called once per nullifier per poll.
    ///      Verifies ZK proof via NINNullifierRegistry (Sybil prevention).
    ///      Multiple calls with the same nullifier are rejected.
    ///      ERC-8281 L1 attachment point: observation commitment is issued here.
    ///      Anyone may carry the call. The proof names no sender, so a copy sent
    ///      by a stranger enters the person who made it and gives the stranger
    ///      nothing. Who may publish is decided at publishMessage, by a proof
    ///      and not by an address. The sending address is visible either way;
    ///      see ParticipantJoined.
    /// @param poll_id         The active poll to join
    /// @param nullifier       Session-specific nullifier from NINIdentityProof circuit
    /// @param zk_proof_a      Groth16 proof element A
    /// @param zk_proof_b      Groth16 proof element B
    /// @param zk_proof_c      Groth16 proof element C
    function joinPoll(
        uint256           poll_id,
        bytes32           nullifier,
        uint256[2]    calldata zk_proof_a,
        uint256[2][2] calldata zk_proof_b,
        uint256[2]    calldata zk_proof_c
    ) external;

    /// @notice Submit an encrypted message (vote or key rotation)
    /// @dev Can be called multiple times per participant per poll, up to
    ///      max_messages — see the note there on what else that cap caps.
    ///      Each call may use a different ephemeral key (key rotation).
    ///      Only the last valid message is counted at finalization.
    ///      Choice is NOT stored in contract state — emitted as event only.
    ///      Coordinator reads events off-chain and processes after time lock.
    ///      That processing carries the obligation stated at encrypted_data: a
    ///      plaintext that is not a ballot is discarded, and no
    ///      payload from this call reaches a language model. The contract can
    ///      enforce neither, and this is where an implementer reads them.
    ///      This is the call a coercive demand acts on, in both its forms:
    ///      "send it while I watch" and "hand me the key". Neither is closed
    ///      here — see CORE PROPERTY — RECEIPT-FREENESS above. Audit lens B6.
    /// @param poll_id Active poll ID
    /// @param message Encrypted message with ephemeral public key
    /// @param proven  Whose ballot it is: the entry label, the seal and a proof
    ///                made for ballotHash(poll_id, its number, message)
    function publishMessage(
        uint256               poll_id,
        Message      calldata message,
        ProvenBallot calldata proven
    ) external;

    /// @notice The number a ballot's proof is made for
    /// @param ballot_number 1 for this participant's first ballot of the session
    function ballotHash(
        uint256          poll_id,
        uint256          ballot_number,
        Message calldata message
    ) external view returns (uint256);

    // ══════════════════════════════════════════════════════════════════════
    // VIEW FUNCTIONS
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Check whether a poll is currently accepting messages
    function isPollActive(uint256 poll_id) external view returns (bool);

    /// @notice Get the current state of a poll
    /// @dev Derived, not read straight off storage: a stored ACTIVE reads as
    ///      LOCKED once the session's time is over. See the note on PollState.
    function getPollState(uint256 poll_id) external view returns (PollState);

    /// @notice Get the total number of messages published in a poll
    /// @dev Used by coordinator to know when all messages are indexed.
    ///      Also a live aggregate for anyone else: read against the number of
    ///      entrants it gives the average depth of key rotation in the poll,
    ///      and read across polls it gives how that depth changes over time.
    ///      Rotation depth is the behaviour receipt-freeness rests on, so its
    ///      public average is worth naming here rather than left to be noticed.
    ///      Audit lens B4.
    function getMessageCount(uint256 poll_id) external view returns (uint256);

    /// @notice Check whether a participant has joined a poll
    /// @dev Keyed by nullifier, so no name and no address is involved. It is
    ///      still a membership check: anyone holding a nullifier learns whether
    ///      its owner took part in this poll. The nullifier is already public
    ///      in ParticipantJoined, so this getter discloses nothing the log does
    ///      not — and it removes nothing either.
    function hasJoined(
        uint256 poll_id,
        bytes32 nullifier
    ) external view returns (bool);
}
