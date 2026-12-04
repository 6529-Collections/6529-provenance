# Writing for 6529 Provenance

These rules hold for every piece of text in this repository: READMEs, pages under `docs/`,
NatSpec, code comments, revert reasons, script output, release notes and commit messages. They
apply to people and to AI agents alike.

The repository holds a smart contract that institutions use to publish their public record, and
that anyone can read to check it. Readers come here to test claims: what the contract stores,
who can change it, what a deletion removes and what it cannot, and how much a release costs. A
sentence that does not survive a reader who checks it costs the project that reader's trust, and
the trust of everyone they tell. A reviewer scores a page with the checklist at the end.

[glossary.md](glossary.md) is the word list that goes with this file: one name for each idea.

The rules are adapted from the writing guide of 6529 AI, another 6529 repository.

## What weighs most

Six faults stop a page, whatever else it scores:

- a claim nobody checked: a command that was never run, a function the contract does not have,
  a gas figure nobody measured (rules 3 and 5);
- a security or permanence claim without its limit (rule 4);
- a plan written as if it were built (rule 2);
- an internal ID, or a reference to a document the reader cannot open (rule 7);
- talk about how the work was done (rule 1);
- an opening that describes the page instead of the system, or a page that argues against other
  designs before it says what its own does (rules 1, 19 and 20).

When 6529 gives the wording for a page, use it exactly as given.

## Who reads what

**Integrators** read [integrators.md](integrators.md): people who build an indexer, a viewer or
a verifier, and anyone who wants to check a record by hand. They know Ethereum; they have not
read the Solidity.

**Publishers** read [publishing.md](publishing.md) and [deploying.md](deploying.md): the people
at an institution who deploy a registry, sign releases with a Safe and answer for what it holds.

**Developers and auditors** read README.md, CONTRIBUTING.md, SECURITY.md, AGENTS.md, the other
pages under `docs/` and the READMEs in the source folders. A developer page may name a function,
a storage slot or a test where it means that code.

**The specification**, [specification.md](specification.md), states the contract's behavior in
enough detail to write a second implementation. Each rule is a present-tense fact with an ID,
and names the tests that prove it.

## Lead with the subject

### 1. Say what it does first

The first sentence of a page states a fact about the system: what it does, what it guarantees, or
what a reader can do with it. It does not describe the page, restate the title as a fragment
("Why the registry is built the way it is.") or open with links to other pages. The first lines
say what the thing does and for whom. How the work was split among
people or AI agents, review rounds, scores, "the owner decided" and build dates stay off every
page. History goes to CHANGELOG.md.

- Bad: "After three design rounds, the team settled on a single-publisher registry."
- Good: "Each institution deploys its own registry. Only the institution's Safe, and the keys it
  authorizes, can publish to it."
- Bad, the design page's opening before the rewrite: "Why `ProvenanceRegistry` is built the way
  it is. The specification says what the contract does, rule by rule; this page gives the
  reasons for the choices a reviewer is most likely to question. SCOPE.md is the longer design
  record written before the code." Three sentences hold no fact about the contract: a title
  fragment, a description of the page, a what/why mirror, a guess at the reader's doubts and a
  list of documents.
- Good: "Each institution deploys its own `ProvenanceRegistry`, with no proxy and no upgrade
  path. The code you verify on a block explorer is the code that runs, and only the owner and
  the publisher keys it authorizes can write to it."

### 2. Describe the contract as it is today

Write what the code does now. When behavior changes, replace the old sentence; do not add the
new behavior under it. Something not built is named as not built, once, where the reader needs
to know. "Will" is for a fixed future
event with a date, never for a feature.

- Bad: "The registry will support signed artist statements."
- Good: "The registry accepts writes only from its owner and publisher keys. Artist signatures
  are not part of it."

## Claims a reader can check

### 3. Run it before you publish it

Run every command on the current build. Copy flags from `--help`, and quote output from a real
run or from the string in the source. Every function, error, event, file and environment
variable you name exists in the source. Give the real reason for a design choice, or none.

- Bad: `forge script script/Deploy.s.sol --owner $OWNER`, a flag Forge does not have.
- Good: `forge script script/Deploy.s.sol --sig "initCodeHash(address)" $OWNER`.

### 4. A security or permanence claim names the threat, the mechanism and the limit

