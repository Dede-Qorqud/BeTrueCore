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
import "./CompositionTreeStub.sol";
import "./DilemmaTexts.sol";
import "./CommunityFixtures.sol";
import "./BallotVerifierStub.sol";

/// @title DilemmaTextTest
/// @notice A dilemma is hashed one way, its text is published with the result,
///         a poll asks the session's own questions, and a cell's record says
///         where it came from
/// @dev The roster is five neighbours, the fewest a session opens over. Nothing
///      in this file is about who chose what.
contract DilemmaTextTest is Test, DilemmaTexts, CommunityFixtures {

    EthicalMatrix  public matrix;
    HarmonyAgent   public harmony;
    VWUEngine      public engine;
    BeTrueCoreCore public core;
    Poll           public poll;

    address coordinator = address(0x2);

    uint256 constant DURATION = 1 days;

    /// A dilemma in Azerbaijani, in the form dilemmaFingerprint describes. The
    /// letters are the point: an accented letter can be written in two ways
    /// that look the same and hash differently, and this is the composed form.
    string constant PUBLISHED =
        unicode"Məktəbin həyətində nə salınsın?\n"
        unicode"Bağça\n"
        unicode"İdman meydançası\n"
        unicode"9f2c4e7a1b8d3f60c5a7e9124b6d8f03a1c3e5f7092b4d6e8fa0b1c2d3e4f506";

    /// What sha256sum, a program that has none of this code, prints for a file
    /// holding exactly the bytes above. To repeat it, write the four lines to a
    /// file with a single line feed between them and none at the end, and run
    ///     sha256sum dilemma.txt
    /// or, on Windows,
    ///     certutil -hashfile dilemma.txt SHA256
    bytes32 constant PRINTED_BY_SHA256SUM =
        0x3ff8ddba3c9a5be6462e1c8073e0cf0e850c9fc4faae1f4d9f4a4a7daf17684c;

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

        matrix.setHarmonyAgent(address(harmony));
        engine.setCoordinator(address(core));
        harmony.setCoordinator(address(core));
        _loadOneCell(EthicalMatrix.CellState.HIGH);

        address tree = address(new CompositionTreeStub(address(core), 1234));
        vm.prank(coordinator);
        core.setCompositionTree(tree);
        _neighboursRegister(core, 5);
        vm.prank(coordinator);
        core.commitRegistrationsToTree(0);

        // No entry is made here, so any address will do for the registry.
        poll = new Poll(
            address(0x9),
            coordinator,
            address(core),
            address(new BallotVerifierStub())
        );
    }

    // ══════════════════════════════════════════════════════════════════════
    // THE FINGERPRINT
    // ══════════════════════════════════════════════════════════════════════

    /// A stranger takes the published text, runs a tool of their own over it
    /// and gets the number the chain has held since the session opened.
    function test_a_stranger_gets_the_same_fingerprint_with_their_own_tool() public {
        string[SESSION_DILEMMAS] memory texts = _textsOf("dilemma");
        texts[1] = PUBLISHED;
        uint256 session_id = _open(texts);

        vm.recordLogs();
        _finalize(session_id, texts);

        string memory shown = _publishedTexts(vm.getRecordedLogs(), session_id)[1];
        assertEq(shown, PUBLISHED, "what is published is what was read");
        assertEq(
            core.getSession(session_id).dilemma_hashes[1],
            PRINTED_BY_SHA256SUM,
            "and the chain holds what the outside tool prints for it"
        );
    }

    /// Every line counts: the question, both options and the random line.
    function test_every_line_of_the_text_is_in_the_fingerprint() public pure {
        bytes32 whole = dilemmaFingerprint("Q\nA\nB\nr");
        assertTrue(whole != dilemmaFingerprint("q\nA\nB\nr"), "the question");
        assertTrue(whole != dilemmaFingerprint("Q\na\nB\nr"), "Option A");
        assertTrue(whole != dilemmaFingerprint("Q\nA\nb\nr"), "Option B");
        assertTrue(whole != dilemmaFingerprint("Q\nA\nB\ns"), "the random line");
        assertTrue(whole != dilemmaFingerprint("Q\nB\nA\nr"), "the order");
    }

    // ══════════════════════════════════════════════════════════════════════
    // THE TEXT COMES WITH THE RESULT
    // ══════════════════════════════════════════════════════════════════════

    /// The three texts go out with the result, each under its own number.
    function test_the_result_publishes_the_three_texts() public {
        string[SESSION_DILEMMAS] memory texts = _textsOf("dilemma");
        uint256 session_id = _open(texts);

        vm.recordLogs();
        _finalize(session_id, texts);

        string[SESSION_DILEMMAS] memory shown =
            _publishedTexts(vm.getRecordedLogs(), session_id);
        for (uint256 d = 0; d < SESSION_DILEMMAS; d++) {
            assertEq(shown[d], texts[d]);
        }
    }

    /// While the session runs the chain shows fingerprints and no text.
    function test_no_text_is_published_when_a_session_opens() public {
        vm.recordLogs();
        _open(_textsOf("dilemma"));

        Vm.Log[] memory logs = vm.getRecordedLogs();
        for (uint256 i = 0; i < logs.length; i++) {
            assertTrue(logs[i].topics[0] != BeTrueCoreCore.DilemmaPublished.selector);
        }
    }

    /// A result does not stand without the question it answers. One changed
    /// letter in any of the three texts refuses the whole of it, and the right
    /// texts still finish the session afterwards.
    function test_a_result_without_the_right_texts_is_refused() public {
        string[SESSION_DILEMMAS] memory texts = _textsOf("dilemma");
        uint256 session_id = _open(texts);
        vm.warp(block.timestamp + DURATION + 1);

        for (uint256 d = 0; d < SESSION_DILEMMAS; d++) {
            string[SESSION_DILEMMAS] memory altered = _textsOf("dilemma");
            bytes(altered[d])[0] = "D";
            _finalizeRefused(session_id, altered);

            altered[d] = "";
            _finalizeRefused(session_id, altered);
        }

        string[SESSION_DILEMMAS] memory swapped = _textsOf("dilemma");
        (swapped[0], swapped[1]) = (swapped[1], swapped[0]);
        _finalizeRefused(session_id, swapped);

        assertFalse(core.getSession(session_id).finalized, "nothing was closed");

        _finalize(session_id, texts);
        assertTrue(core.getSession(session_id).finalized);
    }

    // ══════════════════════════════════════════════════════════════════════
    // THE POLL ASKS WHAT THE SESSION ASKS
    // ══════════════════════════════════════════════════════════════════════

    /// The poll takes the session's number and the session's dilemmas.
    function test_a_poll_carries_the_number_of_its_session() public {
        string[SESSION_DILEMMAS] memory texts = _textsOf("dilemma");

        // The first session goes by without a poll. The second one's poll is
        // number two all the same.
        uint256 silent = _open(texts);
        _finalize(silent, texts);
        bytes32[] memory roster = new bytes32[](5);
        for (uint256 i = 0; i < 5; i++) roster[i] = _neighbour(i);
        vm.prank(coordinator);
        core.applySessionParticipation(silent, roster, new int256[](5));

        uint256 session_id = _open(texts);
        assertEq(_openPoll(_fingerprintsOf(texts)), session_id);
        assertEq(session_id, 2);
    }

    /// People cannot be asked one question while the session records another.
    function test_a_poll_with_other_dilemmas_does_not_open() public {
        bytes32[SESSION_DILEMMAS] memory own = _fingerprintsOf(_textsOf("dilemma"));
        uint256 session_id = _open(_textsOf("dilemma"));

        for (uint256 d = 0; d < SESSION_DILEMMAS; d++) {
            bytes32[SESSION_DILEMMAS] memory other = _fingerprintsOf(_textsOf("dilemma"));
            other[d] = dilemmaFingerprint("another question");
            _pollRefused(
                other,
                abi.encodeWithSelector(Poll.NotTheSessionDilemma.selector, session_id, d)
            );
        }

        // The same three in another order are another ballot.
        bytes32[SESSION_DILEMMAS] memory swapped = _fingerprintsOf(_textsOf("dilemma"));
        (swapped[1], swapped[2]) = (swapped[2], swapped[1]);
        _pollRefused(
            swapped,
            abi.encodeWithSelector(Poll.NotTheSessionDilemma.selector, session_id, 1)
        );

        assertEq(_openPoll(own), session_id, "its own three open it");
    }

    /// No session, no poll: neither before the first one nor after the last
    /// one has its result.
    function test_a_poll_needs_an_open_session() public {
        string[SESSION_DILEMMAS] memory texts = _textsOf("dilemma");
        bytes32[SESSION_DILEMMAS] memory own = _fingerprintsOf(texts);
        bytes memory refusal = abi.encodeWithSelector(Poll.NoOpenSession.selector);

        _pollRefused(own, refusal);

        uint256 session_id = _open(texts);
        _finalize(session_id, texts);
        _pollRefused(own, refusal);
    }

    /// One session, one poll. A second would give everyone a second ballot box.
    function test_a_session_has_one_poll() public {
        string[SESSION_DILEMMAS] memory texts = _textsOf("dilemma");
        uint256 session_id = _open(texts);
        _openPoll(_fingerprintsOf(texts));

        _pollRefused(
            _fingerprintsOf(texts),
            abi.encodeWithSelector(Poll.PollAlreadyOpened.selector, session_id)
        );
    }

    /// One set of hours. The poll takes ballots up to the session's last second
    /// and closes with it, even when it was opened later than the session.
    function test_a_poll_closes_when_its_session_does() public {
        string[SESSION_DILEMMAS] memory texts = _textsOf("dilemma");
        bytes32[SESSION_DILEMMAS] memory own = _fingerprintsOf(texts);
        uint256 session_id = _open(texts);
        IBeTrueCore.Session memory s = core.getSession(session_id);

        vm.warp(s.start_time + 5 minutes);
        vm.expectEmit(true, true, true, true, address(poll));
        emit IBeTrueCoreAntiCollusion.PollOpened(session_id, own, s.start_time, s.end_time);
        _openPoll(own);

        vm.warp(s.end_time - 1);
        assertTrue(core.isSessionActive(session_id), "the last second of the session");
        assertTrue(poll.isPollActive(session_id), "is the last second of the poll");

        vm.warp(s.end_time);
        assertFalse(core.isSessionActive(session_id));
        assertFalse(poll.isPollActive(session_id));
        assertEq(
            uint8(poll.getPollState(session_id)),
            uint8(IBeTrueCoreAntiCollusion.PollState.LOCKED)
        );
        IBeTrueCoreAntiCollusion.Message memory late;
        IBeTrueCoreAntiCollusion.ProvenBallot memory proven;
        vm.expectRevert(abi.encodeWithSelector(Poll.PollNotActive.selector, session_id));
        poll.publishMessage(session_id, late, proven);
    }

    /// A session whose time is over opens no poll, though its result is not out.
    function test_no_poll_opens_after_the_session_closed() public {
        string[SESSION_DILEMMAS] memory texts = _textsOf("dilemma");
        bytes32[SESSION_DILEMMAS] memory own = _fingerprintsOf(texts);
        uint256 session_id = _open(texts);

        vm.warp(core.getSession(session_id).end_time);
        _pollRefused(own, abi.encodeWithSelector(Poll.NoOpenSession.selector));
    }

    // ══════════════════════════════════════════════════════════════════════
    // WHAT A CELL'S RECORD SAYS ABOUT ITSELF
    // ══════════════════════════════════════════════════════════════════════

    /// The record names the side, the version of the map in force and whose
    /// word the score is.
    function test_a_cell_record_says_side_version_and_source() public {
        string[SESSION_DILEMMAS] memory texts = _textsOf("dilemma");
        uint256 session_id = _open(texts);

        // The map is loaded again before the reading, so the version is 2.
        _loadOneCell(EthicalMatrix.CellState.MEDIUM);

        IBeTrueCore.AgentReport[SESSION_DILEMMAS] memory a;
        IBeTrueCore.AgentReport[SESSION_DILEMMAS] memory b;
        a[0] = _report(90);
        b[0] = _report(10);

        vm.warp(block.timestamp + DURATION + 1);
        vm.recordLogs();
        IBeTrueCore.SessionTally memory tally;
        vm.prank(coordinator);
        core.finalizeSession(session_id, tally, a, b, texts);

        Vm.Log[] memory logs = vm.getRecordedLogs();
        uint256 seen;
        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].topics[0] != EthicalMatrix.CellTriggered.selector) continue;
            (, , uint256 version, uint8 score, bytes32 source, ) = abi.decode(
                logs[i].data,
                (uint8, uint8, uint256, uint8, bytes32, EthicalMatrix.Verdict)
            );
            EthicalMatrix.Side side = EthicalMatrix.Side(uint256(logs[i].topics[3]));

            assertEq(version, 2, "the version the priority was taken from");
            assertEq(source, bytes32("agent testimony"), "readable in a raw log");
            assertEq(
                score,
                side == EthicalMatrix.Side.OPTION_A ? 90 : 10,
                "and the side is the one the score was read on"
            );
            seen++;
        }
        assertEq(seen, 2, "one cell on each side");
    }

    /// Silence has no colour, so there is no way to record a cell for it: the
    /// type holds A and B, and a third value is refused.
    function test_no_cell_can_be_recorded_for_silence() public {
        (bool ok, ) = _triggerRaw(1);
        assertTrue(ok, "Option B is recorded");

        (ok, ) = _triggerRaw(2);
        assertFalse(ok, "there is no third side");
    }

    // ══════════════════════════════════════════════════════════════════════
    // HELPERS
    // ══════════════════════════════════════════════════════════════════════

    function _loadOneCell(EthicalMatrix.CellState priority) internal {
        uint8[] memory a = new uint8[](1);
        uint8[] memory t = new uint8[](1);
        EthicalMatrix.CellState[] memory p = new EthicalMatrix.CellState[](1);
        EthicalMatrix.AgentType[] memory g = new EthicalMatrix.AgentType[](1);
        a[0] = 2;
        t[0] = 2;
        p[0] = priority;
        g[0] = EthicalMatrix.AgentType.ANALYST;
        matrix.populateCells(a, t, p, g);
    }

    function _open(string[SESSION_DILEMMAS] memory texts)
        internal returns (uint256 session_id)
    {
        vm.prank(coordinator);
        session_id = core.openSession(_fingerprintsOf(texts), DURATION);
    }

    function _finalize(uint256 session_id, string[SESSION_DILEMMAS] memory texts)
        internal
    {
        IBeTrueCore.SessionTally memory tally;
        IBeTrueCore.AgentReport[SESSION_DILEMMAS] memory none;
        vm.warp(block.timestamp + DURATION + 1);
        vm.prank(coordinator);
        core.finalizeSession(session_id, tally, none, none, texts);
    }

    function _finalizeRefused(uint256 session_id, string[SESSION_DILEMMAS] memory texts)
        internal
    {
        IBeTrueCore.SessionTally memory tally;
        IBeTrueCore.AgentReport[SESSION_DILEMMAS] memory none;
        vm.prank(coordinator);
        vm.expectRevert("Text does not match");
        core.finalizeSession(session_id, tally, none, none, texts);
    }

    function _publishedTexts(Vm.Log[] memory logs, uint256 session_id)
        internal pure returns (string[SESSION_DILEMMAS] memory texts)
    {
        uint256 seen;
        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].topics[0] != BeTrueCoreCore.DilemmaPublished.selector) continue;
            assertEq(uint256(logs[i].topics[1]), session_id, "under its session");
            texts[uint256(logs[i].topics[2])] = abi.decode(logs[i].data, (string));
            seen++;
        }
        assertEq(seen, SESSION_DILEMMAS, "one record for each dilemma");
    }

    function _config(bytes32[SESSION_DILEMMAS] memory hashes)
        internal pure returns (IBeTrueCoreAntiCollusion.PollConfig memory c)
    {
        c.dilemma_hashes = hashes;
        c.max_messages   = 20;
    }

    function _openPoll(bytes32[SESSION_DILEMMAS] memory hashes)
        internal returns (uint256)
    {
        vm.prank(coordinator);
        return poll.openPoll(_config(hashes));
    }

    function _pollRefused(bytes32[SESSION_DILEMMAS] memory hashes, bytes memory reason)
        internal
    {
        vm.prank(coordinator);
        vm.expectRevert(reason);
        poll.openPoll(_config(hashes));
    }

    function _report(uint8 score) internal pure returns (IBeTrueCore.AgentReport memory r) {
        r.asilomar_ids  = new uint8[](1);
        r.tdsh_ids      = new uint8[](1);
        r.ematch_scores = new uint8[](1);
        r.asilomar_ids[0]  = 2;
        r.tdsh_ids[0]      = 2;
        r.ematch_scores[0] = score;
    }

    /// @dev Written out by hand, because the compiler will not let a call name
    ///      a side that does not exist.
    function _triggerRaw(uint256 side) internal returns (bool, bytes memory) {
        vm.prank(address(harmony));
        return address(matrix).call(
            abi.encodeWithSelector(
                EthicalMatrix.triggerCell.selector, 1, 0, side, 2, 2, 50
            )
        );
    }
}
