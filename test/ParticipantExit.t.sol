// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../src/IBeTrueCore.sol";
import "../src/BeTrueCoreCore.sol";
import "../src/EthicalMatrix.sol";
import "../src/HarmonyAgent.sol";
import "../src/VWUEngine.sol";
import "../contracts/RegistrationVerifier.sol";
import "../contracts/CompositionTree.sol";
import "./DilemmaTexts.sol";
import "./RegistrationFixtures.sol";
import "./CommunityFixtures.sol";
import "./CompositionTreeStub.sol";
import "./PoseidonT3Bytecode.sol";

/// @title ParticipantExit
/// @notice The way out of the community, through the core and into the tree
///
/// The sentence of the architecture this file holds to: whoever leaves is put
/// in the queue by their own request, the person who writes the queue chooses
/// when and never who, and the person is out from the next session, not from
/// the one that is open. Three numbers have to agree afterwards — the people
/// the core counts, the people the tree holds, and the places the tree has
/// written less the places it has zeroed.
///
/// WHAT IS NOT CLAIMED HERE. The right to leave is checked by a verifier the
/// core is wired to once. The real one, contracts/ExitRight.sol with
/// contracts/ExitProofVerifier.sol behind it, is not in this file: a real proof
/// goes through the core in test/ExitProof.t.sol. The verifier in this file is
/// a stand-in written for the tests. It
/// accepts a proof that is the leaf and the address the call came from,
/// encoded, and nothing else. That is enough to show two things and no more:
/// that the core hands the verifier the leaf of the call and reads nothing out
/// of it, and that the address it hands over is the address it was called by.
/// What the real check will be is not stated here, and no test in this file
/// says a person's right to leave is proven.
///
/// Two suites share one harness. The first runs against the stand-in tree and
/// is about the core: the queue, the flag, the order, the refusals. The second
/// runs against the real tree and a real Poseidon and is about the one thing
/// the stand-in cannot say: that after an exit the root is the root a stranger
/// computes, with the leaf zeroed in its place and the neighbours unmoved. The
/// roots in the second suite were computed by circomlibjs, outside this
/// repository, from the two commitments of RegistrationFixtures and the four
/// neighbours of CommunityFixtures.

/// @dev A stand-in for the check of the right to leave. See the note above: it
///      accepts exactly one proof for a leaf and a caller, the two of them
///      abi-encoded. A proof made for one caller is refused to another, which
///      is the one thing about the real check this stand-in does say.
contract ExitVerifierStandIn is IExitVerifier {
    function verifyExit(uint256 leaf, address caller, bytes calldata proof)
        external
        pure
        override
        returns (bool)
    {
        return keccak256(proof) == keccak256(abi.encode(leaf, caller));
    }
}