Never write "secure", "safe", "immutable", "permanent", "censorship-resistant" or "trustless" on
their own. Say what an attacker cannot do, what stops them, and what the mechanism does not
cover, in the same paragraph. List every known limit in SECURITY.md.

- Bad: "Records are stored permanently on Ethereum."
- Good: "Each version's content hash, schema and publisher stay in contract state for as long
  as Ethereum runs. The owner can delete a version's CID, Arweave ID and label from state, but
  the transaction that published them stays in the chain's history, where any archive node can
  read it."
- Bad: "Only the museum can write."
- Good: "Writes revert unless the caller is the owner or an authorized publisher key. A stolen
  publisher key can publish until the owner revokes it; every version it published stays
  attributed to it."

### 5. Numbers come from a run

Give the number, with the conditions it came from. Gas figures name the hardfork, the tool and
what the transaction contained. A number nobody measured is an estimate; call it one and say
what it rests on.

- Bad: "Publishing is cheap."
- Good: "On Anvil running the Osaka hardfork, a transaction publishing 60 new records without
  labels used 11,843,075 gas: about 197,000 per record."

### 6. Say what is not tested

A page that describes a feature also says how it was tested, or that it was not. A reader under
no obligation to trust the project needs to know which parts ran and which exist only as code.

- Bad: "Releases work through a Safe."
- Good: "Releases of up to 45 records went through a 2-of-3 Safe on Sepolia. No deletion has
  been sent through a Safe on a live network."

## Words a reader knows

### 7. Name the thing, never its number

No internal decision numbers, question numbers or ticket IDs. Say what the number stands for. A
page may cite a rule of [specification.md](specification.md) by its ID, such as `PUB-5`, because
every reader can open it.

### 8. Use the glossary's words, one name per idea

Use the term the glossary gives, and none of its "Words we do not use". If the code and a page
name one thing differently, say both once, then keep to one.

Spell in American English. Write dates as "16 November 2026" in prose and "2026-11-16" in tables
and logs. Write times in UTC.

### 9. No coined words, code names or bare acronyms

A term this project made up, that the reader cannot find in the glossary, is a coinage. Use
plain words, or add the term to the glossary first. Spell out an acronym the first time on a
page, unless every reader of the page knows it: EVM, ABI, IPFS, CID and JSON are fine on
developer pages.

- Bad: "The DLV path handles takedowns."
- Good: "`deleteVersions` deletes a range of versions in one call."

### 10. Plain words

Use the plain word. Never use the banned words below. Each flagged word needs a reason. Filler
that adds nothing goes too.

- Bad: "Utilize `setPublisher` in order to leverage a dedicated release key."
- Good: "Use `setPublisher` to authorize a key that publishes releases."

## Sentences

### 11. One idea per sentence

Check every sentence over 25 words, and split any over 35 that is not a list. No more than two
semicolons in a sentence. No parentheses inside parentheses. Steps are a numbered list.

