// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.18;

import {BaseYeeter, IStrategyInterface, ERC20} from "./periphery/BaseYeeter.sol";
import {UniswapUniversalSwapper} from "@periphery/swappers/UniswapUniversalSwapper.sol";

contract TrueMarketsYeeter is BaseYeeter, UniswapUniversalSwapper {
    address public want;

    address public asset;

    address public constant TYD = 0xb13CF163d916917d9cD6E836905cA5f12a1dEF4B;

    constructor()
        UniswapUniversalSwapper(0x4200000000000000000000000000000000000006)
    {}

    function initialize(
        address _strategy,
        address _want,
        bytes32 _poolId
    ) external {
        _initialize(_strategy);
        want = _want;

        router = 0x6fF5693b99212Da76ad316178A184AB56D299b43;
        positionManager = 0x7C5f5A4bBd8fD63184577525326123B519429bDc;
        base = _want;

        asset = IStrategyInterface(strategy).asset();
        _setV4Pool(TYD, want, _poolId);

        ERC20(asset).approve(TYD, type(uint256).max);
    }

    function setWant(address _want, bytes32 _poolId) external onlyDepositor {
        want = _want;
        _setV4Pool(TYD, want, _poolId);
    }

    function _yeet(uint256 _amount) internal override {
        uint256 shares = IStrategyInterface(TYD).deposit(
            _amount,
            address(this)
        );
        _swapFrom(TYD, want, shares, 0);
    }
}
