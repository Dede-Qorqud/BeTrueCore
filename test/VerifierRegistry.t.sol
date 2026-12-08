// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../contracts/Verifier.sol";
import "../contracts/NINNullifierRegistry.sol";

/// @title VerifierRegistry
/// @notice The on-chain half of the first identity proof: a real Groth16 proof
///         for NINIdentityProof(20) is checked by the generated verifier through
///         NINNullifierRegistry, and a proof that does not hold is refused.
///
/// What this test states as a sentence of the architecture: the registry admits
/// an entry only when the circuit's statement is proved on chain, and an entry
/// under a nullifier already spent in that session is refused.
///
/// The proof below is not a fixture invented by hand. It was produced by
/// circuits/COMPILE.md steps 2-4: circom 2.2.3 compiled
/// circuits/NINIdentityProof.circom at LEVELS = 20, snarkjs 0.7.6 ran the
/// Groth16 setup and exported contracts/Verifier.sol from the same zkey that
/// signed this proof. Reissued on 8 December 2026, and what changed is worth
/// naming, because the numbers it replaces were sound and still would not do.
///
/// The witness is no longer the invented one of COMPILE.md step 5. It is
/// identity 1 of test/RegistrationFixtures.sol — nin_preimage 123456789, salt
/// 987654321, secret 555555555 — so the leaf proved here is the leaf that
/// register() admits in the other suites, and one person now runs through both
/// halves of the protocol instead of two unrelated test identities.
///
/// The path changed with it, and that is the part that made the old proof
/// useless against a real deployment. Step 5 built the path from twenty zeros
/// in a row. contracts/CompositionTree.sol does not: its empty subtrees are
/// zeros[0] = 0, zeros[1] = Poseidon(0,0) and so on upward, so the root it
/// computes for a single leaf is not the root a zero path yields. A proof
/// built the old way verifies against the verifier and against nothing the
/// chain would ever hold. The path below is the tree's own, level by level,
/// and the root is the one CompositionTree returns after one insertBatch of
/// this leaf into an empty tree.
///
/// Checked end to end before this file was written, not inferred: the ten
/// contracts of the checklist in docs/MACI_ENGINEER_PACKAGE.md were deployed
/// in a local EVM in that order, register() took the fixture proof above,
/// commitRegistrationsToTree wrote the leaf, openSession snapshotted the root,
/// and joinPoll carried this proof through verifyAndRegister and was accepted.
/// The root the tree returned equals the root below to the digit.
///
/// So the public signals are:
///
///   [0] nullifier          = Poseidon(identity_secret, session_id)
///   [1] merkle_root        = the leaf folded upward with the tree's own
///                            empty-subtree values, one per level
///   [2] external_nullifier = session_id = 1
///
/// The order is the circuit's, not a choice made here: circom places outputs
/// before public inputs, and build20/NINIdentityProof.sym confirms it —
/// witness 1 = nullifier, 2 = merkle_root, 3 = external_nullifier.
///
/// A proof is bound to the verifying key it was made with. Regenerate the key
/// (another ceremony, another depth, any change to the circuit) and these
/// numbers stop verifying: regenerate the proof with them, do not edit them.
///
/// THE CEREMONY BEHIND THIS KEY, so that nobody reads more into it than it
/// says. Phase 1 is the public Hermez ceremony: powersOfTau28_hez_final_15.ptau,
/// 37,831,832 bytes, blake2b-512 982372c8…2969ae6e, checked against the value
/// snarkjs publishes for that file. Both of Hermez's own buckets answer 403
/// since September 2026, so the bytes came from a mirror and the hash is what
/// makes the mirror not worth trusting either way. Phase 2 has ONE contributor,
/// and that contributor could forge a membership proof for a leaf that is not
/// in the tree. The note in circuits/COMPILE.md step 3 allows this only while
/// the deployment is a test with no real community behind it — which is what
/// this file is. Before the first session with real participants, Phase 2 is
/// run again with its entry open to anyone and its transcript published, so
/// that each contribution is checkable against the one before it — Groth16
/// needs one honest contributor, not a quorum, so what matters is not how
/// many contributed but that nobody could have been kept out. The deployed
/// verifier is the one built from that run, not this one. The key in force
/// since 8 December 2026 carries a single contribution in the same way, and
/// the sentence above applies to it unchanged.
/// @notice Stands in for BeTrueCoreCore, under the one call the registry makes
/// @dev The registry asks a session for the root it opened with. Here the
///      answer is the root the real proof below was built against, which is
///      all this suite needs from a core. How a real core arrives at that
///      value — the queue, the tree, the snapshot taken at openSession — is
///      asserted in test/Assertions.t.sol and test/CompositionTree.t.sol. A
///      promise checked against a stand-in is checked against nothing.
contract SessionRootsStub {
    mapping(uint256 => uint256) private roots;

    function setRoot(uint256 session_id, uint256 root) external {
        roots[session_id] = root;
    }

    function sessionRoot(uint256 session_id) external view returns (uint256) {
        return roots[session_id];
    }
}