/// @dev What both suites share: the core and its neighbours, wired, with no
///      tree yet. Each suite brings its own.
abstract contract ExitHarness is
    Test, RegistrationFixtures, CommunityFixtures, DilemmaTexts
{

    EthicalMatrix        internal matrix;
    HarmonyAgent         internal harmony;
    VWUEngine            internal engine;
    BeTrueCoreCore       internal core;
    RegistrationVerifier internal registrationVerifier;
    ExitVerifierStandIn  internal exitVerifier;

    address internal deployer    = address(0x1);
    address internal coordinator = address(0x2);
    address internal anyone      = address(0xA11);

    uint256 internal constant DURATION = 1 days;

    function _deployCore() internal {
        vm.startPrank(deployer);

        matrix  = new EthicalMatrix();
        engine  = new VWUEngine(coordinator);
        harmony = new HarmonyAgent(address(matrix));
        registrationVerifier = new RegistrationVerifier();
        core    = new BeTrueCoreCore(
            coordinator,
            address(matrix),
            address(harmony),
            address(engine),
            address(registrationVerifier),
            COMMUNITY_NAME,
            CommunityKind.PUBLIC,
            COMMUNITY_COUNTRY
        );

        matrix.setHarmonyAgent(address(harmony));
        engine.setCoordinator(address(core));
        harmony.setCoordinator(address(core));

        vm.stopPrank();

        exitVerifier = new ExitVerifierStandIn();
    }

    // ── steps ────────────────────────────────────────────────────────────

    function _wire() internal {
        vm.prank(coordinator);
        core.setExitVerifier(address(exitVerifier));
    }

    function _register1() internal {
        vm.prank(anyone);
        core.register(IDENTITY_1, _registrationProof1());
    }

    function _register2() internal {
        vm.prank(anyone);
        core.register(IDENTITY_2, _registrationProof2());
    }

    /// @dev Both identities registered and written into the tree: leaf 0 is
    ///      IDENTITY_1, leaf 1 is IDENTITY_2.
    function _enterBoth() internal {
        _register1();
        _register2();
        vm.prank(coordinator);
        core.commitRegistrationsToTree(0);
    }

    /// @dev The same two and four neighbours behind them: six places, one more
    ///      than a session asks for, so that one can leave and the next session
    ///      still opens.
    function _enterSix() internal {
        _register1();
        _register2();
        _neighboursRegister(core, 4);
        vm.prank(coordinator);
        core.commitRegistrationsToTree(0);
    }

    /// @dev The proof the stand-in accepts for a leaf, bound to the address
    ///      the request is sent from. Every exit in these tests is sent from
    ///      `anyone`, so the binding is the same one everywhere and the call
    ///      sites do not have to name it.
    function _proofOf(bytes32 commitment) internal view returns (bytes memory) {
        return abi.encode(uint256(commitment), anyone);
    }

    /// @dev A person asks to leave, from the address the proof was made for.
    ///      Here that is always `anyone`, the address every exit in these
    ///      tests is sent from.
    function _ask(bytes32 commitment) internal {
        vm.prank(anyone);
        core.requestExit(uint256(commitment), _proofOf(commitment));
    }

    function _open() internal returns (uint256 session_id) {
        bytes32[SESSION_DILEMMAS] memory dilemmas =
            _fingerprintsOf(_textsOf("dilemma"));

        vm.prank(coordinator);
        session_id = core.openSession(dilemmas, DURATION);
    }

    function _noReport() internal pure returns (IBeTrueCore.AgentReport memory) {
        return IBeTrueCore.AgentReport({
            asilomar_ids:  new uint8[](0),
            tdsh_ids:      new uint8[](0),
            ematch_scores: new uint8[](0),
            agent_verdict: IBeTrueCore.Verdict.UNDETERMINED
        });
    }

    /// @dev The first half of ending a session: nobody chose on any of the
    ///      three dilemmas, so the chain writes the whole roster into the
    ///      silent rows, and the result is finalized. Nobody is credited yet,
    ///      so for the tree the session is not over.
    function _finalizeOnly(uint256 session_id) internal {
        IBeTrueCore.SessionTally memory tally;
        tally.zk_proof_hash = keccak256("proof");

        IBeTrueCore.AgentReport[SESSION_DILEMMAS] memory none;
        for (uint256 d = 0; d < SESSION_DILEMMAS; d++) none[d] = _noReport();

        vm.warp(block.timestamp + DURATION + 1);

        vm.prank(coordinator);
        core.finalizeSession(session_id, tally, none, none, _textsOf("dilemma"));
    }

    /// @dev End a session the way the community ends one: finalized, then
    ///      credited to the roster it opened with, nobody moved. The roster
    ///      is handed in because the core keeps no list of it.
    function _endSession(uint256 session_id, bytes32[] memory roster) internal {
        _finalizeOnly(session_id);

        vm.prank(coordinator);
        core.applySessionParticipation(session_id, roster, new int256[](roster.length));
    }

    /// @dev Everyone _enterSix put in the tree.
    function _sixAsRoster() internal pure returns (bytes32[] memory roster) {
        roster = new bytes32[](6);
        roster[0] = IDENTITY_1;
        roster[1] = IDENTITY_2;
        for (uint256 i = 0; i < 4; i++) roster[2 + i] = _neighbour(i);
    }

    /// @dev One exit's worth of paths, filled with a plain run of numbers.
    ///      The stand-in tree checks no path, so the numbers are there to be
    ///      recognised on the other side, not to be right.
    function _marked(uint256 first) internal pure returns (uint256[20][] memory paths) {
        paths = new uint256[20][](1);
        for (uint256 i = 0; i < 20; i++) paths[0][i] = first + i;
    }
}

// ═════════════════════════════════════════════════════════════════════════
// THE CORE, AGAINST THE STAND-IN TREE
// ═════════════════════════════════════════════════════════════════════════

