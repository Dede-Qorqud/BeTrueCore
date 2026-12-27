// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {CommonBase} from "forge-std/Base.sol";
import {BeTrueCoreCore, IRegistrationVerifier} from "../src/BeTrueCoreCore.sol";

/// @title CommunityFixtures
/// @notice What a community is created with, and enough members to open a
///         session, for the suites that need one
/// @dev No tests of its own. A session opens over five places at least, and
///      RegistrationFixtures holds two real registration proofs. The rest of
///      the places are taken by neighbours.
///
///      A NEIGHBOUR IS NOT A PROOF OF ANYTHING. Its commitment is a hash made
///      up here, its proof is eight zeros, and the verifier is told by the test
///      to accept that one call. Every other call still reaches the real
///      verifier, so what a suite says about IDENTITY_1 and IDENTITY_2 rests on
///      their real proofs as before. That the verifier refuses a proof that
///      does not hold is asserted in test/RegistrationProof.t.sol.
abstract contract CommunityFixtures is CommonBase {

    string internal constant COMMUNITY_NAME    = "Test community";
    bytes2 internal constant COMMUNITY_COUNTRY = "AZ";

    uint256 private constant FIELD =
        21888242871839275222246405745257275088548364400416034343698204186575808495617;

    /// @dev The commitment of the i-th neighbour. The same one in every suite.
    function _neighbour(uint256 i) internal pure returns (bytes32) {
        return bytes32(uint256(keccak256(abi.encode("neighbour", i))) % FIELD);
    }

    /// @dev Neighbours 0 to n-1 register, in that order, and wait in the queue.
    ///      Not to be called with a vm.prank waiting: the first call inside
    ///      would use it up.
    function _neighboursRegister(BeTrueCoreCore core, uint256 n) internal {
        uint256[2]    memory z;
        uint256[2][2] memory zz;
        address verifier = address(core.registrationVerifier());

        for (uint256 i = 0; i < n; i++) {
            uint256[1] memory signal = [uint256(_neighbour(i))];
            vm.mockCall(
                verifier,
                abi.encodeCall(IRegistrationVerifier.verifyProof, (z, zz, z, signal)),
                abi.encode(true)
            );
            core.register(_neighbour(i), abi.encode(z, zz, z));
        }
    }
}
