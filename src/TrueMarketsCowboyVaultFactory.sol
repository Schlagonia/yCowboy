// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.18;

import {CowboyVault, ERC20} from "./CowboyVault.sol";
import {IStrategyInterface} from "./interfaces/IStrategyInterface.sol";
import {AprOracle} from "@periphery/AprOracle/AprOracle.sol";
import {StrategyAprOracle} from "./periphery/StrategyAprOracle.sol";
import {TrueMarketsYeeter} from "./TrueMarketsYeeter.sol";

contract TrueMarketsCowboyVaultFactory {
    event NewCowboyVault(
        address indexed strategy,
        address indexed vault,
        address indexed rewardToken
    );

    AprOracle public constant CORE_APR_ORACLE =
        AprOracle(0x1981AD9F44F2EA9aDd2dC4AD7D075c102C70aF92);

    StrategyAprOracle public immutable STRATEGY_APR_ORACLE;
    TrueMarketsYeeter public immutable YEETER_ORIGINAL;

    address public immutable emergencyAdmin;

    address public management;
    address public performanceFeeRecipient;

    /// @notice Track the deployments. asset => pool => strategy
    mapping(address => mapping(bytes32 => address)) public deployments;

    constructor(
        address _management,
        address _performanceFeeRecipient,
        address _emergencyAdmin
    ) {
        management = _management;
        performanceFeeRecipient = _performanceFeeRecipient;
        emergencyAdmin = _emergencyAdmin;

        STRATEGY_APR_ORACLE = new StrategyAprOracle();
        YEETER_ORIGINAL = new TrueMarketsYeeter();
    }

    /**
     * @notice Deploy a new Cowboy Vault.
     * @param _vault The vault to use for the yield source.
     * @param _depositor The depositor of the strategy.
     * @param _poolId Uniswap v4 pool id for the yeeter.
     * @return . The address of the new strategy.
     */
    function newCowboyVault(
        address _vault,
        address _depositor,
        address _want,
        bytes32 _poolId
    ) external virtual returns (address) {
        address _asset = IStrategyInterface(_vault).asset();

        string memory _name = string.concat(
            "Cowboy TrueMarkets ",
            ERC20(_vault).symbol(),
            " Vault"
        );

        TrueMarketsYeeter _yeeter = TrueMarketsYeeter(
            payable(YEETER_ORIGINAL.clone())
        );

        // tokenized strategies available setters.
        IStrategyInterface _newStrategy = IStrategyInterface(
            address(
                new CowboyVault(
                    _asset,
                    _name,
                    _vault,
                    address(_yeeter),
                    _depositor
                )
            )
        );

        _yeeter.initialize(address(_newStrategy), _want, _poolId);

        CORE_APR_ORACLE.setOracle(
            address(_newStrategy),
            address(STRATEGY_APR_ORACLE)
        );

        _newStrategy.setPerformanceFeeRecipient(performanceFeeRecipient);

        _newStrategy.setKeeper(_depositor);

        _newStrategy.setPendingManagement(management);

        _newStrategy.setEmergencyAdmin(emergencyAdmin);

        emit NewCowboyVault(address(_newStrategy), _vault, _want);

        deployments[_depositor][_poolId] = address(_newStrategy);
        return address(_newStrategy);
    }

    function setAddresses(
        address _management,
        address _performanceFeeRecipient
    ) external {
        require(msg.sender == management, "!management");
        management = _management;
        performanceFeeRecipient = _performanceFeeRecipient;
    }
}
