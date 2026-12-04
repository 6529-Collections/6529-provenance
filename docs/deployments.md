# Deployments

Release `v1.0.0-beta.1` runs on one Sepolia registry, which holds the 6529 Network Museum's
publication catalog as records of the draft provenance profile. Release 1 holds it under profile
V1.1, and release 2, version 2 of every record, under profile V1.2. Release 3 adds 3,321 records
from a later state of the catalog, also under V1.2. No registry runs on Ethereum mainnet, and
nothing here is audited.

Demo: [6529.io/museum/network-onchain](https://6529.io/museum/network-onchain) is a Sepolia test
preview that has read this registry since 28 November 2026. The browser checks each record it shows
against the chain, and each image against the release's file index, before showing it. The
page is an independent reader of the same registry. On 29 November 2026 its `version` meta tag
named
[`6529seize-frontend` commit `d91c0af`](https://github.com/6529-Collections/6529seize-frontend/tree/d91c0af4634c14f5237e2fc124a4609b6c11ff53/lib/museum/onchain),
which has a registry reader and verifier of its own and no dependency on the toolkit,
`@6529-collections/provenance-core`.

The content the registry points to is pinned on one service, 6529's IPFS node. The registry's
hashes check a copy found anywhere else, but no copy is held outside 6529 yet, so the content stays
fetchable only while that service keeps it.

## Sepolia Museum registry

| | |
| --- | --- |
| Chain | Sepolia, chain ID 11155111, which runs the Glamsterdam rules |
| Registry | [`0x10e1c00D13c9281d9aed0c8581C41fEA95C2bc03`](https://eth-sepolia.blockscout.com/address/0x10e1c00D13c9281d9aed0c8581C41fEA95C2bc03) |
| Owner | 2-of-3 Safe v1.4.1 [`0x87BD1Be4FbDEf9251C318b4870542217AA2AdB68`](https://eth-sepolia.blockscout.com/address/0x87BD1Be4FbDEf9251C318b4870542217AA2AdB68), owners `0x56ec02E81f5Cd36E49cA5382A5f55a00A4906F94`, `0xd4957eFe0D658A945D33e2D285D7ef103C3669de` and `0xe98BA252eA2f4cF9a4F16De84930b9E7Ec205553`, all throwaway Sepolia test keys |
| Source | release `v1.0.0-beta.1`: runtime code hash `0xcb3d55665a7e9385d97c0bcbf69f0b0b8f8aaa0285aeadb19dfaa5f2705a1bd5`, 23,406 bytes, the values in [`ProvenanceRegistry.code.json`](../test/snapshots/ProvenanceRegistry.code.json) |
| Source verification | [Sourcify, exact match](https://repo.sourcify.dev/11155111/0x10e1c00D13c9281d9aed0c8581C41fEA95C2bc03); [Blockscout, verified](https://eth-sepolia.blockscout.com/address/0x10e1c00D13c9281d9aed0c8581C41fEA95C2bc03?tab=contract); Etherscan: not verified yet, because it needs an Etherscan API key |
| Salt | `keccak256("6529networkmuseum.sepolia.v1.0.0-beta.1")`, `0x7038f91757408bbaa52ffd97b547f9c7df871b95ba52ff0e32e4355af040374a` |
| Deployer | `0x26A3f4505145b5E6164260cc868e50ddd9863697`, a shared 6529 test key with no power over the registry |

The chain shows the deployment's inputs and result: the CREATE2 factory received this salt, the
tag's creation code and the Safe as owner, and the registry is at the address they predict. At
the deployment block the registry's code hashed to the value above and its `owner()` was the
Safe. `supportsInterface` answers true for `0x01ffc9a7` (ERC-165) and `0xbaf53c64`
(`IProvenanceRegistry`), and false for `0xffffffff`.

How the deployment was run is the operator's statement, in the release record
[`sepolia-v1.0.0-beta.1.json`](../deployments/sepolia-v1.0.0-beta.1.json), and the chain cannot
confirm it. By that record, [`Deploy.s.sol`](../script/Deploy.s.sol) ran with all four approvals
set and `PROVENANCE_TEST_NETWORK` unset: chain ID 11155111, the predicted address, the runtime
code hash and the owner Safe. The deployment was sent with `--skip-simulation`
([deploying.md](deploying.md#5-deploy) gives the reason), from a commit of the earlier development
repository whose `src/` and snapshots are identical to the tag.

### What it holds

- The profile's registrations: the canonicalizations `RFC8785_JCS`, `RAW_BYTES_LF` and
  `RAW_BYTES`, 9 record types, and the 9 `PRV_*_V1.1` schemas. Each schema is registered by the
  Keccak-256 and raw CID of its RFC 8785 document, as the profile's `profile.json` lists them. No
  schema document is stored on-chain.
- The 9 `PRV_*_V1.2` schemas of profile draft V1.2, registered the same way on 28 November 2026, so
  the registry can take V1.2 records; `schemaCount` is now 18. Each schema's ID, digest,
  canonicalization and CID equals the toolkit's
  [`profile.json`](https://github.com/6529-Collections/6529-provenance-app/blob/main/profile/profile.json).
  Version 2 of the registry declaration, in release 2, names `PRV_PROFILE_V1.2`.
- Release 1, sealed with 589 records: the registry declaration (`PRV_REGISTRY`), 146 entities, 233
  relations, 186 documents, 11 observations, 8 rights statements and 4 decisions. They are the
  Museum's catalog `6529NM-PUBCAT-92966f2` from Museum commit `92966f2`: its 402 JSON records and
  186 texts, one profile record each, and the declaration. Fields the profile has no place for sit
  unchanged under `ext."6529networkmuseum"`. A `PRV_DOCUMENT` record points at its text by SHA-256
  and CID.
- The release header. The manifest is
  `bafkreify54kj6vsc2c4kediv4ryl2orwu24zxywr7mu3qddm7nt7jxdqxe`, a 169,902-byte JCS document
  listing each record's local ID, record type, subject ID, digest and CID (Keccak-256
  `0x49d1323892f77fbb89f38a6680a36f567dd6b7b28fc949a42fa9f4d17087ba81`). The source commit is
  `92966f2`.
- The file index, named in the header's `rootCid`:
  `bafkreigocjegxscyuusqjsk53nfo6ae4ngiwucukgvhg2dnaiabe2pj2rm`, a 153,071-byte JCS document that
  maps each of the catalog's 702 paths (639 documents and 63 media files) to its `sha256`, size and
  IPFS `cid`. A file up to 1 MiB is one raw block, whose CID its `sha256` gives directly. The four
  larger files, 2400 px WebP images of 1.3 MB to 2.2 MB, are chunked, which is why their CIDs need
  the index.
- Release 2, sealed with 589 records: version 2 of every subject, under profile V1.2, from the same
  Museum commit and the same file index. Every version 2 names profile V1.2 and has a new
  `revision` reason and summary. 485 versions restate version 1 unchanged in meaning (revision
  `migration`) and keep its `effective_at`. The other 104 take `effective_at`
  2026-11-29T00:00:00Z. 5 of them are corrections: the declaration's name and profile version, the
  spelling "Casey Reas" in an agent's label and two document titles, and an essay title that gains
  its subtitle. Each pins the version it corrects in `revision.corrects`, by registry, subject,
  version and digest. 99 are updates:
  - classifications from the Getty Art & Architecture Thesaurus (AAT) on 60 records (the works, the
    token objects and media records), 68 terms in all, and 54 AAT terms on 33 creator roles;
  - Wikidata IDs on 12 artist and organization records, 6 of them with an ID from the Getty Union
    List of Artist Names (ULAN) too;
  - a licence URI on one rights record;
  - the 24 texts of *Conflict at Its Edges* now name the accession they belong to.

  Its manifest is `bafkreigf6ylp2egyomdgi5eaxbpj2mibo2s4u4zdhmu7fmnszgvyi2c3i4`, 169,902 bytes
  (Keccak-256 `0xf6985cbd237dfc2a0f402a452303e314d3716b52e1bffb11fd29c03b0eefbbeb`). Its `rootCid`
  is release 1's file index, unchanged: both release headers name
  `bafkreigocjegxscyuusqjsk53nfo6ae4ngiwucukgvhg2dnaiabe2pj2rm`, read from the registry at block
  12,237,377. The two releases share the same 702 files, 24,579,245 bytes, so a count across both
  counts each file once.
- Release 3, sealed with 3,321 records under profile V1.2, from Museum commit `c954f26`. 2,858 of
  them are new subjects at version 1: 1,205 relations, 678 entities, 409 documents, 230
  observations, 173 rights statements, 112 events and 51 decisions. They add the Museum's lot
  `6529NM.2026.007`, The Assembly Collection, with its 160 works by 70 artists, and three signed
  documents, a deed of gift and two statements, each with a record of its signature check. The
  other 463 are version 3 of earlier
  subjects: 221 relations, 146 entities, 77 documents, 8 observations, 7 rights statements and 4
  decisions.

  Each release-3 payload names a Museum file by the `ipfs://` CID of its exact bytes. By the
  operator's record, the build checked that no release-3 payload, and no current version of an
  earlier subject, names a GitHub address; every earlier subject whose version 2 did has a version 3.

  Its manifest is `bafkreieqwcqxzldu4vwtjs5yfkykeg6nsukkhzyvrquu5yzdurxf7q7izq`, 1,002,155 bytes
  (Keccak-256 `0x6cd817686b4fb011c7867bf899c009ffc9ad8b7d7c88a4934b72e9bb5ce6ef8a`, the digest the
  release header holds). Its `rootCid` is a new file index,
  `bafybeictzs67azbnam56bjchnexwx5wjnjaz3rkwuzmukfxmzg7qiyfoea`, which maps 6,345 paths to their
  files, 400,917,170 bytes in all. The index is 1,534,882 bytes, too large for one raw block of at
  most 1 MiB. It is a UnixFS file under a dag-pb root, with raw leaves and 1 MiB chunks, the layout
  the profile's
  [file-index.md](https://github.com/6529-Collections/6529-provenance-app/blob/main/profile/docs/file-index.md)
  gives for a large index. A reader fetches it by path through a gateway, or block by block.

6529's IPFS service pins every CID the registry holds: the 4,499 record payloads of the three
releases, the three manifests, the 18 schema documents, the 3 canonicalization pages, the two file
indexes and their files. Each was added through `https://api-ipfs.6529.io/api/v0/add` as raw blocks
with a 1 MiB chunker, and each returned CID was checked against the one computed from the bytes.
Folders that release-3 records name were added as UnixFS folders, each checked against its CID.

### Transactions

| Step | Transaction | Gas used |
| --- | --- | ---: |
| Deploy the registry, block 12,229,904 | `0xfe8d3f60826a605d6c1c95191f20babae981ecb70f6210244e3f9fc072a7912c` | 36,757,278 |
| Safe: 3 canonicalizations, 9 record types and 9 schemas | `0x3a5bc0a3477497c6dc71b7873047c778e9b9f7217cb41b59c1ca4535b4200852` | 13,560,006 |
| Safe: open release 1, records 1 to 43 | `0xfce22cc988aa6f0a4c4c33878ca19e7ed75745f0b264686f3ee3fcc0e9b9b03c` | 35,866,163 |
| Safe: records 44 to 86 | `0x206512315a40bd6539d595b90e125d96bcb65bee192c7ea4121f7dd0619cb703` | 35,320,829 |
| Safe: records 87 to 124 | `0x6699f60ada13ca76e814cc66d2b196c23dd061fb0cfc8639c21a74afc7b9fed5` | 35,774,742 |
| Safe: records 125 to 163 | `0xbf1e953ca6c0590c5c3b53a06a888ea7f4a5a7d16b499558c3063faeab810fc3` | 35,468,825 |
| Safe: records 164 to 208 | `0x4412a335d2c42c054de6f64a6e904fa2fa3d2fddbfdf129721b927324cff3718` | 35,802,750 |
| Safe: records 209 to 253 | `0x6e471b553ee30df591844754e7011754edaab5d1226fb5d26054a9121c081f2c` | 35,802,702 |
| Safe: records 254 to 298 | `0xc8021b35fdafa20136ec2f6e519377028d8212c349fa5c5fdb24b9c43012eda2` | 35,802,666 |
| Safe: records 299 to 343 | `0xba60410d0408ec679242eb91778000ca0fb2b4f4a4390deee94e7af65a1e3780` | 35,802,534 |
| Safe: records 344 to 388 | `0x4b4a28d4527a92e158e68b813aed0ab16e399d8d510b7984438ea9203892ad8e` | 35,811,098 |
| Safe: records 389 to 428 | `0xc8cc139c8c685ab5c29b40de9f5e3bb226f0eb9c3b8aa151f352d0308992f1ac` | 35,382,103 |
| Safe: records 429 to 465 | `0x8f7bbe2e950e08f5cde4d0aae919c2c35e5d33b3eeb64e8cb2436eed6da71476` | 35,424,529 |
| Safe: records 466 to 505 | `0x3ea65e9d946d23d35265e2db6c1799ec532dc01fa131e3fd3d63a940fc44fa54` | 36,036,291 |
| Safe: records 506 to 545 | `0xdfaadaff4150ffc49975cd160529a7df490cf44fb510a2b3d5d71b8478fc00ba` | 35,372,291 |
| Safe: records 546 to 586 | `0x29150130cce7f7e4670142b7c4e5fec2a0aeae5aa9d5cd3fc8a8672549725665` | 35,614,743 |
| Safe: records 587 to 589, seal release 1 | `0xb7df18319462b2b895938f12971e8af9fca0ab58879fbf667c6c0795a67f9d6a` | 3,285,451 |
| Safe: 9 V1.2 schemas, block 12,233,078 | `0x6ef864f3df70dc22d76b76abc61ff769f482347e61959edbaa16db182ffd7d2f` | 8,175,156 |

The deployment and release 1 used 552,885,001 gas in all, in Sepolia blocks 12,229,904 to
12,230,010; the total leaves out the later V1.2 registration. The V1.2 registration followed in
block 12,233,078: nine `registerSchema` calls in one Safe transaction through MultiSendCallOnly, at
Safe nonce 52. Two of the Safe's owners signed each Safe transaction and the deployer key submitted
it. Before the owners signed, the registrations, the release and its 589 records were run through
`eth_simulateV1` on Sepolia as calls from the Safe's address, by the operator's record.

Release 2 followed on 29 November 2026, in 11 Safe transactions through MultiSendCallOnly:

| Step | Transaction | Gas used |
| --- | --- | ---: |
| Safe: open release 2, records 1 to 57 | `0xb09515f1ed978b178aad75421f5793da3617873c4f5da3627ee3df236d938bdf` | 35,247,956 |
| Safe: records 58 to 111 | `0xd4246cc0df804ced29ebd24c559b0892797fba4237e7e6a684a99af99768040a` | 35,568,262 |
| Safe: records 112 to 160 | `0xfac3dc51e9c6517ff43eaac7e019c718b7d0e4070337bcedc1644d948e28f438` | 35,951,010 |
| Safe: records 161 to 220 | `0x2b1a7a8dee06a4e86eedcb4a0958dc03a70a56b1830705dee123c86a01301f30` | 35,335,406 |
| Safe: records 221 to 280 | `0x9bd7e84bc8188c3bec5404675e5ab36d81ee1c6d05c84f88c91ac74fbec8191d` | 35,335,418 |
| Safe: records 281 to 340 | `0x7c749357044597afde5395179b08644119ced4e1afd6bd8a529d020b1cc35aac` | 35,335,262 |
| Safe: records 341 to 400 | `0xb0283cfaf1c125b7e991a7dc3a59848fd98301555d8d790de54b6a069222e923` | 35,349,170 |
| Safe: records 401 to 449 | `0xa56d6a71931f6e8373ffdfabf606593969f2a24e7b794d06402fa1b0c2afcce9` | 35,729,895 |
| Safe: records 450 to 498 | `0x4f830c4c0b39ad9501930b8453ddff4a6390265f203e8ec652ac9814835382cd` | 35,837,484 |
| Safe: records 499 to 552 | `0x5154db50d51f70719e82947849bab4112d4c4d72b6529a44d05019ef971fc615` | 35,567,902 |
| Safe: records 553 to 589, seal release 2 | `0x3d0039fa2532ddd93ad28d2f723a0a53117fff70d9a166ddaa05687ade333f92` | 25,611,263 |

Release 2 used 380,869,028 gas in all, in Sepolia blocks 12,234,267 to 12,234,291 (03:31:12 to
03:36:12 UTC). Afterwards the registry held 2 releases and no open one, 1,178 sequences and 589
subjects, each at version 2.

Release 3 followed the same evening, in 74 Safe transactions through MultiSendCallOnly, of 34 to
60 records each. The release record,
[`sepolia-v1.0.0-beta.1.json`](../deployments/sepolia-v1.0.0-beta.1.json), lists all 74 with their
blocks, gas and record ranges. The first and last:

| Step | Transaction | Gas used |
| --- | --- | ---: |
| Safe: open release 3, records 1 to 54 | `0x76f3e326502d632e80d34970a782d4a6229f2048db75b28fa6b510a69cb99eda` | 35,296,717 |
| Safe: records 3,288 to 3,321, seal release 3 | `0x4ecf5fe138e4f759cf10c9155d47aa602666dd36ec58e107303eb586e5f6a41d` | 31,636,605 |

Release 3 used 2,634,775,913 gas in all, in Sepolia blocks 12,239,777 to 12,239,987 (23:08:24 to
23:52:48 UTC). Afterwards the registry held 3 releases and no open one, 4,499 sequences and 3,447
subjects.

### How to check it

For each record in a release's manifest, read the version it names with `getVersion`, fetch the
payload by the version's CID, and recompute Keccak-256 and the raw CID of its RFC 8785 bytes
([integrators.md](integrators.md#verify-a-record)). Then check the payload with the profile's
checker. On 28 November 2026 all 589 matched, together with the code hash and the counts: 3
canonicalizations, 9 record types, 9 schemas, 589 subjects, 1 release, 589 sequences. Every payload
also passed the profile checker under V1.1. The V1.2 registration raised the schema count to 18 and
changed nothing else. On 29 November 2026, at block 12,234,292, the toolkit's
`RELEASE=2 node examples/verify-release.mjs --files` found release 2 sealed, and its manifest
committed and reconciled with 589 matching rows. All 589 versions matched their digest, canonical
form and CID, and all 702 files of the index matched. At block 12,239,992 the same command with
`RELEASE=3`, from toolkit v0.4.2, found release 3 sealed, and its manifest committed and reconciled
with 3,321 matching rows. All 3,321 versions matched their digest, canonical form and CID. The file
index verified in its UnixFS layout, and all 6,345 of its files matched their size, SHA-256 and
CID. The tooling that built the batches is not in this repository.

## Earlier test registries

Three earlier test deployments, from builds before this release, stay on Sepolia with the same
owner Safe. They hold test data only, and this release supersedes them.

| Registry | Build (runtime code hash) | What it held |
| --- | --- | --- |
| [`0x0e289576c7565D29018134517309668946Ffc912`](https://eth-sepolia.blockscout.com/address/0x0e289576c7565D29018134517309668946Ffc912) | `0x82c7eb55636df0586e996047eb6d92cb49de2181258b49eddad199d261af4842` | Three records from [`museum-vectors.json`](../test/fixtures/museum-vectors.json), a test of the deploy script and a Safe |
| [`0xee91c45A1893fbb45ce8EeA170eF05d8d85bb850`](https://eth-sepolia.blockscout.com/address/0xee91c45A1893fbb45ce8EeA170eF05d8d85bb850) | `0x82c7eb55636df0586e996047eb6d92cb49de2181258b49eddad199d261af4842` | The same catalog in the Museum's own record types, its texts as a draft document type, and the file index |
| [`0xFF4d580292E85A9532E7653fadFD53F97cdA6B5e`](https://eth-sepolia.blockscout.com/address/0xFF4d580292E85A9532E7653fadFD53F97cdA6B5e) | `0xcda6420e706dcdcea09342b20168921b35f50ca3d87413665b700370f9fc50a9` | The same catalog as provenance profile V1.0 records |

All three are verified on Sourcify (exact match) and Blockscout. The release registry's
declaration names the last of them as its predecessor. The first deployment attempt on Sepolia,
on 22 November 2026, ran out of gas. Forge had set its gas limit from a local simulation of the
Osaka rules, under which deployment costs about 5 million gas; Glamsterdam charged 35.6 million.
The flags in [deploying.md](deploying.md#5-deploy) take the limit from the chain instead.
