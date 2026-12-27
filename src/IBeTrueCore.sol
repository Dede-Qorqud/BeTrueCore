// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

// How many dilemmas one ordinary session carries: always three, the TOP-3
// agenda the community selected in the session before. One session holds all
// three over one roster, one snapshot and one credit. Declared here once and
// imported by every file that sizes an array with it. VWUEngine.sol publishes
// the same number as AGENDA_TOPICS, and a test holds the two together.
//
// It is the number of an ordinary session and not a limit of the protocol. The
// Research screen (WHITEPAPER.md 5.4) carries as many dilemmas as were posted,
// each with a Panorama of its own, and nothing in this package implements it.
// It would need a session of its own.
//
// A dilemma is named inside a session by its position, 0, 1 or 2, in the order
// the hashes were handed to openSession. Every event that speaks of one dilemma
// carries that position.
uint256 constant SESSION_DILEMMAS = 3;

/// @notice The fingerprint of one dilemma: SHA-256 over the bytes of its text
/// @dev This is the only place that says how a dilemma is hashed. Everything
///      else in the package calls this function or points here.
///
///      What the text is. One file per dilemma, four lines:
///        1. the question
///        2. Option A
///        3. Option B
///        4. a random line, 64 hexadecimal characters drawn afresh for each
///           dilemma of each session
///      in the language the participants read it in. A translation is another
///      text and has another fingerprint. The bytes are UTF-8 in the composed
///      form (NFC), with no byte order mark. A single line feed stands between
///      two lines and none stands after the last. No line holds a line break of
///      its own.
///
///      Why SHA-256 and not the chain's own keccak256. Whoever holds the
///      published text checks it with a tool that is already on most machines
///      (sha256sum, openssl, certutil) and needs no code of this project.
///
///      Why the random line. The fingerprint is public from the moment the
///      session opens and the text is not public until the result is. Without
///      the line a stranger who guessed the wording could confirm the guess
///      against the chain while the session runs. It does not stop a
///      participant from showing the text to someone: they see the whole of it,
///      the random line included.
///
///      Why the form is not checked on chain. finalizeSession could refuse a
///      text of three lines or of five, but by then the fingerprint is fixed
///      and the text cannot be put right, so the refusal would hold back that
///      session and every one after it. The form belongs to the application,
///      and it has to be checked there before openSession is called. The chain
///      checks the one thing that has to hold: that these are the bytes the
///      session was opened with.
function dilemmaFingerprint(string memory text) pure returns (bytes32) {
    return sha256(bytes(text));
}

// How many places the composition tree must hold before a session opens. One
// number for every community: it is not an argument, and nobody sets it.
//
// What it is for. A community founded by one person would rest on that person's
// will. Below five places there is a name and a tree and nothing to decide
// with. It is asked at every opening and not only at the first, so a community
// that falls below five waits, with its archive whole, until somebody joins.
//
// What it is not. It is not a threshold of participation: a session of five
// places in which nobody chose is a valid session. It is not a limit on size
// either. And five places do not prove five people: one person with five
// secrets fills them alone. The application checks the number at the gateway,
// and that guarantee is organisational.
uint256 constant COMMUNITY_THRESHOLD = 5;

/// @notice What a community is declared to be when it is created
/// @dev The application keeps a person to one community of each kind. The chain
///      cannot, because it holds no list of who is where.
enum CommunityKind {
    PUBLIC,
    PROFESSIONAL
}

/// @notice The text a community's fingerprint is taken from
/// @dev Five lines:
///        1. the name, in the composed form (NFC) of UTF-8
///        2. public, or professional
///        3. the country, two capital letters
///        4. the chain id, in decimal
///        5. the address of the core, 0x and forty lowercase hexadecimal digits
///      A single line feed stands between two lines and none stands after the
///      last. The fingerprint is SHA-256 over those bytes, so a stranger writes
///      the five lines to a file and checks it with sha256sum.
///
///      Why the address. A name is a label and many communities may carry the
///      same one. Whoever copies the other lines still stands at an address of
///      their own. A random line, as a dilemma has, could be copied with the
///      rest: here nothing is hidden, and the text is public from the start.
///
///      What the fingerprint says is which community this is. It does not say
///      that the community is honest.
function communityText(
    string memory name,
    CommunityKind kind,
    bytes2 country,
    uint256 chain_id,
    address core
) pure returns (string memory) {
    return string.concat(
        name,
        kind == CommunityKind.PUBLIC ? "\npublic\n" : "\nprofessional\n",
        string(abi.encodePacked(country)),
        "\n",
        _decimal(chain_id),
        "\n",
        _lowerHex(core)
    );
}

