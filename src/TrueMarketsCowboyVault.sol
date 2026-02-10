// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.18;

import {IStrategyInterface} from "./interfaces/IStrategyInterface.sol";
import {CowboyVault, ERC20, SafeERC20} from "./CowboyVault.sol";
import {UniswapUniversalSwapper} from "@periphery/swappers/UniswapUniversalSwapper.sol";

contract TrueMarketsCowboyVault is CowboyVault, UniswapUniversalSwapper {
    using SafeERC20 for ERC20;

    address public constant TYD = 0xb13CF163d916917d9cD6E836905cA5f12a1dEF4B;

    address public want;

    constructor(
        address _asset,
        string memory _name,
        address _vault,
        address _depositor,
        address _want,
        bytes32 _poolId
    ) CowboyVault(_asset, _name, _vault, _depositor) UniswapUniversalSwapper(0x4200000000000000000000000000000000000006) {
        want = _want;

        router = 0x6fF5693b99212Da76ad316178A184AB56D299b43;
        positionManager = 0x7C5f5A4bBd8fD63184577525326123B519429bDc;
        base = _want;

        _setV4Pool(TYD, want, _poolId);

        ERC20(asset).forceApprove(TYD, type(uint256).max);
    }

    function _yeet(uint256 _amount) internal override {
        uint256 shares = IStrategyInterface(TYD).deposit(
            _amount,
            address(this)
        );
        _swapFrom(TYD, want, shares, 0);

        ERC20(want).safeTransfer(DEPOSITOR, ERC20(want).balanceOf(address(this)));
    }

    function setWant(address _want, bytes32 _poolId) external {
        require(msg.sender == DEPOSITOR, "!depositor");
        want = _want;
        _setV4Pool(TYD, _want, _poolId);
    }
}