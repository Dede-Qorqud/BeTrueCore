// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./IBeTrueCoreAntiCollusion.sol";
import {IBeTrueCore, SESSION_DILEMMAS} from "./IBeTrueCore.sol";

/*
 * ═════════════════════════════════════════════════════════════════════════════
 * BeTrueCore — Poll.sol
 * Implementation: Anti-Collusion Poll Contract (L1 stub)
 *
 * Author:  Farman Guliyev (Safarnur)
 * ORCID:   0009-0004-4841-594X
 * GitHub:  github.com/Dede-Qorqud/BeTrueCore
 * Version: 0.1 — MVP Stub
 * ═════════════════════════════════════════════════════════════════════════════
 *
 * STUB NOTICE
 * ───────────
 * This is a functional stub for MVP and testnet deployment.
 * It implements the full interface contract (IBeTrueCoreAntiCollusion)
 * and enforces all critical invariants:
 *   - ZK identity verification via NINNullifierRegistry
 *   - A proof on every ballot, so that a copied entry is worth nothing to
 *     whoever copied it
 *   - Time lock enforcement
  *   - Receipt-freeness of message CONTENT (choice not stored on-chain) —
 *     for the limit of this property see RECEIPT-FREENESS GUARANTEE — AND
 *     ITS LIMIT below
 *   - Key rotation (multiple messages per participant allowed, up to
 *     max_messages)
 *   - Coordinator-only finalization
 *
 * What is NOT yet implemented (Phase 2):
 *   - Full MACI message tree (Merkle accumulator of messages)
 *   - On-chain ZK tally proof verification via Verifier.sol
 *   - Lit Protocol MPC coordinator key integration
 *   - ERC-8281 observation commitment calls
 *
 * ARCHITECTURE POSITION
 * ─────────────────────
 *
 *   NINIdentityProof.circom
 *           ↓
 *   NINNullifierRegistry.verifyAndRegister()   ← called in joinPoll()
 *           ↓
 *   NINBallotProof.circom                      ← one proof for each ballot
 *           ↓
 *   Poll.publishMessage()                      ← encrypted ballot (event only)
 *           ↓ [time lock]
 *   Coordinator decrypts off-chain
 *   Coordinator tallies with VWU weights
 *   Coordinator generates ZK tally proof
 *           ↓
 *   Poll.finalizePoll()                          ← result + proof on-chain
 *           ↓
 *   BeTrueCoreCore.finalizeSession()             ← collective decision recorded
 *           ↓
 *   BeTrueCoreCore.applySessionParticipation()   ← per-participant contribution
 *           ↓
 *   VWUEngine.updateVWU()
 *
 * ERC-8281 INTEGRATION (Damon Zwicker, OCP) — PHASE 2
 * ─────────────────────────────────────────────────────
 * Two integration points are marked with TODO(ERC-8281):
 *
 *   1. In joinPoll(): L1 observation envelope
 *      When a participant joins, ERC-8281 issues an independently verifiable
 *      commitment to the fact that this nullifier entered this poll.
 *      Does not access private data.
 *
 *   2. In finalizePoll(): L3 two-point time-lock commitment
 *      ERC-8281 records the before/after commitment pair surrounding
 *      the Lit Protocol time-lock reveal. External verifiers can confirm
 *      the time-lock was honored without trusting BeTrueCore infrastructure.
 *
 * RECEIPT-FREENESS GUARANTEE — AND ITS LIMIT
 * ──────────────────────────────────────────
 * Encrypted messages are emitted as events — never stored in contract state.
 * The coordinator reads events off-chain. The guarantee covers the content
 * of a message: an observer cannot tell what choice it encodes, nor whether
 * it is the final one or an intermediate key rotation.
 *
 * It does not cover the sender. Every call here arrives from an address,
 * visible on the peer-to-peer network before any block holds it, and kept in
 * the chain's history afterwards. This contract no longer reads that address:
 * since 26 December 2026 a ballot is known by the label its sender entered
 * under and by a proof. The label stands in the arguments of every ballot, so
 * the ballots of one label are seen to belong together, and whoever knows
 * whose label it is sees how many ballots that person sent and when. The
 * content stays hidden, the act of rotating does not.
 *
 * One poll carries all three dilemmas of a session, and one message answers
 * all three, silence included. The observer therefore does not learn which
 * dilemma a message was sent for, nor that one was passed over. That holds as
 * long as every ballot encrypts to one length, which this contract cannot
 * check; see Message in IBeTrueCoreAntiCollusion.sol.
 *
 * Removing the sender from view means having somebody else carry the calls.
 * Nothing in this file stands in the way of that any more: either call may
 * come from any address. What is still missing is a carrier that does not
 * itself name the sender. AUTHORITY_CHAIN.md §11, audit lens B5.
 *
 * Nor does it cover a coercer who holds the message key. Rotation answers
 * "show me what you chose"; it does not answer "hand me the key", because
 * the holder of the key sends the last message himself and rotation then
 * works for him as it would for the participant. Closing that needs a fake
 * key indistinguishable from a real one, and no such primitive is
 * established here. The guarantee is therefore narrower than resistance to
 * coercion: a defector is not identified, inside the protocol perimeter,
 * provided each participant chooses once and with their own key. Stated in
 * full at CORE PROPERTY — RECEIPT-FREENESS in IBeTrueCoreAntiCollusion.sol.
 * Audit lens B6.
 * ═════════════════════════════════════════════════════════════════════════════
 */