contract ParticipantExitTest is ExitHarness {

    CompositionTreeStub internal tree;

    function setUp() public {
        _deployCore();

        tree = new CompositionTreeStub(address(core), 1234);

        vm.prank(coordinator);
        core.setCompositionTree(address(tree));
    }

    // ── the right is wired once, by the coordinator ──────────────────────

    /// Until a verifier is wired nobody can put an exit in the queue, however
    /// good their proof.
    function test_no_exit_is_queued_before_the_right_is_wired() public {
        _enterBoth();

        vm.prank(anyone);
        vm.expectRevert("Exit right not wired");
        core.requestExit(uint256(IDENTITY_1), _proofOf(IDENTITY_1));
    }

    function test_the_right_is_wired_once_and_by_the_coordinator() public {
        vm.prank(anyone);
        vm.expectRevert("Only anti-collusion coordinator");
        core.setExitVerifier(address(exitVerifier));

        vm.prank(coordinator);
        vm.expectRevert("Exit verifier required");
        core.setExitVerifier(address(0));

        _wire();

        vm.prank(coordinator);
        vm.expectRevert("Exit verifier already set");
        core.setExitVerifier(address(exitVerifier));
    }

    // ── what a request is refused for ────────────────────────────────────

    /// A person still waiting in the queue is not in the tree and has nothing
    /// to leave. An exit never depends on an entry that has not been written.
    function test_someone_still_in_the_queue_cannot_ask_to_leave() public {
        _wire();
        _register1();

        vm.prank(anyone);
        vm.expectRevert("Not in the tree");
        core.requestExit(uint256(IDENTITY_1), _proofOf(IDENTITY_1));
    }

    /// The leaf is a key and nothing else: a number the core never saw is not
    /// in the tree, whatever proof comes with it.
    function test_a_leaf_the_core_never_saw_is_refused() public {
        _enterBoth();
        _wire();

        vm.prank(anyone);
        vm.expectRevert("Not in the tree");
        core.requestExit(12345, abi.encode(uint256(12345)));
    }

    /// The proof is read against the leaf of the call. A proof that holds for
    /// one person's leaf does not remove another's.
    function test_a_proof_for_another_leaf_is_refused() public {
        _enterBoth();
        _wire();

        vm.prank(anyone);
        vm.expectRevert("Invalid exit proof");
        core.requestExit(uint256(IDENTITY_1), _proofOf(IDENTITY_2));
    }

    function test_the_same_exit_cannot_be_asked_twice() public {
        _enterBoth();
        _wire();
        _ask(IDENTITY_1);

        vm.prank(anyone);
        vm.expectRevert("Exit already requested");
        core.requestExit(uint256(IDENTITY_1), _proofOf(IDENTITY_1));
    }

    // ── what a request does ──────────────────────────────────────────────

    /// A request is one place in the queue and nothing in the tree. The event
    /// carries the place and no name.
    function test_a_request_is_queued_and_the_tree_is_not_touched() public {
        _enterBoth();
        _wire();

        assertEq(core.pendingTreeRegistrations(), 0, "nothing waits before the request");

        vm.expectEmit(true, true, true, true);
        emit BeTrueCoreCore.ExitQueued(2);
        _ask(IDENTITY_1);

        assertEq(core.pendingTreeRegistrations(), 1, "the exit waits in the queue");
        assertEq(core.getParticipantCount(), 2, "nobody has left yet");
        assertEq(tree.size(), 2, "the tree still holds both");
        assertEq(tree.removedCount(), 0, "no place was zeroed by a request");
    }

    // ── what the coordinator cannot do with the queue ────────────────────

    /// The call the community has always had carries no path, so it cannot
    /// reach an exit. It says so rather than skip it.
    function test_the_plain_commit_does_not_take_an_exit() public {
        _enterBoth();
        _wire();
        _ask(IDENTITY_1);

        vm.prank(coordinator);
        vm.expectRevert("Exit path missing");
        core.commitRegistrationsToTree(0);

        vm.prank(coordinator);
        vm.expectRevert("Exit path missing");
        core.commitQueueToTree(0, new uint256[20][](0));

        assertEq(core.pendingTreeRegistrations(), 1, "the exit is still waiting");
    }

    /// A path with no exit to carry it is refused, so the list of paths
    /// cannot be used to choose anything.
    function test_a_path_without_an_exit_is_refused() public {
        _register1();
        vm.prank(coordinator);
        core.commitRegistrationsToTree(0);
        _register2();

        vm.prank(coordinator);
        vm.expectRevert("Paths do not match the exits");
        core.commitQueueToTree(0, _marked(1));
    }

    // ── nothing is written while a session is open ───────────────────────

    /// A session's roster is fixed when it opens. Neither the entry nor the
    /// exit in the queue can be written until the session is over.
    function test_the_queue_is_not_written_while_a_session_is_open() public {
        _enterSix();
        _wire();
        _open();
        _ask(IDENTITY_1);

        vm.prank(coordinator);
        vm.expectRevert("A session is open");
        core.commitQueueToTree(0, _marked(1));

        vm.prank(coordinator);
        vm.expectRevert("A session is open");
        core.commitRegistrationsToTree(0);

        assertEq(tree.size(), 6, "the tree held its roster through the session");
    }

    /// Registering stays open while a session runs. It only queues, and the
    /// person is not in the session that is open.
    function test_registering_during_a_session_only_queues() public {
        _register1();
        _neighboursRegister(core, 4);
        vm.prank(coordinator);
        core.commitRegistrationsToTree(0);

        uint256 session_id = _open();
        _register2();

        assertEq(core.pendingTreeRegistrations(), 1, "the entry waits");
        assertEq(tree.size(), 5, "the tree is as the session found it");
        assertEq(core.getSession(session_id).roster_count, 5, "the roster did not move");
    }

    /// Someone who asks to leave while a session is open is still in that
    /// session: the three rows account for them and the result is accepted.
    function test_the_leaver_stays_in_the_session_that_is_open() public {
        _enterSix();
        _wire();
        uint256 session_id = _open();
        _ask(IDENTITY_1);

        _endSession(session_id, _sixAsRoster());

        assertEq(core.getSession(session_id).roster_count, 6, "the roster kept them");
        assertEq(core.getParticipantCount(), 6, "nobody left during the session");
    }

    /// A session ends for the tree when it is credited, not when it is
    /// finalized. Between the two the queue stays closed, so a leaver cannot
    /// be written out of a roster that is still owed its credit. Once the
    /// credit is in, the same exit goes through.
    function test_the_tree_stays_closed_until_the_session_is_credited() public {
        _enterSix();
        _wire();
        uint256 session_id = _open();
        _ask(IDENTITY_1);
        _finalizeOnly(session_id);

        vm.prank(coordinator);
        vm.expectRevert("A session is open");
        core.commitQueueToTree(0, _marked(1));

        vm.prank(coordinator);
        vm.expectRevert("A session is open");
        core.commitRegistrationsToTree(0);

        assertEq(tree.size(), 6, "the tree held its roster after the finalize");

        vm.prank(coordinator);
        core.applySessionParticipation(session_id, _sixAsRoster(), new int256[](6));

        vm.prank(coordinator);
        core.commitQueueToTree(0, _marked(1));

        assertEq(tree.size(), 5, "the exit was written once the session was credited");
        assertEq(core.getParticipantCount(), 5, "the core counts five");
    }

    /// Someone who asked to leave is still owed the credit of the session
    /// they were in. The list has to cover the roster the session opened
    /// with, and it can, because nobody is written out before the credit.
    function test_the_leaver_is_credited_with_the_rest_of_the_session() public {
        _enterSix();
        _wire();
        uint256 session_id = _open();
        _ask(IDENTITY_1);
        _finalizeOnly(session_id);

        bytes32[] memory without_leaver = new bytes32[](5);
        for (uint256 i = 0; i < 5; i++) without_leaver[i] = _sixAsRoster()[i + 1];

        vm.prank(coordinator);
        vm.expectRevert("List does not cover the roster");
        core.applySessionParticipation(session_id, without_leaver, new int256[](5));

        vm.prank(coordinator);
        core.applySessionParticipation(session_id, _sixAsRoster(), new int256[](6));

        assertEq(core.getParticipantCount(), 6, "nobody left before the credit");
    }

    // ── what holds after the exit is written ─────────────────────────────

    /// The whole way: in, a session, a request, the end of the session, the
    /// write, and the next session without them. The three numbers agree.
    function test_the_exit_takes_effect_from_the_next_session() public {
        _enterSix();
        _wire();
        uint256 first = _open();
        _ask(IDENTITY_1);
        _endSession(first, _sixAsRoster());

        vm.prank(coordinator);
        core.commitQueueToTree(0, _marked(1));

        assertEq(core.pendingTreeRegistrations(), 0, "the queue is empty");
        assertEq(core.getParticipantCount(), 5, "the core counts five");
        assertEq(tree.size(), 5, "the tree holds five");
        assertEq(tree.nextIndex(), 6, "six places were written");
        assertEq(tree.removedCount(), 1, "one was zeroed");
        assertEq(
            tree.nextIndex(),
            core.getParticipantCount() + tree.removedCount(),
            "written places are the living plus the zeroed"
        );
        assertEq(tree.size(), core.getParticipantCount(), "the tree and the core agree");

        uint256 second = _open();
        IBeTrueCore.Session memory s = core.getSession(second);
        assertEq(s.roster_count, 5, "the next session opens without them");
        assertEq(s.roster_weight, 5 * engine.VWU_BASE(), "and without their weight");
    }

    // ── no session opens over an exit that is still waiting ──────────────

    /// Whoever asked to leave is not in the next session, and this does not
    /// rest on the coordinator remembering them: until the exit is written
    /// into the tree the next session does not open at all.
    function test_no_session_opens_while_an_exit_waits() public {
        _enterSix();
        _wire();
        uint256 first = _open();
        _ask(IDENTITY_1);
        _endSession(first, _sixAsRoster());

        _refusedOpening("An exit is waiting");

        vm.prank(coordinator);
        core.commitQueueToTree(0, _marked(1));

        uint256 second = _open();
        assertEq(core.getSession(second).roster_count, 5, "it opens without them");
    }

    /// One exit written is not all of them written. A batch that stops short
    /// leaves the opening closed until the last one is in the tree.
    function test_every_waiting_exit_holds_the_opening() public {
        _register1();
        _register2();
        _neighboursRegister(core, 5);
        vm.prank(coordinator);
        core.commitRegistrationsToTree(0);
        _wire();
        _ask(IDENTITY_1);
        _ask(IDENTITY_2);

        vm.prank(coordinator);
        core.commitQueueToTree(1, _marked(1));
        _refusedOpening("An exit is waiting");

        vm.prank(coordinator);
        core.commitQueueToTree(1, _marked(1));
        assertEq(core.getSession(_open()).roster_count, 5, "both are out");
    }

    /// An exit is found wherever it stands in the queue, behind an entry too.
    function test_an_exit_behind_an_entry_holds_the_opening() public {
        _register1();
        _neighboursRegister(core, 5);
        vm.prank(coordinator);
        core.commitRegistrationsToTree(0);
        _wire();
        _register2();
        _ask(IDENTITY_1);

        vm.prank(coordinator);
        core.commitRegistrationsToTree(1);
        _refusedOpening("An exit is waiting");
    }

    /// An entry that waits holds nothing. Registering is open to anybody, so
    /// if it did, a stranger could stop the community by registering.
    function test_a_waiting_entry_does_not_hold_the_opening() public {
        _register1();
        _neighboursRegister(core, 4);
        vm.prank(coordinator);
        core.commitRegistrationsToTree(0);
        _register2();

        uint256 session_id = _open();

        assertEq(core.pendingTreeRegistrations(), 1, "the entry still waits");
        assertEq(core.getSession(session_id).roster_count, 5, "and is not in the roster");
    }

    function _refusedOpening(bytes memory reason) internal {
        bytes32[SESSION_DILEMMAS] memory dilemmas =
            _fingerprintsOf(_textsOf("dilemma"));

        vm.prank(coordinator);
        vm.expectRevert(reason);
        core.openSession(dilemmas, DURATION);
    }

    /// The place zeroed is the leaver's own, and the neighbour is untouched.
    function test_the_place_zeroed_is_the_leavers_own() public {
        _enterBoth();
        _wire();
        _ask(IDENTITY_1);

        vm.prank(coordinator);
        core.commitQueueToTree(0, _marked(1));

        assertEq(tree.removedIndexes(0), 0, "the first place was zeroed");
        assertEq(tree.received(0), 0, "and holds nothing");
        assertEq(tree.received(1), uint256(IDENTITY_2), "the other leaf is where it was");
    }

    /// The path reaches the tree exactly as it was given. The core makes none
    /// of its own and changes none.
    function test_the_path_is_handed_to_the_tree_as_given() public {
        _enterBoth();
        _wire();
        _ask(IDENTITY_1);

        vm.prank(coordinator);
        core.commitQueueToTree(0, _marked(101));

        for (uint256 i = 0; i < 20; i++) {
            assertEq(tree.lastSiblings(i), 101 + i, "the path was passed through");
        }
    }

    /// Entries and exits go in the order they were asked for. An exit and a
    /// later entry in one batch land as the queue has them.
    function test_an_exit_and_a_later_entry_in_one_batch_keep_their_order() public {
        _register1();
        _neighboursRegister(core, 4);
        vm.prank(coordinator);
        core.commitRegistrationsToTree(0);
        _wire();
        _ask(IDENTITY_1);
        _register2();

        vm.prank(coordinator);
        core.commitQueueToTree(0, _marked(1));

        assertEq(tree.received(0), 0, "the first place was zeroed");
        assertEq(tree.received(5), uint256(IDENTITY_2), "the entry took the next place");
        assertEq(tree.size(), 5, "five places taken");
        assertEq(core.getParticipantCount(), 5, "five counted");
        assertEq(tree.nextIndex(), 6, "six places written");

        uint256 session_id = _open();
        IBeTrueCore.Session memory s = core.getSession(session_id);
        assertEq(s.roster_count, 5, "the roster is those who stayed or came");
        assertEq(s.roster_weight, 5 * engine.VWU_BASE(), "and their weight");
    }

    /// The two events an exit leaves. The first says how many are left, the
    /// second says how many places of the queue were written and how many in
    /// all. Neither names a person.
    function test_the_events_an_exit_leaves() public {
        _enterBoth();
        _wire();
        _ask(IDENTITY_1);

        vm.expectEmit(true, true, true, true);
        emit BeTrueCoreCore.RegistryShrank(1);
        vm.expectEmit(true, true, true, true);
        emit BeTrueCoreCore.RegistrationsCommitted(1, 3);

        vm.prank(coordinator);
        core.commitQueueToTree(0, _marked(1));
    }

    // ── what leaving does not undo ───────────────────────────────────────

    /// A person who left cannot be put in the queue again as a leaver, and
    /// cannot register again with the same commitment. The second is a
    /// consequence of leaving the weight engine as it is and not a rule
    /// anyone chose for its own sake: the record stays, so the commitment is
    /// spent. It is named here so that nobody reads the refusal as a design.
    function test_someone_who_left_stays_spent() public {
        _enterBoth();
        _wire();
        _ask(IDENTITY_1);

        vm.prank(coordinator);
        core.commitQueueToTree(0, _marked(1));

        vm.prank(anyone);
        vm.expectRevert("Exit already requested");
        core.requestExit(uint256(IDENTITY_1), _proofOf(IDENTITY_1));

        vm.prank(anyone);
        vm.expectRevert("Already registered");
        core.register(IDENTITY_1, _registrationProof1());
    }

    // ── what the published distribution counts ───────────────────────────

    /// @dev The address the engine knows a commitment by. The core derives it
    ///      the same way, in one place, and these tests derive it here rather
    ///      than reading it off the core, so that a change of derivation in
    ///      the core shows up as a failure instead of being followed quietly.
    function _engineAddress(bytes32 commitment) internal pure returns (address) {
        return address(uint160(uint256(commitment)));
    }

    function _distributionTotal() internal view returns (uint256 total) {
        (
            uint256 solo,
            uint256 selfly,
            uint256 universal,
            uint256 honoris,
            uint256 luminare,
            uint256 veritas_zk
        ) = engine.getStatusDistribution();

        total = solo + selfly + universal + honoris + luminare + veritas_zk;
    }

    function _selfly() internal view returns (uint256 selfly) {
        (, selfly, , , , ) = engine.getStatusDistribution();
    }

    /// @dev Whether the engine still holds a registration. The check is the
    ///      core's to make, so the question is asked as the core.
    function _engineKnows(bytes32 commitment) internal returns (bool) {
        vm.prank(address(core));
        return engine.isRegistered(_engineAddress(commitment));
    }

    /// The six published counts add up to the living community, not to
    /// everyone who ever entered. Both registrants stand at the entry level,
    /// because the base score and the first threshold are one and the same
    /// number; after one of them leaves, the level holds one and the sum
    /// equals the count the core publishes.
    function test_the_distribution_counts_the_living_community() public {
        _enterBoth();
        _wire();

        assertEq(_selfly(), 2, "both stand at the entry level");
        assertEq(_distributionTotal(), core.getParticipantCount(), "sum is the roster");

        _ask(IDENTITY_1);

        vm.prank(coordinator);
        core.commitQueueToTree(0, _marked(1));

        assertEq(_selfly(), 1, "the leaver vacated the level");
        assertEq(_distributionTotal(), core.getParticipantCount(), "sum is the roster");
        assertEq(core.getParticipantCount(), 1, "one person is left");
    }

    /// A request to leave moves no count. It is written into the tree, and
    /// counted out of the distribution, in the batch between sessions — never
    /// at the moment of asking. Anyone watching the distribution therefore
    /// cannot tell from it that somebody has asked.
    function test_a_request_to_leave_moves_no_count() public {
        _enterBoth();
        _wire();
        _ask(IDENTITY_1);

        assertEq(_selfly(), 2, "the level has not moved");
        assertEq(core.getParticipantCount(), 2, "the roster has not moved");
        assertTrue(_engineKnows(IDENTITY_1), "the engine still knows the person who asked");
    }

    /// While a session is open the distribution cannot move at all, because
    /// the only call that moves it is the one that writes the tree, and that
    /// call is refused until the session has been finalized and credited.
    function test_the_distribution_cannot_move_while_a_session_is_open() public {
        _enterSix();
        _wire();
        uint256 session_id = _open();
        _ask(IDENTITY_1);

        vm.prank(coordinator);
        vm.expectRevert("A session is open");
        core.commitQueueToTree(0, _marked(1));

        assertEq(_selfly(), 6, "the level has not moved under the session");

        _endSession(session_id, _sixAsRoster());

        vm.prank(coordinator);
        core.commitQueueToTree(0, _marked(1));

        assertEq(_selfly(), 5, "and it moves once the session is closed");
    }

    /// Leaving takes the rating and the level, and leaves the sequence number
    /// where it was. The n-th registration published n, and a departure does
    /// not take that number back: it is the community's own history. The
    /// rating is gone for good — somebody who comes back comes back as a new
    /// membership under a new commitment, on the base score and nothing else.
    function test_the_sequence_number_stays_when_the_rating_goes() public {
        _enterBoth();
        _wire();
        _ask(IDENTITY_1);

        assertEq(engine.registeredTotal(), 2, "two registrations happened");

        vm.prank(coordinator);
        core.commitQueueToTree(0, _marked(1));

        assertEq(engine.registeredTotal(), 2, "and both of them stay counted");
        assertFalse(_engineKnows(IDENTITY_1), "the engine no longer holds the person who left");
        assertTrue(_engineKnows(IDENTITY_2), "and still holds the one who stayed");
    }

    /// Only the core may retire a participant. The call erases a rating, so a
    /// stranger holding it could empty the distribution a level at a time.
    function test_only_the_core_can_retire_a_participant() public {
        _enterBoth();

        vm.prank(anyone);
        vm.expectRevert(VWUEngine.NotCoordinator.selector);
        engine.retireParticipant(_engineAddress(IDENTITY_1));

        vm.prank(coordinator);
        vm.expectRevert(VWUEngine.NotCoordinator.selector);
        engine.retireParticipant(_engineAddress(IDENTITY_1));

        assertEq(_selfly(), 2, "and the level stands where it was");
    }
}

