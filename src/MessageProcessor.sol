// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/*
 * ═════════════════════════════════════════════════════════════════════════════
 * BeTrueCore — MessageProcessor.sol
 * Session state tree, and the verified transition over it
 *
 * Author:  Farman Guliyev (Safarnur)
 * ORCID:   0009-0004-4841-594X
 * GitHub:  github.com/Dede-Qorqud/BeTrueCore
 * Version: 0.1 — skeleton, named places marked
 * ═════════════════════════════════════════════════════════════════════════════
 *
 * WHAT THIS CONTRACT IS FOR
 * ─────────────────────────
 * Requirement 2 of docs/MACI_ENGINEER_PACKAGE.md says a message must be bound
 * to its state leaf before it can be marked invalid. Until now there was no
 * state leaf to bind to. The leaf of the composition tree carries one value,
 * the identity commitment; the weight lives in the core and the session key
 * lives nowhere. This contract supplies the missing object: a state tree, one
 * per session, built by the chain.
 *
 * Built by THE CHAIN, and that is the whole point. In MACI 1.0 the coordinator
 * ordered the state leaves. A message could be applied to someone else's key,
 * be marked invalid for not matching, and never reach the check that would
 * have caught the mismatch, so the coordinator could discard any chosen
 * response and still produce a passing proof. A state tree assembled by the
 * coordinator brings that back whatever the circuit does afterwards. Here the
 * leaves are handed in, the composition root is recomputed from them, and the
 * build is refused unless that root equals the snapshot the session took. No
 * root is accepted from anyone, which is the rule contracts/CompositionTree.sol
 * already holds, applied a second time.
 *
 * WHAT IT DOES NOT DO, STATED FIRST
 * ─────────────────────────────────
 * The constraint of Requirement 2 is a constraint of the CIRCUIT. It cannot
 * live in a contract: the chain never sees a message applied to a leaf, it
 * sees a state root advance. What a contract can do is refuse to advance
 * without a valid proof, and that is what this one does. The circuit is not
 * written. Nothing here should be read as evidence that the constraint exists.
 * A reviewer looking for it must look in the circuit, by name, and today will
 * not find it: circuits/ holds NINCommitment.circom, NINIdentityProof.circom,
 * NINExitProof.circom and NINBallotProof.circom. The last one shows who sent a
 * message and seals the leaf it belongs to. None of the four reads a message.
 *
 * The second thing it does not do is accept messages. src/Poll.sol does that,
 * and already holds the session window, the cap of twenty ballots per
 * participant and the rule that a message is an event and never state. This
 * contract sits after it and before Tally.sol.
 *
 * ─────────────────────────────────────────────────────────────────────────────
 * THE SHAPE OF THE SESSION STATE
 *
 *   One leaf per member of the composition snapshot, in the snapshot's own
 *   order, and the length does not change while the session runs. A member who
 *   never takes part keeps a leaf all the same, so the tree does not show who
 *   took part and who stayed silent. Entry into the community and departure
 *   from it do not reach the running session: the snapshot was taken when the
 *   session opened and both take effect from the next one (preprint [14],
 *   §5.8, and openSession in src/BeTrueCoreCore.sol).
 *
 *   initial leaf  = Poseidon(identity_commitment, weight)
 *   empty leaf    = 0, for a position whose composition leaf is 0, which is
 *                   what departure leaves behind in the composition tree
 *
 *   The session key is not in the initial leaf and is not registered by a
 *   call. A call registering a key at a position would say in public that the
 *   person at that position is taking part, which is the one thing the shape
 *   above was chosen to avoid. The key arrives the way MACI brings it, inside
 *   a message, and the leaf gains it during processing, under proof. Rotation
 *   is then cryptographic rather than a matter of order in a log: a key change
 *   is itself a message, and what was sent under a retired key falls away.
 *
 * ─────────────────────────────────────────────────────────────────────────────
 * NAMED PLACES (Navigator rule Н15). Each is a hole with a name, not a gap
 * somebody forgot.
 *
 *   1. IStateTransitionVerifier. The processing circuit and its verifier do
 *      not exist. When written, it carries three answers per leaf and not
 *      one: a message is a ballot for all three dilemmas of the session, and
 *      the last one replaces the one before it whole. It also opens the
 *      seal of each message: src/Poll.sol publishes seat_seal, the ciphertext
 *      carries the blinding value, and the circuit has to recompute
 *      Poseidon(leaf, session, blinding) for the leaf it applies the message
 *      to. A message whose seal does not open to that leaf counts for nothing.
 *      Without this a participant could name somebody else's leaf inside the
 *      ciphertext, where no contract sees it. Until one is wired, processBatch reverts and the session
 *      state cannot move. The address is fixed at deployment and has no
 *      setter, for the reason given at the registrar in CompositionTree.sol:
 *      a setter is a standing power able to point this contract at a verifier
 *      that accepts anything.
 *
 *   2. IRosterWeights.participantWeight. The weight of a participant lives in
 *      src/BeTrueCoreCore.sol, in a private mapping, and no getter exposes it
 *      as of commit cdca94e. The interface below says what this contract
 *      needs. Wiring it is work on the core, and it is deliberately not done
 *      here: a weight handed in by the caller would be a number nobody checks,
 *      standing inside a leaf that everything afterwards is proved against.
 *
 *   3. The cost of the build, which grows with PLACES and not with people.
 *      A place someone left is empty and still has to be walked, or every
 *      position after it shifts and the recomputed root stops matching. The
 *      walk below spends twenty hashes per tree per position, so forty in all,
 *      about 1.16 million gas at the 29,005 gas a Poseidon call was measured
 *      at. A hundred places therefore cost about 116 million gas, which is
 *      more than one transaction holds, and the build is split across calls
 *      for that reason and not for convenience.
 *      The ten-fold saving is already in this repository: insertBatch in
 *      CompositionTree walks a level at a time and spends about two hashes a
 *      leaf instead of twenty. It is not used here because the skeleton is
 *      meant to be read, and because the comments on that function record that
 *      its first version returned a correct root for one batch and a wrong one
 *      for every batch after it. Whoever swaps it in owes a test that the two
 *      walks agree, leaf for leaf, against a real snapshot.
 *      What this does not reach: the counters. size() is nextIndex less
 *      removedCount whatever happens here, and the silence row is the roster
 *      less the two sides, counted in people. Empty places are not people, and
 *      the circuit must not count a zero leaf as one.
 *
 *   4. The relation between the leaf order here and the vector of the set
 *      equality primitive. The primitive is chosen and not verified. Its
 *      position j answers leaf j of the composition tree, and the order kept
 *      here is the same order, so that adopting it later does not mean
 *      building this again. That is a reason, not a proof: nothing in this
 *      contract depends on the primitive, and the primitive has no state tree
 *      of its own.
 *
 * ─────────────────────────────────────────────────────────────────────────────
 * WHAT THE COORDINATOR IS TRUSTED FOR
 *
 *   Liveness, and nothing else. It may decline to process, which stops the
 *   session and is a denial of service. It cannot move the state without a
 *   proof, cannot choose the order of the leaves, and cannot hand in a root.
 *   The role transfers in two steps, nominate and accept, and both steps emit
 *   an event, so a change of hands is archived rather than silent. There is no
 *   standing holder at the level of this contract.
 */

