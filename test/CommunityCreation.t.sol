// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./ParticipantExit.t.sol";

/// @title CommunityCreationTest
/// @notice When there is a community, and which one it is
/// @dev Two promises. A session opens over five places and never over fewer,
///      whether the fifth has not come yet or has left. And a community has a
///      fingerprint that a stranger takes with a tool of their own.
///
///      What no test here shows is that five places are five people. One of
///      them shows the opposite.
contract CommunityCreationTest is ExitHarness {

    /// @dev The address is part of the fingerprint, so the core has to stand
    ///      where the text below says. It comes from an address that creates
    ///      nothing else, and stays put when the code changes.
    address internal constant CREATOR = address(0xC0DE);

    /// The name is in Azerbaijani because an accented letter can be written in
    /// two ways that look the same and hash differently. This is the composed
    /// form.
    string internal constant NAME = unicode"Məktəb həyəti";

    string internal constant TEXT =
        unicode"Məktəb həyəti\n"
        unicode"public\n"
        unicode"AZ\n"
        unicode"31337\n"
        unicode"0x8bbc3514477d75ec797bbe4e19d7961660bb849c";

    /// What sha256sum, a program that has none of this code, prints for a file
    /// holding exactly the bytes above. To repeat it, write the five lines to a
    /// file with a single line feed between them and none at the end, and run
    ///     sha256sum community.txt
    /// or, on Windows,
    ///     certutil -hashfile community.txt SHA256
    bytes32 internal constant PRINTED_BY_SHA256SUM =
        0xab33e722e8f53910ff6a5d4f4b35cb252a2c65efe0e23c41d0308a9f64f0f962;

    CompositionTreeStub internal tree;

    function setUp() public {
        _deployCore();
        tree = new CompositionTreeStub(address(core), 1234);
        vm.prank(coordinator);
        core.setCompositionTree(address(tree));
        _wire();
    }

    // ══════════════════════════════════════════════════════════════════════
    // FIVE PLACES
    // ══════════════════════════════════════════════════════════════════════

    /// Below five places no session opens. At five it does.
    function test_no_session_opens_below_five_places() public {
        assertEq(COMMUNITY_THRESHOLD, 5, "the number the texts name");
        _neighboursRegister(core, 5);

        for (uint256 places = 0; places < 5; places++) {
            assertEq(tree.size(), places);
            _openRefused();
            vm.prank(coordinator);
            core.commitRegistrationsToTree(1);
        }

        assertEq(_open(), 1, "five are in, and the refusals spent no number");
    }

    /// Someone who has registered and waits in the queue is not in the tree and
    /// does not count towards the five.
    function test_the_queue_does_not_count_towards_the_five() public {
        _neighboursRegister(core, 5);
        vm.prank(coordinator);
        core.commitRegistrationsToTree(4);

        assertEq(core.getParticipantCount(), 5, "five have registered");
        _openRefused();
    }

    /// Someone leaves a community of five while a session is open. That session
    /// is finished with all five. The next one waits, what was decided stays,
    /// and a new entry opens it again.
    function test_a_community_that_falls_below_five_waits_for_the_fifth() public {
        _enterFive();
        uint256 session_id = _open();
        _ask(IDENTITY_1);
        _endSession(session_id, _fiveAsRoster());

        vm.prank(coordinator);
        core.commitQueueToTree(0, _marked(1));
        assertEq(tree.size(), 4, "four are left");
        _openRefused();

        assertEq(
            core.getSessionResult(session_id).dilemmas[0].count_silent,
            5,
            "the last result stands as it was"
        );

        _register2();
        vm.prank(coordinator);
        core.commitRegistrationsToTree(0);
        assertEq(_open(), session_id + 1, "the fifth came and the sessions go on");
    }

    /// The threshold stops sessions and never a person. Two are in, far below
    /// five, and one of them leaves all the same.
    function test_nobody_is_held_back_by_the_threshold() public {
        _register1();
        _register2();
        vm.prank(coordinator);
        core.commitRegistrationsToTree(0);

        _ask(IDENTITY_1);
        vm.prank(coordinator);
        core.commitQueueToTree(0, _marked(1));
        assertEq(tree.size(), 1);
    }

    /// WHAT THE FIVE DO NOT SHOW. One address fills all five places, each with
    /// a commitment of its own, and the session opens. The chain can't tell
    /// this from five people. The application checks the number behind each
    /// entry, and that is an organisational guarantee.
    function test_five_places_do_not_prove_five_people() public {
        vm.startPrank(anyone);
        _neighboursRegister(core, 5);
        vm.stopPrank();

        vm.prank(coordinator);
        core.commitRegistrationsToTree(0);
        assertEq(_open(), 1, "one person, five secrets, one session");
    }

    // ══════════════════════════════════════════════════════════════════════
    // THE FINGERPRINT
    // ══════════════════════════════════════════════════════════════════════

    /// A stranger writes the five lines to a file, runs a tool of their own
    /// over it and gets the number the chain holds.
    function test_a_stranger_gets_the_same_community_fingerprint() public {
        BeTrueCoreCore c = _create(NAME, CommunityKind.PUBLIC, "AZ");

        assertEq(c.getCommunityText(), TEXT, "the five lines");
        assertEq(c.communityFingerprint(), PRINTED_BY_SHA256SUM);
    }

    /// The same name, kind and country at another address is another community.
    function test_a_community_of_the_same_name_has_another_fingerprint() public {
        BeTrueCoreCore one = _create(NAME, CommunityKind.PUBLIC, "AZ");
        BeTrueCoreCore two = _create(NAME, CommunityKind.PUBLIC, "AZ");

        assertTrue(one.communityFingerprint() != two.communityFingerprint());
    }

    /// Every line counts, the chain id among them.
    function test_every_line_is_in_the_community_fingerprint() public pure {
        address a = address(0xABCDEF);
        bytes32 whole = _hash("N", CommunityKind.PUBLIC, "AZ", 10, a);

        assertEq(
            communityText("N", CommunityKind.PROFESSIONAL, "GE", 10, a),
            "N\nprofessional\nGE\n10\n0x0000000000000000000000000000000000abcdef"
        );
        assertTrue(whole != _hash("n", CommunityKind.PUBLIC, "AZ", 10, a), "the name");
        assertTrue(whole != _hash("N", CommunityKind.PROFESSIONAL, "AZ", 10, a), "the kind");
        assertTrue(whole != _hash("N", CommunityKind.PUBLIC, "GE", 10, a), "the country");
        assertTrue(whole != _hash("N", CommunityKind.PUBLIC, "AZ", 1, a), "the chain");
        assertTrue(whole != _hash("N", CommunityKind.PUBLIC, "AZ", 10, address(1)), "the address");
    }

    /// The log carries the text and its fingerprint from the first block, so an
    /// archive built from events alone knows whose it is.
    function test_the_log_announces_the_community() public {
        vm.expectEmit(true, true, true, true);
        emit BeTrueCoreCore.CommunityCreated(PRINTED_BY_SHA256SUM, TEXT);
        _create(NAME, CommunityKind.PUBLIC, "AZ");
    }

    /// Nothing the community lives through moves it: members, a session, a
    /// departure, another holder of the role.
    function test_the_fingerprint_outlives_everything_the_community_does() public {
        bytes32 before     = core.communityFingerprint();
        string memory text = core.getCommunityText();

        _enterFive();
        uint256 session_id = _open();
        _ask(IDENTITY_1);
        _endSession(session_id, _fiveAsRoster());
        vm.startPrank(coordinator);
        core.commitQueueToTree(0, _marked(1));
        core.proposeCoordinator(anyone);
        vm.stopPrank();
        vm.prank(anyone);
        core.acceptCoordinator();

        assertEq(core.communityFingerprint(), before);
        assertEq(core.getCommunityText(), text);
        assertEq(sha256(bytes(text)), before, "and the text still answers it");
    }

    /// A name that could write lines of its own is refused, and so is a missing
    /// one. A country is two capital letters.
    function test_a_name_cannot_write_lines_of_its_own() public {
        _createRefused("", "AZ", "Community name required");
        _createRefused("Company\npublic", "AZ", "Control character in name");
        _createRefused("Company\r", "AZ", "Control character in name");
        _createRefused("Company\x7f", "AZ", "Control character in name");
        _createRefused("Company", "az", "Country is two capital letters");
        _createRefused("Company", "A", "Country is two capital letters");
        _createRefused("Company", "", "Country is two capital letters");
    }

    // ══════════════════════════════════════════════════════════════════════
    // HELPERS
    // ══════════════════════════════════════════════════════════════════════

    function _enterFive() internal {
        _register1();
        _neighboursRegister(core, 4);
        vm.prank(coordinator);
        core.commitRegistrationsToTree(0);
    }

    function _fiveAsRoster() internal pure returns (bytes32[] memory roster) {
        roster = new bytes32[](5);
        roster[0] = IDENTITY_1;
        for (uint256 i = 0; i < 4; i++) roster[1 + i] = _neighbour(i);
    }

    function _openRefused() internal {
        bytes32[SESSION_DILEMMAS] memory hashes = _fingerprintsOf(_textsOf("dilemma"));
        vm.prank(coordinator);
        vm.expectRevert("Fewer than five places");
        core.openSession(hashes, DURATION);
    }

    function _create(string memory name, CommunityKind kind, bytes2 country)
        internal returns (BeTrueCoreCore)
    {
        vm.prank(CREATOR);
        return new BeTrueCoreCore(
            coordinator,
            address(matrix),
            address(harmony),
            address(engine),
            address(registrationVerifier),
            name,
            kind,
            country
        );
    }

    function _createRefused(string memory name, bytes2 country, bytes memory reason)
        internal
    {
        vm.expectRevert(reason);
        _create(name, CommunityKind.PUBLIC, country);
    }

    function _hash(
        string memory name,
        CommunityKind kind,
        bytes2 country,
        uint256 chain_id,
        address at
    ) internal pure returns (bytes32) {
        return sha256(bytes(communityText(name, kind, country, chain_id, at)));
    }
}