function _decimal(uint256 value) pure returns (string memory) {
    if (value == 0) return "0";
    uint256 digits;
    for (uint256 v = value; v != 0; v /= 10) digits++;
    bytes memory out = new bytes(digits);
    for (; value != 0; value /= 10) out[--digits] = bytes1(uint8(48 + value % 10));
    return string(out);
}

function _lowerHex(address a) pure returns (string memory) {
    bytes16 digits = "0123456789abcdef";
    bytes memory out = new bytes(42);
    out[0] = "0";
    out[1] = "x";
    uint160 v = uint160(a);
    for (uint256 i = 42; i > 2; v >>= 4) out[--i] = digits[v & 0xf];
    return string(out);
}

/// @title IBeTrueCore
/// @notice Core interface for BeTrueCore — cryptographic infrastructure for
///         sovereign collective decision-making
/// @dev Part of BeTrueCore Developer Package v0.3
/// @author Farman Guliyev (Safarnur) — github.com/Dede-Qorqud/BeTrueCore
///
/// Constitutional principle: AI is the notary. The human is the author.
/// Paradigm: secret citizen — transparent decision
///
/// Data protection note. Two of the values this package takes are pseudonyms in the
/// legal sense, not an absence of identifiers: the identity commitment passed
/// to register, and the session-bound nullifier, which is not passed to this
/// contract at all but to Poll.sol, at entry and with every ballot. Each
/// travels in calldata and stays in the chain's history, and a pseudonym that
/// distinguishes one participant within a context is an identifier under EU
/// data protection law. Nothing declared here carries a name, an address or a
/// demographic attribute. A third value belongs beside the two named above,
/// found by the lens B4 audit: the per-commitment contribution published by
/// applySessionParticipation. It is an attribute attached to a pseudonym, and
/// its series gives the weight of each participant at every point in time —
/// see the note at SessionResult below. The full position — what the
/// architecture claims and what it does not — is in docs/AUTHORITY_CHAIN.md,
/// §11.

interface IBeTrueCore {

    // ─────────────────────────────────────────────────────────────
    // ENUMS
    // ─────────────────────────────────────────────────────────────

    // The six status levels are declared in VWUEngine.sol and nowhere else.
    // They stood here as well until 22 December 2026, for a struct field that
    // nothing read — see the note over struct Participant below. What they mean
    // is unchanged, and it is stated at their declaration: a level reflects
    // accumulated activity and the utility of judgement, never the ethical
    // quality of a decision, which belongs to the 736-point map and the Harmony
    // Agent verdict.

    /// @notice Binary choice for each dilemma (time-locked until session close)
    /// @dev SILENT replaces the former NONE, which meant "has not chosen yet"
    ///      and so published "no data" — a value this architecture does not
    ///      produce anywhere. Silence is a choice and a sovereign signal: the
    ///      participant who answers nothing has answered. It is not an
    ///      abstention and not a third option — the dilemma stays binary, and
    ///      there is no third button in the application.
    ///      SILENT stands first, so that an unset field reads as silence
    ///      rather than as a missing value. That is correct rather than
    ///      convenient: before the first choice, and for anyone who never
    ///      makes one, silence is the true state.
    ///      Weight is attached to it like any other state. A participant of
    ///      high standing may stay silent, and the weight that stayed silent
    ///      is what the Panorama publishes beside the count: a measure of how
    ///      much the dilemma mattered to the community, not of the people who
    ///      withheld. That weight is added to neither side and carries no
    ///      colour, ever.
    ///      Not referenced by any struct or function in this interface, nor by
    ///      any contract of the package: a choice travels encrypted, as bytes,
    ///      and the three-way split is published as counts and sums in
    ///      SessionResult. The enum is kept as the vocabulary those counts
    ///      refer to, and because the off-chain tally works in these terms.
    ///      One caution about that correspondence. The silent row of
    ///      SessionResult is wider than this value: SILENT is the state of a
    ///      participant who entered and chose neither option, while
    ///      count_silent also covers everyone in the roster who did not enter
    ///      at all, and they made no choice of any kind. The row is the roster
    ///      less the two sides — never a count of SILENT values.
    enum Choice {
        SILENT,     // recorded silence — the voice of silence, never "no data"
        OPTION_A,   // first option
        OPTION_B    // second option
    }

