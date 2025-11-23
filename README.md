# Noisome - Time-Locked Governance Protocol

A secure, battle-tested governance system for the Stacks blockchain that implements mandatory execution delays with community-driven cancellation mechanisms. Noisome protects DAOs and DeFi protocols from governance attacks while preserving democratic oversight and operational agility.

## Overview

Noisome introduces a three-phase security model for on-chain governance:

1. **Cancellation Window** - Community members can vote to cancel suspicious proposals
2. **Timelock Period** - Mandatory delay before execution (24 hours to 30 days)
3. **Grace Period** - Limited execution window after timelock expires

This architecture prevents rushed malicious proposals while giving stakeholders time to review, discuss, and potentially cancel harmful actions.

## Key Features

### 🛡️ Governance Attack Protection
- Mandatory time delays on all proposals prevent flash governance attacks
- Community-driven cancellation system enables democratic intervention
- Configurable vote thresholds per proposal for flexibility

### 🗳️ Democratic Cancellation
- Token holders can vote to cancel proposals during the cancellation window (~5 days)
- Automatic proposal cancellation when vote threshold is reached
- One vote per address prevents vote manipulation
- Transparent vote tracking with full audit trail

### ⚙️ Flexible Configuration
- Custom execution delays (24 hours to 30 days)
- Per-proposal cancellation thresholds
- Authorized proposer system for permissioned governance
- Optional guardian role for emergency situations

### 🔒 Security First
- Comprehensive state validation on all operations
- Protection against double-voting and replay attacks
- Grace period prevents indefinite pending proposals
- Self-execution attack prevention
- Detailed event logging for transparency

### ⚡ Gas Optimized
- Efficient data structures minimize storage costs
- Batch read operations for UI/indexer efficiency
- Single-pass vote counting with automatic state transitions
- Minimal on-chain footprint

## Use Cases

### DAO Treasury Management
Protect multi-million dollar treasuries from rushed or malicious fund transfers. Community members have time to review proposals and cancel suspicious transactions before execution.

### Protocol Upgrades
Give stakeholders adequate time to review smart contract upgrades, parameter changes, and protocol modifications. Critical for maintaining trust in decentralized systems.

### Emergency Response
During the cancellation window, the community can identify and stop exploit attempts, malicious proposals, or flawed governance decisions before they execute.

### Regulatory Compliance
Implement mandatory waiting periods that align with regulatory requirements while maintaining decentralization and community control.

## Architecture

### State Machine

Proposals flow through four distinct states:

- **PENDING (0)** - Initial state (reserved for future use)
- **QUEUED (1)** - Proposal is active and waiting for timelock expiration
- **EXECUTED (2)** - Proposal has been successfully executed
- **CANCELLED (3)** - Proposal was cancelled by community vote or guardian

### Data Structures

**Proposals Map**
- Stores complete proposal metadata including target, function, arguments
- Tracks state, timing, votes, and execution history
- Optimized for quick lookups and batch operations

**Cancellation Votes Map**
- Records individual voting decisions
- Prevents double-voting with efficient checks
- Includes block height for temporal analysis

**Authorization Maps**
- Maintains authorized proposer list
- Enables permissioned or permissionless modes
- Gas-efficient authorization checks

## Core Functions

### Proposal Creation

```clarity
(propose 
  target 
  function-name 
  arguments 
  description 
  delay 
  cancellation-threshold)
```

Creates a new time-locked proposal. Only authorized proposers can create proposals. The delay must be between minimum and maximum values.

### Proposal Execution

```clarity
(execute-proposal proposal-id)
```

Executes a proposal after the timelock expires. Must be called within the grace period. Any address can execute a valid proposal.

### Cancellation Voting

```clarity
(vote-to-cancel proposal-id)
```

Records a vote to cancel a proposal during the cancellation window. When the threshold is reached, the proposal automatically transitions to cancelled state.

### Guardian Emergency Cancel

```clarity
(guardian-cancel proposal-id)
```

Allows the contract owner to immediately cancel a proposal. Can be disabled for full decentralization. Useful during protocol maturation phase.

## Configuration Management

### Authorization

```clarity
(authorize-proposer proposer-address)
(revoke-proposer proposer-address)
```

Manage the list of authorized proposers. Enables permissioned governance for controlled rollout.

### Timelock Settings

```clarity
(update-min-delay new-delay)
```

Adjust the minimum delay requirement. Must remain within protocol bounds (24 hours to 30 days).

### Guardian Toggle

```clarity
(toggle-guardian)
```

Enable or disable the emergency guardian cancellation feature. Allows protocols to progressively decentralize.

## Read-Only Functions

### Proposal Information

```clarity
(get-proposal proposal-id)
(get-proposal-state proposal-id)
(get-proposals-batch proposal-ids)
```

Retrieve complete proposal data, state information, and batch queries for efficient UI updates.

### Execution Status

```clarity
(is-executable proposal-id)
(blocks-until-execution proposal-id)
(are-executable-batch proposal-ids)
```

Check if proposals can be executed and calculate remaining wait times.

### Cancellation Status

```clarity
(is-in-cancellation-window proposal-id)
(cancellation-window-remaining proposal-id)
(has-voted-to-cancel proposal-id voter-address)
```