/// @notice The hash the composition tree is built with. Both trees here use
///         the same one, because the composition root is recomputed from the
///         leaves handed in and has to come out bit for bit.
interface IPoseidon2 {
    function poseidon(uint256[2] calldata input) external pure returns (uint256);
}

/// @notice What this contract reads from the core.
/// @dev sessionRoot is live today. participantWeight is NAMED PLACE 2: the
///      value exists in the core and no getter returns it, so a deployment
///      against today's core will revert on the first leaf loaded. That is the
///      intended behaviour of an unwired named place, and the test for it is
///      the test that the hole is still open.
interface IRosterWeights {
    function sessionRoot(uint256 session_id) external view returns (uint256);
    function participantWeight(bytes32 identity_commitment) external view returns (uint256);
}

/// @notice NAMED PLACE 1. The verifier of one state transition.
/// @dev The public signals are listed here so that the circuit, when it is
///      written, is written against this order and a reviewer can check it:
///        [0] the state root the transition starts from
///        [1] the state root it ends at
///        [2] a commitment to the batch of messages consumed
///        [3] the roster root of the session, so a transition cannot be
///            replayed into a session with another composition
///      The constraint of Requirement 2 is INSIDE this circuit and nowhere
///      else. Binding each message to the leaf index it claims, before any
///      test of validity runs, is the one thing a reader of this file cannot
///      confirm from this file. What it binds by is the seal, see NAMED PLACE 1.
interface IStateTransitionVerifier {
    function verifyTransition(
        uint256[2]    calldata proof_a,
        uint256[2][2] calldata proof_b,
        uint256[2]    calldata proof_c,
        uint256[4]    calldata public_signals
    ) external view returns (bool);
}

