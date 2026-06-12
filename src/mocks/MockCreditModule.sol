// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ICreditModule} from "../interfaces/ICreditModule.sol";

/// @notice Minimal ICreditModule implementation used to test TravelAgentWallet's
///         credit-hook path. Not a real lending market -- just toggles grant/deny
///         and, when granting, transfers pre-funded liquidity to the requesting wallet.
contract MockCreditModule is ICreditModule {
    using SafeERC20 for IERC20;

    bool public shouldGrant;

    constructor(bool _shouldGrant) {
        shouldGrant = _shouldGrant;
    }

    function setShouldGrant(bool value) external {
        shouldGrant = value;
    }

    function requestAdvance(address /* user */, address token, uint256 amount) external returns (bool granted) {
        if (!shouldGrant) return false;
        IERC20(token).safeTransfer(msg.sender, amount);
        return true;
    }

    function notifyRepayment(address /* user */, address /* token */, uint256 /* amount */) external {}
}
