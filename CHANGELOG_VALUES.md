# Changelog of public values

What a new public field, event or getter discloses beside what this repository
already publishes. The rule that requires this file is in CLAUDE.md, section 3.

Values added before the audit by lenses and during it are recorded in the lens
journal, which is internal and is not kept in this repository. This file begins
on 13 December 2026 and runs forward. It is not a backfill, and the absence of
an older value from it says nothing about that value.

Each entry gives the date the value was added, where it lives, what it
publishes, and what that adds beside what is already published. Read a figure
against its neighbours, never alone.

Two headings in this file carry a task number, F9 and F7. Those are internal
labels for the pass of work a value came out of, and they tell a reader of this
repository nothing. Later headings carry the date and the subject alone.

## 27 December 2026, the creation of a community

### event CommunityCreated(bytes32 fingerprint, string text)

In `src/BeTrueCoreCore.sol`, emitted once by the constructor. The text is five
lines: the community's name, whether it is public or professional, the country,
the chain id and the address of the core. The fingerprint is SHA-256 over it.

It names a community and no participant. The chain id and the address were public
already. New are the name, the kind and the country, and the three narrow who the
members may be: a professional community of one trade in a small country is a
short list of people to somebody who knows them. Read beside the size of the
community, it narrows further. Accepted by design, because a person has to see
which community they are joining. The name can't be taken back, so the application
warns whoever creates a community not to put a person's name in it.

### bytes32 public immutable communityFingerprint, function getCommunityText()

In `src/BeTrueCoreCore.sol`. The same two values, for a reader who keeps no logs.
They add nothing beside the event.

### The refusal "Fewer than five places"

In `openSession`. It says that the tree holds fewer than five, which `size()` in
`contracts/CompositionTree.sol` already says exactly.

## 26 December 2026, whose ballot it is

### uint256 seat_seal, in event MessagePublished

In `src/IBeTrueCoreAntiCollusion.sol`, and in the arguments of `publishMessage`.
A hash of the leaf the ballot belongs to, the session and a random value.

The leaves are public, so everything rests on the random value. Drawn at full
width and anew for each ballot, it leaves nothing to compare. Guessable, it
names the leaf, and used twice it shows two ballots to be of one person. No
contract checks how it was drawn, so this is an obligation of the application.
Whoever drew the value can open the seal and show that a ballot is theirs. They
could show that already, by their address. It does not show what the ballot
holds or whether it counts.

### bytes32 nullifier, in every ballot

In the arguments of `publishMessage`. Published at entry already, and named again
with each ballot. The event leaves it out on purpose.

What it adds is that the ballots of one label are tied together in the calls.
Until now the sending address tied them, and from the same address it still
does. What is new is that sending from another address no longer unties them.
Read beside `ParticipantJoined`, it gives whoever knows a person's label the
number of that person's ballots and their times. It ties nothing across
sessions.

### IBallotProofVerifier public immutable ballotVerifier

In `src/Poll.sol`. A contract address and nothing about people. A reader needs it
to know what ballots were checked against.

### function ballotHash(uint256 poll_id, uint256 ballot_number, Message message)

In `src/Poll.sol`. It computes from what the caller gives it and reads nothing
that is stored, so it discloses nothing.

### Removed: event ChoiceRecorded(uint256 session_id)

It left `src/BeTrueCoreCore.sol` together with `submitChoice`. Its count was
described as the turnout, and any address could raise it. How many chose each
side of a dilemma and how many stayed silent is in the result.

## 26 December 2026, the text of a dilemma and the record of a cell

### event DilemmaPublished(uint256 session_id, uint8 dilemma, string text)

In `src/BeTrueCoreCore.sol`. The text of each dilemma, byte for byte as it was
hashed: the question, both options and a random line. Emitted with the result.
The same texts are arguments of `finalizeSession` and are seen on the network at
the same moment as the result.

The first words this package publishes; everything before it was a number, a
hash or a ciphertext. It names no author and joins no participant to a text.
What it adds beside the result is the question the figures answer, which is what
the Panorama shows and what lets a stranger read the agent's cells again. Two
things to hold in view. A text may say something about a person, and a log
cannot be taken back. And read over a run of sessions, the texts say in plain
words what a community keeps returning to, where the cells of the map said it
in coordinates.

