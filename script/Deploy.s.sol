// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script} from "forge-std/Script.sol";
import {TrueMarketsCowboyVaultFactory} from "../src/TrueMarketsCowboyVaultFactory.sol";
import {console2} from "forge-std/console2.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {IStrategyInterface} from "../src/interfaces/IStrategyInterface.sol";
contract Deploy is Script {

    address public management = 0x1b5f15DCb82d25f91c65b53CEe151E8b9fBdD271;
    address public performanceFeeRecipient = 0x1b5f15DCb82d25f91c65b53CEe151E8b9fBdD271;
    address public emergencyAdmin = 0x1b5f15DCb82d25f91c65b53CEe151E8b9fBdD271;
    uint256 public performanceFee = 1000; // 10%

    address public vault = 0xc3BD0A2193c8F027B82ddE3611D18589ef3f62a9;
    address public want = 0xeF184a56276e126F79D1fdae072DF742e76D2381;
    address public depositor = 0x1b5f15DCb82d25f91c65b53CEe151E8b9fBdD271;
    bytes32 public poolId =
        0x8fa5a53fa3db872c0ee9c56a776b4c156c91724be2d2dc8c40529685074560bd;

    function run() public {
        vm.startBroadcast();

        TrueMarketsCowboyVaultFactory _factory = new TrueMarketsCowboyVaultFactory(
            management,
            performanceFeeRecipient,
            emergencyAdmin,
            performanceFee
        );

        console2.log("Factory deployed to", address(_factory));

        address strategy = _factory.newCowboyVault(
            vault,
            depositor,
            want,
            poolId
        );
        console2.log(
            "Deployed strategy for %s vault and %s want to %s",
            ERC20(vault).symbol(),
            ERC20(want).symbol(),
            strategy
        );

        ERC20 asset = ERC20(IStrategyInterface(strategy).asset());
        asset.approve(strategy, type(uint256).max);
        IStrategyInterface(strategy).deposit(100e6, depositor);

        console2.log("Deposited 100 into strategy");

        vm.stopBroadcast();
    }
}
