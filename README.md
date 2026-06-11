# Deliverable 5: Compliance Asset Tokenization Vault (CATVault) Documentation Guide

Welcome to the official technical documentation guide for the **CATVault** protocol implementation on the **Redbelly Network**. This vault utilizes the **OpenZeppelin ERC-4626 Tokenized Vault Standard** coupled with institutional jurisdiction verification.

---

## 1. Architectural Design Overview

The CATVault acts as a compliance-gated wrapper for Real World Assets (RWAs). It intercepts standard token interactions via internal lifecycle hooks to enforce strict regulatory boundaries before any state change occurs.

### Core Component Relationships:
* **`CATVault.sol`**: The primary smart contract inheriting from OpenZeppelin's ERC-4626 implementation. It overrides internal `_deposit` and `_withdraw` hooks.
* **`IRedbellyBusinessIdentifier.sol`**: The interface that links our vault to Redbelly's native on-chain identity protocol.
* **`MockRedbellyRegistry.sol`**: A high-fidelity testing double used to simulate authenticated user network identity data during development.

---

## 2. Technical Feature Breakdown

### A. Automatic Hook Interception
Every time a user invokes `deposit()` or `mint()`, the contract checks the user's wallet address against the Redbelly Identity Registry to retrieve their 2-letter ISO country code (e.g., `NG`, `US`).

### B. Admin-Enforced Jurisdiction Blocklist
The contract owner can dynamically restrict or grant access to entire geographic regions using the following function:
```solidity
function updateJurisdictionBlocklist(string memory jurisdictionCode, bool status) external onlyOwner;