/// @notice Minimal interface for NINNullifierRegistry
/// @dev Only the functions Poll.sol needs
///      The registry is the only place a label is spent and the only place it
///      is looked up. Poll kept a second list of its own until 26 December 2026,
///      and the core a third.
interface ININNullifierRegistry {
    function verifyAndRegister(
        uint256           sessionId,
        bytes32           nullifier,
        uint256[2]    calldata zkProof_a,
        uint256[2][2] calldata zkProof_b,
        uint256[2]    calldata zkProof_c
    ) external returns (bool);

    function isNullifierUsed(
        uint256 sessionId,
        bytes32 nullifier
    ) external view returns (bool);
}

/// @notice The verifier snarkjs exported for circuits/NINBallotProof.circom
/// @dev Four public signals, outputs first:
///        [0] nullifier           the label this person entered under
///        [1] seat_seal           the leaf, hidden
///        [2] external_nullifier  the session number, which is the poll's
///        [3] ballot_hash         what ballotHash below returns
///      The order is the circuit's. test/BallotProof.t.sol holds it.
interface IBallotProofVerifier {
    function verifyProof(
        uint256[2]    calldata _pA,
        uint256[2][2] calldata _pB,
        uint256[2]    calldata _pC,
        uint256[4]    calldata _pubSignals
    ) external view returns (bool);
}

/// @notice The two reads Poll.sol makes of the core
/// @dev A poll belongs to a session. It takes the session's number for its own
///      and is held to the session's dilemmas, and it writes nothing back.
interface ISessionSource {
    function getSessionCount() external view returns (uint256);

    function getSession(
        uint256 session_id
    ) external view returns (IBeTrueCore.Session memory);
}

