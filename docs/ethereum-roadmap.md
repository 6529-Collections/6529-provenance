# Ethereum protocol changes and the registry

No scheduled or proposed Ethereum change stops `ProvenanceRegistry` from working. Two change what
it costs and where its history can be read. Glamsterdam's state gas (EIP-8037 and EIP-8038) is
live on Sepolia, where a record costs about 4.1 to 4.5 times what it costs on mainnet today.
Rolling history expiry (EIP-4444), proposed for about the time of Glamsterdam, would let ordinary
nodes stop serving the registry's logs after about 63 days. Every read function still answers from state. A third
change, Glamsterdam's state gas reservoir, makes a Safe release fail when its signed `safeTxGas`
is above about 16.7 million.

An institution's record has to outlast many forks, so the table below also lists proposals that no
fork schedules yet, and the last sections give the rules 6529's contracts follow because of them.

Every status below was read from its source on 16 November 2026. A status changes as forks are
scheduled, so check the linked EIP before you act on it. Sepolia has run the Glamsterdam rules
since 6 October 2026, and [gas.md](gas.md#under-glamsterdam) owns the costs measured there.
Foundry 1.7.1 does not implement those rules (`anvil --hardfork amsterdam` stops with
"unimplemented Amsterdam"). Every other Glamsterdam figure is computed from the constants in the
EIPs, and says so.

## Status words

| Status | Meaning |
| --- | --- |
| Live | Active on mainnet since the named fork |
| Scheduled | Listed as scheduled in the fork's meta EIP: [EIP-7773](https://eips.ethereum.org/EIPS/eip-7773) for Glamsterdam, [EIP-8081](https://eips.ethereum.org/EIPS/eip-8081) for Hegotá |
| Proposed | An EIP exists, considered or proposed for a fork, or in no fork |
| Research | A forum post or roadmap entry without an EIP in a fork |

Glamsterdam has no mainnet date. EIP-7773 lists Sepolia activation on 2026-10-06. On 6 November
2026 the Ethereum Foundation wrote that core developers had paused the fork process to resolve
problems that EIP-8037 and EIP-8038 cause for deployed contracts
([blog post](https://blog.ethereum.org/2026/11/06/glamsterdam-8037-8038)). The ethereum.org
roadmap expects Hegotá in the second quarter of 2027
([Hegotá](https://ethereum.org/roadmap/hegota/)). The Ethereum Foundation's
[strawmap](https://strawmap.org/) sketches the forks after that to 2029 and says it is not a
prediction.

## Changes and their effect

| Change | Status | Effect on the registry |
| --- | --- | --- |
| History expiry, [EIP-4444](https://eips.ethereum.org/EIPS/eip-4444) | Pre-Merge history dropped since 8 July 2025. Rolling expiry of about 63 days proposed, expected with Glamsterdam | Ordinary nodes stop serving the registry's logs after about 2 months. Rebuilding from logs (rule EVT-1) then needs an archive node or a log provider. |
| State creation gas, [EIP-8037](https://eips.ethereum.org/EIPS/eip-8037) | Scheduled, Glamsterdam; Last Call | A new storage slot goes from 22,100 to 110,020 gas, code from 200 to 1,530 gas per byte. On Sepolia a record cost about 4.1 to 4.5 times as much ([gas.md](gas.md#under-glamsterdam)). |
| State access gas, [EIP-8038](https://eips.ethereum.org/EIPS/eip-8038) | Scheduled, Glamsterdam; Last Call | A write to an existing slot goes from 5,000 to 12,100 gas cold. `deleteSubject` reaches the transaction cap at about half as many versions. |
| State gas reservoir and `GAS` opcode, EIP-8037 | Scheduled, Glamsterdam | `gasleft()` no longer counts state gas. A Safe transaction with `safeTxGas` above about 16.7 million fails. |
| Calldata floor, [EIP-7623](https://eips.ethereum.org/EIPS/eip-7623) and [EIP-7976](https://eips.ethereum.org/EIPS/eip-7976) | 7623 live since Pectra; 7976 scheduled, Glamsterdam | A floor of 64 gas per byte. A `publish` call spends more on execution than the floor, so the floor does not bind. |
| Transaction gas cap, [EIP-7825](https://eips.ethereum.org/EIPS/eip-7825) | Live since Fusaka, 3 December 2025 | 16,777,216 gas per transaction. After EIP-8037 it caps execution gas only. |
| Code size limit, [EIP-7954](https://eips.ethereum.org/EIPS/eip-7954) and [EIP-7907](https://eips.ethereum.org/EIPS/eip-7907) | 7954 scheduled, Glamsterdam; 7907 proposed, Hegotá | The limit rises from 24,576 to 65,536 bytes. Data contracts of 24,575 bytes stay valid. |
| Partitioned binary state tree, [EIP-8297](https://eips.ethereum.org/EIPS/eip-8297) | Proposed; the strawmap places it two forks after Hegotá | Storage and code move into a new tree. EIP-8297 changes no gas cost; a later gas schedule would favor contiguous slots. |
| Verkle tree, [EIP-6800](https://eips.ethereum.org/EIPS/eip-6800), and its gas schedule [EIP-4762](https://eips.ethereum.org/EIPS/eip-4762) | Stagnant | None today. EIP-4762 shows the shape a tree-aware gas schedule can take. |
| State expiry, [EIP-7736](https://eips.ethereum.org/EIPS/eip-7736) | Stagnant | None. No scheduled or proposed change expires existing storage or code. |
| Set code for EOAs, [EIP-7702](https://eips.ethereum.org/EIPS/eip-7702) | Live since Pectra, 7 May 2025 | A Safe signer's key can delegate to code that then calls as that signer. The registry checks only `msg.sender`. |
| Frame transactions, [EIP-8141](https://eips.ethereum.org/EIPS/eip-8141) | Scheduled, Hegotá; Draft | The path for accounts to move to other signature schemes. No change to the registry. |
| Post-quantum signatures, [EIP-8288](https://eips.ethereum.org/EIPS/eip-8288), [EIP-8051](https://eips.ethereum.org/EIPS/eip-8051), [EIP-8151](https://eips.ethereum.org/EIPS/eip-8151) | Proposed, no fork | Safe signers and publisher keys use ECDSA, which a quantum computer breaks. The registry holds no keys and uses no signatures. |
| EOF, [EIP-7692](https://eips.ethereum.org/EIPS/eip-7692) | Stagnant, removed from Fusaka | None. Legacy bytecode keeps running. |
| `SELFDESTRUCT`, [EIP-6780](https://eips.ethereum.org/EIPS/eip-6780) and [EIP-8246](https://eips.ethereum.org/EIPS/eip-8246) | 6780 live since Cancun; 8246 scheduled, Glamsterdam | None. The registry and its data contracts contain no `SELFDESTRUCT`. |
| Slot number opcode, [EIP-7843](https://eips.ethereum.org/EIPS/eip-7843); shorter slots, [EIP-7782](https://eips.ethereum.org/EIPS/eip-7782) and [EIP-8198](https://eips.ethereum.org/EIPS/eip-8198) | 7843 scheduled, Glamsterdam; 7782 and 8198 proposed | None. The registry stores `block.timestamp` and never derives time from block numbers or slots. |
| Deterministic factory predeploy, [EIP-7997](https://eips.ethereum.org/EIPS/eip-7997) | Scheduled, Glamsterdam | Puts the CREATE2 deployer the registry uses at its usual address on chains that adopt it. |
| Log index and receipt format, [EIP-7745](https://eips.ethereum.org/EIPS/eip-7745), [EIP-7668](https://eips.ethereum.org/EIPS/eip-7668), [EIP-6466](https://eips.ethereum.org/EIPS/eip-6466) | Proposed | None to the content of a log: address, up to 4 topics and data stay. |
| SSZ transactions, [EIP-6404](https://eips.ethereum.org/EIPS/eip-6404) | Proposed | None. It converts every existing transaction type, and no EIP retires one. |

## History expiry and rebuilding from logs

[EIP-4444](https://eips.ethereum.org/EIPS/eip-4444) lets execution clients stop serving block bodies
and receipts, and so logs, older than `HISTORY_PRUNE_EPOCHS`. The EIP sets it to 14,299 epochs,
about 63.5 days, after [EIPs pull request 12388](https://github.com/ethereum/EIPs/pull/12388)
aligned it with
[consensus-specs pull request 5680](https://github.com/ethereum/consensus-specs/pull/5680). Clients
agreed on rolling expiry as client policy around Glamsterdam
([ACDE 244 notes](https://ethereum-magicians.org/t/all-core-devs-execution-acde-244-august-27-2026/29468)).
Pre-Merge bodies and receipts have been droppable since 8 July 2025
([announcement](https://blog.ethereum.org/2025/07/08/partial-history-exp)). The EIP says that
`eth_getLogs` on a pruned node no longer has the data.

What stays available:

- Archive nodes and commercial log providers that choose to keep everything.
- Era files. Pre-Merge era1 files include receipts. The consensus-layer era files that cover
  post-Merge blocks hold transactions without receipts, so recovering logs from them means
  re-executing the blocks ([e2store formats](https://github.com/eth-clients/e2store-format-specs)).
  The listed mirrors are run by ethPandaOps and Nimbus
  ([history endpoints](https://eth-clients.github.io/history-endpoints/)).
- Contract state, which no scheduled or proposed change expires. Vitalik Buterin's state proposal
  keeps existing code and storage permanent and adds new, cheaper kinds of state beside it
  ([ethresear.ch](https://ethresear.ch/t/hyper-scaling-state-by-creating-new-forms-of-state/24052)).

What this does to the registry:

- Rule EVT-1 still holds, but only where the logs are kept. After expiry, a reader with an
  ordinary node can rebuild about the last 2 months of the registry from logs. Older logs need an
  archive node, a provider or re-execution.
- Every read function answers from state, so an ordinary node can still serve the whole current
  registry. Which publisher keys ever existed, each deletion's reason digest and time, and every
  owner are kept in state for this reason, in the publisher, deletion and owner logs
  ([specification.md](specification.md#storage)).
- A deleted version's CID, Arweave ID and label are not in state: deletion removes them. After
  expiry, only archive nodes, providers and copies other people kept still hold the
  `RecordPublished` event that carried them.

## State gas: EIP-8037 and EIP-8038

[EIP-8037](https://eips.ethereum.org/EIPS/eip-8037) charges state creation per byte of state, at
a cost-per-state-byte of 1,530 gas, and expects that value to rise with later gas limit
increases. [EIP-8038](https://eips.ethereum.org/EIPS/eip-8038) raises the cost of state access.
Together, for the operations the registry uses:

| Operation | Osaka | Glamsterdam |
| --- | ---: | ---: |
| Write a new storage slot, cold | 22,100 | 110,020 (12,100 execution and 97,920 state) |
| Write an existing slot, cold | 5,000 | 12,100 |
| Create an account | 32,000 with `CREATE` | 12,000 execution and 183,600 state |
| Code deposit, per byte | 200 | 1,530 state |
| Cold `SLOAD` | 2,100 | 2,100 |
| Refund for clearing a slot | 4,800 | 11,616, still capped at 20% of gas used |

Most of a record's cost is new storage: a version with a 36-byte CID writes 4 new words, and a
new subject 2 more ([specification.md](specification.md#storage)). On Sepolia, a record costs
about 4.1 to 4.5 times what it costs under the Osaka rules, and the deployment about 7 times;
[gas.md](gas.md#under-glamsterdam) has the measured figures.

Two other effects follow from the same EIPs:

- The block gas limit bounds a batch. State gas does not count against the 16,777,216 cap of
  EIP-7825, and execution gas does. A transaction can carry up to
  2^32 - 1 gas, but it has to fit in one block. [publishing.md](publishing.md#batch-size) gives
  the batch sizes measured on Sepolia, and why the gas limit has to come from `eth_estimateGas`.
- Deletion loops stop sooner. Clearing a version rewrites existing slots, at 12,100 gas a
  slot in place of 5,000, so fewer versions fit in one `deleteSubject` or `deleteVersions` call
  than the figures in [gas.md](gas.md#execution-only). Long histories are deleted in ranges with
  `deleteVersions`. Once every version is deleted, `deleteSubject` reads none and marks the
  subject deleted whatever its length ([SECURITY.md](../SECURITY.md#known-limits)). No deletion
  has been measured under these rules.

The registry itself hardcodes no gas amount, passes no gas to a call and reads no `gasleft()`.
Nothing in the contract breaks under these rules. It costs more.

## Releases through a Safe under the reservoir

Under EIP-8037, gas above 2^24 in a transaction goes into a state gas reservoir. State charges
draw from the reservoir first. The reservoir passes in full to every child call, and the `GAS`
opcode returns execution gas only, without the reservoir. The Ethereum Foundation lists the
assumptions this breaks, among them that `gasleft()` only falls
([glamsterdam-gas-invariants](https://github.com/ethereum/glamsterdam-gas-invariants)).

Safe v1.4.1 checks `gasleft()` against the signed `safeTxGas` before it runs the call
([Safe.sol, line 197](https://github.com/safe-fndn/safe-smart-account/blob/v1.4.1/contracts/Safe.sol#L197)):

```solidity
require(gasleft() >= ((safeTxGas * 64) / 63).max(safeTxGas + 2500) + 500, "GS010");
```

`gasleft()` never exceeds about 16.7 million after EIP-8037. A release signed with `safeTxGas`
above that reverts with `GS010` whatever gas the outer transaction carries. With `safeTxGas` 0
and `gasPrice` 0, the Safe forwards `gasleft() - 2500` (line 203), the reservoir passes through,
and a failed call reverts the whole transaction (`GS013`, line 207). The Sepolia registry's
release transactions were signed this way and carried about 35 million gas each through the
reservoir ([sepolia-registries.md](sepolia-registries.md#transactions)). The failure path,
`GS013` under these rules, has not been run.

## Schema documents in data contracts

`registerSchema` stores document bytes as the code of data contracts of at most 24,575 bytes
(rule REG-5). EIP-8037 charges code at 1,530 gas a byte plus 183,600 gas for each data contract,
against about 223 gas a byte measured under the Osaka rules. From those constants, the 114,673
bytes of the Museum's 18 schemas come to about 179 million gas.

What does not change:

- Code is not scheduled to expire, and the strawmap shows no step that would expire it.
- Raising the code size limit to 65,536 bytes ([EIP-7954](https://eips.ethereum.org/EIPS/eip-7954))
  leaves 24,575-byte data contracts valid.
- [EIP-8297](https://eips.ethereum.org/EIPS/eip-8297) stores code in 31-byte chunks keyed by
  code hash and keeps `EXTCODEHASH` as Keccak-256. `schemaDocument` is a view, so the per-chunk
  read cost of a schedule like [EIP-4762](https://eips.ethereum.org/EIPS/eip-4762) (200 gas per
  chunk, about 160,000 gas for 24,575 bytes) matters only to `eth_call` gas caps.
- The leading STOP byte keeps a data contract from running its bytes, and no proposal changes
  how legacy code with a STOP byte executes.

## State tree changes

[EIP-8297](https://eips.ethereum.org/EIPS/eip-8297), the partitioned binary tree, is a draft that
the [strawmap](https://strawmap.org/) places two forks after Hegotá. In it, storage slots 0 to 63
sit with the account header. Other slots are grouped 256 to a stem, and each group is placed by a
hash of the address and the slot number divided by 256. EIP-8297 does not change the gas
schedule. The only tree-aware schedule written so far,
[EIP-4762](https://eips.ethereum.org/EIPS/eip-4762) for Verkle trees, charges 1,900 gas for each
new group touched and 200 for each further slot in a group already touched.

Under a schedule of that shape, the 3 fixed words of a `VersionSlot` (digest and two packed
words) usually share one group, because a struct's fields are consecutive slots. The data words
of `bytes cid` and `string label` are stored at `keccak256` of their slot and fall in another
group. A version with a 36-byte CID then touches 2 groups instead of 1. No fork schedules a gas
schedule of that shape. It favors fixed-size fields, and it is no reason on its own to change the
contract.

## Keys: EIP-7702 and post-quantum signatures

The registry authorizes by `msg.sender` only: the owner, normally a Safe, and publisher keys. It
calls no `ecrecover`, checks no signature and does not use `tx.origin`. Changes to signature
schemes therefore reach it only through the accounts that call it.

### EIP-7702

An EOA can delegate its code to a contract
([EIP-7702](https://eips.ethereum.org/EIPS/eip-7702)), and an authorization signed with chain ID
0 is valid on every chain. If a Safe signer signs a delegation to malicious code, that code can
act as the signer, for example by calling `approveHash` on the Safe. It still counts as one
signer toward the threshold. Safe's 7702 contracts are marked experimental and unaudited
([Safe docs](https://docs.safefoundation.org/features/eip-7702/overview)).

### Quantum computers

The ethereum.org roadmap has no single switch for account keys; each
account moves to a quantum-resistant scheme on its own, through
[EIP-8141](https://eips.ethereum.org/EIPS/eip-8141) frame transactions
([quantum resistance](https://ethereum.org/roadmap/security/quantum-resistance/)). The
Ethereum Foundation targets December 2029
([protocol priorities](https://blog.ethereum.org/2026/09/07/protocol-priorities)). Related drafts:

- [EIP-8288](https://eips.ethereum.org/EIPS/eip-8288) aggregates signatures and proofs outside
  the block, so only 96-byte claims go on-chain. It defines a hash-based signature check at 3,000
  gas a claim and reserves a general proof type. Vitalik Buterin described a further variant
  based on polynomial commitments
  ([post, 16 November 2026](https://x.com/VitalikButerin/status/2122233780371083553)); that
  variant is not in the EIP.
- [SPHINCS-](https://ethresear.ch/t/sphincs-minus-efficient-stateless-post-quantum-signature-verification-on-the-evm/25165)
  verifies a hash-based signature in a contract today, without a fork, for 94,000 to 276,000 gas
  with 3.7 to 6.5 kB signatures. No audit and no Safe integration is described.
- [EIP-8151](https://eips.ethereum.org/EIPS/eip-8151) makes `ecrecover` return nothing for an
  account that has real code, so a key that moved to a new scheme cannot be used through old
  signatures. [EIP-7851](https://eips.ethereum.org/EIPS/eip-7851) lets a delegated EOA disable
  its ECDSA key. Both are drafts in no fork.

What this means for the registry:

- An owner Safe whose signers are ECDSA keys is as strong as ECDSA. When signers have to move,
  the Safe can swap them for contract signers that verify a quantum-resistant scheme, through
  ERC-1271, without touching the registry. Or the owner moves the registry to a new account with
  `transferOwnership` and `acceptOwnership`, which work after a freeze.
- A publisher key is an EOA. The owner revokes it with `setPublisher` and authorizes a new
  account of any kind.
- Content hashes use Keccak-256 or SHA-256. Quantum search halves their security to about 128
  bits, and Ethereum itself plans to keep Keccak-256 (EIP-8297 keeps `EXTCODEHASH` as Keccak).
- An owner that is an EOA has no rescue if its key is broken before it moves. The
  constructor accepts any non-zero owner.

## Time, addresses and contract creation

- The registry stores `uint40(block.timestamp)` as `publishedAt`, `openedAt`, `sealedAt` and
  `registeredAt`. `uint40` seconds last until the year 36812. Order comes from `sequence`, never
  from time. Shorter slots ([EIP-7782](https://eips.ethereum.org/EIPS/eip-7782),
  [EIP-8198](https://eips.ethereum.org/EIPS/eip-8198)) keep `block.timestamp` in seconds, and
  EIP-8198 says logic based on it is unaffected. [EIP-7843](https://eips.ethereum.org/EIPS/eip-7843)
  adds a slot number opcode because deriving slots from timestamps breaks when slot length changes;
  the registry does neither.
- The registry deploys through `0x4e59b44847b379578588920cA78FbF26c0B4956C`
  ([deploying.md](deploying.md#1-choose-a-salt)), which exists on mainnet. It is installed on a new
  chain by a presigned transaction without a chain ID and with a fixed 100,000 gas
  ([deterministic-deployment-proxy](https://github.com/Arachnid/deterministic-deployment-proxy)).
  Chains that reject such transactions cannot install it, and EIP-8037 warns that presigned
  deployments with fixed gas fail where its rules apply.
  [EIP-7997](https://eips.ethereum.org/EIPS/eip-7997) makes it a predeploy on chains that adopt it.
  The registry's address on mainnet is unaffected; the same address on another chain later is not
  assured.
- `SSTORE2.write` uses `CREATE`, whose address depends on the registry's nonce. No active EIP
  changes how `CREATE` or `CREATE2` derive addresses; address space extension
  ([EIP-7676](https://eips.ethereum.org/EIPS/eip-7676)) is stagnant.
- The only child calls are `CREATE` for data contracts, which forward all gas the 63/64 rule allows.
  The registry does not depend on the 63/64 rule.

## Rules for contracts built now

These rules follow from the changes above, for any contract meant to run on mainnet for years
without an upgrade. 6529's contracts follow them. Each row says how `ProvenanceRegistry` does.

| Rule | Why | In the registry |
| --- | --- | --- |
| 1. Hardcode no gas amount: no `call{gas: N}`, fixed reserve, gas limit in a signed message, `transfer` or `send` | Every repricing breaks fixed amounts; the 2,300 stipend cannot create a slot under EIP-8037 | None in the contract. Release batches are signed with `safeTxGas` 0 ([publishing.md](publishing.md#gas-settings-for-the-safe-transaction)) |
| 2. Never reason from `gasleft()` | Under EIP-8037 it excludes state gas and can rise | Not read |
| 3. Never treat a failed call as final; check the address `CREATE` returns | With a reservoir, code after a failed call can still write storage | `SSTORE2.write` reverts when `CREATE` returns zero |
| 4. Keep locks and flags in transient storage | A slot set and cleared in one transaction hands back 97,920 gas at once | No lock or flag; no external call to guard |
| 5. Price new state at Glamsterdam costs and write fewer slots | New state costs 5 to 8 times more | 4 words per version ([design.md](design.md#32-bit-counters-and-a-16-bit-position)) |
| 6. Put what must last in state, with a read function, and emit an event for each change | Ordinary nodes can stop serving old logs (history expiry, above) | Every fact in state, every stored field in events (EVT-1) |
| 7. Bound every loop by the 16,777,216 execution gas cap, and allow the work in pieces | A loop over user-sized data exceeds the cap | `deleteVersions` deletes a history in ranges; `publish` takes a caller-sized batch |
| 8. Do not detect EOAs with `code.length`, `extcodesize` or `tx.origin` | Since EIP-7702 an EOA can have code | The registry does not. The deploy script's owner check and `declareSuccessor` read code length to catch typos, and the docs state that limit |
| 9. Authorize by `msg.sender`; where a signature is needed, accept ERC-1271 | Accounts are to move off ECDSA through frame transactions (EIP-8141) | `msg.sender` only; no signature checks |
| 10. Give authority to accounts that can rotate keys, with two-step transfer that works after a freeze | A broken key cannot be rotated otherwise | Owner normally a Safe; two-step transfer after a freeze (AUT-2) |
| 11. Take time from `block.timestamp`, in seconds, in at least 40 bits | `uint32` seconds end in 2106; slot length can change | `uint40` timestamps; order comes from `sequence` |
| 12. Make as few external calls as you can, and do not depend on the 63/64 rule | EIP-8037 lets a child call draw on the whole reservoir | One `STATICCALL`, to the SHA-256 precompile, whose failure reverts the registration, and one `CREATE`, run once per 24,575-byte chunk of a stored schema document (row 3). No other contract is called |
| 13. Use plain legacy EVM, pinned to an EVM version every target chain runs | EOF is stagnant; `SELFDESTRUCT` is deprecated | `cancun`, no `SELFDESTRUCT` ([development.md](development.md#toolchain)) |
| 14. Check the factory before a deterministic deployment | Presigned factory installs fail under EIP-8037 | The deploy script checks the deployer's code hash and stops with `DeployerCodeMismatch` |
| 15. Leave a way forward | Without a proxy, a bug stays | Freeze and successor ([design.md](design.md#freeze-and-successor)) |
| 16. Test on the public network that runs the next fork, with gas limits from `eth_estimateGas` | Local tools lag the fork | Deployed and published on Sepolia under Glamsterdam ([sepolia-registries.md](sepolia-registries.md)) |

The Ethereum Foundation lists eight assumptions that EIP-8037 and EIP-8038 break, with red flags
and fixes, at [glamsterdam-gas-invariants](https://github.com/ethereum/glamsterdam-gas-invariants).
Read it before you deploy any contract under these rules.

## Options not built

Two changes would cut the cost of a version further. Neither is built, and either one changes the
storage layout, so it needs an agreed issue first ([CONTRIBUTING.md](../CONTRIBUTING.md)):

- Make the content hash equal to the CID's digest. When a version's content hash is SHA-256
  over the same bytes as a raw-block CID, the CID's digest repeats the content digest. A flag in
  the packed word would replace the CID's word: 3 words per version instead of 4, about 110,000
  gas less per version at Glamsterdam, from EIP-8037's constants. Readers would lose the
  separate Keccak-256 check.
- Keep labels out of state. A 55-byte label added 332,404 gas per new subject on Sepolia, the
  difference between the two new-subject rows in [gas.md](gas.md#under-glamsterdam). The label
  stays in the `RecordPublished` event either way; in state it lets an ordinary node show a
  title for every version after history expiry.

Not done outside the contract: archiving each release's logs and the registry's state on
Arweave, so the record does not depend on someone else's archive node.

## What was not tested

- No deletion and no schema document larger than 21,984 bytes has been sent under the
  Glamsterdam rules. Their figures come from the EIPs' constants.
- No Foundry release implements the Glamsterdam rules, so the test suite runs under Osaka only.
- The Glamsterdam rules can still change. The fork was paused on 6 November 2026 over EIP-8037
  and EIP-8038, and two drafts, [pull request 12637](https://github.com/ethereum/EIPs/pull/12637)
  and [pull request 12638](https://github.com/ethereum/EIPs/pull/12638), propose keeping old
  costs for existing contracts.
- The rules above are checked against this contract by reading it. They prove nothing about
  another contract.
