# MergerSeal

On-chain approval flows for M&A transactions and corporate restructuring proposals on the Stacks blockchain.

## Overview

MergerSeal enables authorized parties to create, review, approve, and finalize merger/acquisition proposals on-chain with multi-signatory approval workflows. The contract implements a complete proposal lifecycle -- from draft creation through signatory assignment, voting, approval, and execution -- with built-in expiration, threshold-based auto-resolution, and role-based access control.

## Features

- **Multi-signatory approval workflows**: Proposals require a configurable number of approvals from designated signatories before they can be executed.
- **Full proposal lifecycle management**: Proposals move through well-defined statuses -- Draft, Open, Approved, Rejected, Executed, or Cancelled.
- **Role-based access control**: A contract owner (admin) can authorize and revoke proposal creators. Only creators manage their own proposals and signatories.
- **Configurable approval thresholds**: Each proposal defines how many signatory approvals are required, up to a maximum of 10 signatories.
- **Block-based expiration**: Proposals include a voting window defined in block height. Expired proposals cannot receive new votes.
- **Automatic resolution**: Proposals auto-approve when the approval threshold is met. Proposals auto-reject when it becomes mathematically impossible to reach the threshold.
- **Cancellation support**: Proposal creators and the contract admin can cancel proposals that have not yet been executed.

## Proposal Statuses

| Status | Value | Description |
|---|---|---|
| `STATUS_DRAFT` | `u0` | Proposal created; signatories can be added or removed. |
| `STATUS_OPEN` | `u1` | Proposal open for voting by authorized signatories. |
| `STATUS_APPROVED` | `u2` | Approval threshold met; proposal can be executed. |
| `STATUS_REJECTED` | `u3` | Threshold can no longer be met; proposal is dead. |
| `STATUS_EXECUTED` | `u4` | Approved proposal has been marked as executed. |
| `STATUS_CANCELLED` | `u5` | Proposal cancelled by creator or admin. |

## Error Codes

| Code | Constant | Description |
|---|---|---|
| `u100` | `ERR_UNAUTHORIZED` | Caller lacks permission for this action. |
| `u101` | `ERR_NOT_FOUND` | Proposal or record does not exist. |
| `u102` | `ERR_ALREADY_EXISTS` | Signatory is already assigned to this proposal. |
| `u103` | `ERR_INVALID_STATUS` | Proposal is not in the required status for this operation. |
| `u104` | `ERR_ALREADY_VOTED` | Signatory has already cast a vote on this proposal. |
| `u105` | `ERR_NOT_SIGNATORY` | Caller is not an authorized signatory for this proposal. |
| `u106` | `ERR_THRESHOLD_NOT_MET` | Total signatories is less than the required approval threshold. |
| `u107` | `ERR_INVALID_THRESHOLD` | Approval threshold is out of valid range (1 to 10). |
| `u108` | `ERR_PROPOSAL_EXPIRED` | Proposal voting window has closed. |
| `u109` | `ERR_INVALID_INPUT` | General invalid input (e.g., zero expiry, max signatories exceeded). |

## Contract Functions

### Admin Functions

#### `authorize-creator`

Grants a principal the ability to create proposals.

| Parameter | Type | Description |
|---|---|---|
| `who` | `principal` | The principal to authorize as a proposal creator. |

**Access**: Contract owner only.
**Returns**: `(ok true)`

---

#### `revoke-creator`

Revokes a principal's ability to create proposals.

| Parameter | Type | Description |
|---|---|---|
| `who` | `principal` | The principal whose creator authorization will be revoked. |

**Access**: Contract owner only.
**Returns**: `(ok true)`

---

### Proposal Lifecycle Functions

#### `create-proposal`

Creates a new M&A proposal in `DRAFT` status. The caller becomes the proposal creator.

