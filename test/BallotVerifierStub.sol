// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Stands in for BallotProofVerifier: every proof is accepted
/// @dev For the suites whose question is not whose ballot it is. That question
///      has a suite of its own, test/BallotProof.t.sol, with real proofs and
///      the real verifier.
contract BallotVerifierStub {
    function verifyProof(
        uint256[2]    calldata,
        uint256[2][2] calldata,
        uint256[2]    calldata,
        uint256[4]    calldata
    ) external pure returns (bool) {
        return true;
    }
}
