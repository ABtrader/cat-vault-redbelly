// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/extensions/ERC4626.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title IRedbellyBusinessIdentifier
 * @dev Interface requirement: Interacts with Redbelly's native on-chain business registry.
 */
interface IRedbellyBusinessIdentifier {
    function getBusinessJurisdiction(address account) external view returns (string memory);
}

/**
 * @title CATVault (Compliant Asset Tokenization Vault)
 * @dev Build requirement: Built using OpenZeppelin ERC4626 with admin-configurable jurisdiction gates.
 */
contract CATVault is ERC4626, Ownable {
    
    IRedbellyBusinessIdentifier public immutable businessIdentifierRegistry;

    // Requirement: On-chain blocklist mapping
    mapping(string => bool) private _jurisdictionBlocklist;

    // Requirement: Jurisdiction-specific custom error message
    error UnauthorizedJurisdiction(string jurisdiction);
    error InvalidJurisdictionCode();

    // Requirement: Every deposit and withdrawal must emit tracking events
    event VaultJurisdictionChecked(
        address indexed account, 
        string jurisdiction, 
        bool isAllowed, 
        string actionType
    );
    event BlocklistUpdated(string indexed jurisdiction, bool isBlocked);

    constructor(
        IERC20 _underlyingAsset,
        address _redbellyRegistry,
        string memory _name,
        string memory _symbol
    ) 
        ERC4626(_underlyingAsset) 
        ERC20(_name, _symbol)
        Ownable(msg.sender)
    {
        businessIdentifierRegistry = IRedbellyBusinessIdentifier(_redbellyRegistry);
    }

    // --- Admin Functions ---

    /**
     * @notice Admin-configurable function to manage the blocklist.
     */
    function updateJurisdictionBlocklist(string calldata countryCode, bool shouldBlock) external onlyOwner {
        if (bytes(countryCode).length == 0) revert InvalidJurisdictionCode();
        _jurisdictionBlocklist[countryCode] = shouldBlock;
        emit BlocklistUpdated(countryCode, shouldBlock);
    }

    /**
     * @notice View helper to check current status of a region.
     */
    function isJurisdictionBlocked(string calldata countryCode) external view returns (bool) {
        return _jurisdictionBlocklist[countryCode];
    }

    // --- Core ERC-4626 Interception Logic ---

    /**
     * @dev Hook intercepting token deposits to enforce restrictions.
     */
    function _deposit(
        address caller,
        address receiver,
        uint256 assets,
        uint256 shares
    ) internal override {
        // Query Redbelly's registry contract for user's jurisdiction
        string memory jurisdiction = businessIdentifierRegistry.getBusinessJurisdiction(receiver);
        
        // Requirement: Deposit from blocked jurisdictions must revert
        if (_jurisdictionBlocklist[jurisdiction]) {
            emit VaultJurisdictionChecked(receiver, jurisdiction, false, "DEPOSIT");
            revert UnauthorizedJurisdiction(jurisdiction);
        }

        // Requirement: Emit event for successful checks
        emit VaultJurisdictionChecked(receiver, jurisdiction, true, "DEPOSIT");
        super._deposit(caller, receiver, assets, shares);
    }

    /**
     * @dev Hook intercepting token withdrawals to keep strict logs.
     */
    function _withdraw(
        address caller,
        address receiver,
        address owner,
        uint256 assets,
        uint256 shares
    ) internal override {
        string memory jurisdiction = businessIdentifierRegistry.getBusinessJurisdiction(owner);
        
        // Requirement: Emit event for withdrawal checks
        emit VaultJurisdictionChecked(owner, jurisdiction, true, "WITHDRAWAL");
        super._withdraw(caller, receiver, owner, assets, shares);
    }

    /**
     * @dev Return 0 max deposit for blocked users so external systems recognize the constraint.
     */
    function maxDeposit(address receiver) public view override returns (uint256) {
        string memory jurisdiction = businessIdentifierRegistry.getBusinessJurisdiction(receiver);
        if (_jurisdictionBlocklist[jurisdiction]) {
            return 0;
        }
        return super.maxDeposit(receiver);
    }

    /**
     * @dev Return 0 max mint for blocked users.
     */
    function maxMint(address receiver) public view override returns (uint256) {
        string memory jurisdiction = businessIdentifierRegistry.getBusinessJurisdiction(receiver);
        if (_jurisdictionBlocklist[jurisdiction]) {
            return 0;
        }
        return super.maxMint(receiver);
    }
}