// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/CATVault.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

// A simple mock token to represent our underlying asset (like a stablecoin)
contract MockERC20 is ERC20 {
    constructor() ERC20("Mock USDC", "mUSDC") {
        _mint(msg.sender, 1000_000e18);
    }
}

// A mock contract simulating Redbelly's on-chain business registry
contract MockRedbellyRegistry is IRedbellyBusinessIdentifier {
    mapping(address => string) public userJurisdictions;

    function mockUserJurisdiction(address user, string memory code) external {
        userJurisdictions[user] = code;
    }

    function getBusinessJurisdiction(address account) external view override returns (string memory) {
        return userJurisdictions[account];
    }
}

contract CATVaultTest is Test {
    CATVault public vault;
    MockERC20 public asset;
    MockRedbellyRegistry public registry;

    address public admin = address(0xAD);
    address public compliantUser = address(0x01);
    address public blockedUser = address(0x02);

    function setUp() public {
        vm.startPrank(admin);
        
        asset = new MockERC20();
        registry = new MockRedbellyRegistry();
        vault = new CATVault(asset, address(registry), "Tokenized RWA Vault", "cRWA");

        // Assign mock locations to our test accounts
        registry.mockUserJurisdiction(compliantUser, "NG");
        registry.mockUserJurisdiction(blockedUser, "US");

        // Admin rule: Add "US" to the on-chain blocklist mapping
        vault.updateJurisdictionBlocklist("US", true);

        // The admin currently holds the tokens, so the admin transfers them to the users
        asset.transfer(compliantUser, 1000e18);
        asset.transfer(blockedUser, 1000e18);

        vm.stopPrank();
    }

    // 1. Test standard successful deposits from allowed jurisdiction
    function testCompliantDepositSucceeds() public {
        vm.startPrank(compliantUser);
        asset.approve(address(vault), 500e18);
        
        // Verifies that the VaultJurisdictionChecked event emits correctly
        vm.expectEmit(true, false, false, true);
        emit CATVault.VaultJurisdictionChecked(compliantUser, "NG", true, "DEPOSIT");
        
        uint256 shares = vault.deposit(500e18, compliantUser);
        assertEq(shares, 500e18);
        vm.stopPrank();
    }

    // 2. Test blocked user deposits get stopped immediately at the front gate
    function testBlockedDepositReverts() public {
        vm.startPrank(blockedUser);
        asset.approve(address(vault), 500e18);

        // This tells Foundry: "We expect this transaction to fail/revert"
        vm.expectRevert();
        vault.deposit(500e18, blockedUser);
        vm.stopPrank();
    }

    // 3. Test successful withdrawal and event compliance metric tracking
    function testWithdrawalSucceeds() public {
        vm.startPrank(compliantUser);
        asset.approve(address(vault), 500e18);
        vault.deposit(500e18, compliantUser);

        // Expect withdrawal event tracking matching benchmarks
        vm.expectEmit(true, false, false, true);
        emit CATVault.VaultJurisdictionChecked(compliantUser, "NG", true, "WITHDRAWAL");

        vault.redeem(500e18, compliantUser, compliantUser);
        assertEq(vault.balanceOf(compliantUser), 0);
        vm.stopPrank();
    }

    // 4. Test maxDeposit and maxMint reporting functions are restricting as designed
    function testMaxDepositAndMintLimits() public {
        assertEq(vault.maxDeposit(compliantUser), type(uint256).max);
        assertEq(vault.maxDeposit(blockedUser), 0);
        assertEq(vault.maxMint(blockedUser), 0);
    }

    // 5. Test view helper function for checking current blocklist state mappings
    function testIsJurisdictionBlockedView() public {
        assertTrue(vault.isJurisdictionBlocked("US"));
        assertFalse(vault.isJurisdictionBlocked("NG"));
    }

    // 6. Test safety constraint: non-admins must never change the blocklist mapping
    function testNonAdminCannotUpdateBlocklist() public {
        vm.startPrank(compliantUser);
        vm.expectRevert();
        vault.updateJurisdictionBlocklist("CA", true);
        vm.stopPrank();
    }

    // 7. Test invalid jurisdiction input edge cases (empty country strings)
    function testInvalidJurisdictionCodeReverts() public {
        vm.startPrank(admin);
        vm.expectRevert(abi.encodeWithSelector(CATVault.InvalidJurisdictionCode.selector));
        vault.updateJurisdictionBlocklist("", true);
        vm.stopPrank();
    }
}