### bytes32[3] dilemma_hashes, how they are taken

A value already published whose meaning is now fixed: SHA-256 over the four lines
of the text, `dilemmaFingerprint` in `src/IBeTrueCore.sol`. While a session runs
it discloses nothing about the text, because the random line cannot be guessed.

### uint8 side, uint256 matrix_version and bytes32 score_source, in CellTriggered

In `src/EthicalMatrix.sol`. The option a cell was read on, the version of the map
its priority came from, and the words `agent testimony`, which are also the
public constant `SCORE_SOURCE`.

Adds nothing about people. A reader could already work out the side, since the
cells of Option A are written before those of Option B, and the version, from the
loadings of the map. The source could not be read from the archive at all.

### ISessionSource public immutable core

In `src/Poll.sol`. The address of the core a poll belongs to. Adds nothing about
people. Since the poll now takes the session's number, the entries and messages
of a poll and the result of its session stand under one number, which anyone
could match before by the time window and the three hashes.

## 25 December 2026, three dilemmas in one session

### DilemmaResult[3] in SessionResult, SessionFinalized and getSessionResult

In `src/IBeTrueCore.sol` and `src/BeTrueCoreCore.sol`. The session used to
publish six figures and now publishes six for each of its three dilemmas: a
count and a sum of weight for Option A, for Option B and for silence. The silent
pair is computed by the core as the roster less the two sides.

Adds the most of anything in this entry. One roster with one set of weights is
cut three ways three times, so the reconstruction described at `SessionResult`
has three questions a session over the same numbers where it had one. In a small
community that narrows sooner who stood where. No figure joins two dilemmas, and
none names a person. Accepted by design: the Panorama shows these rows.

### bytes32[3] dilemma_hashes, in getSession, SessionOpened, PollOpened and getPollConfig

In `src/BeTrueCoreCore.sol` and `src/Poll.sol`. Three commitments where there was
one. Adds nothing about people. The hash was a topic of both events and is now in
their data, so a log is no longer searchable by a dilemma's hash.

### uint8 dilemma, in four events

In `CellTriggered` in `src/EthicalMatrix.sol`, and in `VerdictComputed`,
`AgentConclusionRecorded` and `ReportEntriesRejected` in `src/HarmonyAgent.sol`.
The position of the dilemma in its session, from 0 to 2.

Says which question a colour belongs to. Adds nothing about people: the agent
reads texts and no choice.

### uint256[3] in PollResult and PollFinalized

In `src/IBeTrueCoreAntiCollusion.sol`. The two weights and the count of those who
chose a side, now for each dilemma. Read beside the number of
`ParticipantJoined` events, the count gives how many entered and passed over that
dilemma. How many and never who: a ballot does not show what it left unanswered.

## 24 December 2026, the right to leave

### IExitProofVerifier public immutable proofVerifier

In `contracts/ExitRight.sol`.

Publishes the address of the verifier an exit proof is checked by, fixed at
deployment.

Adds nothing about people. It is a contract address. A reader who has
`ExitVerifierSet` needs it for the second step: the event leads to ExitRight,
and this leads from there to the verifier and the key inside it.

### The exit proof itself, an argument of requestExit

In `contracts/ExitProofVerifier.sol` and `circuits/NINExitProof.circom`. No field,
event or getter was added. It is recorded because the proof is a new thing that
people will publish by sending it.

Publishes that whoever made the proof knew the three values behind the leaf, and
the four signals it was made for: the leaf, the caller, the core and the chain.

Adds nothing beside the call that carries it. All four are readable from that
call without the proof. No value from inside the circuit is among them, and
there is no label that would outlive the request.

## 22 December 2026, the status distribution

### mapping(Status => uint256) public statusCount — what it counts

In `src/VWUEngine.sol`, section STATE. Not a value added: a value already
published whose meaning changed. It is recorded here because a reader who knew
the old meaning would read the new figures wrongly, which is the same harm the
rule in CLAUDE.md, section 3, exists to prevent.