// ═════════════════════════════════════════════════════════════════════════
// THE SAME WAY OUT, AGAINST THE REAL TREE
// ═════════════════════════════════════════════════════════════════════════

contract ParticipantExitOnRealTreeTest is ExitHarness {

    CompositionTree internal tree;
    address         internal hasher;

    /// @dev Root of the tree of six: IDENTITY_1 at index 0, IDENTITY_2 at
    ///      index 1, neighbours 0 to 3 behind them. From circomlibjs.
    uint256 constant ROOT_OF_SIX =
        1948805795698737582414546409865287276356194337210542555955487329859262689204;

    /// @dev The same tree with index 0 zeroed, from circomlibjs. The others
    ///      are where they were.
    uint256 constant ROOT_AFTER_EXIT_OF_FIRST =
        9527336983478522978788234835224361136389953367522451974594521911431819185765;

    function setUp() public {
        _deployCore();

        hasher = PoseidonT3Bytecode.deploy();
        tree   = new CompositionTree(IPoseidon2(hasher), address(core));

        vm.prank(coordinator);
        core.setCompositionTree(address(tree));
    }

    /// @dev Merkle path of index 0 in the tree of six, bottom to top: the leaf
    ///      beside it, the pair after that, the four places after that, then the
    ///      empty subtree at every level above. All from circomlibjs.
    function _pathOfFirst() internal pure returns (uint256[20] memory s) {
        s[0] = uint256(IDENTITY_2);
        s[1] = 9616320446021679620634949992309597480939886346973989034220352296116785061702;
        s[2] = 15925438377765209359453423873257473140617938912480235256482973243321398483589;
        s[3] = 11286972368698509976183087595462810875513684078608517520839298933882497716792;
        s[4] = 3607627140608796879659380071776844901612302623152076817094415224584923813162;
        s[5] = 19712377064642672829441595136074946683621277828620209496774504837737984048981;
        s[6] = 20775607673010627194014556968476266066927294572720319469184847051418138353016;
        s[7] = 3396914609616007258851405644437304192397291162432396347162513310381425243293;
        s[8] = 21551820661461729022865262380882070649935529853313286572328683688269863701601;
        s[9] = 6573136701248752079028194407151022595060682063033565181951145966236778420039;
        s[10] = 12413880268183407374852357075976609371175688755676981206018884971008854919922;
        s[11] = 14271763308400718165336499097156975241954733520325982997864342600795471836726;
        s[12] = 20066985985293572387227381049700832219069292839614107140851619262827735677018;
        s[13] = 9394776414966240069580838672673694685292165040808226440647796406499139370960;
        s[14] = 11331146992410411304059858900317123658895005918277453009197229807340014528524;
        s[15] = 15819538789928229930262697811477882737253464456578333862691129291651619515538;
        s[16] = 19217088683336594659449020493828377907203207941212636669271704950158751593251;
        s[17] = 21035245323335827719745544373081896983162834604456827698288649288827293579666;
        s[18] = 6939770416153240137322503476966641397417391950902474480970945462551409848591;
        s[19] = 10941962436777715901943463195175331263348098796018438960955633645115732864202;
    }

    function _one(uint256[20] memory path) internal pure returns (uint256[20][] memory paths) {
        paths = new uint256[20][](1);
        paths[0] = path;
    }

    /// The root a stranger computes, before and after. Written down by a hash
    /// of its own, not by this repository's.
    function test_the_root_after_an_exit_is_the_one_a_stranger_computes() public {
        _enterSix();
        assertEq(tree.currentRoot(), ROOT_OF_SIX, "the root before is the Merkle root of the six");

        _wire();
        uint256 first = _open();
        _ask(IDENTITY_1);
        _endSession(first, _sixAsRoster());

        vm.prank(coordinator);
        core.commitQueueToTree(0, _one(_pathOfFirst()));

        assertEq(
            tree.currentRoot(),
            ROOT_AFTER_EXIT_OF_FIRST,
            "the root after is the tree with that one leaf zeroed"
        );
        assertEq(tree.size(), 5, "the tree holds five");
        assertEq(core.getParticipantCount(), 5, "the core counts five");
        assertEq(tree.nextIndex(), 6, "six places were written");
        assertEq(tree.removedCount(), 1, "one was zeroed");
    }

    /// A path that does not fit the root costs the call. The queue, the count
    /// and the tree are as they were, and the exit is still waiting.
    function test_a_path_that_does_not_fit_costs_the_call_and_not_the_roster() public {
        _enterSix();
        _wire();
        _ask(IDENTITY_1);

        uint256[20] memory bad = _pathOfFirst();
        bad[0] = bad[0] + 1;

        vm.prank(coordinator);
        vm.expectRevert(CompositionTree.PathDoesNotMatchRoot.selector);
        core.commitQueueToTree(0, _one(bad));

        assertEq(tree.currentRoot(), ROOT_OF_SIX, "the root did not move");
        assertEq(tree.size(), 6, "the tree still holds them");
        assertEq(core.getParticipantCount(), 6, "the core still counts them");
        assertEq(core.pendingTreeRegistrations(), 1, "the exit is still waiting");
    }

    /// The next session after an exit takes the new root as its snapshot, the
    /// one a stranger computes, and the roster it opens with is the one left.
    function test_the_next_session_takes_the_new_root_and_the_smaller_roster() public {
        _enterSix();
        _wire();
        uint256 first = _open();
        _ask(IDENTITY_1);
        _endSession(first, _sixAsRoster());

        assertEq(core.getSession(first).roster_root, ROOT_OF_SIX, "the first kept the root it opened with");

        vm.prank(coordinator);
        core.commitQueueToTree(0, _one(_pathOfFirst()));

        uint256 second = _open();
        IBeTrueCore.Session memory s = core.getSession(second);

        assertEq(s.roster_root, ROOT_AFTER_EXIT_OF_FIRST, "the second took the root after the exit");
        assertEq(s.roster_count, 5, "five in the roster");
        assertEq(s.roster_weight, 5 * engine.VWU_BASE(), "and their weight");
        assertEq(
            core.getSession(first).roster_root,
            ROOT_OF_SIX,
            "the first session still holds its own root"
        );
    }
}
