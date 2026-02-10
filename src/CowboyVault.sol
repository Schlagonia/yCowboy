// SPDX-License-Identifier: AGPL-3.0
pragma solidity ^0.8.18;

import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {IERC4626} from "@openzeppelin/contracts/interfaces/IERC4626.sol";
import {BaseYeeter} from "./periphery/BaseYeeter.sol";
import {TokenizedStaker, ERC20} from "@periphery/Bases/Staker/TokenizedStaker.sol";

contract CowboyVault is TokenizedStaker {
    using SafeERC20 for ERC20;

    /// @notice The vault that the `asset` is deposited into.
    IERC4626 public immutable vault;

    /// @notice Optional profit handler.
    address public immutable YEETER;

    address public immutable DEPOSITOR;

    uint256 public lastRewardBalance;

    constructor(
        address _asset,
        string memory _name,
        address _vault,
        address _yeeter,
        address _depositor
    ) TokenizedStaker(_asset, _name) {
        asset.forceApprove(_vault, type(uint256).max);
        vault = IERC4626(_vault);
        YEETER = _yeeter;
        DEPOSITOR = _depositor;
    }

    /*//////////////////////////////////////////////////////////////
                NEEDED TO BE OVERRIDDEN BY STRATEGIST
    //////////////////////////////////////////////////////////////*/

    /**
     * @dev Can deploy up to '_amount' of 'asset' in the yield source.
     *
     * This function is called at the end of a {deposit} or {mint}
     * call. Meaning that unless a whitelist is implemented it will
     * be entirely permissionless and thus can be sandwiched or otherwise
     * manipulated.
     *
     * @param _amount The amount of 'asset' that the strategy can attempt
     * to deposit in the yield source.
     */
    function _deployFunds(uint256 _amount) internal override {
        vault.deposit(_amount, address(this));
    }

    /**
     * @dev Should attempt to free the '_amount' of 'asset'.
     *
     * NOTE: The amount of 'asset' that is already loose has already
     * been accounted for.
     *
     * This function is called during {withdraw} and {redeem} calls.
     * Meaning that unless a whitelist is implemented it will be
     * entirely permissionless and thus can be sandwiched or otherwise
     * manipulated.
     *
     * Should not rely on asset.balanceOf(address(this)) calls other than
     * for diff accounting purposes.
     *
     * Any difference between `_amount` and what is actually freed will be
     * counted as a loss and passed on to the withdrawer. This means
     * care should be taken in times of illiquidity. It may be better to revert
     * if withdraws are simply illiquid so not to realize incorrect losses.
     *
     * @param _amount, The amount of 'asset' to be freed.
     */
    function _freeFunds(uint256 _amount) internal override {
        // Use previewWithdraw to round up.
        uint256 shares = vault.previewWithdraw(_amount);
        shares = Math.min(shares, balanceOfVault());

        vault.redeem(shares, address(this), address(this));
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
        uint256 performanceFee = TokenizedStrategy.performanceFee();
        uint256 fee;
        if (performanceFee > 0) {
            fee = (profit * performanceFee) / MAX_BPS;
            asset.safeTransfer(
                TokenizedStrategy.performanceFeeRecipient(),
                fee
            );
        }

        uint256 remaining = profit - fee;
        asset.safeTransfer(address(YEETER), remaining);
        BaseYeeter(YEETER).yeet(remaining);
    }

    function balanceOfVault() public view returns (uint256) {
        return vault.balanceOf(address(this));
    }

    function balanceOfAsset() public view returns (uint256) {
        return asset.balanceOf(address(this));
    }

    function valueOfVault() public view virtual returns (uint256) {
        return vault.convertToAssets(balanceOfVault());
    }

    function vaultsMaxWithdraw() public view virtual returns (uint256) {
        return vault.convertToAssets(vault.maxRedeem(address(this)));
    }

    /*//////////////////////////////////////////////////////////////
                    OPTIONAL TO OVERRIDE BY STRATEGIST
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Gets the max amount of `asset` that can be withdrawn.
     * @dev Defaults to an unlimited amount for any address. But can
     * be overridden by strategists.
     *
     * This function will be called before any withdraw or redeem to enforce
     * any limits desired by the strategist. This can be used for illiquid
     * or sandwichable strategies.
     *
     *   EX:
     *       return asset.balanceOf(yieldSource);
     *
     * This does not need to take into account the `_owner`'s share balance
     * or conversion rates from shares to assets.
     *
     * @param . The address that is withdrawing from the strategy.
     * @return . The available amount that can be withdrawn in terms of `asset`
     */
    function availableWithdrawLimit(
        address /*_owner*/
    ) public view override returns (uint256) {
        return balanceOfAsset() + vaultsMaxWithdraw();
    }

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
    ) public view override returns (uint256) {
        if (_owner != DEPOSITOR) {
            return 0;
        }
        return vault.maxDeposit(address(this));
    }

    /**
     * @dev Optional function for a strategist to override that will
     * allow management to manually withdraw deployed funds from the
     * yield source if a strategy is shutdown.
     *
     * This should attempt to free `_amount`, noting that `_amount` may
     * be more than is currently deployed.
     *
     * NOTE: This will not realize any profits or losses. A separate
     * {report} will be needed in order to record any profit/loss. If
     * a report may need to be called after a shutdown it is important
     * to check if the strategy is shutdown during {_harvestAndReport}
     * so that it does not simply re-deploy all funds that had been freed.
     *
     * EX:
     *   if(freeAsset > 0 && !TokenizedStrategy.isShutdown()) {
     *       depositFunds...
     *    }
     *
     * @param _amount The amount of asset to attempt to free.
     */
    function _emergencyWithdraw(uint256 _amount) internal override {
        _freeFunds(Math.min(_amount, vaultsMaxWithdraw()));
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
