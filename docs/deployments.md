# Deployments

The 6529 Network Museum's catalog is on Ethereum mainnet, in one registry of release `v1.0.0`.
Its release 1, sealed on 11 December 2026, holds the whole catalog under the draft provenance
profile V1.3: 3,676 records, one for each subject, each at version 1
([Ethereum mainnet Museum registry](#ethereum-mainnet-museum-registry)).

The same catalog is on one Sepolia test registry of `v1.0.0-beta.3`, with the same code, in
sixteen releases of the draft profile V1.2. Release 1, sealed on 4 December 2026, holds the whole
catalog: 3,467 records, each at version 1. [Releases 2 to 4](#release-2), all sealed on 5 December
2026, hold 206, 728 and 13 records: later versions of the subjects that changed, and 9 new subjects.
[Releases 5 to 9](#release-5), all sealed on 6 December 2026, hold 64, 65, 26, 14 and 21 records:
later versions, and 3 new subjects. [Releases 10 to 13](#release-10), all sealed on 7 December 2026,
hold 82, 28, 25 and 2 records: later versions, and 37 new subjects.
[Releases 14 and 15](#release-14), both sealed on 8 December 2026, hold 2 and 1 records: later
versions of a Network decision and of its Wave status reading, and of the Museum's Chromie Squiggle
essay. [Release 16](#release-16), sealed on 10 December 2026, holds 725 records. They add the
history of RAW DAO, a DAO of collectors and photographers, to The Assembly Collection's texts, and
file the collection's 160 work entries again as 160 new `catalogue_entry` subjects. Nothing here is
audited.

Demo: [6529.io/museum/network](https://6529.io/museum/network) is a Sepolia test preview with a
registry reader and record verifier of its own. It copies the toolkit's code for the file index,
CID parsing and the IIIF, LIDO and Linked Art exports. The 6529.io server builds the pages from
records it has checked against the chain. The visitor's browser checks each image against the
release's file index before showing it, and checks each subject's current version against the
chain when the visitor presses Verify. Since 5 December 2026 the page reads the Sepolia registry.
On 7 December 2026 its `version` meta tag named
[`6529seize-frontend` commit `db40c97`](https://github.com/6529-Collections/6529seize-frontend/blob/db40c97ff9adb2331ecfa5716ebf260705740f07/lib/museum/onchain/constants.ts),
whose reader names the Sepolia registry. At 19:08 UTC on 10 December 2026, after release 16, the
tag named
[`6529seize-frontend` commit `ea573de`](https://github.com/6529-Collections/6529seize-frontend/blob/ea573de63ef5a2e13806873af18fec0410762352/lib/museum/onchain/constants.ts),
whose reader names the same registry. The page's Verify then read "Verified 3,676 of 3,676 records
in 12 seconds", one record for each subject.

The content both registries point to is pinned on one service, 6529's IPFS node. The registries'
hashes check a copy found anywhere else, but no copy is held outside 6529 yet, so the content stays
fetchable only while that service keeps it.

## Ethereum mainnet Museum registry

| | |
| --- | --- |
| Chain | Ethereum mainnet, chain ID 1 |
| Registry | [`0x03412407fB9B9c38fFBA1046712a6d8cd9D52707`](https://eth.blockscout.com/address/0x03412407fB9B9c38fFBA1046712a6d8cd9D52707) |
| Owner | 1-of-1 Safe v1.5.0 [`0x10edE0205ce1b09271a269cD562722c513CB1e6F`](https://eth.blockscout.com/address/0x10edE0205ce1b09271a269cD562722c513CB1e6F): one owner and a threshold of 1, so one signer controls the registry |
| Publisher | [`0xf818498eC7067363E44831d3BC3a8560778D4bb1`](https://eth.blockscout.com/address/0xf818498eC7067363E44831d3BC3a8560778D4bb1), a key the Safe approved with `setPublisher`. It can open releases, publish versions to them and seal them, and nothing else. |
| Source | release `v1.0.0`, commit `9874d94`, which has the code of `v1.0.0-beta.3`: the runtime and creation code hashes in [`ProvenanceRegistry.code.json`](../test/snapshots/ProvenanceRegistry.code.json), `0x8db79d74b0818f766048928187d7d186a7688f0e1c3494bc6db122830207b958` (23,573 bytes) and `0x8122d59ae0291703e9dedcd72b949a77145bc68e56cad8e16f5f69a8344441ed` (24,014 bytes) |
| Source verification | [Sourcify, exact match](https://repo.sourcify.dev/1/0x03412407fB9B9c38fFBA1046712a6d8cd9D52707) of the creation and runtime code; [Blockscout, verified](https://eth.blockscout.com/address/0x03412407fB9B9c38fFBA1046712a6d8cd9D52707?tab=contract); Etherscan: not verified |
| Salt | `keccak256("6529networkmuseum.mainnet.v1.0.0")`, `0x22067f963c6f1245a1ec6a0d7986216df65e441521f7243af348fb9f1c7383dc` |
| Init code hash | `0x7a8f63c0e9fe3b4f2ab5301e8c9c9735580aaae228e02da675ae3e17d120a6f8`, for this owner |
| Deployer | the publisher key, through the CREATE2 factory `0x4e59b44847b379578588920cA78FbF26c0B4956C` |

The deployment transaction sent the CREATE2 factory this salt, then the 24,014 bytes of creation
code, then the Safe as the owner word, and the registry is at the address they give. The
constructor made the Safe the owner. On 12 December 2026 the registry's code hashed to the runtime
hash above. `owner()` was the Safe, `pendingOwner()` the zero address, `frozen()` false and
`successor()` the zero address. `supportsInterface` answered true for `0x01ffc9a7` (ERC-165) and
`0xbaf53c64` (`IProvenanceRegistry`), and false for `0xffffffff`.

### How it was deployed and published

The Museum's own release tool sent the deployment and release 1, not
[`Deploy.s.sol`](../script/Deploy.s.sol), and this repository holds no release record for it. The
chain shows the transactions. How the tool was run is the operator's statement.

The publisher key sent the deployment. The Safe then sent one transaction, a batch of 22 calls: 3
canonicalizations, 9 record types, the 9 schemas of profile V1.3, and `setPublisher` for the key.
The key then opened release 1, published its 3,676 records in 47 transactions of 11 to 82 records,
and sealed it with an expected count of 3,676. By the operator's statement, before it sent anything
the tool read the 7,356 items release 1 writes: each record's payload and label, the manifest, the
file index, the call data and the Safe's batch. None names Sepolia.

### What the mainnet registry holds

Release 1 is the Museum's catalog at Museum commit `f27c987`: every subject the catalog publishes,
at its state at that commit, as version 1 under profile V1.3. The mainnet record starts here. Its
declaration names no predecessor, and the earlier versions on Sepolia stay there.

- The profile's registrations: the canonicalizations `RFC8785_JCS`, `RAW_BYTES_LF` and
  `RAW_BYTES`, the 9 record types, and the 9 `PRV_*_V1.3` schemas.
- Release 1, sealed with 3,676 records, each with the revision reason `initial`: the registry
  declaration, 1,441 relations, 824 entities, 760 documents, 282 observations, 198 rights
  statements, 113 events and 57 decisions. 3,460 have the status `active`, 206 `superseded` and
  10 `withdrawn`. The payloads come to 16,746,391 bytes.
- The release header. The manifest is
  `bafybeia24vcgvvgzfofl7qobout52tq36vd5hbhnvfrfs37raniajbizhy`, a 1,168,503-byte JCS document
  (Keccak-256 `0xeb7a055b433e0559081435100fb1cc0c41c131d6b8751cfff1f962d025ef92f1`, the digest the
  header holds). The source commit is `f27c98700c154a17a06322733e4d49fc67d5b5e2`.
- The file index, named in the header's `rootCid`:
  `bafybeidvdyo6hx6ddviruvncyygdq26lpxrpbfaobbogvwv4ccstwpeiha`. It maps 6,805 paths to their
  `sha256`, size and IPFS `cid`, 420,076,622 bytes counted path by path, and names 6,559 distinct
  CIDs. The index is 1,650,737 bytes, a UnixFS file under a dag-pb root with raw leaves and 1 MiB
  chunks.

### Mainnet transactions

| Step | Block | Transaction | Gas used |
| --- | ---: | --- | ---: |
| Deploy the registry | 26,609,074 | `0xe320dd5bf7d7934d34d1b70e45d1617cfc96af432ffd9587e62f8dc7e7948936` | 5,237,447 |
| Safe: 21 registrations and `setPublisher` | 26,609,936 | `0xb9099f29667697f13f483324727d73a7d7fd1004e4c6a2ef2f26fd545097289c` | 3,082,982 |
| Open release 1 | 26,609,937 | `0xb3b28f5d5d1317f035a41aab84ee0d4f8c3e540d05378894453b87016346cb69` | 382,169 |
| Records 1 to 81 | 26,609,939 | `0xb9fefce572b51b0a5e2fb094c5eae4257a218af7e29d554948d0c7543fc2540c` | 14,584,428 |
| Records 3,666 to 3,676 | 26,610,014 | `0xf26b3ac1a5093261a3183e457fc47ba48542a194a7eba6ec5ac520dd4cbdf1e2` | 2,036,987 |
| Seal release 1 | 26,610,016 | `0xc43646565211cadfe447775a1c4aa557a2dc33874166407568736c1cd13cbadb` | 68,508 |

The deployment was mined at 19:29:35 UTC on 11 December 2026, and the Safe's transaction, Safe
nonce 0, at 22:23:11 UTC. The key opened release 1 at 22:23:23 UTC and sealed it at 22:39:11 UTC,
in blocks 26,609,937 to 26,610,016. With the deployment, the key sent 50 transactions, nonces 0 to
49, which an explorer lists under its address. They used 679,820,790 gas and cost 0.124613 ETH, at
0.106 to 0.239 gwei. The largest publish transaction used 14,764,672 gas, under the cap of
16,777,216 per transaction (EIP-7825).

### How to check the mainnet registry

```bash
RPC_URL=https://ethereum-rpc.publicnode.com
REGISTRY=0x03412407fB9B9c38fFBA1046712a6d8cd9D52707
cast receipt 0xe320dd5bf7d7934d34d1b70e45d1617cfc96af432ffd9587e62f8dc7e7948936 status --rpc-url $RPC_URL
cast code $REGISTRY --rpc-url $RPC_URL | cast keccak
cast call $REGISTRY "owner()(address)" --rpc-url $RPC_URL
cast call $REGISTRY "pendingOwner()(address)" --rpc-url $RPC_URL
cast call $REGISTRY "isPublisher(address)(bool)" 0xf818498eC7067363E44831d3BC3a8560778D4bb1 --rpc-url $RPC_URL
```

On 12 December 2026 they printed `true`, the runtime code hash
`0x8db79d74b0818f766048928187d7d186a7688f0e1c3494bc6db122830207b958`, the Safe, the zero address
and `true`. Read release 1's header:

```bash
cast call $REGISTRY "getRelease(uint32)((uint32,bool,uint40,uint40,uint32,uint32,address,address,bytes,(uint16,bytes32,bytes32),bytes,bytes32,bytes20,string))" 1 --rpc-url $RPC_URL
```

```text
(1, true, 1797027803 [1.797e9], 1797028751 [1.797e9], 1, 3676, 0xf818498eC7067363E44831d3BC3a8560778D4bb1, 0xf818498eC7067363E44831d3BC3a8560778D4bb1, 0x017012201ae5446ad4d92b8abfc1c17527dd4e1bf547d384eda962596ff103500485193e, (1, 0xeb7a055b433e0559081435100fb1cc0c41c131d6b8751cfff1f962d025ef92f1, 0x886c7c89c308c459ca8a626e0ef36a5ea9f4c7a7b56aaf86c71a2ddf3b4f9044), 0x01701220751e1de3dfc31d511a55a2c60c386bcb7de2f0940e085c6adabc10a53b3c8838, 0x0000000000000000000000000000000000000000000000000000000000000000, 0xf27c98700c154a17a06322733e4d49fc67d5b5e2, "6529 Network Museum catalog 6529NM-PUBCAT-f27c987, profile V1.3, release 1")
```

The release is sealed, starts at sequence 1 and holds 3,676 records. The publisher key opened and
sealed it. The two CIDs are in binary: `0x017012201ae5…` is the manifest's `bafybeia24…`, and
`0x01701220751e…` is the file index's `bafybeidvd…`. The Arweave ID is zero.

To check the whole release, run the toolkit's verify script with the chain ID and a mainnet
endpoint. It checks the same things as for the [Sepolia registry](#how-to-check-it):

```bash
git clone --branch v0.7.4 https://github.com/6529-Collections/6529-provenance-app.git
cd 6529-provenance-app
pnpm install --frozen-lockfile
pnpm build
CHAIN_ID=1 RPC_URL=https://ethereum-rpc.publicnode.com REGISTRY=0x03412407fB9B9c38fFBA1046712a6d8cd9D52707 RELEASE=1 node examples/verify-release.mjs --files
```

On 12 December 2026 it printed:

```text
registry 0x03412407fB9B9c38fFBA1046712a6d8cd9D52707 at block 26613536: build v1.0.0-beta.3
releases: 1; checking release 1 only
release 1: 3676 records, sealed true, manifest bafybeia24vcgvvgzfofl7qobout52tq36vd5hbhnvfrfs37raniajbizhy
manifest: committed true, header CID match, reconciled true, 3676 member rows, 3676 matching locators, 0 problems
versions: 3676 of 3676 match their digest, canonical form and CID
pairs: 3676 of 3676 use the hash algorithm their canonicalization page names; manifest named
index: verified (dag-pb CIDv1, raw leaves, 1 MiB chunks, 1650737 bytes, RFC 8785)
files: 6805 of 6805 match their size, SHA-256 and CID (420076622 bytes)
OK: release 1 checked, of the registry's 1
```

The toolkit's list of builds names this code hash `v1.0.0-beta.3`, the first tag with this code;
`v1.0.0` has the same bytes.

## Sepolia Museum registry

| | |
| --- | --- |
| Chain | Sepolia, chain ID 11155111, which runs the Glamsterdam rules |
| Registry | [`0xD21b24aE64D82685B0752db11Fe6af473999A55C`](https://eth-sepolia.blockscout.com/address/0xD21b24aE64D82685B0752db11Fe6af473999A55C) |
| Owner | 2-of-3 Safe v1.4.1 [`0x87BD1Be4FbDEf9251C318b4870542217AA2AdB68`](https://eth-sepolia.blockscout.com/address/0x87BD1Be4FbDEf9251C318b4870542217AA2AdB68), owners `0x56ec02E81f5Cd36E49cA5382A5f55a00A4906F94`, `0xd4957eFe0D658A945D33e2D285D7ef103C3669de` and `0xe98BA252eA2f4cF9a4F16De84930b9E7Ec205553`, all throwaway Sepolia test keys |
| Source | release `v1.0.0-beta.3`, commit `943a3e7`: the runtime and creation code hashes in [`ProvenanceRegistry.code.json`](../test/snapshots/ProvenanceRegistry.code.json), `0x8db79d74b0818f766048928187d7d186a7688f0e1c3494bc6db122830207b958` (23,573 bytes) and `0x8122d59ae0291703e9dedcd72b949a77145bc68e56cad8e16f5f69a8344441ed` (24,014 bytes) |
| Source verification | [Sourcify, exact match](https://repo.sourcify.dev/11155111/0xD21b24aE64D82685B0752db11Fe6af473999A55C) of the creation and runtime code; [Blockscout, verified](https://eth-sepolia.blockscout.com/address/0xD21b24aE64D82685B0752db11Fe6af473999A55C?tab=contract); Etherscan: not verified |
| Salt | `keccak256("6529networkmuseum.sepolia.v1.0.0-beta.3")`, `0xf81df43f775e5d5dec885c50fe6aa8e30455bcde11eba1e2896f7fddd5785c08` |
| Init code hash | `0xc506ec0fa61efb502a191d8069252927435226715dbb6ca890a0a04ee74fb9b6`, for this owner |
| Deployer | `0x26A3f4505145b5E6164260cc868e50ddd9863697`, a shared 6529 test key with no power over the registry |
| Release record | [`sepolia-v1.0.0-beta.3.json`](../deployments/sepolia-v1.0.0-beta.3.json) |

The chain shows the deployment's inputs and result. The deployment transaction sent the CREATE2
factory this salt, then the tag's 24,014 bytes of creation code, then the Safe as the owner word,
and the registry is at the address they give. At the deployment block, 12,271,232, the registry's
code hashed to the runtime hash above, `owner()` was the Safe and `pendingOwner()` was the zero
address. The constructor made the Safe the owner, so no ownership transfer followed.
`supportsInterface` answered true for `0x01ffc9a7` (ERC-165) and `0xbaf53c64`
(`IProvenanceRegistry`), and false for `0xffffffff`.

### How it was deployed

How the deployment was run is the operator's statement, in the release record, and the chain
cannot confirm it. By that record, [`Deploy.s.sol`](../script/Deploy.s.sol) ran from a clean clone
of the tag with all four approvals set and `PROVENANCE_TEST_NETWORK` unset, and the deployment was
sent with `--skip-simulation --gas-estimate-multiplier 110` ([deploying.md](deploying.md#5-deploy)
gives the reason). The values that
[step 3](deploying.md#3-have-a-second-person-recompute-the-values) asks a second person to
recompute were recomputed by the operator, in two clean clones of the tag on the machine that
deployed. Both gave the commit, code hashes, init code hash and address above. No second person,
and no second machine, recomputed them.

### What it holds

Release 1 is the Museum's catalog at Museum commit `fd33769`: every subject the catalog publishes,
at its state at that commit, as version 1. A reader of the registry takes each subject's newest
version across releases 1 to 16. The earlier versions of the subjects release 1 carries, and the
corrections between them, stay on the beta.1 registry, which this registry's declaration names as
its predecessor.

- The profile's registrations: the canonicalizations `RFC8785_JCS`, `RAW_BYTES_LF` and
  `RAW_BYTES`, the 9 record types, and the 9 `PRV_*_V1.2` schemas. Each schema is registered by
  the Keccak-256 and raw CID of its RFC 8785 document, and each ID, digest and CID equals the
  toolkit's `profile/profile.json` at `v0.5.2` and `v0.5.3`. No schema document is stored
  on-chain. Release 1 uses 8 of the record types; `PRV_ATTESTATION` and its schema are registered
  and unused.
- Release 1, sealed with 3,467 records under profile V1.2: the registry declaration, 1,438
  relations, 824 entities, 596 documents, 242 observations, 198 rights statements, 112 events and
  56 decisions. 3,411 have the status `active`, 46 `superseded` and 10 `withdrawn`. The payloads
  come to 16,264,746 bytes.
  - 3,446 have the revision reason `migration`. Each of their subjects is one of the 3,447 the
    beta.1 registry holds, with the same subject ID, and starts here at version 1. By its revision
    summary, 2,627 restate the subject's newest version there unchanged. The other 819 carry a
    later state of the catalog, and the summary names the change since: 804 updates and 15
    corrections.
  - 21 are `initial`: the new registry declaration, and 20 subjects the beta.1 registry never held.
- The registry declaration, sequence 1, CID
  `bafkreigbekyf6igffyhmfrg46zvu7fa3zzacm3dmpzlm3buh2xroxbjctu`. Its `body.registry` names this
  registry and its `body.predecessor` names
  `eip155:11155111:0x10e1c00d13c9281d9aed0c8581c41fea95c2bc03`, the beta.1 registry. The manifest
  names the same predecessor, and no other payload names the beta.1 registry.
- The release header. The manifest is
  `bafkreibkdkrqpa5xx75jsecbeaxfilqqlmqzsfgpbcdqobmjhzw75g3foe`, a 1,046,213-byte JCS document
  (Keccak-256 `0xf458a5d2bf2cf8a76702b5777ec99225494d823c2efe7928cbc4ab49e8f2fb3e`, the digest the
  header holds). It lists each record's local ID, record type, subject ID, version, digest and CID.
  The source commit is `fd33769fcba051c42bc8bbd54112de08b257f08b`, and the label is "6529 Network
  Museum catalog 6529NM-PUBCAT-fd33769, profile V1.2, release 1".
- The file index, named in the header's `rootCid`:
  `bafybeicob66bgwvu4hnaked6mr7qik267egvmpnkolpqbxgv74yypu4feq`. It maps 6,372 paths to their
  `sha256`, size and IPFS `cid`, 403,328,091 bytes counted path by path. 248 paths hold the same
  bytes as another path, so the index names 6,124 distinct CIDs. The index is 1,541,483 bytes,
  too large for one raw block of at most 1 MiB. It is a UnixFS file under a dag-pb root, with raw
  leaves and 1 MiB chunks, the layout the profile's
  [file-index.md](https://github.com/6529-Collections/6529-provenance-app/blob/main/profile/docs/file-index.md)
  gives for a large index.

Release 1's payloads name the Museum's files by the IPFS CID of their exact bytes, as `ipfs://`
URIs or in `cid` fields. One payload also cites a file as `https://media.6529.io/ipfs/` followed by
its CID, an address on 6529's IPFS gateway. The payloads name no GitHub address: no payload, and
neither the manifest nor the file index, contains `github.com` or `githubusercontent.com`.

3,356 of the 3,467 payloads name at least one file of the release's file index. The other 111 name
no file: 90 events (58 transfers, 23 sales and 9 mints), 12 relations, 4 agents, 3 observations, 1
rights statement and the registry declaration. Together the payloads name 3,371 of the index's
6,124 distinct CIDs. The index alone names the other 2,753, files no payload cites, most of them
evidence files, record files and media.

The payloads also name 118 CIDs outside the index. 6 are folders of Museum files on 6529's IPFS
node. The other 112 are the metadata, media and licence files of the works' tokens, at the
addresses the token contracts and their metadata give. Sources outside IPFS, such as Getty
vocabulary terms, Wikidata items and token pages, are named by their `https` addresses.

By the operator's record, 6529's IPFS service pins the 3,467 payloads, the manifest, the file
index and its 6,372 files, and each was read back and matched its CID. The 9 schema documents and
3 canonicalization pages have the same CIDs as on the beta.1 registry, and 6529's IPFS gateway
served all 12 on 4 December 2026.

### Transactions

| Step | Block | Transaction | Gas used |
| --- | ---: | --- | ---: |
| Deploy the registry | 12,271,232 | `0x19d4e17534d670ed35c82a07f8565282c5cfd99447a95b3a44fd322f2a3e4b26` | 37,015,619 |
| Safe: 3 canonicalizations, 9 record types and 4 schemas | 12,271,332 | `0x4bef87e15ffe486bd800feae5b684b279d195efa811fa3b4ab0f31ed6f054954` | 9,063,387 |
| Safe: 5 schemas | 12,271,333 | `0x15641d9a70d247f3f2ff99c24ed3af122b67f4a6fb3367396cd3f9e2511c7ffb` | 4,579,534 |
| Safe: open release 1, records 1 to 41 | 12,271,335 | `0xaf277940821da5dfe2a7620c51620206a81d8eaf71aca06ce0445ebb0d90154d` | 35,276,778 |
| Safe: records 3,462 to 3,467, seal release 1 | 12,271,496 | `0xb92df4ebfdcd160fa0a8940cf6fc0b2a08800afea1b77a21f251807656921db1` | 5,665,847 |

The deployment was mined at 18:55:36 UTC on 4 December 2026. The deployer sent it with a gas limit
of 41,041,617. The Safe then sent 83 transactions, at Safe nonces 138 to 220, in blocks 12,271,332 to
12,271,496 (19:16:36 to 19:53:48 UTC). 2 carried the 21 registrations, and 81 carried release 1's
3,467 records, 6 to 45 per transaction. The 83 used 2,873,229,458 gas, and 2,910,245,077 with the
deployment. Each is an `execTransaction` to MultiSendCallOnly v1.4.1 with `safeTxGas` 0, which the
deployer key submitted after two of the Safe's owners signed. By the operator's record, each
transaction's gas limit was Forge's estimate plus 30%. The release record lists all 83 with their
blocks, gas and record ranges.

### How to check it

The reads below name a past block, so they need an endpoint that keeps that block's state. On
4 December 2026 Tenderly's public gateway, `https://sepolia.gateway.tenderly.co`, answered each
of them. PublicNode's public endpoint, `https://ethereum-sepolia-rpc.publicnode.com`, answered some
reads at the deployment block and refused others, with `Archive requests require a personal token`
or `historical state ... is not available`. `cast codehash` at the deployment block failed on both
(`distance to target block exceeds maximum proof window`), so the commands hash the code instead.

```bash
RPC_URL=https://sepolia.gateway.tenderly.co
REGISTRY=0xD21b24aE64D82685B0752db11Fe6af473999A55C
cast receipt 0x19d4e17534d670ed35c82a07f8565282c5cfd99447a95b3a44fd322f2a3e4b26 status --rpc-url $RPC_URL
cast call $REGISTRY "owner()(address)" --block 12271232 --rpc-url $RPC_URL
cast call $REGISTRY "pendingOwner()(address)" --block 12271232 --rpc-url $RPC_URL
cast code $REGISTRY --block 12271232 --rpc-url $RPC_URL | cast keccak
```

They print `true`, the Safe, the zero address and the runtime code hash
`0x8db79d74b0818f766048928187d7d186a7688f0e1c3494bc6db122830207b958`. When the endpoint has
dropped the block's state, `cast code` fails and `cast keccak` prints the hash of empty input,
`0xc5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470`.

Read release 1's header at the block that sealed it:

```bash
cast call $REGISTRY "getRelease(uint32)((uint32,bool,uint40,uint40,uint32,uint32,address,address,bytes,(uint16,bytes32,bytes32),bytes,bytes32,bytes20,string))" 1 --block 12271496 --rpc-url $RPC_URL
```

```text
(1, true, 1796411832 [1.796e9], 1796414028 [1.796e9], 1, 3467, 0x87BD1Be4FbDEf9251C318b4870542217AA2AdB68, 0x87BD1Be4FbDEf9251C318b4870542217AA2AdB68, 0x015512202a1aa30783b7bffa991041202e542e105b219914cf08870705893e6dfe9b6571, (1, 0xf458a5d2bf2cf8a76702b5777ec99225494d823c2efe7928cbc4ab49e8f2fb3e, 0x886c7c89c308c459ca8a626e0ef36a5ea9f4c7a7b56aaf86c71a2ddf3b4f9044), 0x017012204e0fbc135ab4e1da05107e647f042b5ef90d563daa72df00dcd5ff3187d38524, 0x0000000000000000000000000000000000000000000000000000000000000000, 0xfd33769fcba051c42bc8bbd54112de08b257f08b, "6529 Network Museum catalog 6529NM-PUBCAT-fd33769, profile V1.2, release 1")
```

The release is sealed, starts at sequence 1 and holds 3,467 records. The Safe opened it at
19:17:12 UTC and sealed it at 19:53:48 UTC. The two CIDs are in binary: `0x01551220…` is the
manifest's `bafkreibkdk…`, and `0x01701220…` is the file index's `bafybeicob…`.

To check the whole release, run the toolkit's verify script. It reconciles the manifest with the
release, and fetches every version by its own CID to check it against its digest, canonical form
and CID. It then fetches the file index and checks every file it lists by size, SHA-256 and CID.
It trusts the endpoint for what the chain holds; your own node takes the endpoint out of what you
trust.

```bash
git clone --branch v0.5.3 https://github.com/6529-Collections/6529-provenance-app.git
cd 6529-provenance-app
pnpm install --frozen-lockfile
pnpm build
SEPOLIA_RPC_URL=https://sepolia.gateway.tenderly.co REGISTRY=0xD21b24aE64D82685B0752db11Fe6af473999A55C RELEASE=1 BLOCK=12271496 node examples/verify-release.mjs --files
```

On 4 December 2026 it printed:

```text
registry 0xD21b24aE64D82685B0752db11Fe6af473999A55C at block 12271496: build v1.0.0-beta.3
release 1: 3467 records, sealed true, manifest bafkreibkdkrqpa5xx75jsecbeaxfilqqlmqzsfgpbcdqobmjhzw75g3foe
manifest: committed true, header CID match, reconciled true, 3467 member rows, 3467 matching locators, 0 problems
versions: 3467 of 3467 match their digest, canonical form and CID
pairs: 3467 of 3467 use the hash algorithm their canonicalization page names; manifest named
index: verified (dag-pb CIDv1, raw leaves, 1 MiB chunks, 1541483 bytes, RFC 8785)
files: 6372 of 6372 match their size, SHA-256 and CID (403328091 bytes)
OK
```

Toolkit `v0.5.2` printed the same lines, except `build unknown`: it predates `v1.0.0-beta.3` and
does not know its code hash. Without `BLOCK`, the script reads the finalized block, which any
endpoint serves; a block before 12,271,496 holds release 1 unsealed and part-published. The tooling
that built the batches is not in this repository.

### Release 2

Release 2 is the Museum's catalog at Museum commit `4c7ea4f`, as new versions of the subjects that
changed after release 1. The Safe opened it at 05:18:12 UTC on 5 December 2026 and sealed it at
05:19:12 UTC. It holds 206 records, all `active`: 204 second versions and 2 new subjects at
version 1. By revision reason, 198 are `update`, 6 are `correction` and 2 are `initial`. By record
type, 164 are entities, 29 documents, 12 decisions and 1 event. After it, the registry holds 3,673
versions of 3,469 subjects. No registration was needed.

The revision summaries give each change:

| Records | Change |
| ---: | --- |
| 157 | Works gain the Getty term for photographs, from their medium; 132 of them also gain the term for photographers |
| 15 | Keys and Gates work pages, `DOC-0139` to `DOC-0153`, drop an internal code line |
| 12 | Decisions take the title the Museum's record gives them as their on-chain label |
| 7 | Casey Reas object pages, `DOC-0031` to `DOC-0037`, revise their rights, status and condition lines |
| 6 | Corrections: the acquisition `6529NM-CA-2026-002` and the pages `DOC-0023`, `DOC-0108`, `DOC-0126`, `DOC-0138` and `DOC-0540` state that the Safe paid all sixteen Keys and Gates places, 8 ETH, as the place-10 payment amendment records |
| 6 | Salgado media records, `MED-0054` to `MED-0059`, cite the presentation manifest that approves their display |
| 1 | The founding note, `DOC-0592`, dates its facts |
| 2 | New: the payment event for Keys and Gates place 10, and the amendment's text, `DOC-0594` |

- The manifest is `bafkreicd3e5ywelhvh335aygxr3rguk7hhy54dhoigbqxbgzl53vw36yra`, a 61,640-byte
  JCS document (Keccak-256 `0x6034012456fe318f990dfda4d1ba39e992bfdcf3d0e4e8ce5eb7890f1addba10`).
  The source commit is `4c7ea4f7d952db8f30aa3419003f029aef22844a`, and the label is "6529 Network
  Museum catalog 6529NM-PUBCAT-4c7ea4f, profile V1.2, release 2".
- The file index is `bafybeidqefxeoixewppz52btkazub5nb3yu4ddmvjqit5oqpr2hupt2uye`. It maps 6,375
  paths, 405,057,357 bytes, to 6,127 distinct CIDs, in a 1,542,228-byte index with release 1's
  layout.
- The payloads come to 1,864,638 bytes. By the operator's record, 6529's IPFS service pins them,
  the manifest, the file index and the 45 files whose bytes are new since release 1. 44 of those
  are new bytes at paths release 1 indexed, and 1 is at one of the index's 3 new paths. Each of
  these 253 items was read back and matched its CID.

| Step | Block | Transaction | Gas used |
| --- | ---: | --- | ---: |
| Safe: open release 2, records 1 to 53 | 12,274,032 | `0x22cbeffff7a1c53b3acfc7318eba40a97d027608d895681fbfcacac9f8aff705` | 35,997,404 |
| Safe: records 54 to 112 | 12,274,034 | `0xb9cf4fc861fbe1131b0e16ee4a7714ffc50e061f1ec009fdc620b7b9c250660e` | 35,193,295 |
| Safe: records 113 to 161 | 12,274,035 | `0x24f2614a19047fea3d5748c972860b40d51ff5abdb0ebe31bea5daa106346769` | 35,395,891 |
| Safe: records 162 to 206, seal release 2 | 12,274,037 | `0x52127eea5f968912f4edaaf14955f0cad4803b89a6c9716f6f1f2e90880dc756` | 31,743,368 |

The 4 transactions, at Safe nonces 222 to 225, used 138,329,958 gas and were signed and sent as
release 1's were. Release 2 needs the toolkit at `v0.5.5`. In the clone from
[How to check it](#how-to-check-it):

```bash
git checkout v0.5.5
pnpm install --frozen-lockfile
pnpm build
SEPOLIA_RPC_URL=https://sepolia.gateway.tenderly.co REGISTRY=0xD21b24aE64D82685B0752db11Fe6af473999A55C RELEASE=2 BLOCK=12274048 node examples/verify-release.mjs --files
```

On 5 December 2026 it printed:

```text
registry 0xD21b24aE64D82685B0752db11Fe6af473999A55C at block 12274048: build v1.0.0-beta.3
release 2: 206 records, sealed true, manifest bafkreicd3e5ywelhvh335aygxr3rguk7hhy54dhoigbqxbgzl53vw36yra
manifest: committed true, header CID match, reconciled true, 206 member rows, 206 matching locators, 0 problems
versions: 206 of 206 match their digest, canonical form and CID
pairs: 206 of 206 use the hash algorithm their canonicalization page names; manifest named
index: verified (dag-pb CIDv1, raw leaves, 1 MiB chunks, 1542228 bytes, RFC 8785)
files: 6375 of 6375 match their size, SHA-256 and CID (405057357 bytes)
OK
```

Block 12,274,048 was then the finalized block. At that block, `RELEASE=1` printed `OK` for all
3,467 versions of release 1.

### Release 3

Release 3 is the Museum's catalog at Museum commit `b00e91d`, as new versions of the subjects that
changed after release 2. The Safe opened it at 10:14:24 UTC on 5 December 2026 and sealed it at
10:19:12 UTC. It holds 728 records, all `active` and all with revision reason `update`: 629 second
versions and 99 third versions, and no new subject. By record type, 382 are entities, 182
relations, 160 rights statements and 4 documents. After it, the registry holds 4,401 versions of
3,469 subjects. No registration was needed.

The revision summaries give each change:

| Records | Change |
| ---: | --- |
| 160 | Assembly rights statements name the Museum's display rule in words, in place of its identifier |
| 108 | Assembly object records take the same wording; 7 also reword their date notes |
| 108 | Assembly works cite their revised object records; 7 reword their date notes, and `W-0194` and `W-0195` add where their titles come from |
| 166 | Media records cite the revised rights statements by their new CIDs |
| 182 | Relations, 108 `created_by` and 74 `member_of`, cite the revised records |
| 4 | Documents `DOC-0135`, `DOC-0172` and two Keys and Gates media amendments take titles in words |

- The manifest is `bafkreiespbxejp3cavzy57f7xxsfoczurxmqzxkz7ls7axk7ifehlvnp5m`, a 219,725-byte
  JCS document (Keccak-256 `0xd7ebb374c994dfb958c93bb44b814160296237de0970a615ab6a9e4aabab186b`).
  The source commit is `b00e91d83c6ccd78259ff5bcf909799c999c5347`, and the label is "6529 Network
  Museum catalog 6529NM-PUBCAT-b00e91d, profile V1.2, release 3".
- The file index is `bafybeiaztpseatzsfhnxjlul4wm7xn64bqmzv6j46aippilquj3effwakq`. It maps 6,380
  paths, 405,110,382 bytes, to 6,132 distinct CIDs, in a 1,543,549-byte index with release 1's
  layout.
- The payloads come to 5,292,914 bytes. By the operator's record, 6529's IPFS service pins them,
  the manifest, the file index and the 425 files whose bytes are new since release 2. 424 of those
  are new bytes at paths release 2 indexed, and 1 is at one of the index's 5 new paths. Each of
  these 1,155 items was read back and matched its CID.

| Step | Block | Transaction | Gas used |
| --- | ---: | --- | ---: |
| Safe: open release 3, records 1 to 47 | 12,275,342 | `0xd8fcd5ab22374034508b76aca6c480ff28f6b1fe57af56fc7c5caec23b281cb9` | 35,451,781 |
| Safe: records 48 to 97 | 12,275,344 | `0xe2962b10e77d336017dc4046e48d8afb6652bc1b9e1825e382e6eee4fc412f0a` | 36,093,405 |
| Safe: records 98 to 150 | 12,275,346 | `0xed04c9bc165e24c9d4f49a8eaab5c74c90015055585b1feb319b47a608033e0d` | 35,427,664 |
| Safe: records 151 to 207 | 12,275,348 | `0xecb26ce046cd64867a52d193328b30321ebf7e6d2a392f8321e2762695ea6012` | 35,786,889 |
| Safe: records 208 to 266 | 12,275,350 | `0x6858682e0ee6142a0a192b155a32bc4e9efb0d33c342a9ca524705c77fec9e1b` | 35,634,892 |
| Safe: records 267 to 324 | 12,275,352 | `0x10bfd7528416df18df41767a002feaa7a79f9a9add9752bc51e72355b65671b4` | 35,601,275 |
| Safe: records 325 to 384 | 12,275,354 | `0x55daa35dbb1bf05680495ad937b887055056de136a06c5627122093870765e42` | 35,343,150 |
| Safe: records 385 to 444 | 12,275,356 | `0x122aad0b944a92ed048534622840c7e7dae2c651888673efc8750301ef440043` | 35,338,946 |
| Safe: records 445 to 504 | 12,275,359 | `0x38662fb446746c6433494215bcebcf2394d89ca8e8cf94cf8c4c7937454486dd` | 35,338,850 |
| Safe: records 505 to 564 | 12,275,360 | `0x5cf496c5989903fa7d39ef662af9624827d8614126a7ce7114e887997e14a2e9` | 35,338,946 |
| Safe: records 565 to 624 | 12,275,362 | `0xbe6f670c773096267433fede521267f8a65ad884d4179869309379550836f03d` | 35,346,062 |
| Safe: records 625 to 684 | 12,275,364 | `0x286188cb4296c27b32a09bd543cefaadbe97fe2ea547be68bc722d64d95c3aeb` | 35,346,038 |
| Safe: records 685 to 728, seal release 3 | 12,275,366 | `0xa207c992c165ac66f2ffadb9a86281e80415965832f0a1f50ab602ec149d6b3d` | 26,970,671 |

The 13 transactions, at Safe nonces 226 to 238, used 453,018,569 gas and were signed and sent as
releases 1 and 2 were. With the toolkit at `v0.5.5`, set up as for [Release 2](#release-2):

```bash
SEPOLIA_RPC_URL=https://sepolia.gateway.tenderly.co REGISTRY=0xD21b24aE64D82685B0752db11Fe6af473999A55C RELEASE=3 BLOCK=12275379 node examples/verify-release.mjs --files
```

On 5 December 2026 it printed:

```text
registry 0xD21b24aE64D82685B0752db11Fe6af473999A55C at block 12275379: build v1.0.0-beta.3
release 3: 728 records, sealed true, manifest bafkreiespbxejp3cavzy57f7xxsfoczurxmqzxkz7ls7axk7ifehlvnp5m
manifest: committed true, header CID match, reconciled true, 728 member rows, 728 matching locators, 0 problems
versions: 728 of 728 match their digest, canonical form and CID
pairs: 728 of 728 use the hash algorithm their canonicalization page names; manifest named
index: verified (dag-pb CIDv1, raw leaves, 1 MiB chunks, 1543549 bytes, RFC 8785)
files: 6380 of 6380 match their size, SHA-256 and CID (405110382 bytes)
OK
```

Block 12,275,379 was then the finalized block. At that block, `RELEASE=2` and `RELEASE=1` printed
`OK` for all 206 and all 3,467 versions.

### Release 4

Release 4 is the Museum's catalog at Museum commit `d5123a4`, which records RegularDad's signed
Statement of Purchasing Agent for Chromie Squiggle #6529 (accession lot `6529NM.2026.006`). The Safe
opened and sealed it at 19:13:36 UTC on 5 December 2026, in one Safe transaction. It holds 13
records, all `active`: 7 new subjects at version 1 (`initial`) and 6 second versions (`update`). By
record type, 5 are documents, 4 relations, 2 observations, 1 decision and 1 entity. After it, the
registry holds 4,414 versions of 3,476 subjects. No registration was needed.

| Records | Change |
| ---: | --- |
| 1 | The signed statement's exact text, `6529NM.2026.006.STMT-02` |
| 1 | The check of its EIP-191 signature, `STMT-02.SIG-01` |
| 3 | Bindings of the statement to the three transactions it names: the Museum Safe's funding transfer (`FUNDS.02`), the purchase (`SALE.01`) and the Museum's receipt (`RECEIPT.01`), `STMT-02.BIND.001` to `.003` |
| 1 | The amendment that records the statement, `6529NM.2026.006.STMT-AMD-02` |
| 1 | The second-review count, `6529NM-REVIEW-d5123a495eb2` |
| 4 | The lot's pages that cite the statement, `DOC-0218`, `DOC-0221`, `DOC-0224` and `DOC-0226` |
| 2 | The acquisition `6529NM-CA-2026-008` and the relation `6529NM-REL-0402`, which cite a revised page by its CID |

- The manifest is `bafkreiap36w64wvbuxg32lwos3a4ayecj6w5iuxew4chb5fqytm7fvoptu`, a 4,437-byte JCS
  document (Keccak-256 `0x11b4196dc5c9305ab300b0399165799df8cc2a937a32afecb619ead175f7ce1e`). The
  source commit is `d5123a495eb28e9b8d9221ad5e929e32cd557181`, and the label is "6529 Network
  Museum catalog 6529NM-PUBCAT-d5123a4, profile V1.2, release 4".
- The file index is `bafybeidhotmrmjxexgvpsgzm26mkqnt6e65twtvwnwsbm7m6fss2h7lq7i`. It maps 6,394
  paths, 405,212,537 bytes, to 6,140 distinct CIDs, in a 1,546,898-byte index with release 1's
  layout.
- The payloads come to 105,942 bytes. By the operator's record, 6529's IPFS service pins them, the
  manifest, the file index and the 28 files whose bytes are new since release 3. 14 of those are
  new bytes at paths release 3 indexed, and 14 are at the index's 14 new paths. Each of these 43
  items was read back and matched its CID.

| Step | Block | Transaction | Gas used |
| --- | ---: | --- | ---: |
| Safe: open release 4, records 1 to 13, seal release 4 | 12,277,692 | `0xc51234cda3f479d11c59efd3adaeb92d617cfb359cfab606caa535d0cd77f480` | 12,202,728 |

The transaction, at Safe nonce 240, was signed and sent as the earlier releases' were. With the
toolkit at `v0.5.5`, set up as for [Release 2](#release-2):

```bash
SEPOLIA_RPC_URL=https://sepolia.gateway.tenderly.co REGISTRY=0xD21b24aE64D82685B0752db11Fe6af473999A55C RELEASE=4 BLOCK=12277721 node examples/verify-release.mjs --files
```

On 5 December 2026 it printed:

```text
registry 0xD21b24aE64D82685B0752db11Fe6af473999A55C at block 12277721: build v1.0.0-beta.3
release 4: 13 records, sealed true, manifest bafkreiap36w64wvbuxg32lwos3a4ayecj6w5iuxew4chb5fqytm7fvoptu
manifest: committed true, header CID match, reconciled true, 13 member rows, 13 matching locators, 0 problems
versions: 13 of 13 match their digest, canonical form and CID
pairs: 13 of 13 use the hash algorithm their canonicalization page names; manifest named
index: verified (dag-pb CIDv1, raw leaves, 1 MiB chunks, 1546898 bytes, RFC 8785)
files: 6394 of 6394 match their size, SHA-256 and CID (405212537 bytes)
OK
```

Block 12,277,721 was then the finalized block. At that block, `RELEASE=3`, `RELEASE=2` and
`RELEASE=1` printed `OK` for all 728, 206 and 3,467 versions.

### Release 5

Release 5 is the Museum's catalog at Museum commit `100bed7`. It revises the text of three votes
and one essay, and gives new versions to the records that cite them. The Safe opened it at
10:56:12 UTC on 6 December 2026 and sealed it at 10:56:24 UTC, in two Safe transactions. It holds
64 records, all `active` and all `update`: 63 second versions and 1 third version, and no new
subject. By record type, 44 are entities, 8 observations, 6 rights records, 5 decisions and 1
document. After it, the registry holds 4,478 versions of 3,476 subjects. No registration was
needed.

| Records | Change |
| ---: | --- |
| 2 | The gift votes for lots `6529NM.2026.005` and `6529NM.2026.007`, `6529NM-GOV-1344468` and `6529NM-GOV-1623969`, whose text now says what each vote decides |
| 1 | The advance approval of gifts from Art Blocks collections, `6529NM-GOV-1052156`, which now names the Casey Reas acquisition `6529NM-CA-2026-001` with the role `authority` |
| 1 | The essay The Collection in Museum Standards, `6529NM-DOC-0530`, which names 6529.io/museum/network in place of the retired preview address |
| 38 | Records that cite one of the two revised gift votes by the CID of its new bytes: the 36 artists of lot `6529NM.2026.007` and the votes' API observations, `6529NM-GOV-1344468.API-01` and `6529NM-GOV-1623969.API-01` |
| 1 | The research project `6529NM-RP-0005`, which cites the revised essay by its CID |
| 21 | Records of lot `6529NM.2026.005`: the lot, its 6 works, its gift acceptance and accession, and its 6 condition and 6 rights records, which now name a review receipt by its hash alone |

The last 21 changed through the build, not the Museum. They cite the review receipt of the lot's
intake commit, `notes/wip/2026-09-13-salgado-commit-review-receipt.json`, which the Museum no
longer keeps in its tree. The build finds such a file in the commits on its clone's refs. In the
clone release 5 was built from, commit `f3bd0d8`, the last that had the file, was on no ref. So
the build named the receipt by its SHA-256 alone,
`ni:///sha-256;IX9VsNErveV9pXSOqUDQYXZkzleWrYx4uEiWmc3atZ0`, and left its two paths out of the
file index. Release 1's versions give its CID,
`bafkreibbp5k3bujlxxsx3jlur2uubudbozsm4v4wvwghrocis2m43wvvtu`. Both names are for the same
16,217 bytes, which the file indexes of releases 1 to 4 list and 6529's IPFS gateway serves.
[Release 6](#release-6) gives the 21 records the CID again.

- The manifest is `bafkreihjyxjxeh5bqsuzxst62ifilif2dodome7ozbrb7u4z4wzxytkore`, a 19,722-byte
  JCS document (Keccak-256 `0x501aa92db6e3137b7bf10dcbfedafaab3806272e77e34012b7a7050e59a0613a`).
  The source commit is `100bed74c3adcfca4893ee8a7cab07a2c6166970`, and the label is "6529 Network
  Museum catalog 6529NM-PUBCAT-100bed7, profile V1.2, release 5".
- The file index is `bafybeiholcetlt3rf6fs64t3czteouagnbzniagazkl7fs4yzv2nzollr4`. It maps 6,394
  paths, 406,884,007 bytes, to 6,141 distinct CIDs, in a 1,546,845-byte index with release 1's
  layout. Against release 4's index it drops the receipt's 2 paths and adds 2: `SECURITY.md`, and
  release 4's record manifest under `at/d5123a495eb28e9b8d9221ad5e929e32cd557181/`.
- The payloads come to 638,141 bytes. By the operator's record, 6529's IPFS service pins them, the
  manifest, the file index and the 16 files whose bytes are new since release 4: 15 at paths
  release 4 indexed, and `SECURITY.md`. Each of these 82 items was read back and matched its CID.

| Step | Block | Transaction | Gas used |
| --- | ---: | --- | ---: |
| Safe: open release 5, records 1 to 55 | 12,281,858 | `0xf5c5228d06f0ffd39797eebb7ecad10665f1e09a0cf6b973e3a1427e5ce29e45` | 35,521,624 |
| Safe: records 56 to 64, seal release 5 | 12,281,859 | `0xaad5893ecfedb3ac4a274e6592b087092b2d100e71401e9f3e7ff5bc110cdb3a` | 5,746,203 |

The transactions, at Safe nonces 241 and 242, were signed and sent as the earlier releases' were.
With the toolkit at `v0.5.5`, set up as for [Release 2](#release-2):

```bash
SEPOLIA_RPC_URL=https://sepolia.gateway.tenderly.co REGISTRY=0xD21b24aE64D82685B0752db11Fe6af473999A55C RELEASE=5 BLOCK=12281878 node examples/verify-release.mjs --files
```

On 6 December 2026 it printed:

```text
registry 0xD21b24aE64D82685B0752db11Fe6af473999A55C at block 12281878: build v1.0.0-beta.3
release 5: 64 records, sealed true, manifest bafkreihjyxjxeh5bqsuzxst62ifilif2dodome7ozbrb7u4z4wzxytkore
manifest: committed true, header CID match, reconciled true, 64 member rows, 64 matching locators, 0 problems
versions: 64 of 64 match their digest, canonical form and CID
pairs: 64 of 64 use the hash algorithm their canonicalization page names; manifest named
index: verified (dag-pb CIDv1, raw leaves, 1 MiB chunks, 1546845 bytes, RFC 8785)
files: 6394 of 6394 match their size, SHA-256 and CID (406884007 bytes)
OK
```

Block 12,281,878 was then the finalized block. At that block, `RELEASE=4`, `RELEASE=3`,
`RELEASE=2` and `RELEASE=1` printed `OK` for all 13, 728, 206 and 3,467 versions.

### Release 6

Release 6 is the Museum's catalog at Museum commit `2cdd78a`. The Safe opened it at 15:21:48 UTC on
6 December 2026 and sealed it at 15:22:00 UTC, in two Safe transactions. It holds 65 records, all
`active`: 2 new subjects at version 1 (`initial`), and 40 second and 23 third versions (`update`).
By record type, 43 are documents, 7 entities, 7 observations, 6 rights records and 2 decisions.
After it, the registry holds 4,543 versions of 3,478 subjects. No registration was needed.

| Records | Change |
| ---: | --- |
| 42 | Essay-like texts that gain their section on the Museum's Essays page and a one-line summary, in `ext.6529networkmuseum.essay_section` and `ext.6529networkmuseum.summary`: 9 collection essays, 4 guides and 29 research texts |
| 1 | The Museum's statement "The museum of the network", `6529NM-DOC-0595`, a new subject filed under About |
| 1 | The Museum Safe's signers as read on 6 December 2026, `6529NM-SAFE-SIGNERS-20261206`, a new `chain_state` observation: 2 of 7 signers, and every owner and threshold change since the Safe's creation |
| 21 | The records of lot `6529NM.2026.005` that release 5 left naming a review receipt by its hash alone, which now give its CID again |

The build that made release 6 keeps every Museum commit a release needs on a ref of its clone, so a
file that a deleted branch held is found again. The 13 essays whose text changed after beta.1's
release 2 also give the commit their text is now read at, in `ext.6529networkmuseum.commit`.

- The manifest is `bafkreicvxbnvgmviaf36hg7to72eaysplvdpbil6nx2wwf3fvwrwdsvraa`, a 20,078-byte
  JCS document (Keccak-256 `0x4d2db17774aee51aa9e29a3d9f4470558b3f721f7a5c686217859f36166ad4cc`).
  The source commit is `2cdd78adbf16668ece4699b126800b55332ec503`, and the label is "6529 Network
  Museum catalog 6529NM-PUBCAT-2cdd78a, profile V1.2, release 6".
- The file index is `bafybeictw6x4e4nmm3p3ufu6d324mgugt4auxus4yrxg4gckn2koxq3l24`. It maps 6,402
  paths, 406,963,348 bytes, to 6,148 distinct CIDs, in a 1,548,528-byte index with release 1's
  layout. Against release 5's index it adds 8 paths, among them the receipt's 2, and drops none.
- The payloads come to 349,864 bytes. By the operator's record, 6529's IPFS service pins them, the
  manifest, the file index and the 11 files whose bytes no earlier release pinned. The payloads, the
  manifest, the index and the 13 files whose bytes release 5's index does not hold, 80 items, were
  read back and matched their CIDs.

| Step | Block | Transaction | Gas used |
| --- | ---: | --- | ---: |
| Safe: open release 6, records 1 to 51 | 12,283,040 | `0xa58b558034a193b39e5e0d5d60ff895f9fbbec41547d311dfe782555a72b0d6e` | 35,721,009 |
| Safe: records 52 to 65, seal release 6 | 12,283,041 | `0x82094cae80ab1bdc857e0a567b3f22d63d1b3e7fc6ed671bb47a524a4244997c` | 10,108,073 |

The transactions, at Safe nonces 243 and 244, were signed and sent as the earlier releases' were.
With the toolkit at `v0.5.5`, set up as for [Release 2](#release-2):

```bash
SEPOLIA_RPC_URL=https://sepolia.gateway.tenderly.co REGISTRY=0xD21b24aE64D82685B0752db11Fe6af473999A55C RELEASE=6 BLOCK=12283045 node examples/verify-release.mjs --files
```

On 6 December 2026 it printed:

```text
registry 0xD21b24aE64D82685B0752db11Fe6af473999A55C at block 12283045: build v1.0.0-beta.3
release 6: 65 records, sealed true, manifest bafkreicvxbnvgmviaf36hg7to72eaysplvdpbil6nx2wwf3fvwrwdsvraa
manifest: committed true, header CID match, reconciled true, 65 member rows, 65 matching locators, 0 problems
versions: 65 of 65 match their digest, canonical form and CID
pairs: 65 of 65 use the hash algorithm their canonicalization page names; manifest named
index: verified (dag-pb CIDv1, raw leaves, 1 MiB chunks, 1548528 bytes, RFC 8785)
files: 6402 of 6402 match their size, SHA-256 and CID (406963348 bytes)
OK
```

Block 12,283,045 was then the finalized block. At that block, `RELEASE=5`, `RELEASE=4`,
`RELEASE=3`, `RELEASE=2` and `RELEASE=1` printed `OK` for all 64, 13, 728, 206 and 3,467 versions.

### Release 7

Release 7 is the Museum's catalog at Museum commit `b5f884e`, which answers an outside review of the
Museum repository. The Safe opened and sealed it at 17:09:12 UTC on 6 December 2026, in one Safe
transaction. It holds 26 records, all `active` and all `update`: 3 second, 1 third and 22 fourth
versions. By record type, 9 are entities, 6 observations, 6 rights records, 3 documents and 2
decisions. After it, the registry holds 4,569 versions of 3,478 subjects. No registration was needed.

| Records | Change |
| ---: | --- |
| 21 | The records of lot `6529NM.2026.005` that cite the review receipt of its intake commit. The Museum keeps the file in its tree again, so their evidence gives its size, SHA-256 and CID, the CID release 6 named |
| 1 | The essay The Collection in Museum Standards, `6529NM-DOC-0530`, which drops a count from the earlier registry's second release and says where 6529.io checks records |
| 2 | The two pages of the Museum's earlier plan for a contract of its own, `6529NM-DOC-0587` and `6529NM-DOC-0588`, which now open with a dated status note |
| 1 | The research project `6529NM-RP-0005`, which cites the revised essay |
| 1 | The program record `6529NM-AP-02`, which cites the program file with its mint price written as the decimal string "0.06529" |

The build that made release 7 keeps a subject's current version when the build's only difference
from it is an earlier `effective_at`. Release 6 dated two essays, `6529NM-DOC-0169` and
`6529NM-DOC-0170`, at its own time, and without this rule each later release would republish them.

- The manifest is `bafkreico7yqfigt25pazenmuez2ltw4pq77xm56zc3s3j4cvigxfen7o3i`, an 8,354-byte
  JCS document (Keccak-256 `0x0f70dacb15efdabfc5e452288dce17de991fbe53cf45d588ae4865f79af881f4`).
  The source commit is `b5f884e00cea3022f276a842fb102f427314e6ad`, and the label is "6529 Network
  Museum catalog 6529NM-PUBCAT-b5f884e, profile V1.2, release 7".
- The file index is `bafybeieapassxlitslkig6d6gkvh6pbkvx3cxcunn4z26hbqqybol5cnta`. It maps 6,428
  paths, 407,602,689 bytes, to 6,175 distinct CIDs, in a 1,554,334-byte index with release 1's
  layout. Against release 6's index it adds 27 paths and drops 1. The receipt, now in the Museum's
  tree, names files of the lot's intake. The index gains the 25 of them that commits on the clone's
  refs hold, and the earlier contract plan's two pages at commit `92966f2`. It drops the receipt's
  copy under `at/f3bd0d8…/`.
- The payloads come to 308,352 bytes. By the operator's record, 6529's IPFS service pins them, the
  manifest, the file index and the 39 files whose bytes no earlier release pinned. Each of these 67
  items was read back and matched its CID.

| Step | Block | Transaction | Gas used |
| --- | ---: | --- | ---: |
| Safe: open release 7, records 1 to 26, seal release 7 | 12,283,516 | `0xe983fd048a5edf16e7f4c71443c60d6b547e307dd1f38c343254c2b70e82a973` | 18,608,122 |

The transaction, at Safe nonce 245, was signed and sent as the earlier releases' were. With the
toolkit at `v0.5.5`, set up as for [Release 2](#release-2):

```bash
SEPOLIA_RPC_URL=https://sepolia.gateway.tenderly.co REGISTRY=0xD21b24aE64D82685B0752db11Fe6af473999A55C RELEASE=7 BLOCK=12283529 node examples/verify-release.mjs --files
```

On 6 December 2026 it printed:

```text
registry 0xD21b24aE64D82685B0752db11Fe6af473999A55C at block 12283529: build v1.0.0-beta.3
release 7: 26 records, sealed true, manifest bafkreico7yqfigt25pazenmuez2ltw4pq77xm56zc3s3j4cvigxfen7o3i
manifest: committed true, header CID match, reconciled true, 26 member rows, 26 matching locators, 0 problems
versions: 26 of 26 match their digest, canonical form and CID
pairs: 26 of 26 use the hash algorithm their canonicalization page names; manifest named
index: verified (dag-pb CIDv1, raw leaves, 1 MiB chunks, 1554334 bytes, RFC 8785)
files: 6428 of 6428 match their size, SHA-256 and CID (407602689 bytes)
OK
```

Block 12,283,529 was then the finalized block. At that block, `RELEASE=6` to `RELEASE=1` printed
`OK` for all 65, 64, 13, 728, 206 and 3,467 versions.

### Release 8

Release 8 is the Museum's catalog at Museum commit `d84a3b6`, with changes from a review of how the
6529.io pages show the About and Essays texts. The Safe opened and sealed it at 18:35:24 UTC on
6 December 2026, in one Safe transaction. It holds 14 records, all `active`, all `update` and all
second versions: 13 documents and 1 decision. After it, the registry holds 4,583 versions of 3,478
subjects. No registration was needed.

| Records | Change |
| ---: | --- |
| 11 | The texts on the outside standards the Museum adopts, `6529NM-DOC-0573` to `6529NM-DOC-0575` and `6529NM-DOC-0577` to `6529NM-DOC-0584`, now filed as `adopted_standard` in `ext.6529networkmuseum.document_class`, apart from the standards the Museum wrote for its own work |
| 1 | The account of the Casey Reas gift, `6529NM-DOC-0576`, now filed as `report` |
| 1 | The Museum's statement, `6529NM-DOC-0595`, which links its ways to take part, the Collection and the rights guides to 6529.io pages and names the home page's Verify button |
| 1 | The correction `6529NM.2026.001.FIELD-AMD-01`, which gains a plain one-line summary in `ext.6529networkmuseum.summary` |

The classes and the summary come from two registers in the Museum's repository,
`records/publication/about-classes.json` and `records/publication/record-summaries.json`, which the
build reads.

- The manifest is `bafkreig5eujalen4dhqflkz7dpjmynygyned7uok7ja6wcl5ivlwuaevw4`, a 4,646-byte
  JCS document (Keccak-256 `0x1ae37076537dd4b3e44c916b1522b3924b72aa1b75ced0e52ce9759e69ba01d8`).
  The source commit is `d84a3b650b7293694130ad922ba9a9b7f53bae8a`, and the label is "6529 Network
  Museum catalog 6529NM-PUBCAT-d84a3b6, profile V1.2, release 8".
- The file index is `bafybeidq2awynk56vnnz6hikhkltnvgm6nga5pk5q6j6lusk3oelgavmem`. It maps 6,436
  paths, 407,646,121 bytes, to 6,183 distinct CIDs, in a 1,555,943-byte index with release 1's
  layout. Against release 7's index it adds 8 paths, among them the two registers, and drops none.
- The payloads come to 31,793 bytes. By the operator's record, 6529's IPFS service pins them, the
  manifest, the file index and the 14 files whose bytes no earlier release pinned. Each of these 30
  items was read back and matched its CID.

| Step | Block | Transaction | Gas used |
| --- | ---: | --- | ---: |
| Safe: open release 8, records 1 to 14, seal release 8 | 12,283,903 | `0xb0517338d8cfc4e425e9de4e704042b6e70148764ed5f326da560aa033abb4d7` | 11,987,264 |

The transaction, at Safe nonce 246, was signed and sent as the earlier releases' were. With the
toolkit at `v0.5.5`, set up as for [Release 2](#release-2):

```bash
SEPOLIA_RPC_URL=https://sepolia.gateway.tenderly.co REGISTRY=0xD21b24aE64D82685B0752db11Fe6af473999A55C RELEASE=8 BLOCK=12283930 node examples/verify-release.mjs --files
```

On 6 December 2026 it printed:

```text
registry 0xD21b24aE64D82685B0752db11Fe6af473999A55C at block 12283930: build v1.0.0-beta.3
release 8: 14 records, sealed true, manifest bafkreig5eujalen4dhqflkz7dpjmynygyned7uok7ja6wcl5ivlwuaevw4
manifest: committed true, header CID match, reconciled true, 14 member rows, 14 matching locators, 0 problems
versions: 14 of 14 match their digest, canonical form and CID
pairs: 14 of 14 use the hash algorithm their canonicalization page names; manifest named
index: verified (dag-pb CIDv1, raw leaves, 1 MiB chunks, 1555943 bytes, RFC 8785)
files: 6436 of 6436 match their size, SHA-256 and CID (407646121 bytes)
OK
```

Block 12,283,930 was then the finalized block. At that block, `RELEASE=7` to `RELEASE=1` printed
`OK` for all 26, 65, 64, 13, 728, 206 and 3,467 versions.

### Release 9

Release 9 is the Museum's catalog at Museum commit `3f5f3e1`. It answers an independent flash review
of the *MAX PAIN* animation and records how the *Chromie Squiggle #6529* page now runs its live work.
The Safe opened and sealed it at 22:17:12 UTC on 6 December 2026, in one Safe transaction. It holds
21 records, all `active`: 19 second versions and 1 third version, all `update`, and 1 new subject,
`initial`. By record type, 8 are entities, 6 relations, 6 documents and 1 observation. After it, the
registry holds 4,604 versions of 3,479 subjects. No registration was needed.

| Records | Change |
| ---: | --- |
| 1 | New: the flash review of the *MAX PAIN* animation, `6529NM.2026.004.FLASH-01`, a `technical_analysis` observation that keeps the reviewer's figures, its recommended cap of 480 CSS pixels and the Museum's decision of 448 |
| 4 | The texts of lot `6529NM.2026.004` that give the animation's size cap, `6529NM-DOC-0190`, `6529NM-DOC-0191`, `6529NM-DOC-0194` and `6529NM-DOC-0198`, which now give 448 CSS pixels in place of 512 |
| 8 | The records of lot `6529NM.2026.004` that cite those texts by CID |
| 2 | The Squiggle's catalogue entry `6529NM-DOC-0219` and display record `6529NM-DOC-0227`, which say the object page runs the live work first, with the official still below it |
| 6 | The records of lot `6529NM.2026.006` that cite those texts by CID |

The revision summaries of the four lot `6529NM.2026.004` texts give the cap as 480 CSS pixels, the
figure before the Museum set it at 448. The texts give 448. [Release 10](#release-10) corrects the
summaries.

- The manifest is `bafkreia2ch3q27tucdnh53c4padilvy7rptdpqubbgrdcdcrvcmyjxhn3y`, a 6,737-byte
  JCS document (Keccak-256 `0xc0434f8c10c4d5035bedbfab8f253e4cbd652a73be61e1342675b73b6e98cb53`).
  The source commit is `3f5f3e1940ad1840470eebc35ae8c3eb56cb42a3`, and the label is "6529 Network
  Museum catalog 6529NM-PUBCAT-3f5f3e1, profile V1.2, release 9".
- The file index is `bafybeiawdnnujwlpna6xrlguykc52qjuvh7h4ldjjeagboybq2b6fk5pfa`. It maps 6,444
  paths, 407,736,804 bytes, to 6,191 distinct CIDs, in a 1,557,755-byte index with release 1's
  layout. Against release 8's index it adds 8 paths, the flash analysis's method files and the
  review's two JSON files, drops none, and gives new bytes at 17. Lot `6529NM.2026.004`'s
  presentation manifest now marks the 448-pixel cap as confirmed by the flash review. Lot
  `6529NM.2026.006`'s gains `live_view`: the live work's address and the text that tells a visitor
  how to use it.
- The payloads come to 111,365 bytes. By the operator's record, 6529's IPFS service pins them, the
  manifest, the file index and the 25 files whose bytes no earlier release pinned. Each of these 48
  items was read back and matched its CID.

| Step | Block | Transaction | Gas used |
| --- | ---: | --- | ---: |
| Safe: open release 9, records 1 to 21, seal release 9 | 12,284,902 | `0xe8f4b6b51039b729f4da2f6e54331984930a76f8aae205c059825d31fa2ce3c8` | 15,882,663 |

The transaction, at Safe nonce 247, was signed and sent as the earlier releases' were. Toolkit
`v0.7.2` checks it. In the clone from [How to check it](#how-to-check-it):

```bash
git checkout v0.7.2
pnpm install --frozen-lockfile
pnpm build
SEPOLIA_RPC_URL=https://sepolia.gateway.tenderly.co REGISTRY=0xD21b24aE64D82685B0752db11Fe6af473999A55C RELEASE=9 BLOCK=12284910 node examples/verify-release.mjs --files
```

On 6 December 2026 it printed:

```text
registry 0xD21b24aE64D82685B0752db11Fe6af473999A55C at block 12284910: build v1.0.0-beta.3
releases: 9; checking release 9 only
release 9: 21 records, sealed true, manifest bafkreia2ch3q27tucdnh53c4padilvy7rptdpqubbgrdcdcrvcmyjxhn3y
manifest: committed true, header CID match, reconciled true, 21 member rows, 21 matching locators, 0 problems
versions: 21 of 21 match their digest, canonical form and CID
pairs: 21 of 21 use the hash algorithm their canonicalization page names; manifest named
index: verified (dag-pb CIDv1, raw leaves, 1 MiB chunks, 1557755 bytes, RFC 8785)
files: 6444 of 6444 match their size, SHA-256 and CID (407736804 bytes)
OK: release 9 checked, of the registry's 9
```

Block 12,284,910 was then the finalized block. At that block, run without `RELEASE`, it checked all
nine releases and printed `OK: 9 of the registry's 9 releases checked`. Toolkit `v0.5.5`, run for
each release as for the earlier ones, printed `OK` for releases 9 to 1 at the same block.

### Release 10

Release 10 is the Museum's catalog at Museum commit `c233fbd`. It adds the full tally of each Museum
decision taken by a Wave vote, corrects four revision summaries of release 9 and the *MAX PAIN*
chronology, and names the version 2 of two object entries. The Safe opened it at 15:50:36 UTC and
sealed it at 15:51:00 UTC on 7 December 2026, in two Safe transactions. It holds 82 records, all
`active`: 36 new subjects, `initial`, 41 `update` and 5 `correction`. By version: 36 first, 23
second, 22 third and 1 fourth. By record type: 36 decisions, 36 observations, 6 documents, 2
entities and 2 relations. After it, the registry holds 4,686 versions of 3,515 subjects. No
registration was needed.

| Records | Change |
| ---: | --- |
| 36 | New: the tally of each Museum decision taken by a Wave vote, `<decision>.TALLY-01`, an `api_status` observation of each voter's profile, wallet, direction and counted weight, with the Wave's rules and totals |
| 36 | The decisions those tallies count, which now cite their tally; the 35 decided votes also give the tally's totals. `6529NM-GOV-1336667.TALLY-01`, for one, is `bafkreign6dk5ksdc2s4rzb6gbnaffajdnrvbd7rbl53slkoljshyf23fbq`, 11,687 bytes |
| 4 | Corrections of the four release 9 revision summaries that gave the *MAX PAIN* animation's cap as 480 CSS pixels, `6529NM-DOC-0190`, `-0191`, `-0194` and `-0198`. Each text gives 448 |
| 1 | Correction of the *MAX PAIN* chronology, `6529NM-DOC-0197`: its governance row of 18 October said five votes had since fallen, but the Wave had counted them in part under its time lock |
| 5 | The Squiggle's object entry `6529NM-DOC-0219`, which names its version 2 of 6 December 2026, and the four records that cite the two revised object entries by CID |

Release 10 was built and checked with the release scripts as fixed after a community review of them
on 6 December 2026, and with toolkit `v0.7.2`. The Museum's repository records
[each item of the review](https://github.com/6529-Collections/6529networkmuseum/blob/main/tools/registry-release/review-2026-12-06.md).

- The manifest is `bafkreih5bf4me4yuq4lnjuebosdppkk43n44obh3qsdfyxelmv4o3ewamu`, a 25,735-byte JCS
  document (Keccak-256 `0x3276ba10038a109fabe2505a3a6a3786aaab6724fc697fe743280db4ef75beec`). The
  source commit is `c233fbd0731bb5cfcf0fbc0cf56a27d9d204189a`, and the label is "6529 Network Museum
  catalog 6529NM-PUBCAT-c233fbd, profile V1.2, release 10".
- The file index is `bafybeif4bf5js2ewnhmzsuthm2b5e2rkyzzwhwekborin5kwhubuoiywta`. It maps 6,601
  paths, 414,410,182 bytes, to 6,348 distinct CIDs, in a 1,596,748-byte index with release 1's
  layout. Against release 9's index it adds 157 paths, drops none, and gives new bytes at 7. The 157
  new paths are the tally package's evidence: the Wave API answers each tally was derived from.
- The payloads come to 742,574 bytes. By the operator's record, 6529's IPFS service pins them, the
  manifest, the file index and the 164 files whose bytes no earlier release pinned. Each of these,
  and every file of the six folders the catalog names, 578 items in all, was read back and matched
  its CID.

| Step | Block | Transaction | Gas used |
| --- | ---: | --- | ---: |
| Safe: open release 10, records 1 to 50 | 12,289,627 | `0x59adf72b5e6d305e5d236eb192daa42add085d1fbdfede4f5d15b6a900fa8ef6` | 35,546,621 |
| Safe: records 51 to 82, seal release 10 | 12,289,629 | `0x579dc642c55671570153b39f3581f097a80cd387a02142ca02bb01ff0c8958f9` | 24,841,753 |

The two transactions, at Safe nonces 248 and 249, used 60,388,374 gas and were signed and sent as
the earlier releases' were. With the toolkit at `v0.7.2`, set up as for [Release 9](#release-9):

```bash
SEPOLIA_RPC_URL=https://sepolia.gateway.tenderly.co REGISTRY=0xD21b24aE64D82685B0752db11Fe6af473999A55C RELEASE=10 BLOCK=12289648 node examples/verify-release.mjs --files
```

On 7 December 2026 it printed:

```text
registry 0xD21b24aE64D82685B0752db11Fe6af473999A55C at block 12289648: build v1.0.0-beta.3
releases: 10; checking release 10 only
release 10: 82 records, sealed true, manifest bafkreih5bf4me4yuq4lnjuebosdppkk43n44obh3qsdfyxelmv4o3ewamu
manifest: committed true, header CID match, reconciled true, 82 member rows, 82 matching locators, 0 problems
versions: 82 of 82 match their digest, canonical form and CID
pairs: 82 of 82 use the hash algorithm their canonicalization page names; manifest named
index: verified (dag-pb CIDv1, raw leaves, 1 MiB chunks, 1596748 bytes, RFC 8785)
files: 6601 of 6601 match their size, SHA-256 and CID (414410182 bytes)
OK: release 10 checked, of the registry's 10
```

Block 12,289,648 was then the finalized block. At that block, run without `RELEASE`, it printed `OK:
10 of the registry's 10 releases checked`.


### Release 11

Release 11 is the Museum's catalog at Museum commit `0ab659f`. It adds the Museum's series essay on
Chromie Squiggle and Art Blocks project facts on the nine Art Blocks works, and its file index
carries the data of the Chromie Squiggle exhibition. The Safe opened and sealed it at 17:12:36 UTC
on 7 December 2026, in one Safe transaction. It holds 28 records, all `active`: 1 new subject,
`initial`, 24 `update` and 3 `correction`. By version: 1 first, 23 second, 1 third and 3 fourth. By
record type: 19 entities, 6 documents and 3 relations. After it, the registry holds 4,714 versions
of 3,516 subjects. No registration was needed.

| Records | Change |
| ---: | --- |
| 1 | New: the essay *Chromie Squiggle: The Line That Opened Art Blocks*, `6529NM-DOC-0596` |
| 3 | Corrections: the Squiggle's object entry `6529NM-DOC-0219`, its study `6529NM-DOC-0223` and its alt text `6529NM-DOC-0222`, which separate the public mint from the later mints and give eleven background greys and the type name Pipe |
| 16 | The nine Art Blocks works, `6529NM-W-0001` to `-0007`, `-0029` and `-0060`, and seven series, `6529NM-PRJ-0001` to `-0005`, `-0007` and `-0060`, which give the Art Blocks project number, contract and category (`platform_project`) |
| 3 | Snowfro's artist record `6529NM-ART-0060` and practice page `6529NM-DOC-0225`, and the Squiggle's sources and chronology `6529NM-DOC-0226` |
| 5 | Records that cite revised texts by CID: `6529NM-MED-0070`, `-0071`, `6529NM-REL-0400`, `-0401` and `-0407` |

- The manifest is `bafkreigdfvgr5nxmmzmn7vjngs5uxviruaoen4gz5iuqpg4u2gonstabai`, a 8,777-byte JCS
  document (Keccak-256 `0x495c7c32632a78d9cb1606623a7522e960acc22be77ad22457ee9c5a51aea388`). The
  source commit is `0ab659fc3366634122013745f1376a0c48591b0c`, and the label is "6529 Network Museum
  catalog 6529NM-PUBCAT-0ab659f, profile V1.2, release 11".
- The file index is `bafybeifxqkucywl35qyyuflagivge3v6m7akeiu3y6wrblbo7hm3eze2vu`. It maps 6,615
  paths, 419,331,698 bytes, to 6,361 distinct CIDs, in a 1,599,769-byte index with release 1's
  layout. Against release 10's index it adds 14 paths, drops none, and gives new bytes at 32. Among
  the 14 new paths are the exhibition's token set,
  `media/exhibitions/chromie-squiggle/chromie-squiggle-tokens.json` (3,590,816 bytes,
  `bafybeiesgoyefjweyp4eqasgcrhdqb5eqpnjqztiqxm4ugqprnhcshyp5a`), and the seven files of its viewer.
- The payloads come to 163,431 bytes. By the operator's record, 6529's IPFS service pins them, the
  manifest, the file index and the 45 files whose bytes no earlier release pinned. Each of these,
  and every file of the six folders the catalog names, 405 items in all, was read back and matched
  its CID.

| Step | Block | Transaction | Gas used |
| --- | ---: | --- | ---: |
| Safe: open release 11, records 1 to 28, seal release 11 | 12,290,015 | `0xbd71201a2c4cd8ddefc61116736db5a2eb30fc7d267603828378ff58d55a0d71` | 19,548,768 |

The transaction, at Safe nonce 250, was signed and sent as the earlier releases' were. With the
toolkit at `v0.7.2`, set up as for [Release 9](#release-9):

```bash
SEPOLIA_RPC_URL=https://sepolia.gateway.tenderly.co REGISTRY=0xD21b24aE64D82685B0752db11Fe6af473999A55C RELEASE=11 BLOCK=12290040 node examples/verify-release.mjs --files
```

On 7 December 2026 it printed:

```text
registry 0xD21b24aE64D82685B0752db11Fe6af473999A55C at block 12290040: build v1.0.0-beta.3
releases: 11; checking release 11 only
release 11: 28 records, sealed true, manifest bafkreigdfvgr5nxmmzmn7vjngs5uxviruaoen4gz5iuqpg4u2gonstabai
manifest: committed true, header CID match, reconciled true, 28 member rows, 28 matching locators, 0 problems
versions: 28 of 28 match their digest, canonical form and CID
pairs: 28 of 28 use the hash algorithm their canonicalization page names; manifest named
index: verified (dag-pb CIDv1, raw leaves, 1 MiB chunks, 1599769 bytes, RFC 8785)
files: 6615 of 6615 match their size, SHA-256 and CID (419331698 bytes)
OK: release 11 checked, of the registry's 11
```

Block 12,290,040 was then the finalized block. At that block, run without `RELEASE`, it printed `OK:
11 of the registry's 11 releases checked`.


### Release 12

Release 12 is the Museum's catalog at Museum commit `fdb944c`. Each acquisition's title now names
what was acquired, never how; each acquisition gives the day its works entered the Museum's custody;
and the acquisition stories leave the Essays section. The Safe opened and sealed it at 18:54:36 UTC
on 7 December 2026, in one Safe transaction. It holds 25 records, all `active` and all `update`. By
version: 16 second, 7 third and 2 fourth. By record type: 11 documents, 9 entities, 4 relations and
1 observation. After it, the registry holds 4,739 versions of 3,516 subjects. No registration was
needed.

| Records | Change |
| ---: | --- |
| 8 | The eight curated acquisitions, `6529NM-CA-2026-001` to `-008`, which give `collection_entry`: the day the works entered the Museum's custody, or the decision date for works it does not hold yet. Three are retitled to the work's own title |
| 6 | Acquisition stories retitled to name what was acquired, `6529NM-DOC-0069`, `-0169`, `-0195`, `-0208`, `-0224` and `-0462`. Five of them leave the Essays section, since 6529.io shows each on its acquisition's page |
| 5 | Texts revised with them: the essay *Gift into Public Trust* `6529NM-DOC-0044`, the *Conflict at Its Edges* publication record `-0171`, the *MAX PAIN* certificate `-0192`, *MAX PAIN AND FRENS* `-0196` and the *Amazônia* finding aid `-0206` |
| 6 | Records that cite revised texts or the accession register by CID: `6529NM-PRJ-0009`, `6529NM-REL-0281`, `-0282`, `-0287`, `-0402` and `6529NM.2026.001.CHAIN.01` |

After this release the registry label of `6529NM-CA-2026-004` still read "A Gift of Themes and
Variations #210". The build kept the label the predecessor registry held for a subject it carried,
and this acquisition is the one retitled subject the predecessor held. Its payload gave the new
title, which 6529.io shows, and [release 13](#release-13) set the label.

- The manifest is `bafkreiezpjybs4v76vnxlcwus745irexpco3lp5ld7viysoet4jli26ycy`, a 7,951-byte JCS
  document (Keccak-256 `0x1c18c437da9b0fc274fa774f83d014f77b9443982f401eab34821df05249b900`). The
  source commit is `fdb944c173f5d2f980d9c0d7c3c6c3270eb77ee6`, and the label is "6529 Network Museum
  catalog 6529NM-PUBCAT-fdb944c, profile V1.2, release 12".
- The file index is `bafybeia5juv3bmmnplgudh3x45tghdzwbgj5swhmdqjvaltclllliyoemi`. It maps 6,631
  paths, 419,431,623 bytes, to 6,385 distinct CIDs, in a 1,604,018-byte index with release 1's
  layout. Against release 11's index it adds 23 paths, drops 7, and gives new bytes at 38.
- The payloads come to 164,078 bytes. By the operator's record, 6529's IPFS service pins them, the
  manifest, the file index and the 59 files whose bytes no earlier release pinned. Each of these,
  and every file of the six folders the catalog names, 416 items in all, was read back and matched
  its CID.

| Step | Block | Transaction | Gas used |
| --- | ---: | --- | ---: |
| Safe: open release 12, records 1 to 25, seal release 12 | 12,290,486 | `0x87b30d4126e2af840bbd9defc662a28581f5f69ba4cc37d979ac19a060d51485` | 18,789,061 |

The transaction, at Safe nonce 251, was signed and sent as the earlier releases' were. With the
toolkit at `v0.7.2`, set up as for [Release 9](#release-9):

```bash
SEPOLIA_RPC_URL=https://sepolia.gateway.tenderly.co REGISTRY=0xD21b24aE64D82685B0752db11Fe6af473999A55C RELEASE=12 BLOCK=12290514 node examples/verify-release.mjs --files
```

On 7 December 2026 it printed:

```text
registry 0xD21b24aE64D82685B0752db11Fe6af473999A55C at block 12290514: build v1.0.0-beta.3
releases: 12; checking release 12 only
release 12: 25 records, sealed true, manifest bafkreiezpjybs4v76vnxlcwus745irexpco3lp5ld7viysoet4jli26ycy
manifest: committed true, header CID match, reconciled true, 25 member rows, 25 matching locators, 0 problems
versions: 25 of 25 match their digest, canonical form and CID
pairs: 25 of 25 use the hash algorithm their canonicalization page names; manifest named
index: verified (dag-pb CIDv1, raw leaves, 1 MiB chunks, 1604018 bytes, RFC 8785)
files: 6631 of 6631 match their size, SHA-256 and CID (419431623 bytes)
OK: release 12 checked, of the registry's 12
```

Block 12,290,514 was then the finalized block. At that block, run without `RELEASE`, it printed `OK:
12 of the registry's 12 releases checked`.


### Release 13

Release 13 is the Museum's catalog at Museum commit `fafddc3`. It adds five paragraphs to the
Museum's statement, and sets the one acquisition label that still named how a work was acquired. The
Safe opened and sealed it at 21:09:12 UTC on 7 December 2026, in one Safe transaction. It holds 2
records, both `active` and `update` and both third versions: 1 entity and 1 document.
After it, the registry holds 4,741 versions of 3,516 subjects. No registration was needed.

| Records | Change |
| ---: | --- |
| 1 | The Museum's statement *The museum of the network*, `6529NM-DOC-0595`, which gains five paragraphs from its founding note and the holding policy's one exception, and names the third way works come in Meme Card purchase |
| 1 | `6529NM-CA-2026-004`, whose registry label is now "Themes and Variations #210", the title its record has given since [release 12](#release-12) |

- The manifest is `bafkreif7lebbw463ueu6tpjayf57dpezyzxshmkm6eb4bovulg4xvtqzrm`, a 1,034-byte JCS
  document (Keccak-256 `0x3f15f072e740a7363312baf77827ce7eb92f411736233f1749756e9314e13702`). The
  source commit is `fafddc3d6752fa411d449fc1cecc66942c2851a6`, and the label is "6529 Network Museum
  catalog 6529NM-PUBCAT-fafddc3, profile V1.2, release 13".
- The file index is `bafybeibgz6t2kprfu7vzgyfiaqwq5yqqhkaitcr3ekpsxyzvribk3y6ttq`. It maps 6,631
  paths, 419,434,331 bytes, to 6,385 distinct CIDs, in a 1,604,018-byte index with release 1's
  layout. Against release 12's index it adds 0 paths, drops none, and gives new bytes at 3.
- The payloads come to 12,721 bytes. By the operator's record, 6529's IPFS service pins them, the
  manifest, the file index and the 3 files whose bytes no earlier release pinned. Each of these, and
  every file of the six folders the catalog names, 337 items in all, was read back and matched its
  CID.

| Step | Block | Transaction | Gas used |
| --- | ---: | --- | ---: |
| Safe: open release 13, records 1 to 2, seal release 13 | 12,291,118 | `0x0ada48af4c030cd8f3a37afb556af52d6d66d202af47ecb74dc1dcead449a7af` | 2,949,438 |

The transaction, at Safe nonce 252, was signed and sent as the earlier releases' were. With the
toolkit at `v0.7.2`, set up as for [Release 9](#release-9):

```bash
SEPOLIA_RPC_URL=https://sepolia.gateway.tenderly.co REGISTRY=0xD21b24aE64D82685B0752db11Fe6af473999A55C RELEASE=13 BLOCK=12291143 node examples/verify-release.mjs --files
```

On 7 December 2026 it printed:

```text
registry 0xD21b24aE64D82685B0752db11Fe6af473999A55C at block 12291143: build v1.0.0-beta.3
releases: 13; checking release 13 only
release 13: 2 records, sealed true, manifest bafkreif7lebbw463ueu6tpjayf57dpezyzxshmkm6eb4bovulg4xvtqzrm
manifest: committed true, header CID match, reconciled true, 2 member rows, 2 matching locators, 0 problems
versions: 2 of 2 match their digest, canonical form and CID
pairs: 2 of 2 use the hash algorithm their canonicalization page names; manifest named
index: verified (dag-pb CIDv1, raw leaves, 1 MiB chunks, 1604018 bytes, RFC 8785)
files: 6631 of 6631 match their size, SHA-256 and CID (419434331 bytes)
OK: release 13 checked, of the registry's 13
```

Block 12,291,143 was then the finalized block. At that block, run without `RELEASE`, it printed `OK:
13 of the registry's 13 releases checked`.


### Release 14

Release 14 is the Museum's catalog at Museum commit `47bb852`. It corrects the outcome of the
Network's vote on The Complaint Cards (not) by 6529 from not adopted to open. The vote had not
closed, and the date the record gave was the day the 6529 API was read. The Safe opened and sealed
it at 02:01:00 UTC on 8 December 2026, in one Safe transaction. It holds 2 records, both `active`:
one `update` and one `correction`. By version: one second and one fourth. By record type: one
decision and one observation. After it, the registry holds 4,743 versions of 3,516 subjects. No
registration was needed.

| Records | Change |
| ---: | --- |
| 1 | `6529NM-GOV-1052714`, the Network's vote on The Complaint Cards (not) by 6529, at version 4, a `correction`: outcome `open` in place of `not_adopted`, dated at the 7 December 2026 read of the 6529 API |
| 1 | `6529NM-GOV-1052714.API-01`, that vote's Wave status reading, at version 2: the 7 December 2026 read, with voting open, 20 voters and sixth place |

- The manifest is `bafkreifwzzvhagfjhw7vj5ca5r4b2uu7tomd6vm2mx5ay7uomfsnot6dxi`, a 1,049-byte JCS
  document (Keccak-256 `0xab27132779588aa4d8d85dd4b79e0c8b86d47eeb6acfaf41c0105b3b946e2478`). The
  source commit is `47bb8524a9b1a5b81dc4147b46e43857aeab2e22`, and the label is "6529 Network Museum
  catalog 6529NM-PUBCAT-47bb852, profile V1.2, release 14".
- The file index is `bafybeib4e5ago53eaqnh6hukffffe5wutcpawtduo3crnbgwpwulezx46q`. It maps 6,631
  paths, 419,435,991 bytes, to 6,385 distinct CIDs, in a 1,604,019-byte index with release 1's
  layout. Against release 13's index it adds 1 path, drops 1, and gives new bytes at 7.
- The payloads come to 8,405 bytes. By the operator's record, 6529's IPFS service pins them, the
  manifest, the file index and the 8 files whose bytes no earlier release pinned. Each of these, and
  every file of the six folders the catalog names, 342 items in all, was read back and matched its
  CID.

| Step | Block | Transaction | Gas used |
| --- | ---: | --- | ---: |
| Safe: open release 14, records 1 to 2, seal release 14 | 12,292,467 | `0x7eaa9d2a157b76179e1a5d269becf3a4046a23a9eff8bd5e38a33c75c31301a8` | 3,170,465 |

The transaction, at Safe nonce 253, was signed and sent as the earlier releases' were. With the
toolkit at `v0.7.2`, set up as for [Release 9](#release-9):

```bash
SEPOLIA_RPC_URL=https://sepolia.gateway.tenderly.co REGISTRY=0xD21b24aE64D82685B0752db11Fe6af473999A55C RELEASE=14 BLOCK=12292477 node examples/verify-release.mjs --files
```

On 8 December 2026 it printed:

```text
registry 0xD21b24aE64D82685B0752db11Fe6af473999A55C at block 12292477: build v1.0.0-beta.3
releases: 14; checking release 14 only
release 14: 2 records, sealed true, manifest bafkreifwzzvhagfjhw7vj5ca5r4b2uu7tomd6vm2mx5ay7uomfsnot6dxi
manifest: committed true, header CID match, reconciled true, 2 member rows, 2 matching locators, 0 problems
versions: 2 of 2 match their digest, canonical form and CID
pairs: 2 of 2 use the hash algorithm their canonicalization page names; manifest named
index: verified (dag-pb CIDv1, raw leaves, 1 MiB chunks, 1604019 bytes, RFC 8785)
files: 6631 of 6631 match their size, SHA-256 and CID (419435991 bytes)
OK: release 14 checked, of the registry's 14
```

Block 12,292,477 was then the finalized block. At that block, run without `RELEASE`, it printed `OK:
14 of the registry's 14 releases checked`.


### Release 15

Release 15 is the Museum's catalog at Museum commit `1260138`. It publishes version 1.1.0 of the
Museum's Chromie Squiggle essay. The Safe opened and sealed it at 03:26:36 UTC on 8 December 2026,
in one Safe transaction. It holds 1 record, `active`, a `correction`: the essay's second version.
After it, the registry holds 4,744 versions of 3,516 subjects. No registration was needed.

| Records | Change |
| ---: | --- |
| 1 | `6529NM-DOC-0596`, the essay *Chromie Squiggle: The Line That Opened Art Blocks*, at version 2, a `correction`: its version 1.1.0, which sets the contract's 9,037 mints before the pause beside Art Blocks' nine thousand and spells VonMises as MoMA does |

- The manifest is `bafkreiffmithbgoh72qibv2lfjy7cplko3nai3zmlimj3t4l6expeofufu`, a 733-byte JCS
  document (Keccak-256 `0x27e5e69bcc06fbf7d2ba9ffe23d02d4d42be39306d6df749cee6f9657b931513`). The
  source commit is `126013805eb3b490856be260b58cbfffc403403a`, and the label is "6529 Network Museum
  catalog 6529NM-PUBCAT-1260138, profile V1.2, release 15".
- The file index is `bafybeihufeph66rqi3e2mweazupnelbl7xvsnihx62ulc7spalrfu7ozui`. It maps 6,631
  paths, 419,437,846 bytes, to 6,385 distinct CIDs, in a 1,604,019-byte index with release 1's
  layout. Against release 14's index it gives new bytes at 3 paths and adds or drops none.
- The payload comes to 2,377 bytes. By the operator's record, 6529's IPFS service pins it, the
  manifest, the file index and the 3 files whose bytes no earlier release pinned. Each of these, and
  every file of the six folders the catalog names, 336 items in all, was read back and matched its
  CID.

| Step | Block | Transaction | Gas used |
| --- | ---: | --- | ---: |
| Safe: open release 15, record 1, seal release 15 | 12,292,872 | `0xe9da6b0a86fea4abdf078ae22733f49d50171c24dc9ceb0c0599dfe9eb1c6ec0` | 2,578,918 |

The transaction, at Safe nonce 254, was signed and sent as the earlier releases' were. With the
toolkit at `v0.7.2`, set up as for [Release 9](#release-9):

```bash
SEPOLIA_RPC_URL=https://sepolia.gateway.tenderly.co REGISTRY=0xD21b24aE64D82685B0752db11Fe6af473999A55C RELEASE=15 BLOCK=12292899 node examples/verify-release.mjs --files
```

On 8 December 2026 it printed:

```text
registry 0xD21b24aE64D82685B0752db11Fe6af473999A55C at block 12292899: build v1.0.0-beta.3
releases: 15; checking release 15 only
release 15: 1 records, sealed true, manifest bafkreiffmithbgoh72qibv2lfjy7cplko3nai3zmlimj3t4l6expeofufu
manifest: committed true, header CID match, reconciled true, 1 member rows, 1 matching locators, 0 problems
versions: 1 of 1 match their digest, canonical form and CID
pairs: 1 of 1 use the hash algorithm their canonicalization page names; manifest named
index: verified (dag-pb CIDv1, raw leaves, 1 MiB chunks, 1604019 bytes, RFC 8785)
files: 6631 of 6631 match their size, SHA-256 and CID (419437846 bytes)
OK: release 15 checked, of the registry's 15
```

Block 12,292,899 was then the finalized block. At that block, run without `RELEASE`, it printed `OK:
15 of the registry's 15 releases checked`.


### Release 16

Release 16 is the Museum's catalog at Museum commit `8058bd9`. It adds to The Assembly Collection's
texts the history of RAW DAO, a DAO of collectors and photographers. That history, from 2021 to
2025, is drawn from the chain, Snapshot and Hugo Faz's record of RAW DAO. Release 16 also files the
collection's 160 work entries as `catalogue_entry` texts. The Safe opened it at 18:26:24 UTC on
10 December 2026 and sealed it at 18:33:48 UTC, in 14 Safe transactions. It holds 725 records: 160
new subjects at version 1, with revision reason `initial`, and 565 later versions, with `update`.
565 are `active` and 160 `superseded`. By record type, 365 are entities, 323 documents and 37
relations. After it, the registry holds 5,469 versions of 3,676 subjects. No registration was
needed.

| Records | Change |
| ---: | --- |
| 1 | `6529NM-DOC-0462`, the essay *The Assembly Collection: 160 photographic works*, at version 4: RAW DAO's history from 2021 to 2025, the sale of its photographs to Assembly, and Hugo Faz's record of RAW DAO |
| 2 | `6529NM-DOC-0460`, *The Assembly Collection*, and `6529NM-DOC-0529`, the collection's chronology and sources, at version 2 |
| 160 | `6529NM-DOC-0597` to `6529NM-DOC-0756`, new subjects of kind `catalogue_entry`: each work's entry, with a provenance line |
| 160 | `6529NM-DOC-0229` to `6529NM-DOC-0388`, which release 1 published as `report` texts: version 2 of each, with its text unchanged, is `superseded` by its new `catalogue_entry` subject |
| 402 | Records that cite a revised file by its CID: 160 works, 166 media records, 37 object records, 37 relations, the acquisition `6529NM-CA-2026-007` and the entity `6529NM-ART-0157` |

- The manifest is `bafkreiflwedcswoimat3kmgi4dgocgz7utkwih2wn7evniewet7oz23mry`, a 217,034-byte
  JCS document (Keccak-256 `0x3ef020ae2e040cd1470283b544a92c665b72c24db76ed2ca6a151cdf9370d7ad`).
  The source commit is `8058bd95f09741ec762efc3644462858a991db1c`, and the label is "6529 Network
  Museum catalog 6529NM-PUBCAT-8058bd9, profile V1.2, release 16".
- The file index is `bafybeidepfq3p7hbsxvoajt42gef3q3baxtxjkcipuono6cj4bh6wztp7y`. It maps 6,804
  paths, 420,052,886 bytes, to 6,558 distinct CIDs, in a 1,650,473-byte index with release 1's
  layout. Against release 15's index it adds 173 paths, gives new bytes at 304 and drops none.
- The payloads come to 4,199,111 bytes. By the operator's record, 6529's IPFS service pins them,
  the manifest, the file index and the 308 files whose bytes no earlier release pinned. Each of
  these, and every file of the six folders the catalog names, 1,373 items in all, was read back
  and matched its CID.

| Step | Block | Transaction | Gas used |
| --- | ---: | --- | ---: |
| Safe: open release 16, records 1 to 48 | 12,310,592 | `0x5e03168b3438f44cbc6d3346f1e1e8f2fea885df06fc62d90a18946d36aac67f` | 35,818,786 |
| Safe: records 49 to 97 | 12,310,598 | `0x47a6e7982ec201b05cbf4f5b483f479eae92ff3faff710f4e75bbe352fb066ba` | 35,505,696 |
| Safe: records 98 to 150 | 12,310,600 | `0x9fed323c811a511c727a504785b3c44ef8a82aa7346004b38131f829ea7590e8` | 35,648,428 |
| Safe: records 151 to 207 | 12,310,602 | `0x7e4e2976d3be3705eda5b35fa8e9dfea06b8448db1c8bcc7bdb2b95800259327` | 35,786,913 |
| Safe: records 208 to 266 | 12,310,604 | `0x7816c6e88d5c64a7c0956adb6d01f76a9fbc247d8e0f690c96e9e2b8ed603391` | 35,635,120 |
| Safe: records 267 to 317 | 12,310,606 | `0x0d5d859f13c58d0e9416b82f5ef6b0b1ec2a564731127527c9b1aed993c5ea83` | 35,908,136 |
| Safe: records 318 to 374 | 12,310,608 | `0x6ced701fcb6436a7277c2f44ff54fe506e3260c1f67386755f0942887ac78827` | 35,569,443 |
| Safe: records 375 to 434 | 12,310,610 | `0x3d84b923d30a874c8267967c5ac479eee58f7e05740ecb6324e5d3e8996db597` | 35,675,135 |
| Safe: records 435 to 492 | 12,310,616 | `0xea638f14861c3cee56e6c1753eb949a35acf4c09b489e2c1d5a793b68bce848a` | 35,268,595 |
| Safe: records 493 to 552 | 12,310,618 | `0x15bd193cab5173f0d1437571e92210a23dab4e52c1d9d0badda844962bc93e25` | 35,339,690 |
| Safe: records 553 to 599 | 12,310,620 | `0xc15d356ab17818411bd6b8a7180cdd05fa450a61ce8777f8ed15cb70bd41f1fd` | 35,710,727 |
| Safe: records 600 to 642 | 12,310,622 | `0x9b6890a7b2dde19241d12582965e1566737465e4a87104915e81fcea10f92fab` | 35,322,466 |
| Safe: records 643 to 687 | 12,310,624 | `0xca83f8b85fd5c86462d5de6fe993b1998cc07a329b72de30908795fd236d6bce` | 35,806,605 |
| Safe: records 688 to 725, seal release 16 | 12,310,628 | `0xccb6bc34b0053c20fd6814588c725a175907bca3fd30749133e57d7588c6f961` | 30,611,847 |

The 14 transactions, at Safe nonces 255 to 268, used 493,607,587 gas and were signed and sent as
the earlier releases' were. With the toolkit at `v0.7.2`, set up as for [Release 9](#release-9):

```bash
SEPOLIA_RPC_URL=https://ethereum-sepolia-rpc.publicnode.com REGISTRY=0xD21b24aE64D82685B0752db11Fe6af473999A55C RELEASE=16 BLOCK=12310634 node examples/verify-release.mjs --files
```

On 10 December 2026 it printed:

```text
registry 0xD21b24aE64D82685B0752db11Fe6af473999A55C at block 12310634: build v1.0.0-beta.3
releases: 16; checking release 16 only
release 16: 725 records, sealed true, manifest bafkreiflwedcswoimat3kmgi4dgocgz7utkwih2wn7evniewet7oz23mry
manifest: committed true, header CID match, reconciled true, 725 member rows, 725 matching locators, 0 problems
versions: 725 of 725 match their digest, canonical form and CID
pairs: 725 of 725 use the hash algorithm their canonicalization page names; manifest named
index: verified (dag-pb CIDv1, raw leaves, 1 MiB chunks, 1650473 bytes, RFC 8785)
files: 6804 of 6804 match their size, SHA-256 and CID (420052886 bytes)
OK: release 16 checked, of the registry's 16
```

Block 12,310,634 was then the finalized block. At that block, run without `RELEASE`, it printed `OK:
16 of the registry's 16 releases checked`.

### Profile V1.3 schemas

On 5 December 2026 the owner Safe registered the nine `PRV_*_V1.3` schemas of the draft
provenance profile V1.3. One Safe transaction at Safe nonce 239 made nine `registerSchema` calls
through MultiSendCallOnly:
[`0x7037db0f9e8dea228e2ad095bc74aa0d2536a22c36ea2cf9cd98c5bdccac9313`](https://eth-sepolia.blockscout.com/tx/0x7037db0f9e8dea228e2ad095bc74aa0d2536a22c36ea2cf9cd98c5bdccac9313),
block 12,277,164, 8,175,180 gas. Each schema is registered by the Keccak-256 and raw CID of its
RFC 8785 document, with no document on chain, as the V1.2 schemas are. Each literal, ID, digest and
CID equals the toolkit's `profile/profile.json` at `v0.6.0`, and 6529's IPFS gateway serves each
document by its CID. The registry now lists 18 schemas, 9 of V1.2 and 9 of V1.3. No release on it
uses a V1.3 schema yet.

On 5 December 2026, at block 12,277,164, toolkit v0.5.5's `readRegistrations` read 3
canonicalizations, 9 record types and 18 schemas, and each matched `profile/profile.json` at toolkit
commit `9f6a733`, whose literals, digests and CIDs `v0.6.0` keeps.

## Earlier test registries

Four earlier test registries stay on Sepolia with the same owner Safe, from builds before this one.
All four are verified on Sourcify (exact match) and Blockscout.

| Registry | Build (runtime code hash) | What it holds |
| --- | --- | --- |
| [`0x10e1c00D13c9281d9aed0c8581C41fEA95C2bc03`](https://eth-sepolia.blockscout.com/address/0x10e1c00D13c9281d9aed0c8581C41fEA95C2bc03), the beta.1 registry | `v1.0.0-beta.1`, `0xcb3d55665a7e9385d97c0bcbf69f0b0b8f8aaa0285aeadb19dfaa5f2705a1bd5` | The catalog's three releases of 28 and 29 November 2026: 4,499 versions of 3,447 subjects, under profiles V1.1 and V1.2. Its release record is [`sepolia-v1.0.0-beta.1.json`](../deployments/sepolia-v1.0.0-beta.1.json). Frozen since 4 December 2026, with the beta.3 registry as its successor. |
| [`0xFF4d580292E85A9532E7653fadFD53F97cdA6B5e`](https://eth-sepolia.blockscout.com/address/0xFF4d580292E85A9532E7653fadFD53F97cdA6B5e) | `0xcda6420e706dcdcea09342b20168921b35f50ca3d87413665b700370f9fc50a9` | The catalog as provenance profile V1.0 records. The beta.1 registry's declaration names it as its predecessor. |
| [`0xee91c45A1893fbb45ce8EeA170eF05d8d85bb850`](https://eth-sepolia.blockscout.com/address/0xee91c45A1893fbb45ce8EeA170eF05d8d85bb850) | `0x82c7eb55636df0586e996047eb6d92cb49de2181258b49eddad199d261af4842` | The catalog in the Museum's own record types, its texts as a draft document type, and the file index. 507 payloads of the current release 1 cite versions there as evidence. |
| [`0x0e289576c7565D29018134517309668946Ffc912`](https://eth-sepolia.blockscout.com/address/0x0e289576c7565D29018134517309668946Ffc912) | `0x82c7eb55636df0586e996047eb6d92cb49de2181258b49eddad199d261af4842` | Three records from [`museum-vectors.json`](../test/fixtures/museum-vectors.json), a test of the deploy script and a Safe |

On 4 December 2026 the owner Safe declared the beta.3 registry the beta.1 registry's successor,
which also froze it: transaction
[`0x3646e2228dd0071948e678c1e70cf1c697bfd4d42acebaf4e69c9b2fa1135117`](https://eth-sepolia.blockscout.com/tx/0x3646e2228dd0071948e678c1e70cf1c697bfd4d42acebaf4e69c9b2fa1135117),
block 12,272,235. From that block, `successor()` returns
`0xD21b24aE64D82685B0752db11Fe6af473999A55C`, `frozen()` returns true and `frozenAt()` returns
1796423916. The beta.1 registry keeps its three releases.

```bash
cast call 0x10e1c00D13c9281d9aed0c8581C41fEA95C2bc03 "successor()(address)" --rpc-url $RPC_URL
cast call 0x10e1c00D13c9281d9aed0c8581C41fEA95C2bc03 "frozen()(bool)" --rpc-url $RPC_URL
```

The beta.1 registry's full entry, with each release's contents, transactions and checks, is in
[deployments.md at `v1.0.0-beta.3`](https://github.com/6529-Collections/6529-provenance/blob/v1.0.0-beta.3/docs/deployments.md).

The first deployment attempt on Sepolia, on 22 November 2026, ran out of gas. Forge had set its gas
limit from a local simulation of the Osaka rules, under which deployment costs about 5 million gas;
Glamsterdam charged 35.6 million. The flags in [deploying.md](deploying.md#5-deploy) take the limit
from the chain instead.
