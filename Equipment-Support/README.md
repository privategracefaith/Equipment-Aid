# Mining Equipment Insurance Protocol

## Overview

The Mining Equipment Insurance Protocol is a decentralized smart contract system built on the Stacks blockchain that provides automated insurance coverage for mining operations. The platform enables risk-based insurance policies, premium management, claim processing with independent verification, and instant compensation for equipment damage through blockchain-enforced smart contracts.

## Features

- Automated insurance policy creation with customizable coverage limits
- Risk-based premium calculation (low, medium, high risk tiers)
- Monthly premium payment system with grace periods
- Claim submission and independent assessment workflow
- Instant compensation payouts for approved claims
- Multi-policy management per account
- Authorized assessor system for claim verification
- Complete audit trail of all transactions

## Contract Architecture

### Core Components

**Insurance Policies**: Comprehensive coverage records including policy holder information, coverage limits, premium amounts, risk levels, active periods, and mining location details.

**Claims Management**: Complete claim lifecycle tracking from submission through assessment to payment, with incident documentation and assessor verification.

**Premium Payments**: Automated payment processing with payment history tracking and grace period management.

**Assessor Registry**: Authorized claim assessors who independently verify and approve or reject insurance claims.

## Policy Management

### Creating a Policy

To create an insurance policy, call the `create-insurance-policy` function with the following parameters:

- `coverage-amount`: Maximum coverage limit in microSTX
- `risk-classification`: Risk level (1 = low, 2 = medium, 3 = high)
- `duration-blocks`: Policy duration in blockchain blocks
- `location-description`: Mining location (up to 100 characters)
- `total-equipment-value`: Total value of insured equipment

The premium is automatically calculated based on coverage amount, risk level, and duration. The initial premium must be paid when creating the policy.

### Premium Calculation

Premium = (Coverage Amount / 100) × Risk Factor × (Duration / 2100)

Risk factors:
- Low risk: 1x
- Medium risk: 2x
- High risk: 3x

### Paying Premiums

Premiums must be paid monthly (every 4,320 blocks) with a grace period of 1,440 blocks. Use the `pay-policy-premium` function with your policy ID to submit payment.

### Policy Cancellation

Policy holders can cancel active policies at any time using the `cancel-insurance-policy` function. Cancellation does not provide refunds for paid premiums.

## Claims Processing

### Submitting a Claim

To submit a claim for equipment damage:

1. Ensure your policy is active and premiums are current
2. Call `submit-equipment-claim` with:
   - `policy-num`: Your policy identifier
   - `claim-amount`: Requested compensation amount
   - `damage-details`: Description of incident (up to 500 characters)
   - `damage-block`: Block height when damage occurred

Claims must be for incidents that occurred during the active policy period and cannot exceed the coverage limit.

### Claim Assessment

Authorized assessors review submitted claims and make approval decisions using the `process-claim-decision` function. Assessors can:

- Approve claims with full or partial payout amounts
- Reject claims that don't meet criteria
- Only process claims with pending status

### Claim Payout

Approved claims are automatically paid out to the policy holder once processed. The payout amount is transferred from the insurance fund to the claimant's wallet, and the claim status is updated to paid.

## Authorization and Permissions

### Contract Owner Functions

Only the contract owner can:
- Add authorized claim assessors
- Withdraw funds from contract reserves
- Update minimum premium thresholds

### Assessor Functions

Authorized assessors can:
- Review and approve/reject pending claims
- Set payout amounts for approved claims

### Policy Holder Functions

Policy holders can:
- Create new insurance policies
- Pay premiums for their policies
- Submit claims for their policies
- Cancel their policies
- View their policy and claim details

## Read-Only Functions

The contract provides several query functions:

- `get-policy-details`: Retrieve complete policy information
- `get-claim-details`: Retrieve complete claim information
- `get-account-policies`: List all policies owned by an account
- `is-authorized-assessor`: Check assessor authorization status
- `get-fund-balance`: View current insurance fund balance
- `check-policy-status`: Verify if a policy is active with current payments
- `get-premium-estimate`: Calculate premium cost before creating policy

## Error Codes

- `u100`: Owner-only operation attempted by non-owner
- `u101`: Policy not found
- `u102`: Policy already exists
- `u103`: Insufficient funds for operation
- `u104`: Policy has expired
- `u105`: Policy is inactive or cancelled
- `u106`: Claim already processed
- `u107`: Invalid claim parameters
- `u108`: Premium payment overdue
- `u109`: Invalid amount specified
- `u110`: Unauthorized operation
- `u111`: Invalid input parameters

## Technical Specifications

### Block Time Reference

The contract uses Stacks blockchain blocks for time tracking:
- Monthly period: 4,320 blocks
- Grace period: 1,440 blocks
- All durations specified in blocks

### Data Limits

- Mining location: 100 characters maximum
- Damage description: 500 characters maximum
- Maximum policies per holder: 100
- Minimum premium amount: 1,000,000 microSTX (default)

### Fund Management

The contract maintains an insurance fund pool that:
- Receives all premium payments
- Pays out approved claims
- Can be withdrawn by contract owner (emergency reserves)

## Best Practices

1. Always verify policy status before submitting claims
2. Keep premiums current to maintain coverage
3. Provide detailed damage descriptions for faster claim processing
4. Regularly check policy expiration dates
5. Maintain adequate insurance fund balance for claim payouts

## Integration Guide

To integrate this contract into your application:

1. Import the contract using its deployed address
2. Call read-only functions to query policy and claim status
3. Use public functions to create policies and submit claims
4. Monitor contract events for policy and claim updates
5. Implement UI for premium payment reminders