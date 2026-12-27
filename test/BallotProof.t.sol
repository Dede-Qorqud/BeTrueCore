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
import "../contracts/NINNullifierRegistry.sol";
import "../contracts/Verifier.sol";
import "../contracts/BallotProofVerifier.sol";
import "../contracts/ExitProofVerifier.sol";
import "./CompositionTreeStub.sol";
import "./DilemmaTexts.sol";
import "./CommunityFixtures.sol";

/// @title BallotProof
/// @notice A seat in a session cannot be taken by somebody else
///
/// Real proofs all the way: the entry proof is the one of
/// test/VerifierRegistry.t.sol, the ballot proofs come from
/// circuits/NINBallotProof.circom, and behind the poll stand the registry and
/// both verifiers snarkjs exported. Two circuits made the label here, one at
/// entry and one at the ballot, and the first ballot passing shows that they
/// make the same one.
///
/// WHAT IS NOT CLAIMED HERE. That the circuit is sound. A test can show that
/// honest proofs pass and that chosen dishonest uses of them are refused. It
/// cannot show that no other proof exists. The circuit has been read by nobody
/// but its author, and the key behind the verifier has one contributor, who
/// could send a ballot under any label that has entered.
///
/// WHERE THE PROOFS COME FROM. circom 2.2.3 and snarkjs 0.7.6, by Steps 2d and
/// 4d of circuits/COMPILE.md, on 26 December 2026. The witness is identity 1 of
/// RegistrationFixtures.sol. The proofs were made for the values the first test
/// below checks. A change to the circuit, a new ceremony or a change to any of
/// those values needs new proofs. Do not edit the numbers by hand.
contract BallotProofTest is Test, DilemmaTexts, CommunityFixtures {

    /// @dev The poll has to stand where the proofs say it stands, so it comes
    ///      from an address that creates nothing else. Its own address then
    ///      stays put when its code changes.
    address internal constant POLL_CREATOR = address(0xBA110);
    address internal constant POLL_ADDRESS = 0x5a970eE1902490B82271c758bC90F4Ae565055bD;

    /// What the two proofs below were made for.
    uint256 internal constant BALLOT_1_HASH =
        38776396845324093955649221038104934285493614997458929967184877599572434461;
    uint256 internal constant BALLOT_2_HASH =
        78411565954530916343787772144808382870581051568381746989224600278342643494;

    uint256 internal constant SESSION = 1;

    uint256 internal constant ENTRY_ROOT =
        0x1b5ff9b92e76245189610bf73526189245b4d5242cf4a7f90b054634eedb0461;

    /// The session label of identity 1. Poseidon(identity_secret, 1).
    bytes32 internal constant LABEL =
        bytes32(uint256(0x2ad80f37234f39758324b19bf21df86129f2aa0a6bd2ceb66d6bac987483bb98));

    address internal coordinator = address(0x2);
    address internal participant = address(0x3);
    address internal stranger    = address(0xBAD);

    BeTrueCoreCore       internal core;
    NINNullifierRegistry internal registry;
    BallotProofVerifier  internal ballotVerifier;
    Poll                 internal poll;

    function setUp() public {
        EthicalMatrix matrix  = new EthicalMatrix();
        HarmonyAgent  harmony = new HarmonyAgent(address(matrix));
        VWUEngine     engine  = new VWUEngine(coordinator);
        core = new BeTrueCoreCore(
            coordinator,
            address(matrix),
            address(harmony),
            address(engine),
            address(new RegistrationVerifier()),
            COMMUNITY_NAME,
            CommunityKind.PUBLIC,
            COMMUNITY_COUNTRY
        );
        engine.setCoordinator(address(core));
        CompositionTreeStub tree = new CompositionTreeStub(address(core), ENTRY_ROOT);
        vm.prank(coordinator);
        core.setCompositionTree(address(tree));

        // Five places, or no session opens. The stand-in tree is then given
        // back the root the entry proof was made against.
        _neighboursRegister(core, 5);
        vm.prank(coordinator);
        core.commitRegistrationsToTree(0);
        tree.setRoot(ENTRY_ROOT);

        registry       = new NINNullifierRegistry(address(new Groth16Verifier()), address(core));
        ballotVerifier = new BallotProofVerifier();

        vm.prank(POLL_CREATOR);
        poll = new Poll(address(registry), coordinator, address(core), address(ballotVerifier));
        registry.setPoll(address(poll));

        _openSessionAndPoll();
    }

    // ── the world the proofs were made for ───────────────────────────────

    /// If this one fails, the refusals below say nothing: every proof would be
    /// refused for standing in the wrong place.
    function test_the_world_is_the_one_the_proofs_were_made_for() public view {
        assertEq(address(poll), POLL_ADDRESS, "the poll stands elsewhere");
        assertEq(block.chainid, 31337, "another chain");
        assertEq(poll.ballotHash(SESSION, 1, _ballot1()), BALLOT_1_HASH);
        assertEq(poll.ballotHash(SESSION, 2, _ballot2()), BALLOT_2_HASH);
    }

    // ── a copied entry ───────────────────────────────────────────────────

    /// A stranger copies the entry from the network and sends it first. He gets
    /// no ballot by it, and the participant loses none. Until 26 December 2026
    /// the stranger voted and the participant was turned away.
    function test_a_copied_entry_gives_the_stranger_nothing() public {
        _enter(stranger);

        // All the stranger holds is the label. He has no proof for a ballot of
        // his own, and the entry proof is not one.
        IBeTrueCoreAntiCollusion.ProvenBallot memory forged;
        forged.nullifier = LABEL;
        forged.proof_a   = _entryA();
        forged.proof_b   = _entryB();
        forged.proof_c   = _entryC();
        _refused(stranger, _ballot1(), forged);

        // The participant is in, by whoever's hand, and votes.
        vm.prank(participant);
        vm.expectRevert(abi.encodeWithSelector(
            NINNullifierRegistry.NullifierAlreadyUsed.selector, SESSION, LABEL
        ));
        poll.joinPoll(SESSION, LABEL, _entryA(), _entryB(), _entryC());

        assertTrue(poll.hasJoined(SESSION, LABEL), "the participant is in");
        _send(participant, _ballot1(), _proven1());
        _send(participant, _ballot2(), _proven2());
        assertEq(poll.getMessageCount(SESSION), 2);
    }

    // ── a copied ballot ──────────────────────────────────────────────────

    /// A stranger who copies a ballot and sends it first has delivered it. It
    /// is the same ballot of the same person, it counts once, and the
    /// participant goes on to the next.
    function test_a_copied_ballot_is_delivered_and_not_taken() public {
        _enter(participant);
        _send(stranger, _ballot1(), _proven1());

        _refused(participant, _ballot1(), _proven1());
        _refused(stranger, _ballot1(), _proven1());

        _send(participant, _ballot2(), _proven2());
        assertEq(poll.getMessageCount(SESSION), 2);
    }

    /// The last ballot stands. Nobody can put an earlier one on top of it, and
    /// nobody can send the last one a second time and spend the budget by it.
    function test_an_old_ballot_cannot_be_sent_again() public {
        _enter(participant);
        _send(participant, _ballot1(), _proven1());
        _send(participant, _ballot2(), _proven2());

        _refused(stranger, _ballot1(), _proven1());
        _refused(participant, _ballot1(), _proven1());
        _refused(stranger, _ballot2(), _proven2());
        _refused(participant, _ballot2(), _proven2());
    }

    /// Nor can the second be let through before the first.
    function test_ballots_go_in_their_own_order() public {
        _enter(participant);
        _refused(participant, _ballot2(), _proven2());
    }

    // ── the proof fits one ballot ────────────────────────────────────────

    /// The ciphertext and the key that opens it, one at a time.
    function test_a_changed_ballot_is_refused() public {
        _enter(participant);

        IBeTrueCoreAntiCollusion.Message memory m = _ballot1();
        m.encrypted_data = hex"a1a1a1a2";
        _refused(stranger, m, _proven1());

        m = _ballot1();
        m.ephemeral_pk[0] = 10;
        _refused(stranger, m, _proven1());

        m = _ballot1();
        m.ephemeral_pk[1] = 13;
        _refused(stranger, m, _proven1());
    }

    /// The seal. Changed, it would make the ballot open to nobody's leaf, and a
    /// real choice would turn into silence.
    function test_a_changed_seal_is_refused() public {
        _enter(participant);
        IBeTrueCoreAntiCollusion.ProvenBallot memory p = _proven1();
        p.seat_seal += 1;
        _refused(stranger, _ballot1(), p);

        p = _proven1();
        p.seat_seal = _proven2().seat_seal;
        _refused(stranger, _ballot1(), p);
    }

    /// The label. A person who has entered cannot send a ballot as another who
    /// has. The second label is taken as entered, whatever it is.
    function test_a_ballot_is_refused_under_another_label() public {
        _enter(participant);
        bytes32 other = bytes32(uint256(LABEL) + 1);
        vm.mockCall(
            address(registry),
            abi.encodeCall(NINNullifierRegistry.isNullifierUsed, (SESSION, other)),
            abi.encode(true)
        );

        IBeTrueCoreAntiCollusion.ProvenBallot memory p = _proven1();
        p.nullifier = other;
        _refused(participant, _ballot1(), p);
    }

    /// The label again, written the second way a field element can be written.
    /// It is not a second participant.
    function test_a_label_has_one_form() public {
        _enter(participant);
        IBeTrueCoreAntiCollusion.ProvenBallot memory p = _proven1();
        p.nullifier = bytes32(uint256(LABEL) + FIELD);
        vm.expectRevert(abi.encodeWithSelector(Poll.NotJoined.selector, SESSION));
        poll.publishMessage(SESSION, _ballot1(), p);
    }

    /// The chain. Everything else stays where it was.
    function test_a_ballot_is_refused_on_another_chain() public {
        _enter(participant);
        vm.chainId(block.chainid + 1);
        _refused(participant, _ballot1(), _proven1());
    }

    /// The poll. A second one over the same core and the same registry.
    function test_a_ballot_is_refused_by_another_poll() public {
        _enter(participant);
        poll = new Poll(address(registry), coordinator, address(core), address(ballotVerifier));
        _openPoll();
        _refused(participant, _ballot1(), _proven1());
    }

    /// One point of the proof turned into its opposite. It is still a point of
    /// the curve, so what refuses it is the check itself and not its shape.
    function test_a_proof_that_was_touched_is_refused() public {
        _enter(participant);
        uint256 base = 21888242871839275222246405745257275088696311157297823662689037894645226208583;
        IBeTrueCoreAntiCollusion.ProvenBallot memory p = _proven1();
        p.proof_c[1] = base - p.proof_c[1];
        _refused(participant, _ballot1(), p);
    }

    // ── entry comes first ────────────────────────────────────────────────

    /// The ballot circuit has no tree in it. That its maker belongs to the
    /// community was shown at entry, so without entry there is no ballot.
    function test_no_ballot_without_entry() public {
        vm.prank(participant);
        vm.expectRevert(abi.encodeWithSelector(Poll.NotJoined.selector, SESSION));
        poll.publishMessage(SESSION, _ballot1(), _proven1());
    }

    // ── what the log says ────────────────────────────────────────────────

    /// The record of a ballot carries the seal and not the label, and the two
    /// seals of one person differ.
    function test_the_log_of_a_ballot_carries_no_label() public {
        _enter(participant);
        vm.recordLogs();
        _send(participant, _ballot1(), _proven1());
        _send(participant, _ballot2(), _proven2());

        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 2, "one record for each ballot");
        uint256[2] memory seals;
        for (uint256 i = 0; i < 2; i++) {
            assertEq(logs[i].topics.length, 2, "its name and the poll");
            uint256 index;
            bytes memory text;
            uint256[2] memory key;
            uint256 time;
            (index, text, key, seals[i], time) =
                abi.decode(logs[i].data, (uint256, bytes, uint256[2], uint256, uint256));
            assertEq(
                logs[i].data,
                abi.encode(index, text, key, seals[i], time),
                "these five and nothing else"
            );
            assertTrue(seals[i] != uint256(LABEL));
        }
        assertTrue(seals[0] != seals[1], "a fresh seal for each ballot");
    }

    // ── the verifier, and what is not one ────────────────────────────────

    /// The order of the four, asked of the verifier directly. A public signal
    /// has one form only.
    function test_the_verifier_takes_the_four_in_one_order_and_one_form() public view {
        IBeTrueCoreAntiCollusion.ProvenBallot memory p = _proven1();
        uint256[4] memory s = [uint256(LABEL), p.seat_seal, SESSION, BALLOT_1_HASH];
        assertTrue(ballotVerifier.verifyProof(p.proof_a, p.proof_b, p.proof_c, s));

        for (uint256 i = 0; i < 3; i++) {
            (s[i], s[i + 1]) = (s[i + 1], s[i]);
            assertFalse(ballotVerifier.verifyProof(p.proof_a, p.proof_b, p.proof_c, s));
            (s[i], s[i + 1]) = (s[i + 1], s[i]);
        }
        for (uint256 i = 0; i < 4; i++) {
            s[i] += FIELD;
            assertFalse(ballotVerifier.verifyProof(p.proof_a, p.proof_b, p.proof_c, s));
            s[i] -= FIELD;
        }
    }

    /// The session, asked of the verifier directly: a ballot of one session is
    /// not a ballot of the next.
    function test_a_proof_is_refused_for_another_session() public view {
        IBeTrueCoreAntiCollusion.ProvenBallot memory p = _proven1();
        uint256[4] memory s = [uint256(LABEL), p.seat_seal, SESSION + 1, BALLOT_1_HASH];
        assertFalse(ballotVerifier.verifyProof(p.proof_a, p.proof_b, p.proof_c, s));
    }

    /// A poll is not deployed over nothing. And the exit verifier, which takes
    /// four numbers too and so cannot be told apart by its shape, refuses every
    /// ballot when it stands here by mistake.
    function test_what_stands_in_place_of_the_verifier() public {
        vm.expectRevert("No ballot verifier at this address");
        new Poll(address(registry), coordinator, address(core), address(0));
        vm.expectRevert("No ballot verifier at this address");
        new Poll(address(registry), coordinator, address(core), address(0x1234));

        IBeTrueCoreAntiCollusion.ProvenBallot memory p = _proven1();
        uint256[4] memory s = [uint256(LABEL), p.seat_seal, SESSION, BALLOT_1_HASH];
        assertFalse(new ExitProofVerifier().verifyProof(p.proof_a, p.proof_b, p.proof_c, s));
    }

    // ── steps ────────────────────────────────────────────────────────────

    uint256 internal constant FIELD =
        21888242871839275222246405745257275088548364400416034343698204186575808495617;

    function _openSessionAndPoll() internal {
        bytes32[SESSION_DILEMMAS] memory hashes = _fingerprintsOf(_textsOf("dilemma"));
        vm.prank(coordinator);
        uint256 session_id = core.openSession(hashes, 1 days);
        assertEq(session_id, SESSION);
        _openPoll();
    }

    function _openPoll() internal {
        IBeTrueCoreAntiCollusion.PollConfig memory c;
        c.dilemma_hashes = _fingerprintsOf(_textsOf("dilemma"));
        c.max_messages   = MAX_SESSION_ACTIONS;
        vm.prank(coordinator);
        poll.openPoll(c);
    }

    /// @dev The entry proof of the participant, carried by anybody.
    function _enter(address carrier) internal {
        vm.prank(carrier);
        poll.joinPoll(SESSION, LABEL, _entryA(), _entryB(), _entryC());
    }

    function _send(
        address from,
        IBeTrueCoreAntiCollusion.Message memory m,
        IBeTrueCoreAntiCollusion.ProvenBallot memory p
    ) internal {
        vm.prank(from);
        poll.publishMessage(SESSION, m, p);
    }

    function _refused(
        address from,
        IBeTrueCoreAntiCollusion.Message memory m,
        IBeTrueCoreAntiCollusion.ProvenBallot memory p
    ) internal {
        uint256 before = poll.getMessageCount(SESSION);
        vm.prank(from);
        vm.expectRevert(abi.encodeWithSelector(Poll.InvalidBallotProof.selector, SESSION));
        poll.publishMessage(SESSION, m, p);
        assertEq(poll.getMessageCount(SESSION), before, "nothing was recorded");
    }

    // ── the two ballots and their proofs ─────────────────────────────────

    function _ballot1() internal pure returns (IBeTrueCoreAntiCollusion.Message memory m) {
        m.encrypted_data = hex"a1a1a1a1";
        m.ephemeral_pk   = [uint256(11), 12];
    }

    function _ballot2() internal pure returns (IBeTrueCoreAntiCollusion.Message memory m) {
        m.encrypted_data = hex"b2b2b2b2";
        m.ephemeral_pk   = [uint256(22), 23];
    }

    function _proven1()
        internal pure returns (IBeTrueCoreAntiCollusion.ProvenBallot memory p)
    {
        p.nullifier = LABEL;
        p.seat_seal = 0x25802df161e2bbf8b3a3667c8edce6d025d29924e01334df889881e555476986;
        p.proof_a[0]    = 0x128142b0dc71f5d98abf34309bb36a78f717f75ca0130e34cb77077637a3e3ed;
        p.proof_a[1]    = 0x0d9f3135bc2aa99ac3f271df3e67e13426140f735febdfa174f09ce48394a2e0;
        p.proof_b[0][0] = 0x0d28b3f56e374e108a8234e43fe92b5b32cff2bd5aecbb957654787556e181ec;
        p.proof_b[0][1] = 0x0a9d99383d91e4bb4c916afe8d997e2613d86aa57d083a5048751c356dc5c499;
        p.proof_b[1][0] = 0x008b06d828cda976b20c0273839220c78aa556e14fe392cf94bb503f5e3072c6;
        p.proof_b[1][1] = 0x25fb6a10476836051c8b8038c3c6b422c4df3d943eeb7b6e3b9e781bced4dcfb;
        p.proof_c[0]    = 0x194bc79a41ffc9aaad16e3cc64d132ad9ce4f1b56b3c03691f7697347618307f;
        p.proof_c[1]    = 0x0567a2b1ff71cf4725a4ec3c32ddef4a12388a04bc20f3505f85f7a3d0cc55ba;
    }

    function _proven2()
        internal pure returns (IBeTrueCoreAntiCollusion.ProvenBallot memory p)
    {
        p.nullifier = LABEL;
        p.seat_seal = 0x1e09c6322592fe633e8056f54375c0cdabafd13bf73bc53f56023a3107665680;
        p.proof_a[0]    = 0x0fd65998eab9b7a445866f8cbf9e0029751c246e62df8e915aa167d991771a75;
        p.proof_a[1]    = 0x0b641c660656f269e79d04b00c4b8e325050b4da613dbe46963cc47f93b51146;
        p.proof_b[0][0] = 0x0b1f4747077074172a07e285d19cbfaa52a880385686879b6cb5255797b6e24a;
        p.proof_b[0][1] = 0x1af8d82f678e8ebd25b90e9c4c0bd3f013b50ae57536f70ab26415961d6e630e;
        p.proof_b[1][0] = 0x012ea8117df3f82f79f67685f21f879015745a6c92473e4012ebccd91b3e29d2;
        p.proof_b[1][1] = 0x274b83d532b0a9eb2c5a703e342c212fe6e684ea46dde8ba021d1a0c5003fdeb;
        p.proof_c[0]    = 0x1ee6901dfc19a26573f3fa4bf0d7fead1908cce59a062af3f3f047dc9983b740;
        p.proof_c[1]    = 0x2330482b404f9e5f53b4133003d13e1e33092616d2f1b123b323e3f18f5d49a9;
    }

    // ── the entry proof, as in test/VerifierRegistry.t.sol ───────────────

    function _entryA() internal pure returns (uint256[2] memory a) {
        a[0] = 0x0369df667ae03e0b070f7c61328b57ec5340d7949275146f8c77491c3df4c788;
        a[1] = 0x2ae1cc2b999cc58ca3dc55a594155047bcf51eb740399aca32c727285f243677;
    }

    function _entryB() internal pure returns (uint256[2][2] memory b) {
        b[0][0] = 0x01eb188495e426ea47a4fb87c34da09bbbbb78fd1b01eaa34bf39195434a96da;
        b[0][1] = 0x2fb093841c3853cf9d77d2f40e6cd93c8f1aa67df57ca0a2e4dbe069be0ef51a;
        b[1][0] = 0x2584cf11cc75e31f282c0f590bde8b0452bf6ad356053a90dde7dff4fb240b50;
        b[1][1] = 0x0806d96d4322b1e12f4d2bb3a1a301139316f42dddc2e9309e4e541bc9978b03;
    }

    function _entryC() internal pure returns (uint256[2] memory c) {
        c[0] = 0x00e22f325c2b6b7b5ef8433fda49821391b6d968f843dfd8945faa5490484c68;
        c[1] = 0x1d4f9ba0bdc8856d08c9cbab966cb3c910f6ae5f4aae2cda2c80877bca6350ff;
    }
}
