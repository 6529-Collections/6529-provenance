# 6529 Provenance

`ProvenanceRegistry` puts a museum's curatorial record on Ethereum. What the institution holds,
what it says about each work, and every change it makes to those statements live on a public
chain. Its hashes, versions and history do not depend on the institution's website, on 6529, or
on any service staying online. The content those hashes name is another matter: on IPFS it stays
fetchable only while someone keeps a copy. Arweave has no delete, so content stored there cannot
be taken down, by the institution or anyone else; it stays fetchable while the Arweave network
keeps serving it. A superseded version stays readable, and a takedown stays on the record with its
time and the digest of its stated reason.

Nobody grants access. Any museum, collection or archive can deploy its own registry. Anyone can
read every record from an Ethereum node, fetch the content from IPFS or Arweave, and check it
against the hash the institution published.

The institution keeps the authority to curate. Only its owner account, normally a Safe, and the
publisher keys the owner authorizes can write. Each record is a series of versions, and each
version commits to its content by hash and says where the content is stored.

The record is as trustworthy as the owner's key management. A deletion removes a version's
content locations from state, but the publishing transaction stays in Ethereum's history.
[SECURITY.md](SECURITY.md#known-limits) lists every limit.

**Status: release `v1.0.0-beta.1`, pre-audit, not deployed on Ethereum mainnet.** One Sepolia
test registry runs it and holds the 6529 Network Museum's publication catalog as records of the
draft provenance profile ([deployments](docs/deployments.md)).
[6529.io/museum/network-onchain](https://6529.io/museum/network-onchain) shows the catalog as a
preview on the Sepolia test network ([which registry it reads](docs/deployments.md)); it is not the
Museum's record. Read [SECURITY.md](SECURITY.md) before
you rely on any of it.

## What it does

- Publishes versions in numbered releases, each with a manifest of its files. A release can span
  several transactions; [publishing.md](docs/publishing.md#batch-size) gives how many records fit
  in one.
- Keeps every version: content hash, schema, locations, an optional title of up to 128 bytes,
  the publishing account and the time.
- Names schemas, record types and canonical forms by registered literals, such as
  `PUBLIC_ENTITY_V1`, and can store schema documents on-chain.
- Keeps its records, releases, registrations and deletion, publisher and owner logs in state
  with read functions, and emits every stored field in events, so an indexer can also rebuild
  the whole registry from logs. A few facts are in the logs only, such as ownership nominations
  and the order of writes within one block ([integrators.md](docs/integrators.md#what-needs-the-logs)).
- Deploys through the CREATE2 deployer at `0x4e59b44847b379578588920cA78FbF26c0B4956C`. With the
  same owner, salt and build, a registry gets the same address on every chain where that deployer
  exists and the address is unused ([deploying.md](docs/deploying.md)).

It has no function that receives or moves ether or tokens, makes no call to another contract, and cannot be upgraded. [design.md](docs/design.md)
explains each choice, and ends with a comparison with the Ethereum Attestation Service.

## Documentation

| Read | To |
| --- | --- |
| [Integrators](docs/integrators.md) | Read, verify and index records |
| [Publishing](docs/publishing.md) | Publish releases, delete, rotate keys |
| [Deploying](docs/deploying.md) | Deploy a registry for your institution |
| [Reviewing](REVIEWING.md) | Review the contract, its tests and its claims, in order |
| [Specification](docs/specification.md) | Every rule, with the tests that check it |
| [Design](docs/design.md) | What the design guarantees and the mechanism behind each guarantee |
| [Gas](docs/gas.md) | Measured costs and the Museum's estimate |
| [Testing](docs/testing.md) | Test layers, coverage, and what is not tested |
| [Development](docs/development.md) | Layout, toolchain and checks |
| [All documentation](docs/README.md) | Where each fact lives |

## Build and test

You need [Foundry](https://getfoundry.sh) 1.7.1.

```bash
git clone --recurse-submodules https://github.com/6529-Collections/6529-provenance.git
cd 6529-provenance
forge build
forge test
```

`forge test` runs the whole suite, including stateful invariants over random histories and
vectors from the Network Museum's real records. [Testing](docs/testing.md) has the count, the run
time and what the tests do not cover.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) and the [code of conduct](CODE_OF_CONDUCT.md). Report
vulnerabilities privately, as [SECURITY.md](SECURITY.md) describes.

## License

Apache License 2.0. See [LICENSE](LICENSE).
