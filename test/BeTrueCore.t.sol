// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../src/IBeTrueCore.sol";
import "../src/BeTrueCoreCore.sol";
import "../src/EthicalMatrix.sol";
import "../src/HarmonyAgent.sol";
import "../src/VWUEngine.sol";
import "../contracts/RegistrationVerifier.sol";
import "./RegistrationFixtures.sol";
import "./DilemmaTexts.sol";
import "./CompositionTreeStub.sol";

/// @title BeTrueCoreTest
/// @notice Foundry unit tests for BeTrueCore Developer Package v0.3
/// @dev Run with: forge test -v
///      BeTrueCore Developer Package v0.3
///      github.com/Dede-Qorqud/BeTrueCore

contract BeTrueCoreTest is Test, RegistrationFixtures, DilemmaTexts {

    // ─────────────────────────────────────────────────────────────
    // CONTRACTS
    // ─────────────────────────────────────────────────────────────

    EthicalMatrix  public matrix;
    HarmonyAgent   public harmony;
    VWUEngine      public vwuEngine;
    BeTrueCoreCore public core;

    // ─────────────────────────────────────────────────────────────
    // TEST ADDRESSES
    // ─────────────────────────────────────────────────────────────

    address deployer     = address(0x1);
    address coordinator  = address(0x2);
    address participant  = address(0x3);
    address participant2 = address(0x4);

    // ─────────────────────────────────────────────────────────────
    // TEST IDENTITY COMMITMENTS
    // ─────────────────────────────────────────────────────────────
    // Deliberately NOT derived from any address: a commitment that anyone
    // can recompute from an address is not a pseudonym.

    // IDENTITY_1 and IDENTITY_2 come from RegistrationFixtures: since
    // register() reads its proof, an identity has to be a real output of
    // NINCommitment.circom with the proof that goes with it. Still derived
    // from no address.

    // ─────────────────────────────────────────────────────────────
    // SETUP
    // ─────────────────────────────────────────────────────────────

    RegistrationVerifier internal registrationVerifier;

    /// @dev The value the stand-in tree answers currentRoot() with. Deliberately
    ///      a small plain number and not a hash: nothing here is a Merkle root
    ///      of anything. The promise that a session keeps the root it took is
    ///      asserted in test/Assertions.t.sol, not here.
    uint256 constant STUB_ROOT = 1234;

    /// @dev Stands in for the composition tree. See test/CompositionTreeStub.sol
    ///      for why these suites do not deploy the real one.
    CompositionTreeStub public tree;

    function setUp() public {
        vm.startPrank(deployer);

        // Deploy contracts in order
        matrix    = new EthicalMatrix();
        vwuEngine = new VWUEngine(coordinator);
        harmony   = new HarmonyAgent(address(matrix));
        registrationVerifier = new RegistrationVerifier();
        core      = new BeTrueCoreCore(
            coordinator,
            address(matrix),
            address(harmony),
            address(vwuEngine),
            address(registrationVerifier)
        );

        // The tree takes the core's address in its own constructor, so it
        // cannot exist until the core does — which is the whole reason the
        // wire below is a call and not a constructor argument.
        tree = new CompositionTreeStub(address(core), STUB_ROOT);

        // Register HarmonyAgent as the only writer of audit events
        matrix.setHarmonyAgent(address(harmony));

        // The engine's coordinator is the core contract itself. The
        // anti-collusion coordinator address talks to core, never to the engine.
        vwuEngine.setCoordinator(address(core));

        // Finalization recomputes the verdict through HarmonyAgent, and
        // computeFinalVerdict is onlyCoordinator there, so the core has to
        // hold that role too.
        harmony.setCoordinator(address(core));
        // Populate a subset of the 736-point matrix for testing
        _populateTestMatrix();

        vm.stopPrank();

        // Wired by the coordinator, not by the deployer: setCompositionTree is
        // onlyCoordinator, and the deployer has no say over this contract once
        // the constructor has run. Without it openSession reverts, and every
        // test here that opens a session would fail on the wire rather than on
        // what it means to check.
        vm.prank(coordinator);
        core.setCompositionTree(address(tree));
    }
    /// @dev Populate the canonical nine cells of the 736-point map — three per
    ///      agent type. The map assigns every TDSH parameter to exactly one
    ///      agent: T01–T08 to the Analyst, T09–T16 to the Strategist, T17–T32
    ///      to the Sentinel. A canonical cell of an agent therefore lies in
    ///      that agent's own band, and all nine below are CRITICAL in the map.
    function _populateTestMatrix() internal {
        uint8[]  memory a_ids      = new uint8[](9);
        uint8[]  memory t_ids      = new uint8[](9);
        EthicalMatrix.CellState[] memory priorities = new EthicalMatrix.CellState[](9);
        EthicalMatrix.AgentType[] memory agents     = new EthicalMatrix.AgentType[](9);

        // Analyst canonical cells — T01–T08
        a_ids[0] = 6;  t_ids[0] = 2;  priorities[0] = EthicalMatrix.CellState.CRITICAL; agents[0] = EthicalMatrix.AgentType.ANALYST;   // A06×T02
        a_ids[1] = 12; t_ids[1] = 4;  priorities[1] = EthicalMatrix.CellState.CRITICAL; agents[1] = EthicalMatrix.AgentType.ANALYST;   // A12×T04
        a_ids[2] = 10; t_ids[2] = 8;  priorities[2] = EthicalMatrix.CellState.CRITICAL; agents[2] = EthicalMatrix.AgentType.ANALYST;   // A10×T08

        // Strategist canonical cells — T09–T16
        a_ids[3] = 17; t_ids[3] = 16; priorities[3] = EthicalMatrix.CellState.CRITICAL; agents[3] = EthicalMatrix.AgentType.STRATEGIST; // A17×T16
        a_ids[4] = 16; t_ids[4] = 14; priorities[4] = EthicalMatrix.CellState.CRITICAL; agents[4] = EthicalMatrix.AgentType.STRATEGIST; // A16×T14
        a_ids[5] = 14; t_ids[5] = 9;  priorities[5] = EthicalMatrix.CellState.CRITICAL; agents[5] = EthicalMatrix.AgentType.STRATEGIST; // A14×T09

        // Sentinel canonical cells — T17–T32
        a_ids[6] = 18; t_ids[6] = 29; priorities[6] = EthicalMatrix.CellState.CRITICAL; agents[6] = EthicalMatrix.AgentType.SENTINEL;  // A18×T29
        a_ids[7] = 19; t_ids[7] = 26; priorities[7] = EthicalMatrix.CellState.CRITICAL; agents[7] = EthicalMatrix.AgentType.SENTINEL;  // A19×T26
        a_ids[8] = 11; t_ids[8] = 30; priorities[8] = EthicalMatrix.CellState.CRITICAL; agents[8] = EthicalMatrix.AgentType.SENTINEL;  // A11×T30

        matrix.populateCells(a_ids, t_ids, priorities, agents);
    }

    // ─────────────────────────────────────────────────────────────
    // ETHICAL MATRIX TESTS
    // ─────────────────────────────────────────────────────────────

    function test_CellWeight_Critical() public {
        uint8 weight = matrix.getCellWeight(6, 2); // A06×T02 = CRITICAL
        assertEq(weight, 3, "CRITICAL cell should have weight 3");
    }

    function test_CellWeight_Unset() public {
        uint8 weight = matrix.getCellWeight(1, 1); // unpopulated = SUPERPOSITION
        assertEq(weight, 0, "Unpopulated cell should have weight 0 (SUPERPOSITION)");
    }

    function test_ComputeVerdict_Red() public {
        EthicalMatrix.Verdict v = matrix.computeVerdict(30); // < 40
        assertEq(uint8(v), uint8(EthicalMatrix.Verdict.RED), "Score 30 should be RED");
    }

    function test_ComputeVerdict_Yellow() public {
        EthicalMatrix.Verdict v = matrix.computeVerdict(55); // 40–69
        assertEq(uint8(v), uint8(EthicalMatrix.Verdict.YELLOW), "Score 55 should be YELLOW");
    }

    function test_ComputeVerdict_Green() public {
        EthicalMatrix.Verdict v = matrix.computeVerdict(80); // >= 70
        assertEq(uint8(v), uint8(EthicalMatrix.Verdict.GREEN), "Score 80 should be GREEN");
    }

    function test_ComputeVerdict_Boundary_40() public {
        EthicalMatrix.Verdict v = matrix.computeVerdict(40);
        assertEq(uint8(v), uint8(EthicalMatrix.Verdict.YELLOW), "Score 40 should be YELLOW (boundary)");
    }

    function test_ComputeVerdict_Boundary_70() public {
        EthicalMatrix.Verdict v = matrix.computeVerdict(70);
        assertEq(uint8(v), uint8(EthicalMatrix.Verdict.GREEN), "Score 70 should be GREEN (boundary)");
    }

    function test_ComputeVerdict_ZeroIsMeasuredNotAbsent() public {
        // A score of zero is a measurement whose result is zero — not the
        // absence of a measurement. It must be RED, never UNDETERMINED and
        // never GREEN.
        EthicalMatrix.Verdict v = matrix.computeVerdict(0);
        assertEq(uint8(v), uint8(EthicalMatrix.Verdict.RED), "Score 0 should be RED");
        assertTrue(
            uint8(v) != uint8(EthicalMatrix.Verdict.UNDETERMINED),
            "A measured zero must not be reported as no measurement"
        );
    }

    function test_CellAgent_Strategist() public {
        EthicalMatrix.AgentType agent = matrix.getCellAgent(17, 16); // A17×T16
        assertEq(uint8(agent), uint8(EthicalMatrix.AgentType.STRATEGIST), "A17xT16 should be STRATEGIST");
    }

    function test_CellAgent_Analyst() public {
        EthicalMatrix.AgentType agent = matrix.getCellAgent(6, 2); // A06×T02
        assertEq(uint8(agent), uint8(EthicalMatrix.AgentType.ANALYST), "A06xT02 should be ANALYST");
    }

    function test_CellAgent_Sentinel() public {
        EthicalMatrix.AgentType agent = matrix.getCellAgent(18, 29); // A18×T29
        assertEq(uint8(agent), uint8(EthicalMatrix.AgentType.SENTINEL), "A18xT29 should be SENTINEL");
    }

    // ─────────────────────────────────────────────────────────────
    // HARMONY AGENT TESTS
    // ─────────────────────────────────────────────────────────────

    function test_HarmonyAgent_AllGreen() public {
        uint8[] memory a_ids  = new uint8[](3);
        uint8[] memory t_ids  = new uint8[](3);
        uint8[] memory scores = new uint8[](3);

        a_ids[0] = 6;  t_ids[0] = 2;  scores[0] = 90; // A06×T02 CRITICAL weight=3 score=90
        a_ids[1] = 12; t_ids[1] = 4;  scores[1] = 85; // A12×T04 CRITICAL weight=3 score=85
        a_ids[2] = 10; t_ids[2] = 8;  scores[2] = 80; // A10×T08 CRITICAL weight=3 score=80

        // Expected: (90×3 + 85×3 + 80×3) / (3+3+3) = 765/9 = 85 → GREEN
        (EthicalMatrix.Verdict verdict, uint256 score, ) = harmony.previewVerdict(a_ids, t_ids, scores);
        assertEq(uint8(verdict), uint8(EthicalMatrix.Verdict.GREEN), "All high scores should be GREEN");
        assertEq(score, 85, "Aggregate score should be 85");
    }

    function test_HarmonyAgent_CriticalRed() public {
        uint8[] memory a_ids  = new uint8[](2);
        uint8[] memory t_ids  = new uint8[](2);
        uint8[] memory scores = new uint8[](2);

        a_ids[0] = 6;  t_ids[0] = 2;  scores[0] = 10; // CRITICAL weight=3 score=10 → RED
        a_ids[1] = 12; t_ids[1] = 4;  scores[1] = 80; // CRITICAL weight=3 score=80 → GREEN

        // The aggregate is still computed: (10×3 + 80×3) / 6 = 270/6 = 45, which
        // on its own would read YELLOW. It does not decide here. A CRITICAL cell
        // is a direct, safety-critical intersection, and a breach of one is not
        // a quantity to be averaged away by sound cells beside it: a CRITICAL
        // cell whose own score falls in the RED band forces this side's verdict
        // to RED, whatever the mean. The score and the verdict are therefore
        // checked separately — the arithmetic is not the finding.
        (EthicalMatrix.Verdict verdict, uint256 score, ) = harmony.previewVerdict(a_ids, t_ids, scores);
        assertEq(uint8(verdict), uint8(EthicalMatrix.Verdict.RED), "A breached CRITICAL cell forces RED");
        assertEq(score, 45, "Aggregate score should be 45");
    }

    function test_HarmonyAgent_NoActiveCells() public {
        uint8[] memory a_ids  = new uint8[](1);
        uint8[] memory t_ids  = new uint8[](1);
        uint8[] memory scores = new uint8[](1);

        a_ids[0] = 1; t_ids[0] = 1; scores[0] = 50; // unpopulated = SUPERPOSITION weight=0

        // SUPERPOSITION cells are excluded, so no cell was measured. That is
        // reported as UNDETERMINED. Green is a finding, never a default: a
        // verdict of GREEN here would state that something was measured and
        // found sound, which is false.
        (EthicalMatrix.Verdict verdict, uint256 score, ) = harmony.previewVerdict(a_ids, t_ids, scores);
        assertEq(
            uint8(verdict),
            uint8(EthicalMatrix.Verdict.UNDETERMINED),
            "No active cells -> UNDETERMINED, not GREEN"
        );
        assertEq(score, 0, "No active cells -> no score");
    }

    function test_HarmonyAgent_SameMeasureForBothSides() public {
        // One measure for both sides of a dilemma — the same map, the same
        // thresholds — and a colour of its own for each side. Equal
        // application means one measure, not one colour.
        uint8[] memory a_ids  = new uint8[](1);
        uint8[] memory t_ids  = new uint8[](1);
        uint8[] memory side_a = new uint8[](1);
        uint8[] memory side_b = new uint8[](1);

        a_ids[0] = 6; t_ids[0] = 2;   // A06xT02, CRITICAL, weight 3
        side_a[0] = 75;               // >= 70 -> GREEN
        side_b[0] = 30;               // <  40 -> RED

        (EthicalMatrix.Verdict verdict_a, , ) = harmony.previewVerdict(a_ids, t_ids, side_a);
        (EthicalMatrix.Verdict verdict_b, , ) = harmony.previewVerdict(a_ids, t_ids, side_b);

        assertEq(uint8(verdict_a), uint8(EthicalMatrix.Verdict.GREEN), "Side A at 75 should be GREEN");
        assertEq(uint8(verdict_b), uint8(EthicalMatrix.Verdict.RED), "Side B at 30 should be RED");
        assertTrue(
            uint8(verdict_a) != uint8(verdict_b),
            "Each side carries its own colour, not one colour for the whole session"
        );

        // And the measure itself does not depend on which side it is applied
        // to: identical input, identical verdict.
        (EthicalMatrix.Verdict repeat_a, , ) = harmony.previewVerdict(a_ids, t_ids, side_a);
        assertEq(uint8(repeat_a), uint8(verdict_a), "The same input must yield the same verdict on either side");
    }

    // ─────────────────────────────────────────────────────────────
    // VWU ENGINE TESTS
    // ─────────────────────────────────────────────────────────────

    /// @dev Helper: one computed session contribution.
    ///      The engine receives the result of the calculation, never its
    ///      inputs: completed steps, prompt flags and support levels stay in
    ///      the protocol, because a call's arguments are public (lens B5).
    function _contribution(address p, int256 delta, uint256 ts)
        internal pure returns (VWUEngine.SessionResult memory)
    {
        return VWUEngine.SessionResult({
            participant:       p,
            delta:             delta,
            session_timestamp: ts
        });
    }

    // There are no personal getters to test. They were removed by the lens B4
    // revision: the record is keyed by an address derived from the commitment,
    // nobody holds the key to it, and the functions returned an empty record to
    // every caller. A participant reads their own colours and points in the
    // application. What these tests check instead is what the engine publishes.

    function test_VWU_UnregisteredIsNotKnown() public {
        vm.prank(address(core));
        assertFalse(
            vwuEngine.isRegistered(participant),
            "An unregistered participant must not be known to the engine"
        );
    }

    function test_VWU_RegistrationIsCoordinatorOnly() public {
        vm.prank(participant);
        vm.expectRevert(VWUEngine.NotCoordinator.selector);
        vwuEngine.initializeParticipant(participant);
    }

    function test_VWU_BaseGrantedAtRegistration() public {
        vm.startPrank(address(core));
        vwuEngine.initializeParticipant(participant);
        assertTrue(
            vwuEngine.isRegistered(participant),
            "Registration must make the participant known to the engine"
        );
        vm.stopPrank();

        (uint256 solo, uint256 selfly, , , , ) = vwuEngine.getStatusDistribution();
        assertEq(selfly, 1, "Registration must place one star at the entry level");
        assertEq(
            solo,
            0,
            "SOLO stays empty while the base equals the SELFLY threshold"
        );
    }

    function test_VWU_UpdateRequiresRegistration() public {
        vm.prank(address(core));
        vm.expectRevert(
            abi.encodeWithSelector(VWUEngine.NotRegistered.selector, participant)
        );
        vwuEngine.updateVWU(_contribution(participant, 500, block.timestamp));
    }

    function test_VWU_OnlyCoordinator() public {
        vm.prank(address(core));
        vwuEngine.initializeParticipant(participant);

        vm.prank(participant); // not the coordinator
        vm.expectRevert(VWUEngine.NotCoordinator.selector);
        vwuEngine.updateVWU(_contribution(participant, 500, block.timestamp));
    }

    function test_VWU_NeverFallsBelowBase() public {
        vm.startPrank(address(core));
        vwuEngine.initializeParticipant(participant);
        // A contribution far below the floor. The rating already sits at the
        // base, so nothing can come off it and the applied delta is zero.
        int256 applied =
            vwuEngine.updateVWU(_contribution(participant, -100000, block.timestamp));
        vm.stopPrank();

        assertEq(applied, 0, "VWU must never fall below the non-burnable base");
    }

    function test_VWU_RationalFilterIsCounted() public {
        uint256 filter_before = vwuEngine.filterTotal();

        vm.startPrank(address(core));
        vwuEngine.initializeParticipant(participant);
        vwuEngine.updateVWU(_contribution(participant, -100000, block.timestamp));
        vm.stopPrank();

        assertEq(
            vwuEngine.filterTotal(),
            filter_before + 1,
            "A negative contribution is the rational filter and must be counted"
        );
    }

    function test_VWU_AbsenceDoesNotReduce() public {
        vm.startPrank(address(core));
        vwuEngine.initializeParticipant(participant);
        vwuEngine.updateVWU(_contribution(participant, 500, block.timestamp));

        vm.warp(block.timestamp + 200 days);

        int256 applied_after_absence =
            vwuEngine.updateVWU(_contribution(participant, 500, block.timestamp));
        vm.stopPrank();

        assertEq(
            applied_after_absence,
            500,
            "Absence must reduce neither the rating nor the next delta"
        );
    }

    // ─────────────────────────────────────────────────────────────
    // CORE CONTRACT TESTS
    // ─────────────────────────────────────────────────────────────

    function test_Core_RegisterParticipant() public {
        bytes memory zk_proof = _registrationProof1();

        vm.prank(participant);
        core.register(IDENTITY_1, zk_proof);

        assertEq(core.getParticipantCount(), 1, "Registry should hold one participant");
    }

    function test_Core_RegistryIsAggregateOnly() public {
        bytes memory zk_proof = _registrationProof1();

        vm.prank(participant);
        core.register(IDENTITY_1, zk_proof);
        vm.prank(participant2);
        core.register(IDENTITY_2, _registrationProof2());

        // The contract reports how many are registered, never who.
        assertEq(core.getParticipantCount(), 2, "Registry should hold two participants");
    }

    function test_Core_RegisterGrantsBaseScore() public {
        bytes memory zk_proof = _registrationProof1();

        vm.prank(participant);
        core.register(IDENTITY_1, zk_proof);

        // Registration is one operation across two contracts: core calls the
        // engine, and the engine grants the base score. No getter returns that
        // score — the balance is read in the application — so what is checked
        // here is what the engine publishes: one star appears at the entry
        // level.
        (uint256 solo, uint256 selfly, , , , ) = vwuEngine.getStatusDistribution();
        assertEq(selfly, 1, "Registration must place one star at the entry level");
        assertEq(solo, 0, "SOLO stays empty while the base equals the SELFLY threshold");
    }

    function test_Core_DoubleRegisterFails() public {
        bytes memory zk_proof = _registrationProof1();

        vm.startPrank(participant);
        core.register(IDENTITY_1, zk_proof);

        vm.expectRevert("Already registered");
        core.register(IDENTITY_1, zk_proof);
        vm.stopPrank();
    }

    function test_Core_OpenSession() public {
        // Opening a session is behind onlyCoordinator, and the coordinator is
        // the address passed to the constructor in setUp — not the deployer.
        vm.prank(coordinator);
        uint256 session_id = core.openSession(
            _three("Should the community allocate budget to education or infrastructure?"),
            3600
        );

        assertTrue(session_id > 0, "Session ID should be positive");
        assertTrue(core.isSessionActive(session_id), "Session should be active after opening");
    }

    function test_Core_SessionInactiveAfterTimeLock() public {
        vm.prank(coordinator);
        uint256 session_id = core.openSession(_three("Test dilemma"), 3600);

        // Warp past time lock
        vm.warp(block.timestamp + 3601);

        assertFalse(core.isSessionActive(session_id), "Session should be inactive after time lock");
    }

    /// @dev The three dilemmas of a session, told apart by one word. The first
    ///      is the one these tests act on; the other two only have to be there.
    function _three(string memory name)
        internal returns (bytes32[SESSION_DILEMMAS] memory)
    {
        return _fingerprintsOf(_textsOf(name));
    }

    /// @dev Two sides on the first dilemma; on the other two nobody chose. The
    ///      silent row is not here because it is not submitted.
    function _tally(
        uint256 count_a,
        uint256 weight_a,
        uint256 count_b,
        uint256 weight_b
    ) internal pure returns (IBeTrueCore.SessionTally memory tally) {
        tally.dilemmas[0] = IBeTrueCore.DilemmaTally({
            count_option_a: count_a,
            total_weight_a: weight_a,
            count_option_b: count_b,
            total_weight_b: weight_b
        });
        tally.zk_proof_hash = keccak256("valid_zk_proof");
    }

    /// @dev Helper: over a roster of two participants, one on each side of the
    ///      first dilemma and nobody on either side of the other two.
    function _panorama(uint256 base)
        internal pure returns (IBeTrueCore.SessionTally memory)
    {
        return _tally(1, base, 1, base);
    }

    /// @dev An empty report: no cells read on that side, so the map has nothing
    ///      to measure and the verdict comes back UNDETERMINED.
    function _noReport() internal pure returns (IBeTrueCore.AgentReport memory) {
        return IBeTrueCore.AgentReport({
            asilomar_ids:  new uint8[](0),
            tdsh_ids:      new uint8[](0),
            ematch_scores: new uint8[](0),
            agent_verdict: IBeTrueCore.Verdict.UNDETERMINED
        });
    }

    /// @dev A report naming one cell, the score read in it, and the conclusion
    ///      the agent drew from it.
    function _report(uint8 asilomar, uint8 tdsh, uint8 score, IBeTrueCore.Verdict v)
        internal pure returns (IBeTrueCore.AgentReport memory)
    {
        uint8[] memory ids = new uint8[](1);
        uint8[] memory tds = new uint8[](1);
        uint8[] memory sc  = new uint8[](1);
        ids[0] = asilomar;
        tds[0] = tdsh;
        sc[0]  = score;
        return IBeTrueCore.AgentReport({
            asilomar_ids:  ids,
            tdsh_ids:      tds,
            ematch_scores: sc,
            agent_verdict: v
        });
    }

    /// @dev The same report on the first dilemma and nothing read on the others.
    function _onFirst(IBeTrueCore.AgentReport memory first)
        internal pure
        returns (IBeTrueCore.AgentReport[SESSION_DILEMMAS] memory reports)
    {
        reports[0] = first;
        reports[1] = _noReport();
        reports[2] = _noReport();
    }

    /// @dev Finalize with nothing reported on either side.
    function _finalize(uint256 session_id, IBeTrueCore.SessionTally memory tally)
        internal
    {
        core.finalizeSession(
            session_id,
            tally,
            _onFirst(_noReport()),
            _onFirst(_noReport()),
            _textsOf("Test dilemma")
        );
    }

    /// @dev Helper: register two participants, write them into the tree, and
    ///      open a session over them. A session's roster is what the tree
    ///      holds, so the queue is written in before it opens.
    function _sessionOverTwo() internal returns (uint256 session_id) {
        bytes memory zk_proof = _registrationProof1();

        vm.prank(participant);
        core.register(IDENTITY_1, zk_proof);
        vm.prank(participant2);
        core.register(IDENTITY_2, _registrationProof2());

        vm.prank(coordinator);
        core.commitRegistrationsToTree(0);

        vm.prank(coordinator);
        session_id = core.openSession(_three("Test dilemma"), 3600);
    }

    function test_Core_VerdictIsUndeterminedBeforeFinalization() public {
        vm.prank(coordinator);
        uint256 session_id = core.openSession(_three("Test dilemma"), 3600);

        IBeTrueCore.Session memory s = core.getSession(session_id);
        assertEq(
            uint8(s.verdict_option_a[0]),
            uint8(IBeTrueCore.Verdict.UNDETERMINED),
            "An unmeasured session must read as UNDETERMINED, never as RED or GREEN"
        );
        assertEq(
            uint8(s.verdict_option_b[0]),
            uint8(IBeTrueCore.Verdict.UNDETERMINED),
            "An unmeasured session must read as UNDETERMINED, never as RED or GREEN"
        );
    }

    function test_Core_FinalizeSession() public {
        uint256 session_id = _sessionOverTwo();
        uint256 base = vwuEngine.VWU_BASE();

        // Warp past time lock
        vm.warp(block.timestamp + 3601);

        // One cell per side, both CRITICAL in this matrix. Option A is read at
        // 50, which is the YELLOW band and not a breach; Option B at 90, which
        // is GREEN. The colours asserted below are what the map gives from
        // those cells — the agent's own conclusion agrees here, and either way
        // it is not what gets stored.
        vm.prank(coordinator);
        core.finalizeSession(
            session_id,
            _panorama(base),
            _onFirst(_report(6,  2, 50, IBeTrueCore.Verdict.YELLOW)),
            _onFirst(_report(12, 4, 90, IBeTrueCore.Verdict.GREEN)),
            _textsOf("Test dilemma")
        );

        IBeTrueCore.Session memory s = core.getSession(session_id);
        assertTrue(s.finalized, "Session should be finalized");
        assertEq(
            uint8(s.verdict_option_a[0]),
            uint8(IBeTrueCore.Verdict.YELLOW),
            "Option A carries the colour the map gives from its cell"
        );
        assertEq(
            uint8(s.verdict_option_b[0]),
            uint8(IBeTrueCore.Verdict.GREEN),
            "Option B carries the colour the map gives from its cell"
        );
        assertTrue(
            uint8(s.verdict_option_a[0]) != uint8(s.verdict_option_b[0]),
            "Each side carries its own colour, not one colour for the whole session"
        );
    }

    function test_Core_PanoramaRowsAccountForTheRoster() public {
        uint256 session_id = _sessionOverTwo();
        uint256 base = vwuEngine.VWU_BASE();
        vm.warp(block.timestamp + 3601);

        vm.prank(coordinator);
        _finalize(session_id, _panorama(base));

        // Silence covers those who entered and chose neither option AND those
        // who did not take part at all, so the three rows of every dilemma
        // account for the whole roster — by people and by weight alike.
        IBeTrueCore.SessionResult memory result = core.getSessionResult(session_id);
        for (uint256 d = 0; d < SESSION_DILEMMAS; d++) {
            IBeTrueCore.DilemmaResult memory rows = result.dilemmas[d];
            assertEq(
                rows.count_option_a + rows.count_option_b + rows.count_silent,
                2,
                "The three counts must add up to the roster"
            );
            assertEq(
                rows.total_weight_a + rows.total_weight_b + rows.total_weight_silent,
                2 * base,
                "The three sums must add up to the weight of the roster"
            );
        }
    }

    function test_Core_FinalizeBeforeTimeLockFails() public {
        uint256 session_id = _sessionOverTwo();
        uint256 base = vwuEngine.VWU_BASE();

        vm.prank(coordinator);
        vm.expectRevert("Time lock not reached");
        _finalize(session_id, _panorama(base));
    }

    function test_Core_RosterIsFixedWhenSessionOpens() public {
        bytes memory zk_proof = _registrationProof1();

        vm.prank(participant);
        core.register(IDENTITY_1, zk_proof);

        vm.prank(coordinator);
        core.commitRegistrationsToTree(0);

        vm.prank(coordinator);
        uint256 session_id = core.openSession(_three("Test dilemma"), 3600);

        // A registration arriving while the session is open belongs to the
        // next session, not to this one.
        vm.prank(participant2);
        core.register(IDENTITY_2, _registrationProof2());

        IBeTrueCore.Session memory s = core.getSession(session_id);
        assertEq(s.roster_count, 1, "The roster is taken at open and does not move");
        assertEq(
            s.roster_weight,
            vwuEngine.VWU_BASE(),
            "The roster weight is taken at open and does not move"
        );
    }

    function test_Core_FinalizeRejectsSidesLargerThanTheRoster() public {
        bytes memory zk_proof = _registrationProof1();

        vm.prank(participant);
        core.register(IDENTITY_1, zk_proof);

        vm.prank(coordinator);
        core.commitRegistrationsToTree(0);

        vm.prank(coordinator);
        uint256 session_id = core.openSession(_three("Test dilemma"), 3600);
        vm.warp(block.timestamp + 3601);

        // One participant in the roster, but the two sides hold two.
        uint256 base = vwuEngine.VWU_BASE();

        vm.prank(coordinator);
        vm.expectRevert("Sides exceed the roster");
        _finalize(session_id, _panorama(base));
    }

    function test_Core_ParticipationMustCoverTheRoster() public {
        uint256 session_id = _sessionOverTwo();
        vm.warp(block.timestamp + 3601);

        uint256 base = vwuEngine.VWU_BASE();

        // One chose, one stayed silent. Both are in the roster, so both carry
        // weight in the rows.
        IBeTrueCore.SessionTally memory result = _tally(1, base, 0, 0);

        vm.prank(coordinator);
        _finalize(session_id, result);

        // A list covering only the one who chose must be refused: the silent
        // participant is in the roster and gets a record like everyone else.
        bytes32[] memory one_commitment = new bytes32[](1);
        int256[]  memory one_delta      = new int256[](1);
        one_commitment[0] = IDENTITY_1;
        one_delta[0]      = 50;

        vm.prank(coordinator);
        vm.expectRevert("List does not cover the roster");
        core.applySessionParticipation(session_id, one_commitment, one_delta);

        // The full roster passes — the silent participant with a delta of
        // zero, because absence never reduces a rating.
        bytes32[] memory all_commitments = new bytes32[](2);
        int256[]  memory all_deltas      = new int256[](2);
        all_commitments[0] = IDENTITY_1;
        all_commitments[1] = IDENTITY_2;
        all_deltas[0]      = 50;
        all_deltas[1]      = 0;

        vm.prank(coordinator);
        core.applySessionParticipation(session_id, all_commitments, all_deltas);
    }

    /// A session is credited once. The mark that ends a session for the tree
    /// was set but read by nothing, so the same roster with the same deltas
    /// could be handed in twice and every balance in it would move again.
    /// Remove the check and the second call below goes through.
    function test_Core_ASessionIsCreditedOnlyOnce() public {
        uint256 session_id = _sessionOverTwo();
        uint256 base = vwuEngine.VWU_BASE();
        vm.warp(block.timestamp + 3601);

        vm.prank(coordinator);
        _finalize(session_id, _panorama(base));

        bytes32[] memory roster = new bytes32[](2);
        int256[]  memory deltas = new int256[](2);
        roster[0] = IDENTITY_1;
        roster[1] = IDENTITY_2;
        deltas[0] = 50;
        deltas[1] = 50;

        vm.prank(coordinator);
        core.applySessionParticipation(session_id, roster, deltas);

        // The same call again, from the same holder of the role, with nothing
        // changed. Before the check it was accepted.
        vm.prank(coordinator);
        vm.expectRevert("Already credited");
        core.applySessionParticipation(session_id, roster, deltas);

        // A credited session is closed to crediting whatever the list says.
        // A short list is refused for the session being credited and not for
        // its length, which is the check below it: the session is examined
        // before the list is.
        bytes32[] memory one = new bytes32[](1);
        int256[]  memory one_delta = new int256[](1);
        one[0] = IDENTITY_1;
        one_delta[0] = 50;

        vm.prank(coordinator);
        vm.expectRevert("Already credited");
        core.applySessionParticipation(session_id, one, one_delta);
    }

    // ─────────────────────────────────────────────────────────────
    // RECEIPT-FREENESS TESTS
    // ─────────────────────────────────────────────────────────────

    function test_NullifierPreventsDoubleVote() public {
        vm.prank(coordinator);
        uint256 session_id = core.openSession(_three("Test dilemma"), 3600);

        bytes32 nullifier      = keccak256("unique_nullifier_1");
        bytes memory enc_choice = hex"deadbeef";

        vm.startPrank(participant);
        core.submitChoice(session_id, enc_choice, nullifier);

        // Second submission with same nullifier should fail
        vm.expectRevert("Nullifier already used");
        core.submitChoice(session_id, enc_choice, nullifier);
        vm.stopPrank();
    }

    function test_DifferentNullifiersAllowed() public {
        // Distinct nullifiers are accepted because the contract cannot tell
        // whose they are. That is the property under test. It is not a choice
        // update: on this path a choice is never changed. One key yields one
        // nullifier for one session, the first call spends it, and a second
        // call carrying it is refused — see test_NullifierPreventsDoubleVote.
        // Changing a standing choice lives in Poll.publishMessage, not here.
        vm.prank(coordinator);
        uint256 session_id = core.openSession(_three("Test dilemma"), 3600);

        vm.startPrank(participant);
        core.submitChoice(session_id, hex"01", keccak256("nullifier_key_1"));
        core.submitChoice(session_id, hex"02", keccak256("nullifier_key_2"));
        core.submitChoice(session_id, hex"01", keccak256("nullifier_key_3"));
        vm.stopPrank();

        // Nothing above identifies a participant, so nothing above may be read
        // as one participant choosing three times. The test passes when no
        // call reverts.
    }
}
