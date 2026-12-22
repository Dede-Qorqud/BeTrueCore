// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import {MessageProcessor} from "../src/MessageProcessor.sol";
import {CompositionTree, IPoseidon2} from "../contracts/CompositionTree.sol";
import "./PoseidonT3Bytecode.sol";

// Both contracts declare an IPoseidon2 of their own, so the import above names
// what it takes rather than pulling in two declarations of one name. The
// interfaces are identical, which is the point: the processor rebuilds the
// composition root and has to hash it the way the tree hashed it.

/// @title MessageProcessorTest — the half of the processor a reader can check
/// @notice What this suite covers, and the larger part it does not
/// @dev The processor has two halves. One builds the session state tree and
///      refuses to advance it without a proof; the other is the circuit that
///      makes such a proof, and the circuit does not exist. Everything here is
///      the first half. Nothing here should be read as evidence about the
///      second, and the file says so again at the tests that come closest to
///      it.
///
///      WHERE THE EXPECTED ROOTS COME FROM. Each was computed by circomlibjs
///      building the tree from the leaves, outside this repository and by an
///      implementation that shares no line with either contract. The six
///      composition figures are the ones test/CompositionTree.t.sol already
///      carries, recomputed and found identical, so the two suites answer to
///      one source. The state figures were computed the same way. A suite that
///      compared the processor with a second walk written by the same hand
///      would be checking that the hand was consistent, not that it was right.
///
///      THE BUG THESE NUMBERS EXIST TO CATCH. The processor walks the tree one
///      leaf at a time; CompositionTree walks it a level at a time for a whole
///      batch, which is cheaper and harder to read. Their roots must agree leaf
///      for leaf, or the build refuses a composition that is in fact correct,
///      and no session can run at all. The comments on insertBatch record that
///      its first version returned a correct root for one batch into an empty
///      tree and a wrong one for every batch after it. So a single batch proves
///      nothing. The suite therefore hands the SAME leaves to the two walks
///      under DIFFERENT batch bounds — ten, seven and one into the tree against
///      seven, one and ten into the processor — because agreement under one
///      shared split would not tell a correct walk from two walks that happen
///      to break in the same place.
///
///      WHAT THE SUITE DOES NOT CHECK, stated here rather than left to be
///      noticed:
///
///        Requirement 2 of docs/MACI_ENGINEER_PACKAGE.md. Binding a message to
///        the leaf index it claims, before any test of validity runs, is a
///        constraint of the circuit. The chain never sees a message applied to
///        a leaf; it sees a state root advance. No test in this file reaches
///        it, and no passing run here is evidence that it holds.
///
///        Key rotation. The session key arrives inside a message and the leaf
///        gains it during processing, under proof. With no circuit there is no
///        processing, so there is nothing here to rotate. What the suite does
///        hold shut is the door behind which rotation will live: the state
///        cannot move without a proof the verifier accepts.
///
///        The weight of a participant. It lives in a private mapping in
///        src/BeTrueCoreCore.sol and no getter returns it, which is named place
///        2 in the processor. The suite stands a stub in its way and tests,
///        separately, that a deployment against a core without that getter
///        refuses the first leaf. That test is the test that the hole is still
///        open, and it is meant to be deleted on the day the core grows a
///        getter.
contract MessageProcessorTest is Test {

    MessageProcessor internal proc;
    RosterWeightsStub internal roster;
    address internal hasher;

    address internal coordinator = address(0xC001);
    address internal stranger    = address(0xCAFE);

    uint256 internal constant FIELD =
        21888242871839275222246405745257275088548364400416034343698204186575808495617;

    // ─────────────────────────────────────────────────────────────
    // FIXTURES — circomlibjs, outside this repository
    // ─────────────────────────────────────────────────────────────

    /// @dev poseidon([1, 2]). A swapped bytecode blob fails on this line rather
    ///      than silently changing every root below. The same value guards
    ///      test/CompositionTree.t.sol.
    uint256 constant POSEIDON_1_2 =
        7853200120776062878684798364095072458815029376092732009249414926327459813530;

    /// @dev Composition root after leaves 1..18, which is ROOT_AFTER_C in
    ///      test/CompositionTree.t.sol
    uint256 constant COMPOSITION_18 =
        18742262321132897736880487980207713705375203780787876805286261428789714797192;

    /// @dev State root over those eighteen places, leaf = Poseidon(commitment,
    ///      weight), weight = 100 + commitment as the stub below hands it out
    uint256 constant STATE_18 =
        2945452962524069765296641780260468166378986909933714779286620752298153377104;

    /// @dev Composition root of the same eighteen places with index 3 vacated.
    ///      This is ROOT_AFTER_REMOVAL in test/CompositionTree.t.sol: the root
    ///      that tree reaches when a departure zeroes that leaf.
    uint256 constant COMPOSITION_18_VACANT_AT_3 =
        3012231890516583272720113283439547877888475384687197053805633741434657973767;

    /// @dev State root over those places. The vacated one carries an empty
    ///      state leaf, not a hash of zero and a weight.
    uint256 constant STATE_18_VACANT_AT_3 =
        12321983902400261085848056395648973366099781125571390963199289588842117627029;

    /// @dev A five-place roster, for the refusals, where eighteen would only
    ///      make each one slower to run
    uint256 constant COMPOSITION_5 =
        11057594862262559007917277737432308782724310127922853868628399994681628578750;

    uint256 constant STATE_5 =
        8768423664527750451064973734002818452298798214231815343157486540444048270500;

    function setUp() public {
        hasher = PoseidonT3Bytecode.deploy();
        roster = new RosterWeightsStub();
        proc = new MessageProcessor(hasher, address(roster), address(0), coordinator);

        for (uint256 c = 1; c <= 18; c++) {
            roster.setWeight(bytes32(c), 100 + c);
        }
    }

    // ─────────────────────────────────────────────────────────────
    // HELPERS
    // ─────────────────────────────────────────────────────────────

    function _range(uint256 from, uint256 to) internal pure returns (uint256[] memory out) {
        out = new uint256[](to - from + 1);
        for (uint256 i = 0; i < out.length; i++) out[i] = from + i;
    }

    function _one(uint256 v) internal pure returns (uint256[] memory out) {
        out = new uint256[](1);
        out[0] = v;
    }

    function _open(uint256 session_id, uint256 root, uint256 size) internal {
        roster.setRoot(session_id, root);
        vm.prank(coordinator);
        proc.openStateTree(session_id, size);
    }

    function _load(uint256 session_id, uint256[] memory leaves) internal {
        vm.prank(coordinator);
        proc.loadRoster(session_id, leaves);
    }

    function _stateRoot(uint256 session_id) internal view returns (uint256 r) {
        (, , , , r, , , ) = proc.stateOf(session_id);
    }

    function _built(uint256 session_id) internal view returns (bool b) {
        (, , , , , , b, ) = proc.stateOf(session_id);
    }

    // ═════════════════════════════════════════════════════════════
    // THE HASH
    // ═════════════════════════════════════════════════════════════

    function test_the_hasher_is_the_poseidon_the_circuits_use() public view {
        uint256[2] memory input = [uint256(1), uint256(2)];
        assertEq(IPoseidon2(hasher).poseidon(input), POSEIDON_1_2);
    }

    // ═════════════════════════════════════════════════════════════
    // THE TWO WALKS
    // ═════════════════════════════════════════════════════════════

    /// @notice The claim the whole build rests on, and the reason this file
    ///         deploys a real Poseidon rather than a stand-in
    /// @dev The batch bounds differ on purpose. Hand the tree ten, seven and
    ///      one, and the processor seven, one and ten, and the roots still have
    ///      to meet. Were the two walks wrong in the same way at a shared
    ///      boundary, matching splits would hide it.
    function test_the_two_walks_reach_one_root_under_different_batch_bounds() public {
        CompositionTree tree = new CompositionTree(IPoseidon2(hasher), address(this));
        tree.insertBatch(_range(1, 10));
        tree.insertBatch(_range(11, 17));
        tree.insertBatch(_one(18));

        uint256 snapshot = tree.currentRoot();
        assertEq(snapshot, COMPOSITION_18, "the tree is not at the published root");
        assertEq(tree.nextIndex(), 18);

        _open(1, snapshot, 18);
        _load(1, _range(1, 7));
        _load(1, _one(8));
        _load(1, _range(9, 18));

        assertTrue(_built(1), "the rebuilt composition root did not meet the snapshot");
    }

    function test_the_state_root_is_the_one_computed_outside_this_repository() public {
        _open(1, COMPOSITION_18, 18);
        _load(1, _range(1, 18));

        assertTrue(_built(1));
        assertEq(_stateRoot(1), STATE_18);

        (, , , uint256 initial, , , , ) = proc.stateOf(1);
        assertEq(initial, STATE_18, "the initial root was not kept");
    }

    /// @notice A place someone left is walked and carries nothing
    /// @dev A departure zeroes a composition leaf and the place it held stays
    ///      spent. Leave such a place out and every position after it shifts,
    ///      so the recomputed root stops matching and no session can be built.
    ///      Hash a zero commitment against a weight instead, and the state tree
    ///      holds a member who is not there.
    function test_a_vacated_place_is_walked_and_carries_an_empty_state_leaf() public {
        uint256[] memory leaves = _range(1, 18);
        leaves[3] = 0;

        _open(1, COMPOSITION_18_VACANT_AT_3, 18);
        _load(1, leaves);

        assertTrue(_built(1), "a vacated place broke the rebuild");
        assertEq(_stateRoot(1), STATE_18_VACANT_AT_3);
    }

    /// @notice That the test above can fail for the reason it is written for
    /// @dev The stub refuses to answer about a place nobody holds. So the build
    ///      in the test above does not merely arrive at the right root — it
    ///      could not have completed at all had the processor asked the core
    ///      for the weight of a vacated place. This test shows the refusal is
    ///      live, rather than leaving it to be taken on trust.
    function test_the_core_is_not_asked_about_a_vacated_place() public {
        vm.expectRevert(bytes("RosterWeightsStub: no such place"));
        roster.participantWeight(bytes32(0));
    }

    // ═════════════════════════════════════════════════════════════
    // THE BUILD REFUSES WHAT DOES NOT MATCH
    // ═════════════════════════════════════════════════════════════

    function test_a_composition_that_is_not_the_snapshot_is_refused() public {
        _open(1, COMPOSITION_5 + 1, 5);
        vm.prank(coordinator);
        vm.expectRevert();
        proc.loadRoster(1, _range(1, 5));
    }

    /// @notice The leaves are right and the declared size is not
    /// @dev The size is a claim, and this is where the claim is answered: too
    ///      few places and the check is never reached, too many and the leaves
    ///      run out. Either way the root is not the snapshot and nothing is
    ///      built.
    function test_a_wrong_size_cannot_be_built_to() public {
        _open(1, COMPOSITION_5, 4);

        // The places run out before the roster does.
        vm.prank(coordinator);
        vm.expectRevert(
            abi.encodeWithSelector(MessageProcessor.TooManyLeaves.selector, 5, 4)
        );
        proc.loadRoster(1, _range(1, 5));

        // And the leaves that do fit reach a root that is not the snapshot.
        vm.prank(coordinator);
        vm.expectRevert();
        proc.loadRoster(1, _range(1, 4));

        assertFalse(_built(1), "four places were taken for five");
    }

    function test_a_leaf_outside_the_field_is_refused_rather_than_reduced() public {
        _open(1, COMPOSITION_5, 5);
        vm.prank(coordinator);
        vm.expectRevert(
            abi.encodeWithSelector(MessageProcessor.LeafOutOfField.selector, FIELD)
        );
        proc.loadRoster(1, _one(FIELD));
    }

    function test_an_empty_batch_is_refused() public {
        _open(1, COMPOSITION_5, 5);
        vm.prank(coordinator);
        vm.expectRevert(MessageProcessor.EmptyBatch.selector);
        proc.loadRoster(1, new uint256[](0));
    }

    function test_a_session_with_no_root_cannot_be_opened() public {
        vm.prank(coordinator);
        vm.expectRevert(
            abi.encodeWithSelector(MessageProcessor.SessionHasNoRoot.selector, 1)
        );
        proc.openStateTree(1, 5);
    }

    function test_a_roster_of_no_places_is_refused() public {
        roster.setRoot(1, COMPOSITION_5);
        vm.prank(coordinator);
        vm.expectRevert(MessageProcessor.RosterSizeIsZero.selector);
        proc.openStateTree(1, 0);
    }

    function test_a_session_is_opened_once() public {
        _open(1, COMPOSITION_5, 5);
        vm.prank(coordinator);
        vm.expectRevert(
            abi.encodeWithSelector(MessageProcessor.AlreadyOpened.selector, 1)
        );
        proc.openStateTree(1, 5);
    }

    function test_leaves_are_refused_before_the_session_is_opened() public {
        vm.prank(coordinator);
        vm.expectRevert(abi.encodeWithSelector(MessageProcessor.NotOpened.selector, 1));
        proc.loadRoster(1, _one(1));
    }

    function test_leaves_are_refused_once_the_tree_stands() public {
        _open(1, COMPOSITION_5, 5);
        _load(1, _range(1, 5));

        vm.prank(coordinator);
        vm.expectRevert(abi.encodeWithSelector(MessageProcessor.AlreadyBuilt.selector, 1));
        proc.loadRoster(1, _one(6));
    }

    // ═════════════════════════════════════════════════════════════
    // WHO MAY BUILD
    // ═════════════════════════════════════════════════════════════

    /// @notice An opening spends the one chance the session has to be opened
    /// @dev The composition is safe from a stranger whatever happens here: the
    ///      root check answers to no role. What a stranger could reach is the
    ///      session itself — open it at a size that can never be built to, and
    ///      the record stands under that id, a second open is refused, and a
    ///      session the core has already snapshotted can never be processed.
    ///      Sessions run one at a time, so that is the community stopped by any
    ///      address at all. Hence the role, which is the community itself here
    ///      and not a party above it.
    function test_a_stranger_cannot_open_the_build() public {
        roster.setRoot(1, COMPOSITION_5);
        vm.prank(stranger);
        vm.expectRevert(MessageProcessor.OnlyCoordinator.selector);
        proc.openStateTree(1, 5);
    }

    /// @dev A leaf handed in is in the running build and the index has moved
    ///      past it. Left open, a stranger could fill the first places with
    ///      rubbish and leave the rest unbuildable.
    function test_a_stranger_cannot_hand_in_leaves() public {
        _open(1, COMPOSITION_5, 5);
        vm.prank(stranger);
        vm.expectRevert(MessageProcessor.OnlyCoordinator.selector);
        proc.loadRoster(1, _one(1));
    }

    function test_a_stranger_cannot_abandon_a_build() public {
        _open(1, COMPOSITION_5, 5);
        vm.prank(stranger);
        vm.expectRevert(MessageProcessor.OnlyCoordinator.selector);
        proc.abandonStateTree(1);
    }

    // ═════════════════════════════════════════════════════════════
    // A MISTAKE IS NOT PERMANENT
    // ═════════════════════════════════════════════════════════════

    /// @notice The reason abandonStateTree exists, run end to end
    /// @dev Rubbish leaves are accepted into a running build, because nothing
    ///      can tell them from honest ones until the last place is in. Without
    ///      a way back, the session would then stand for ever: the leaves that
    ///      landed cannot be withdrawn, the honest ones no longer fit, and a
    ///      second open is refused. The core has taken its snapshot by then.
    function test_a_spoiled_build_is_abandoned_and_the_session_opens_again() public {
        _open(1, COMPOSITION_5, 5);

        uint256[] memory rubbish = new uint256[](2);
        rubbish[0] = 999;
        rubbish[1] = 998;
        _load(1, rubbish);

        vm.prank(coordinator);
        vm.expectRevert();
        proc.loadRoster(1, _range(3, 5));

        vm.prank(coordinator);
        proc.abandonStateTree(1);

        (uint256 rootAfter, , uint256 loadedAfter, , , , , ) = proc.stateOf(1);
        assertEq(rootAfter, 0, "the record survived the abandoning");
        assertEq(loadedAfter, 0, "the places survived the abandoning");

        _open(1, COMPOSITION_5, 5);
        _load(1, _range(1, 5));

        assertTrue(_built(1), "the second build did not stand");
        assertEq(_stateRoot(1), STATE_5, "a stale subtree carried into the second build");
    }

    function test_a_standing_tree_cannot_be_abandoned() public {
        _open(1, COMPOSITION_5, 5);
        _load(1, _range(1, 5));

        vm.prank(coordinator);
        vm.expectRevert(abi.encodeWithSelector(MessageProcessor.AlreadyBuilt.selector, 1));
        proc.abandonStateTree(1);
    }

    function test_an_unopened_session_cannot_be_abandoned() public {
        vm.prank(coordinator);
        vm.expectRevert(abi.encodeWithSelector(MessageProcessor.NotOpened.selector, 1));
        proc.abandonStateTree(1);
    }

    // ═════════════════════════════════════════════════════════════
    // THE STATE DOES NOT MOVE WITHOUT A PROOF
    // ═════════════════════════════════════════════════════════════

    function _proof()
        internal
        pure
        returns (uint256[2] memory a, uint256[2][2] memory b, uint256[2] memory c)
    {
        a = [uint256(1), uint256(2)];
        b = [[uint256(3), uint256(4)], [uint256(5), uint256(6)]];
        c = [uint256(7), uint256(8)];
    }

    /// @notice With no verifier there is no transition at all
    /// @dev The address is fixed at deployment and has no setter, so this is
    ///      the standing state of the contract until the circuit exists.
    function test_without_a_verifier_the_state_cannot_move() public {
        _open(1, COMPOSITION_5, 5);
        _load(1, _range(1, 5));

        (uint256[2] memory a, uint256[2][2] memory b, uint256[2] memory c) = _proof();
        vm.prank(coordinator);
        vm.expectRevert(MessageProcessor.VerifierNotWired.selector);
        proc.processBatch(1, 123, 456, a, b, c);
    }

    /// @notice The property the appointed engineer has to keep: a proof the
    ///         verifier rejects records nothing
    function test_a_rejected_proof_moves_nothing() public {
        VerifierStub verifier = new VerifierStub(false);
        MessageProcessor p = new MessageProcessor(
            hasher, address(roster), address(verifier), coordinator
        );

        roster.setRoot(1, COMPOSITION_5);
        vm.startPrank(coordinator);
        p.openStateTree(1, 5);
        p.loadRoster(1, _range(1, 5));

        (uint256[2] memory a, uint256[2][2] memory b, uint256[2] memory c) = _proof();
        vm.expectRevert(MessageProcessor.TransitionRejected.selector);
        p.processBatch(1, 123, 456, a, b, c);
        vm.stopPrank();

        (, , , , uint256 root, uint256 transitions, , ) = p.stateOf(1);
        assertEq(root, STATE_5, "a rejected proof moved the state root");
        assertEq(transitions, 0, "a rejected proof was counted");
    }

    /// @dev The counterpart, so that the test above can fail for the right
    ///      reason. A stub that accepts is not evidence about any circuit: it
    ///      says only that this contract records a transition when, and only
    ///      when, something it cannot forge says yes.
    function test_an_accepted_proof_moves_the_state_root() public {
        VerifierStub verifier = new VerifierStub(true);
        MessageProcessor p = new MessageProcessor(
            hasher, address(roster), address(verifier), coordinator
        );

        roster.setRoot(1, COMPOSITION_5);
        vm.startPrank(coordinator);
        p.openStateTree(1, 5);
        p.loadRoster(1, _range(1, 5));

        (uint256[2] memory a, uint256[2][2] memory b, uint256[2] memory c) = _proof();
        p.processBatch(1, 777, 456, a, b, c);
        vm.stopPrank();

        (, , , uint256 initial, uint256 root, uint256 transitions, , ) = p.stateOf(1);
        assertEq(root, 777);
        assertEq(initial, STATE_5, "the initial root moved with the state");
        assertEq(transitions, 1);
    }

    /// @notice The roster root travels in the public signals, so a transition
    ///         cannot be replayed into a session with another composition
    /// @dev The stub is told what it must be shown and refuses anything else,
    ///      so the call going through is the assertion. A stub that merely
    ///      recorded what it saw could not be used: the interface declares the
    ///      verifier view, the call reaches it as a static one, and a stub that
    ///      writes would revert without saying why.
    function test_the_transition_is_shown_the_roster_root_of_its_own_session() public {
        VerifierStub verifier = new VerifierStub(true);
        MessageProcessor p = new MessageProcessor(
            hasher, address(roster), address(verifier), coordinator
        );

        roster.setRoot(1, COMPOSITION_5);
        vm.startPrank(coordinator);
        p.openStateTree(1, 5);
        p.loadRoster(1, _range(1, 5));

        verifier.expectSignals([STATE_5, uint256(777), uint256(456), COMPOSITION_5]);

        (uint256[2] memory a, uint256[2][2] memory b, uint256[2] memory c) = _proof();
        p.processBatch(1, 777, 456, a, b, c);
        vm.stopPrank();

        (, , , , uint256 root, , , ) = p.stateOf(1);
        assertEq(root, 777, "the transition was not recorded");
    }

    /// @notice That the test above can fail for the reason it is written for
    function test_the_verifier_stub_refuses_signals_it_was_not_promised() public {
        VerifierStub verifier = new VerifierStub(true);
        MessageProcessor p = new MessageProcessor(
            hasher, address(roster), address(verifier), coordinator
        );

        roster.setRoot(1, COMPOSITION_5);
        vm.startPrank(coordinator);
        p.openStateTree(1, 5);
        p.loadRoster(1, _range(1, 5));

        // The composition of some other session.
        verifier.expectSignals([STATE_5, uint256(777), uint256(456), COMPOSITION_18]);

        (uint256[2] memory a, uint256[2][2] memory b, uint256[2] memory c) = _proof();
        vm.expectRevert(bytes("VerifierStub: not the signals promised"));
        p.processBatch(1, 777, 456, a, b, c);
        vm.stopPrank();
    }

    function test_a_transition_before_the_build_is_refused() public {
        _open(1, COMPOSITION_5, 5);

        (uint256[2] memory a, uint256[2][2] memory b, uint256[2] memory c) = _proof();
        vm.prank(coordinator);
        vm.expectRevert(abi.encodeWithSelector(MessageProcessor.NotBuilt.selector, 1));
        proc.processBatch(1, 123, 456, a, b, c);
    }

    function test_a_stranger_cannot_move_the_state() public {
        _open(1, COMPOSITION_5, 5);
        _load(1, _range(1, 5));

        (uint256[2] memory a, uint256[2][2] memory b, uint256[2] memory c) = _proof();
        vm.prank(stranger);
        vm.expectRevert(MessageProcessor.OnlyCoordinator.selector);
        proc.processBatch(1, 123, 456, a, b, c);
    }

    // ═════════════════════════════════════════════════════════════
    // WHAT TALLY MAY READ
    // ═════════════════════════════════════════════════════════════

    function test_the_state_root_is_closed_while_processing_is_open() public {
        _open(1, COMPOSITION_5, 5);
        _load(1, _range(1, 5));

        vm.expectRevert(
            abi.encodeWithSelector(MessageProcessor.ProcessingNotClosed.selector, 1)
        );
        proc.processedStateRoot(1);
    }

    function test_closing_opens_the_state_root_and_stops_the_state() public {
        _open(1, COMPOSITION_5, 5);
        _load(1, _range(1, 5));

        vm.prank(coordinator);
        proc.closeProcessing(1);

        assertEq(proc.processedStateRoot(1), STATE_5);

        vm.prank(coordinator);
        vm.expectRevert(abi.encodeWithSelector(MessageProcessor.AlreadyClosed.selector, 1));
        proc.closeProcessing(1);
    }

    function test_a_stranger_cannot_close_processing() public {
        _open(1, COMPOSITION_5, 5);
        _load(1, _range(1, 5));

        vm.prank(stranger);
        vm.expectRevert(MessageProcessor.OnlyCoordinator.selector);
        proc.closeProcessing(1);
    }

    // ═════════════════════════════════════════════════════════════
    // THE ROLE MOVES IN TWO STEPS
    // ═════════════════════════════════════════════════════════════

    function test_the_role_is_handed_over_in_two_steps() public {
        vm.prank(stranger);
        vm.expectRevert(MessageProcessor.OnlyCoordinator.selector);
        proc.proposeCoordinator(stranger);

        vm.prank(coordinator);
        proc.proposeCoordinator(stranger);
        assertEq(proc.coordinator(), coordinator, "the role moved on the nomination alone");

        vm.prank(coordinator);
        vm.expectRevert(MessageProcessor.NotProposedCoordinator.selector);
        proc.acceptCoordinator();

        vm.prank(stranger);
        proc.acceptCoordinator();
        assertEq(proc.coordinator(), stranger);
        assertEq(proc.pendingCoordinator(), address(0), "the nomination was left standing");
    }

    function test_a_role_cannot_be_handed_to_nobody() public {
        vm.prank(coordinator);
        vm.expectRevert(MessageProcessor.ZeroAddress.selector);
        proc.proposeCoordinator(address(0));
    }

    // ═════════════════════════════════════════════════════════════
    // NAMED PLACE 2 — THE HOLE THAT IS STILL OPEN
    // ═════════════════════════════════════════════════════════════

    /// @notice Delete this test on the day the core grows a weight getter
    /// @dev The processor reads participantWeight from the core, and today's
    ///      core has no such function: the value is there and nothing returns
    ///      it. A deployment against it therefore refuses the first leaf. The
    ///      suite stands a stub in its way everywhere else, and a stub cannot
    ///      say whether the real wire exists, so this test says it instead.
    ///      It passes while the hole is open and fails the moment it closes,
    ///      which is the only way a suite can keep a named place in view.
    function test_a_core_without_a_weight_getter_refuses_the_first_leaf() public {
        CoreWithoutWeights core = new CoreWithoutWeights(COMPOSITION_5);
        MessageProcessor p = new MessageProcessor(
            hasher, address(core), address(0), coordinator
        );

        vm.startPrank(coordinator);
        p.openStateTree(1, 5);
        vm.expectRevert();
        p.loadRoster(1, _range(1, 5));
        vm.stopPrank();
    }

    function test_the_wiring_refuses_a_zero_address() public {
        vm.expectRevert(MessageProcessor.ZeroAddress.selector);
        new MessageProcessor(address(0), address(roster), address(0), coordinator);

        vm.expectRevert(MessageProcessor.ZeroAddress.selector);
        new MessageProcessor(hasher, address(0), address(0), coordinator);

        vm.expectRevert(MessageProcessor.ZeroAddress.selector);
        new MessageProcessor(hasher, address(roster), address(0), address(0));
    }
}