| Parameter | Type | Description |
|---|---|---|
| `title` | `string-ascii 80` | Short title for the proposal. |
| `description` | `string-ascii 256` | Detailed description of the proposal. |
| `proposal-type` | `string-ascii 32` | Type of proposal: `"merger"`, `"acquisition"`, or `"restructuring"`. |
| `target-entity` | `string-ascii 80` | Name or identifier of the target entity. |
| `approval-threshold` | `uint` | Number of signatory approvals required (minimum `u1`, maximum `u10`). |
| `expires-in-blocks` | `uint` | Number of blocks from now until the proposal expires (must be greater than `u0`). |

**Access**: Authorized creators and contract owner.
**Returns**: `(ok uint)` -- the new proposal ID.

---

#### `add-signatory`

Adds an authorized signatory to a `DRAFT` proposal.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The ID of the target proposal. |
| `signatory` | `principal` | The principal to add as a signatory. |

**Access**: Proposal creator only.
**Returns**: `(ok true)`

---

#### `remove-signatory`

Removes a signatory from a `DRAFT` proposal.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The ID of the target proposal. |
| `signatory` | `principal` | The principal to remove. |

**Access**: Proposal creator only.
**Returns**: `(ok true)`

---

#### `open-proposal`

Transitions a `DRAFT` proposal to `OPEN` status, enabling voting. The total number of signatories must be greater than or equal to the approval threshold.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The ID of the proposal to open. |

**Access**: Proposal creator only.
**Returns**: `(ok true)`

---

#### `cancel-proposal`

Cancels a proposal. Valid for any status except `EXECUTED` and `CANCELLED`.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The ID of the proposal to cancel. |

**Access**: Proposal creator or contract owner.
**Returns**: `(ok true)`

---

### Voting Functions

#### `approve`

Casts an approval vote on an `OPEN` proposal. If the approval threshold is met by this vote, the proposal status automatically transitions to `APPROVED`.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The ID of the proposal to approve. |

**Access**: Authorized signatories who have not yet voted.
**Returns**: `(ok true)`

---

#### `reject`

Casts a rejection vote on an `OPEN` proposal. If it becomes mathematically impossible for the remaining voters to meet the approval threshold, the proposal status automatically transitions to `REJECTED`.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The ID of the proposal to reject. |

**Access**: Authorized signatories who have not yet voted.
**Returns**: `(ok false)`

---

### Execution Functions

#### `execute-proposal`

Marks an `APPROVED` proposal as `EXECUTED`.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The ID of the proposal to execute. |

**Access**: Proposal creator or contract owner.
**Returns**: `(ok true)`

---

### Read-Only Functions

#### `get-proposal`

Returns the full proposal record for a given proposal ID.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The ID of the proposal to retrieve. |

**Returns**: `(optional {...})` -- the proposal tuple, or `none` if not found.

---

#### `get-proposal-count`

Returns the current value of the proposal counter (the total number of proposals created).

**Parameters**: None.
**Returns**: `uint`

---

#### `check-signatory`

Checks whether a principal is an authorized signatory for a given proposal.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The proposal ID. |
| `who` | `principal` | The principal to check. |

**Returns**: `bool`

---

#### `get-vote`

Returns the vote record for a specific signatory on a proposal.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The proposal ID. |
| `who` | `principal` | The signatory whose vote to retrieve. |

**Returns**: `(optional { vote: bool, voted-at: uint })` -- the vote record, or `none` if no vote was cast.

---

#### `check-authorized-creator`

Checks whether a principal is authorized to create proposals.

| Parameter | Type | Description |
|---|---|---|
| `who` | `principal` | The principal to check. |

**Returns**: `bool`

---

#### `get-proposal-status`

Returns the current status code of a proposal.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The proposal ID. |

**Returns**: `(ok uint)` on success, or `(err u101)` if not found.

---

#### `is-threshold-met`

Checks whether a proposal has reached its approval threshold.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The proposal ID. |

**Returns**: `(ok bool)` on success, or `(err u101)` if not found.

---

#### `is-voting-active`

Checks whether a proposal is currently open for voting and has not expired.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The proposal ID. |

**Returns**: `(ok bool)` on success, or `(err u101)` if not found.

---

## Data Maps

