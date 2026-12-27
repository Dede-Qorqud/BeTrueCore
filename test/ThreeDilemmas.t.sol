// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../src/IBeTrueCore.sol";
import "../src/IBeTrueCoreAntiCollusion.sol";
import "../src/BeTrueCoreCore.sol";
import "../src/EthicalMatrix.sol";
import "../src/HarmonyAgent.sol";
import "../src/VWUEngine.sol";
import "../src/Poll.sol";
import "../contracts/RegistrationVerifier.sol";
import "./RegistrationFixtures.sol";
import "./CommunityFixtures.sol";
import "./CompositionTreeStub.sol";
import "./DilemmaTexts.sol";
import "./BallotVerifierStub.sol";

/// @notice Stands in for NINNullifierRegistry: every proof is accepted once
/// @dev The registry and its verifier have a suite of their own,
///      test/VerifierRegistry.t.sol. Here the question is what Poll does with
///      a participant who is already in.
contract RegistryStub {
    mapping(uint256 => mapping(bytes32 => bool)) public isNullifierUsed;

    function verifyAndRegister(
        uint256 session_id,
        bytes32 nullifier,
        uint256[2] calldata,
        uint256[2][2] calldata,
        uint256[2] calldata
    ) external returns (bool) {
        isNullifierUsed[session_id][nullifier] = true;
        return true;
    }
}

