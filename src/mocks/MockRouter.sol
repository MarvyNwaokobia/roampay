// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

/// @notice Stand-in for the Mento V3 Router in tests. Swaps at a fixed rate set per
///         token pair and must be pre-funded with `tokenOut` liquidity. Not for production use.
contract MockRouter {
    using SafeERC20 for IERC20;

    /// @dev rate is expressed as: amountOut = amountIn * rateNumerator / rateDenominator
    function swap(
        address tokenIn,
        address tokenOut,
        uint256 amountIn,
        uint256 rateNumerator,
        uint256 rateDenominator
    ) external returns (uint256 amountOut) {
        IERC20(tokenIn).safeTransferFrom(msg.sender, address(this), amountIn);
        amountOut = (amountIn * rateNumerator) / rateDenominator;
        IERC20(tokenOut).safeTransfer(msg.sender, amountOut);
    }
}
