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
        assertEq(strategy.keeper(), keeper);
    }

    function test_operation(uint256 _amount) public {
        vm.assume(_amount > minFuzzAmount && _amount < maxFuzzAmount);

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

        assertGt(want.balanceOf(strategy.YEETER()), 0, "!yeeter balance");

        // Check return Values
        assertEq(profit, 0, "!profit");
        assertEq(loss, 0, "!loss");

        skip(strategy.profitMaxUnlockTime());

        uint256 balanceBefore = asset.balanceOf(user);
        uint256 wantBalanceBefore = asset.balanceOf(user);

        // Withdraw all funds
        vm.prank(user);
        strategy.exit();

        assertGt(asset.balanceOf(user), wantBalanceBefore, "!want balance");
        assertGe(
            asset.balanceOf(user),
            balanceBefore + _amount,
            "!final balance"
        );
    }
}