    /// @notice Traffic light verdict from Harmony Agent, plus the state of
    ///         having no measurement
    /// @dev UNDETERMINED stands first on purpose. An unset enum field is the
    ///      zero value, so before this change a session carried RED until a
    ///      verdict was computed for it, and an absent measurement was
    ///      indistinguishable from a breached one.
    ///      Why the state exists: a verdict rests on what the Harmony Agent
    ///      could read. Where nothing was measurable — no choice was made at
    ///      all, or every entry of the report was refused — the answer is not
    ///      GREEN. Returning GREEN published "no violations found" where the
    ///      truth was "nothing could be read".
    ///      Declared identically in EthicalMatrix.sol. The two must carry the
    ///      same values in the same order: a session's verdict crosses from
    ///      there into the permanent archive through this interface.
    ///      One dilemma carries two verdicts, not one, and a session carries
    ///      three dilemmas — see Session below.
    enum Verdict {
        UNDETERMINED, // nothing was measurable · not a judgement
        RED,          // Ematch < 0.4 · integrity threshold breached
        YELLOW,       // Ematch 0.4–0.7 · partial degradation
        GREEN         // Ematch >= 0.7 · integrity confirmed
    }

    // ─────────────────────────────────────────────────────────────
    // STRUCTS
    // ─────────────────────────────────────────────────────────────

    /// @notice Participant record
    /// @dev Keyed by a bytes32 commitment rather than an address. That keeps the
    ///      record free of a wallet identifier; it does not make the record
    ///      anonymous. Four attributes held against one person form a record in
    ///      the legal sense, and the more attributes a record carries, the more
    ///      effective re-identification becomes against it. Whether this
    ///      contract should hold the rating at all — it is held primarily in
    ///      VWUEngine — remains an open design question.
    ///      The lens B4 review adds a second ground to that question: with the
    ///      personal getters removed from VWUEngine and getParticipant removed
    ///      from here, nothing outside the contract reads this mirror, and
    ///      inside it two of the four fields are read while two are not.
    ///      identity_commitment is the registration check, read in register and
    ///      again in _updateParticipantVWU; vwu is read to compute the new
    ///      balance. session_count and last_session are written on every
    ///      applied session and read by nothing, here or anywhere else in the
    ///      package — two attributes per person held at a storage cost that
    ///      buys nothing today.
    ///      A fifth, status, stood here until 22 December 2026. It was written
    ///      from a second copy of the status table that this package held in
    ///      BeTrueCoreCore.sol, and read by nothing at all, so the field and
    ///      the copy behind it were removed together. The levels themselves are
    ///      unchanged: they are declared in VWUEngine.sol, which publishes how
    ///      many participants stand at each.
    struct Participant {
        bytes32 identity_commitment;  // ZK-commitment to verified state identity (NIN-code)
        uint256 vwu;                  // Vote Weight Unit (scaled ×100)
        uint256 session_count;        // Total sessions participated
        uint256 last_session;         // Timestamp of last session
    }