contract VerifierRegistryTest is Test {

    Groth16Verifier        internal verifier;
    NINNullifierRegistry   internal registry;
    SessionRootsStub       internal core;

    /// Stands in for Poll.sol, which is the only permitted caller.
    address internal constant POLL = address(0xB011);

    uint256 internal constant SESSION_ID = 1;

    bytes32 internal constant MERKLE_ROOT =
        bytes32(uint256(0x1b5ff9b92e76245189610bf73526189245b4d5242cf4a7f90b054634eedb0461));

    bytes32 internal constant NULLIFIER =
        bytes32(uint256(0x2ad80f37234f39758324b19bf21df86129f2aa0a6bd2ceb66d6bac987483bb98));

    function _proofA() internal pure returns (uint256[2] memory a) {
        a[0] = 0x0369df667ae03e0b070f7c61328b57ec5340d7949275146f8c77491c3df4c788;
        a[1] = 0x2ae1cc2b999cc58ca3dc55a594155047bcf51eb740399aca32c727285f243677;
    }

    function _proofB() internal pure returns (uint256[2][2] memory b) {
        b[0][0] = 0x01eb188495e426ea47a4fb87c34da09bbbbb78fd1b01eaa34bf39195434a96da;
        b[0][1] = 0x2fb093841c3853cf9d77d2f40e6cd93c8f1aa67df57ca0a2e4dbe069be0ef51a;
        b[1][0] = 0x2584cf11cc75e31f282c0f590bde8b0452bf6ad356053a90dde7dff4fb240b50;
        b[1][1] = 0x0806d96d4322b1e12f4d2bb3a1a301139316f42dddc2e9309e4e541bc9978b03;
    }

    function _proofC() internal pure returns (uint256[2] memory c) {
        c[0] = 0x00e22f325c2b6b7b5ef8433fda49821391b6d968f843dfd8945faa5490484c68;
        c[1] = 0x1d4f9ba0bdc8856d08c9cbab966cb3c910f6ae5f4aae2cda2c80877bca6350ff;
    }

    function setUp() public {
        verifier = new Groth16Verifier();

        // The registry holds no root of its own any more. It asks the session
        // which root that session opened with, so the suite puts the root the
        // proof was built against where the session would have it.
        core = new SessionRootsStub();
        core.setRoot(SESSION_ID, uint256(MERKLE_ROOT));

        registry = new NINNullifierRegistry(address(verifier), address(core));
        registry.setPoll(POLL);
    }

    // ══════════════════════════════════════════════════════════════════════
    // The generated verifier, on its own
    // ══════════════════════════════════════════════════════════════════════

    /// The verifier accepts the proof for the statement it was made for.
    function test_Verifier_AcceptsValidProof() public view {
        uint256[3] memory input = [
            uint256(NULLIFIER),
            uint256(MERKLE_ROOT),
            SESSION_ID
        ];
        assertTrue(verifier.verifyProof(_proofA(), _proofB(), _proofC(), input));
    }

    /// The same proof presented for another nullifier proves nothing.
    /// Nothing is tampered inside the proof here: only the statement is.
    function test_Verifier_RejectsOtherStatement() public view {
        uint256[3] memory input = [
            uint256(NULLIFIER) + 1,
            uint256(MERKLE_ROOT),
            SESSION_ID
        ];
        assertFalse(verifier.verifyProof(_proofA(), _proofB(), _proofC(), input));
    }

    // ══════════════════════════════════════════════════════════════════════
    // Through the registry
    // ══════════════════════════════════════════════════════════════════════

    /// A valid proof is verified on chain and the nullifier is spent.
    function test_Registry_ValidProofRegisters() public {
        assertFalse(registry.isNullifierUsed(SESSION_ID, NULLIFIER));

        vm.prank(POLL);
        bool ok = registry.verifyAndRegister(
            SESSION_ID, NULLIFIER, _proofA(), _proofB(), _proofC()
        );

        assertTrue(ok);
        assertTrue(registry.isNullifierUsed(SESSION_ID, NULLIFIER));
    }

    /// A nullifier the proof does not prove is refused. This is the sentence
    /// the node У3 of the roadmap asks of the registration path: the proof
    /// argument is read, not carried.
    function test_Registry_RejectsProofForAnotherNullifier() public {
        bytes32 wrong = bytes32(uint256(NULLIFIER) + 1);

        vm.prank(POLL);
        vm.expectRevert(NINNullifierRegistry.InvalidZKProof.selector);
        registry.verifyAndRegister(
            SESSION_ID, wrong, _proofA(), _proofB(), _proofC()
        );
    }

    /// One field element of the proof altered: the pairing no longer holds.
    function test_Registry_RejectsTamperedProof() public {
        uint256[2] memory a = _proofA();
        a[0] = a[0] + 1;

        vm.prank(POLL);
        vm.expectRevert(NINNullifierRegistry.InvalidZKProof.selector);
        registry.verifyAndRegister(
            SESSION_ID, NULLIFIER, a, _proofB(), _proofC()
        );
    }

    /// The same proof twice in one session: the second entry is refused on the
    /// nullifier, before the pairing is even reached.
    function test_Registry_SecondEntryUnderSameNullifierRefused() public {
        vm.prank(POLL);
        registry.verifyAndRegister(
            SESSION_ID, NULLIFIER, _proofA(), _proofB(), _proofC()
        );

        vm.prank(POLL);
        vm.expectRevert(
            abi.encodeWithSelector(
                NINNullifierRegistry.NullifierAlreadyUsed.selector,
                SESSION_ID,
                NULLIFIER
            )
        );
        registry.verifyAndRegister(
            SESSION_ID, NULLIFIER, _proofA(), _proofB(), _proofC()
        );
    }

    /// Anyone but Poll.sol is refused before the proof is read at all.
    function test_Registry_OnlyPollMaySubmit() public {
        vm.expectRevert(NINNullifierRegistry.OnlyPoll.selector);
        registry.verifyAndRegister(
            SESSION_ID, NULLIFIER, _proofA(), _proofB(), _proofC()
        );
    }

    /// A session that never opened has no root, and the registry says which
    /// session rather than verifying against zero — which no honest proof
    /// satisfies and which would fail with nothing naming the cause.
    function test_Registry_RefusesASessionThatNeverOpened() public {
        vm.prank(POLL);
        vm.expectRevert(
            abi.encodeWithSelector(
                NINNullifierRegistry.SessionHasNoRoot.selector, uint256(99)
            )
        );
        registry.verifyAndRegister(
            99, NULLIFIER, _proofA(), _proofB(), _proofC()
        );
    }

    /// The root is the session's, not the registry's: the registry reads it
    /// through and holds nothing of its own to go stale.
    function test_Registry_ReadsTheRootThroughFromTheSession() public {
        assertEq(
            registry.sessionMerkleRoot(SESSION_ID),
            uint256(MERKLE_ROOT),
            "the root in force for this session"
        );

        core.setRoot(SESSION_ID, uint256(MERKLE_ROOT) + 1);

        assertEq(
            registry.sessionMerkleRoot(SESSION_ID),
            uint256(MERKLE_ROOT) + 1,
            "and it follows the session, because the registry keeps no copy"
        );
    }
}
