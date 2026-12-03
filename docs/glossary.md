# Glossary

Pages, NatSpec and comments use one name for each idea: the term in this table.
[WRITING.md](WRITING.md#8-use-the-glossarys-words-one-name-per-idea) gives the rule.

| Term | Meaning |
| --- | --- |
| Registry | One deployed `ProvenanceRegistry` contract. Each institution has its own. |
| Institution | The museum, collection or archive that deploys a registry and publishes to it. |
| Owner | The account that controls a registry, normally the institution's Safe. One at a time. |
| Publisher key | An account the owner authorizes to open releases, publish and seal. It cannot delete, register or manage keys. |
| Subject | The thing a record is about, named by a 32-byte subject ID. The institution decides how IDs are derived. |
| Record | What the institution says about a subject. On-chain it is a sequence of versions. |
| Version | One published state of a record: content hash, schema, locations, label, publisher and times. Numbered from 1 per subject. |
| Sequence | A version's position in the registry's publish order, numbered from 1 across all subjects. |
| Record type | The kind of record, such as `PUBLIC_ENTITY`. Set for a subject by its first version; the owner can set another while none of the subject's versions is live. |
| Schema | The JSON Schema a record's content follows, named by a literal such as `PUBLIC_ENTITY_V1`. |
| Canonicalization | The rule that turns content into the exact bytes that are hashed, such as `RFC8785_JCS`. |
| Literal | The printable ASCII name of a schema, record type or canonicalization. Its ID is `keccak256` of the literal. |
| Content hash | The algorithm, digest and canonicalization of a version's content (`HashRef`). |
| Location | Where the content can be fetched: an IPFS CID, an Arweave transaction ID, or both. |
| CID | An IPFS content identifier, stored in binary CIDv1 form. |
| Arweave ID | The 32 raw bytes of an Arweave transaction ID. |
| Label | An optional UTF-8 title of up to 256 bytes, readable without fetching the content. |
| Release | A numbered batch of versions, opened, filled and sealed, with a manifest that lists its files. |
| Manifest | The release's file inventory with hashes, referenced from the release header. |
| Deletion | The owner's removal of a version's CID, Arweave ID and label from state. The version's hashes and lineage stay, marked deleted. |
| Deletion log | The list in state of every deletion: subject, reason digest, version range, number removed and time. A deletion ID is its 1-based position. |
| Live version | A version that is not deleted. Each subject counts its live versions. |
| Publisher log, owner log | The lists in state of every publisher key grant and revocation, and of every owner, each with its time. |
| Lineage | The fields a version keeps after deletion: content hash, schema, effective time, publisher, release, sequence, publish time. |
| Freeze | The owner's permanent end to publishing, registration and key changes. Deletion and ownership transfer still work. |
| Successor | A later registry the owner names, once, to continue the record; naming it freezes this registry if it is not frozen yet. |
| Indexer | Off-chain software that rebuilds the registry from its events. |

## Words we do not use

| Instead of | Write | Why |
| --- | --- | --- |
| immutable record, permanently stored | what stays and where (lineage in state, content on IPFS or Arweave) | The owner can delete content; the claim needs its limit |
| retract, retraction | delete, deletion | The contract has one removal operation |
| erase | delete, and say what remains | A blockchain keeps its history; nothing is erased |
| tombstoned | deleted | One word for one state |
| trustless | name what a reader does not have to trust, and what they still do | Readers still trust the owner's key management and the content hosts |
| NFT registry | registry | The registry holds records about works; it holds no tokens |