| Map | Key | Description |
|---|---|---|
| `proposals` | `{ proposal-id: uint }` | Stores core proposal data including status, vote tallies, and timestamps. |
| `proposal-signatories` | `{ proposal-id: uint, signatory: principal }` | Tracks which principals are authorized to vote on each proposal. |
| `signatory-votes` | `{ proposal-id: uint, signatory: principal }` | Records individual votes with timestamps. |
| `authorized-creators` | `{ creator: principal }` | Tracks which principals are allowed to create proposals. |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v2.0 or later)
- [Stacks CLI](https://docs.stacks.co/) (for mainnet/testnet deployment)

### Setup

1. Install Clarinet if you have not already:

```bash
brew install clarinet
```

Or via cargo:

```bash
cargo install clarinet-cli
```

2. Create a new Clarinet project:

```bash
clarinet new merger-seal
cd merger-seal
```

3. Place the contract source file in the `contracts/` directory:

```
contracts/merger-seal.clar
```

4. Register the contract in `Clarinet.toml` under `[contracts]`:

```toml
[contracts.merger-seal]
path = "contracts/merger-seal.clar"
clarity_version = 2
epoch = 2.5
```

### Running Tests

Write your test files in the `tests/` directory using the Clarinet testing framework. Run them with:

```bash
clarinet test
```

### Interactive Console

Launch an interactive session to call contract functions locally:

```bash
clarinet console
```

Example session:

```clarity
;; Create a proposal
(contract-call? .merger-seal create-proposal "Acquire WidgetCorp" "Strategic acquisition of WidgetCorp for vertical integration" "acquisition" "WidgetCorp" u2 u1000)

;; Add signatories to proposal u1
(contract-call? .merger-seal add-signatory u1 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
(contract-call? .merger-seal add-signatory u1 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG)

;; Open the proposal for voting
(contract-call? .merger-seal open-proposal u1)

;; Check proposal details
(contract-call? .merger-seal get-proposal u1)
```

## Deployment

### Testnet

1. Configure your deployment plan in `settings/Devnet.toml` or generate a deployment plan:

```bash
clarinet deployments generate --testnet
```

2. Review and adjust `deployments/default.testnet-plan.yaml` as needed.

3. Apply the deployment:

```bash
clarinet deployments apply --testnet
```

### Mainnet

1. Generate a mainnet deployment plan:

```bash
clarinet deployments generate --mainnet
```

2. Review `deployments/default.mainnet-plan.yaml` carefully. Verify the deployer address, contract name, and fee settings.

3. Apply the deployment:

```bash
clarinet deployments apply --mainnet
```

**Important**: Ensure you have sufficient STX in the deployer wallet to cover transaction fees. The deployer address becomes the permanent `CONTRACT_OWNER` with admin privileges.

## Usage Workflow

1. **Admin setup**: The contract owner authorizes trusted principals as proposal creators using `authorize-creator`.
2. **Create proposal**: An authorized creator calls `create-proposal` with the deal parameters. The proposal starts in `DRAFT` status.
3. **Assign signatories**: The creator adds signatories using `add-signatory`. These are the principals who will vote on the proposal.
4. **Open for voting**: Once enough signatories are assigned (at least equal to the approval threshold), the creator calls `open-proposal`.
5. **Voting**: Each signatory calls `approve` or `reject`. Votes are final and cannot be changed.
6. **Resolution**: The proposal automatically transitions to `APPROVED` when the threshold is met, or to `REJECTED` when approval becomes impossible.
7. **Execution**: The creator or admin calls `execute-proposal` to mark an approved proposal as executed.

## Security Considerations

- The `CONTRACT_OWNER` is permanently set to the deployer's `tx-sender` at deployment time and cannot be transferred.
- Signatories can only be added or removed while a proposal is in `DRAFT` status, preventing manipulation during an active vote.
- Each signatory can vote exactly once per proposal. Votes cannot be changed after submission.
- Proposals enforce block-height-based expiration. No votes can be cast after the expiration block.
- The maximum number of signatories per proposal is capped at 10 to bound on-chain storage and prevent abuse.

## License

This project is provided as-is. See the repository for license details.