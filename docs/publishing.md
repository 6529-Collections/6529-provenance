# Publishing to your registry

You add or change your institution's records, such as a new acquisition, a corrected catalog
entry or a new essay, by publishing a release. One Safe transaction opens the release, publishes
its records and seals it. From the same Safe you also delete versions and subjects, grant and revoke
publisher keys, move ownership to another Safe and end publishing. A publisher key the Safe
authorizes can open, publish and seal; every other action needs the Safe. The steps below assume
your registry is deployed ([deploying.md](deploying.md)).

Your registry checks who calls it, the shape of each record and the order of versions. It does
not check that a CID matches the content hash, that the content is pinned, or that the JSON
follows its schema. Your release tooling makes those checks before anyone signs. Once a version
is published, only a later version or a deletion can undo it, and both stay visible.

The Museum's Sepolia registry took its release 1, 3,467 records, through a 2-of-3 Safe in 81
transactions of 6 to 45 records ([sepolia-registries.md](sepolia-registries.md#transactions)). Its mainnet
registry took release 1, 3,676 records, from a publisher key in 47 transactions of 11 to 82
records ([deployments.md](deployments.md#mainnet-transactions)). Deletion, key revocation and
ownership transfer have not been sent on a live network. Run a full release on a test network
through your own Safe before your first mainnet release.

## What one release contains

A release is a numbered batch of versions. Send these calls in order, in one Safe transaction
through Safe's `MultiSendCallOnly`:

1. Any registrations the release needs: `registerCanonicalization`, `registerRecordType`,
   `registerSchema`. Only the owner can register, so these calls work only when the Safe itself
   is the caller. They come first because `openRelease` checks the manifest hash's
   canonicalization, which must already be registered (rule REL-3, else `UnknownCanonicalization`);
   before a registry's first release, none is.
2. `openRelease(header)`, with the CID and hash of the release manifest. The new release ID is
   `releaseCount() + 1`. Read it before you build the batch, because later calls in the same
   transaction need it.
3. One or more `publish(releaseId, records)` calls.
4. `sealRelease(releaseId, count)`, where `count` is the number of records in step 3.

If any call fails, the whole Safe transaction reverts and nothing is published.

The seal checks the number of records, not which ones. A release built in one Safe transaction
holds exactly what the Safe signed. When a publisher key fills a release over several
transactions, check the sealed release against its manifest before you announce it
([integrators.md](integrators.md#check-a-release-against-its-manifest)).

The release header's `rootCid` can name a file index for the media and other files the records
point to. The index is a JCS document that maps each file's path to its SHA-256 and IPFS CID. Pin
every file and the index on IPFS first. A reader fetches the index by `rootCid`, then any file by
its CID, and checks the file's SHA-256. IPFS chunks a file over 1 MiB, so its CID differs from its
SHA-256, and the index is how a reader finds it. The Sepolia Museum registry's release 1 names one
([sepolia-registries.md](sepolia-registries.md#what-it-holds)).

## Prepare each record

Your tooling supplies these fields for each record:

| Field | Value |
| --- | --- |
| `subjectId` | Your institution's ID for the subject, 32 bytes, never zero |
| `recordType`, `schemaId` | `keccak256` of registered literals |
| `contentHash` | Algorithm 1 (Keccak-256) or 2 (SHA-256), the digest of the canonical bytes, and the canonicalization ID |
| `effectiveAt` | When the statement takes effect, in Unix seconds, from 1 to 2^40 - 1 |
| `cid`, `arweaveId` | At least one. The content must be retrievable from each before you sign. |
| `label` | Optional title, at most 256 bytes |
| `expectedVersion` | The subject's current `versionCount`: 0 for a new subject |

Read `expectedVersion` from the registry when you build the batch. If someone publishes to the
same subject before your transaction runs, your transaction reverts with `VersionMismatch`
instead of adding a version on top of theirs.

A version identical to the subject's latest version reverts with `UnchangedRecord`, so send only
records whose content, schema, `effectiveAt`, locations or label changed. To correct only the time
a version states, publish the same content with the right `effectiveAt`.

`effectiveAt` is in seconds. A time in milliseconds later than 19:53:47.775 UTC on 3 November 2004
is above 2^40 - 1, so the whole `publish` call reverts with `InvalidEffectiveAt` and the value. An
earlier time in milliseconds passes and reads as a later time in seconds. A label over 256 bytes
reverts the call with `LabelTooLong` and the label's length. Check both before you sign.

## Batch size

How many records fit in one transaction depends on the network's rules. Under the Osaka rules,
which mainnet runs, Ethereum caps a transaction at 16,777,216 gas (EIP-7825). These are measured
whole-transaction costs on Anvil with the Osaka hardfork ([gas.md](gas.md)):

| Records in one `publish` call | Gas per record | Records per transaction, with 10% margin |
| --- | --- | --- |
| New subjects with 55-byte labels | about 223,000 | 67 |
| New subjects without labels | about 154,000 | 97 |
| New versions of existing subjects, without labels | about 117,000 | 128 |

These figures call the registry directly. A Safe transaction adds the Safe's own cost, which the
Sepolia runs did not separate from the registry's, so keep the margin.

Under the Glamsterdam rules, measured on Sepolia, new storage is charged as state gas, which
does not count against that cap. The block gas limit bounds a batch instead. A transaction must
fit in one block, and one that needs most of a block waits for a block with room. A single
simulated `publish` of 250 new subjects used 170,475,881 gas on Sepolia, whose block gas limit is
200 million. Mainnet's was 60 million on 22 November 2026, before Glamsterdam. Per record
([gas.md](gas.md#under-glamsterdam)):

| Records in one `publish` call | Gas used per record | Records whose gas used fits in 50 million, with 10% margin |
| --- | --- | --- |
| New subjects with 55-byte labels | 1,013,882 | 44 |
| New subjects without labels | 681,478 | 66 |
| New versions of existing subjects, without labels | 475,511 | 94 |

`openRelease` adds 931,187 gas to the transaction that opens the release.

Under Glamsterdam a transaction's gas limit must be well above the gas it uses, because the limit
also funds state gas up front. In a simulation on Sepolia, a Safe batch publishing 30 new subjects
used 30,514,576 gas. It reverted with a 40 million limit and succeeded with 60 million. The table
above sizes the gas a batch uses. The gas limit comes from `eth_estimateGas`, which returns the
limit that succeeds. The Sepolia Museum registry's release 1 was published with that estimate
plus 30% ([sepolia-registries.md](sepolia-registries.md#transactions)).

To size batches, pick a per-transaction budget well under the block gas limit of the network you
publish on. Size each batch so the limit `eth_estimateGas` returns stays under the budget. Never
set the limit from gas used.

A release that does not fit in one transaction spans several. Open it in the first, send `publish`
calls in each, and seal it in the last. Only the owner and your publisher keys can add to your open
release. While it is open, no other release can open.

Between those transactions, every publisher key you have authorized can add versions to the open
release or seal it ([SECURITY.md](../SECURITY.md#known-limits)). For a release the Safe publishes
over several transactions:

1. Revoke every other publisher key with `setPublisher(key, false)` before you open it, or
   authorize none. Read the keys from the publisher log as in
   [Move ownership to another Safe](#move-ownership-to-another-safe).
2. Open, publish and seal from the Safe.
3. Check that `getRelease(releaseId).sealedBy` is the Safe and that the release matches its
   manifest ([integrators.md](integrators.md#check-a-release-against-its-manifest)) before you
   announce it. Grant the keys again afterwards if you need them.

If a key opened a release before yours, revoke the key, then seal its release from the Safe with
the count `getRelease(releaseId)` reports. Revoking first stops the key from changing the count
before your seal lands. Send `setPublisher(key, false)` as a Safe transaction of its own, and sign
the seal after it lands. In one batch with the seal, the revocation fails whenever the key acts
first. A record the key adds changes the count, and a seal by the key closes the release, so the
Safe's seal reverts with `RecordCountMismatch` or `ReleaseNotOpen`. A Safe transaction signed with
`safeTxGas` 0 then reverts as a whole, the revocation with it. Sent alone, the revocation lands
whatever the key does. If a key sealed your release early, the versions published so far stay in
it; revoke the key and publish the rest in a new release.

## Gas settings for the Safe transaction

Sign release transactions with `safeTxGas` 0 and `gasPrice` 0, and let the transaction's own gas
limit cover the work. Safe v1.4.1 checks `gasleft()` against `safeTxGas` before it runs the call
([Safe.sol, line 197](https://github.com/safe-fndn/safe-smart-account/blob/v1.4.1/contracts/Safe.sol#L197)).
Under EIP-8037, `gasleft()` never returns more than about 16.7 million. A transaction signed with
a larger `safeTxGas` fails with `GS010` however much gas it carries. With `safeTxGas` 0, a failed
call reverts the whole Safe transaction (`GS013`), so a release lands whole or not at all. The
Sepolia releases were signed this way and carried about 35 million gas each. The `GS013` failure
path has been run only on a mainnet fork, under the Osaka rules
([testing.md](testing.md#safe-fork-test)).

## Encode the calls

Safe's Transaction Builder takes a contract address, an ABI and the call's arguments. To produce
raw calldata instead, use `cast calldata` with the function's full signature:

```bash
cast calldata "sealRelease(uint32,uint32)" 7 120
```

```bash
cast calldata "publish(uint32,(bytes32,bytes32,bytes32,(uint16,bytes32,bytes32),uint64,bytes,bytes32,string,uint32)[])" 7 "[(SUBJECT,RECORD_TYPE,SCHEMA,(1,DIGEST,CANONICALIZATION),EFFECTIVE_AT,CID,ARWEAVE_ID,\"LABEL\",EXPECTED_VERSION)]"
```

Replace each capitalized placeholder with its hex or decimal value. The selector of `publish` is
`0x19f8e2c2`.

## Delete a version or a subject

Delete a version when its content must come down, for example after a rights claim, a privacy
problem or a record published in error.

1. Prepare the document that explains the deletion and take its Keccak-256 hash as the reason
   digest. The registry stores only the digest, not where the document is, so also decide where
   readers will find it:
   - before a freeze, publish it as a version of a subject of its own; its content hash is then
     the reason digest, and a reader finds it among the registry's versions;
   - after a freeze no version can be published, so put the document at a location you publish
     outside the registry, such as an IPFS CID on your site or in your release record.

   Either way a reader verifies it by hashing the bytes and comparing them with the reason digest.
2. From the Safe, call one of:
   - `deleteVersion(subjectId, version, reasonDigest)` for one version;
   - `deleteVersions(subjectId, fromVersion, toVersion, reasonDigest)` for a range;
   - `deleteSubject(subjectId, reasonDigest)` for the subject and every version it has.

   One `deleteSubject` call handles a bounded history. [gas.md](gas.md#execution-only) gives the
   sizes, which depend on the record shape and on deleted versions above a live one. For a longer
   or sparse history, first delete every live version in ranges with `deleteVersions`. Then
   `deleteSubject` reads no version and works for any length. Until that last call, the subject is
   not deleted, and a publisher key can still publish a new version of it. Before a takedown that
   spans several transactions, revoke the publisher keys that can write to it. After a
   freeze no key can publish, and the ranges can go one transaction at a time.
3. Unpin the content from your IPFS node and every pinning service you control. That stops your
   own copies being served; it cannot remove copies other people pinned.
4. Check the release's manifest and file index. Deleting a version does not change its release:
   the manifest and the `rootCid` file index stay as they were published, and they can list the
   version's CID and label. Before you tell anyone a locator is gone, read those files. If they
   list it, the locator stays readable for as long as anyone holds them; you can unpin them as
   well, and the release header keeps their hashes.

The registry then stops returning the version's CID, Arweave ID and label. It records the
deletion, with its reason digest and time, in the deletion log (`deletion(deletionId)`). These
remain after a deletion:

- The version's content hash, schema, publisher, release and sequence, marked deleted.
- The original `RecordPublished` event, with the CID and label, in Ethereum's history. Archive
  nodes and block explorers keep it. Ordinary nodes can stop serving it
  ([history expiry](ethereum-roadmap.md#history-expiry-and-rebuilding-from-logs)).
- Content on Arweave. **Arweave has no delete.** Put content that can face a takedown on IPFS
  only.
- Copies other people pinned, and the release's manifest and file index with any locators they
  list.
- The CID of a version hashed with SHA-256 (algorithm 2) over the same bytes as a raw CID whose
  multihash is SHA-256. That CID is `0x01551220` followed by the retained digest, so state alone
  gives it back. Hash content that can face a takedown with Keccak-256 (algorithm 1), whose digest
  does not give the CID.

A deletion that leaves a live version under many deleted ones makes `current` read every deleted
one above it ([gas.md](gas.md#what-deleted-versions-add-to-current)). Before a freeze, publishing
a corrected version on top fixes that. After a freeze, readers use `findCurrent`
([integrators.md](integrators.md#find-a-record)).

A deleted subject comes back when the owner publishes a new version of it; a publisher key
cannot publish to it (rule DEL-6). After `deleteVersion` or `deleteVersions` alone, the subject is
not deleted, and a publisher key can still publish a new version of it. For a rights claim,
delete the subject, or revoke the keys before deleting versions.

## Correct a subject's record type

A subject's first version sets its record type. When a subject went out under the wrong type, by
mistake or from a stolen key, the Safe gives it the right one:

1. Delete every live version of the subject: `deleteSubject(subjectId, reasonDigest)`, or
   `deleteVersions` over the live ones.
2. From the Safe, publish the subject's next version with the right `recordType`, and
   `expectedVersion` equal to `subject(subjectId).versionCount`.

The registry takes that version's type as the subject's from then on (rule PUB-6). The subject
keeps its ID and its version numbers, and the deleted versions keep their lineage. A publisher key
cannot change an existing subject's record type, so step 2 needs the Safe. While any version is
live, the Safe cannot set one either, and the call reverts with `RecordTypeMismatch`.

If your subject IDs are derived from the record type, as the Museum's are
([integrators.md](integrators.md#find-a-record)), the wrong type sat on an ID derived from the
right one. Correcting it keeps that ID.

## Rotate or revoke a publisher key

If a publisher key is lost or stolen, call `setPublisher(key, false)` from the Safe at once. The
key can no longer open, publish or seal. Then review every version published with that key as
`publisher` since it was compromised. Publish corrected versions, and delete the versions that
are wrong. A subject the key published under the wrong record type gets the right one as in
[Correct a subject's record type](#correct-a-subjects-record-type). The registry keeps the key as
the publisher of everything it published, so the history shows what happened.

A publisher key cannot register, delete, manage keys or touch ownership. A compromised Safe can
do all of those, and nothing in the registry limits it. Protect the Safe with its threshold and
its signers' key management.

## Move ownership to another Safe

A transfer changes the owner and nothing else. Every publisher key the current owner authorized
stays authorized, so first revoke the keys the new owner does not keep.

1. List the keys: read `publisherChangeCount`, then `publisherChangeAt(index)` from 0. For each
   key that appears, `isPublisher(key)` says whether it is still authorized.
2. From the current Safe, call `setPublisher(key, false)` for each authorized key the new owner
   does not keep.
3. From the current Safe, call `transferOwnership(newSafe)`.
4. From the new Safe, call `acceptOwnership()`.
5. From the new Safe, check `isPublisher` again for every key in the publisher log.

Until step 4, the current Safe stays owner and can cancel with `transferOwnership(address(0))`.
Records are unaffected, and each version keeps the account that published it. After a freeze,
`setPublisher` reverts, so revoke keys before you freeze.

## End publishing

`freeze()` ends publishing for good. No release, record, registration or key change can follow,
and the call reverts while a release is open. The owner can still delete and transfer ownership
after a freeze. To continue in a new registry, deploy it first, then call
`declareSuccessor(newRegistry)`. It records the new address and freezes this registry in one call.
A registry already frozen can still name its successor once; the successor cannot change
afterwards. To move again after that, deploy the next registry and publish there, and tell readers
its address through your own channels, such as your website, since the old registry cannot name it.