/// @title ThreeDilemmasTest
/// @notice One session carries three dilemmas: three hashes, three results, one
///         roster, one ballot and one credit
/// @dev Two halves. The first runs the core over a roster of five; the second
///      runs Poll. What no test here can show is that a ballot really holds
///      three answers and always encrypts to one length: the contract sees a
///      ciphertext and nothing else. That is an obligation of the application,
///      stated at Message in IBeTrueCoreAntiCollusion.sol.
contract ThreeDilemmasTest is
    Test, RegistrationFixtures, CommunityFixtures, DilemmaTexts
{

    EthicalMatrix       public matrix;
    HarmonyAgent        public harmony;
    VWUEngine           public engine;
    BeTrueCoreCore      public core;
    CompositionTreeStub public tree;
    Poll                public poll;

    address coordinator = address(0x2);
    address first       = address(0x3);
    address second      = address(0x4);

    uint256 constant DURATION = 1 days;

    function setUp() public {
        matrix  = new EthicalMatrix();
        engine  = new VWUEngine(coordinator);
        harmony = new HarmonyAgent(address(matrix));
        core    = new BeTrueCoreCore(
            coordinator,
            address(matrix),
            address(harmony),
            address(engine),
            address(new RegistrationVerifier()),
            COMMUNITY_NAME,
            CommunityKind.PUBLIC,
            COMMUNITY_COUNTRY
        );
        tree = new CompositionTreeStub(address(core), 1234);

        matrix.setHarmonyAgent(address(harmony));
        engine.setCoordinator(address(core));
        harmony.setCoordinator(address(core));

        // One cell is enough: its score alone decides the colour of a side.
        uint8[] memory a = new uint8[](1);
        uint8[] memory t = new uint8[](1);
        EthicalMatrix.CellState[] memory p = new EthicalMatrix.CellState[](1);
        EthicalMatrix.AgentType[] memory g = new EthicalMatrix.AgentType[](1);
        a[0] = 2;
        t[0] = 2;
        p[0] = EthicalMatrix.CellState.HIGH;
        g[0] = EthicalMatrix.AgentType.ANALYST;
        matrix.populateCells(a, t, p, g);

        vm.prank(coordinator);
        core.setCompositionTree(address(tree));

        poll = new Poll(
            address(new RegistryStub()),
            coordinator,
            address(core),
            address(new BallotVerifierStub())
        );
    }

    // ══════════════════════════════════════════════════════════════════════
    // THE SESSION
    // ══════════════════════════════════════════════════════════════════════

    /// Three is one number in this package, declared once for the arrays and
    /// published once by the engine. The two must not drift apart.
    function test_the_session_holds_as_many_dilemmas_as_the_agenda() public view {
        assertEq(engine.AGENDA_TOPICS(), SESSION_DILEMMAS);
    }

    /// One session holds three dilemmas over one snapshot of the roster.
    function test_three_dilemmas_share_one_roster() public {
        uint256 session_id = _openOverFive();

        IBeTrueCore.Session memory s = core.getSession(session_id);
        for (uint256 d = 0; d < SESSION_DILEMMAS; d++) {
            assertEq(s.dilemma_hashes[d], _dilemmas()[d], "each keeps its own hash");
        }
        assertEq(s.roster_count, 5, "and the roster is one for all of them");
        assertEq(core.getSessionCount(), 1, "in one session");
    }

    /// A session short of one dilemma does not open, whichever one it is.
    function test_a_session_does_not_open_without_all_three_dilemmas() public {
        for (uint256 d = 0; d < SESSION_DILEMMAS; d++) {
            bytes32[SESSION_DILEMMAS] memory hashes = _dilemmas();
            hashes[d] = bytes32(0);

            vm.prank(coordinator);
            vm.expectRevert("Dilemma hash required");
            core.openSession(hashes, DURATION);
        }
        assertEq(core.getSessionCount(), 0, "the refusals spent no session number");
    }

    /// The chain counts silence itself, for each dilemma on its own. The same
    /// person may choose on one and stay silent on another. The two weights
    /// here differ, so a row that took the wrong person's weight would show.
    function test_silence_is_the_roster_less_the_two_sides_of_each_dilemma() public {
        uint256 base   = engine.VWU_BASE();
        uint256 heavy  = base + 50;
        uint256 session_id = _openOverFiveUnequal();
        assertEq(core.getSession(session_id).roster_weight, 4 * base + heavy);
        vm.warp(block.timestamp + DURATION + 1);

        IBeTrueCore.SessionTally memory tally;
        tally.dilemmas[0] = IBeTrueCore.DilemmaTally(1, heavy, 0, 0);    // four are silent
        tally.dilemmas[1] = IBeTrueCore.DilemmaTally(4, 4 * base, 1, heavy); // nobody is
        // on the third nobody chose

        vm.prank(coordinator);
        core.finalizeSession(session_id, tally, _nothing(), _nothing(), _textsOf("dilemma"));

        IBeTrueCore.SessionResult memory r = core.getSessionResult(session_id);
        assertEq(r.session_id, session_id, "the result names its own session");
        assertEq(r.dilemmas[0].count_silent, 4);
        assertEq(r.dilemmas[0].total_weight_silent, 4 * base);
        assertEq(r.dilemmas[1].count_silent, 0);
        assertEq(r.dilemmas[1].total_weight_silent, 0);
        assertEq(r.dilemmas[2].count_silent, 5);
        assertEq(r.dilemmas[2].total_weight_silent, 4 * base + heavy);
        assertEq(r.dilemmas[1].total_weight_b, heavy, "the sides are kept as submitted");
    }

    /// The bound holds for every dilemma and not only for the first.
    function test_no_dilemma_can_hold_more_than_the_roster() public {
        uint256 session_id = _openOverFive();
        uint256 base = engine.VWU_BASE();
        vm.warp(block.timestamp + DURATION + 1);

        for (uint256 d = 0; d < SESSION_DILEMMAS; d++) {
            IBeTrueCore.SessionTally memory people;
            people.dilemmas[d] = IBeTrueCore.DilemmaTally(5, base, 1, base);
            vm.prank(coordinator);
            vm.expectRevert("Sides exceed the roster");
            core.finalizeSession(session_id, people, _nothing(), _nothing(), _textsOf("dilemma"));

            IBeTrueCore.SessionTally memory weight;
            weight.dilemmas[d] = IBeTrueCore.DilemmaTally(1, base, 1, 4 * base + 1);
            vm.prank(coordinator);
            vm.expectRevert("Weights exceed the roster");
            core.finalizeSession(session_id, weight, _nothing(), _nothing(), _textsOf("dilemma"));
        }
        assertFalse(core.getSession(session_id).finalized, "a refused result closes nothing");
    }

    /// Each side of each dilemma carries a colour of its own.
    function test_each_dilemma_keeps_its_own_two_colours() public {
        uint256 session_id = _finalizeWithColours();

        IBeTrueCore.Session memory s = core.getSession(session_id);
        assertEq(uint256(s.verdict_option_a[0]), uint256(IBeTrueCore.Verdict.RED));
        assertEq(uint256(s.verdict_option_b[0]), uint256(IBeTrueCore.Verdict.GREEN));
        assertEq(uint256(s.verdict_option_a[1]), uint256(IBeTrueCore.Verdict.GREEN));
        assertEq(uint256(s.verdict_option_b[1]), uint256(IBeTrueCore.Verdict.YELLOW));
        assertEq(uint256(s.verdict_option_a[2]), uint256(IBeTrueCore.Verdict.YELLOW));
        assertEq(uint256(s.verdict_option_b[2]), uint256(IBeTrueCore.Verdict.UNDETERMINED));
    }

    /// Every record of a cell and of a verdict names the dilemma it belongs to.
    /// Without that the cells of three questions stand in one heap.
    function test_every_record_of_a_colour_names_its_dilemma() public {
        vm.recordLogs();
        uint256 session_id = _finalizeWithColours();
        Vm.Log[] memory logs = vm.getRecordedLogs();

        uint256[SESSION_DILEMMAS] memory cells;
        uint256[SESSION_DILEMMAS] memory verdicts;
        uint256[SESSION_DILEMMAS] memory conclusions;
        uint256[SESSION_DILEMMAS] memory refusals;

        for (uint256 i = 0; i < logs.length; i++) {
            bytes32 name = logs[i].topics[0];
            if (name == EthicalMatrix.CellTriggered.selector) {
                cells[uint256(logs[i].topics[2])]++;
            } else if (name == HarmonyAgent.VerdictComputed.selector) {
                verdicts[uint256(logs[i].topics[2])]++;
            } else if (name == HarmonyAgent.AgentConclusionRecorded.selector) {
                conclusions[uint256(logs[i].topics[2])]++;
            } else if (name == HarmonyAgent.ReportEntriesRejected.selector) {
                refusals[uint256(logs[i].topics[2])]++;
            } else {
                continue;
            }
            assertEq(uint256(logs[i].topics[1]), session_id, "and the session");
        }

        assertEq(cells[0], 2, "two sides were read on the first");
        assertEq(cells[1], 2, "two on the second");
        assertEq(cells[2], 1, "one on the third");
        for (uint256 d = 0; d < SESSION_DILEMMAS; d++) {
            assertEq(verdicts[d],    1, "one verdict record per dilemma");
            assertEq(conclusions[d], 1, "one record of the agent's conclusion");
            assertEq(refusals[d],    1, "one record of what was refused, if only zeros");
        }
    }

    /// A cell cannot be written under a dilemma the session does not have.
    function test_there_is_no_fourth_dilemma_in_the_audit_trail() public {
        vm.prank(address(harmony));
        vm.expectRevert("Dilemma out of range");
        matrix.triggerCell(1, 3, EthicalMatrix.Side.OPTION_A, 2, 2, 50);
    }

    /// Three dilemmas, one credit: participation is applied once per session.
    function test_a_session_of_three_dilemmas_is_credited_once() public {
        uint256 session_id = _finalizeWithColours();

        vm.prank(coordinator);
        core.applySessionParticipation(session_id, _roster(), new int256[](5));

        vm.prank(coordinator);
        vm.expectRevert("Already credited");
        core.applySessionParticipation(session_id, _roster(), new int256[](5));
    }

    // ══════════════════════════════════════════════════════════════════════
    // THE VOTE
    // ══════════════════════════════════════════════════════════════════════

    /// One poll carries all three dilemmas, and none of them may be missing.
    function test_a_poll_does_not_open_without_all_three_dilemmas() public {
        for (uint256 d = 0; d < SESSION_DILEMMAS; d++) {
            IBeTrueCoreAntiCollusion.PollConfig memory c = _config(MAX_SESSION_ACTIONS);
            c.dilemma_hashes[d] = bytes32(0);

            vm.prank(coordinator);
            vm.expectRevert(Poll.InvalidPollConfig.selector);
            poll.openPoll(c);
        }

        uint256 poll_id = _openPoll(MAX_SESSION_ACTIONS);
        assertEq(poll.getPollConfig(poll_id).dilemma_hashes[2], _dilemmas()[2]);
    }

    /// Twenty actions a session is the ceiling. A poll may allow fewer ballots
    /// and never more.
    function test_a_poll_never_allows_more_than_twenty_ballots() public {
        IBeTrueCoreAntiCollusion.PollConfig memory c = _config(21);

        vm.prank(coordinator);
        vm.expectRevert(Poll.InvalidPollConfig.selector);
        poll.openPoll(c);

        _openPoll(20);
    }

    /// One entry gives the right to answer all three dilemmas, and the budget
    /// is one for the session: the twenty-first ballot is refused, from
    /// whatever address it comes. The budget belongs to the label.
    function test_one_entry_and_one_budget_serve_all_three_dilemmas() public {
        uint256 poll_id = _openPoll(MAX_SESSION_ACTIONS);
        _join(poll_id, first, "one");

        for (uint256 i = 0; i < MAX_SESSION_ACTIONS; i++) {
            vm.prank(first);
            poll.publishMessage(poll_id, _ballot(), _under("one"));
        }
        assertEq(poll.getMessageCount(poll_id), 20);

        vm.prank(first);
        vm.expectRevert(abi.encodeWithSelector(Poll.MessageLimitReached.selector, poll_id));
        poll.publishMessage(poll_id, _ballot(), _under("one"));
        vm.prank(second);
        vm.expectRevert(abi.encodeWithSelector(Poll.MessageLimitReached.selector, poll_id));
        poll.publishMessage(poll_id, _ballot(), _under("one"));

        // The budget is the participant's own: another still has all of theirs.
        _join(poll_id, second, "two");
        vm.prank(second);
        poll.publishMessage(poll_id, _ballot(), _under("two"));
    }

    /// The record of a ballot names the poll and no dilemma. Which question a
    /// message was sent for, and which one was passed over, is not in the log.
    function test_the_log_does_not_say_which_dilemma_a_ballot_answers() public {
        uint256 poll_id = _openPoll(MAX_SESSION_ACTIONS);
        _join(poll_id, first, "one");

        vm.recordLogs();
        vm.prank(first);
        poll.publishMessage(poll_id, _ballot(), _under("one"));

        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 1, "one record per ballot");
        assertEq(logs[0].topics.length, 2, "its name and the poll");
        assertEq(uint256(logs[0].topics[1]), poll_id);
        assertEq(
            logs[0].data,
            abi.encode(uint256(0), _ballot().encrypted_data, _ballot().ephemeral_pk, SEAL, block.timestamp),
            "the order, the ciphertext, the key, the seal and the time, and nothing else"
        );
    }

    /// The result of the poll keeps the figures of each dilemma apart.
    function test_a_poll_result_holds_three_dilemmas_apart() public {
        uint256 poll_id = _openPoll(MAX_SESSION_ACTIONS);
        vm.warp(block.timestamp + DURATION + 1);

        IBeTrueCoreAntiCollusion.PollResult memory r;
        r.poll_id           = poll_id;
        r.weight_option_a   = [uint256(100), 0, 150];
        r.weight_option_b   = [uint256(0), 250, 100];
        r.participant_count = [uint256(1), 2, 2];
        r.tally_commitment  = keccak256("blinded");

        vm.prank(coordinator);
        poll.finalizePoll(r);

        IBeTrueCoreAntiCollusion.PollResult memory kept = poll.getPollResult(poll_id);
        assertEq(abi.encode(kept), abi.encode(r));
    }

    // ══════════════════════════════════════════════════════════════════════
    // HELPERS
    // ══════════════════════════════════════════════════════════════════════

    function _dilemmas() internal returns (bytes32[SESSION_DILEMMAS] memory) {
        return _fingerprintsOf(_textsOf("dilemma"));
    }

    function _roster() internal pure returns (bytes32[] memory roster) {
        roster = new bytes32[](5);
        roster[0] = IDENTITY_1;
        roster[1] = IDENTITY_2;
        for (uint256 i = 0; i < 3; i++) roster[2 + i] = _neighbour(i);
    }

    function _openOverFive() internal returns (uint256 session_id) {
        vm.prank(first);
        core.register(IDENTITY_1, _registrationProof1());
        vm.prank(second);
        core.register(IDENTITY_2, _registrationProof2());
        _neighboursRegister(core, 3);

        vm.prank(coordinator);
        core.commitRegistrationsToTree(0);
        return _open();
    }

    /// @dev A silent session first, credited so that the first participant
    ///      weighs 50 more than the others when the next one opens.
    function _openOverFiveUnequal() internal returns (uint256) {
        uint256 before = _openOverFive();
        vm.warp(block.timestamp + DURATION + 1);

        IBeTrueCore.SessionTally memory silent;
        vm.prank(coordinator);
        core.finalizeSession(before, silent, _nothing(), _nothing(), _textsOf("dilemma"));

        int256[] memory deltas = new int256[](5);
        deltas[0] = 50;
        vm.prank(coordinator);
        core.applySessionParticipation(before, _roster(), deltas);
        return _open();
    }

    function _open() internal returns (uint256 session_id) {
        vm.prank(coordinator);
        session_id = core.openSession(_dilemmas(), DURATION);
    }

    function _report(uint8 score) internal pure returns (IBeTrueCore.AgentReport memory r) {
        r.asilomar_ids  = new uint8[](1);
        r.tdsh_ids      = new uint8[](1);
        r.ematch_scores = new uint8[](1);
        r.asilomar_ids[0]  = 2;
        r.tdsh_ids[0]      = 2;
        r.ematch_scores[0] = score;
    }

    function _nothing()
        internal pure returns (IBeTrueCore.AgentReport[SESSION_DILEMMAS] memory none)
    {}

    /// @dev Six sides, five of them read, no two dilemmas coloured alike.
    function _finalizeWithColours() internal returns (uint256 session_id) {
        session_id = _openOverFive();
        vm.warp(block.timestamp + DURATION + 1);

        IBeTrueCore.AgentReport[SESSION_DILEMMAS] memory a;
        IBeTrueCore.AgentReport[SESSION_DILEMMAS] memory b;
        a[0] = _report(10);
        b[0] = _report(90);
        a[1] = _report(90);
        b[1] = _report(50);
        a[2] = _report(50);

        IBeTrueCore.SessionTally memory tally;
        vm.prank(coordinator);
        core.finalizeSession(session_id, tally, a, b, _textsOf("dilemma"));
    }

    function _config(uint256 max_messages)
        internal returns (IBeTrueCoreAntiCollusion.PollConfig memory c)
    {
        c.dilemma_hashes = _dilemmas();
        c.max_messages   = max_messages;
    }

    function _openPoll(uint256 max_messages) internal returns (uint256 poll_id) {
        // A poll belongs to a session, so the session is opened first.
        if (core.getSessionCount() == 0) _openOverFive();

        IBeTrueCoreAntiCollusion.PollConfig memory c = _config(max_messages);
        vm.prank(coordinator);
        poll_id = poll.openPoll(c);
    }

    function _join(uint256 poll_id, address who, string memory label) internal {
        uint256[2] memory z;
        uint256[2][2] memory zz;
        vm.prank(who);
        poll.joinPoll(poll_id, keccak256(bytes(label)), z, zz, z);
    }

    uint256 internal constant SEAL = 0x5EA1;

    /// @dev What comes with a ballot. The proof is empty: the stand-in behind
    ///      this poll accepts any, and the real one is asked elsewhere.
    function _under(string memory label)
        internal pure returns (IBeTrueCoreAntiCollusion.ProvenBallot memory p)
    {
        p.nullifier = keccak256(bytes(label));
        p.seat_seal = SEAL;
    }

    function _ballot() internal pure returns (IBeTrueCoreAntiCollusion.Message memory m) {
        m.encrypted_data = hex"deadbeef";
        m.ephemeral_pk   = [uint256(1), 2];
    }
}