/// @title Poll
/// @notice BeTrueCore anti-collusion poll contract — L1 MVP stub
/// @dev Implements IBeTrueCoreAntiCollusion
contract Poll is IBeTrueCoreAntiCollusion {

    // ══════════════════════════════════════════════════════════════════════
    // STATE
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Connected ZK identity registry
    ININNullifierRegistry public immutable nullifierRegistry;

    /// @notice Checks the proof that comes with every ballot
    /// @dev Fixed at deployment, with no setter: whoever held one could point
    ///      this contract at a verifier that accepts anything.
    IBallotProofVerifier public immutable ballotVerifier;

    /// @notice The core whose sessions these polls belong to
    /// @dev Fixed at deployment, with no setter. Whoever could repoint it could
    ///      open a poll against sessions of another contract.
    ISessionSource public immutable core;

    /// @notice Anti-collusion coordinator address
    /// @dev In production this is not a person and not a single key holder:
    ///      it is a threshold quorum on the Lit Protocol network. Verified
    ///      against Lit's own documentation on 16.10.2026:
    ///        - the key is produced by distributed key generation and "no one
    ///          party ever holds the entire key"; it is never exposed to any
    ///          single node or to the requesting client
    ///        - "all operations require participation from more than
    ///          two-thirds of the network"; the threshold is a network-wide
    ///          setting, not something this project configures
    ///        - the node set is Lit's own; an application cannot choose its
    ///          holders, and the rules by which a standby operator becomes
    ///          active after the genesis set are not stated in those docs
    ///      So the decryption role is held by an outside network under a
    ///      two-thirds rule. That is what removes any single holder — and it
    ///      is also why the matching row of the requirements table carries
    ///      external dependency rather than documented primitive. Liveness
    ///      follows the same dependency: if more than a third of the network
    ///      is unreachable, no session is decrypted and none is closed.
    ///
    ///      THE ROLE IS TEMPORARY — stated here once for the whole package.
    ///      The other files point at this block rather than restating it:
    ///      BeTrueCoreCore.sol (maciCoordinator), NINNullifierRegistry.sol,
    ///      VWUEngine.sol, EthicalMatrix.sol, HarmonyAgent.sol,
    ///      docs/L5_MANAGED_AGENTS.md.
    ///      The coordinator is not an office above participants. It is an
    ///      executive function that the community holds, and it is meant to
    ///      dissolve over the three trials of the pilot:
    ///        Trial 1 — a person performs the function with mathematical
    ///                  support;
    ///        Trial 2 — the mathematics becomes the operator;
    ///        Trial 3 — the community governs through the protocol itself.
    ///      Until Trial 3 the function is held by an address, so the role has
    ///      to be passable without redeploying and without anyone standing
    ///      above it. How it passes: COORDINATOR HANDOVER at the end of this
    ///      file — two steps, through the acting coordinator alone. What the
    ///      code does not establish is that the holder is the community: an
    ///      address is an address, and the correspondence is organisational.
    ///      Name it as organisational wherever the claim is made. See
    ///      docs/AUTHORITY_CHAIN.md, §14.
    address public coordinator;

    /// @notice Address that deployed this contract
    /// @dev A deployment role, not a standing office, and not the opener of
    ///      polls — openPoll is behind onlyCoordinator. It holds no power at
    ///      all in this file: it does not open polls, does not finalize them,
    ///      and since lens B8 it can no longer replace the coordinator either.
    ///      The field is kept as a record of who deployed, nothing more.
    ///      BeTrueCore has no owner over participants: the coordinator and
    ///      the operator are the community itself.
    ///      Why the power was removed (audit lens B8). setCoordinator used to
    ///      stand behind this address, so one key outside the community could
    ///      hand the decryption role to anyone, at any moment, including
    ///      during an open poll. That is a role above the coordinator, and
    ///      the same objection applies to it as to opening polls: replacing
    ///      the holder of the decryption role at L1 and replacing it at L2 are
    ///      one act and cannot stand behind two different roles.
    address public deployer;

    /// @notice How many polls were opened
    /// @dev Not the number of the last poll. A poll takes the number of its
    ///      session, and a session may be finished without a poll.
    uint256 private pollCounter;

    /// @notice Poll configurations
    mapping(uint256 => PollConfig) private polls;

    /// @notice When each poll closes: the end of its session
    /// @dev Copied from the core by openPoll. The core fixes that time when the
    ///      session opens and has no function that moves it, so the copy cannot
    ///      come to differ. There is no opening time beside it, because a poll
    ///      can only be opened while its session is already running.
    mapping(uint256 => uint256) private pollEnds;

    /// @notice Poll states
    mapping(uint256 => PollState) private pollStates;

    /// @notice Poll results (set at finalization)
    mapping(uint256 => PollResult) private pollResults;

    /// @notice Message counts per poll
    mapping(uint256 => uint256) private messageCounts;

    /// @notice Ballots sent under each entry label within a poll
    /// @dev The limit belongs to each participant, not to the poll as a whole.
    ///      A poll-wide limit means the first to arrive can exhaust the budget
    ///      of everyone else — key rotation would become first-come-first-served.
    ///
    ///      Keyed by the label and not by the sending address. Until 26 December
    ///      2026 it was the address, and then whoever sent a copied entry first
    ///      held the seat and the ballots with it. Nobody but the holder of the
    ///      secret can move a count here, because every ballot is proved.
    ///
    ///      It is also the number of the last ballot, and the next one has to
    ///      be proved for the number after it. That is what stops an old ballot
    ///      from being sent again on top of a newer one.
    ///
    ///      There is no getter, on purpose. The application knows how many
    ///      ballots it sent. A public one would answer a coercer's question
    ///      without his having to read a single call.
    mapping(uint256 => mapping(bytes32 => uint256)) private ballotsUnder;

    /// @notice Join counts per poll
    /// @dev Not public. The count rises by one per joinPoll transaction, and
    ///      that transaction carries the participant's address: a public
    ///      counter hands an observer the join order of a poll, address by
    ///      address. The coordinator reads it; the crowd does not.
    mapping(uint256 => uint256) private joinCounts;

    /// @notice Join count for a poll — coordinator only
    function getJoinCount(uint256 poll_id)
        external view onlyCoordinator returns (uint256)
    {
        return joinCounts[poll_id];
    }

    // ══════════════════════════════════════════════════════════════════════
    // ERRORS
    // ══════════════════════════════════════════════════════════════════════

    error OnlyCoordinator();
    error NotProposedCoordinator();
    error PollNotActive(uint256 poll_id);
    error PollNotLocked(uint256 poll_id);
    error PollNotFound(uint256 poll_id);
    error PollAlreadyFinalized(uint256 poll_id);
    error NotJoined(uint256 poll_id);
    error InvalidBallotProof(uint256 poll_id);
    error MessageLimitReached(uint256 poll_id);
    error InvalidPollConfig();
    error NoOpenSession();
    error PollAlreadyOpened(uint256 poll_id);
    error NotTheSessionDilemma(uint256 poll_id, uint256 dilemma);
    error ZKVerificationFailed();

    // ══════════════════════════════════════════════════════════════════════
    // CONSTRUCTOR
    // ══════════════════════════════════════════════════════════════════════

    /// @param _nullifierRegistry Address of the deployed NINNullifierRegistry
    /// @param _coordinator       Anti-collusion coordinator address
    /// @param _core              Address of the deployed BeTrueCoreCore
    /// @param _ballotVerifier    Address of the deployed BallotProofVerifier
    constructor(
        address _nullifierRegistry,
        address _coordinator,
        address _core,
        address _ballotVerifier
    ) {
        require(_nullifierRegistry != address(0), "Registry: zero address");
        require(_coordinator       != address(0), "Coordinator: zero address");
        require(_core              != address(0), "Core: zero address");
        require(_ballotVerifier.code.length != 0, "No ballot verifier at this address");

        nullifierRegistry = ININNullifierRegistry(_nullifierRegistry);
        core              = ISessionSource(_core);
        ballotVerifier    = IBallotProofVerifier(_ballotVerifier);
        coordinator       = _coordinator;
        deployer          = msg.sender;
    }

    // ══════════════════════════════════════════════════════════════════════
    // MODIFIERS
    // ══════════════════════════════════════════════════════════════════════

     modifier onlyCoordinator() {
        if (msg.sender != coordinator) revert OnlyCoordinator();
        _;
    }

    /// @dev The poll accepts joins and messages from openPoll until the end of
    ///      its session, and not a second longer.
    modifier whenActive(uint256 poll_id) {
        if (pollStates[poll_id] != PollState.ACTIVE ||
            block.timestamp >= pollEnds[poll_id])
        {
            revert PollNotActive(poll_id);
        }
        _;
    }

    // ══════════════════════════════════════════════════════════════════════
    // COORDINATOR — OPEN POLL
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Open one poll for the three dilemmas of a session
    /// @dev Only coordinator can open polls.
    ///      The session comes first: openSession in the core, then this. The
    ///      poll takes the number of that session, so one number stands for
    ///      both here, in the registry and in the circuit, and a session has at
    ///      most one poll. It keeps the session's hours too: it closes when the
    ///      session does, and no other time can be given. What the contract
    ///      cannot hold is the start. Ballots are accepted from this call on,
    ///      so it has to follow openSession at once, or the session loses the
    ///      time in between.
    ///      Coordinator's public key is stored for participant encryption.
    function openPoll(PollConfig calldata config)
        external
        override
        onlyCoordinator
        returns (uint256 poll_id)
    {
        // All three or none: a poll missing one dilemma is not the session's.
        for (uint256 d = 0; d < SESSION_DILEMMAS; d++) {
            if (config.dilemma_hashes[d] == bytes32(0)) revert InvalidPollConfig();
        }
        // A cap of zero opens a poll nobody can vote in: publishMessage
        // compares the sender's count against this value, and zero makes the
        // very first message fail. The poll looks alive — joins are accepted —
        // and is not, which is only discovered by trying to vote.
        // The coordinator's public key is not validated here, deliberately: a
        // wrong but non-zero key is indistinguishable from a right one to this
        // contract, so a zero check would catch one case out of many and
        // suggest the rest were covered.
        if (config.max_messages == 0)             revert InvalidPollConfig();
        // And no poll allows more than a session does. The contract sees the
        // ballots alone; the prompt and the agenda choices spend the same
        // twenty and are counted by the application.
        if (config.max_messages > MAX_SESSION_ACTIONS) revert InvalidPollConfig();

        // The poll belongs to the session the core has open now. The core
        // counts sessions from one and keeps one open at a time, so the last
        // number is the one. A session past its time has nothing left to vote
        // in, whether or not its result is out.
        poll_id = core.getSessionCount();
        IBeTrueCore.Session memory session = core.getSession(poll_id);
        if (block.timestamp >= session.end_time) revert NoOpenSession();

        // PENDING is the zero value and is never written, so any other state
        // means this session already has its poll.
        if (pollStates[poll_id] != PollState.PENDING) {
            revert PollAlreadyOpened(poll_id);
        }

        // The same three dilemmas, in the same order. Without this the people
        // could answer one question while the session records another.
        for (uint256 d = 0; d < SESSION_DILEMMAS; d++) {
            if (config.dilemma_hashes[d] != session.dilemma_hashes[d]) {
                revert NotTheSessionDilemma(poll_id, d);
            }
        }

        pollCounter++;

        polls[poll_id]      = config;
        pollEnds[poll_id]   = session.end_time;
        pollStates[poll_id] = PollState.ACTIVE;

        emit PollOpened(
            poll_id,
            config.dilemma_hashes,
            session.start_time,
            session.end_time
        );
    }

    // ══════════════════════════════════════════════════════════════════════
    // PARTICIPANT — JOIN POLL
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Join a poll by proving ZK identity
    /// @dev Verifies the Groth16 proof via NINNullifierRegistry.
    ///      One join per nullifier per poll (Sybil prevention), and the
    ///      registry is what refuses the second one.
    ///
    ///      The proof is not bound to the sender, and that is now harmless. The
    ///      arguments of this call are a bearer paper: they travel across the
    ///      network in the open before reaching a block, and whoever copies them
    ///      can send them first. What that does is enter the person the proof
    ///      was made by. The sender gets nothing for himself, because no address
    ///      is recorded here and publishMessage asks every ballot for a proof
    ///      that only the holder of the secret can make.
    ///
    ///      Until 26 December 2026 the sending address was recorded, and it was
    ///      the address that could publish. A copied entry then took the seat:
    ///      the stranger voted and the participant was turned away. The count of
    ///      participants still agreed, the set of them did not.
    ///
    ///      For the application this means one thing. When this call is refused
    ///      with NullifierAlreadyUsed, the participant is in, whoever carried
    ///      the call. Go on to the ballot.
    ///
    ///      A coercer who demands the arguments of this call — "prove to me that
    ///      you entered" — can still send them himself, and learns the label by
    ///      it. He does not get the right to publish. What he can do with the
    ///      label is stated at publishMessage.
    ///
    ///      The sending address is not a public signal of either circuit. It
    ///      would have stopped the theft too, at the price of fixing the address
    ///      in place for good, and the sender is still to be taken out of view.
    ///
    ///      TODO(ERC-8281): After successful join, call ERC-8281 to issue
    ///      an L1 observation commitment envelope:
    ///        erc8281.commitObservation(poll_id, nullifier, block.timestamp)
    ///      This creates an independently verifiable record of entry
    ///      without exposing any private data.
    function joinPoll(
        uint256           poll_id,
        bytes32           nullifier,
        uint256[2]    calldata zk_proof_a,
        uint256[2][2] calldata zk_proof_b,
        uint256[2]    calldata zk_proof_c
    )
        external
        override
        whenActive(poll_id)
    {
        // Verify ZK identity proof via NINNullifierRegistry
        // Checks: Merkle membership + nullifier freshness
        // Uses poll_id as the external_nullifier (session ID in the circuit)
        bool verified = nullifierRegistry.verifyAndRegister(
            poll_id,
            nullifier,
            zk_proof_a,
            zk_proof_b,
            zk_proof_c
        );

        if (!verified) revert ZKVerificationFailed();

        // Nothing is recorded here about who sent the call. The label is spent
        // in the registry, and every ballot proves that it is its own.
        // What an observer still sees is both side by side: the nullifier in
        // the arguments and an address on the envelope, visible before the
        // block. The nullifier does not link a person across polls, but one
        // wallet used in several polls links its own nullifiers to each other.
        joinCounts[poll_id]++;

        emit ParticipantJoined(
            poll_id,
            nullifier,
            block.timestamp
            // identity_commitment NOT emitted — the log names no one; the
            // sender's address still does
        );
    }

    // ══════════════════════════════════════════════════════════════════════
    // PARTICIPANT — PUBLISH MESSAGE (vote or key rotation)
    // ══════════════════════════════════════════════════════════════════════

    /// @notice What the proof of a ballot is made for
    /// @dev The one place that says how this number is taken. The application
    ///      asks for it here and proves the answer, so the two cannot drift.
    ///
    ///      It covers everything that would make a copy useful somewhere else:
    ///      the chain, this contract, the session, the number of the ballot and
    ///      the whole message. The last eight bits are dropped so that the value
    ///      always fits the field of the circuit and has one form only.
    /// @param poll_id       The session's number
    /// @param ballot_number 1 for the first ballot of this participant in this
    ///                      session, then one more each time
    /// @param message       The ballot exactly as it will be sent
    function ballotHash(
        uint256          poll_id,
        uint256          ballot_number,
        Message calldata message
    ) public view override returns (uint256) {
        return uint256(keccak256(abi.encode(
            block.chainid,
            address(this),
            poll_id,
            ballot_number,
            message
        ))) >> 8;
    }

    /// @notice Submit an encrypted message — a ballot, or a key rotation
    /// @dev Can be called multiple times by the same participant.
    ///      Each call carries the whole ballot, all three dilemmas, and
    ///      replaces the previous one whole (key rotation).
    ///      The coordinator processes all messages off-chain after the time lock
    ///      and uses only the last valid key's message.
    ///
    ///      WHOSE BALLOT IT IS. Not the sender's, because the sender is not
    ///      asked. The proof shows that whoever made it knows the secret behind
    ///      the label that entered, and that it was made for this ballot under
    ///      this number. A copy sent by somebody else therefore delivers the
    ///      same ballot of the same person, once.
    ///
    ///      THE SEAL. seat_seal hides the leaf this ballot belongs to and is
    ///      what the state transition circuit opens. See ProvenBallot in
    ///      IBeTrueCoreAntiCollusion.sol.
    ///
    ///      RECEIPT-FREENESS — what it covers and what it does not:
    ///      - encrypted_data is emitted as an event, never stored in state;
    ///        it is still a public argument of this call, visible on the
    ///        network before the block and kept in the chain's history
    ///      - An observer cannot determine the choice, nor whether this ballot
    ///        is a valid one. This contract does not know either and must not
    ///        say anything about it
    ///      - A coercer who demands "proof" of a choice receives a message
    ///        that may have been replaced or may count for nothing. What is not
    ///        hidden from whoever knows this person's label is how many ballots
    ///        came under it and when. "Send nothing more" can be checked by
    ///        looking. The content of a rotation is protected; the fact of
    ///        rotating is not. See the limit stated in the file header.
    ///
    ///      GAS NOTE: the check of the proof is most of the cost of this call.
    ///      The measured figure is in docs/MACI_ENGINEER_PACKAGE.md, Known
    ///      Constraints.
    function publishMessage(
        uint256               poll_id,
        Message      calldata message,
        ProvenBallot calldata proven
    )
        external
        override
        whenActive(poll_id)
    {
        // Guard: the label has to have entered this session. Entry is where
        // membership was proved, so without this line a ballot would only show
        // that its sender knows some secret.
        if (!nullifierRegistry.isNullifierUsed(poll_id, proven.nullifier)) {
            revert NotJoined(poll_id);
        }

        // Anti-spam: the limit is per participant, not per poll, and it is one
        // for all three dilemmas: a ballot does not say which answer changed.
        // Once spent it is spent for good. A coercer who makes the participant
        // spend the cap in his presence has closed re-choice for the rest of
        // the window and keeps the choice he picked. The cap is needed against
        // spam; this is its price. The number was set by the design, twenty
        // actions a session, with that price in view. Audit lens B6.
        uint256 sent = ballotsUnder[poll_id][proven.nullifier];
        if (sent >= polls[poll_id].max_messages) {
            revert MessageLimitReached(poll_id);
        }

        // Guard: the proof. The hash is computed here from the call itself and
        // never taken from the sender, so a proof made for another ballot,
        // another number, another session or another chain does not fit.
        uint256[4] memory signals = [
            uint256(proven.nullifier),
            proven.seat_seal,
            poll_id,
            ballotHash(poll_id, sent + 1, message)
        ];
        if (!ballotVerifier.verifyProof(
                proven.proof_a, proven.proof_b, proven.proof_c, signals))
        {
            revert InvalidBallotProof(poll_id);
        }

        ballotsUnder[poll_id][proven.nullifier] = sent + 1;

        uint256 msg_index = messageCounts[poll_id];
        messageCounts[poll_id]++;

        // Emit message as event — NOT stored in contract state
        // Coordinator reads events off-chain after time lock
        // Choice remains hidden until coordinator decrypts
        emit MessagePublished(
            poll_id,
            msg_index,
            message.encrypted_data,
            message.ephemeral_pk,
            proven.seat_seal,
            block.timestamp
            // The label is NOT emitted. It stands in the arguments of the call,
            // and there is no reason to write into the archive which ballots
            // belong together. See the limit stated in the file header
        );
    }

    // ══════════════════════════════════════════════════════════════════════
    // COORDINATOR — FINALIZE POLL
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Finalize poll after time lock with ZK correctness proof
    /// @dev Called by coordinator after:
    ///   1. Reading all MessagePublished events
    ///   2. Decrypting messages with coordinator key
    ///   3. Applying key rotation (keeping last valid message per participant)
    ///   4. Tallying VWU-weighted results
    ///   5. Generating Groth16 ZK tally proof
    ///
    ///   SECURITY, as this file stands. The coordinator can deny service by
    ///   refusing to finalize. It can also publish a tally this contract does
    ///   not check: result.zk_tally_proof is accepted without verification,
    ///   which is the Phase 2 item at the end of this block and in the STUB
    ///   NOTICE at the head of the file. Until that verification is wired, an
    ///   integrity attack is not converted into an availability attack. It
    ///   stays an integrity attack.
    ///   What bounds a result today is arithmetic one level up.
    ///   BeTrueCoreCore.finalizeSession requires the three rows to account for
    ///   the roster the session fixed when it opened, and its own note says
    ///   what that is worth: a result built on false rows still passes.
    ///
    ///   TODO(ERC-8281): Before emitting PollFinalized, call ERC-8281 to issue
    ///   the L3 two-point time-lock commitment (reveal point):
    ///     erc8281.commitReveal(poll_id, result.tally_commitment, block.timestamp)
    ///   This closes the before/after envelope opened at the Lit Protocol lock.
    ///   External verifiers can confirm the time-lock was honored.
    ///
    ///   TODO(Phase 2): Verify result.zk_tally_proof on-chain via Verifier.sol
    ///   Currently accepted without on-chain ZK verification (stub limitation).
    function finalizePoll(PollResult calldata result)
        external
        override
        onlyCoordinator
    {
        uint256 poll_id = result.poll_id;

        // Guard: cannot finalize an already-finalized poll
        if (pollStates[poll_id] == PollState.FINALIZED) {
            revert PollAlreadyFinalized(poll_id);
        }

        // Guard: the poll has to have been opened. Storage holds ACTIVE or
        // FINALIZED and nothing else, so PENDING here means no openPoll ever
        // ran for this id. Without this check an unknown id reads its end as
        // zero, the time lock below passes at once, and the coordinator can
        // publish a result for a poll that never existed — weights, a
        // participant count and a tally commitment, emitted and archived like
        // any other. BeTrueCoreCore.finalizeSession has the same guard as a
        // modifier; this file had none. Audit lens B8.
        if (pollStates[poll_id] != PollState.ACTIVE) {
            revert PollNotFound(poll_id);
        }

        // Guard: time lock must have been reached
        if (block.timestamp < pollEnds[poll_id]) {
            revert PollNotLocked(poll_id);
        }

        // TODO(Phase 2): Verify ZK tally proof on-chain
        // require(verifier.verifyTallyProof(result.zk_tally_proof, ...), "Invalid tally proof");

        // Store result and advance state
        pollResults[poll_id] = result;
        pollStates[poll_id]  = PollState.FINALIZED;

        emit PollFinalized(
            poll_id,
            result.weight_option_a,
            result.weight_option_b,
            result.participant_count,
            result.tally_commitment
        );
    }

    // ══════════════════════════════════════════════════════════════════════
    // VIEW FUNCTIONS
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Check whether a poll is currently accepting messages
    /// @dev Must agree with whenActive.
    function isPollActive(uint256 poll_id)
        external view override
        returns (bool)
    {
        return pollStates[poll_id] == PollState.ACTIVE &&
               block.timestamp < pollEnds[poll_id];
    }

    /// @notice Get the current state of a poll
    /// @dev The end of the session is derived here, so this answer agrees with
    ///      whenActive and isPollActive. Storage only ever holds ACTIVE or
    ///      FINALIZED.
    function getPollState(uint256 poll_id)
        external view override
        returns (PollState)
    {
        // The session's time is over: locked, awaiting finalization.
        if (pollStates[poll_id] == PollState.ACTIVE &&
            block.timestamp >= pollEnds[poll_id])
        {
            return PollState.LOCKED;
        }
        return pollStates[poll_id];
    }

    /// @notice Get total messages published in a poll
    function getMessageCount(uint256 poll_id)
        external view override
        returns (uint256)
    {
        return messageCounts[poll_id];
    }

    /// @notice Check whether a nullifier has already joined this poll
    /// @dev Asked of the registry. No list is kept here.
    function hasJoined(uint256 poll_id, bytes32 nullifier)
        external view override
        returns (bool)
    {
        return nullifierRegistry.isNullifierUsed(poll_id, nullifier);
    }

    /// @notice Get poll result (only after finalization)
    function getPollResult(uint256 poll_id)
        external view
        returns (PollResult memory)
    {
        require(
            pollStates[poll_id] == PollState.FINALIZED,
            "Poll not finalized"
        );
        return pollResults[poll_id];
    }

    /// @notice Get poll configuration
    function getPollConfig(uint256 poll_id)
        external view
        returns (PollConfig memory)
    {
        return polls[poll_id];
    }

    // ══════════════════════════════════════════════════════════════════════
    // COORDINATOR HANDOVER
    //
    // Two steps on purpose, and the same shape as in the other four files: the
    // acting coordinator names a successor, and the successor takes the role
    // by its own call, which is how it shows it holds the key. A one-step
    // setter would hand the decryption role to a mistyped address with no way
    // back. Naming a different address replaces an unaccepted proposal; there
    // is no separate cancel.
    //
    // The cost, stated rather than hidden: if the coordinator's key is lost,
    // nothing in this file moves the role, and reaching it means redeploying
    // this contract. No address outside the role is given a way round that,
    // because such a way is itself the capture surface this lens looks for.
    //
    // A handover during an open poll. Nothing here blocks one, and finalizePoll
    // checks the current holder only, so a poll opened by the previous
    // coordinator is closable by the successor — a poll must not become
    // unclosable because the role moved. What the code cannot ensure is that
    // the successor can decrypt it: the decryption key belongs to a threshold
    // quorum on an outside network, and matching that quorum to the new
    // address is organisational, not a property of this contract. Both events
    // carry pollCounter, so the archive shows where in the run of polls the
    // role changed hands. Power stays with the role; what is removed is the
    // silence. Audit lenses B5 and B8; see docs/AUTHORITY_CHAIN.md, §14.
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Address named to take over the coordinator role, not yet in force
    address public pendingCoordinator;

    /// @notice The acting coordinator named a successor. Nothing has moved yet.
    event CoordinatorHandoverProposed(
        address indexed proposed,
        uint256 poll_counter
    );

    /// @notice The role passed. poll_counter fixes where in the run of polls
    ///         it happened; it is not a poll id.
    event CoordinatorTransferred(
        address indexed previous,
        address indexed current,
        uint256 poll_counter
    );

    /// @notice Name the address that may take over the coordinator role
    function proposeCoordinator(address proposed) external onlyCoordinator {
        require(proposed != address(0), "Zero address");
        require(proposed != coordinator, "Already coordinator");

        pendingCoordinator = proposed;
        emit CoordinatorHandoverProposed(proposed, pollCounter);
    }

    /// @notice Take over the coordinator role, called by the named address
    function acceptCoordinator() external {
        if (msg.sender != pendingCoordinator) revert NotProposedCoordinator();

        address previous   = coordinator;
        coordinator        = msg.sender;
        pendingCoordinator = address(0);

        emit CoordinatorTransferred(previous, msg.sender, pollCounter);
    }
}
