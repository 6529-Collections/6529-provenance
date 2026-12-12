# 6529 Provenance

NFTs made digital art permanent. The token and its whole ownership history are on-chain, where
anyone can see them. What gives a work its meaning has no such home: why a museum collected it,
what its curators wrote about it, where it sits in the artist's body of work and where it has been
shown. That knowledge lives on websites, in catalogs and on platform profiles, and those disappear.
6529 Provenance puts it on Ethereum, beside the art, the way most NFTs keep the work itself, with
hashes and history on-chain and files on IPFS or Arweave. Each statement's hash, its date and the
account that published it stay on Ethereum beside the token, with every later correction and
deletion. The files stay readable while IPFS or Arweave keeps a copy, and the hashes check any copy
found later.

A museum, a collection or an artist deploys a registry of its own. A museum keeps its accessions,
wall texts and decisions there. An artist keeps a catalogue raisonné, and a collector keeps the
research and history behind the works they hold. The registry belongs to whoever deploys it: no platform hosts
it, and nobody has to grant access.

Anyone can read the record straight from Ethereum, without asking its owner or relying on 6529. A
wallet or marketplace can show a museum's label beside the token, and a researcher can download a
whole catalog with its history. Every statement carries the account that made it and its date. A
correction is kept beside the statement it replaces, so a reader sees what changed and when.

The owner decides what the record says. Only the owner account, normally a Safe for an
institution, and the publisher keys it authorizes can write. The contract has no function that takes or
sends money and cannot be upgraded, so the rules a reader checks today are the rules it runs.

## Museum standards

6529 Provenance supports several widely used
[museum cataloging conventions](docs/museum-standards.md), all of them optional. For artists, it
supports [Getty ULAN](https://www.getty.edu/research/tools/vocabularies/ulan/) and
[Wikidata](https://www.wikidata.org/) IDs, which help readers find the same person across museum
and library collections. For works, it supports both accession numbers and on-chain token
identifiers, so a single record can link to your catalog and the blockchain.

Dates can use the Library of Congress’s [EDTF](https://www.loc.gov/standards/datetime/) format to
capture descriptions such as “about 1960” or “spring 2021.” Work types, materials and roles can use
terms from the [Getty Art & Architecture Thesaurus](https://www.getty.edu/research/tools/vocabularies/aat/).
These shared conventions make it easier to connect records with Getty and Wikidata and to export
them using [CIDOC CRM](https://cidoc-crm.org/) or [Linked Art](https://linked.art/).

## See it

The 6529 Network Museum's catalog is the first record. On Ethereum mainnet, release 1 of its
registry holds the whole catalog: 3,676 records, one for each subject, sealed on 11 December 2026
([deployments.md](docs/deployments.md#ethereum-mainnet-museum-registry)). Before that, a registry
on the Sepolia test network took the same subjects in sixteen releases, 5,469 versions in all.
[6529.io/museum/network](https://6529.io/museum/network) shows the catalog with a reader of its
own. The 6529.io server builds the pages from records it has checked against the chain. Your
browser checks each image against its hash before showing it, and checks each subject's current
version against the chain when you press Verify. Since 5 December 2026 the page reads the Sepolia
registry.
The verify script in
[6529-provenance-app](https://github.com/6529-Collections/6529-provenance-app#check-the-live-release-yourself)
checks a whole release from the chain and IPFS: for mainnet release 1, all 3,676 records and 6,805
files ([deployments.md](docs/deployments.md#how-to-check-the-mainnet-registry)).

**Status:** release `v1.0.0` runs the Museum's registry on Ethereum mainnet, owned by a 1-of-1 Safe.
It has the code of `v1.0.0-beta.3`, which runs the Museum's test registry on Sepolia. It has not
been audited, and no audit is planned: it moves no money, each registry has one owner, and an owner
who finds a flaw moves to a fixed registry ([SECURITY.md](SECURITY.md)). The registries and their
transactions are in [deployments.md](docs/deployments.md).

## Limits

- Whoever holds the owner's keys controls the record.
- Files on IPFS stay available while someone keeps a copy, and files on Arweave while the Arweave
  network serves them. Their hashes stay on Ethereum either way, so a copy found later can still be
  checked.
- A deletion clears a version's file locations and its label. Its hash, its date, and the deletion
  with the hash of its stated reason stay on the record.
- A match shows that the bytes are the ones published to the registry. It does not show that what
  they say is true.

[SECURITY.md](SECURITY.md#known-limits) has the full list.

## How it works

- Each record is a series of versions. A version commits to its content by hash, names its schema
  and file locations, and keeps the account that published it and the time.
- Versions are published in numbered releases, each with a manifest of its files. A release can
  span several transactions.
- Schemas, record types and canonical forms are registered by name, such as `PUBLIC_ENTITY_V1`.
- Everything is readable from contract state, and every stored field is also emitted in an event,
  so an indexer can rebuild the registry from logs.
- With the same owner, salt and build, a registry gets the same address on every chain that has
  the standard CREATE2 deployer.

[design.md](docs/design.md) gives the reason for each choice.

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