    /// @notice Session record — the three dilemmas, the time window, the one
    ///         roster fixed for all of them, and the verdicts
    /// @dev Three dilemmas over one roster. The position in each array below is
    ///      the position of the dilemma, and it is the same in all of them and
    ///      in SessionResult.
    ///
    ///      Two verdicts per dilemma, one per option, because the traffic light is applied
    ///      to each side of the dilemma separately — Option A and Option B
    ///      alike. Equal application means one measure — the same 736-point map
    ///      and the same thresholds — not one colour. On the Panorama the sides
    ///      are read as majority and minority, and that is where those words
    ///      belong: a numerical majority is not thereby right, and a small
    ///      minority is not thereby wrong.
    ///      They are keyed by option, never by majority and minority. Nothing
    ///      in this package tells a contract which side was larger, and that is
    ///      deliberate: a verdict computed without knowing the sizes cannot be
    ///      softened for the larger side. Which option held the majority
    ///      follows from the counts in SessionResult, where the Panorama reads
    ///      it. Silence receives no verdict at all.
    ///
    ///      The roster is fixed when the session opens and does not move
    ///      afterwards. Both figures below are written by openSession and never
    ///      again. They are what makes the Panorama checkable: silence covers
    ///      those who entered and chose neither option and those who did not
    ///      take part at all, so the silent row is the roster less the two
    ///      sides, and without a fixed roster it could not be computed — nor
    ///      could a reader verify that the three rows account for everyone.
    ///      It is one roster for all three dilemmas: the head of the Panorama
    ///      is a single line, and only the rows beneath it are per dilemma.
    ///
    ///      Whoever registers while a session is open is registered, and joins
    ///      from the next session: this one closed its roster before they
    ///      arrived. Whoever asks to leave while a session is open leaves from
    ///      the next session too and stays a participant of this one. The
    ///      application says so at the moment of either, rather than leaving it
    ///      to be noticed, and both are confirmed when the current session
    ///      ends. That is the rule of this
    ///      architecture made visible to the participant: the set is closed
    ///      before mutual observation begins, which is the part of completeness
    ///      this protocol can hold.
    ///
    ///      Those two figures publish nothing new. The number of registered
    ///      participants is already emitted on every registration, and the
    ///      weight of the roster follows from the three sums of any one dilemma
    ///      of a session's result. What they add is a fixed point to check those against.
    ///
    ///      roster_root is the third part of the snapshot, and the one a third
    ///      party checks a membership proof against. It is the root of the
    ///      community's composition tree as it stood the minute this session
    ///      opened, and it is kept for ever: a past Panorama goes on bearing
    ///      witness to the composition of its own session, not to the one that
    ///      stands today. Proofs for a session verify against the root kept
    ///      here and never against the tree's current root. Registration and
    ///      exit requests stay open while a session runs, but they only queue:
    ///      the tree is not written until the session has been finalized and
    ///      credited, so the root cannot move under one. It publishes
    ///      nothing a reader could not already fetch: the same root is public
    ///      in CompositionTree.sol at that moment. What it adds is which root
    ///      belonged to which session, so that a later root cannot be presented
    ///      as the one a past session was decided on.
    struct Session {
        bytes32[SESSION_DILEMMAS] dilemma_hashes; // dilemmaFingerprint of each text, at the head of this file
        uint256 start_time;           // Session open timestamp
        uint256 end_time;             // Time lock — after this, choices are final
        uint256 roster_count;         // Participants registered when the session opened
        uint256 roster_weight;        // Σ VWU of that roster, at that moment
        uint256 roster_root;          // Root of the composition tree at that moment — kept for ever
        bool    finalized;            // Whether anti-collusion coordinator has published the result
        Verdict[SESSION_DILEMMAS] verdict_option_a; // Option A of each dilemma as the map reads it — computed by the chain
        Verdict[SESSION_DILEMMAS] verdict_option_b; // Option B of each dilemma as the map reads it — computed by the chain
    }

    /// @notice What the coordinator submits for one dilemma: the two sides and
    ///         nothing else
    /// @dev Silence has no field here, and that is the point of the struct. The
    ///      contract holds the roster, so the silent row is its own
    ///      subtraction and not a figure anyone hands in.
    struct DilemmaTally {
        uint256 count_option_a;       // participants choosing OPTION_A
        uint256 total_weight_a;       // Σ VWU of participants choosing OPTION_A
        uint256 count_option_b;       // participants choosing OPTION_B
        uint256 total_weight_b;       // Σ VWU of participants choosing OPTION_B
    }

    /// @notice What the coordinator submits for a session: three tallies and
    ///         one proof hash
    /// @dev One hash, because it is one vote. A participant sends one ballot
    ///      carrying an answer to all three dilemmas (see Message in
    ///      IBeTrueCoreAntiCollusion.sol), so there is one set of messages to
    ///      process and one tally to prove.
    struct SessionTally {
        DilemmaTally[SESSION_DILEMMAS] dilemmas;
        bytes32 zk_proof_hash;        // Hash of ZK correctness proof from coordinator
    }