Monitor cancellation window status and individual voting records.

### Protocol Configuration

```clarity
(get-proposal-counter)
(get-min-delay)
(get-contract-owner)
(is-guardian-enabled)
```

Query current protocol settings and configuration.

## Time Parameters

All time values are expressed in Stacks blocks (~10 minutes per block):

- **Minimum Delay**: 144 blocks (~24 hours)
- **Maximum Delay**: 4,320 blocks (~30 days)
- **Cancellation Window**: 720 blocks (~5 days)
- **Grace Period**: 1,440 blocks (~10 days)

These parameters ensure adequate review time while preventing indefinite pending states.

## Security Considerations

### Authorization Model

The contract supports both permissioned and permissionless modes:

- **Permissioned**: Only authorized addresses can create proposals
- **Permissionless**: Any address can propose (requires authorization changes)

### Guardian Role

The guardian provides a safety mechanism during early protocol deployment:

- Can immediately cancel malicious proposals
- Should be disabled once community governance matures
- Controlled by contract owner
- Cannot execute proposals, only cancel

### Vote Manipulation Prevention

Multiple safeguards prevent vote manipulation:

- One vote per address per proposal
- Votes recorded with block heights for analysis
- Cannot vote outside cancellation window
- Vote threshold set per proposal

### Grace Period Protection

The grace period prevents two failure modes:

- **Indefinite Pending**: Proposals must execute within grace period
- **Stale Proposals**: Old proposals cannot execute after context has changed

## Integration Guide

### For DAO Frontends

1. Query proposals using batch functions for efficient loading
2. Display cancellation window countdown and vote progress
3. Enable voting UI during cancellation window
4. Show execution eligibility and countdown timers
5. Provide execution buttons when proposals are executable

### For Protocol Developers

1. Deploy Noisome contract to mainnet/testnet
2. Authorize initial proposer addresses
3. Configure minimum delay based on security requirements
4. Integrate proposal creation into governance workflow
5. Monitor cancellation votes and proposal states
6. Implement execution triggers (manual or automated)

### For Governance Participants

1. Monitor new proposals during cancellation window
2. Review proposal details, target contracts, and parameters
3. Vote to cancel if proposal appears malicious
4. Wait for timelock expiration on legitimate proposals
5. Execute proposals during grace period

## Event Logging

All state changes emit detailed events:

- `proposal-queued` - New proposal created
- `proposal-executed` - Proposal successfully executed
- `cancellation-vote-recorded` - Vote recorded
- `proposal-cancelled` - Proposal cancelled by votes
- `guardian-cancelled` - Emergency cancellation
- `contract-initialized` - Initial deployment

Events include timestamps, actors, and relevant state data for complete auditability.

## Testing Strategy

### Unit Tests

- Proposal creation validation
- Timelock enforcement
- Cancellation vote mechanics
- State transition logic
- Authorization checks
- Grace period boundaries

### Integration Tests

- Multi-proposal workflows
- Concurrent cancellation voting
- Edge case timing scenarios
- Batch operation correctness
- Event emission verification

### Security Tests

- Unauthorized access attempts
- Double-voting prevention
- Replay attack resistance
- State manipulation attempts
- Integer overflow/underflow
- Reentrancy patterns

## Deployment Checklist

- [ ] Deploy contract to testnet
- [ ] Verify all functions work correctly
- [ ] Test cancellation voting with multiple accounts
- [ ] Validate timelock enforcement
- [ ] Test grace period expiration
- [ ] Configure initial authorized proposers
- [ ] Set appropriate minimum delay
- [ ] Deploy to mainnet
- [ ] Verify deployment on explorer
- [ ] Transfer ownership if necessary
- [ ] Announce contract address to community

## Governance Best Practices

### Proposal Creation

- Provide clear, detailed descriptions
- Link to forum discussions for context
- Set appropriate delays based on impact
- Choose reasonable cancellation thresholds
- Test proposals on testnet first

### Community Review

- Announce proposals on all communication channels
- Allow time for technical review
- Engage in discussion forums
- Address community concerns
- Be transparent about proposal motivations

### Cancellation Voting

- Vote to cancel only after careful analysis
- Provide justification for cancellation votes
- Coordinate with other stakeholders
- Monitor vote progress
- Respect community decisions

## Gas Optimization Tips

### For Proposers

- Minimize argument list size
- Use efficient data encodings
- Batch related proposals when possible
- Choose appropriate delay durations

### For Voters

- Vote during off-peak times
- Participate in early cancellation voting
- Use batch query functions for monitoring

### For Executors

- Execute during optimal gas conditions
- Monitor gas prices before execution
- Use batch executability checks

## Future Enhancements

Potential future improvements to consider:

- **Proposal Templates** - Pre-configured proposal types
- **Voting Power Integration** - Weight votes by token holdings
- **Quorum Requirements** - Minimum participation thresholds
- **Proposal Dependencies** - Chain proposals together
- **Multi-sig Execution** - Require multiple executors
- **Recursive Timelocks** - Nested proposal systems
- **Cross-chain Proposals** - Coordinate actions across chains
