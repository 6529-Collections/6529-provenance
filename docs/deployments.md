# Deployments

The 6529 Network Museum's catalog is on Ethereum mainnet, in one registry of release `v1.0.0`.
Its release 1, sealed on 11 December 2026, holds the whole catalog under the provenance
profile V1.3: 3,676 records, one for each subject, each at version 1
([Ethereum mainnet Museum registry](#ethereum-mainnet-museum-registry)).

The catalog was tested on Sepolia first, on a registry with the code of `v1.0.0` and on registries
of earlier builds. [sepolia-registries.md](sepolia-registries.md) gives their addresses, releases,
transactions and checks. Nothing here is audited, and no audit is planned.

The content the mainnet and Sepolia Museum registries point to is pinned on one service, 6529's
IPFS node. The registries' hashes check a copy found anywhere else, but no copy is held outside 6529
yet, so the content stays fetchable only while that service keeps it.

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
| Release record | [`mainnet-v1.0.0.json`](../deployments/mainnet-v1.0.0.json) |

The deployment transaction sent the CREATE2 factory this salt, then the 24,014 bytes of creation
code, then the Safe as the owner word, and the registry is at the address they give. The
constructor made the Safe the owner. On 12 December 2026 the registry's code hashed to the runtime
hash above. `owner()` was the Safe, `pendingOwner()` the zero address, `frozen()` false and
`successor()` the zero address. `supportsInterface` answered true for `0x01ffc9a7` (ERC-165) and
`0xbaf53c64` (`IProvenanceRegistry`), and false for `0xffffffff`.

### How it was deployed and published

The Museum's own release tool sent the deployment and release 1, not
[`Deploy.s.sol`](../script/Deploy.s.sol). Its release record,
[`mainnet-v1.0.0.json`](../deployments/mainnet-v1.0.0.json), lists all 51 transactions with their
blocks, times, gas and prices, read from the chain. How the tool was run is the operator's
statement.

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

The deployment was mined at 19:29:35 UTC on 11 December 2026, and the Safe's transaction, Safe nonce
0, at 22:23:11 UTC. The key opened release 1 at 22:23:23 UTC and sealed it at 22:39:11 UTC, in
blocks 26,609,937 to 26,610,016. With the deployment, the key sent 50 transactions, nonces 0 to 49,
each listed in the release record. They used 679,820,790 gas and cost 0.124613 ETH, at 0.106 to
0.239 gwei. The largest publish transaction used 14,764,672 gas, under the cap of 16,777,216 per
transaction (EIP-7825).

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

To check every sealed release, run the verify script of toolkit `v0.8.0`, which reads this registry
by default through a public endpoint. It checks the same things as for the
[Sepolia registry](sepolia-registries.md#how-to-check-it):

```bash
git clone --branch v0.8.0 https://github.com/6529-Collections/6529-provenance-app.git
cd 6529-provenance-app
pnpm install --frozen-lockfile
pnpm build
node examples/verify-release.mjs --files
```

On 12 December 2026 it printed:

```text
registry 0x03412407fB9B9c38fFBA1046712a6d8cd9D52707 on chain 1 through ethereum-rpc.publicnode.com at block 26614238: build v1.0.0
releases: 1; checking every release that is sealed
release 1: 3676 records, sealed true, manifest bafybeia24vcgvvgzfofl7qobout52tq36vd5hbhnvfrfs37raniajbizhy
manifest: committed true, header CID match, reconciled true, 3676 member rows, 3676 matching locators, 0 problems
versions: 3676 of 3676 match their digest, canonical form and CID
pairs: 3676 of 3676 use the hash algorithm their canonicalization page names; manifest named
index: verified (dag-pb CIDv1, raw leaves, 1 MiB chunks, 1650737 bytes, RFC 8785)
files: 6805 of 6805 match their size, SHA-256 and CID (420076622 bytes)
OK: 1 of the registry's 1 releases checked
```

`RPC_URL` points the script at your own Ethereum node and `IPFS_GATEWAYS` at your own IPFS node.
`RELEASE` checks one release, and `CHAIN_ID=11155111` reads the Sepolia registry. Toolkit releases
before `v0.8.0` name this build `v1.0.0-beta.3`, the first tag with this code, and read their
Sepolia registry by default. To read this one they need `CHAIN_ID=1`, `RPC_URL` set to a mainnet
endpoint, and `REGISTRY=0x03412407fB9B9c38fFBA1046712a6d8cd9D52707`.
