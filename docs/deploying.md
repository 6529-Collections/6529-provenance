# Deploying a registry

Each institution deploys its own registry, once. The constructor sets one thing, the owner,
which is normally your institution's Safe. The owner does everything else afterwards, from
registrations to releases. Deployment goes through a CREATE2 deployer, so you choose the address
before you deploy and can deploy at the same address on another chain.

The same address on two chains is the same bytecode and constructor argument, not the same
institution. Anyone can replay the deployment on another chain, and the registry there is owned by
whatever account holds the owner's address on that chain, possibly none. Readers identify a
registry by chain ID and address, and check that its owner is the institution's deployed Safe on
that chain ([integrators.md](integrators.md#check-an-address)).

The steps below were run against a local Anvil node with the Osaka hardfork, and on Sepolia for the
test registries in [sepolia-registries.md](sepolia-registries.md). The Museum's own release tool
deployed its mainnet registry from the same creation code, and `Deploy.s.sol`'s four approvals did
not run. By the operator's statement, the tool computed the address and init code hash before it
sent the deployment and checked the code and owner after it. No second person recomputed them
([deployments.md](deployments.md#how-it-was-deployed-and-published)). For the current Sepolia
registry, step 3 ran in two clones on one machine, with no second person
([sepolia-registries.md](sepolia-registries.md#how-it-was-deployed)).

## Before you start

- Foundry 1.7.1 (`foundryup --install 1.7.1`) and a clone of this repository at a tagged commit.
  The address depends on the exact bytecode, which depends on the source, the compiler version
  and the settings in `foundry.toml`. Build from the same commit on every machine that predicts
  or checks the address.
- A second person, with a machine and a clone of their own, who recomputes the values in step 3.
- The owner's address. A Safe works on any chain where it is deployed at the same address. The
  script stops with `OwnerHasNoCode` for an address without code, which catches a typo or a
  personal key. The check cannot tell a Safe from a key delegated with EIP-7702, which also has
  code.
- The values you approve before deploying, each set as an environment variable. The script
  checks all of them before it sends anything, and stops with `MissingApproval(name)` when one is
  not set:

  | Variable | Value |
  | --- | --- |
  | `PROVENANCE_CHAIN_ID` | The chain to deploy on; `WrongChain` otherwise |
  | `PROVENANCE_EXPECTED_ADDRESS` | The registry address from step 1, as step 3 confirmed it; `PredictionMismatch` otherwise |
  | `PROVENANCE_EXPECTED_RUNTIME_HASH` | `runtimeCodeHash` in the tag's [`test/snapshots/ProvenanceRegistry.code.json`](../test/snapshots/ProvenanceRegistry.code.json), as step 3 confirmed it; `RuntimeMismatch` when your build differs |

  The script also checks that the CREATE2 deployer's code is the canonical one
  (`DeployerCodeMismatch` otherwise). Only on a test network, set `PROVENANCE_TEST_NETWORK=true`:
  the three values become optional, and the owner can be an address without code. The script
  accepts the flag on Sepolia (chain ID 11155111), Hoodi (560048) and a local Anvil node (31337),
  and stops with `NotATestNetwork(chainId)` on any other chain, mainnet included. Anvil takes a
  fork's chain ID from the forked chain, so a fork of mainnet is chain 1 unless you start Anvil
  with `--chain-id 31337`.
- An RPC endpoint for the target chain.
- A deployer account with enough ether for the transaction's gas limit at its maximum fee per
  gas. A node rejects a transaction whose sender cannot pay for the whole limit. Deploying the
  current code used 5,226,726 gas on Anvil under the Osaka rules. Release `v1.0.0-beta.3` used
  37,015,619 on Sepolia, which runs Glamsterdam ([gas.md](gas.md)). The limit Forge sets is
  higher, by 10% with the flags in step 5. The deployer has no power over the registry after the
  transaction, so any funded account works.
  Keep its key in Foundry's keystore (`cast wallet import deployer --interactive`), never in a
  shell variable or file.

## 1. Choose a salt

The registry deploys through the CREATE2 deployer at
`0x4e59b44847b379578588920cA78FbF26c0B4956C`. Its address is fixed by the bytecode, the owner
and a 32-byte salt. Print the init code hash for your owner:

```bash
forge script script/Deploy.s.sol --sig "initCodeHash(address)" $OWNER
```

The hash is the last line of the output, under `== Return ==`. The init code is the creation code
followed by the owner as one 32-byte word. The creation code hash is the same for every owner, and
the tag's code snapshot records it as `creationCodeHash`:

```bash
forge script script/Deploy.s.sol --sig "creationCodeHash()"
```

To get an address that starts with `6529`, mine a salt:

```bash
cast create2 --starts-with 6529 --init-code-hash $INIT_CODE_HASH
```

For a test owner, `cast create2` found a salt in 22 ms on a 48-thread machine and printed the
address and the salt. Each extra hex character multiplies the search by 16. Check the
prediction with the script:

```bash
forge script script/Deploy.s.sol --sig "predict(address,bytes32)" $OWNER $SALT
```

## 2. Check the owner

The registry gives the owner every power: publishing, deleting, registering names, managing keys
and freezing. Before you deploy, confirm the owner address is the Safe you intend, with the owners
and threshold you intend, and with no module, guard or fallback handler you did not intend:

```bash
cast call $OWNER "getOwners()(address[])" --rpc-url $RPC_URL
```

```bash
cast call $OWNER "getThreshold()(uint256)" --rpc-url $RPC_URL
```

`getOwners` and `getThreshold` are Safe's own read functions. If a call reverts, or returns
owners or a threshold you did not expect, the address is not that Safe. Stop there. The deploy
script's check that the owner has code does not replace this step, because an EOA delegated with
EIP-7702 has code too.

Three more settings change what the Safe does. An enabled module executes transactions from the
Safe without the owners' signatures. A guard runs before and after each Safe transaction and can
make it revert. A fallback handler answers the calls the Safe does not implement itself. List the
modules:

```bash
cast call $OWNER "getModulesPaginated(address,uint256)(address[],address)" 0x0000000000000000000000000000000000000001 10 --rpc-url $RPC_URL
```

It prints up to ten enabled modules, then where the next page starts. While that second value is
not `0x0000000000000000000000000000000000000001`, run the call again with it in place of the first
argument, and read each page. A Safe with no module prints `[]` and
`0x0000000000000000000000000000000000000001`. Stop at any module you did not intend.

Safe v1.4.1 has no read function for the guard or the fallback handler. Each is an address in a
storage slot named by a hash: the guard at `keccak256("guard_manager.guard.address")`
([GuardManager.sol, line 42](https://github.com/safe-fndn/safe-smart-account/blob/v1.4.1/contracts/base/GuardManager.sol#L42)),
the fallback handler at `keccak256("fallback_manager.handler.address")`
([FallbackManager.sol, line 14](https://github.com/safe-fndn/safe-smart-account/blob/v1.4.1/contracts/base/FallbackManager.sol#L14)).
Read the guard:

```bash
cast storage $OWNER 0x4a204f620c8c5ccdca3fd54d003badd85ba500436a431f0cbda4f558c93c34c8 --rpc-url $RPC_URL
```

A Safe with no guard prints the zero word. Then read the fallback handler:

```bash
cast storage $OWNER 0x6c9a6c4a39284e37ed1cf53d337577d14212a4870fb976a4366c693b939918d5 --rpc-url $RPC_URL
```

It prints the zero word when no handler is set, or the handler's address in the low 20 bytes.
Expect the handler you chose, such as CompatibilityFallbackHandler v1.4.1 at its canonical address
in Safe's
[deployment list](https://github.com/safe-global/safe-deployments/blob/main/src/assets/v1.4.1/compatibility_fallback_handler.json),
`0xfd0732Dc9E303f09fCEf3a7388Ad10A83459Ec99`. Stop at a guard or a handler you did not intend. On
6 December 2026 the owner Safe of the Sepolia Museum registry printed `[]` and the
`0x…0001` start for its modules, the zero word for its guard, and
`0x000000000000000000000000fd0732dc9e303f09fcef3a7388ad10a83459ec99` for its fallback handler.

## 3. Have a second person recompute the values

Steps 1 and 2 ran on one machine, from one clone. A changed clone or a compromised machine can
print a wrong address and wrong hashes, and every later check by the script compares the build
with values from that same build. The runtime code hash does not cover the constructor. A
constructor that also writes other state, such as a publisher key, can return the same runtime
code. The address covers the creation code, constructor included, through the init code hash.

Before the Safe's owners accept the values, a second person recomputes them on another machine,
from a clone of their own. `TAG` is the release tag you deploy, and `OWNER` and `SALT` are the
values from steps 1 and 2:

```bash
git clone https://github.com/6529-Collections/6529-provenance
cd 6529-provenance
git checkout $TAG
git rev-parse HEAD
git submodule update --init
forge build
forge script script/Deploy.s.sol --sig "creationCodeHash()"
forge script script/Deploy.s.sol --sig "runtimeHash()"
forge script script/Deploy.s.sol --sig "initCodeHash(address)" $OWNER
forge script script/Deploy.s.sol --sig "predict(address,bytes32)" $OWNER $SALT
python tools/check_snapshots.py
```

`git rev-parse HEAD` prints the tag's commit. The two code hashes must equal `creationCodeHash` and
`runtimeCodeHash` in the clone's `test/snapshots/ProvenanceRegistry.code.json`, and
`check_snapshots.py` fails when the build differs from that file. The commit, both code hashes, the
init code hash and the address must equal the first machine's. If any value differs, stop until
you know why. The Safe's owners accept the values only when the two machines agree, and the release
record keeps them with the second person's name ([step 6](#6-check-the-deployment)).

## 4. Simulate

Set the five values first, from your institution's reviewed release record, which holds the values
both machines agreed on in step 3. `OWNER` is the Safe you checked in step 2, and `SALT` and
`ADDRESS` are the salt and address from step 1. `CHAIN_ID` comes from the record, not from the
endpoint: `11155111` for Sepolia, `1` for Ethereum mainnet. An approval read from the RPC you are
about to check would approve whatever chain that RPC serves. The runtime hash comes from the record
too: a value read from this clone's snapshot would approve whatever this clone builds. With the
record's path as `RECORD`, in the format of the records in [`deployments/`](../deployments):

```bash
CHAIN_ID=$(jq -r .chainId "$RECORD")
RUNTIME_HASH=$(jq -r .contract.runtimeCodeHash "$RECORD")
```

Then compare the chain the endpoint serves with the one you approved, and stop if they differ. The
command fails with a non-zero status, so a script run with `set -e` stops there:

```bash
test "$(cast chain-id --rpc-url $RPC_URL)" = "$CHAIN_ID" || { echo "wrong chain: stop"; false; }
```

The script makes the same comparison before it broadcasts, and stops with
`WrongChain(expected, actual)`.

Then pass them to the script and simulate:

```bash
export PROVENANCE_OWNER=$OWNER PROVENANCE_SALT=$SALT PROVENANCE_CHAIN_ID=$CHAIN_ID
export PROVENANCE_EXPECTED_ADDRESS=$ADDRESS PROVENANCE_EXPECTED_RUNTIME_HASH=$RUNTIME_HASH
forge script script/Deploy.s.sol --rpc-url $RPC_URL
```

Without `--broadcast`, Forge only simulates. The script prints the chain ID, the build's runtime
code hash and the predicted address. It stops with `PredictionMismatch(expected, predicted)` if
the address differs from `PROVENANCE_EXPECTED_ADDRESS`, and with `RuntimeMismatch` if the build's
code differs from `PROVENANCE_EXPECTED_RUNTIME_HASH`. Either means a different commit, compiler
setting, owner or salt; find out which before you go on.

## 5. Deploy

```bash
forge script script/Deploy.s.sol --rpc-url $RPC_URL --account deployer --broadcast --verify
```

The environment from step 4 still holds the approved values.

`--verify` needs `ETHERSCAN_API_KEY` set. Without it, leave the flag out and verify afterwards
with `forge verify-contract`. Sourcify (`--verifier sourcify`) and Blockscout need no key. For
Blockscout on Sepolia:

```bash
forge verify-contract --chain 11155111 --verifier blockscout --verifier-url https://eth-sepolia.blockscout.com/api/ --constructor-args $(cast abi-encode "constructor(address)" $OWNER) $ADDRESS src/ProvenanceRegistry.sol:ProvenanceRegistry
```

On a chain that runs Glamsterdam, add `--skip-simulation --gas-estimate-multiplier 110`. Foundry
1.7.1 simulates the Osaka rules and sets a gas limit of about 7 million, which runs out under
Glamsterdam's state gas. With these flags the limit comes from the chain's `eth_estimateGas`. The
first Sepolia attempt ran out of gas without them
([sepolia-registries.md](sepolia-registries.md#earlier-test-registries)).

After deploying, the script checks that the new registry's code hash is the build's and that its
owner is the one you set. If a registry already exists at the predicted address with the same
code and owner, the script prints `already deployed; nothing to do` and sends nothing. If the
code there differs, it stops with `ExistingDeploymentHasOtherCode`. If the owner differs, it stops
with `ExistingDeploymentHasOtherOwner`.

To deploy on another chain at the same address, run the same commands with that chain's RPC
endpoint and chain ID. The CREATE2 deployer must exist there with its canonical code; the script
stops with `DeployerCodeMismatch` if it does not.

## 6. Check the deployment

Check the mined transaction, then the code and owner at the block it was mined in, so every check
reads the same state. Forge records the transaction hash in
`broadcast/Deploy.s.sol/$CHAIN_ID/run-latest.json`:

```bash
TX=$(jq -r '.receipts[0].transactionHash' broadcast/Deploy.s.sol/$CHAIN_ID/run-latest.json)
cast receipt $TX --rpc-url $RPC_URL
```

The receipt's `status` must be 1. Take its `blockNumber` as `BLOCK` and read the registry there:

```bash
cast call $ADDRESS "owner()(address)" --block $BLOCK --rpc-url $RPC_URL
```

It prints the owner, which must be `$OWNER`. Then check the code:

```bash
cast codehash $ADDRESS --block $BLOCK --rpc-url $RPC_URL
```

Run the same reads through a second endpoint or an explorer you did not use to deploy, so one RPC
cannot answer for itself. Then complete the release record. The records in
[`deployments/`](../deployments) use these fields:

| Field | Value |
| --- | --- |
| `chainId`, `registry`, `owner.address` | The chain ID, the registry's address and the owner |
| `contract.release`, `contract.tagCommit` | The tag and its commit |
| `contract.runtimeCodeHash`, `contract.creationCodeHash` | The two code hashes in the tag's code snapshot |
| `deployment.salt`, `deployment.initCodeHash`, `deployment.predictedAddress` | The salt, the init code hash for the owner, and the address they give |
| `deployment.secondCheck` | Who recomputed the values in step 3, on which machine, and the values they got |
| `deployment.approvals` | The values the script was given in step 4 |
| `deployment.transaction`, `deployment.block`, `deployment.gasUsed` | The deployment transaction, its block and its gas |
| `deployment.checkedAfter` | The owner and code hash read at that block, and the endpoints that answered |

The record of `v1.0.0-beta.1` predates `contract.creationCodeHash`, `deployment.initCodeHash` and
`deployment.secondCheck`. The mainnet record,
[`mainnet-v1.0.0.json`](../deployments/mainnet-v1.0.0.json), has no `deployment.approvals`,
since `Deploy.s.sol` did not run, and lists the publisher key's transactions under
`publisherKeyTransactions`. Its `deployment.checkedAfter` was read at a block after release 1,
because the endpoint serves recent state only.

The code hash must equal `runtimeCodeHash` in
[`test/snapshots/ProvenanceRegistry.code.json`](../test/snapshots/ProvenanceRegistry.code.json) at
the commit you deployed from. `python tools/check_snapshots.py` fails when the build's code no
longer matches that file, so the recorded hash is the hash of the committed source.

Then check that each explorer you verified on shows the source. The build keeps the compiler's
metadata hash, so Sourcify can report an exact match. For the Sepolia registries it did, and
Blockscout shows them verified. None of them has been verified on Etherscan
([sepolia-registries.md](sepolia-registries.md)).

## 7. Register names, from the Safe

Before the first release, the owner registers the canonicalizations, record types and schemas
your records use. For records hashed as RFC 8785 canonical JSON, send these calls from the Safe:

1. `registerCanonicalization("RFC8785_JCS", specCid)`, where `specCid` points to a document
   describing your canonical form, or is empty.
2. `registerRecordType(literal)` for each record type.
3. `registerSchema(literal, documentHash, cid, document)` for each schema. Passing the document
   bytes stores them on-chain. A 21,984-byte schema took about 4.9 million gas
   ([gas.md](gas.md)).

A registration cannot be changed or removed, so check every literal and hash before the Safe
signs. These calls can go in your first release's Safe transaction
([publishing.md](publishing.md#what-one-release-contains)).
