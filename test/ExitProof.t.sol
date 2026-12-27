// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./ParticipantExit.t.sol";
import "../contracts/ExitRight.sol";
import "../contracts/ExitProofVerifier.sol";

/// @title ExitProof
/// @notice A real proof of the right to leave, all the way through the core
///
/// The sentence of the architecture this file holds to: a person leaves by
/// their own request, and nobody else can make it for them.
///
/// test/ExitRight.t.sol shows the same sentence with a stand-in behind
/// ExitRight. Here nothing on the path is a stand-in: the leaf was made by the
/// registration circuit, the proof by the exit circuit, and the verifier is
/// the one snarkjs exported for it.
///
/// WHAT IS NOT CLAIMED HERE. That the circuit is sound. A test can show that
/// one honest proof passes and that chosen dishonest uses of it are refused. It
/// cannot show that no other proof exists. The circuit has been read by nobody
/// but its author, and the key behind the verifier has one contributor, who
/// could forge a proof for any leaf.
///
/// WHERE THE PROOF COMES FROM. circom 2.2.3 and snarkjs 0.7.6, by Steps 2c and
/// 4c of circuits/COMPILE.md, on 24 December 2026. The witness is identity 1 of
/// RegistrationFixtures.sol, so one person goes through both halves: the same
/// three values that let them in let them out. The numbers were taken from
/// groth16.exportSolidityCallData and not from proof.json, which orders the
/// coordinates of the second point the other way.
///
/// The proof was made for four values, and the test world has to have them:
///   leaf      IDENTITY_1
///   caller    0xA11, which is `anyone` in the harness
///   core      CORE_ADDRESS below
///   chain id  31337, what forge gives a test
/// A change to the circuit or a new ceremony needs a new proof. So does any
/// change to the four values. Do not edit the numbers by hand.
contract ExitProofTest is ExitHarness {

    /// @dev The core has to stand where the proof says it stands. An address
    ///      made by a plain creation depends on the creator and on how many
    ///      contracts it created before, and on nothing in the bytecode. So
    ///      the core here comes from an address that creates nothing else, and
    ///      its own address stays put when the code of the core changes.
    address internal constant CORE_CREATOR = address(0xC0DE);
    address internal constant CORE_ADDRESS = 0x8bBC3514477d75EC797BBe4e19d7961660Bb849c;

    ExitProofVerifier internal proofVerifier;
    ExitRight         internal right;

    function setUp() public {
        _deployCoreWhereTheProofExpectsIt();
        _community();

        proofVerifier = new ExitProofVerifier();
        right = new ExitRight(address(proofVerifier));
        _wireRight();
    }

    // ── steps ────────────────────────────────────────────────────────────

    function _deployCoreWhereTheProofExpectsIt() internal {
        vm.startPrank(deployer);
        matrix  = new EthicalMatrix();
        engine  = new VWUEngine(coordinator);
        harmony = new HarmonyAgent(address(matrix));
        registrationVerifier = new RegistrationVerifier();
        vm.stopPrank();

        vm.prank(CORE_CREATOR);
        core = new BeTrueCoreCore(
            coordinator,
            address(matrix),
            address(harmony),
            address(engine),
            address(registrationVerifier),
            COMMUNITY_NAME,
            CommunityKind.PUBLIC,
            COMMUNITY_COUNTRY
        );

        vm.startPrank(deployer);
        matrix.setHarmonyAgent(address(harmony));
        engine.setCoordinator(address(core));
        harmony.setCoordinator(address(core));
        vm.stopPrank();
    }

    /// @dev Both identities registered and in the tree of the core that stands.
    function _community() internal {
        CompositionTreeStub tree = new CompositionTreeStub(address(core), 1234);
        vm.prank(coordinator);
        core.setCompositionTree(address(tree));
        _enterBoth();
    }

    function _wireRight() internal {
        vm.prank(coordinator);
        core.setExitVerifier(address(right));
    }

    function _exitA() internal pure returns (uint256[2] memory a) {
        a[0] = 0x2884937cefd4a2278e67e9b98f2b0d5ff3affebe70776a1583cfecf7894c1534;
        a[1] = 0x229687826d961b115f5c62d4ebe6552cccf258dcd6488d6a866c58edbcf1f742;
    }

    function _exitB() internal pure returns (uint256[2][2] memory b) {
        b[0][0] = 0x067823bef49a3bd7340e4d4da3e47716276ffc95fee7e96cab4eb179db99bd0f;
        b[0][1] = 0x2ed280b6f862b1b19f6309944e6c7987cf312e3eb7000d214fe3d8bff1648f59;
        b[1][0] = 0x06942ec2fbf630ea8b5b43735f7b034dd236c1ff6344fe441a14549b48c3c3d3;
        b[1][1] = 0x01fa3107ed92b9bce6ed5ad6f95964d46c46bdab3d232510c527d86709a56ab7;
    }

    function _exitC() internal pure returns (uint256[2] memory c) {
        c[0] = 0x18ab9d09e92ad847a79e456e49e063f8bdca6849b68dd0b2764e11287fccd390;
        c[1] = 0x15627935d2de90773431bb672edcd496651ee72eb2b9fcb489767545602edabe;
    }

    function _exitProof() internal pure returns (bytes memory) {
        return abi.encode(_exitA(), _exitB(), _exitC());
    }

    function _refused(address from, bytes32 leaf, bytes memory proof) internal {
        vm.prank(from);
        vm.expectRevert("Invalid exit proof");
        core.requestExit(uint256(leaf), proof);
        assertEq(core.pendingTreeRegistrations(), 0, "no exit was queued");
    }

    // ── the world the proof was made for ─────────────────────────────────

    /// If this one fails, the refusals below say nothing: every proof would be
    /// refused for standing in the wrong place.
    function test_the_world_is_the_one_the_proof_was_made_for() public view {
        assertEq(address(core), CORE_ADDRESS, "the core stands elsewhere");
        assertEq(block.chainid, 31337, "another chain");
        assertEq(anyone, address(0xA11), "another caller");
    }

    // ── the way through ──────────────────────────────────────────────────

    /// A person registered with the registration circuit leaves with the exit
    /// circuit, and is out once the queue is written.
    function test_a_real_proof_takes_its_own_person_out() public {
        vm.prank(anyone);
        core.requestExit(uint256(IDENTITY_1), _exitProof());
        assertEq(core.pendingTreeRegistrations(), 1, "the exit waits in the queue");

        vm.prank(coordinator);
        core.commitQueueToTree(0, new uint256[20][](1));

        CompositionTreeStub tree = CompositionTreeStub(address(core.compositionTree()));
        assertEq(tree.size(), 1, "one person is left");
        assertEq(tree.received(0), 0, "the place zeroed is their own");
        assertEq(tree.received(1), uint256(IDENTITY_2), "the neighbour stays");
    }

    // ── one test for each of the four ────────────────────────────────────

    /// The leaf. A proof made for one person does not take out another.
    function test_the_proof_is_refused_for_another_leaf() public {
        _refused(anyone, IDENTITY_2, _exitProof());
    }

    /// The caller. A copy is of no use from any other address, and the
    /// coordinator's is one more among the others.
    function test_the_proof_is_refused_from_another_address() public {
        _refused(address(0xBAD), IDENTITY_1, _exitProof());
        _refused(coordinator, IDENTITY_1, _exitProof());
    }

    /// The core. The same person, the same address and the same check, in
    /// front of a second core that holds the same leaf.
    function test_the_proof_is_refused_by_another_core() public {
        _deployCore();
        _community();
        _wireRight();

        assertTrue(address(core) != CORE_ADDRESS, "a second core stands");
        _refused(anyone, IDENTITY_1, _exitProof());
    }

    /// The chain. Everything else stays where it was.
    function test_the_proof_is_refused_on_another_chain() public {
        vm.chainId(block.chainid + 1);
        _refused(anyone, IDENTITY_1, _exitProof());
    }

    // ── what else is not an exit proof ───────────────────────────────────

    /// The registration proof of the same person, sent by that very person. It
    /// shows the same knowledge and lies open on the chain, and it opens
    /// nothing, to them or to anybody else.
    function test_the_registration_proof_of_the_same_person_is_refused() public {
        _refused(anyone, IDENTITY_1, _registrationProof1());
        _refused(address(0xBAD), IDENTITY_1, _registrationProof1());
    }

    /// One point of the proof turned into its opposite. It is still a point of
    /// the curve, so what refuses it is the check itself and not its shape.
    function test_a_proof_that_was_touched_is_refused() public {
        uint256 base = 21888242871839275222246405745257275088696311157297823662689037894645226208583;
        uint256[2] memory c = _exitC();
        c[1] = base - c[1];
        _refused(anyone, IDENTITY_1, abi.encode(_exitA(), _exitB(), c));
    }

    // ── the verifier on its own ──────────────────────────────────────────

    /// The order of the four, asked of the verifier directly. A public signal
    /// has one form only: the same value with the field order added to it is
    /// refused and not taken for the same one.
    function test_the_verifier_takes_the_four_in_one_order_and_one_form() public view {
        uint256[4] memory s = [
            uint256(IDENTITY_1),
            uint256(uint160(anyone)),
            uint256(uint160(CORE_ADDRESS)),
            31337
        ];
        assertTrue(proofVerifier.verifyProof(_exitA(), _exitB(), _exitC(), s));

        (s[1], s[2]) = (s[2], s[1]);
        assertFalse(proofVerifier.verifyProof(_exitA(), _exitB(), _exitC(), s));
        (s[1], s[2]) = (s[2], s[1]);

        uint256 field = 21888242871839275222246405745257275088548364400416034343698204186575808495617;
        for (uint256 i = 0; i < 4; i++) {
            s[i] += field;
            assertFalse(proofVerifier.verifyProof(_exitA(), _exitB(), _exitC(), s));
            s[i] -= field;
        }
    }
}
