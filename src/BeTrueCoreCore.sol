// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./IBeTrueCore.sol";
import "./EthicalMatrix.sol";
import "./HarmonyAgent.sol";
import "./VWUEngine.sol";

/// @title BeTrueCoreCore
/// @notice Main implementation contract for BeTrueCore
/// @dev Part of BeTrueCore Developer Package v0.3
/// @author Farman Guliyev (Safarnur) — github.com/Dede-Qorqud/BeTrueCore
///
/// Architecture: L0 (NIN-code ZK) → L1 (ZK + anti-collusion protocol) → L2 (Optimism) →
///               L3 (Lit Protocol) → L4 (Celestia DA) → L5 (AI agents, read-only)
///
/// Constitutional principle: AI is the notary. The human is the author.
/// Paradigm: secret citizen — transparent decision
///
/// Pre-block visibility (audit lens B5)
/// Every argument this contract receives is visible on the peer-to-peer
/// network before it reaches a block, and stays in the chain's history
/// afterwards: the commitment in register(), and in applySessionParticipation()
/// the full list of commitments together with the per-person session data
/// aligned to it. No choice reaches this contract. Entry and ballots go
/// through Poll.sol alone since 26 December 2026. Removing a field from an event does not remove it from
/// the call. 
/// Stage A closed the log; it did not close the input.
/// See AUTHORITY_CHAIN.md §11.
///
/// Participant-authored text reaches this contract once (audit lens B1)
/// A session is opened with the fingerprint of each of its three dilemmas, and
/// the ballots, encrypted, stay with Poll.sol. The texts
/// themselves come with the result. finalizeSession compares each with the
/// fingerprint, writes it to the log and reads nothing else out of it. Nothing
/// in this file branches on what a text says, so nothing here can be steered by
/// one, and no change here closes prompt injection either: the L5 agents read
/// the same text off-chain, before it is published. What the chain contributes
/// is that a text shown afterwards is the text that was in force. The prompts
/// that were not selected never reach the chain. The boundary itself is in
/// docs/AUTHORITY_CHAIN.md, §13.

/// @title IRegistrationVerifier
/// @notice The on-chain half of the registration circuit, NINCommitment.circom.
/// @dev Declared here and not imported, for the reason NINNullifierRegistry.sol
///      declares IGroth16Verifier itself: src/ and contracts/ are two Foundry
///      profiles, and a generated verifier is reached by its shape, not by a
///      path. The implementation is contracts/RegistrationVerifier.sol,
///      exported by snarkjs from the zkey of NINCommitment and renamed there,
///      because the generated name collides with contracts/Verifier.sol.
///
///      One public signal, and it is the commitment: circom makes an output
///      signal public by definition of the language, and NINCommitment
///      declares no public input. Hence uint[1] here, against the uint[3] of
///      the voting circuit — the two verifiers are not interchangeable, and
///      the compiler says so.
interface IRegistrationVerifier {
    function verifyProof(
        uint[2]    calldata _pA,
        uint[2][2] calldata _pB,
        uint[2]    calldata _pC,
        uint[1]    calldata _pubSignals
    ) external view returns (bool);
}

/// @notice The community's composition tree, declared here rather than imported
/// @dev Same reason as IRegistrationVerifier above: contracts/ and src/ are two
///      Foundry profiles, and src/ does not reach across into contracts/. Only
///      the calls this contract makes are declared.
interface ICompositionTree {
    function currentRoot() external view returns (uint256);
    function registrar()   external view returns (address);
    function nextIndex()   external view returns (uint256);
    function size()        external view returns (uint256);
    function insertBatch(uint256[] calldata leaves) external;
    function removeLeaf(
        uint256 leaf_index,
        uint256 leaf,
        uint256[20] calldata siblings
    ) external;
}

/// @notice The check of the right to leave
/// @dev The right to leave is a proof of knowledge of what the leaf was made
///      from: a salt and a secret drawn afresh for each community, and the
///      number behind them. This contract does not look inside. It takes the
///      leaf as one opaque number, passes it here and reads nothing out of it.
///      Until a verifier is wired, nobody can put an exit in the queue.
///
///      The caller comes with the leaf, and the proof has to have been made
///      for that caller. The core passes the address it was called by and
///      checks nothing about it. What answers this call is
///      contracts/ExitRight.sol: it hands the verifier behind it the leaf,
///      the caller, the address of this contract and the chain id, as four
///      public signals the proof has to have been made for. Behind it stands
///      contracts/ExitProofVerifier.sol, generated from
///      circuits/NINExitProof.circom. That circuit is written and has been
///      read by nobody but its author.
///      A proof of knowledge that any bearer can use would let a reader
///      of the chain queue another person's exit, because the registration
///      proof shows the same knowledge and is public from the moment it is
///      sent.
interface IExitVerifier {
    function verifyExit(uint256 leaf, address caller, bytes calldata proof)
        external
        view
        returns (bool);
}

