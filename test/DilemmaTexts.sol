// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {CommonBase} from "forge-std/Base.sol";
import {VmSafe} from "forge-std/Vm.sol";
import {SESSION_DILEMMAS, dilemmaFingerprint} from "../src/IBeTrueCore.sol";

/// @title DilemmaTexts
/// @notice The three texts of a session and their fingerprints, for the suites
///         that open and finish sessions
/// @dev No tests of its own. A session cannot be finished without the texts it
///      was opened with, so every suite that finishes one needs both halves
///      from one place. The texts have the form dilemmaFingerprint describes:
///      four lines, the last of them the random one. Here it is a fixed line,
///      because a test has to give the same figures twice.
abstract contract DilemmaTexts is CommonBase {

    /// @dev Three dilemmas told apart by one word, under a name of the test's
    ///      own choosing.
    function _textsOf(string memory name)
        internal pure returns (string[SESSION_DILEMMAS] memory texts)
    {
        texts[0] = _fourLines(name);
        texts[1] = _fourLines(string.concat(name, ", second"));
        texts[2] = _fourLines(string.concat(name, ", third"));
    }

    /// @dev SHA-256 is a call to a precompiled contract, and in Foundry any call
    ///      uses up a vm.prank that is waiting for the next one. So a waiting
    ///      prank is set aside here and put back afterwards. An expectRevert
    ///      cannot be put back: a test that has one waiting takes its
    ///      fingerprints first.
    function _fingerprintsOf(string[SESSION_DILEMMAS] memory texts)
        internal returns (bytes32[SESSION_DILEMMAS] memory hashes)
    {
        (VmSafe.CallerMode mode, address sender, ) = vm.readCallers();
        bool waiting = mode == VmSafe.CallerMode.Prank;

        if (waiting) vm.stopPrank();
        for (uint256 d = 0; d < SESSION_DILEMMAS; d++) {
            hashes[d] = dilemmaFingerprint(texts[d]);
        }
        if (waiting) vm.prank(sender);
    }

    function _fourLines(string memory question) private pure returns (string memory) {
        return string.concat(
            question,
            "\nOption A\nOption B\n",
            "00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff"
        );
    }
}
