// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./ParticipantExit.t.sol";
import "../contracts/ExitRight.sol";

/// @title ExitRight
/// @notice What a proof of the right to leave is held against
///
/// The sentence of the architecture this file holds to: a person leaves by
/// their own request, and nobody else can make it for them, whatever they have
/// read off the chain and whatever role they hold.
///
/// WHAT IS NOT CLAIMED HERE. The exit circuit is not written, so no proof in
/// this file is a proof of anything. ExitProofStandIn has the shape snarkjs
/// exports and accepts one thing only: the four public signals its "proof" was
/// made for, in their order. That is enough to show what ExitRight hands to the
/// verifier behind it. Whether the real circuit is sound is a question these
/// tests cannot reach, and passing them is not an answer to it.
///
/// The one real proof here is the registration proof, and it is here to be
/// refused. It shows the same knowledge an exit proof will show, it has been
/// public since the day its owner registered, and it must open nothing.

/// @dev Accepts a proof whose first word is the hash of the four signals.
contract ExitProofStandIn {
    function verifyProof(
        uint256[2]    calldata a,
        uint256[2][2] calldata,
        uint256[2]    calldata,
        uint256[4]    calldata signals
    ) external pure returns (bool) {
        return a[0] == uint256(keccak256(abi.encode(signals)));
    }
}