A clause hung on the end to sound thoughtful (", ensuring every record is attributed") goes: say
it as its own sentence, or cut it. A sentence that announces the section ("This section
explains...") goes: the heading already says it. Vary the length. A page where every sentence
has 15 words reads like a machine.

### 12. Cut facts, keep the small words

When a page runs long, take out the facts this reader does not need. Do not squeeze every fact
into fewer words. Dropped articles, stacked nouns and chains of clauses are the sign of
squeezing.

- Bad: "Range-bounded owner-gated deletion-log-backed version clearing."
- Good: "The owner deletes a range of versions in one call. Each call adds one record to the
  deletion log."

### 13. Write to "you", in the present tense

Address the reader as "you". Name the actor and use the present tense: "the registry reverts
with `NotPublisher`", "the Safe signs". Use "we" only for 6529 as an organization.

- Bad: "Unauthorized writes are rejected." Who rejects them?
- Good: "The registry reverts with `NotPublisher` unless the caller is the owner or a publisher
  key."

### 14. No rhythm tricks

No "X, not Y", "not X but Y" or "not just X, but Y" contrasts for rhythm. No mirrored pairs
whose job is cadence: "the specification says what; this page says why", or "X does A; Y does B"
around a semicolon. No lists of three for the sound of three: three adjectives, three clauses,
three links in one sentence. List as many items as there are. No colon fragments ("The
result:"). No rhetorical questions. No em dashes, exclamation marks or emoji.

Cut filler that sounds precise: "rule by rule", "end to end", "at a glance", "in one place", "in
detail", "the longer record". Keep such a phrase only when it says something the sentence
otherwise lacks.

- Bad: "The registry isn't just a list of hashes. It's a whole new way to keep a record."
- Good: "The registry keeps each version's content hash, schema, locations, publisher and time."

### 15. Numbers over adjectives

Give the number, the size or the limit: "labels of up to 256 bytes", not "short labels".

## Structure

### 16. Headings, bold and tables

Headings name a task or a thing, in sentence case. Bold marks the one thing a skimming reader
must not miss; it is not a lead-in for every bullet. A table cell holds a value or a short
phrase, under 40 words. A longer cell becomes prose under the table.

### 17. No summary, conclusion or repeated FAQ

Put each answer where the reader needs it. End when the content ends. A closing section that
repeats the page goes, and so does a TL;DR at the top that the page then repeats. A list of
questions is fine when each answer adds something the page does not say elsewhere.

### 18. One page, one job

A page is a tutorial, a how-to, a reference or an explanation. A how-to gives steps and links
to the reasons. A reference describes. Who built which part, and test logs, belong on none of
them. Each fact has one owner page; other pages link to it. [docs/README.md](README.md) says
where each fact lives.

### 19. Present, then compare

Say what the design gives its users and how each choice delivers it. Comparisons with other
systems go last, briefly, without arguing. A heading about alternatives, "why not X", "X vs Y",
"compared with" or "instead of" sits in the last third of a page's sections, and never in a
README. A rejected alternative may be named in one clause where it explains a choice: "There is
no proxy, so the code you check is the code that runs." A page where every paragraph says
"instead of", "rather than" or "unlike" makes another product the reference point.

- Bad: a design page whose second section is "Alternatives", and a README section "Why not EAS".
- Good: sections that each name a choice and what it gives the reader, then one closing section
  that compares the design with the Ethereum Attestation Service.

### 20. Do not answer objections nobody raised

Do not guess what the reader thinks ("a reviewer is likely to ask", "you might wonder", "the
obvious question"), and do not reassure. State each limit plainly where it belongs: that is
information, not defensiveness.

- Bad: "You might wonder why there is no proxy. The obvious answer is trust."
- Good: "There is no proxy. The code at the registry's address cannot change."

### 21. No navigation prose

A page does not describe itself ("this page", "this section", "below you find", "the
following") and does not open or close by pointing at other pages. Link inline where the reader
needs the fact; [docs/README.md](README.md) does navigation.

- Bad: "This page covers deployment. See publishing.md for releases and gas.md for costs."
- Good: "You deploy a registry once per institution. Before the first release, the owner
  registers the schemas your records use ([publishing.md](publishing.md))."

## Code, logs and commits

### 22. Comments say why

A comment says why, or what the code cannot show: a limit, an invariant, an error the caller
must handle. NatSpec says what a function does for its caller. Neither restates the code,
narrates a change ("now uses X instead of Y") or tells how the code was reviewed. A TODO names
what is missing and why it waits. A comment sits on the code it describes.

- Bad: `// Loop over the versions and clear each one.`
- Good: `// Already deleted versions cost one storage read, so the owner can delete a long history
  in pieces and then call deleteSubject.`

### 23. Errors say what failed and carry the value

A custom error names what failed and carries the values a caller needs to fix the call:
`VersionMismatch(subjectId, expected, actual)`, not `InvalidInput()`. A script or checker message
names what failed, with the value, and what to do next.

- Bad: "Snapshot mismatch."
- Good: "The ABI, storage layout or runtime code changed. If the change is agreed, run `python
  tools/check_snapshots.py --update` and commit the snapshots with it."

### 24. Commits

A commit's first line names the area, then what changed, in under 72 characters:
"registry: store schema positions instead of IDs per version". The body says why, and what the
change costs or risks. It does not list every file touched.

## Patterns that mark machine-written text

Text a language model writes on autopilot has tells, and readers who look for them find them in
seconds. Once they find one, they stop trusting the facts around it. The rules above forbid each
of these; this table is for finding them in a draft.

| Pattern | Looks like | Write instead |
| --- | --- | --- |
| Puffery | robust, comprehensive, production-ready, battle-tested, world-class | The number, the test or the limit |
| Permanence puffery | "forever", "unstoppable", "immutable record" | What stays, where, and what can be removed |
| Inflated importance | "plays a crucial role", "a testament to", "marks a significant step" | What it does |
| Signposting | "Let's explore", "In this guide we'll", "This section covers", "Below you find" | Start with the content |
| Page description | "This page gives the reasons for...", "Why the registry is built the way it is." as the first sentence | A fact about the system |
| Navigation intro | an opening paragraph that is mostly links to other pages | A link inline, where the fact is needed |
| Defensive structure | "Alternatives" or "Why not X" as an early heading, a README section about another product | What the design gives, then a short comparison last |
| Rebuttal density | "instead of", "rather than", "unlike" and "why not" in paragraph after paragraph | What it does |
| Mind-reading | "a reviewer is most likely to question", "you might wonder", "the obvious question" | The fact the question was about |
| Mirrored contrast | "The specification says what; this page says why", "X does A; Y does B" | One sentence for each fact |
| Precise-sounding filler | "rule by rule", "end to end", "at a glance", "in one place", "in detail" | Nothing |
| Announced importance | "It's important to note that", "Note:", "Importantly," | The fact, as its own sentence |
| Trailing clause | ", ensuring X", ", making it Y", ", allowing Z", ", highlighting W" | A second sentence, or nothing |
| Contrast for rhythm | "not just X, but Y", "It's not X. It's Y.", "X, not Y" | Say what it is |
| Triplets | three adjectives, three parallel clauses, three links in a sentence, every list of three | As many items as there are |
| Hedge stacking | "may potentially", "could possibly", "generally tends to" | One claim, or the condition under which it holds |
| Future as fact | "will support", "is designed to", "aims to" | What it does today, or "not built" |
| Vague quantity | various, numerous, several, a wide range of | The count |
| Colon fragment | "The result: lower gas." "The catch?" | A full sentence |
| Bold lead-ins | every bullet starting with a bolded phrase and a period or colon | Plain bullets, bold for one warning |
| Heading per paragraph | a heading over every two sentences, "Overview", "Introduction", "Conclusion" | Headings that name a task or a thing |
| Recap | "In summary", "Key takeaways", a closing section that repeats the page | End when the content ends |
| Enthusiasm | exclamation marks, emoji, "exciting", "Great question" | Neutral statements |
| Process talk | "built by agents", review scores, "as an AI", "after careful analysis" | Nothing, or a CHANGELOG entry |
| Invented detail | functions, flags, errors or output the source does not have | Only what the source or a real run shows |
| Unmeasured numbers | round figures with no hardfork, tool or date, "up to 10x cheaper" | A measured number with its conditions |
| Comment narration | "// Helper function to...", "// Updated to use X", "// This function does X" | Why the code is so, or no comment |
| Commit slop | "Update files", "Refactor code", "Improve gas", emoji prefixes | Area, then what changed |
| Symmetric padding | every section the same length, every item with an example | As long as the content needs |
| Unicode decoration | curly quotes in code, arrows, the ellipsis character | Plain ASCII in code and commands |
| Count headline | "3 of 5 checks pass.", "2 issues found." | Name them: "The fork test and Medusa failed." |
| Mechanism narration | "The script reads the salt, then it computes the address." | The step: "Set `PROVENANCE_SALT` to choose the address." |
| Hollow all-clear | "Nothing to do." or "all green" beside something skipped or half done | Say it only when it is true; otherwise give the next step |
| Specification dump | "Foundry 1.7.1, solc 0.8.37, cancun, 200 runs." as a sentence | A table the reader looks in, or a sentence with a verb |
| Caveat opening | a first paragraph that spends itself on limits before it has made its claim | The claim first, the limits in their own section |
| Slogan openers | "Nobody grants access." "The institution keeps the authority to curate." at the head of paragraph after paragraph | The fact the paragraph is about |
| Pointer endings | paragraph after paragraph ending "SECURITY.md lists every limit." | The fact here, or one link where the reader needs it |
| Disclaimer pile | "pre-audit", "not on mainnet", "a test preview" and "read SECURITY.md before you rely on it" in one paragraph | One status line |
| Negative close | a section that ends on "has no X, makes no Y and cannot be Z" | What that gives the reader |

## Banned and flagged words

Banned: delve, leverage, seamless, robust, cutting-edge, state-of-the-art, game-changer,
effortless, supercharge, empower, streamline, revolutionize, tapestry, testament to, boasts,
vibrant, groundbreaking, world-class, best-in-class, next-generation, blazing fast,
unparalleled, utilize, journey, production-ready, battle-tested, enterprise-grade,
military-grade, bulletproof, unhackable, trustless; "unlock the", "elevate your", "it's
important to note", "it's worth noting", "please note", "in today's", "whether you're",
"navigate the", "let's dive", "deep dive", "in summary", "in conclusion", "key takeaways",
"plays a crucial role", "a wide range of", "ever-evolving", "under the hood", "out of the box",
"I hope this helps", "happy coding".

Flagged, each needs a reason: comprehensive, crucial, pivotal, essential, vital, ensure,
facilitate, enhance, foster, showcase, underscore, highlight, additionally, furthermore,
moreover, notably, significant, various, numerous, simply, just, easy, easily, quick,
obviously, of course, very, really, truly, highly, extremely, basically, actually, powerful,
flexible, intuitive, lightweight, scalable, secure, safe, private, isolated, in order to, via,
e.g., i.e., etc., serves as, acts as, allows you to, rather than; may, might, could, should,
generally, typically; will, aims to, is designed to.

A word inside a code name, a quoted label or a technical term is fine: "private" in "private
key", "may" meaning "is allowed to".

## The check

The check needs Python 3.10 or later and the standard library only:

```bash
python tools/check_writing.py FILE...
```

Without file names it reads every Markdown page `git ls-files` lists, tracked or new. It skips
the frozen pages, which the checker lists with the reason for each: CHANGELOG.md, whose history
names releases on purpose; CLAUDE.md, one line that includes AGENTS.md; [SCOPE.md](history/SCOPE.md),
the dated design record; and the forge-std library under `lib/`. This file and the glossary list the words they retire, so the word
rules skip them; the structural rules read them like any other page. The check prints each hit
with its file, line and rule, then the counts. On the design page before its rewrite it printed,
among others:

```text
docs/design.md:4: mind-reading: a reviewer is most likely to
docs/design.md:21: defensive-heading: Alternatives (section 2 of 9)
```

It skips code blocks, code spans and link targets, and matches a phrase that wraps onto the next
line. The structural rules also skip block quotes and text inside double quotes, so a page can
quote a fault to describe it.

The strict rules fail CI; [development.md](development.md#checks) has the command. A hit on one
of them is a fault unless an opt-out comment gives the reason it is not.

| Rule | Hits |
| --- | --- |
| `banned`, `glossary` | a banned word or phrase, or one of the glossary's "Words we do not use" |
| `ids`, `process` | an internal decision number, a section sign or release-candidate tag; talk about how the work was organized |
| `emdash`, `exclaim`, `emoji` | an em dash, an exclamation mark, an emoji |
| `opening` | a first paragraph after the title that describes the page, starts with Why, How, What, Which or Who, asks a question, repeats the title, or is mostly links to other pages |
| `defensive-heading` | a heading about alternatives, "why not", "vs", "compared with", "instead of" or "unlike" before the last third of the page's sections, or anywhere in a README |
| `mind-reading` | "a reviewer is likely to", "you might wonder", "the obvious question" |
| `self-reference` | "this page", "this document", "this section", "this guide", "on this page" |
| `what-why` | "X says what ...; this page gives the reasons" |
| `opening-caveat` | an opening paragraph that spends two or more sentences, a third of it or more, on limits: "cannot", "does not", "only while", "unless", "another matter" |
| `slogan-opener` | two paragraphs in a row that open with a slogan of 7 words or fewer before the sentences that explain it: "Nobody grants access." |
| `pointer-ending` | two or more paragraphs in one section that end by sending the reader to another page: "SECURITY.md lists every limit." A paragraph that is only the pointer does not count. |
| `disclaimer-pile` | one paragraph with three kinds of disclaimer: audit, deployment, reliance ("do not rely", "not ready") and denial ("it is not the Museum's record") |
| `negative-close` | a section or opening that ends on a paragraph made of three or more negations: "has no", "cannot be", "lacks". Instructions do not count, and a paragraph that ends on a step ("To fix it, run ...") passes. |
| `opt-out` | an opt-out comment without a reason, or naming an unknown rule; it fails every strict run |

The flagged rules print hits for a person to read; each hit needs a look and a reason to keep it.

| Rule | Hits |
| --- | --- |
| `flagged`, `hedge` | the flagged words and hedges listed above |
| `signpost`, `trailing` | a sentence that announces the section; a clause hung on the end |
| `contrast` | "not just X", "not X but Y", "X, not Y" |
| `nested`, `semicolons`, `refs` | parentheses in parentheses, three semicolons in a sentence, design references in parentheses |
| `long`, `cell` | a sentence over 35 words, a table cell over 40 |
| `opening-fragment` | a first sentence in which no verb was found |
| `section-opening` | a section whose first sentence points at "below" or "the following" |
| `rebuttal` | "why not", "instead of", "rather than" and "unlike" more than 4 times per 1,000 words |
| `parallel` | the same verb on both sides of a semicolon: "X does A; Y does B" |
| `triplet` | three links in one sentence, or three vague words in "A, B and C" |
| `filler` | "rule by rule", "end to end", "at a glance", "in one place", "in detail" |

To keep a line a rule hits, give the reason in an HTML comment. On a line of its own, the
comment covers the paragraph, heading, list item or table row after it; at the end of a line, it
covers the block it sits in. Name one or more rules, separated by commas, then the reason:

```markdown
<!-- writing: allow defensive-heading, the page exists to compare the two designs -->
## Compared with the Ethereum Attestation Service
```

An opt-out says why the rule is wrong for that line. It does not keep a fault because fixing it
takes work.

Without `--strict` the check exits 0 whatever it finds, and 2 for a missing file, a wrong flag
or an unknown rule. With `--strict RULE,...` it exits 1 when one of those rules hits or an
opt-out comment is malformed. It reads Markdown only, so read NatSpec, comments, revert reasons,
script output and commit messages against the rules yourself. It does not check tone, bold
lead-ins, whether a comparison argues, or whether a command works; the checklist below covers
those.

The check is a heuristic aid. Its structural rules match the phrasings in the tables above and a
few close variants, so the same fault in other words passes: a slogan of nine words, or a
disclaimer or pointer phrased another way. A page with no hits can still break a rule. A reader's
pass against the rules and the [checklist](#reviewer-checklist) decides whether a page is right,
and the check points at places to look.

## Reviewer checklist

Score each item 1, 0.5 (one or two lapses) or 0. A page ships at 14.5 of 16, with 1 on items 1,
2, 3, 12, 13 and 16.

1. The first sentence states a fact about the system, and the first screen says what the thing
   does and for whom. No description of the page, no title fragment, no opening list of links. No
   process, scores or build history.
2. Current behavior only. Anything not built is named as not built; no "will" for features.
3. Every security or permanence claim names the threat, the mechanism and the limit, and
   SECURITY.md lists the limit.
4. No internal IDs, and no reference to a document the reader cannot open.
5. Every term is the glossary's, one name per idea, American spelling.
6. No coinage, code name or acronym a reader cannot look up.
7. No banned word; each flagged word has a reason. No em dash, emoji, exclamation mark, contrast
   for rhythm, mirrored pair, list of three for the sound, precise-sounding filler, colon
   fragment, trailing clause or section announcement.
8. No sentence over 35 words without a reason; no semicolon runs, nested parentheses, dropped
   articles or stacked nouns.
9. "You", present tense, active voice with the actor named.
10. Numbers where a reader would ask "how much" or "how long", each with where it was measured.
11. Headings name tasks or things in sentence case. Bold only for the one warning, table cells
    under 40 words, no summary or repeated FAQ.
12. Every command was run on the current build, its flags appear in `--help`, and quoted output
    comes from a real run or the source.
13. The page says what was tested and what was not.
14. The page does one job: tutorial, how-to, reference or explanation.
15. Prerequisites come before step 1, output that matters is shown, and each step that can fail
    says what failure looks like.
16. The page presents its subject before comparing it: no "why not" or alternatives heading
    before the last third, none in a README, no guesses at what the reader thinks, no "this
    page", and no navigation prose.
