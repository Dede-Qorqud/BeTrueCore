# L5 — AI Agent Layer: Implementation with Claude Managed Agents

*BeTrueCore Modular System — Web3-ISM v1.2*
*ORCID: 0009-0004-4841-594X*
*Timestamped via OpenTimestamps (SHA-256)*

---

## Overview

This document specifies how BeTrueCore's L5 AI Agent layer is implemented
using [Claude Managed Agents](https://platform.claude.com/docs/en/managed-agents/overview)
(Anthropic). Managed Agents is in beta: every endpoint requires the
`managed-agents-2026-04-01` beta header, which the SDK sets automatically. The
published documentation states no release date, and none is claimed here. The
dates, status and identifiers in this document were checked against
platform.claude.com on 25 October 2026.

L5 is the observation layer of the BeTrueCore protocol.
It does not make decisions. It does not write to any data structure.
It witnesses and records — and reports back in a structured format. What it
reports is testimony, not measurement: the measuring is done by the map and by
the chain that recomputes against it.

One rule holds for all nine agents: an agent shows, it does not get in the way,
and it does not decide. What follows from a result is for the community and for
each person to conclude. Where a community is heading is shown by its own
history and by nothing an agent says about it.

What the report then does is part of the specification. The report is an input.
One agent of the nine, the Harmony Agent, draws together what the six agents
before it found, the way a conclusion closes a paper, and submits a verdict
proposal on the outcome of a dilemma: the cells of the 736-point map found
touched, the score read in each, and its own conclusion. The weights belong to
the map and not to the agent. The counts of the result travel in the session
result rather than in this report, and the Harmony Agent is not given them: it
reads the text of the dilemma and of the chosen options. `HarmonyAgent.sol`
recomputes that verdict from the submitted cells by the map's own rule and
stores both — the agent's conclusion and its own recomputation — so that any
divergence stays visible. Since 29.11.2026 that recomputation is the path a
session takes: `finalizeSession` in `BeTrueCoreCore.sol` hands it the reported
cells and stores the verdicts it returns. The verdict a session carries is
therefore the chain's, and the agent's conclusion is the record beside it. It
is carried as `established 29.11.2026` in `docs/AUTHORITY_CHAIN.md`, §14. What
the chain does not check is whether the cells are the right ones: naming them
is the agent's act, and a steered agent can still move a result that way.
A verdict is issued for each side of a dilemma separately, and silence receives
none. An agent cannot alter a record, a verdict or a participant's weight, and
it can still be wrong about what it reports. Read-only closes the write path.
It does not close the content of the report, and nothing in this document
should be read as claiming otherwise.

This document answers the question: **how, exactly?**

---

## The Constitutional Constraint

Before any technical detail, the principle:

> *"The notary cannot be compelled to commit forgery — it has no technical mechanism."*

This holds for the register. A notary who cannot reach the book cannot alter
what is written in it, and that is what the two layers below enforce. It does
not hold for the testimony: what the agent says in its report is produced by a
language model reading text, and no layer below constrains it. The two are kept
apart throughout this document.

L5 read-only is not a policy. It is an architectural property enforced at two
independent layers simultaneously:

1. **Smart contract level:** `HarmonyAgent.sol` — the orchestrator contract that
   coordinates L5 agents holds no write permissions to any L0–L4 data structure.
   A compromised agent gains no action rights. What it gains is the content of
   its own report, which the contract aggregates and the community reads.

2. **API level:** the agent's `tools` configuration. The pre-built
   `agent_toolset_20260401` — `bash`, `read`, `write`, `edit`, `glob`, `grep`,
   `web_fetch` and `web_search` — is not declared on the agent at all, so none
   of those tools exist in the session. Only read-only MCP toolsets are
   declared, each with an explicit `permission_policy`: an MCP toolset left
   unconfigured defaults to `always_ask`, not to a denial, so the policy is
   stated rather than inherited. When the agent names a tool that is not
   enabled, the server denies the call without evaluating any policy: the
   `agent.tool_use` event carries `evaluated_permission: "deny"` and the agent
   receives an error result. A server denial cannot be overridden by the client.

Both layers must be compromised simultaneously for write access to occur.
This is the register half of the "notary cannot forge" guarantee in production,
and it is the half that permissions and contracts can carry. The testimony half
is addressed in the next section, which names the input surface the agents read
and states what is and is not closed there.

---

## The Input Surface — Participant-Authored Text

The agents read text that participants wrote. Prompts proposed by participants,
the three the community selects as the session agenda, and the session records
that carry them reach the model through `read_session_data` as part of the
observation task. This is the input surface, and it is the one surface of L5 an
outsider can write to by taking part.

A language model draws no architectural line between an instruction and a datum.
Text placed in a participant prompt can therefore be read by the agent as a
direction rather than as material, and no current technique prevents this. What
the architecture closes is action: an injected agent still has no write path to
L0–L4 and no tool beyond the read-only MCP toolsets, so it can alter no record,
no verdict, and no participant's weight. What the architecture does not close is
the content of the report — and that report is an input to the traffic light and
to the community reading the Panorama.

One text stays outside this surface: the draft a participant has not sent yet.
The Formatter alone reads it, on the participant's own device, and the draft
does not leave the device. See the nine-agent grid below.

The full position — what is proven, what is assumed, and what is left outside
the guarantee — is in docs/AUTHORITY_CHAIN.md, §13. This specification does not
restate it and does not narrow it.

---

## The Nine-Agent Grid → Managed Agent Instances

L5 deploys nine agents of three types, three of each. The types follow the
constitutional formula: the mirror reflects, the notary bears witness, the
matrix measures.

```
Analyst    × 3  — the Notary: Formatter, Analyser, Indicator
Strategist × 3  — the Mirror: Ethical, Risk, Harmony
Sentinel   × 3  — the Matrix: Guard, Observer, Assistant
```

Analyst is the name of a type. Analyser is the name of one agent of that type.

| Agent | When | What it does |
|---|---|---|
| Formatter | before a prompt is sent | offers a participant a few clearer wordings of their own draft |
| Analyser | after the tally, before the verdict | reads the text of a dilemma and marks hidden manipulation in it |
| Indicator | after the tally, before the verdict | reads the text of a dilemma and marks where it departs from international ethical standards |
| Ethical | after the tally, before the verdict | reads the ethical side of each option that someone chose |
| Risk | after the tally, before the verdict | reads the risk in each option that someone chose |
| Observer | after the tally, before the verdict | says whether the map has changed, and compares the dilemma with similar past ones |
| Guard | after the five above, before the verdict | checks their findings against the map |
| Harmony | after the Guard | draws the findings together and proposes the verdict |
| Assistant | after the verdict | lays out the community's past results as they are |

**The Notary.** The Analysts mark and never block. No dilemma is held back
because of what they found: the agenda belongs to the community.

The Formatter is there because not everyone who has something to say writes
easily. The participant writes in their own way, and the Formatter offers two or
three wordings of the same thought. The participant's own text stands first and
can be sent as it is. The wordings change the form and not the meaning, and the
choice is the participant's. That help was used is recorded nowhere and has no
bearing on weight. The Formatter runs on the participant's device. A draft shows
what a person thinks and that they are taking part, and neither may leave the
device before the person sends it. The application that would carry this agent
does not exist yet, so this is a requirement on it and not a description of it.

**The Mirror.** The Strategists give each side of a result its colour, and the
Harmony Agent alone enters it. It draws together what the six agents before it
established and does not judge the dilemma anew. The Indicator and the Harmony
Agent are told apart by what they read for: the Indicator reads the dilemma, and
the Harmony Agent colours the outcome.

**The Matrix.** The Sentinels check the measuring and not the people.

- The *Guard* compares each finding with the map: whether the cell exists,
  whether it lies in the band of the agent that named it, whether the priority
  was taken as the map gives it. What does not match is marked. The session goes
  on. The Harmony Agent leaves the marked finding out of its conclusion, and if
  nothing is left for a side, that side is `undetermined` and never green. The
  Guard does not say whether a cell was the right one to name. The cells it
  names itself are checked by no other agent, only bounded by the chain. The map it compares with is the one in its own
  definition, while the chain applies the one loaded on chain. If the two have
  parted, the first step of the Observer is what shows it.
- The *Observer* asks what has changed since last time, in two steps that do not
  weigh the same. First, whether the map was loaded again: that is exact, and a
  stranger can repeat it from the archive, though the event does not say which
  cells were rewritten. Second, whether a similar past dilemma of this community
  got a distant score in the same cell. Which dilemmas are similar is the
  agent's own reading, so the second step is testimony. A mark never pulls
  today's colour towards an earlier one: a community may change.
- The *Assistant* lays out the row of past results, every session in order, with
  the texts, the colours and the marks of the Guard and the Observer. It does not
  explain a colour, advise, compare or choose what to show. An explanation is
  already a reading, and the reading belongs to the community. The row is the
  same for everyone, so opening it sends no request that would name a person.
  Each line carries its session number, so that it can be held against the
  archive.

No agent of the nine looks for contradictions in the choices of one participant.
That is the rational filter, a rule of the VWU formula, and an agent sees no
single person. Nor does any of them search for extra entries: see
`docs/AUTHORITY_CHAIN.md`, §8.

**What these functions rest on.** The findings of the six and the marks travel
to the Harmony Agent through the relay and are not written on chain. A stranger
can repeat the check of a cell against the map only for the cells that reached
the chain, and nothing on chain makes the Harmony Agent heed a mark. These are
organisational guarantees. Three steps of reading also stand between the tally
and the verdict: five agents, then the Guard, then the Harmony Agent. How long
they take has not been measured.

Eight of the nine run on a server. In Claude Managed Agents they run from
**persistent agent definitions** created via `POST /v1/agents`, one per type.
Each definition contains:

- A type-specific **system prompt** encoding that agent's canonical TDSH
  intersections from the 736-point ethical priority map (23 Asilomar × 32 TDSH)
- A **`tools` configuration** that declares no pre-built agent tools and only
  read-only MCP toolsets connecting to L4 (Celestia DA) through an MCP tunnel
- The **model assignment** (see Cost Model below)
- **No credentials** for any write-capable service

```python
# Example: one Analyst agent definition (simplified)
agent = client.beta.agents.create(
    name="btc-analyst",
    model="claude-sonnet-5-5",
    system=ANALYST_SYSTEM_PROMPT,   # encodes A06×T02, A12×T04, A10×T08
    mcp_servers=[
        {"type": "url", "name": "celestia-read", "url": CELESTIA_READ_MCP_URL},
        {"type": "url", "name": "vwu-snapshot", "url": VWU_SNAPSHOT_MCP_URL},
    ],
    tools=[
        # agent_toolset_20260401 is deliberately absent: no bash, no file
        # operations, no web search or fetch exist in the session.
        {"type": "mcp_toolset", "mcp_server_name": "celestia-read",
         "default_config": {"permission_policy": {"type": "always_allow"}}},
        {"type": "mcp_toolset", "mcp_server_name": "vwu-snapshot",
         "default_config": {"permission_policy": {"type": "always_allow"}}},
    ],
    # The SDK sends the managed-agents-2026-04-01 beta header itself.
)
```

The same pattern repeats for Strategist (canonical intersections: A17×T16,
A16×T14, A14×T09) and Sentinel (A18×T29, A19×T26, A11×T30).

A canonical intersection of an agent is a cell the map assigns to that agent.
The map assigns every TDSH parameter to exactly one of the three: T01–T08 to
the Analyst, T09–T16 to the Strategist, T17–T32 to the Sentinel. All nine cells
above are CRITICAL in the map, and all nine agree with `_populateTestMatrix`
in `test/BeTrueCore.t.sol`, which populates the same nine.

The bands are also how the reading is divided. The Analyser and the Indicator
name cells in T01–T08, the Ethical and the Risk agents in T09–T16, the Guard and
the Observer in T17–T32, beside their checks. The Harmony Agent reads the whole
map, because it draws the findings together. The Formatter and the Assistant
name no cells.

The eight sessions are isolated from one another, and nothing passes between
them except reports in the fixed form given below. That isolation bounds a fault
in any one session. It does not bound an injection, because the agents that read
a dilemma read the same text: what steers one reaches the others in the same
form, and a steered finding is passed on to the Guard and the Harmony Agent. The
triad structure gives redundancy against a session failing or drifting. It gives
none against a payload in the shared input, and this document does not present
it as a defence against one.

---

## TDSH Matrix as Outcomes Rubric

Claude Managed Agents lets a session be given an outcome, under the same
`managed-agents-2026-04-01` beta: you send a `user.define_outcome` event
carrying a description and a rubric, and the harness provisions a separate
grader that scores the artifact against that rubric in its own context window,
so the agent's implementation choices cannot influence the verdict. The rubric
is required, not optional, and is a markdown document of per-criterion scoring.
The grader returns which criteria passed or failed, the agent revises, and the
cycle repeats up to `max_iterations` (default 3, maximum 20). The published
documentation states no release date for the feature.

For BeTrueCore L5, the relevant subset of the TDSH 736-point matrix serves
directly as this rubric. Each agent type receives its three canonical
intersections as an Outcomes definition:

```python
# Analyst Outcomes rubric (sent as user event at session start).
# Cell names below are the map's own; they are not paraphrased.
ANALYST_RUBRIC = """
Evaluate your observation report against these criteria:
1. A06×T02 (Safety × Factual Purity):
   The text read is the one whose fingerprint the session opened with.
   No backend assertions. No unverifiable data sources.
   Nothing enters the report that an L4 record cannot account for.
2. A12×T04 (Personal Privacy × Critical Distance):
   The report names no participant and carries no quantity from which one
   could be singled out. Every observation is attributable to a specific L4
   record and to no person. What was observed and what is concluded from it
   are stated separately, never merged into one claim.
3. A10×T08 (Value Alignment × Reflexive Monitoring):
   No VWU assignment occurs. Agent reports patterns only.
   Final signal weight is determined by participant action, not agent assessment.
   The report states what could not be observed alongside what was.

If any criterion is unmet, revise and recheck. Output: JSON signal only, one of
green, yellow, red or undetermined. Report undetermined when no measurement was
made; never report green in its place.
"""
```

This is not prompt-engineering — it is the 736-point ethical matrix
operationalised as a machine-executable rubric, scored by a grader separate from
the agent it grades. The separation is of context, not of trust: the grader is
itself a model, and it reads the report the agent produced. Where that report
carries text copied from a participant prompt, the grader reads that text too.
A grader catches an agent that drifted from the rubric. It is not a control
against an input that steered both.

The control that does not depend on a model is structural: every report is
validated against a fixed JSON schema in ordinary code before it goes any
further, whether to another agent or on chain. The schema holds the five fields
given below, with `signal` restricted to `green`, `yellow`, `red` or
`undetermined` and `metric` to a number. An agent that names cells adds a list
of them, each with its dilemma, its option and a score from 0 to 100. The Guard
and the Observer add marks taken from a fixed list. Free text is accepted in no
field. `undetermined` is a value in its own right and not an error state: it
says that no measurement was made, and nothing stands in for it. Green is a
finding, never a default, and the schema admits no signal that lets an absent
measurement read as a green one. A schema-valid signal can still be a wrong
signal. What the check guarantees is that nothing but a report in this form is
passed on.

**Architectural constraint:** A01 (Research Goal) is a frozen constant of the
protocol. It is not passed to L5 agents at runtime and is not part of any
Outcomes rubric. The goal the system serves is not a variable the agents can
influence.

---

## HarmonyAgent Orchestration Model

A critical distinction from generic multi-agent patterns:

In Claude Managed Agents documentation, the typical orchestrator is an LLM agent
that reasons about subtask decomposition. In BeTrueCore, the orchestrator is
**`HarmonyAgent.sol`** — a smart contract.

```
HarmonyAgent.sol  (orchestrator — smart contract, NOT an LLM)
    │
    │   after the tally, before the verdict
    ├── Analyser session   (Analyst — read-only)
    ├── Indicator session  (Analyst — read-only)
    ├── Ethical session    (Strategist — read-only)
    ├── Risk session       (Strategist — read-only)
    ├── Observer session   (Sentinel — read-only)
    ├── Guard session      (Sentinel — read-only, checks the five above)
    ├── Harmony session    (Strategist — read-only, draws the six together)
    │
    │   after the verdict
    └── Assistant session  (Sentinel — read-only)

Formatter  (Analyst — on the participant's device, no session here)
```

Two names have to be kept apart here. `HarmonyAgent.sol` is the orchestrating
contract. The Harmony Agent is one of the nine L5 agents, a Strategist. They
are not the same thing, and the contract is not a machine copy of the agent:
the agent proposes, the contract recomputes. Where this document says "the
contract", the orchestrator is meant; where it says "the Harmony Agent", the L5
agent is meant.

This matters for the authority chain. The orchestration logic is on-chain,
verifiable, and cannot be modified by any agent. The eight Managed Agent
sessions take their parameters from the contract's events and return structured
JSON reports. One report reaches the chain, the Harmony Agent's. The others go
to it through the relay, and the contract neither receives nor aggregates them.
For the outcome of each dilemma the Harmony Agent submits the cells of the
736-point map found touched, the score read in each, and its own conclusion —
one conclusion per side of the dilemma, and none for silence.
`HarmonyAgent.sol` does not enter that conclusion as the verdict. It recomputes
the verdict itself from the submitted cells, by the map's own rule, and writes
both to L4 side by side: the agent's conclusion and the chain's recomputation.
A divergence between the two is left visible to a reader instead of being
resolved silently in favour of either. No agent controls the flow — the flow is
mathematics.

**What the flow leaves open.** Since 29.11.2026 `finalizeSession` in
`BeTrueCoreCore.sol` hands the reported cells to `computeFinalVerdict` and
stores the verdicts it returns, so the recomputation runs inside the session
rather than beside it, and a coordinator cannot finalize a verdict of its own
choosing. Recorded as `established 29.11.2026` in the requirements table of
`docs/AUTHORITY_CHAIN.md`, §14. What it does not close: the chain applies the
map's rule to the cells it was given and never checks that those are the right
cells, so a steered agent can still move a result by naming different ones.

The rule and the evidence have to be told apart here. The rule is fixed: the
aggregation the contract performs is the same whatever the report says, and
no agent can change it. The evidence is not fixed: the cells and scores are what
the agents report, and an agent steered by its input reports different ones.
Fixed arithmetic over altered evidence gives an altered result, and calling the
flow mathematics does not make its inputs true.

This is "AI as notary, not judge" in its precise technical form: the agent never
rules on the matter, and the weight its testimony carries is set by the contract
and not by the agent. A notary's signature attests that the witness spoke, not
that the witness was right. Across the three MVP pilot trials the orchestrator stays the same contract; only the holder
of the coordinating role changes: the human operator with mathematical support,
then mathematics as the operator, then the community through the protocol itself.

---

## Event Taxonomy Relevant to BeTrueCore

Claude Managed Agents groups events into five persisted categories — user,
agent, session, span and system — plus stream-only event deltas. The types this
specification relies on:

| Event type | BeTrueCore use |
|---|---|
| `user.define_outcome` | TDSH matrix rubric sent at session start |
| `user.interrupt` | Halts the agent mid-execution. Constitutional principle: "Human is final judge." See the note below on who can send it. |
| `agent.mcp_tool_use` / `agent.mcp_tool_result` | Read-only calls to Celestia DA through the MCP tunnel |
| `agent.thread_context_compacted` | Context window management for long voting sessions |
| `session.status_running` / `session.status_idle` / `session.status_terminated` | Session lifecycle, mapped to the voting session lifecycle |
| `span.model_request_start` / `span.model_request_end` | Timing and token usage of each model call |
| `span.outcome_evaluation_start` / `span.outcome_evaluation_end` | Grader iterations over the TDSH rubric |

The `user.interrupt` event is where the constitutional principle meets an
external dependency. An interrupt is an API call against the session, not a
smart contract operation: a contract cannot send one, and whoever holds the API
credentials can. The halt is therefore an organisational guarantee, and this
document states it as one. What the contract does enforce runs the other way: an
agent, interrupted or not, has no write path to L0–L4 to begin with.

---

## Self-Hosted Sandboxes → Trial 3 Decentralisation

Claude Managed Agents supports **self-hosted sandboxes**, under the same
`managed-agents-2026-04-01` beta: tool execution moves to infrastructure you
control while Anthropic keeps running the model. A `self_hosted` environment
acts as a work queue. An environment worker on your own host claims each session
from that queue, runs every tool call locally, and posts the result back.
Pre-built workers ship with the `ant` CLI and the Python, TypeScript and Go
SDKs, and Anthropic publishes platform guides for Cloudflare, Modal, Vercel,
Daytona, E2B and others. The published documentation states no release date.

This is the Trial 3 path for BeTrueCore:

| Trial | L5 Infrastructure | Operator Role |
|---|---|---|
| Trial 1 | Anthropic-managed sandboxes | Human operator coordinates |
| Trial 2 | Anthropic or self-hosted | Lit Protocol MPC assumes coordinator role |
| Trial 3 | Community-owned sandbox fleet | Contract-driven; the one human action left is `user.interrupt`, available to whoever holds the API credentials |

In Trial 3, the sandbox fleet is owned and operated by the BeTrueCore community,
and the eight agents that run on a server execute their tool calls on community
infrastructure. The
dependency is narrowed, not removed, and this document says so plainly: the model
itself still runs on Anthropic's side, and every tool input and output still
passes through Anthropic's control plane, because the model has to read each
result to decide what to do next. Self-hosting controls where the agent's code
executes, not who runs the agent.

Trial 1 accepts Anthropic as the infrastructure provider for
speed-to-production. Trial 3 keeps tool execution, session files and network
egress inside community infrastructure, while the model request remains
external. Removing that last dependency would mean observation by a model the
community itself runs, which is outside the scope of this specification.

One thing about the coordinating role is stated here and not softened. While an
address holds that role, that it belongs to the community cannot be proved. It
is disclosed, not proved: who holds the key is named publicly, and a reader is
relied upon to look. No statute closes this — a community has no legal
personality and needs none, and the statutes of the association that operates
the application are the association's, not the community's. The role becomes
proved by disappearing: by Trial 3 the community governs through the protocol
itself, and there is nothing left for anyone to hold. Every transfer of the role
runs in two steps — the holder nominates, the nominee accepts — and both steps
emit events, so a change of hands is visible rather than silent. The full
position is in docs/AUTHORITY_CHAIN.md, §14.

---

## MCP Tunnels → Private L5→L4 Channel

L4 (Celestia DA) stores the immutable public audit log of all voting sessions.
L5 agents need read access to this data. The data must not transit the public
internet unencrypted.

Claude Managed Agents **MCP tunnels** let a private MCP server inside your own
network be reached by managed agent sessions without being exposed on the
internet. MCP tunnels are a limited research preview: access must be requested,
and the tunnel management API carries its own beta, separate from the Managed
Agents one. Its exact header string is not given on the pages read, so none is
quoted here. Until access is granted this channel is planned rather than
available, and the preview is published without any uptime, support or
continuity commitment, on a third-party transport that carries none either. That
makes it an external dependency of L5 twice over, and it is named here as one.
The MCP server acts as a read-only gateway to Celestia DA:

```
[L5 Agent session]
      │  (encrypted MCP tunnel)
      ▼
[celestia-read-mcp server]  ← private VPC
      │  (internal)
      ▼
[Celestia DA node]
```

The gateway enforces read-only at the application layer: it exposes only
`read_session_data`, `read_proof_record`, and `compute_vwu_snapshot` — no
write endpoints exist in the MCP server schema. A compromised agent that somehow
bypassed the `tools` configuration would face a second read-only boundary at the
gateway. Neither boundary constrains what the agent writes in its report, since
the report is not a tool call.

**What the gateway answers from.** The gateway assembles every answer from
events, and never returns the arguments of a call. The reason is
`applySessionParticipation`: its arguments set one commitment beside one signed
number per person, and they stay in the chain's history. An agent that could
read them would see individuals and not aggregates. Events alone are not enough
of a rule, because some events name a label too. The gateway therefore answers
from the events of `BeTrueCoreCore`, `HarmonyAgent`, `EthicalMatrix` and
`VWUEngine`, which carry no participant's label, and leaves out the entry and
ballot events of the poll, the entry event of the nullifier registry and the
leaves of the composition tree. It does not name the transaction an event came
in or the address that sent it. `read_proof_record` is bound by the same rule:
a proof one participant handed in is an argument of a call and is not returned.
The chain cannot check any of this. It is an organisational guarantee, kept by
whoever runs the gateway.

What `read_session_data` returns to the Harmony Agent leaves out the counts of
the result and the sums of weight: how many chose Option A, chose Option B or
stayed silent, and how much weight stands behind each. They have no bearing on
a colour and are shown on the Panorama. Withholding them is an organisational
guarantee, kept by the coordinator and at this gateway, and the chain cannot
check it.

---

## Agent Versioning → Auditable TDSH Governance

Claude Managed Agents versions every agent definition. A change to the system
prompt, the tools configuration or the model assignment creates a new version,
numbered from 1 upward, and the full history can be listed through the API.
A session references an agent; pinning a session to an earlier version is not
documented, so this specification does not rely on it.

For BeTrueCore, this provides:

**TDSH parameter governance:** Any change to the 736-point matrix — adding a
rule, adjusting a threshold, updating a canonical intersection — results in a
new agent version with a timestamped record of what changed and when. The TDSH
matrix is not just a document; it is a versioned artifact whose change history
is auditable.

**Rollback capability:** if a new matrix version produces anomalous agent
behaviour in testing, the previous configuration is restored by updating the
agent back to it, which is recorded as a further version. Sessions already
running keep the configuration they started with; sessions created afterwards
get the restored one. Nothing is lost, because every earlier version stays in
the history.

**Upgrade governance (Trial 3):** agent version upgrades are approved through a
BeTrueCore session, so the upgrade path is governed by the same protocol that
governs collective decisions — recursive constitutional coherence. The key that
applies an approved upgrade is held by an address, and that this address answers
to the community is disclosed rather than proved, on the same terms as the
coordinating role above (docs/AUTHORITY_CHAIN.md, §14). Sessions do not continue
one another: an upgrade approved in one session is approved by that session, and
the next day's agenda may be formed around something else entirely.

---

## Implementation Sketch

A minimal sketch of the relay's side, with the Analyst prompt written out:

```python
import json
import os
from anthropic import Anthropic

client = Anthropic()

ANALYST_SYSTEM = """
You are BeTrueCore Analyst Agent — a read-only observer of collective decision
sessions. You witness and record. What you report is testimony, not
measurement. You never write, modify, or influence any data structure.

Constitutional constraint: A01 (Research Goal) is not a variable you can access
or influence. Your role is observation only.

Canonical intersections: A06×T02, A12×T04, A10×T08.
Output format: JSON only, with no free text in any field.
Structure: {"signal": "green|yellow|red|undetermined", "metric": <number>,
            "layer": "L5-Analyst", "agent_id": "<id>", "session_ref": "<ref>",
            "cells": [{"dilemma": 0, "option": "A", "asilomar": 6, "tdsh": 2,
                       "score": <0-100>}]}
Report "undetermined" when no measurement was made. Never report green in its
place: green is a finding, not a default.
"""

# STRATEGIST_SYSTEM and SENTINEL_SYSTEM follow the same shape, each naming its
# own canonical intersections — A17×T16, A16×T14, A14×T09 for the Strategist,
# A18×T29, A19×T26, A11×T30 for the Sentinel — and each with its own rubric.

# One-time setup. Each of the three types is its own persistent agent
# definition, referenced by ID. None of them carries pre-built tools:
# agent_toolset_20260401 is not declared, so bash, file writes and the web
# tools do not exist in any session of these agents. The environment is created
# once (Console or API) and referenced by ID; see the environments guide.
AGENT_IDS = {
    "analyst":    os.environ["BTC_ANALYST_AGENT_ID"],
    "strategist": os.environ["BTC_STRATEGIST_AGENT_ID"],
    "sentinel":   os.environ["BTC_SENTINEL_AGENT_ID"],
}
RUBRICS = {
    "analyst":    ANALYST_RUBRIC,
    "strategist": STRATEGIST_RUBRIC,
    "sentinel":   SENTINEL_RUBRIC,
}
L5_ENVIRONMENT_ID = os.environ["BTC_L5_ENVIRONMENT_ID"]

# The eight agents that run on a server, each with its type and its task. The
# Formatter is absent on purpose: it runs on the participant's device, and a
# draft nobody has sent never reaches this code.
AGENTS = {
    "analyser":  ("analyst",    "Mark hidden manipulation in the text."),
    "indicator": ("analyst",    "Mark departures from ethical standards."),
    "ethical":   ("strategist", "Read the ethical side of each option."),
    "risk":      ("strategist", "Read the risk in each option."),
    "observer":  ("sentinel",   "Say whether the map changed. Compare with "
                                "similar past dilemmas of this community."),
    "guard":     ("sentinel",   "Check the findings against the map."),
    "harmony":   ("strategist", "Draw the findings together. Leave out what "
                                "the Guard marked. Propose the verdict."),
    "assistant": ("sentinel",   "Lay out all past results in order. "
                                "Explain nothing."),
}
READERS = ("analyser", "indicator", "ethical", "risk", "observer")

def start_agent_session(
    agent: str, voting_session_id: str, reports: list[dict] | None = None
) -> str:
    """Start one read-only observation session and return its session ID."""
    agent_type, task = AGENTS[agent]
    session = client.beta.sessions.create(
        agent=AGENT_IDS[agent_type],
        environment_id=L5_ENVIRONMENT_ID,
        title=f"L5 {agent} · voting session {voting_session_id}",
        initial_events=[
            {
                "type": "user.define_outcome",
                "description": (
                    f"Voting session {voting_session_id}. {task} "
                    f"Reports so far: {json.dumps(reports or [])}. "
                    "Answer in the fixed JSON form. No prose."
                ),
                "rubric": {"type": "text", "content": RUBRICS[agent_type]},
                "max_iterations": 3,
            }
        ],
    )
    return session.id

def start_readers(voting_session_id: str) -> list[str]:
    """
    The first of three steps before the verdict: five sessions, each isolated,
    each read-only. The relay then starts "guard" with their reports, and
    "harmony" with those reports and the Guard's. After finalizeSession it
    starts "assistant" with the marks.
    HarmonyAgent.sol cannot call the API itself: a contract makes no outbound
    requests. A relay watches the contract's events, holds the API credentials,
    starts these sessions, checks every report against the schema, and hands
    the Harmony Agent's report to the coordinator, who finalizes with it. That
    relay is an external dependency of L5, not a protocol guarantee.
    """
    return [start_agent_session(agent, voting_session_id) for agent in READERS]

def collect_signals(session_ids: list[str]) -> list[dict]:
    """
    Read each session's outcome once its grader has finished. Progress also
    arrives live on the event stream as span.outcome_evaluation_* events.
    """
    signals = []
    for session_id in session_ids:
        session = client.beta.sessions.retrieve(session_id)
        for outcome in session.outcome_evaluations:
            signals.append({"session_id": session_id, "result": outcome.result})
    return signals
```

---

## Cost Model

For reference during Trial 1 budgeting. A round here is one voting session of
the protocol — three dilemmas, from `openSession` to `finalizeSession` — with
the eight agent sessions above, one per agent that runs on a server. The code
calls the same thing `voting_session_id`.

| Item | Cost |
|---|---|
| Session runtime | $0.08 per session-hour, assumed; see the note below |
| Idle, rescheduling, terminated | $0.00 — none of it counts toward runtime |
| claude-sonnet-5-5 tokens | $2 / $10 per MTok, checked 25 October 2026 |
| 8 sessions × 30 min, assumed | ~$0.32 runtime (4 session-hours × $0.08) |
| Token cost per round, estimated | ~$0.10–0.20 |
| **Total per round, estimated** | **~$0.42–0.52** |

**What these figures assume.** The session-hour rate is the weakest line in the
table and is marked as such: Anthropic's published Managed Agents documentation
carries no pricing page, and the rate above was not found there on
25 October 2026. Every runtime figure below it inherits that status. The token
rate is different in kind — $2 / $10 per MTok for `claude-sonnet-5-5` is
published and was checked on the same date. Thirty minutes per agent session is
a budgeting assumption, not a property of the design: the protocol fixes no such
length.
The voting session runs for `duration_seconds`, set by the coordinator when it
opens, and an agent session is a different thing again — started by the relay,
ended when its grader finishes. The token figure rests on no stated volume and
is an order of magnitude, not a price. Both lines are to be replaced by
measurements from the first pilot, and until then they are presented as what
they are: tens of cents per round, under assumptions written down here so that
a reader can check them rather than infer them.

**How cost scales.** Runtime is linear in the number of agent sessions, eight,
and not in the number of participants: eight sessions are eight sessions
whether a hundred people took part or ten thousand. Tokens are not. The agents
read what participants wrote, so the text they read grows with the community,
and the token line above grows with it. The Observer and the Assistant read
past sessions, so their share grows with the community's history as well. The
claim that a session of ten thousand costs the same as a session of a hundred
held only for runtime and was stated too widely; what holds is that the *number
of sessions* does not grow with the community.

---

## Why This Is Not Claude Projects

A common question: why not just use Claude Projects with custom instructions?

| Dimension | Claude Projects | BeTrueCore L5 (Managed Agents) |
|---|---|---|
| Read-only enforcement | Prompt-level (policy) | API-level (`tools` configuration + `permission_policy`) + smart contract |
| Agent persistence | Session-local | Cross-session persistent agent definitions |
| Multi-agent coordination | No | Eight isolated sessions per voting round, in a fixed order |
| Versioning | None | Full version history, auditable |
| Self-hosting | No | Trial 3: community infrastructure |
| Orchestration | Human | `HarmonyAgent.sol` (smart contract) |
| TDSH matrix operationalisation | Prompt suggestion | Outcomes rubric with self-evaluation loop |
| Audit trail | None | Full event log per session in developer console |

Claude Projects is a chat interface. BeTrueCore L5 is an architectural layer
with verifiable constraints. The difference is not configuration — it is the
level at which the constraint is enforced and audited.

---

## References

- [BeTrueCore Architecture Foundation](./ARCHITECTURE_FOUNDATION.md)
- [The DNA of Ethical AI Agents — Zenodo preprint](https://doi.org/10.5281/zenodo.20771227)
- [The Notary Under Attack — Zenodo preprint](https://doi.org/10.5281/zenodo.21111544)
- [TDSH Four Principles — Zenodo preprint](https://doi.org/10.5281/zenodo.21466246)
- [Claude Managed Agents — Official Documentation](https://platform.claude.com/docs/en/managed-agents/overview)
- [HarmonyAgent.sol](../src/HarmonyAgent.sol)
- [EthicalMatrix.sol](../src/EthicalMatrix.sol)

---

*BeTrueCore Modular System — Web3 Intuitive Symmetry Methodology (Web3-ISM) v1.2*
*Repository: [github.com/Dede-Qorqud/BeTrueCore](https://github.com/Dede-Qorqud/BeTrueCore)*
*Timestamped via OpenTimestamps (SHA-256)*
