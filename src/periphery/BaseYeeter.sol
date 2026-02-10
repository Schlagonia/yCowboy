// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.18;

import {IStrategyInterface} from "../interfaces/IStrategyInterface.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Clonable} from "@periphery/utils/Clonable.sol";

abstract contract BaseYeeter is Clonable {
    using SafeERC20 for ERC20;

    modifier onlyStrategy() {
        require(msg.sender == strategy, "not strategy");
        _;
    }

    modifier onlyDepositor() {
        require(
            msg.sender == IStrategyInterface(strategy).DEPOSITOR(),
            "!depositor"
        );
        _;
    }

    address public strategy;

    constructor() {
        original = address(this);
        strategy = address(1);
    }

    function _initialize(address _strategy) internal {
        strategy = _strategy;
    }

    function clone() external returns (address) {
        return _clone();
    }

    function yeet(uint256 _amount) external virtual onlyStrategy {
        _yeet(_amount);
    }

    function _yeet(uint256 _amount) internal virtual;

    function execute(
        address[] calldata _targets,
        uint256[] calldata _values,
        bytes[] calldata _payloads
    ) external payable onlyDepositor returns (bytes[] memory) {
        bytes[] memory results = new bytes[](_targets.length);
        for (uint256 i = 0; i < _targets.length; i++) {
            (bool success, bytes memory result) = _targets[i].call{
                value: _values[i]
            }(_payloads[i]);
            if (!success) {
                revert(string(result));
            }
            results[i] = result;
        }
        return results;
    }

    function rescue(address _token) external onlyDepositor {
        ERC20(_token).safeTransfer(
            msg.sender,
            ERC20(_token).balanceOf(address(this))
        );
    }
}