contract ExitRightTest is ExitHarness {

    ExitRight internal right;

    function setUp() public {
        _deployCore();
        _community();
        right = new ExitRight(address(new ExitProofStandIn()));
    }

    // ── steps ────────────────────────────────────────────────────────────

    /// @dev Both identities in the tree of the core that stands now.
    function _community() internal {
        CompositionTreeStub tree = new CompositionTreeStub(address(core), 1234);
        vm.prank(coordinator);
        core.setCompositionTree(address(tree));
        _enterBoth();
    }

    function _wireRight(address exit_right) internal {
        vm.prank(coordinator);
        core.setExitVerifier(exit_right);
    }

    /// @dev A proof made for exactly these four signals, in this order.
    function _madeFor(uint256 s0, uint256 s1, uint256 s2, uint256 s3)
        internal
        pure
        returns (bytes memory)
    {
        uint256[4] memory signals = [s0, s1, s2, s3];
        uint256[2] memory a;
        uint256[2][2] memory b;
        uint256[2] memory c;
        a[0] = uint256(keccak256(abi.encode(signals)));
        return abi.encode(a, b, c);
    }

    function _honest() internal view returns (bytes memory) {
        return _madeFor(
            uint256(IDENTITY_1),
            uint256(uint160(anyone)),
            uint256(uint160(address(core))),
            block.chainid
        );
    }

    function _refused(address from, bytes32 leaf, bytes memory proof) internal {
        vm.prank(from);
        vm.expectRevert("Invalid exit proof");
        core.requestExit(uint256(leaf), proof);
        assertEq(core.pendingTreeRegistrations(), 0, "no exit was queued");
    }

    // ── the way through ──────────────────────────────────────────────────

    /// The leaf, the caller, the core and the chain, in that order, and the
    /// exit is in the queue. This is the order the circuit has to follow.
    function test_the_four_signals_reach_the_verifier_in_order() public {
        _wireRight(address(right));

        vm.prank(anyone);
        core.requestExit(uint256(IDENTITY_1), _honest());

        assertEq(core.pendingTreeRegistrations(), 1, "the exit waits in the queue");
    }

    /// The same four values in another order are another statement.
    function test_the_same_values_in_another_order_are_refused() public {
        _wireRight(address(right));

        _refused(anyone, IDENTITY_1, _madeFor(
            uint256(uint160(anyone)),
            uint256(IDENTITY_1),
            uint256(uint160(address(core))),
            block.chainid
        ));
    }

    // ── nobody leaves for somebody else ──────────────────────────────────

    /// A copied proof is of no use from another address, and the coordinator's
    /// address is one more address among the others.
    function test_a_copied_proof_is_refused_to_everyone_else() public {
        _wireRight(address(right));
        bytes memory proof = _honest();

        _refused(address(0xBAD), IDENTITY_1, proof);
        _refused(coordinator, IDENTITY_1, proof);
    }

    function test_a_proof_for_one_leaf_does_not_zero_another() public {
        _wireRight(address(right));
        _refused(anyone, IDENTITY_2, _honest());
    }

    /// The registration proof is real and public. Read off the chain, it does
    /// not remove the person it belongs to.
    function test_the_public_registration_proof_opens_nothing() public {
        _wireRight(address(right));
        _refused(address(0xBAD), IDENTITY_1, _registrationProof1());
        _refused(coordinator, IDENTITY_1, _registrationProof1());
    }

    /// And the shortcut that would have let it through is closed by shape. The
    /// registration verifier takes one signal, so put behind ExitRight by
    /// mistake it answers no call at all.
    function test_the_registration_verifier_cannot_stand_in_for_the_exit_one() public {
        _wireRight(address(new ExitRight(address(registrationVerifier))));

        vm.prank(address(0xBAD));
        vm.expectRevert();
        core.requestExit(uint256(IDENTITY_1), _registrationProof1());

        assertEq(core.pendingTreeRegistrations(), 0, "no exit was queued");
    }

    // ── one deployment, one proof ────────────────────────────────────────

    /// The same leaf, the same caller, the same ExitRight and a second core.
    /// The proof made for the first does not pass in it.
    function test_a_proof_for_one_core_is_refused_by_another() public {
        bytes memory proof = _honest();
        address first = address(core);

        _deployCore();
        _community();
        _wireRight(address(right));

        assertTrue(address(core) != first, "a second core stands");
        _refused(anyone, IDENTITY_1, proof);
    }

    function test_a_proof_for_one_chain_is_refused_on_another() public {
        _wireRight(address(right));
        bytes memory proof = _honest();

        vm.chainId(block.chainid + 1);
        _refused(anyone, IDENTITY_1, proof);
    }

    /// Asked directly, the contract answers about the one who asks. A good
    /// proof is good when the core asks and not when a passer-by does.
    function test_only_the_core_named_in_the_proof_gets_a_yes() public {
        bytes memory proof = _honest();

        vm.prank(address(core));
        assertTrue(right.verifyExit(uint256(IDENTITY_1), anyone, proof));

        vm.prank(address(0xBAD));
        assertFalse(right.verifyExit(uint256(IDENTITY_1), anyone, proof));
    }

    // ── shape ────────────────────────────────────────────────────────────

    /// A proof is 256 bytes. Shorter, longer or absent, it is refused by name
    /// and never decoded.
    function test_a_proof_of_another_length_is_refused() public {
        _wireRight(address(right));
        bytes memory proof = _honest();
        bytes memory short_proof = new bytes(255);
        for (uint256 i = 0; i < 255; i++) short_proof[i] = proof[i];

        _refused(anyone, IDENTITY_1, "");
        _refused(anyone, IDENTITY_1, short_proof);
        _refused(anyone, IDENTITY_1, abi.encodePacked(proof, bytes1(0)));
    }

    // ── an address with nothing behind it ────────────────────────────────

    function test_no_exit_right_stands_on_an_empty_address() public {
        vm.expectRevert("No verifier at this address");
        new ExitRight(address(0));

        vm.expectRevert("No verifier at this address");
        new ExitRight(address(0xDEAD));
    }

    /// The core takes the check once and for good. An address with no contract
    /// behind it would leave a community nobody could ever leave, so it is
    /// refused, and the place is still free for the right one.
    function test_the_core_refuses_a_check_with_no_code() public {
        vm.prank(coordinator);
        vm.expectRevert("Exit verifier has no code");
        core.setExitVerifier(address(0xDEAD));

        _wireRight(address(right));
        assertEq(address(core.exitVerifier()), address(right), "the place was still free");
    }
}