It used to count everyone who had ever registered, at the level each of them
stood at when they last moved. It now counts the living community: a departure
takes its holder out of their level, through the new `retireParticipant`, which
the core calls while it zeroes the leaf. The six figures therefore add up to the
roster the core publishes as `getParticipantCount`, and `getStatusDistribution`
reads the same way.

Adds no figure. How many people have left was readable before this change and
is readable after it, from `registeredTotal` against `RegistryShrank`, and
`registeredTotal` does not move when somebody leaves. What changed is which of
the two a reader takes the distribution for. `retireParticipant` publishes
nothing of its own: it emits no event, deliberately, because an event naming a
level would stand beside one departure, and a batch carrying a single exit would
then publish the leaver's standing. The figures move only between sessions, the
batch that writes the tree being the only thing that moves them and being
refused while a session is open. An open session shows no movement, and a
request to leave shows none at all.

## 22 December 2026, task F7

### event StateTreeAbandoned(uint256 session_id, uint256 places_discarded)

In `src/MessageProcessor.sol`, section EVENTS.

Publishes that an unfinished build of a session state tree was discarded, and
how many places had been handed in when it was.

Adds nothing about any person. A place is a position in the composition
snapshot, not a participant, and the number of them is bounded by the size of
the roster, which the core already publishes as `roster_count`. The count here
is also the one `RosterLoaded` published as the build went along, so a reader
who has the log has the figure already.

What it does add is a record of the coordinator's own mistake. A build is
abandoned when the declared size or the leaves handed in cannot reach the
snapshot, and the event says that happened and how far it had got. That is a
figure about the work rather than about the community, and it is published
rather than kept quiet for the reason the rest of this file exists: a session
that is opened twice would otherwise be unaccountable, and a reader comparing
two openings of one session id needs to see why there were two.

## 12 December 2026, commit 643bcfd

Three events came in with the way out of a community, in task F11 of the route.

### event ExitQueued(uint256 queue_position)

In `src/BeTrueCoreCore.sol`, section EVENTS.

Publishes the place in the queue an exit request was put at.

Adds nothing. The length of the queue can be read already. Which leaf is
leaving is not in the event, and it is public at the same moment all the same:
`requestExit` takes the leaf in its arguments. This entry said until 24
December 2026 that it became visible only when the leaf was zeroed, and that
was wrong. A leaf is a commitment and not a person.

### event RegistryShrank(uint256 participant_count)

In `src/BeTrueCoreCore.sol`, section EVENTS.

Publishes the number of participants after a leaf was zeroed.

Adds no figure of its own. The tree's `size()` gives the same number, and this
event is the mirror of `RegistryGrew`. What it has to be read against is its
neighbour. The roster weight of two consecutive sessions falls by exactly the
weight of the person who left, so a single exit publishes that weight
precisely, without a name. This is a named cost, and it was named before the
code was written: see preprint 14, sections 5.8 and 9.5. The decision to leave
it as it stands was taken on 17 November 2026, on the ground that the figure
carries no name.

### event ExitVerifierSet(address exit_verifier)

In `src/BeTrueCoreCore.sol`, section EVENTS.

Publishes the address of the check on the right to leave, once, when it is
wired.

Adds nothing about people. It is a contract address, and a reader needs it to
know what the right to leave was checked against. The check itself was a named
place when this was written. A circuit and a verifier for it came on 24 December
2026; see the entry of that day.

## 27 November 2026, task F9

### event LeafRemoved(uint256 leaf_index, uint256 new_root)

In `contracts/CompositionTree.sol`, section EVENTS. No code reached it until 12
December 2026.

Publishes the place of the leaf that was zeroed and the root after it.

Adds a position rather than a person, and a root that can be read off the
contract anyway. What it does add is the other half of one guarantee. A
stranger rebuilds a root transition when the composition shrinks from this
event, as they rebuild it when the composition grows from the announcement of a
batch. That is why the requirements table in `docs/AUTHORITY_CHAIN.md`, section
14, names removals beside additions. Read it beside `RegistryShrank`: two
events about one departure, one giving the place in the tree, the other the
count after it.