contract BeTrueCoreCore is IBeTrueCore {

    // ─────────────────────────────────────────────────────────────
    // STATE
    // ─────────────────────────────────────────────────────────────

    /// @notice Participant registry
    mapping(bytes32 => Participant) private participants;

    /// @notice Session registry
    mapping(uint256 => Session) private sessions;

    /// @notice Session results (after coordinator finalization)
    mapping(uint256 => SessionResult) private sessionResults;

    /// @notice Session counter
    uint256 private sessionCounter;

    /// @notice Connected contracts
    EthicalMatrix public ethicalMatrix;
    HarmonyAgent  public harmonyAgent;
    VWUEngine     public vwuEngine;

    /// @notice Which community this is: SHA-256 over getCommunityText()
    /// @dev Taken in the constructor, with no setter. One deployment of this
    ///      contract is one community. How the text is made up, and why the
    ///      address is in it, is at communityText in IBeTrueCore.sol.
    bytes32 public immutable communityFingerprint;

    /// @notice The five lines behind the fingerprint
    /// @dev Written once, in the constructor. A string cannot be immutable in
    ///      Solidity, so what keeps this one from changing is that no function
    ///      in this file writes it, and the fingerprint would show if one did.
    string private communityLines;

    /// @notice Verifier of the registration proof — fixed at deployment
    /// @dev Immutable on purpose, and the choice is not a matter of taste. A
    ///      setter here would be a new role: whoever held it could point this
    ///      contract at a verifier that accepts anything, and registration
    ///      would be back where it was with the text still claiming otherwise.
    ///      This contract states that no role stands above participants, so the
    ///      address is given once, in the constructor, and the Deployment
    ///      Checklist carries it as a third step.
    IRegistrationVerifier public immutable registrationVerifier;

    /// @notice The community's composition tree — the snapshot a session takes
    /// @dev This is the ONE wire the architecture could not make immutable, and
    ///      the reason is the order of deployment, not a preference. The tree
    ///      names this contract as its registrar and takes that address in its
    ///      own constructor, so the tree cannot exist until this contract does,
    ///      and this contract cannot be given the tree's address in its
    ///      constructor. One of the two has to be wired afterwards.
    ///
    ///      What keeps it from becoming a standing power. It can be set once
    ///      and never again. It is refused unless the tree offered names THIS
    ///      contract as its registrar, so a mistyped or hostile address cannot
    ///      be wired: a contract that does not answer registrar() reverts the
    ///      call, and one that answers with another address is refused. And
    ///      until it is set, openSession reverts, so a deployment that forgets
    ///      this step cannot quietly run a session against nothing.
    ///
    ///      What remains, stated rather than left out: the coordinator chooses
    ///      which conforming tree is wired, and a tree it deployed itself
    ///      conforms. Nothing here distinguishes the community's tree from an
    ///      empty one built to pass this check, and nothing in this contract
    ///      can — the community's tree is the one the community registered
    ///      into, which is a fact outside the chain. The Deployment Checklist
    ///      carries this as a step of the same continuous run, and the
    ///      published address is the thing a reader checks. Audit lens B8.
    ICompositionTree public compositionTree;

    /// @notice The one queue the tree is written from: entries and exits, in
    ///         the order they were asked for
    /// @dev The reason the coordinator cannot choose WHO enters the composition
    ///      or who leaves it, only WHEN. register() appends an entry and
    ///      requestExit() appends an exit, and nothing else writes here; the
    ///      tree is written from the front, in order, so a place cannot be
    ///      stepped over: skipping it would leave it first in line for the next
    ///      call. Whether a place is an entry or an exit is the flag kept in
    ///      queueIsExit. One queue and one flag, not two queues.
    ///
    ///      This publishes no commitment that was not already public. Each one
    ///      arrives as an argument of register(), visible on the network before
    ///      it reaches a block and in the chain's history afterwards — the note
    ///      at the head of this file. What the array adds is convenience of
    ///      enumeration: reading the set no longer means scanning the history.
    ///      Audit lens B4.
    bytes32[] private registeredCommitments;

    /// @notice How many of them have been written into the composition tree
    /// @dev The head of the queue. Everything below this index is in the tree,
    ///      everything from it up is waiting, and it only ever moves forward.
    uint256 private committedToTree;

    /// @notice Which places of the queue are exits; every other place is an entry
    mapping(uint256 => bool) private queueIsExit;

    /// @notice How many exits are in the queue and not yet in the tree
    /// @dev One more with every requestExit, one less with every leaf zeroed.
    ///      openSession refuses while it is above zero. Counted rather than
    ///      looked for, because a search would cost more the longer the queue
    ///      is, and anybody can make the queue longer by registering.
    uint256 private exitsWaiting;

    /// @notice Where a commitment sits in the tree, plus one. Zero while it is
    ///         not in the tree.
    /// @dev Set when the commitment is written in and never cleared: a place
    ///      that was zeroed is spent, not freed. Nobody supplies an index, so
    ///      nobody can aim an exit at another person's place. The core reads no
    ///      part of the leaf to find it: the commitment is the key as it stands.
    mapping(bytes32 => uint256) private treeIndexPlusOne;

    /// @notice An exit for this commitment is in the queue or already done
    mapping(bytes32 => bool) private exitQueued;

    /// @notice This commitment's leaf has been zeroed. It does not come back.
    /// @dev The record in `participants` stays, so register() answers "Already
    ///      registered" to the same commitment, and the weight engine, which
    ///      has no exit, would refuse it too.
    mapping(bytes32 => bool) private exited;

    /// @notice This session's participation has been credited
    /// @dev Set once, by applySessionParticipation, after the whole roster of
    ///      the session has been credited. It does two things. It ends a
    ///      session for the purposes of the tree: a session is over when it
    ///      has been finalized AND credited, and not before. And it bars a
    ///      second credit of the same session, which would move every balance
    ///      in the roster again. The list a session is credited from
    ///      must cover the roster it opened with, so nobody in that roster may
    ///      leave until the crediting is done. Nothing outside this contract
    ///      reads it and no getter exposes it; the event
    ///      ParticipationApplied already announces the same fact.
    mapping(uint256 => bool) private participationApplied;

    /// @notice The check of the right to leave, wired once
    /// @dev See IExitVerifier. Zero until wired, and while it is zero an exit
    ///      cannot enter the queue.
    IExitVerifier public exitVerifier;

    /// @notice Anti-collusion coordinator address (only can finalize sessions)
    address public maciCoordinator;

    /// @notice Address named to take over the coordinator role, not yet in force
    address public pendingCoordinator;

    // No role stands above participants in this contract: sessions are
    // opened and finalized by the coordinator, and the coordinator is the
    // community itself.
    //
    // How the role is held and passed. The deployment address picks
    // maciCoordinator once, in the constructor. From there the role passes
    // only through the acting coordinator, in two steps, under COORDINATOR
    // HANDOVER below; the deploying address has no further say and cannot take
    // the role back. The cost of that choice is stated plainly: if the
    // coordinator's key is lost, nothing in this file can move the role, and
    // reaching it means redeploying this contract. The role is meant to be
    // temporary and to end with the community governing through the protocol
    // itself — the position on the three trials is stated once, at the
    // coordinator field in Poll.sol.
    //
    // A handover mid-session. Nothing here stops one, and finalizeSession
    // checks the current holder only, so sessions opened by the previous
    // coordinator are finalized by the next one. This is deliberate — a session
    // must not become unfinalizable because the role moved — and it is what the
    // session counter in CoordinatorTransferred records: the event fixes where
    // in the run of sessions the role changed hands, so a reader of the archive
    // can tell which sessions were opened under which holder. The counter is
    // not a session id and does not say that a session was open at that moment.
    //
    // Where the leverage actually is (audit lens B8). Not in this role as such.
    // The coordinator alone opens sessions and alone calls
    // applySessionParticipation with a roster and the deltas against it,
    // neither of them proved to the contract, so crediting a participant nobody
    // chose costs one coordinator call (lens B7). Those deltas are the weight
    // itself: the formula runs off-chain, before the call, and what crosses
    // into the chain is its result. Capturing the role therefore yields the
    // power to set what any participation was worth — a stronger power than
    // opening sessions, and one no check in this file constrains. The boundary
    // is in docs/AUTHORITY_CHAIN.md, §14.

    /// @notice Number of successful register() calls — aggregate only
    /// @dev Not the number of people, and not the size of the community.
    ///      register() verifies a Groth16 proof of the commitment and takes
    ///      one entry per registered secret, so an entry counted here cost a
    ///      proof rather than a call. It is still not a count of people: one
    ///      human who generates two secrets holds two provable commitments,
    ///      and nothing here tells those from two made by two people.
    ///      It is no longer unrelated to the tree, either. Every call counted
    ///      here pushes its commitment into the queue from which
    ///      contracts/CompositionTree.sol is fed, in that order, so this
    ///      counter and the tree differ by the entries still waiting in the
    ///      queue and by nothing else. It falls by one when a leaf is zeroed for
    ///      a person who left, so once the queue is empty it equals the tree's
    ///      own size(). What a session proves membership against is neither of
    ///      the two but roster_root, the root it snapshotted when it opened.
    ///      The roster of a session is taken from the tree, not from this
    ///      counter: someone registered but not yet written in is not in it.
    uint256 private participantCount;

    /// @notice Σ VWU of the people now in the composition tree, kept in step
    ///         with the engine — aggregate only
    /// @dev Why it is here and not in VWUEngine. A session fixes its roster
    ///      when it opens, and the silent row of the Panorama is that roster
    ///      less the two sides, so the roster has to be a figure the contract
    ///      holds rather than one supplied with the result. The count was
    ///      already here; the weight was not, and the engine exposes no sum —
    ///      balances are private there and getStatusDistribution gives levels,
    ///      not weight. This contract already receives both parts: the
    ///      non-burnable base at registration and every applied delta
    ///      afterwards, the engine's own bounded figure. So it keeps the sum
    ///      itself instead of opening a new aggregate on the engine.
    ///      This publishes nothing new. The three sums of any dilemma of
    ///      a finalized session already add up to it, and the registration count is
    ///      emitted on every registration. What it adds is a fixed point to
    ///      check a result against.
    ///      It moves when the tree moves, not when register() is called: it
    ///      grows by a person's weight when their commitment is written into
    ///      the tree and falls by that weight when their leaf is zeroed. A
    ///      registration still waiting in the queue is not in it, which is what
    ///      keeps it in step with the count a session takes from the tree.
    uint256 private rosterWeightTotal;

    // ─────────────────────────────────────────────────────────────
    // AGGREGATE EVENTS — no event field names a participant
    //
    // That is a statement about the fields. It is not a statement about what
    // the chain discloses, and the three events below disclose more together
    // than any of them does alone. Two are emitted inside the participant's
    // own transaction; the third is emitted inside a call whose arguments
    // list every commitment credited. Counting them per session yields
    // quantities none of them carries. See the pre-block note at the head of
    // this file and the per-event notes below. Audit lens B4.
    // ─────────────────────────────────────────────────────────────

    /// @notice The registry grew by one. No commitment, no address.
    /// @dev The field is a count of entries, not of people — see the note at
    ///      participantCount. Published as a count of participants it would
    ///      overstate what the protocol establishes, and the same caution
    ///      applies to getParticipantCount() in the view section and to every
    ///      text of the project that calls the roster closed.
    event RegistryGrew(uint256 participant_count);

    /// @notice A session was opened. Each of its dilemmas is named by its hash.
    /// @dev Adds nothing that was not already public: the hashes arrive as an
    ///      argument of openSession and are readable afterwards through
    ///      getSession. They stand in the data of the event and not in its
    ///      topics, so a log cannot be searched by one dilemma's hash: a topic
    ///      over an array holds the hash of the array and names none of them.
    ///      What the event adds is durability of the anchor. The text
    ///      behind each hash is published at the end by DilemmaPublished. It
    ///      is what the L5 observation agents read, and a
    ///      report about a session can be checked afterwards only against the
    ///      text that was actually in force. An archive assembled from events
    ///      was carrying the end of a session and not its beginning.
    ///
    ///      roster_root is here for the same reason, and it is the one that
    ///      makes a session checkable by someone who was not watching. It is
    ///      the composition root the session snapshotted, the value every
    ///      membership proof for this session verifies against. Without it in
    ///      the log, a reader with the archive and nothing else can see that a
    ///      session happened and cannot see which composition it ran over;
    ///      the value was readable only by calling getSession on a live node.
    ///      The archive is what L5 reads and what a third party is handed, so
    ///      a figure that lives only in storage is, for them, not published at
    ///      all. It discloses nothing new: getSession returned it already.
    ///      Audit lens B1 and B4.
    event SessionOpened(
        uint256 indexed session_id,
        bytes32[SESSION_DILEMMAS] dilemma_hashes,
        uint256 start_time,
        uint256 end_time,
        uint256 roster_root
    );

    /// @notice Session participation was applied to ratings.
    /// @dev participants_counted is the size of the roster credited for the
    ///      session. A record exists for every fixed participant, silence
    ///      included, so this number is the roster, not the turnout. How many
    ///      chose neither side of a dilemma is in the result, counted by this
    ///      contract as the roster less the two sides, for each dilemma
    ///      apart. That number is published by design. Silence is a recorded
    ///      state, not missing data, and a sovereign signal rather than an
    ///      absence to be hidden. What stays closed is which participant was
    ///      silent — the count says how many, never who.
    ///      The call that emits this also lists, in its arguments, the
    ///      commitments credited; the calls to joinPoll in Poll.sol yield the
    ///      addresses that entered. For one session the second set is of people
    ///      in the first, and over a run of sessions their intersections pair an address
    ///      with a commitment, though the two are never published together.
    ///      Stage A removed the derivation of a commitment from an address;
    ///      this is the same correspondence re-formed from published sets.
    ///      Audit lens B4. See AUTHORITY_CHAIN.md §11.
    event ParticipationApplied(uint256 indexed session_id, uint256 participants_counted);

    /// @notice A session was finalized; the result carries the Panorama's rows
    ///         for each of its dilemmas.
    /// @dev Declared here because this is where aggregate events live. The
    ///      result carries six figures for each dilemma — a count and a sum of
    ///      weight for Option A, for Option B and for silence — and the silent
    ///      pair is this contract's own subtraction. It carries no verdict:
    ///      HarmonyAgent emits those in the same transaction, naming the
    ///      dilemma. What those figures disclose, and why they
    ///      are not removable, is stated in full at their declaration in
    ///      IBeTrueCore.sol: publishing them is what the Panorama shows and
    ///      what makes the result recomputable by a third party, which is the
    ///      requirement they exist for. The counts narrow the reconstruction
    ///      further than the sums did alone; that is recorded there, in one
    ///      place rather than two.
    event SessionFinalized(uint256 indexed session_id, SessionResult result);

    /// @notice The text of one dilemma, published with the result it belongs to
    /// @dev This is where a dilemma's text is published, and the only place.
    ///      Emitted by finalizeSession, once for each dilemma, after the text
    ///      has been matched with the fingerprint the session opened with. What
    ///      the text consists of and how the fingerprint is taken: see
    ///      dilemmaFingerprint in IBeTrueCore.sol.
    ///
    ///      Until this event the text is seen by the participants alone. After
    ///      it the text is public for good: a log cannot be taken back, so
    ///      whatever a dilemma says about a person stays said. Nodes may drop
    ///      old logs, and then the text comes from an archive. Wherever a copy
    ///      comes from, the fingerprint in SessionOpened says whether it is the
    ///      right one.
    event DilemmaPublished(
        uint256 indexed session_id,
        uint8   indexed dilemma,
        string  text
    );

    // ─────────────────────────────────────────────────────────────
    // THE STATUS TABLE IS NOT HERE
    //
    // It stands in VWUEngine.sol alone, and the distribution that engine
    // publishes is the only status this package keeps. Until 22 December 2026
    // this file held a second set of the six thresholds under the same names,
    // with a _computeStatus of its own over them, and nothing compared the two.
    // The copy fed one private field that no function read — the comment over
    // struct Participant in IBeTrueCore.sol had said so for as long as the
    // field existed — so the field went with it rather than being wired to the
    // engine. Nothing is read from the engine in its place, because nothing
    // here needs a status at all.
    //
    // A class of its own in .github/workflows/forbidden-words.yml holds the six
    // names shut inside this file. VWU_BASE is not among them: this file asks
    // the engine for the floor, by the getter, at registration.
    // ─────────────────────────────────────────────────────────────

    /// @notice A community was created. Emitted once, by the constructor.
    /// @dev The text is all of it public from the first block and for good, so
    ///      the application warns whoever creates a community not to put a
    ///      person's name in it. It speaks of the community and of no
    ///      participant.
    event CommunityCreated(bytes32 indexed fingerprint, string text);

    // ─────────────────────────────────────────────────────────────
    // CONSTRUCTOR
    // ─────────────────────────────────────────────────────────────

    /// @param _name    The community's name. Many communities may share one.
    /// @param _kind    Public or professional
    /// @param _country Two capital letters. That they name a country is not
    ///                 checked here, and neither is that the members live in it
    constructor(
        address _maciCoordinator,
        address _ethicalMatrix,
        address _harmonyAgent,
        address _vwuEngine,
        address _registrationVerifier,
        string memory _name,
        CommunityKind _kind,
        bytes2 _country
    ) {
        maciCoordinator  = _maciCoordinator;
        ethicalMatrix    = EthicalMatrix(_ethicalMatrix);
        harmonyAgent     = HarmonyAgent(_harmonyAgent);
        vwuEngine        = VWUEngine(_vwuEngine);

        // Zero here would make every registration revert on the call to a
        // non-existent contract, which is a confusing way to learn that the
        // verifier was forgotten. It is refused at deployment instead.
        require(_registrationVerifier != address(0), "Registration verifier required");
        registrationVerifier = IRegistrationVerifier(_registrationVerifier);

        _checkCommunity(_name, _country);
        string memory text =
            communityText(_name, _kind, _country, block.chainid, address(this));
        communityLines       = text;
        communityFingerprint = sha256(bytes(text));
        emit CommunityCreated(communityFingerprint, text);
    }

    /// @dev A line break inside the name would let it write lines of its own,
    ///      and a reader could not tell which of them the contract wrote. So no
    ///      control character is taken. Nothing else about a name is checked.
    function _checkCommunity(string memory _name, bytes2 _country) private pure {
        bytes memory name = bytes(_name);
        require(name.length != 0, "Community name required");
        for (uint256 i = 0; i < name.length; i++) {
            require(uint8(name[i]) >= 0x20 && name[i] != 0x7f, "Control character in name");
        }
        for (uint256 i = 0; i < 2; i++) {
            require(_country[i] >= "A" && _country[i] <= "Z", "Country is two capital letters");
        }
    }

    // ─────────────────────────────────────────────────────────────
    // COMPOSITION TREE WIRE
    // ─────────────────────────────────────────────────────────────

    /// @notice Emitted once, when the composition tree is wired to this core
    event CompositionTreeSet(address composition_tree);

    /// @notice Wire the composition tree. Once, and never again.
    /// @dev See the note at the compositionTree field for why this wire cannot
    ///      be a constructor argument and what keeps it from being a standing
    ///      power. The check below is the whole guarantee: the tree must name
    ///      this contract as its registrar, which a mistyped address cannot do.
    /// @param _compositionTree Address of the community's CompositionTree
    function setCompositionTree(address _compositionTree) external onlyCoordinator {
        require(address(compositionTree) == address(0), "Composition tree already set");
        require(_compositionTree != address(0), "Composition tree required");
        require(
            ICompositionTree(_compositionTree).registrar() == address(this),
            "Tree does not name this core as registrar"
        );

        compositionTree = ICompositionTree(_compositionTree);

        emit CompositionTreeSet(_compositionTree);
    }

    /// @notice Queue items were written into the composition tree
    /// @dev count is the size of this batch in queue places, entries and exits
    ///      together, committed the running total. No field names a
    ///      participant, but the call that emits this carries the leaves of the
    ///      entries in its arguments, and those are the same commitments
    ///      register() already published one by one. What this pair adds is the
    ///      shape of the queue over time. Audit lens B4.
    event RegistrationsCommitted(uint256 count, uint256 committed);

    /// @notice An exit was put in the queue
    /// @dev Carries the place in the queue and nothing else. The place is
    ///      already readable from the queue's own length. Which leaf is
    ///      leaving is readable at the same moment, from the call and not from
    ///      this event: requestExit takes the leaf in its arguments, and those
    ///      are public. A leaf is a commitment and not a person. What could
    ///      tie the two is the address the request is sent from, which is why
    ///      it can be a new one.
    event ExitQueued(uint256 queue_position);

    /// @notice A leaf was zeroed for a person who left; the count after it
    /// @dev The mirror of RegistryGrew. It publishes the new count, which the
    ///      tree's size() also gives.
    event RegistryShrank(uint256 participant_count);

    /// @notice The check of the right to leave was wired
    event ExitVerifierSet(address exit_verifier);

    /// @notice Wire the check of the right to leave. Once, and never again.
    /// @dev Until it is wired no exit can enter the queue. The verifier is the
    ///      named place for the right to leave; see IExitVerifier.
    function setExitVerifier(address _exitVerifier) external onlyCoordinator {
        require(address(exitVerifier) == address(0), "Exit verifier already set");
        require(_exitVerifier != address(0), "Exit verifier required");
        // Once and never again, so an address with no contract behind it would
        // leave a community nobody could ever leave.
        require(_exitVerifier.code.length != 0, "Exit verifier has no code");

        exitVerifier = IExitVerifier(_exitVerifier);

        emit ExitVerifierSet(_exitVerifier);
    }

    /// @notice Put an exit in the queue. The leaver does it, nobody else.
    /// @dev The leaf is one opaque number. This function looks up the person
    ///      by it as a key and hands it, with the address it was called by
    ///      and the proof, to the verifier. It does not read, split or rebuild
    ///      what the leaf was made from, and it does not read the proof.
    ///
    ///      The address goes with them because a proof of knowledge on its own
    ///      is a bearer paper. The registration proof shows the same knowledge
    ///      and lies open in the calldata of register(), so with no address in
    ///      the proof a reader of the chain could queue another person's exit.
    ///      The address is settled when the proof is made, not here. It can be
    ///      a new one, or that of somebody carrying the request for the leaver.
    ///
    ///      Asking is allowed at any time, including while a session is open:
    ///      it only queues. The leaf is zeroed when the coordinator next writes
    ///      the queue into the tree, and that cannot happen while a session is
    ///      open. The person stays in the session that is open when they ask
    ///      and is out from the next one: openSession refuses to open while an
    ///      exit is waiting, so the next session cannot begin with them in it.
    ///
    ///      Only a person already in the tree can ask. That keeps an exit from
    ///      depending on an entry that has not been written yet.
    /// @param leaf The leaf to zero, the commitment as a number
    /// @param right_proof The proof of the right to leave, for the verifier
    function requestExit(uint256 leaf, bytes calldata right_proof) external {
        require(address(exitVerifier) != address(0), "Exit right not wired");

        bytes32 commitment = bytes32(leaf);
        require(treeIndexPlusOne[commitment] != 0, "Not in the tree");
        require(!exitQueued[commitment], "Exit already requested");
        require(
            exitVerifier.verifyExit(leaf, msg.sender, right_proof),
            "Invalid exit proof"
        );

        exitQueued[commitment] = true;
        exitsWaiting++;

        queueIsExit[registeredCommitments.length] = true;
        registeredCommitments.push(commitment);

        emit ExitQueued(registeredCommitments.length - 1);
    }

    /// @notice Write the waiting queue into the composition tree, in order,
    ///         when it holds no exit
    /// @dev The call the community has always had. If the next places in the
    ///      queue include an exit, it reverts with "Exit path missing": an exit
    ///      needs the path of its leaf, and this call carries none. Use
    ///      commitQueueToTree for that.
    /// @param max_items The most queue places to write now; 0 means all that wait
    /// @return count How many places were written
    function commitRegistrationsToTree(uint256 max_items)
        external
        onlyCoordinator
        returns (uint256 count)
    {
        return _commitQueue(max_items, new uint256[20][](0));
    }

    /// @notice Write the waiting queue into the composition tree, in order,
    ///         entries and exits together
    /// @dev THE COORDINATOR DECIDES WHEN, NEVER WHO. Neither the entries nor the
    ///      exits are chosen by the caller. The places are taken from the front
    ///      of the queue in the order they were asked for. max_items bounds how
    ///      many go in at once and cannot choose which.
    ///
    ///      And the WHEN has an end for whoever leaves: the next session does
    ///      not open until their exit is written. An entry has no such end.
    ///
    ///      Why the role holds even that much. Not for authority: for the
    ///      person entering and the person leaving. The tree is written on a
    ///      cadence with whatever has accumulated, because a call per entrant
    ///      hands an observer the entry of one person standing alone, and a
    ///      call per leaver the exit of one. The reasoning is at the head of
    ///      contracts/CompositionTree.sol. If anyone could call this, a
    ///      stranger would empty the queue after every single request.
    ///
    ///      WHEN IT MAY HAPPEN. Never while a session is open, and a session
    ///      is open until it has been finalized and its participation has been
    ///      credited. Entry and exit are written in between sessions, so the
    ///      roster of a session is fixed when it opens and cannot move under
    ///      it, and the list the session is credited from is the roster it
    ///      opened with, whole. register() and requestExit() stay open at any
    ///      time. They only queue.
    ///
    ///      THE PATHS. Each exit in the batch needs the Merkle path of its
    ///      leaf, and the path depends on the tree at the moment the exit is
    ///      reached: every entry and every exit before it in the same batch
    ///      has already been written. So the caller computes each path against
    ///      the tree as it will stand at that point, and gives them in the
    ///      order the exits come in the queue. The path chooses nothing. The
    ///      tree checks it against its own root and refuses a path that does
    ///      not fit, so a wrong path costs the call, not the roster.
    ///
    ///      Ordering of the body: the head moves before the tree is called, so
    ///      a tree that re-entered this contract would find the queue already
    ///      advanced and nothing left to take twice.
    /// @param max_items The most queue places to write now; 0 means all that wait
    /// @param exit_paths The Merkle path of each exit's leaf, in queue order
    /// @return count How many places were written
    function commitQueueToTree(uint256 max_items, uint256[20][] calldata exit_paths)
        external
        onlyCoordinator
        returns (uint256 count)
    {
        return _commitQueue(max_items, exit_paths);
    }

    function _commitQueue(uint256 max_items, uint256[20][] memory exit_paths)
        internal
        returns (uint256 count)
    {
        require(address(compositionTree) != address(0), "Composition tree not set");
        require(!_sessionInProgress(), "A session is open");

        uint256 start   = committedToTree;
        uint256 pending = registeredCommitments.length - start;
        require(pending > 0, "Nothing waiting for the tree");

        count = (max_items == 0 || max_items > pending) ? pending : max_items;

        committedToTree = start + count;

        uint256 used;
        uint256 i;
        while (i < count) {
            if (queueIsExit[start + i]) {
                require(used < exit_paths.length, "Exit path missing");
                _extinguish(registeredCommitments[start + i], exit_paths[used]);
                used++;
                i++;
            } else {
                uint256 j = i;
                while (j < count && !queueIsExit[start + j]) j++;
                _enter(start + i, j - i);
                i = j;
            }
        }
        require(used == exit_paths.length, "Paths do not match the exits");

        emit RegistrationsCommitted(count, committedToTree);
    }

    /// @dev Write a run of entries into the tree and count their weight in.
    ///      The place each lands on is read from the tree before the write, so
    ///      it is the tree's own answer and nobody's claim.
    function _enter(uint256 from, uint256 n) internal {
        uint256 first = compositionTree.nextIndex();
        uint256[] memory leaves = new uint256[](n);
        uint256 added;

        for (uint256 k = 0; k < n; k++) {
            bytes32 commitment = registeredCommitments[from + k];
            leaves[k] = uint256(commitment);
            treeIndexPlusOne[commitment] = first + k + 1;
            added += participants[commitment].vwu;
        }

        rosterWeightTotal += added;

        compositionTree.insertBatch(leaves);
    }

    /// @dev The address this package knows a participant by, derived from the
    ///      commitment and from nothing else. Registration and departure both
    ///      need it, so it is written here once rather than spelled out at
    ///      each of them.
    function _addressOf(bytes32 commitment) internal pure returns (address) {
        return address(uint160(uint256(commitment)));
    }

    /// @dev Zero the leaf of a person who left and take their weight out of
    ///      the sum. The weight is erased with the leaf. The record stays, so
    ///      the same commitment cannot register again.
    ///
    ///      The engine is told in the same transaction, so that the status
    ///      distribution it publishes keeps adding up to the roster this
    ///      contract holds. It is told here rather than at the request, and
    ///      that is the whole of the timing: this function runs from the batch
    ///      that writes the composition tree, the batch refuses to run while a
    ///      session is open, and a session stays open until it has been
    ///      finalized and credited. A request to leave moves no count.
    function _extinguish(bytes32 commitment, uint256[20] memory siblings) internal {
        uint256 index  = treeIndexPlusOne[commitment] - 1;
        uint256 weight = participants[commitment].vwu;

        exited[commitment] = true;
        exitsWaiting--;
        participants[commitment].vwu = 0;

        participantCount--;
        rosterWeightTotal -= weight;

        vwuEngine.retireParticipant(_addressOf(commitment));

        compositionTree.removeLeaf(index, uint256(commitment), siblings);

        emit RegistryShrank(participantCount);
    }

    /// @dev True from the moment a session opens until it has been finalized
    ///      and credited. Finalizing alone does not end it: the credit list
    ///      must still cover the roster the session opened with, and a person
    ///      who left in between would be in that roster and could not be
    ///      credited, which would leave the session impossible to close.
    function _sessionInProgress() internal view returns (bool) {
        return sessionCounter != 0 &&
            !(sessions[sessionCounter].finalized && participationApplied[sessionCounter]);
    }

    /// @notice How many queue places are waiting to be written into the tree
    /// @dev Entries and exits together. Read against its neighbours, as every
    ///      published figure here is: getParticipantCount() less the entries
    ///      among these is the number in the tree, which the tree itself also
    ///      reports. Neither says who. A figure that stays above zero for a
    ///      long while says the tree is not being written, which is the thing a
    ///      reader should be able to see. Audit lens B4.
    function pendingTreeRegistrations() external view returns (uint256) {
        return registeredCommitments.length - committedToTree;
    }

    /// @notice The composition root a session took when it opened
    /// @dev What this is for. A membership proof for a session must verify
    ///      against the root that session snapshotted, not against whatever
    ///      the tree holds by the time the proof arrives. The registry reads
    ///      this to know which root that is. Registration and exit requests stay
    ///      open while a session runs, but they only queue: the tree is not
    ///      written until the session is finalized and credited, so the root
    ///      cannot move under a running session. The snapshot is kept all the
    ///      same, and a proof is checked against it and never against the
    ///      tree's current root.
    ///
    ///      Why a getter of its own, when getSession already returns the
    ///      field. A contract in contracts/ cannot read the Session struct
    ///      without the struct, and contracts/ and src/ do not import each
    ///      other — the note at ICompositionTree above says why. One
    ///      uint256 needs no struct. It publishes nothing getSession did not
    ///      publish already. Audit lens B4.
    ///
    ///      Zero means the session was never opened. The caller refuses that
    ///      case by name rather than verifying against zero, which no honest
    ///      proof could satisfy and which would fail with nothing saying why.
    /// @param session_id The session asked about
    /// @return The composition root in force for it
    function sessionRoot(uint256 session_id) external view returns (uint256) {
        return sessions[session_id].roster_root;
    }

    // ─────────────────────────────────────────────────────────────
    // MODIFIERS
    // ─────────────────────────────────────────────────────────────

       modifier onlyCoordinator() {
        require(msg.sender == maciCoordinator, "Only anti-collusion coordinator");
        _;
    }

    modifier sessionExists(uint256 session_id) {
        require(sessions[session_id].start_time > 0, "Session does not exist");
        _;
    }

    // ─────────────────────────────────────────────────────────────
    // COORDINATOR HANDOVER
    //
    // Two steps on purpose: the acting coordinator names a successor, and the
    // successor takes the role by its own call, which is how it shows it holds
    // the key. A one-step setter would hand the role to a mistyped address with
    // no way back, and the role cannot be recovered by anyone — not by the
    // deploying address, not by participants. Naming a different address
    // replaces an unaccepted proposal; there is no separate cancel.
    //
    // Both events name both addresses, so a handover is never silent in the
    // archive. Power stays with the role; what is removed is the silence.
    // Audit lens B8.
    // ─────────────────────────────────────────────────────────────

    /// @notice The acting coordinator named a successor. Nothing has moved yet.
    event CoordinatorHandoverProposed(
        address indexed proposed,
        uint256 session_counter
    );

    /// @notice The role passed. session_counter fixes where in the run of
    ///         sessions it happened; it is not a session id.
    event CoordinatorTransferred(
        address indexed previous,
        address indexed current,
        uint256 session_counter
    );

    /// @notice Name the address that may take over the coordinator role
    function proposeCoordinator(address proposed) external onlyCoordinator {
        require(proposed != address(0), "Zero address");
        require(proposed != maciCoordinator, "Already coordinator");

        pendingCoordinator = proposed;
        emit CoordinatorHandoverProposed(proposed, sessionCounter);
    }

    /// @notice Take over the coordinator role, called by the named address
    function acceptCoordinator() external {
        require(msg.sender == pendingCoordinator, "Not the proposed coordinator");

        address previous   = maciCoordinator;
        maciCoordinator    = msg.sender;
        pendingCoordinator = address(0);

        emit CoordinatorTransferred(previous, msg.sender, sessionCounter);
    }

    // ─────────────────────────────────────────────────────────────
    // PARTICIPANT FUNCTIONS
    // ─────────────────────────────────────────────────────────────

    /// @notice Register a new participant
    /// @dev Requires L0 NIN-code ZK-commitment + L1 ZK proof
    ///      bytes32 identity_commitment is not an address, and it is not
    ///      hidden either: it is a public argument of this call, bound to
    ///      the sender for anyone watching the network, from the moment of
    ///      registration and before any block holds it.
    ///      Consequence, and why the checks below stand in this order: the
    ///      registry is keyed by the commitment, so a check on the registry
    ///      placed first would answer "is C registered?" to anyone who
    ///      simulates this call locally — no transaction, no trace. That is
    ///      the read path closed in stage A, reachable here. Since
    ///      25 November 2026 the proof is verified before the registry is
    ///      touched, so a local simulation separates "registered" from "not
    ///      registered" only for a commitment whose preimages the caller
    ///      already knows, which is to say for its own. Do not reorder these
    ///      requires for readability: the order is the guarantee (lens B7).
    ///      Registration is a single operation across both contracts: the
    ///      participant is initialized in VWUEngine and receives the
    ///      non-burnable base score — «Varlıq özü imzadır».
    ///
    ///      Cost of one extra participant (lens B7), restated 25 November 2026.
    ///      No longer zero, and still not a person. This function reads the
    ///      proof: a caller has to know a nin_preimage, a registration_salt and
    ///      an identity_secret whose Poseidon chain equals the commitment it is
    ///      registering, and the pairing is checked on chain by
    ///      contracts/RegistrationVerifier.sol. What that removes is the free
    ///      entry under a commitment whose preimages nobody holds, and with it
    ///      the read path above.
    ///      What it does not remove, and what no version of this function
    ///      could: a caller who knows the preimages of two commitments
    ///      registers twice. The salt and the secret are generated freely on
    ///      the device, and nothing here ties either of them to a number
    ///      checked at the gateway — binding the leaf to the gateway's
    ///      confirmation is what the architecture refuses, because the party
    ///      issuing numbers would then link a person to a record. So the price
    ///      of an extra entry is now a proof, not a human: there is still no
    ///      test here for an agent to pass, and cheaper imitation of a human
    ///      does not change the price.
    ///      No ceiling on the roster is set here, and none is to be added. By
    ///      §6.4 of the preprint on communities without legal personality,
    ///      neither an upper nor a lower limit on the size of a community is
    ///      set, because a limit turns size from a reading into a norm. The
    ///      five places openSession asks for are another thing: they say when
    ///      there is a community to decide anything (§4.1), and not how large
    ///      it should be. They add nothing against the entry described above,
    ///      since a person with five secrets fills them alone. What
    ///      bounds this function is not a count but a gain: one entry per
    ///      registered secret, enforced by the check on the commitment below,
    ///      and the rule by which weight arises — everyone enters at the same
    ///      non-burnable floor score, so a hundred entries give a hundred
    ///      beginners and no influence.
    ///      What distinctness of persons actually rests on therefore lies
    ///      outside this contract and outside cryptography — the client that is
    ///      supposed to check the number at the e-government gateway. That is
    ///      one guarantee and no longer two: since 28 November 2026 no party
    ///      computes the tree root, because contracts/CompositionTree.sol
    ///      computes it on chain from the core's own queue of registrations.
    ///      The remaining guarantee is organisational, and it is to be named as
    ///      organisational everywhere Sybil-resistance is claimed for L0.
    ///      Of the three doors into the roster listed in circuits/COMPILE.md
    ///      this was the widest and is now the narrowest. The second — the
    ///      registry root — closed on 28 November 2026: the registry holds no
    ///      root of its own, it asks the session for the root that session
    ///      opened with, and updateMerkleRoot no longer exists. One door stands
    ///      open, the Phase 2 ceremony of the trusted setup, and it is now the
    ///      binding one: a single contributor can forge a membership proof for
    ///      a leaf that is not in the tree, and no root on chain tells such a
    ///      proof from an honest one. So this entry is still not to be read as
    ///      the roster being closed. See the corresponding block in
    ///      NINCommitment.circom.
    function register(
        bytes32 identity_commitment,
        bytes calldata zk_proof
    ) external override {
        // abi.encode of the three fixed-size arrays of a Groth16 proof is
        // exactly eight words. Anything else is not a proof for this circuit,
        // and saying so here is clearer than letting abi.decode revert without
        // a word.
        require(zk_proof.length == 256, "Malformed registration proof");

        (
            uint256[2]    memory pA,
            uint256[2][2] memory pB,
            uint256[2]    memory pC
        ) = abi.decode(zk_proof, (uint256[2], uint256[2][2], uint256[2]));

        // The one public signal is the commitment being registered. Passing it
        // from the argument, rather than from anything the proof carries, is
        // what makes the proof about this registration and not another.
        uint256[1] memory public_signals = [uint256(identity_commitment)];

        require(
            registrationVerifier.verifyProof(pA, pB, pC, public_signals),
            "Invalid registration proof"
        );

        require(
            participants[identity_commitment].identity_commitment == bytes32(0),
            "Already registered"
        );

        address participant_address = _addressOf(identity_commitment);

        vwuEngine.initializeParticipant(participant_address);

        uint256 base = vwuEngine.VWU_BASE();

        participants[identity_commitment] = Participant({
            identity_commitment: identity_commitment,
            vwu:                 base,
            session_count:       0,
            last_session:        0
        });

        participantCount++;

        // Into the queue, at the back, as an entry. The weight is counted into
        // the roster sum when the commitment is written into the tree, not
        // here: a person waiting in the queue is not in any session's roster.
        // Nothing removes from the queue — see the note at registeredCommitments.
        registeredCommitments.push(identity_commitment);

        emit RegistryGrew(participantCount);
    }

    // THERE IS NO FUNCTION FOR A CHOICE HERE. submitChoice was removed on
    // 26 December 2026, together with the second list of spent labels it kept.
    // It checked nothing, so any address could spend any label it had seen or
    // made up, and a person who had voted in Poll.sol could send a second
    // ballot through here. A ballot goes through Poll.publishMessage alone. One
    // door, and one list of labels, in NINNullifierRegistry.sol.

    // ─────────────────────────────────────────────────────────────
    // SESSION FUNCTIONS
    // ─────────────────────────────────────────────────────────────

    /// @notice Open a new session with the three dilemmas of the agenda
    /// @dev Behind onlyCoordinator, matching openPoll in Poll.sol. It used to
    ///      sit behind the deployment role, which put the timing of sessions —
    ///      and through timing, the agenda — in the hands of whoever deployed
    ///      the contract. Opening at L1 and opening at L2 are the same act and
    ///      cannot stand behind two different roles.
    ///
    ///      What the hashes are not tied to (audit lens B1). Nothing here shows
    ///      that these dilemmas came from the agenda the community selected.
    ///      The coordinator supplies the hashes and the contract records them,
    ///      while the selection of the three agenda items happens off-chain and
    ///      leaves no trace this contract can check. Until that link exists,
    ///      the hashes fix which texts this contract was told about, not which
    ///      texts the community chose. The other link once missing here is
    ///      made: openPoll in Poll.sol reads this session and refuses three
    ///      dilemmas that are not its own.
    ///
    ///      A hash that no text answers cannot be told from a good one here. It
    ///      is found out at the end, when finalizeSession has no text to match,
    ///      and by then the session can be neither finished nor cancelled. The
    ///      application checks the three texts before it calls this.
    function openSession(
        bytes32[SESSION_DILEMMAS] calldata dilemma_hashes,
        uint256 duration_seconds
    ) external override onlyCoordinator returns (uint256 session_id) {
        // A zero hash names no text, and Poll refuses to open on one. Accepted
        // here it would start a session that has no vote to go with it and
        // that holds back the next one until it is finalized in silence.
        for (uint256 d = 0; d < SESSION_DILEMMAS; d++) {
            require(dilemma_hashes[d] != bytes32(0), "Dilemma hash required");
        }

        // Until the tree is wired a session cannot open at all. A deployment
        // that forgets the wire therefore fails here, loudly, rather than
        // running a session whose snapshot came from nothing.
        require(address(compositionTree) != address(0), "Composition tree not set");

        // Sessions run one at a time. The next one opens only after the
        // previous one has been finalized and credited, because the credit
        // still moves the weights this function is about to snapshot. The
        // cost: a session the coordinator leaves unfinished holds back every
        // session after it, and this contract has no way to cancel one.
        require(!_sessionInProgress(), "Previous session not finished");

        // Whoever asked to leave is out from this session on, and until 27
        // December 2026 that rested on the coordinator writing the queue
        // before opening. Unwritten, an exit left its owner in the roster of
        // one session after another, counted as silent. The cost: a request
        // that arrives just before the opening holds it back until the queue
        // is written, and one person can do that once. An entry that waits
        // holds nothing back. Anybody can register, so if it did, a stranger
        // could stop the community.
        require(exitsWaiting == 0, "An exit is waiting");

        // Asked at every opening. People leave between sessions and nobody can
        // stop them, so a community may fall below the threshold. It then waits
        // here. Entries and exits are still written, the archive stays, and the
        // next session opens once the fifth place is filled. The cost: in a
        // community of five, one departure stops the sessions until somebody
        // joins. What the number says and does not say is at
        // COMMUNITY_THRESHOLD in IBeTrueCore.sol.
        require(
            compositionTree.size() >= COMMUNITY_THRESHOLD,
            "Fewer than five places"
        );

        sessionCounter++;
        session_id = sessionCounter;

        Verdict[SESSION_DILEMMAS] memory undetermined;

        sessions[session_id] = Session({
            dilemma_hashes: dilemma_hashes,
            start_time:   block.timestamp,
            end_time:     block.timestamp + duration_seconds,
            // The roster is taken here and never moves again, and it is taken
            // from the tree: the count is the tree's own size(), the weight is
            // the sum kept for the people written into it. Whoever registers
            // or asks to leave while this session is open is only queued. They
            // join or go from the next session, because the tree is not
            // written while a session is open, and a session stays open until
            // it has been finalized and credited. The
            // application says so at the moment of asking rather than leaving
            // it to be noticed: entry and exit are confirmed when the current
            // session ends. That is the admission rule of this architecture
            // made visible to the participant: the set is closed before mutual
            // observation begins. The figures a session opens with are the
            // figures the Panorama accounts for.
            //
            // What this snapshot assumes, and what holds it. roster_weight is
            // the live sum at the moment of opening, and
            // applySessionParticipation moves that same sum when it credits a
            // session. A snapshot taken before the previous session was
            // credited would stop matching the balances the engine holds, and
            // finalizeSession would then refuse the honest result. The check
            // at the top of this function rules that out: a session opens only
            // after the previous one has been finalized and credited.
            roster_count:  compositionTree.size(),
            roster_weight: rosterWeightTotal,
            // The third part of the snapshot, and the one a third party checks
            // a membership proof against. Read here and kept for ever: proofs
            // for this session verify against this value and never against the
            // tree's current root. The tree is not written while this session
            // is open, but the snapshot is kept all the same. See roster_root
            // in IBeTrueCore.sol.
            roster_root:   compositionTree.currentRoot(),
            finalized:    false,
            // Not GREEN at opening. A session that has not been judged yet
            // carries the state of having no measurement, on both sides: GREEN
            // here meant a freshly opened session already read as "integrity
            // confirmed" to anyone looking at it before finalization.
            // UNDETERMINED is the zero value, so an array nobody has written
            // to holds it for every dilemma.
            verdict_option_a: undetermined,
            verdict_option_b: undetermined
        });

        emit SessionOpened(
            session_id,
            dilemma_hashes,
            block.timestamp,
            block.timestamp + duration_seconds,
            sessions[session_id].roster_root
        );
    }

    /// @notice Finalize session after time lock (coordinator only)
    /// @dev The coordinator hands in the two sides of each dilemma and the hash
    ///      of a proof of correct counting. This function counts silence itself
    ///      and bounds the sides by the roster. It does not check the proof, so
    ///      a result built on false sides still passes.
    ///      The coordinator can also deny service by not calling it.
    ///      The result published by this call carries the weight sums per
    ///      option of each dilemma. Those are not counting queries: one participant moves a
    ///      sum by their own weight, not by one, so they are finer-grained
    ///      than anything else this contract publishes. What a run of exact
    ///      sums over known rosters yields is stated at SessionResult in
    ///      IBeTrueCore.sol, in one place rather than two.
    ///
    ///      Reveal is not simultaneous (lens B5). The result arrives in the
    ///      arguments of this call and is visible on the network before any
    ///      block holds it, so whoever watches the network knows the outcome
    ///      before it reaches the participants. The window is small and
    ///      carries no leverage inside the protocol: the session is already
    ///      closed, choices are locked, and nothing here can be changed in
    ///      response. What it does cost is the strict form of the claim —
    ///      "the result opens to everyone at one moment" is not exact, and
    ///      the Panorama is the moment of showing, not the moment of
    ///      becoming knowable.
    ///
    ///      The texts are opened here too, and for the same moment. Each is
    ///      matched with the fingerprint the session opened with, and a text
    ///      that does not match refuses the whole result. The cost was accepted
    ///      with the decision: a lost text leaves the session unfinished, and
    ///      an unfinished session holds back every one after it.
    ///
    ///      This call is the only path to a verdict. computeFinalVerdict is
    ///      onlyCoordinator on HarmonyAgent, so that contract's coordinator
    ///      has to be this one for the call below to go through — a wiring
    ///      step of its own at deployment, like the one VWUEngine already
    ///      needs. The consequence is deliberate: once wired, nobody can
    ///      record a binding verdict except by finalizing a session through
    ///      here. previewVerdict stays open for rehearsal, writes nothing
    ///      and binds nothing.
    function finalizeSession(
        uint256 session_id,
        SessionTally calldata tally,
        AgentReport[SESSION_DILEMMAS] calldata reports_a,
        AgentReport[SESSION_DILEMMAS] calldata reports_b,
        string[SESSION_DILEMMAS] calldata dilemma_texts
    ) external override onlyCoordinator sessionExists(session_id) {
        Session storage session = sessions[session_id];
        require(!session.finalized, "Already finalized");
        require(
            block.timestamp >= session.end_time,
            "Time lock not reached"
        );

        session.finalized = true;

        SessionResult storage result = sessionResults[session_id];
        result.session_id    = session_id;
        result.zk_proof_hash = tally.zk_proof_hash;

        for (uint8 d = 0; d < SESSION_DILEMMAS; d++) {
            // The question first: a result is not accepted without it.
            _publishDilemma(session_id, d, session.dilemma_hashes[d], dilemma_texts[d]);

            result.dilemmas[d] = _withSilence(
                tally.dilemmas[d],
                session.roster_count,
                session.roster_weight
            );

            // The verdict the session keeps is the chain's own, computed from
            // the cells the agent reported. What the agent concluded from those
            // same cells travels in the report and is recorded by the call
            // below through AgentConclusionRecorded, with a flag raised when
            // the two disagree. Until 29 November 2026 the submitted verdicts
            // were stored and compared with nothing, so a coordinator could
            // recompute one verdict and finalize another, and no check noticed.
            (
                EthicalMatrix.Verdict computed_a,
                EthicalMatrix.Verdict computed_b
            ) = harmonyAgent.computeFinalVerdict(
                session_id,
                d,
                _sideReport(reports_a[d]),
                _sideReport(reports_b[d])
            );

            session.verdict_option_a[d] = Verdict(uint8(computed_a));
            session.verdict_option_b[d] = Verdict(uint8(computed_b));
        }

        emit SessionFinalized(session_id, result);
    }

    /// @notice Match one text with its fingerprint and write it to the log
    function _publishDilemma(
        uint256 session_id,
        uint8   dilemma,
        bytes32 fingerprint,
        string calldata text
    ) internal {
        require(dilemmaFingerprint(text) == fingerprint, "Text does not match");
        emit DilemmaPublished(session_id, dilemma, text);
    }

    /// @notice The three rows of one dilemma: the two sides as submitted, and
    ///         silence as the roster less the two
    /// @dev Silence covers those who entered and chose neither option of this
    ///      dilemma and those who did not take part at all, so nobody can sum
    ///      it from messages. The contract holds the roster, so it is the one
    ///      to subtract, by people and by weight.
    ///
    ///      What the checks catch: two sides holding more people or more weight
    ///      than the session opened with. What they do not: a choice the
    ///      coordinator left out. Until 25 December 2026 the silent row was
    ///      submitted and the three rows were compared with the roster, and
    ///      that did not catch it either, because whoever dropped a choice
    ///      could write it into the silent row. Only a proof of the tally tells
    ///      the two apart.
    function _withSilence(
        DilemmaTally calldata sides,
        uint256 roster_count,
        uint256 roster_weight
    ) internal pure returns (DilemmaResult memory rows) {
        uint256 chose        = sides.count_option_a + sides.count_option_b;
        uint256 chose_weight = sides.total_weight_a + sides.total_weight_b;

        require(chose        <= roster_count,  "Sides exceed the roster");
        require(chose_weight <= roster_weight, "Weights exceed the roster");

        rows = DilemmaResult({
            count_option_a:      sides.count_option_a,
            total_weight_a:      sides.total_weight_a,
            count_option_b:      sides.count_option_b,
            total_weight_b:      sides.total_weight_b,
            count_silent:        roster_count  - chose,
            total_weight_silent: roster_weight - chose_weight
        });
    }

    /// @notice One side's report in the shape HarmonyAgent takes it
    /// @dev Verdict is declared twice — in EthicalMatrix.sol for the computation
    ///      and in IBeTrueCore.sol for the archive — with the same values in the
    ///      same order, which test_the_two_verdict_enums_agree asserts. This
    ///      file imports both, so the conversion belongs here and nowhere else.
    function _sideReport(AgentReport calldata report)
        internal pure returns (HarmonyAgent.SideReport memory)
    {
        return HarmonyAgent.SideReport({
            asilomar_ids:  report.asilomar_ids,
            tdsh_ids:      report.tdsh_ids,
            ematch_scores: report.ematch_scores,
            agent_verdict: EthicalMatrix.Verdict(uint8(report.agent_verdict))
        });
    }

    /// @notice Apply session contributions to participant ratings
    /// @dev Called by the protocol after finalizeSession, once per session.
    ///      The aggregated result records the collective decision; this call
    ///      credits what each person contributed to reaching it.
    ///
    ///      What this call publishes, and what it no longer does (lens B5).
    ///      Its arguments are public: visible on the network before the block,
    ///      kept in the chain's history. They carry the commitments taking
    ///      part and, against each, one signed number — the contribution
    ///      already computed. They used to carry the inputs of that
    ///      computation instead: completed steps, prompt flags, and the
    ///      support level recorded for each of the three agenda dilemmas. That
    ///      is a per-person record of how someone responded, and publishing it
    ///      gave away after the reveal exactly what L0 and L1 protect before
    ///      it — without anyone having to ask the participant for anything.
    ///      The computation now runs in the protocol; its result crosses here.
    ///      What remains visible is that a given commitment was credited, and
    ///      by how much. Closing that is the same Phase 2 item as plaintext-
    ///      free storage of the balance. See AUTHORITY_CHAIN.md §11.
    ///
    ///      Bearing on L5 (audit lens B1). The specification of the agent
    ///      layer states that agents read aggregates and never individual
    ///      records. The events of this contract keep to that; the arguments
    ///      of this call do not, since they align one commitment with one
    ///      number per person and stay in the chain's history like any call.
    ///      The statement is therefore kept at the L5-to-L4 gateway, by a
    ///      rule: it answers from events and never returns the arguments of a
    ///      call. Nothing in this file enforces that and the chain cannot
    ///      check it. It is an organisational guarantee, kept by whoever runs
    ///      the gateway. The rule is in docs/L5_MANAGED_AGENTS.md.
    function applySessionParticipation(
        uint256            session_id,
        bytes32[] calldata identity_commitments,
        int256[]  calldata deltas
    ) external onlyCoordinator sessionExists(session_id) {
        require(sessions[session_id].finalized, "Session not finalized");

        // A session is credited once. The mark set at the end of this
        // function is what ends the session for the tree, and until this line
        // nothing read it: the same roster with the same deltas could be
        // handed in a second time, and every balance in it would move again.
        // The check stands in the contract and not in the care of whoever
        // holds the coordinator role, because the holder changes across the
        // three trials and the rule does not.
        require(!participationApplied[session_id], "Already credited");

        uint256 n = identity_commitments.length;
        require(deltas.length == n, "Length mismatch");

        // Every participant fixed for this session gets a record — those who
        // chose, those who entered and stayed silent, and those who did not
        // take part at all. Silence is a recorded state, not an absence, and
        // responsibility rests on that: the one who stayed silent answers too.
        // A short list would leave some of them with no record and turn
        // silence back into missing data, which this architecture does not
        // produce anywhere.
        //
        // What this check does not reach: that the commitments in the list are
        // the ones fixed for the session rather than others of the same
        // number. That is the set-equality primitive named as not established
        // at L1 — the count is what can be checked here, and it is checked.
        //
        // The consequence for whoever calls this: a session is credited in one
        // call, whole. Splitting it into batches is not possible while this
        // check stands, and at pilot size — 50 to 100 participants — one call
        // carries it. When a community outgrows a single call, the check moves
        // to a per-session counter that closes the session once the roster is
        // covered; that is a later revision, not a reason to leave the gap
        // open now.
        require(
            n == sessions[session_id].roster_count,
            "List does not cover the roster"
        );

        for (uint256 i = 0; i < n; i++) {
            _updateParticipantVWU(identity_commitments[i], deltas[i]);
        }

        // The session is over for the tree's purposes only now, with the
        // whole roster credited. Until this line the queue cannot be written.
        participationApplied[session_id] = true;

        emit ParticipationApplied(session_id, n);
    }

    // ─────────────────────────────────────────────────────────────
    // VWU INTERNAL UPDATE
    // ─────────────────────────────────────────────────────────────

    /// @notice Update VWU for a participant after session finalization
    /// @dev Called internally after coordinator result is published
    ///      The full VWU formula (including non-linear factor) is protected
    ///      in the BeTrueCore master document (OpenTimestamps SHA-256)
    function _updateParticipantVWU(
        bytes32 identity_commitment,
        int256  session_delta
    ) internal {
        // The roster handed to applySessionParticipation is not proved to
        // this contract, so an unregistered commitment must not be credited
        // here. Without this check the mapping creates a record whose
        // identity_commitment field stays zero, which register() then reads
        // as "not registered" — so the entry collects a balance, and a later
        // register() call on the same commitment overwrites it and resets
        // session_count. Crediting someone nobody chose would cost one
        // coordinator call (lens B7).
        require(
            participants[identity_commitment].identity_commitment != bytes32(0),
            "Participant not registered"
        );

        // Someone who left is not in any roster and has no weight left to
        // move. Crediting them would push the roster sum away from the tree.
        require(!exited[identity_commitment], "Participant has left");

        // Hand the computed contribution to VWUEngine, which bounds it and
        // keeps the balance. The formula itself is not here and not there:
        // it runs in the protocol, before this call — see the note on
        // applySessionParticipation above.
        VWUEngine.SessionResult memory sr = VWUEngine.SessionResult({
            participant:       address(uint160(uint256(identity_commitment))),
            delta:             session_delta,
            session_timestamp: block.timestamp
        });

        int256 delta = vwuEngine.updateVWU(sr);

        // Update local participant record.
        // VWUEngine reports the delta of the session it was given; accumulated
        // balances are readable by their owner only.
        //
        // The cast below is explicit and therefore unchecked even under
        // 0.8.x: uint256(negative) wraps instead of reverting, so a delta
        // larger than the balance would produce a figure on the order of
        // 2^256 rather than a floor. The non-burnable floor is VWUEngine's
        // to enforce and its value does not belong here; this contract
        // checks only that the result did not go below zero, which reveals
        // no threshold.
        uint256 current = participants[identity_commitment].vwu;
        int256  signed_new = int256(current) + delta;
        require(signed_new >= 0, "VWU below zero");
        uint256 new_vwu = uint256(signed_new);

        // Keep the roster weight in step. The figure added is the engine's
        // own applied delta, already bounded by the non-burnable floor and the
        // cap, so this sum never diverges from the balances the engine holds.
        if (delta >= 0) {
            rosterWeightTotal += uint256(delta);
        } else {
            rosterWeightTotal -= uint256(-delta);
        }

        participants[identity_commitment].vwu = new_vwu;
        participants[identity_commitment].session_count++;
        participants[identity_commitment].last_session = block.timestamp;
    }

    // ─────────────────────────────────────────────────────────────
    // VIEW FUNCTIONS

    function getParticipantCount() external view override returns (uint256) {
        return participantCount;
    }

    /// @notice The five lines the community's fingerprint is taken from
    function getCommunityText() external view returns (string memory) {
        return communityLines;
    }

    /// @notice Get a session by id
    function getSession(
        uint256 session_id
    ) external view override returns (Session memory) {
        return sessions[session_id];
    }

    /// @dev A second channel to the data of SessionFinalized, live rather than
    ///      historical: a reader who keeps no logs still obtains the weight
    ///      sums of every finalized session by iterating session ids, and
    ///      getSessionCount below gives the range to iterate.
    function getSessionResult(
        uint256 session_id
    ) external view override returns (SessionResult memory) {
        require(sessions[session_id].finalized, "Session not finalized");
        return sessionResults[session_id];
    }

    function isSessionActive(
        uint256 session_id
    ) public view override returns (bool) {
        Session memory s = sessions[session_id];
        return (
            s.start_time > 0 &&
            !s.finalized &&
            block.timestamp >= s.start_time &&
            block.timestamp < s.end_time
        );
    }

    function getSessionCount() external view returns (uint256) {
        return sessionCounter;
    }
}