    /// @notice One dilemma of the Panorama, as numbers: three rows, six figures
    /// @dev The two sides are the coordinator's figures. The silent row is
    ///      computed by BeTrueCoreCore.finalizeSession, by people and by weight:
    ///      silence = roster less (Option A + Option B). It is computed for
    ///      each dilemma on its own, since the same person may choose on one
    ///      and stay silent on another. What the figures disclose is stated at
    ///      SessionResult below.
    struct DilemmaResult {
        uint256 count_option_a;       // participants choosing OPTION_A
        uint256 total_weight_a;       // Σ VWU of participants choosing OPTION_A
        uint256 count_option_b;       // participants choosing OPTION_B
        uint256 total_weight_b;       // Σ VWU of participants choosing OPTION_B
        uint256 count_silent;         // roster less the two sides, in people
        uint256 total_weight_silent;  // roster less the two sides, in weight
    }

    /// @notice Session result after coordinator finalization — the Panorama,
    ///         as numbers
    /// @dev What the six figures of a dilemma disclose, stated in full here
    ///      because this is where a session's figures are gathered. Audit
    ///      lenses B4 and B8.
    ///
    ///      What they are for. The Panorama carries the roster total at its
    ///      head — all participants, as a count and as a sum of weight, one
    ///      line for all three dilemmas — and, for each dilemma,
    ///      three rows below it: Option A, Option B, silence. Each of the three
    ///      carries a count and, beside it, a sum of weight. The head is not
    ///      stored: the roster is the three counts added together and the
    ///      weight of the roster is the three sums added together, and a figure
    ///      that can be derived is not kept twice.
    ///
    ///      What counts as silence, and why it is wider than it looks. Silence
    ///      covers two kinds of participant at once: those who entered the
    ///      session and chose neither option of this dilemma, and those who did not take part
    ///      in this session at all. Both are in the fixed roster, so both are
    ///      in this row — which is why count_silent cannot be summed from the
    ///      messages submitted. It is the roster less the two sides, and the
    ///      contract computes it from the roster it fixed when the session
    ///      opened.
    ///
    ///      Silence carries weight like any other state — a participant of
    ///      high standing may stay silent — and that weight is added to neither
    ///      side and carries no verdict, ever. It measures the dilemma rather
    ///      than the people: how much of the community's weight the question
    ///      failed to move.
    ///
    ///      The sums are the sharper of the two kinds. One participant moves a
    ///      count by one; they move a sum by their own weight. A sum is
    ///      therefore finer-grained than anything else the architecture
    ///      publishes, and its sensitivity is the largest weight one
    ///      participant can hold.
    ///
    ///      Individual weights are not secret from the chain. Every participant
    ///      starts at the non-burnable base, and every later change is published
    ///      against their commitment by applySessionParticipation, one signed
    ///      number at a time. A reader who follows that call holds the current
    ///      weight of every commitment, and the roster of each session besides.
    ///      Nothing has to be collected from anyone's device: the figures are
    ///      in the arguments of ordinary calls, readable by anyone, and what is
    ///      published is the change per person, so no subtraction is needed.
    ///
    ///      Given the roster, the individual weights and these sums, the
    ///      three-way split of a session — who stood with Option A, who with
    ///      Option B, who stayed silent — is a subset-sum question over known
    ///      numbers. The counts added in this revision narrow it: a reader now
    ///      knows not only how much weight each side carried but out of how
    ///      many people it was composed, and candidate assignments that match a
    ///      sum but not a count fall away. In a large community the question
    ///      need not resolve uniquely; in a small one it usually does, and
    ///      across a run of sessions the consistent assignment narrows to one.
    ///      Three dilemmas in one session sharpen this and it is named rather
    ///      than left to be noticed: one roster with one set of weights is now
    ///      cut three ways three times, so a session gives three such questions
    ///      over the same numbers where it gave one. What the figures still do
    ///      not say is that a row of one dilemma and a row of another are the
    ///      same people. No figure joins two dilemmas.
    ///      What the chain never supplies is whose commitment is whose: there
    ///      is no name anywhere in it, and no list of communities or of people.
    ///      Where participants already know one another, that link comes from
    ///      outside the protocol — which is why the exposure is slight while a
    ///      session is held among acquaintances and becomes the live question
    ///      once the roster grows beyond them.
    ///
    ///      What that costs is the confidentiality of the choice itself — the
    ///      property the time lock, the key rotation and the encrypted ballot
    ///      are built to hold. It is not broken cryptographically. It is
    ///      recomputed from figures published in the open, each harmless alone.
    ///      Dwork and Roth, The Algorithmic Foundations of Differential Privacy,
    ///      2014, definition 8.1 and theorem 8.1: a mechanism that answers
    ///      exactly, with no error, permits reconstruction of the underlying
    ///      records.
    ///
    ///      Editing this struct fixes none of it, and the figures are not
    ///      removable: they are what the Panorama shows and what lets a third
    ///      party recompute the result. What closes the gap is a proof of the
    ///      tally that does not publish the figures it is computed over — the
    ///      same class of missing primitive as the one named at L1, carried as
    ///      an open item rather than answered here. See
    ///      docs/AUTHORITY_CHAIN.md §11.
    struct SessionResult {
        uint256 session_id;
        DilemmaResult[SESSION_DILEMMAS] dilemmas; // in the order the session opened with
        bytes32 zk_proof_hash;        // Hash of ZK correctness proof from coordinator
    }

