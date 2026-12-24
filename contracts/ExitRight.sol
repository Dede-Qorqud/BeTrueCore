// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/**
 * ─────────────────────────────────────────────────────────────────────────────
 * BeTrueCore — ExitRight.sol
 * The right to leave: what a proof of it is read against
 *
 * Author:  Farman Guliyev (Safarnur)
 * ORCID:   0009-0004-4841-594X
 * GitHub:  github.com/Dede-Qorqud/BeTrueCore
 * ─────────────────────────────────────────────────────────────────────────────
 *
 * WHAT THIS IS
 *   BeTrueCoreCore asks one question when a person wants to leave: does this
 *   proof give this caller the right to have this leaf zeroed? It hands over
 *   the leaf, the address it was called by and the proof as bytes. A verifier
 *   exported by snarkjs answers a question of another shape: three arrays and
 *   a list of public signals. This contract stands between the two. It turns
 *   the first question into the second and adds nothing of its own.
 *
 * WHAT IT DECIDES
 *   Nothing about people. It keeps no list, holds no role, has no setter and
 *   stores nothing after deployment. Nobody is asked for permission to leave,
 *   here or anywhere behind it.
 *
 * THE FOUR PUBLIC SIGNALS, IN THIS ORDER
 *   [0] the leaf to be zeroed, which is the commitment itself
 *   [1] the address the request is sent from
 *   [2] the address of the core the request is sent to
 *   [3] the chain id
 *   The order is circom's: the output of the circuit first, then its public
 *   inputs as declared. The circuit is circuits/NINExitProof.circom, and its
 *   build puts the four in this order. The full statement is in
 *   docs/MACI_ENGINEER_PACKAGE.md, Exit Circuit.
 *
 * WHY EACH OF THE FOUR
 *   The leaf says whose exit it is. The caller keeps the proof from being a
 *   bearer paper: a copy of it is of no use from another address. The core
 *   and the chain tie the proof to one deployment. Without them a proof made
 *   for one installation would pass in a second one that holds the same leaf,
 *   if it came from the same address, and that address may belong to somebody
 *   who only carried the request. Inside one deployment a second use is
 *   already closed by the core, which takes one exit per commitment and never
 *   another.
 *
 *   None of the four is read out of the proof. Each comes from the call, so
 *   a proof cannot say on its own behalf what it was made for.
 *
 * WHAT THIS DOES NOT ESTABLISH
 *   That anybody's right to leave is proven. That rests on the circuit and on
 *   the ceremony behind its key. The circuit has been read by nobody but its
 *   author, and the ceremony has one contributor. This contract settles what
 *   the proof is held against and nothing about whether it is sound.
 */

/// @notice What snarkjs exports for the exit circuit: four public signals
/// @dev The length of the last array is part of the function's selector. The
///      registration verifier takes one signal and the voting verifier takes
///      three, so neither can stand here by mistake: the call finds no such
///      function on them and reverts.
interface IExitProofVerifier {
    function verifyProof(
        uint256[2]    calldata _pA,
        uint256[2][2] calldata _pB,
        uint256[2]    calldata _pC,
        uint256[4]    calldata _pubSignals
    ) external view returns (bool);
}

contract ExitRight {

    /// @notice The verifier of the exit circuit, fixed at deployment
    /// @dev No setter, for the reason BeTrueCoreCore gives for the registration
    ///      verifier: whoever held one could point this contract at a verifier
    ///      that accepts anything.
    IExitProofVerifier public immutable proofVerifier;

    /// @dev Three arrays of a Groth16 proof, eight words of 32 bytes.
    uint256 private constant PROOF_LENGTH = 256;

    /// @param _proofVerifier The verifier snarkjs exported for the exit circuit
    constructor(address _proofVerifier) {
        require(_proofVerifier.code.length != 0, "No verifier at this address");
        proofVerifier = IExitProofVerifier(_proofVerifier);
    }

    /// @notice Does this proof give this caller the right to leave by this leaf
    /// @dev The signature is IExitVerifier in src/BeTrueCoreCore.sol, declared
    ///      there and not imported, because contracts/ and src/ are two Foundry
    ///      profiles and do not reach into each other.
    ///
    ///      msg.sender is the core. The address is taken from the call and not
    ///      from the constructor, so one deployment of this contract answers
    ///      each core about that core alone. Anyone else may call it, and is
    ///      then asking about their own address, for which no proof was made.
    ///
    ///      A proof of the wrong length is answered with false, which the core
    ///      reports as "Invalid exit proof". It is not decoded at all.
    /// @param leaf   The leaf to be zeroed, one opaque number
    /// @param caller The address the request was sent to the core from
    /// @param proof  The three arrays of the proof, abi-encoded, 256 bytes
    function verifyExit(uint256 leaf, address caller, bytes calldata proof)
        external
        view
        returns (bool)
    {
        if (proof.length != PROOF_LENGTH) return false;

        (
            uint256[2]    memory pA,
            uint256[2][2] memory pB,
            uint256[2]    memory pC
        ) = abi.decode(proof, (uint256[2], uint256[2][2], uint256[2]));

        uint256[4] memory public_signals = [
            leaf,
            uint256(uint160(caller)),
            uint256(uint160(msg.sender)),
            block.chainid
        ];

        return proofVerifier.verifyProof(pA, pB, pC, public_signals);
    }
}