contract MessageProcessor {
    // ══════════════════════════════════════════════════════════════════════
    // CONSTANTS
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Depth of both trees. It must equal LEVELS in CompositionTree.sol:
    ///         the composition root is recomputed here and a different depth
    ///         gives a different root for the same leaves.
    uint256 public constant LEVELS = 20;

    /// @notice The order of the scalar field of BN254. A leaf outside it is
    ///         refused rather than reduced, so that two different values can
    ///         never land on one position.
    uint256 internal constant SNARK_SCALAR_FIELD =
        21888242871839275222246405745257275088548364400416034343698204186575808495617;

    // ══════════════════════════════════════════════════════════════════════
    // WIRING — fixed at deployment, no setters
    // ══════════════════════════════════════════════════════════════════════

    IPoseidon2 public immutable hasher;
    IRosterWeights public immutable roster;

    /// @dev May be the zero address. Then the roster can be loaded and the
    ///      snapshot checked, and no state transition is possible at all.
    ///      Deploy again once the circuit exists; there is no setter.
    IStateTransitionVerifier public immutable transitionVerifier;

    // ══════════════════════════════════════════════════════════════════════
    // THE COORDINATOR ROLE
    // ══════════════════════════════════════════════════════════════════════

    address public coordinator;
    address public pendingCoordinator;

    // ══════════════════════════════════════════════════════════════════════
    // STATE
    // ══════════════════════════════════════════════════════════════════════

    struct SessionState {
        /// @dev The composition root this session snapshotted, copied from the
        ///      core when the build was opened. Zero means not opened.
        uint256 rosterRoot;
        /// @dev How many POSITIONS the snapshot holds, which is nextIndex in
        ///      CompositionTree and not size(). The two differ and the gap is
        ///      everyone who left: a departure zeroes a leaf and the place it
        ///      held stays spent, so size() is nextIndex less removedCount.
        ///      Those zeroed places belong in this tree. Leave them out and
        ///      every position after them shifts, the recomputed composition
        ///      root stops matching the snapshot, and nothing can be built.
        ///      Declared when the build is opened and proved by the root check
        ///      when it completes: a wrong size gives a wrong root and the
        ///      build is refused, so this is a claim and never a trusted input.
        uint256 rosterSize;
        /// @dev How many positions have been handed in so far.
        uint256 loaded;
        /// @dev The state root the build produced, kept so that a reader can
        ///      see where the session started.
        uint256 initialStateRoot;
        /// @dev The state root as it stands now.
        uint256 stateRoot;
        /// @dev How many transitions have been accepted.
        uint256 transitions;
        /// @dev True once the roster matched and the state tree stands.
        bool built;
        /// @dev True once the coordinator declared processing complete. Tally
        ///      reads the state root only after this.
        bool closed;
    }

    mapping(uint256 => SessionState) private sessionStates;

    /// @dev The running halves of the two incremental builds, per session.
    ///      One index walks both: the trees have the same shape and differ
    ///      only in what sits at a leaf.
    mapping(uint256 => uint256[20]) private compositionSubtrees;
    mapping(uint256 => uint256[20]) private stateSubtrees;

    /// @dev zeros[i] is the root of an empty subtree of height i. Computed
    ///      once in the constructor, the same way CompositionTree computes it,
    ///      because the composition root has to come out identical.
    uint256[20] internal zeros;

    // ══════════════════════════════════════════════════════════════════════
    // EVENTS
    // ══════════════════════════════════════════════════════════════════════

    event StateTreeOpened(uint256 indexed session_id, uint256 roster_root, uint256 roster_size);
    event RosterLoaded(uint256 indexed session_id, uint256 loaded, uint256 of_size);
    event StateTreeBuilt(uint256 indexed session_id, uint256 initial_state_root);
    event StateTreeAbandoned(uint256 indexed session_id, uint256 places_discarded);
    event TransitionAccepted(
        uint256 indexed session_id,
        uint256 from_state_root,
        uint256 to_state_root,
        uint256 message_batch_commitment
    );
    event ProcessingClosed(uint256 indexed session_id, uint256 final_state_root, uint256 transitions);
    event CoordinatorHandoverProposed(address indexed current, address indexed proposed);
    event CoordinatorTransferred(address indexed previous, address indexed current);

    // ══════════════════════════════════════════════════════════════════════
    // ERRORS
    // ══════════════════════════════════════════════════════════════════════

    error OnlyCoordinator();
    error NotProposedCoordinator();
    error ZeroAddress();
    error SessionHasNoRoot(uint256 session_id);
    error AlreadyOpened(uint256 session_id);
    error NotOpened(uint256 session_id);
    error AlreadyBuilt(uint256 session_id);
    error NotBuilt(uint256 session_id);
    error AlreadyClosed(uint256 session_id);
    error EmptyBatch();
    error RosterSizeIsZero();
    error TooManyLeaves(uint256 offered, uint256 remaining);
    error LeafOutOfField(uint256 leaf);
    error RosterDoesNotMatchSnapshot(uint256 rebuilt, uint256 snapshot);
    error ProcessingNotClosed(uint256 session_id);
    error VerifierNotWired();
    error TransitionRejected();
    error StateRootUnchanged();

    // ══════════════════════════════════════════════════════════════════════
    // CONSTRUCTOR
    // ══════════════════════════════════════════════════════════════════════

    constructor(
        address _hasher,
        address _roster,
        address _transitionVerifier,
        address _coordinator
    ) {
        if (_hasher == address(0) || _roster == address(0) || _coordinator == address(0)) {
            revert ZeroAddress();
        }

        hasher = IPoseidon2(_hasher);
        roster = IRosterWeights(_roster);
        // Allowed to be zero. See the comment at the field.
        transitionVerifier = IStateTransitionVerifier(_transitionVerifier);
        coordinator = _coordinator;

        uint256 z = 0;
        for (uint256 i = 0; i < LEVELS; i++) {
            zeros[i] = z;
            z = IPoseidon2(_hasher).poseidon([z, z]);
        }
    }

    modifier onlyCoordinator() {
        if (msg.sender != coordinator) revert OnlyCoordinator();
        _;
    }

    // ══════════════════════════════════════════════════════════════════════
    // BUILDING THE STATE TREE
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Open the build for a session and take its snapshot from the core.
    /// @dev roster_size is a claim and not a trusted input: if it is wrong the
    ///      rebuilt composition root will not equal the snapshot and the build
    ///      is refused. What a wrong claim does reach is the session itself.
    ///      The record is written under the session id, a second open is
    ///      refused, and a size that does not match can never be built to. So
    ///      an open is not harmless because the composition is safe: it spends
    ///      the one chance this session has to be opened. Left to anyone, a
    ///      single cheap call from any address at all would leave a session the
    ///      core has already snapshotted with no way to be processed, and
    ///      sessions run one at a time, so the community stops.
    ///      The call is therefore the coordinator's, which in this architecture
    ///      is the community itself and not a party above it: openSession in
    ///      src/BeTrueCoreCore.sol is held the same way and for the same
    ///      reason. Liveness is what the coordinator is trusted for, and this
    ///      is where that trust is placed rather than given away. Nothing about
    ///      WHICH composition is built moves here: the root check decides that,
    ///      and it answers to no role.
    function openStateTree(uint256 session_id, uint256 roster_size) external onlyCoordinator {
        SessionState storage s = sessionStates[session_id];
        if (s.rosterRoot != 0) revert AlreadyOpened(session_id);
        if (roster_size == 0) revert RosterSizeIsZero();

        uint256 snapshot = roster.sessionRoot(session_id);
        if (snapshot == 0) revert SessionHasNoRoot(session_id);

        s.rosterRoot = snapshot;
        s.rosterSize = roster_size;

        emit StateTreeOpened(session_id, snapshot, roster_size);
    }

    /// @notice Hand in the composition leaves of the snapshot, in order.
    /// @dev Two trees grow together under one index. The composition tree is
    ///      rebuilt from the leaves exactly as CompositionTree built it, and
    ///      that rebuild is the check: when the last leaf is in, its root must
    ///      equal the snapshot, or nothing here stands. The state tree is
    ///      built beside it, position for position.
    ///
    ///      A position whose composition leaf is zero is a position someone
    ///      left from. It stays empty in both trees, so the state tree carries
    ///      exactly the people the snapshot carries.
    ///
    ///      Leaves may come in several calls. The cost falls on whoever opens
    ///      the session; no participant is asked for anything to enter a
    ///      session or to send a message, and this call must not become the
    ///      place where that changes.
    ///
    ///      The coordinator's, for the reason given at openStateTree and one
    ///      more of this call's own: a leaf that has been handed in is in the
    ///      running build and the index has moved past it. An address with no
    ///      standing could hand in rubbish for the first places and leave the
    ///      rest unbuildable, which is why the role sits here as well as there.
    function loadRoster(uint256 session_id, uint256[] calldata commitments) external onlyCoordinator {
        SessionState storage s = sessionStates[session_id];
        if (s.rosterRoot == 0) revert NotOpened(session_id);
        if (s.built) revert AlreadyBuilt(session_id);

        uint256 n = commitments.length;
        if (n == 0) revert EmptyBatch();

        uint256 remaining = s.rosterSize - s.loaded;
        if (n > remaining) revert TooManyLeaves(n, remaining);

        uint256 index = s.loaded;
        uint256 compositionRoot;
        uint256 stateRoot;

        for (uint256 i = 0; i < n; i++) {
            uint256 commitment = commitments[i];
            if (commitment >= SNARK_SCALAR_FIELD) revert LeafOutOfField(commitment);

            uint256 stateLeaf = 0;
            if (commitment != 0) {
                uint256 weight = roster.participantWeight(bytes32(commitment));
                stateLeaf = hasher.poseidon([commitment, weight]);
            }

            compositionRoot = _insert(compositionSubtrees[session_id], index, commitment);
            stateRoot = _insert(stateSubtrees[session_id], index, stateLeaf);
            index++;
        }

        s.loaded = index;
        emit RosterLoaded(session_id, index, s.rosterSize);

        if (index == s.rosterSize) {
            if (compositionRoot != s.rosterRoot) {
                revert RosterDoesNotMatchSnapshot(compositionRoot, s.rosterRoot);
            }

            s.initialStateRoot = stateRoot;
            s.stateRoot = stateRoot;
            s.built = true;

            emit StateTreeBuilt(session_id, stateRoot);
        }
    }
    
    /// @notice Abandon an unfinished build so the session can be opened again.
    /// @dev A build that cannot complete would otherwise stand for ever. The
    ///      size is declared when the build opens and the leaves are handed in
    ///      against it, so a mistake in either leaves a session whose root can
    ///      never be matched: too few leaves never reach the check, too many
    ///      are refused, and a second open is refused as well. The core has
    ///      taken its snapshot by then and sessions run one at a time, so the
    ///      community would wait on a new deployment of this contract.
    ///
    ///      Only before the build stands. Once the root has matched the
    ///      snapshot, the state tree is what everything afterwards is proved
    ///      against, and nothing here may touch it.
    ///
    ///      This adds no power. The coordinator may already refuse to build at
    ///      all, which stops the session the same way; what it gains is the
    ///      ability to undo its own mistake rather than to make one permanent.
    ///      The composition is untouched: it lives in the core's tree, and the
    ///      next open reads the same snapshot again.
    function abandonStateTree(uint256 session_id) external onlyCoordinator {
        SessionState storage s = sessionStates[session_id];
        if (s.rosterRoot == 0) revert NotOpened(session_id);
        if (s.built) revert AlreadyBuilt(session_id);

        uint256 discarded = s.loaded;

        uint256[20] storage comp = compositionSubtrees[session_id];
        uint256[20] storage state = stateSubtrees[session_id];
        for (uint256 lvl = 0; lvl < LEVELS; lvl++) {
            comp[lvl] = 0;
            state[lvl] = 0;
        }

        delete sessionStates[session_id];

        emit StateTreeAbandoned(session_id, discarded);
    }

    // ══════════════════════════════════════════════════════════════════════
    // MOVING THE STATE
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Accept one proved transition of the session state.
    /// @dev The coordinator calls it and is trusted for liveness alone. There
    ///      is no path here on which the state moves without a proof, and that
    ///      is the property a test has to hold shut: a call with a proof the
    ///      verifier rejects must revert, not record.
    ///
    ///      The roster root travels in the public signals so that a proof made
    ///      for one session cannot be replayed into another whose composition
    ///      differs.
    function processBatch(
        uint256 session_id,
        uint256 to_state_root,
        uint256 message_batch_commitment,
        uint256[2]    calldata proof_a,
        uint256[2][2] calldata proof_b,
        uint256[2]    calldata proof_c
    ) external onlyCoordinator {
        SessionState storage s = sessionStates[session_id];
        if (!s.built) revert NotBuilt(session_id);
        if (s.closed) revert AlreadyClosed(session_id);
        if (address(transitionVerifier) == address(0)) revert VerifierNotWired();
        if (to_state_root >= SNARK_SCALAR_FIELD) revert LeafOutOfField(to_state_root);
        if (to_state_root == s.stateRoot) revert StateRootUnchanged();

        uint256 from = s.stateRoot;

        bool ok = transitionVerifier.verifyTransition(
            proof_a,
            proof_b,
            proof_c,
            [from, to_state_root, message_batch_commitment, s.rosterRoot]
        );
        if (!ok) revert TransitionRejected();

        s.stateRoot = to_state_root;
        s.transitions++;

        emit TransitionAccepted(session_id, from, to_state_root, message_batch_commitment);
    }

    /// @notice Declare processing complete, so that Tally may read the state.
    /// @dev Closing is the coordinator saying there is nothing left to process.
    ///      It moves nothing and proves nothing; it only stops further
    ///      transitions and opens the state root to the next contract.
    function closeProcessing(uint256 session_id) external onlyCoordinator {
        SessionState storage s = sessionStates[session_id];
        if (!s.built) revert NotBuilt(session_id);
        if (s.closed) revert AlreadyClosed(session_id);

        s.closed = true;
        emit ProcessingClosed(session_id, s.stateRoot, s.transitions);
    }

    // ══════════════════════════════════════════════════════════════════════
    // READING
    // ══════════════════════════════════════════════════════════════════════

    /// @notice The state root Tally works from.
    /// @dev Refused while processing is open, so that a result cannot be built
    ///      on a state the coordinator is still moving.
    function processedStateRoot(uint256 session_id) external view returns (uint256) {
        SessionState storage s = sessionStates[session_id];
        if (!s.built) revert NotBuilt(session_id);
        if (!s.closed) revert ProcessingNotClosed(session_id);
        return s.stateRoot;
    }

    function stateOf(uint256 session_id)
        external
        view
        returns (
            uint256 roster_root,
            uint256 roster_size,
            uint256 loaded,
            uint256 initial_state_root,
            uint256 state_root,
            uint256 transitions,
            bool built,
            bool closed
        )
    {
        SessionState storage s = sessionStates[session_id];
        return (
            s.rosterRoot,
            s.rosterSize,
            s.loaded,
            s.initialStateRoot,
            s.stateRoot,
            s.transitions,
            s.built,
            s.closed
        );
    }

    // ══════════════════════════════════════════════════════════════════════
    // THE COORDINATOR ROLE — two steps, never one
    // ══════════════════════════════════════════════════════════════════════

    function proposeCoordinator(address proposed) external onlyCoordinator {
        if (proposed == address(0)) revert ZeroAddress();
        pendingCoordinator = proposed;
        emit CoordinatorHandoverProposed(coordinator, proposed);
    }

    function acceptCoordinator() external {
        if (msg.sender != pendingCoordinator) revert NotProposedCoordinator();
        address previous = coordinator;
        coordinator = pendingCoordinator;
        pendingCoordinator = address(0);
        emit CoordinatorTransferred(previous, coordinator);
    }

    // ══════════════════════════════════════════════════════════════════════
    // THE TREE ITSELF
    // ══════════════════════════════════════════════════════════════════════

    /// @dev One incremental insert at `index`, returning the root the tree has
    ///      once that leaf is in and every position after it is empty.
    ///
    ///      This is the plain per-leaf walk. CompositionTree does the same work
    ///      a level at a time for a whole batch, which costs less gas and is
    ///      harder to read; the roots the two produce for the same leaves in
    ///      the same order are identical, and the test that matters is the one
    ///      that checks exactly that against a real snapshot. The walk is kept
    ///      here rather than imported so this contract can be read on its own.
    ///      If either walk is ever changed, both have to be.
    function _insert(uint256[20] storage subtrees, uint256 index, uint256 leaf)
        private
        returns (uint256)
    {
        uint256 current = leaf;
        uint256 pos = index;

        for (uint256 lvl = 0; lvl < LEVELS; lvl++) {
            if (pos % 2 == 0) {
                subtrees[lvl] = current;
                current = hasher.poseidon([current, zeros[lvl]]);
            } else {
                current = hasher.poseidon([subtrees[lvl], current]);
            }
            pos /= 2;
        }

        return current;
    }
}