    /// @notice What the Harmony Agent read on one side of a dilemma: the cells
    ///         of the 736-point map the outcome touched, the score read in
    ///         each, and the conclusion the agent drew from them
    /// @dev Why the conclusion travels here at all, when the chain computes its
    ///      own. The agent reads a dilemma, which a contract cannot do, and
    ///      says which cells it touches and with what score. The map holds the
    ///      rule from cells to colour, and that rule is arithmetic. Since
    ///      29 November 2026 the verdict a session carries is the chain's own
    ///      application of that rule to these cells; the conclusion below is
    ///      recorded beside it through AgentConclusionRecorded, with a flag
    ///      raised when the two disagree. It is testimony, and it decides
    ///      nothing.
    ///
    ///      What this does not close. The chain checks that the rule was
    ///      applied to the cells it was given, not that those cells are the
    ///      right ones: an agent can still steer a result by naming different
    ///      cells. The cells are testimony for the same reason the conclusion
    ///      is, and that is recorded in docs/MAPPING_MODEL.md rather than
    ///      answered here.
    ///
    ///      Mirrors HarmonyAgent.SideReport, which carries the same four
    ///      fields against the Verdict declared in EthicalMatrix.sol. This
    ///      interface depends on neither contract, so BeTrueCoreCore.sol
    ///      converts between the two — it is the one file that imports both.
    struct AgentReport {
        uint8[] asilomar_ids;    // 1-23, the Asilomar axis of the map
        uint8[] tdsh_ids;        // 1-32, the TDSH axis
        uint8[] ematch_scores;   // 0-100, one per cell
        Verdict agent_verdict;   // the agent's conclusion — testimony, not the result
    }

    // ─────────────────────────────────────────────────────────────
    // EVENTS
    // ─────────────────────────────────────────────────────────────

    // Participant-level events removed: a log entry naming a participant turns
    // the chain into a searchable record of who took part and when.
    // Aggregate events are declared in BeTrueCoreCore.sol.
    

    // EthicalVerdictIssued removed: nothing emitted it. HarmonyAgent.sol
    // publishes the same pair — session id and verdict, with the aggregate
    // score beside them — through VerdictComputed. The lens B4 note that stood
    // here has moved there with the figure it describes.

    // ─────────────────────────────────────────────────────────────
    // PARTICIPANT FUNCTIONS
    // ─────────────────────────────────────────────────────────────

    /// @notice Register a new participant (requires L0 NIN-code ZK-commitment + L1 ZK proof)
    /// @param identity_commitment ZK commitment to verified state identity (NIN-code)
    /// @param zk_proof ZK-SNARK proof of valid registration
    function register(
        bytes32 identity_commitment,
        bytes calldata zk_proof
    ) external;

    // ─────────────────────────────────────────────────────────────
    // SESSION FUNCTIONS
    // ─────────────────────────────────────────────────────────────

