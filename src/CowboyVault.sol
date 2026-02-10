// SPDX-License-Identifier: AGPL-3.0
pragma solidity ^0.8.18;

import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {Base4626Compounder, ERC20} from "@periphery/Bases/4626Compounder/Base4626Compounder.sol";

interface ICowboyVaultFactory {
    function performanceFeeRecipient() external view returns (address);
    function performanceFee() external view returns (uint256);
}

abstract contract CowboyVault is Base4626Compounder {
    using SafeERC20 for ERC20;

    
    address public immutable FACTORY;

    address public immutable DEPOSITOR;


    constructor(
        address _asset,
        string memory _name,
        address _vault,
        address _depositor
    ) Base4626Compounder(_asset, _name, _vault) {
        DEPOSITOR = _depositor;
        FACTORY = msg.sender;
    }

    /**
     * @dev Internal function to harvest all rewards, redeploy any idle
     * funds and return an accurate accounting of all funds currently
     * held by the Strategy.
     *
     * This should do any needed harvesting, rewards selling, accrual,
     * redepositing etc. to get the most accurate view of current assets.
     *
     * NOTE: All applicable assets including loose assets should be
     * accounted for in this function.
     *
     * Care should be taken when relying on oracles or swap values rather
     * than actual amounts as all Strategy profit/loss accounting will
     * be done based on this returned value.
     *
     * This can still be called post a shutdown, a strategist can check
     * `TokenizedStrategy.isShutdown()` to decide if funds should be
     * redeployed or simply realize any profits/losses.
     *
     * @return _totalAssets A trusted and accurate account for the total
     * amount of 'asset' the strategy currently holds including idle funds.
     */
    function _harvestAndReport()
        internal
        override
        returns (uint256 _totalAssets)
    {
        _totalAssets = TokenizedStrategy.totalAssets();

        uint256 looseAssets = balanceOfAsset();
        uint256 currentAssets = looseAssets + valueOfVault();
        uint256 profit;
        if (currentAssets > _totalAssets) {
            profit = currentAssets - _totalAssets;

            if (profit > looseAssets) {
                _freeFunds(profit - looseAssets);
            }

            // Adjust for any rounding losses on withdraw.
            profit = Math.min(profit, balanceOfAsset());

            // If no profit return actual assets in case of loss
        } else {
            return currentAssets;
        }

        // Fees
        uint256 performanceFee = ICowboyVaultFactory(FACTORY).performanceFee();
        uint256 fee;
        if (performanceFee > 0) {
            fee = (profit * performanceFee) / MAX_BPS;
            asset.safeTransfer(
                ICowboyVaultFactory(FACTORY).performanceFeeRecipient(),
                fee
            );
        }

        uint256 remaining = profit - fee;

        _yeet(remaining);
    }

    function _yeet(uint256 _amount) internal virtual;

    /*//////////////////////////////////////////////////////////////
                    OPTIONAL TO OVERRIDE BY STRATEGIST
    //////////////////////////////////////////////////////////////*/


    /**
     * @notice Gets the max amount of `asset` that an address can deposit.
     * @dev Defaults to an unlimited amount for any address. But can
     * be overridden by strategists.
     *
     * This function will be called before any deposit or mints to enforce
     * any limits desired by the strategist. This can be used for either a
     * traditional deposit limit or for implementing a whitelist etc.
     *
     *   EX:
     *      if(isAllowed[_owner]) return super.availableDepositLimit(_owner);
     *
     * This does not need to take into account any conversion rates
     * from shares to assets. But should know that any non max uint256
     * amounts may be converted to shares. So it is recommended to keep
     * custom amounts low enough as not to cause overflow when multiplied
     * by `totalSupply`.
     *
     * @param . The address that is depositing into the strategy.
     * @return . The available amount the `_owner` can deposit in terms of `asset`
     */
    function availableDepositLimit(
        address _owner
    ) public view virtual override returns (uint256) {
        if (_owner != DEPOSITOR) {
            return 0;
        }
        return vault.maxDeposit(address(this));
    }


    function rescue(address _token) external {
        require(msg.sender == DEPOSITOR, "!depositor");
        require(
            _token != address(asset) &&
                _token != address(vault) &&
                _token != address(this),
            "bad token"
        );
        ERC20(_token).safeTransfer(
            msg.sender,
            ERC20(_token).balanceOf(address(this))
        );
    }
}
