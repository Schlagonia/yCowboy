// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.18;

import "forge-std/console2.sol";
import {Setup, ERC20, IStrategyInterface} from "./utils/Setup.sol";

contract OperationTest is Setup {
    function setUp() public virtual override {
        super.setUp();
    }

    function test_setupStrategyOK() public {
        console2.log("address of strategy", address(strategy));
        assertTrue(address(0) != address(strategy));
        assertEq(strategy.asset(), address(asset));
        assertEq(strategy.vault(), address(vault));
        assertEq(strategy.management(), management);
        assertEq(strategy.performanceFeeRecipient(), performanceFeeRecipient);
        assertEq(strategy.keeper(), user);
    }

    function test_operation(uint256 _amount) public {
        // Cap to stay within pool swap limits on fork
        vm.assume(_amount > minFuzzAmount && _amount < 1_000e6);

        // Deposit into strategy
        mintAndDepositIntoStrategy(strategy, user, _amount);

        assertEq(strategy.totalAssets(), _amount, "!totalAssets");
        assertGt(vault.balanceOf(address(strategy)), 0, "!vault balance");

        // Earn Interest
        skip(2 days);

        // Simulate vault rewards
        uint256 wantRewards = (_amount * 50) / 1000; // 0.5% rewards
        airdrop(asset, address(strategy), wantRewards);

        // Report profit
        vm.prank(user);
        (uint256 profit, uint256 loss) = strategy.report();

        // Check return Values
        assertEq(profit, 0, "!profit");
        assertEq(loss, 0, "!loss");

        skip(strategy.profitMaxUnlockTime());

        uint256 balanceBefore = asset.balanceOf(user);

        // Withdraw all funds
        uint256 shares = strategy.maxRedeem(user);
        vm.prank(user);
        strategy.redeem(shares, user, user);

        // Allow for small rounding loss from 4626 vault share conversion
        assertApproxEqAbs(
            asset.balanceOf(user),
            balanceBefore + _amount,
            3,
            "!final balance"
        );
    }
}