    /// @notice Open a new session with the three dilemmas of the agenda
    /// @dev Each hash is required: a zero stands for no text at all, and Poll
    ///      refuses it as well. Fixes the roster for this session: the number of registered
    ///      participants and the sum of their weight are written into the
    ///      Session record here and never again. Registrations that arrive
    ///      while the session is open take effect from the next one.
    ///      Refused while the tree holds fewer than COMMUNITY_THRESHOLD places,
    ///      and while anyone who asked to leave is not yet out of the tree.
    ///      Keep the texts. finalizeSession asks for them, and a session whose
    ///      text is lost can never be finished.
    /// @param dilemma_hashes dilemmaFingerprint of each text, in agenda order
    /// @param duration_seconds Session duration before time lock
    function openSession(
        bytes32[SESSION_DILEMMAS] calldata dilemma_hashes,
        uint256 duration_seconds
    ) external returns (uint256 session_id);

    /// @notice Finalize a session after time lock (coordinator only)
    /// @dev The coordinator submits the two sides of each dilemma. The contract
    ///      computes the silent row itself, by people and by weight, from the
    ///      roster fixed at open, and refuses a dilemma whose two sides hold
    ///      more than that roster. The three rows therefore account for the
    ///      roster by construction. The check is arithmetic and proves nothing
    ///      about who stood where. In particular a choice the coordinator
    ///      leaves out does not disappear: it turns up as silence, and only a
    ///      proof of the tally would show that it was a choice.
    ///
    ///      Where the verdict comes from, since 29 November 2026. The two
    ///      reports of each dilemma carry the cells of the 736-point map the
    ///      agent read on each side. Finalization hands them to HarmonyAgent, which applies
    ///      the map's rule to them, and the verdicts it returns are the ones
    ///      the session keeps. A verdict is therefore no longer submitted:
    ///      the tally carries no field for one, and the agent's own
    ///      conclusion travels inside the report, where it is recorded as
    ///      testimony beside the computed verdict rather than taken for it.
    ///      Until this revision the submitted verdicts were stored and
    ///      compared with nothing, so a coordinator could recompute one
    ///      verdict and finalize another with no check noticing.
    ///
    ///      The texts of the dilemmas come with the result and are published by
    ///      this call, one DilemmaPublished event each. A text whose fingerprint
    ///      is not the one the session opened with is refused, and the result
    ///      with it, so no result stands without the question it answers.
    /// @param session_id Session to finalize
    /// @param tally The two sides of each dilemma, with one proof hash
    /// @param reports_a What the agent read on Option A of each dilemma
    /// @param reports_b What the agent read on Option B of each dilemma
    /// @param dilemma_texts The three texts, byte for byte as they were hashed
    function finalizeSession(
        uint256 session_id,
        SessionTally calldata tally,
        AgentReport[SESSION_DILEMMAS] calldata reports_a,
        AgentReport[SESSION_DILEMMAS] calldata reports_b,
        string[SESSION_DILEMMAS] calldata dilemma_texts
    ) external;

    // ─────────────────────────────────────────────────────────────
    // VIEW FUNCTIONS
    // ─────────────────────────────────────────────────────────────

    /// @notice Number of registered participants — aggregate only
    /// @dev No per-participant read exists on this contract. A caller cannot
    ///      prove ownership of a commitment on-chain without a ZK proof, so a
    ///      gated personal getter is not possible here. Nor do personal reads
    ///      live in VWUEngine any longer: its caller-keyed getters were removed
    ///      by the lens B4 revision, because the record they served is keyed by
    ///      an address derived from the commitment, to which no one holds a key.
    ///      A participant sees their own colours and points in the application.
    ///      On-chain personal reading returns in Phase 2, served by a proof of
    ///      ownership rather than by a caller address.
    function getParticipantCount() external view returns (uint256);

    /// @notice Get session data
    function getSession(
        uint256 session_id
    ) external view returns (Session memory);

    /// @notice Get session result (after finalization)
    function getSessionResult(
        uint256 session_id
    ) external view returns (SessionResult memory);

    /// @notice Check if a session is within its time window
    function isSessionActive(
        uint256 session_id
    ) external view returns (bool);
}