/// @title RosterWeightsStub — what the core will answer when it is wired
/// @dev It hashes nothing and proves nothing. The weight it hands out is
///      100 + the commitment, which is how the expected state roots above were
///      computed outside this repository.
///
///      It refuses to answer about a vacated place rather than returning zero
///      for it. A stub that answered would let a processor that hashed every
///      place, held or not, pass the root tests by accident; this way such a
///      processor cannot finish a build at all. Both calls are view, because
///      both are declared view on the interfaces the processor reads them
///      through, and a static call cannot write.
contract RosterWeightsStub {
    mapping(uint256 => uint256) internal roots;
    mapping(bytes32 => uint256) internal weights;

    function setRoot(uint256 session_id, uint256 root) external { roots[session_id] = root; }
    function setWeight(bytes32 commitment, uint256 w) external { weights[commitment] = w; }

    function sessionRoot(uint256 session_id) external view returns (uint256) {
        return roots[session_id];
    }

    function participantWeight(bytes32 commitment) external view returns (uint256) {
        require(commitment != bytes32(0), "RosterWeightsStub: no such place");
        return weights[commitment];
    }
}

/// @title VerifierStub — a verifier that says yes or no, and can be held to
///        what it must be shown
/// @dev It verifies nothing. Its yes is not evidence about any circuit; it is
///      there so the processor's own refusal can be told from its acceptance.
///
///      expectSignals is how a test asserts the public signals. The checking is
///      inside the answer rather than recorded for later, because the processor
///      reaches this contract through an interface declared view: the call
///      arrives as a static one and a stub that wrote anything down would
///      revert with nothing to say.
contract VerifierStub {
    bool public immutable answer;
    uint256[4] internal expected;
    bool internal checking;

    constructor(bool _answer) { answer = _answer; }

    function expectSignals(uint256[4] calldata signals) external {
        expected = signals;
        checking = true;
    }

    function verifyTransition(
        uint256[2]    calldata,
        uint256[2][2] calldata,
        uint256[2]    calldata,
        uint256[4]    calldata public_signals
    ) external view returns (bool) {
        if (checking) {
            for (uint256 i = 0; i < 4; i++) {
                require(public_signals[i] == expected[i], "VerifierStub: not the signals promised");
            }
        }
        return answer;
    }
}

/// @title CoreWithoutWeights — today's core, as far as this contract can see it
/// @dev It answers sessionRoot and nothing else, which is exactly what
///      src/BeTrueCoreCore.sol offers on commit 90f16db.
contract CoreWithoutWeights {
    uint256 internal immutable root;
    constructor(uint256 _root) { root = _root; }
    function sessionRoot(uint256) external view returns (uint256) { return root; }
}
